module uim.neko.application.usecases.remove;

import uim.neko.application.services.project;
import uim.neko.application.services.issue;
import uim.neko.application.services.file;
import uim.neko.application.services.auth;
import std.conv : to;
import uim.neko.domain;

/// Removing a project also removes its stored files
class RemoveProjectUseCase
{
    private ProjectService projects;
    private FileService files;

    this(ProjectService p, FileService f) { projects = p; files = f; }

    void execute(long projectId)
    {
        projects.getProject(projectId);   // 404 before anything is deleted
        files.removeForProject(projectId);
        projects.removeProject(projectId);
    }
}

/// Removing an issue also removes its attachments
class RemoveIssueUseCase
{
    private IssueService issues;
    private FileService files;

    this(IssueService i, FileService f) { issues = i; files = f; }

    void execute(long issueId)
    {
        auto i = issues.get(issueId);
        files.removeForIssue(i.projectId, i.id);
        issues.remove(issueId);
    }
}

/// A user can only be deleted when no open issue names them as responsible (reassign first)
class RemoveUserUseCase
{
    private AuthService auth;
    private IssueService issues;

    this(AuthService a, IssueService i) { auth = a; issues = i; }

    void execute(long userId, string currentUser)
    {
        auto u = auth.userById(userId);
        auto open = issues.assignedTo(u.name, true).length;
        if (open > 0) throw new ValidationException("err.user.hasIssues", [open.to!string]);
        auth.remove(userId, currentUser);
    }
}
