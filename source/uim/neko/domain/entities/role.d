module uim.neko.domain.entities.role;

import std.algorithm : canFind;

/// Named set of permissions. Built-in roles cannot be deleted; "admin" always holds all rights.
struct Role
{
    long id;
    string name;
    string description;
    string[] permissions;
    bool builtin;

    bool has(string permission) const { return permissions.canFind(permission); }
}
