module uim.neko.ports.repositories.issue;

import uim.neko.domain;

/// Driven ports: issues, comments, links, history
interface IssueRepository
{
    Issue[] issuesOf(long projectId);
    bool getIssue(long id, out Issue i);
    Issue addIssue(Issue i);
    bool updateIssue(Issue i);
    bool removeIssue(long id);
    Issue[] searchIssues(SearchQuery sq);
    /// Issues (of all projects) the user is responsible for; openOnly: status != done
    Issue[] assignedTo(string user, bool openOnly);
}

interface CommentRepository
{
    Comment[] commentsOf(long issueId);
    Comment addComment(Comment c);
}

interface LinkRepository
{
    /// Links in both directions
    IssueLink[] linksOfIssue(long issueId);
    IssueLink[] linksOfProject(long projectId);
    bool hasLink(long fromId, long toId, string type);
    IssueLink addLink(IssueLink l);
    bool removeLink(long id);
}

interface HistoryRepository
{
    /// Records the current state (sprint, status, points) of the issue
    void record(Issue i);
    /// Chronological (oldest first)
    StatusLog[] logOf(long projectId);
}
