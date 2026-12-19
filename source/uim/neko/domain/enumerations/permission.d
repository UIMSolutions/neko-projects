module uim.neko.domain.enumerations.permission;

import std.algorithm : canFind;

/// Individual rights. A role is a named set of these strings.
enum Permission : string
{
    projectManage  = "project.manage",   // create, rename, delete projects and boards
    sprintManage   = "sprint.manage",    // create, start, complete sprints
    issueCreate    = "issue.create",
    issueEdit      = "issue.edit",
    issueDelete    = "issue.delete",
    commentCreate  = "comment.create",
    epicManage     = "epic.manage",
    linkManage     = "link.manage",
    fileView       = "file.view",
    fileUpload     = "file.upload",
    fileDelete     = "file.delete",
    dataExport     = "data.export",      // export of a single project
    dataImport     = "data.import",      // CSV import into a project
    dataAdmin      = "data.admin",       // export all, JSON import, save on server
    userManage     = "user.manage",
    roleManage     = "role.manage",
}

/// All rights in a stable display order
immutable string[] allPermissions = [
    Permission.projectManage, Permission.sprintManage,
    Permission.issueCreate, Permission.issueEdit, Permission.issueDelete, Permission.commentCreate,
    Permission.epicManage, Permission.linkManage,
    Permission.fileView, Permission.fileUpload, Permission.fileDelete,
    Permission.dataExport, Permission.dataImport, Permission.dataAdmin,
    Permission.userManage, Permission.roleManage,
];

bool isPermission(string p) { return allPermissions.canFind(p); }

/// Names of the built-in roles
enum BuiltinRole : string { admin = "admin", user = "user", viewer = "viewer" }
