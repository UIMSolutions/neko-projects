module uim.neko.domain.entities.issue;

import uim.neko.domain.enumerations.issue;

struct Issue
{
    long id;
    long projectId;
    long sprintId;          // 0 = backlog
    string key;
    string title;
    string description;
    IssueType type = IssueType.task;
    Priority priority = Priority.medium;
    Status status = Status.todo;
    string assignee;
    int points;             // story points (0 = not estimated)
    long epicId;            // 0 = no epic
    string startDate;       // planned start "YYYY-MM-DD" ("" = not scheduled)
    string dueDate;         // planned end/due date "YYYY-MM-DD" ("" = not scheduled)
}

struct Comment { long id; long issueId; string author; string text; string created; }

/// Link between two issues of the same project. type: "blocks" | "relates" | "duplicates"
struct IssueLink { long id; long fromId; long toId; string type; }

/// State of an issue at a point in time (basis for burndown/velocity)
struct StatusLog { long issueId; long sprintId; string status; int points; string at; }
