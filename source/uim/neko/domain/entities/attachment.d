module uim.neko.domain.entities.attachment;

/// Stored file. issueId 0 = project file (not attached to an issue).
struct Attachment
{
    long id;
    long projectId;
    long issueId;
    string name;          // sanitized original file name
    string contentType;
    long size;
    string storageKey;    // key in the blob storage (never shown to clients)
    string uploadedBy;
    string created;
}
