module uim.neko.application.dtos.transfer;

import uim.neko.domain;

// ---- Exchange format (JSON)
struct ExportComment { string author; string text; string created; }
struct ExportIssue
{
    long id;
    long sprintId;
    string title;
    string description;
    IssueType type = IssueType.task;
    Priority priority = Priority.medium;
    Status status = Status.todo;
    string assignee;
    int points;
    long epicId;
    string startDate;
    string dueDate;
    ExportComment[] comments;
}
struct ExportEpic { long id; string name; string description; string color; string status; }
struct ExportLink { long fromId; long toId; string type; }
struct ExportSprint { long id; string name; string state; }
struct ExportBoard { string name; string type; }
struct ExportProject
{
    string key;
    string name;
    ExportBoard[] boards;
    ExportSprint[] sprints;
    ExportEpic[] epics;
    ExportIssue[] issues;
    ExportLink[] links;
}
struct ExportFile { string app; int formatVersion; ExportProject[] projects; }

struct ImportResult { int projects; int boards; int sprints; int epics; int issues; int links; int comments; bool dryRun; }
/// Warning of a CSV import: line number, message key, optional argument
struct CsvWarning { int line; string code; string arg; }
struct CsvImportResult { int imported; bool dryRun; CsvWarning[] warnings; string[] preview; }

/// Attachment as seen by clients (without the internal storage key)
struct AttachmentDto
{
    long id;
    long projectId;
    long issueId;
    string name;
    string contentType;
    long size;
    string uploadedBy;
    string created;

    static AttachmentDto of(Attachment a)
    {
        return AttachmentDto(a.id, a.projectId, a.issueId, a.name, a.contentType, a.size, a.uploadedBy, a.created);
    }

    static AttachmentDto[] of(Attachment[] list)
    {
        AttachmentDto[] r;
        foreach (a; list) r ~= of(a);
        return r;
    }
}
