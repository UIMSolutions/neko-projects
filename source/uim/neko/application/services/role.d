module uim.neko.application.services.role;

import std.algorithm : canFind, sort, uniq;
import std.array : array;
import std.string : strip;
import uim.neko.domain;
import uim.neko.ports;

/// Role and rights management (RBAC)
class RoleService
{
    private RoleRepository roles;

    this(RoleRepository r) { roles = r; }

    /// Default rights of the built-in roles
    static string[] defaults(string name)
    {
        with (Permission) switch (name)
        {
            case BuiltinRole.admin: return allPermissions.dup;
            case BuiltinRole.user:
                return [sprintManage, issueCreate, issueEdit, issueDelete, commentCreate, epicManage, linkManage,
                        fileView, fileUpload, fileDelete, dataExport, dataImport];
            case BuiltinRole.viewer: return [fileView, dataExport];
            default: return [];
        }
    }

    /// Creates missing built-in roles (first start and upgrade of older databases)
    void ensureBuiltins()
    {
        static immutable string[2][3] builtins = [
            [BuiltinRole.admin, "role.desc.admin"],
            [BuiltinRole.user, "role.desc.user"],
            [BuiltinRole.viewer, "role.desc.viewer"]];
        foreach (b; builtins)
        {
            Role r;
            if (roles.findRole(b[0], r))
            {
                // admin always holds every right, also rights added in newer versions
                if (b[0] == BuiltinRole.admin && r.permissions.length != allPermissions.length)
                {
                    r.permissions = allPermissions.dup;
                    roles.updateRole(r);
                }
                continue;
            }
            roles.addRole(Role(0, b[0], b[1], defaults(b[0]), true));
        }
    }

    Role[] list() { return roles.roles(); }

    private static string[] clean(string[] perms)
    {
        foreach (p; perms)
            if (!isPermission(p)) throw new ValidationException("err.role.permission", [p]);
        auto r = perms.dup;
        r.sort();
        return r.uniq.array;
    }

    Role create(string name, string description, string[] perms)
    {
        name = need(name, "field.name");
        if (!validRoleName(name)) throw new ValidationException("err.role.name");
        Role existing;
        if (roles.findRole(name, existing)) throw new ValidationException("err.role.exists", [name]);
        return roles.addRole(Role(0, name, description.strip, clean(perms), false));
    }

    Role update(long id, string description, string[] perms)
    {
        Role r;
        if (!roles.getRole(id, r)) throw new NotFoundException("err.role.notFound");
        r.description = description.strip;
        if (r.name == BuiltinRole.admin)
        {
            if (clean(perms).length != allPermissions.length) throw new ValidationException("err.role.adminFixed");
        }
        else r.permissions = clean(perms);
        roles.updateRole(r);
        return r;
    }

    void remove(long id)
    {
        Role r;
        if (!roles.getRole(id, r)) throw new NotFoundException("err.role.notFound");
        if (r.builtin) throw new ValidationException("err.role.builtin");
        if (roles.usersWithRole(r.name) > 0) throw new ValidationException("err.role.inUse");
        roles.removeRole(id);
    }

    /// Rights of a role (unknown role: none). admin always has all rights.
    string[] permissionsOf(string roleName)
    {
        if (roleName == BuiltinRole.admin) return allPermissions.dup;
        Role r;
        return roles.findRole(roleName, r) ? r.permissions : [];
    }

    bool can(string roleName, string permission) { return permissionsOf(roleName).canFind(permission); }

    /// Throws ForbiddenException if the role lacks the permission
    void authorize(string roleName, string permission)
    {
        if (!can(roleName, permission)) throw new ForbiddenException("err.forbidden", [permission]);
    }
}
