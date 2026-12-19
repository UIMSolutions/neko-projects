module uim.neko.application.services.seed;

import std.conv : to;
import uim.neko.domain;
import uim.neko.application.services.project;
import uim.neko.application.services.issue;

/// Demo data for an empty database
void seedDemo(ProjectService ps, IssueService is_, string owner)
{
    if (ps.listProjects().length) return;
    auto p = ps.createProject(Project(0, "DEMO", "Demo project"));
    auto sp = ps.createSprint(p.id, "Sprint 1");
    ps.startSprint(sp.id);
    ps.createSprint(p.id, "Sprint 2");
    import std.datetime.systime : Clock;
    import std.datetime.date : Date;
    import core.time : days;
    auto today = cast(Date) Clock.currTime();
    int k = 0;
    foreach (t; [["Design login page", "story"], ["Crash when saving", "bug"], ["Set up CI pipeline", "task"]])
    {
        Issue i;
        i.title = t[0];
        i.assignee = owner;
        i.startDate = (today + days(k * 3)).toISOExtString();
        i.dueDate = (today + days(k * 3 + 4)).toISOExtString();
        k++;
        i.type = t[1].to!IssueType;
        i.points = t[1] == "bug" ? 2 : 5;
        auto c = is_.create(p.id, i, "system");
        if (t[1] != "task") { c.sprintId = sp.id; is_.update(c.id, c, "system"); }
    }
}
