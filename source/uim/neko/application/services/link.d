module uim.neko.application.services.link;

import std.algorithm : canFind;
import uim.neko.domain;
import uim.neko.ports;

/// Links between issues (blocks, relates, duplicates)
class LinkService
{
    private LinkRepository links;
    private IssueRepository issues;

    this(LinkRepository l, IssueRepository i) { links = l; issues = i; }

    IssueLink[] ofIssue(long issueId)
    {
        Issue i;
        if (!issues.getIssue(issueId, i)) throw new NotFoundException("err.issue.notFound");
        return links.linksOfIssue(issueId);
    }

    IssueLink[] ofProject(long projectId) { return links.linksOfProject(projectId); }

    IssueLink add(long fromId, long toId, string type)
    {
        if (!linkTypes.canFind(type)) throw new ValidationException("err.link.type");
        if (fromId == toId) throw new ValidationException("err.link.self");
        Issue a, b;
        if (!issues.getIssue(fromId, a) || !issues.getIssue(toId, b)) throw new NotFoundException("err.issue.notFound");
        if (a.projectId != b.projectId) throw new ValidationException("err.link.crossProject");
        if (links.hasLink(fromId, toId, type) || (type == "relates" && links.hasLink(toId, fromId, type)))
            throw new ValidationException("err.link.exists");
        return links.addLink(IssueLink(0, fromId, toId, type));
    }

    void remove(long id)
    {
        if (!links.removeLink(id)) throw new NotFoundException("err.link.notFound");
    }
}
