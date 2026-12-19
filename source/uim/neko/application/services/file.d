module uim.neko.application.services.file;

import std.algorithm : canFind;
import std.conv : to;
import std.string : toLower;
import std.uuid : randomUUID;
import uim.neko.domain;
import uim.neko.ports;

/// File storage: project files and issue attachments. Metadata in the repository, content in the blob storage.
class FileService
{
    private AttachmentRepository files;
    private BlobStorage blobs;
    private ProjectRepository projects;
    private IssueRepository issues;
    private long maxBytes;

    this(AttachmentRepository f, BlobStorage b, ProjectRepository p, IssueRepository i, long maxBytes)
    { files = f; blobs = b; projects = p; issues = i; this.maxBytes = maxBytes; }

    long maxUploadBytes() const { return maxBytes; }

    /// issueId < 0: all files of the project; 0: project files; > 0: attachments of the issue
    Attachment[] list(long projectId, long issueId = -1) { return files.attachmentsOf(projectId, issueId); }

    Attachment get(long id)
    {
        Attachment a;
        if (!files.getAttachment(id, a)) throw new NotFoundException("err.file.notFound");
        return a;
    }

    Attachment upload(long projectId, long issueId, string name, string contentType, const(ubyte)[] data, string user)
    {
        Project p;
        if (!projects.getProject(projectId, p)) throw new NotFoundException("err.project.notFound");
        if (issueId > 0)
        {
            Issue i;
            if (!issues.getIssue(issueId, i) || i.projectId != projectId) throw new ValidationException("err.file.wrongIssue");
        }
        if (data.length == 0) throw new ValidationException("err.file.empty");
        if (data.length > maxBytes) throw new ValidationException("err.file.tooLarge", [(maxBytes / (1024 * 1024)).to!string]);

        Attachment a;
        a.projectId = projectId;
        a.issueId = issueId > 0 ? issueId : 0;
        a.name = displayFileName(name);
        a.contentType = normalizeType(contentType, a.name);
        a.size = data.length;
        auto id = randomUUID().toString();
        a.storageKey = projectId.to!string ~ "/" ~ id[0 .. 2] ~ "/" ~ id;
        a.uploadedBy = user;
        blobs.put(a.storageKey, data);
        try return files.addAttachment(a);
        catch (Exception e) { blobs.remove(a.storageKey); throw e; }
    }

    ubyte[] content(Attachment a) { return blobs.get(a.storageKey); }

    void remove(long id)
    {
        auto a = get(id);
        files.removeAttachment(id);
        blobs.remove(a.storageKey);
    }

    /// Before deleting a project/issue: removes its files (database rows would cascade, blobs would not)
    void removeForProject(long projectId)
    {
        foreach (a; files.attachmentsOf(projectId)) { files.removeAttachment(a.id); blobs.remove(a.storageKey); }
    }

    void removeForIssue(long projectId, long issueId)
    {
        foreach (a; files.attachmentsOf(projectId, issueId)) { files.removeAttachment(a.id); blobs.remove(a.storageKey); }
    }

    void usage(long projectId, out long count, out long bytes) { files.usage(projectId, count, bytes); }

    /// Types that a browser may show inline (no HTML/SVG/script: those are always downloads)
    static bool inlineSafe(string contentType)
    {
        return ["image/png", "image/jpeg", "image/gif", "image/webp", "application/pdf", "text/plain"].canFind(contentType);
    }

    /// Uses the declared type only if it is plausible; otherwise derives it from the extension
    private static string normalizeType(string declared, string name)
    {
        auto n = name.toLower;
        static immutable string[2][] byExt = [
            [".png", "image/png"], [".jpg", "image/jpeg"], [".jpeg", "image/jpeg"], [".gif", "image/gif"],
            [".webp", "image/webp"], [".pdf", "application/pdf"], [".txt", "text/plain"], [".log", "text/plain"],
            [".md", "text/markdown"], [".csv", "text/csv"], [".json", "application/json"], [".zip", "application/zip"],
            [".xlsx", "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet"],
            [".docx", "application/vnd.openxmlformats-officedocument.wordprocessingml.document"]];
        foreach (e; byExt)
            if (n.length > e[0].length && n[$ - e[0].length .. $] == e[0]) return e[1];
        declared = declared.toLower;
        if (declared.length && declared.length < 100 && !declared.canFind("html") && !declared.canFind("svg")
            && !declared.canFind("javascript") && !declared.canFind("xml"))
            return declared;
        return "application/octet-stream";
    }
}
