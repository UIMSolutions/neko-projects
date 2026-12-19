module uim.neko.application.services.dashboard;

import core.time : dur;
import std.algorithm : sort;
import std.conv : to;
import std.datetime.date : Date;
import std.datetime.systime : Clock;
import std.datetime.timezone : UTC;
import uim.neko.domain;
import uim.neko.ports;
import uim.neko.application.dtos.dashboard;

private void bump(ref Count[string] m, string label, Issue i)
{
    auto c = label in m;
    if (!c) { m[label] = Count(label); c = label in m; }
    c.n++;
    c.points += i.points;
    if (i.status == Status.done) { c.done++; c.donePoints += i.points; }
}

private Count[] ordered(Count[string] m, string[] order)
{
    Count[] r;
    foreach (l; order) r ~= (l in m) ? m[l] : Count(l);
    return r;
}

/// Statistics and burndown (from the history of issue states)
class DashboardService
{
    private ProjectRepository projects;
    private SprintRepository sprints;
    private IssueRepository issues;
    private HistoryRepository history;

    this(ProjectRepository p, SprintRepository s, IssueRepository i, HistoryRepository h)
    { projects = p; sprints = s; issues = i; history = h; }

    private StatusLog[][long] logByIssue(long projectId)
    {
        StatusLog[][long] m;
        foreach (e; history.logOf(projectId)) m[e.issueId] ~= e;
        return m;
    }

    Dashboard dashboard(long projectId)
    {
        Project p;
        if (!projects.getProject(projectId, p)) throw new NotFoundException("err.project.notFound");

        Dashboard d;
        Count[string] st, ty, pr, as_;
        foreach (i; issues.issuesOf(projectId))
        {
            bool done = i.status == Status.done;
            d.total++;
            d.points += i.points;
            if (done) { d.done++; d.donePoints += i.points; }
            else
            {
                d.open++;
                if (i.priority == Priority.high) d.highOpen++;
                if (i.assignee.length == 0) d.unassigned++;
            }
            bump(st, i.status.to!string, i);
            bump(ty, i.type.to!string, i);
            bump(pr, i.priority.to!string, i);
            bump(as_, i.assignee.length ? i.assignee : "", i);
        }
        d.byStatus = ordered(st, ["todo", "inprogress", "done"]);
        d.byType = ordered(ty, allIssueTypes.dup);
        d.byPriority = ordered(pr, ["high", "medium", "low"]);
        foreach (k, v; as_) d.byAssignee ~= v;
        d.byAssignee.sort!((a, b) => a.n > b.n || (a.n == b.n && a.label < b.label));

        // Velocity: pro Sprint der letzte Zustand, in dem das Issue im Sprint war
        auto log = logByIssue(projectId);
        foreach (s; sprints.sprintsOf(projectId))
        {
            auto ss = SprintStat(s.id, s.name, s.state);
            foreach (iid, entries; log)
            {
                StatusLog* last = null;
                foreach (ref e; entries) if (e.sprintId == s.id) last = &e;
                if (last is null) continue;
                ss.issues++;
                ss.points += last.points;
                if (last.status == "done") { ss.doneIssues++; ss.donePoints += last.points; }
            }
            d.sprints ~= ss;
        }
        return d;
    }

    /// Burndown eines gestarteten Sprints: Restumfang je Tag (Ende des Tages, UTC)
    Burndown burndown(long sprintId, bool byPoints)
    {
        Sprint s;
        if (!sprints.getSprint(sprintId, s)) throw new NotFoundException("err.sprint.notFound");

        Burndown b;
        b.sprintId = s.id;
        b.name = s.name;
        b.state = s.state;
        b.byPoints = byPoints;
        b.plannedDays = 14;
        if (s.startedAt.length < 10) return b;   // noch nicht gestartet

        auto start = Date.fromISOExtString(s.startedAt[0 .. 10]);
        auto today = cast(Date) Clock.currTime(UTC());
        auto endDay = s.endedAt.length >= 10 ? Date.fromISOExtString(s.endedAt[0 .. 10]) : today;
        if (endDay < start) endDay = start;

        int actual = cast(int)(endDay - start).total!"days" + 1;
        int horizon = actual > b.plannedDays ? actual : b.plannedDays;
        if (s.state == "closed") horizon = actual;
        b.start = start.toISOExtString();
        b.end = endDay.toISOExtString();

        auto log = logByIssue(s.projectId);
        int r0 = 0;
        foreach (k; 0 .. horizon)
        {
            BurnPoint bp;
            bp.day = (start + dur!"days"(k)).toISOExtString();
            if (k < actual)
            {
                int rem = 0, total = 0;
                foreach (iid, entries; log)
                {
                    StatusLog* last = null;
                    foreach (ref e; entries)
                    {
                        if (e.at.length >= 10 && e.at[0 .. 10] <= bp.day) last = &e;
                        else break;
                    }
                    if (last is null || last.sprintId != sprintId) continue;
                    int v = byPoints ? last.points : 1;
                    total += v;
                    if (last.status != "done") rem += v;
                }
                bp.remaining = rem;
                bp.total = total;
                if (k == 0) r0 = rem;
            }
            else bp.remaining = -1;
            b.days ~= bp;
        }
        foreach (k, ref bp; b.days)
            bp.ideal = horizon > 1 ? r0 * (1.0 - cast(double) k / (horizon - 1)) : r0;
        return b;
    }
}
