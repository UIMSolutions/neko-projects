module uim.neko.application.services.project;

import std.string : strip;
import std.uni : toUpper;
import uim.neko.domain;
import uim.neko.ports;

/// Projects, boards and sprints
class ProjectService
{
    private ProjectRepository projects;
    private SprintRepository sprints;
    private IssueRepository issues;
    private BoardRepository boards;
    private HistoryRepository history;

    this(ProjectRepository p, SprintRepository s, IssueRepository i, BoardRepository b, HistoryRepository h)
    { projects = p; sprints = s; issues = i; boards = b; history = h; }

    Project[] listProjects() { return projects.projects(); }

    Project getProject(long id)
    {
        Project p;
        if (!projects.getProject(id, p)) throw new NotFoundException("err.project.notFound");
        return p;
    }

    Project createProject(Project p)
    {
        p.key = need(p.key, "field.key").toUpper;
        p.name = need(p.name, "field.name");
        if (!validProjectKey(p.key)) throw new ValidationException("err.projectKey");
        foreach (o; projects.projects())
            if (o.key == p.key) throw new ValidationException("err.project.exists", [p.key]);
        auto saved = projects.addProject(p);
        boards.addBoard(Board(0, saved.id, "Scrum-Board", "scrum"));
        return saved;
    }

    Project renameProject(long id, string name)
    {
        auto p = getProject(id);
        p.name = need(name, "field.name");
        projects.updateProject(p);
        return p;
    }

    /// Removes the project with boards, sprints, issues and comments (FK cascade). Files: see RemoveProjectUseCase.
    void removeProject(long id)
    {
        if (!projects.removeProject(id)) throw new NotFoundException("err.project.notFound");
    }

    // ---- Boards
    Board[] listBoards() { return boards.boards(); }

    private static string checkType(string t)
    {
        if (!validBoardType(t)) throw new ValidationException("err.board.type");
        return t;
    }

    Board createBoard(long projectId, string name, string type)
    {
        getProject(projectId);
        return boards.addBoard(Board(0, projectId, need(name, "field.name"), checkType(type)));
    }

    Board updateBoard(long id, string name, string type)
    {
        Board b;
        if (!boards.getBoard(id, b)) throw new NotFoundException("err.board.notFound");
        b.name = need(name, "field.name");
        b.type = checkType(type);
        boards.updateBoard(b);
        return b;
    }

    void removeBoard(long id)
    {
        Board b;
        if (!boards.getBoard(id, b)) throw new NotFoundException("err.board.notFound");
        long n = 0;
        foreach (o; boards.boards()) if (o.projectId == b.projectId) n++;
        if (n <= 1) throw new ValidationException("err.board.last");
        boards.removeBoard(id);
    }

    /// Creates a default board for projects without one
    void ensureBoards()
    {
        auto all = boards.boards();
        foreach (p; projects.projects())
        {
            bool has = false;
            foreach (b; all) if (b.projectId == p.id) { has = true; break; }
            if (!has) boards.addBoard(Board(0, p.id, "Scrum-Board", "scrum"));
        }
    }

    // ---- Sprints
    Sprint[] listSprints(long projectId) { return sprints.sprintsOf(projectId); }

    Sprint createSprint(long projectId, string name)
    {
        getProject(projectId);
        return sprints.addSprint(Sprint(0, projectId, need(name, "field.name"), "planned"));
    }

    Sprint startSprint(long id)
    {
        Sprint s;
        if (!sprints.getSprint(id, s)) throw new NotFoundException("err.sprint.notFound");
        if (s.state != "planned") throw new ValidationException("err.sprint.notPlanned");
        foreach (o; sprints.sprintsOf(s.projectId))
            if (o.state == "active") throw new ValidationException("err.sprint.alreadyActive");
        s.state = "active";
        sprints.updateSprint(s);
        return s;
    }

    /// Completes the sprint; open issues go back to the backlog
    Sprint completeSprint(long id)
    {
        Sprint s;
        if (!sprints.getSprint(id, s)) throw new NotFoundException("err.sprint.notFound");
        if (s.state != "active") throw new ValidationException("err.sprint.notActive");
        foreach (i; issues.issuesOf(s.projectId))
            if (i.sprintId == id && i.status != Status.done)
            {
                i.sprintId = 0;
                issues.updateIssue(i);
                history.record(i);
            }
        s.state = "closed";
        sprints.updateSprint(s);
        return s;
    }
}
