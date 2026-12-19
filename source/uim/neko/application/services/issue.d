module uim.neko.application.services.issue;

import std.conv : to;
import std.string : strip;
import uim.neko.domain;
import uim.neko.ports;

/// Issues, comments, search and notifications
class IssueService
{
    private IssueRepository issues;
    private ProjectRepository projects;
    private CommentRepository comments;
    private NotificationRepository notes;
    private HistoryRepository history;
    private EpicRepository epics;
    private SprintRepository sprints;
    private UserRepository users;

    this(IssueRepository i, ProjectRepository p, CommentRepository c, NotificationRepository n, HistoryRepository h, EpicRepository e,
         SprintRepository s, UserRepository u)
    { issues = i; projects = p; comments = c; notes = n; history = h; epics = e; sprints = s; users = u; }

    /// Every issue has exactly one responsible user: an existing, active account.
    /// An unchanged responsible user stays allowed (e.g. after deactivation), an empty one never.
    private string checkResponsible(string name, string unchanged)
    {
        name = need(name, "field.responsible");
        if (name == unchanged) return name;
        UserRecord r;
        if (!users.findUser(name, r) || !r.active) throw new ValidationException("err.responsible.invalid", [name]);
        return name;
    }

    /// Sprint must belong to the project and must not be closed (an unchanged sprint stays allowed)
    private void checkSprint(long projectId, long sprintId, long unchanged)
    {
        if (sprintId == 0 || sprintId == unchanged) return;
        Sprint s;
        if (!sprints.getSprint(sprintId, s) || s.projectId != projectId || s.state == "closed")
            throw new ValidationException("err.sprint.invalid");
    }

    private void checkEpic(long projectId, long epicId)
    {
        if (epicId == 0) return;
        Epic e;
        if (!epics.getEpic(epicId, e) || e.projectId != projectId) throw new ValidationException("err.epic.wrongProject");
    }

    Issue[] list(long projectId) { return issues.issuesOf(projectId); }

    Issue get(long id)
    {
        Issue i;
        if (!issues.getIssue(id, i)) throw new NotFoundException("err.issue.notFound");
        return i;
    }

    /// Stores a translatable notification: "key|arg1|arg2"
    private void notify(string user, string actor, Issue i, string key)
    {
        user = user.strip;
        if (user.length && user != actor)
            notes.addNotification(Notification(0, user, i.projectId, i.id, key ~ "|" ~ actor ~ "|" ~ i.key));
    }

    Issue create(long projectId, Issue i, string actor)
    {
        Project p;
        if (!projects.getProject(projectId, p)) throw new NotFoundException("err.project.notFound");
        i.title = need(i.title, "field.title");
        i.assignee = checkResponsible(i.assignee, null);
        checkPoints(i.points);
        checkSchedule(i.startDate, i.dueDate);
        checkEpic(projectId, i.epicId);
        checkSprint(projectId, i.sprintId, 0);
        i.projectId = projectId;
        i.status = Status.todo;
        auto saved = issues.addIssue(i);
        saved.key = p.key ~ "-" ~ saved.id.to!string;
        issues.updateIssue(saved);
        history.record(saved);
        notify(saved.assignee, actor, saved, "notify.assigned");
        return saved;
    }

    Issue update(long id, Issue patch, string actor)
    {
        auto cur = get(id);
        patch.title = need(patch.title, "field.title");
        patch.assignee = checkResponsible(patch.assignee, cur.assignee);
        checkPoints(patch.points);
        checkSchedule(patch.startDate, patch.dueDate);
        patch.id = cur.id;
        patch.key = cur.key;
        patch.projectId = cur.projectId;
        checkEpic(cur.projectId, patch.epicId);
        checkSprint(cur.projectId, patch.sprintId, cur.sprintId);
        issues.updateIssue(patch);
        if (patch.sprintId != cur.sprintId || patch.status != cur.status || patch.points != cur.points)
            history.record(patch);
        if (patch.assignee != cur.assignee)
            notify(patch.assignee, actor, patch, "notify.assigned");
        return patch;
    }

    /// Only the status changes (drag & drop on the board)
    Issue move(long id, Status status)
    {
        auto cur = get(id);
        if (cur.status == status) return cur;
        cur.status = status;
        issues.updateIssue(cur);
        history.record(cur);
        return cur;
    }

    /// Changes only the planned period (Gantt chart)
    Issue schedule(long id, string startDate, string dueDate)
    {
        auto cur = get(id);
        checkSchedule(startDate, dueDate);
        cur.startDate = startDate;
        cur.dueDate = dueDate;
        issues.updateIssue(cur);
        return cur;
    }

    /// Issues (all projects) a user is responsible for
    Issue[] assignedTo(string user, bool openOnly = true) { return issues.assignedTo(user, openOnly); }

    /// Hands all open issues of one user over to another active user. Returns the number of issues moved.
    int reassignOpen(string from, string to, string actor)
    {
        to = checkResponsible(to, null);
        if (to == from) throw new ValidationException("err.responsible.same");
        int n = 0;
        foreach (i; issues.assignedTo(from, true))
        {
            i.assignee = to;
            issues.updateIssue(i);
            notify(to, actor, i, "notify.assigned");
            n++;
        }
        return n;
    }

    bool remove(long id) { return issues.removeIssue(id); }

    Comment[] commentsOf(long issueId) { return comments.commentsOf(issueId); }

    Comment addComment(long issueId, string author, string text)
    {
        auto i = get(issueId);
        auto c = comments.addComment(Comment(0, issueId, author, need(text, "field.text")));
        notify(i.assignee, author, i, "notify.commented");
        return c;
    }

    /// Search with optional filters; without filters at least 2 characters
    Issue[] search(SearchQuery sq)
    {
        sq.q = sq.q.strip;
        sq.assignee = sq.assignee.strip;
        bool filtered = sq.projectId != 0 || sq.type.length || sq.priority.length || sq.status.length || sq.assignee.length;
        if (sq.q.length < 2 && !filtered) return [];
        if (sq.limit < 1) sq.limit = 20;
        if (sq.limit > 200) sq.limit = 200;
        return issues.searchIssues(sq);
    }

    Notification[] notifications(string user) { return notes.notificationsOf(user); }
    void markRead(string user, long id) { notes.markRead(user, id); }
}
