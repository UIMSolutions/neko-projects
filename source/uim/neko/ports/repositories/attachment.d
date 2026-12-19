module uim.neko.ports.repositories.attachment;

import uim.neko.domain;

/// Driven port: metadata of stored files
interface AttachmentRepository
{
    /// issueId < 0: all files of the project; 0: project files only; > 0: files of that issue
    Attachment[] attachmentsOf(long projectId, long issueId = -1);
    bool getAttachment(long id, out Attachment a);
    Attachment addAttachment(Attachment a);
    bool removeAttachment(long id);
    /// Number of files and bytes of a project
    void usage(long projectId, out long count, out long bytes);
}
