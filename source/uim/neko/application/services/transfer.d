module uim.neko.application.services.transfer;

import std.algorithm : all, canFind, map, startsWith;
import std.array : appender, join, replace;
import std.conv : to;
import std.string : strip;
import std.uni : isAlphaNum, toLower, toUpper;
import uim.neko.domain;
import uim.neko.ports;
import uim.neko.application.dtos.transfer;

// ---- CSV-Helfer
private string csvField(string s)
{
    // Schutz vor Formel-Injection in Tabellenkalkulationen
    if (s.length && "=+-@".canFind(s[0])) s = "'" ~ s;
    if (s.canFind(';') || s.canFind('"') || s.canFind('\n') || s.canFind('\r'))
        s = "\"" ~ s.replace("\"", "\"\"") ~ "\"";
    return s;
}

private string unguard(string s)
{
    s = s.strip;
    if (s.length > 1 && s[0] == '\'' && "=+-@".canFind(s[1])) return s[1 .. $];
    return s;
}

string[][] parseCsv(string text, char sep)
{
    string[][] rows;
    string[] row;
    auto field = appender!string;
    bool quoted = false, any = false;
    for (size_t i = 0; i < text.length; i++)
    {
        char c = text[i];
        if (quoted)
        {
            if (c == '"')
            {
                if (i + 1 < text.length && text[i + 1] == '"') { field.put('"'); i++; }
                else quoted = false;
            }
            else field.put(c);
        }
        else if (c == '"') { quoted = true; any = true; }
        else if (c == sep) { row ~= field.data; field = appender!string; any = true; }
        else if (c == '\n' || c == '\r')
        {
            if (c == '\r' && i + 1 < text.length && text[i + 1] == '\n') i++;
            row ~= field.data;
            field = appender!string;
            if (row.length > 1 || row[0].length || any) rows ~= row;   // leere Zeilen überspringen
            row = [];
            any = false;
        }
        else field.put(c);
    }
    if (field.data.length || row.length || any) { row ~= field.data; rows ~= row; }
    return rows;
}

private string canon(string h)
{
    switch (h.strip.toLower)
    {
        case "titel": return "title";
        case "beschreibung": return "description";
        case "typ": return "type";
        case "priorität": case "prioritaet": return "priority";
        case "bearbeiter": return "assignee";
        case "punkte": case "story points": case "storypoints": case "custom field (story points)": case "story point estimate": return "points";
        case "summary": return "title";
        case "issue type": return "type";
        case "epic link": case "epic name": return "epic";
        case "verantwortlich": case "verantwortlicher": case "responsible": case "assignee": return "assignee";
        case "start": case "start date": case "startdate": case "beginn": case "startdatum": return "start";
        case "due": case "due date": case "duedate": case "end": case "ende": case "fällig": case "faellig": case "enddatum": return "due";
        default: return h.strip.toLower;
    }
}

private IssueType parseType(string s, ref bool ok)
{
    ok = true;
    switch (s.toLower)
    {
        case "story": case "user story": return IssueType.story;
        case "feature": case "new feature": case "neue funktion": case "funktion": return IssueType.feature;
        case "improvement": case "enhancement": case "verbesserung": return IssueType.improvement;
        case "task": case "": case "aufgabe": return IssueType.task;
        case "subtask": case "sub-task": case "sub task": case "teilaufgabe": case "unteraufgabe": return IssueType.subtask;
        case "bug": case "defect": case "fehler": return IssueType.bug;
        case "incident": case "störung": case "stoerung": return IssueType.incident;
        case "spike": case "research": case "recherche": return IssueType.spike;
        case "documentation": case "docs": case "doc": case "dokumentation": return IssueType.documentation;
        default: ok = false; return IssueType.task;
    }
}

private Priority parsePriority(string s, ref bool ok)
{
    ok = true;
    switch (s.toLower)
    {
        case "low": case "niedrig": case "lowest": case "minor": case "trivial": return Priority.low;
        case "medium": case "mittel": case "normal": case "": return Priority.medium;
        case "high": case "hoch": case "highest": case "critical": case "blocker": case "major": return Priority.high;
        default: ok = false; return Priority.medium;
    }
}

private Status parseStatus(string s, ref bool ok)
{
    ok = true;
    switch (s.toLower)
    {
        case "todo": case "to do": case "open": case "backlog": case "reopened": case "selected for development": case "": return Status.todo;
        case "inprogress": case "in progress": case "in arbeit": case "in review": case "in prüfung": return Status.inprogress;
        case "done": case "erledigt": case "closed": case "resolved": case "fertig": return Status.done;
        default: ok = false; return Status.todo;
    }
}

/// Import/Export von Projekten (JSON) und Issues (CSV)
class TransferService
{
    private ProjectRepository projects;
    private BoardRepository boards;
    private SprintRepository sprints;
    private IssueRepository issues;
    private CommentRepository comments;
    private HistoryRepository history;
    private EpicRepository epics;
    private LinkRepository links;
    private UserRepository users;

    this(ProjectRepository p, BoardRepository b, SprintRepository s, IssueRepository i, CommentRepository c, HistoryRepository h,
         EpicRepository e, LinkRepository lk, UserRepository u)
    { projects = p; boards = b; sprints = s; issues = i; comments = c; history = h; epics = e; links = lk; users = u; }

    private bool activeUser(string name)
    {
        UserRecord r;
        return name.length && users.findUser(name, r) && r.active;
    }

    /// projectId 0 = alle Projekte
    ExportFile exportProjects(long projectId)
    {
        ExportFile f;
        f.app = "neko-projects";
        f.formatVersion = 1;
        foreach (p; projects.projects())
        {
            if (projectId != 0 && p.id != projectId) continue;
            ExportProject ep;
            ep.key = p.key;
            ep.name = p.name;
            foreach (b; boards.boards())
                if (b.projectId == p.id) ep.boards ~= ExportBoard(b.name, b.type);
            foreach (s; sprints.sprintsOf(p.id))
                ep.sprints ~= ExportSprint(s.id, s.name, s.state);
            foreach (e; epics.epicsOf(p.id))
                ep.epics ~= ExportEpic(e.id, e.name, e.description, e.color, e.status);
            foreach (i; issues.issuesOf(p.id))
            {
                ExportIssue ei;
                ei.id = i.id; ei.sprintId = i.sprintId; ei.title = i.title; ei.description = i.description;
                ei.type = i.type; ei.priority = i.priority; ei.status = i.status; ei.assignee = i.assignee; ei.points = i.points; ei.epicId = i.epicId;
                ei.startDate = i.startDate; ei.dueDate = i.dueDate;
                foreach (c; comments.commentsOf(i.id))
                    ei.comments ~= ExportComment(c.author, c.text, c.created);
                ep.issues ~= ei;
            }
            foreach (l; links.linksOfProject(p.id)) ep.links ~= ExportLink(l.fromId, l.toId, l.type);
            f.projects ~= ep;
        }
        if (projectId != 0 && f.projects.length == 0) throw new NotFoundException("err.project.notFound");
        return f;
    }

    /// Spielt einen Export als NEUE Projekte ein (bestehende Schlüssel werden abgelehnt, bevor etwas geschrieben wird)
    ImportResult importFile(ExportFile f, bool dry = false, string actor = "")
    {
        if (f.app != "neko-projects" && f.app != "jira-vibed") throw new ValidationException("err.import.notExport");
        if (f.formatVersion != 1) throw new ValidationException("err.import.version");

        bool[string] seen;
        foreach (p; projects.projects()) seen[p.key] = true;
        foreach (ref ep; f.projects)
        {
            ep.key = ep.key.strip.toUpper;
            if (!validProjectKey(ep.key))
                throw new ValidationException("err.import.key", [ep.key]);
            if (ep.key in seen) throw new ValidationException("err.project.exists", [ep.key]);
            seen[ep.key] = true;
            if (ep.name.strip.length == 0) throw new ValidationException("err.import.name", [ep.key]);
            foreach (b; ep.boards)
                if (b.type != "scrum" && b.type != "kanban") throw new ValidationException("err.import.boardType", [ep.key]);
            foreach (i; ep.issues)
                if (i.title.strip.length == 0) throw new ValidationException("err.import.issueTitle", [ep.key]);
        }

        ImportResult r;
        r.dryRun = dry;
        if (dry)    // Vorschau: nur zählen, nichts schreiben
        {
            foreach (ep; f.projects)
            {
                r.projects++;
                r.boards += ep.boards.length ? cast(int) ep.boards.length : 1;
                r.sprints += cast(int) ep.sprints.length;
                foreach (e; ep.epics) if (e.name.strip.length) r.epics++;
                bool[long] ids;
                foreach (ei; ep.issues)
                {
                    ids[ei.id] = true;
                    r.issues++;
                    foreach (c; ei.comments) if (c.text.strip.length) r.comments++;
                }
                foreach (l; ep.links)
                    if ((l.fromId in ids) !is null && (l.toId in ids) !is null && l.fromId != l.toId
                        && (l.type == "blocks" || l.type == "relates" || l.type == "duplicates")) r.links++;
            }
            return r;
        }
        foreach (ep; f.projects)
        {
            auto p = projects.addProject(Project(0, ep.key, ep.name.strip));
            r.projects++;

            if (ep.boards.length == 0) ep.boards = [ExportBoard("Scrum-Board", "scrum")];
            foreach (b; ep.boards)
            {
                auto bn = b.name.strip;
                boards.addBoard(Board(0, p.id, bn.length ? bn : "Board", b.type));
                r.boards++;
            }

            long[long] sprintMap;
            foreach (s; ep.sprints)
            {
                auto st = (s.state == "active" || s.state == "closed") ? s.state : "planned";
                sprintMap[s.id] = sprints.addSprint(Sprint(0, p.id, s.name, st)).id;
                r.sprints++;
            }

            long[long] epicMap;
            foreach (e; ep.epics)
            {
                auto en = e.name.strip;
                if (en.length == 0) continue;
                auto ne = epics.addEpic(Epic(0, p.id, "", en, e.description, epicColor(e.color), e.status == "done" ? "done" : "open"));
                ne.key = p.key ~ "-E" ~ ne.id.to!string;
                epics.updateEpic(ne);
                epicMap[e.id] = ne.id;
                r.epics++;
            }

            long[long] issueMap;
            foreach (ei; ep.issues)
            {
                Issue i;
                i.projectId = p.id;
                i.title = ei.title.strip;
                i.description = ei.description;
                i.type = ei.type; i.priority = ei.priority; i.status = ei.status;
                i.assignee = ei.assignee.strip.length ? ei.assignee.strip : actor;   // every issue needs a responsible user
                if (validDate(ei.startDate)) i.startDate = ei.startDate;
                if (validDate(ei.dueDate) && (i.startDate.length == 0 || ei.dueDate >= i.startDate)) i.dueDate = ei.dueDate;
                if (ei.points >= 0 && ei.points <= 100) i.points = ei.points;
                if (auto sp = ei.sprintId in sprintMap) i.sprintId = *sp;
                if (auto em = ei.epicId in epicMap) i.epicId = *em;
                auto saved = issues.addIssue(i);
                saved.key = p.key ~ "-" ~ saved.id.to!string;
                issues.updateIssue(saved);
                history.record(saved);
                issueMap[ei.id] = saved.id;
                r.issues++;
                foreach (c; ei.comments)
                {
                    if (c.text.strip.length == 0) continue;
                    comments.addComment(Comment(0, saved.id, c.author, c.text, c.created));
                    r.comments++;
                }
            }

            foreach (l; ep.links)
            {
                auto fa = l.fromId in issueMap;
                auto fb = l.toId in issueMap;
                if (fa is null || fb is null || *fa == *fb) continue;
                if (l.type != "blocks" && l.type != "relates" && l.type != "duplicates") continue;
                if (links.hasLink(*fa, *fb, l.type)) continue;
                links.addLink(IssueLink(0, *fa, *fb, l.type));
                r.links++;
            }
        }
        return r;
    }

    /// CSV (Semikolon, UTF-8 mit BOM) für Excel
    string issuesCsv(long projectId)
    {
        Project p;
        if (!projects.getProject(projectId, p)) throw new NotFoundException("err.project.notFound");
        string[long] sprintNames;
        foreach (s; sprints.sprintsOf(projectId)) sprintNames[s.id] = s.name;
        string[long] epicNames;
        foreach (e; epics.epicsOf(projectId)) epicNames[e.id] = e.name;

        auto o = appender!string;
        o.put("\uFEFF");
        o.put("key;title;description;type;priority;status;assignee;sprint;points;epic;start;due\r\n");
        foreach (i; issues.issuesOf(projectId))
        {
            string[] row = [i.key, i.title, i.description, i.type.to!string, i.priority.to!string,
                            i.status.to!string, i.assignee, sprintNames.get(i.sprintId, ""), i.points.to!string, epicNames.get(i.epicId, ""),
                            i.startDate, i.dueDate];
            o.put(row.map!csvField.join(";"));
            o.put("\r\n");
        }
        return o.data;
    }

    /// Legt Issues aus CSV im Projekt an (Trennzeichen ; oder , automatisch). Sprint wird per Name zugeordnet.
    CsvImportResult importCsv(long projectId, string text, bool dry = false, string actor = "")
    {
        Project p;
        if (!projects.getProject(projectId, p)) throw new NotFoundException("err.project.notFound");
        if (text.startsWith("\uFEFF")) text = text[3 .. $];

        size_t eol = 0;
        while (eol < text.length && text[eol] != '\n' && text[eol] != '\r') eol++;
        char sep = text[0 .. eol].canFind(';') ? ';' : ',';

        auto rows = parseCsv(text, sep);
        if (rows.length < 2) throw new ValidationException("err.csv.empty");
        if (rows.length > 5001) throw new ValidationException("err.csv.tooMany");

        size_t[string] col;
        foreach (idx, h; rows[0]) col[canon(h)] = idx;
        if ("title" !in col) throw new ValidationException("err.csv.title");

        string cell(string[] row, string name)
        {
            if (auto c = name in col)
                if (*c < row.length) return unguard(row[*c]);
            return "";
        }

        long[string] sprintByName;
        foreach (s; sprints.sprintsOf(projectId))
            if (s.state != "closed") sprintByName[s.name] = s.id;
        long[string] epicByName;
        foreach (e; epics.epicsOf(projectId)) epicByName[e.name.toLower] = e.id;

        CsvImportResult r;
        r.dryRun = dry;
        foreach (n, row; rows[1 .. $])
        {
            auto line = cast(int)(n + 2);
            void warn(string code, string arg = "") { r.warnings ~= CsvWarning(line, code, arg); }
            auto title = cell(row, "title");
            if (cell(row, "type").toLower == "epic")
            {
                warn("csv.epicRow");
                continue;
            }
            if (title.length == 0) { warn("csv.noTitle"); continue; }

            bool ok;
            Issue i;
            i.projectId = projectId;
            i.title = title;
            i.description = cell(row, "description");
            auto who = cell(row, "assignee");
            if (activeUser(who)) i.assignee = who;
            else
            {
                i.assignee = actor;   // every issue needs a responsible user
                if (who.length) warn("csv.assignee", who);
                else warn("csv.noAssignee", actor);
            }
            auto sd = cell(row, "start"), dd = cell(row, "due");
            if (sd.length && validDate(sd)) i.startDate = sd;
            else if (sd.length) warn("csv.date", sd);
            if (dd.length && validDate(dd) && (i.startDate.length == 0 || dd >= i.startDate)) i.dueDate = dd;
            else if (dd.length) warn("csv.date", dd);
            auto pts = cell(row, "points");
            if (pts.length)
            {
                try
                {
                    i.points = pts.to!int;
                    if (i.points < 0 || i.points > 100) throw new Exception("range");
                }
                catch (Exception)
                {
                    i.points = 0;
                    warn("csv.points");
                }
            }
            i.type = parseType(cell(row, "type"), ok);
            if (!ok) warn("csv.type");
            i.priority = parsePriority(cell(row, "priority"), ok);
            if (!ok) warn("csv.priority");
            i.status = parseStatus(cell(row, "status"), ok);
            if (!ok) warn("csv.status");
            auto sn = cell(row, "sprint");
            if (sn.length)
            {
                if (auto sp = sn in sprintByName) i.sprintId = *sp;
                else warn("csv.sprint", sn);
            }
            auto en = cell(row, "epic");
            if (en.length)
            {
                if (auto ee = en.toLower in epicByName) i.epicId = *ee;
                else warn("csv.epic", en);
            }

            if (dry)
            {
                if (r.preview.length < 10) r.preview ~= i.title;
            }
            else
            {
                auto saved = issues.addIssue(i);
                saved.key = p.key ~ "-" ~ saved.id.to!string;
                issues.updateIssue(saved);
                history.record(saved);
            }
            r.imported++;
        }
        return r;
    }
}
