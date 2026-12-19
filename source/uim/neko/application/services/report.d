module uim.neko.application.services.report;

import std.array : appender, join, replace;
import std.conv : to;
import std.datetime.systime : Clock;
import std.datetime.timezone : UTC;
import std.zip : ZipArchive, ArchiveMember, CompressionMethod;
import uim.neko.domain;
import uim.neko.ports;
import uim.neko.application.services.i18n : tr;

private string stateLabel(string lang, string s) { return tr(lang, "state." ~ s); }

private string statusLabel(string lang, Status s) { return tr(lang, "status." ~ s.to!string); }
private string typeLabel(string lang, IssueType t) { return tr(lang, "type." ~ t.to!string); }

/// Column headers of the issue tables
private string[] issueColumns(string lang, bool withDescription)
{
    string[] r = [tr(lang, "col.key"), tr(lang, "col.title")];
    if (withDescription) r ~= tr(lang, "col.description");
    r ~= [tr(lang, "col.type"), tr(lang, "col.priority"), tr(lang, "col.status"), tr(lang, "col.assignee")];
    if (withDescription) r ~= tr(lang, "col.sprint");
    return r ~ [tr(lang, "col.points"), tr(lang, "col.epic")];
}

private string htmlEsc(string s)
{
    return s.replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;").replace("\"", "&quot;");
}

private string mdCell(string s) { return s.replace("\r", "").replace("\n", " ").replace("|", "\\|"); }

/// XML-Text: ungültige Steuerzeichen entfernen, Sonderzeichen maskieren
private string xmlText(string s)
{
    auto o = appender!string;
    foreach (dchar c; s)
    {
        if (c < 0x20 && c != '\t' && c != '\n' && c != '\r') continue;
        switch (c)
        {
            case '&': o.put("&amp;"); break;
            case '<': o.put("&lt;"); break;
            case '>': o.put("&gt;"); break;
            case '"': o.put("&quot;"); break;
            default: o.put(c);
        }
    }
    return o.data;
}

private struct Data
{
    Project project;
    Sprint[] sprints;
    Issue[] issues;
    string[long] epicNames;
    string[long] sprintNames;
}

private struct Section { string title; Issue[] items; }

private enum reportCss = `body{font:13px/1.4 system-ui,sans-serif;margin:24px;color:#111}h1{font-size:20px;margin:0 0 4px}h2{font-size:15px;margin:18px 0 6px}table{border-collapse:collapse;width:100%}th,td{border:1px solid #bbb;padding:4px 6px;text-align:left;vertical-align:top}th{background:#eee}tr{break-inside:avoid}.muted{color:#666}@media print{body{margin:0}.noprint{display:none}}`;

private enum xmlHead = `<?xml version="1.0" encoding="UTF-8" standalone="yes"?>`;

/// Berichte und Exporte eines Projekts: Markdown, druckfertiges HTML, Excel (.xlsx)
class ReportService
{
    private ProjectRepository projects;
    private SprintRepository sprints;
    private IssueRepository issues;
    private EpicRepository epics;

    this(ProjectRepository p, SprintRepository s, IssueRepository i, EpicRepository e)
    { projects = p; sprints = s; issues = i; epics = e; }

    /// Projektschlüssel (für Dateinamen)
    string fileBase(long projectId) { return load(projectId).project.key; }

    private Data load(long projectId)
    {
        Data d;
        if (!projects.getProject(projectId, d.project)) throw new NotFoundException("err.project.notFound");
        d.sprints = sprints.sprintsOf(projectId);
        d.issues = issues.issuesOf(projectId);
        foreach (e; epics.epicsOf(projectId)) d.epicNames[e.id] = e.name;
        foreach (s; d.sprints) d.sprintNames[s.id] = s.name;
        return d;
    }

    private static string now()
    {
        auto t = Clock.currTime(UTC()).toISOExtString();
        return t[0 .. 10] ~ " " ~ t[11 .. 16];
    }

    private static string summary(string lang, Data d)
    {
        int done = 0, pts = 0, dpts = 0;
        foreach (i; d.issues)
        {
            pts += i.points;
            if (i.status == Status.done) { done++; dpts += i.points; }
        }
        return tr(lang, "rep.asOf") ~ ": " ~ now() ~ " (UTC) · " ~ d.issues.length.to!string ~ " " ~ tr(lang, "rep.issues")
            ~ ", " ~ tr(lang, "rep.ofWhich") ~ " " ~ done.to!string ~ " " ~ tr(lang, "rep.done") ~ " · " ~ tr(lang, "rep.points")
            ~ ": " ~ dpts.to!string ~ " " ~ tr(lang, "rep.of") ~ " " ~ pts.to!string ~ " " ~ tr(lang, "rep.done");
    }

    /// Aktive, geplante, beendete Sprints, danach das Backlog
    private static Section[] sections(string lang, Data d)
    {
        Section[] r;
        foreach (state; ["active", "planned", "closed"])
            foreach (s; d.sprints)
                if (s.state == state)
                {
                    Section sec;
                    sec.title = s.name ~ " (" ~ stateLabel(lang, state) ~ ")";
                    foreach (i; d.issues) if (i.sprintId == s.id) sec.items ~= i;
                    r ~= sec;
                }
        Section b;
        b.title = "Backlog";
        foreach (i; d.issues) if (i.sprintId == 0 || (i.sprintId in d.sprintNames) is null) b.items ~= i;
        r ~= b;
        return r;
    }

    string markdown(long projectId, string lang = "en")
    {
        auto d = load(projectId);
        auto o = appender!string;
        o.put("# " ~ d.project.key ~ " – " ~ d.project.name ~ "\n\n");
        o.put(summary(lang, d) ~ "\n\n");
        foreach (sec; sections(lang, d))
        {
            o.put("## " ~ sec.title ~ "\n\n");
            if (sec.items.length == 0) { o.put("_" ~ tr(lang, "rep.noIssues") ~ "_\n\n"); continue; }
            o.put("| " ~ issueColumns(lang, false).join(" | ") ~ " |\n|---|---|---|---|---|---|---|---|\n");
            foreach (i; sec.items)
                o.put("| " ~ i.key ~ " | " ~ mdCell(i.title) ~ " | " ~ typeLabel(lang, i.type) ~ " | " ~ i.priority.to!string
                    ~ " | " ~ statusLabel(lang, i.status) ~ " | " ~ mdCell(i.assignee) ~ " | " ~ (i.points ? i.points.to!string : "")
                    ~ " | " ~ mdCell(d.epicNames.get(i.epicId, "")) ~ " |\n");
            o.put("\n");
        }
        return o.data;
    }

    private static string htmlTable(string lang, Data d, Issue[] items)
    {
        auto o = appender!string;
        o.put("<table><thead><tr>");
        foreach (h; issueColumns(lang, false)) o.put("<th>" ~ htmlEsc(h) ~ "</th>");
        o.put("</tr></thead><tbody>");
        foreach (i; items)
            o.put("<tr><td>" ~ htmlEsc(i.key) ~ "</td><td>" ~ htmlEsc(i.title) ~ "</td><td>" ~ typeLabel(lang, i.type) ~ "</td><td>"
                ~ i.priority.to!string ~ "</td><td>" ~ statusLabel(lang, i.status) ~ "</td><td>" ~ htmlEsc(i.assignee) ~ "</td><td>"
                ~ (i.points ? i.points.to!string : "") ~ "</td><td>" ~ htmlEsc(d.epicNames.get(i.epicId, "")) ~ "</td></tr>");
        o.put("</tbody></table>");
        return o.data;
    }

    /// Eigenständiges, druckfertiges HTML (im Browser öffnen, „Als PDF speichern“)
    string html(long projectId, string lang = "en")
    {
        auto d = load(projectId);
        auto o = appender!string;
        o.put(`<!doctype html><html lang="` ~ lang ~ `"><head><meta charset="utf-8"><title>` ~ htmlEsc(d.project.key) ~ ` – ` ~ tr(lang, "rep.report") ~ `</title><style>` ~ reportCss ~ `</style></head><body>`);
        o.put("<h1>" ~ htmlEsc(d.project.key) ~ " – " ~ htmlEsc(d.project.name) ~ "</h1>");
        o.put(`<div class="muted">` ~ htmlEsc(summary(lang, d)) ~ `</div>`);
        o.put(`<p class="noprint"><button onclick="window.print()">` ~ tr(lang, "rep.print") ~ `</button></p>`);
        foreach (sec; sections(lang, d))
            o.put("<h2>" ~ htmlEsc(sec.title) ~ "</h2>" ~ htmlTable(lang, d, sec.items));
        o.put("</body></html>");
        return o.data;
    }

    private static string sheetXml(string[][] rows, bool[] numeric, double[] widths)
    {
        enum letters = "ABCDEFGHIJKLMNOPQRSTUVWXYZ";
        auto o = appender!string;
        o.put(xmlHead ~ `<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">`);
        o.put(`<sheetViews><sheetView workbookViewId="0"><pane ySplit="1" topLeftCell="A2" activePane="bottomLeft" state="frozen"/></sheetView></sheetViews><cols>`);
        foreach (c, w; widths)
            o.put(`<col min="` ~ (c + 1).to!string ~ `" max="` ~ (c + 1).to!string ~ `" width="` ~ w.to!string ~ `" customWidth="1"/>`);
        o.put(`</cols><sheetData>`);
        foreach (r, row; rows)
        {
            o.put(`<row r="` ~ (r + 1).to!string ~ `">`);
            foreach (c, v; row)
            {
                auto ref_ = letters[c .. c + 1] ~ (r + 1).to!string;
                if (r > 0 && c < numeric.length && numeric[c] && v.length)
                    o.put(`<c r="` ~ ref_ ~ `"><v>` ~ v ~ `</v></c>`);
                else
                    o.put(`<c r="` ~ ref_ ~ `" t="inlineStr"` ~ (r == 0 ? ` s="1"` : "") ~ `><is><t xml:space="preserve">` ~ xmlText(v) ~ `</t></is></c>`);
            }
            o.put(`</row>`);
        }
        o.put(`</sheetData></worksheet>`);
        return o.data;
    }

    /// Excel-Arbeitsmappe mit den Blättern „Issues“ und „Sprints“
    ubyte[] xlsx(long projectId, string lang = "en")
    {
        auto d = load(projectId);

        string[][] ir = [issueColumns(lang, true) ~ [tr(lang, "col.start"), tr(lang, "col.due")]];
        foreach (i; d.issues)
            ir ~= [i.key, i.title, i.description, typeLabel(lang, i.type), i.priority.to!string, statusLabel(lang, i.status), i.assignee,
                   d.sprintNames.get(i.sprintId, ""), i.points ? i.points.to!string : "", d.epicNames.get(i.epicId, ""),
                   i.startDate, i.dueDate];

        string[][] sr = [[tr(lang, "col.sprint"), tr(lang, "col.status"), tr(lang, "col.start"), tr(lang, "col.end"),
                           tr(lang, "col.issues"), tr(lang, "col.done"), tr(lang, "col.points")]];
        foreach (s; d.sprints)
        {
            int n = 0, done = 0, pts = 0;
            foreach (i; d.issues)
                if (i.sprintId == s.id) { n++; pts += i.points; if (i.status == Status.done) done++; }
            sr ~= [s.name, stateLabel(lang, s.state), s.startedAt.length >= 10 ? s.startedAt[0 .. 10] : "",
                   s.endedAt.length >= 10 ? s.endedAt[0 .. 10] : "", n.to!string, done.to!string, pts.to!string];
        }

        auto zip = new ZipArchive();
        void add(string name, string data)
        {
            auto m = new ArchiveMember();
            m.name = name;
            m.expandedData = cast(ubyte[]) data.dup;
            m.compressionMethod = CompressionMethod.deflate;
            zip.addMember(m);
        }

        add("[Content_Types].xml", xmlHead ~ `<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"><Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/><Default Extension="xml" ContentType="application/xml"/><Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/><Override PartName="/xl/worksheets/sheet1.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/><Override PartName="/xl/worksheets/sheet2.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/><Override PartName="/xl/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/></Types>`);
        add("_rels/.rels", xmlHead ~ `<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/></Relationships>`);
        add("xl/workbook.xml", xmlHead ~ `<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships"><sheets><sheet name="Issues" sheetId="1" r:id="rId1"/><sheet name="Sprints" sheetId="2" r:id="rId2"/></sheets></workbook>`);
        add("xl/_rels/workbook.xml.rels", xmlHead ~ `<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet1.xml"/><Relationship Id="rId2" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet2.xml"/><Relationship Id="rId3" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/></Relationships>`);
        add("xl/styles.xml", xmlHead ~ `<styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"><fonts count="2"><font><sz val="11"/><name val="Calibri"/></font><font><b/><sz val="11"/><name val="Calibri"/></font></fonts><fills count="2"><fill><patternFill patternType="none"/></fill><fill><patternFill patternType="gray125"/></fill></fills><borders count="1"><border><left/><right/><top/><bottom/><diagonal/></border></borders><cellStyleXfs count="1"><xf numFmtId="0" fontId="0" fillId="0" borderId="0"/></cellStyleXfs><cellXfs count="2"><xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0"/><xf numFmtId="0" fontId="1" fillId="0" borderId="0" xfId="0" applyFont="1"/></cellXfs><cellStyles count="1"><cellStyle name="Normal" xfId="0" builtinId="0"/></cellStyles></styleSheet>`);
        add("xl/worksheets/sheet1.xml", sheetXml(ir, [false, false, false, false, false, false, false, false, true, false, false, false],
                                                  [12.0, 40.0, 50.0, 10.0, 10.0, 12.0, 16.0, 16.0, 8.0, 20.0, 12.0, 12.0]));
        add("xl/worksheets/sheet2.xml", sheetXml(sr, [false, false, false, false, true, true, true],
                                                  [20.0, 12.0, 12.0, 12.0, 8.0, 10.0, 8.0]));
        return cast(ubyte[]) zip.build();
    }
}
