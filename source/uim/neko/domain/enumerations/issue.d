module uim.neko.domain.enumerations.issue;

// String-valued, so that JSON carries the names ("story", "high", "inprogress") instead of ordinals
enum IssueType : string
{
    story = "story",                 // user story
    feature = "feature",             // new feature
    improvement = "improvement",     // improvement of an existing feature
    task = "task",
    subtask = "subtask",
    bug = "bug",
    incident = "incident",           // production incident / disruption
    spike = "spike",                 // research / proof of concept
    documentation = "documentation"
}
enum Priority : string { low = "low", medium = "medium", high = "high" }
enum Status : string { todo = "todo", inprogress = "inprogress", done = "done" }

/// All issue types in display order
immutable string[] allIssueTypes = ["story", "feature", "improvement", "task", "subtask", "bug", "incident", "spike", "documentation"];
