module uim.neko.persistence.repositories.memory;

import std.algorithm : sort;
import std.datetime.systime : Clock;
import std.datetime.timezone : UTC;
import uim.neko.domain;
import uim.neko.ports;

/// In-memory attachment metadata (tests and storage driver "memory")
class MemoryAttachmentRepository : AttachmentRepository
{
    private Attachment[long] items;
    private long next = 1;

    Attachment[] attachmentsOf(long projectId, long issueId = -1)
    {
        Attachment[] r;
        foreach (a; items)
            if (a.projectId == projectId && (issueId < 0 || a.issueId == issueId)) r ~= a;
        r.sort!((x, y) => x.id > y.id);
        return r;
    }

    bool getAttachment(long id, out Attachment a)
    {
        if (auto p = id in items) { a = *p; return true; }
        return false;
    }

    Attachment addAttachment(Attachment a)
    {
        a.id = next++;
        auto t = Clock.currTime(UTC()).toISOExtString();
        a.created = t[0 .. 10] ~ " " ~ t[11 .. 19];
        items[a.id] = a;
        return a;
    }

    bool removeAttachment(long id) { return items.remove(id); }

    void usage(long projectId, out long count, out long bytes)
    {
        foreach (a; items) if (a.projectId == projectId) { count++; bytes += a.size; }
    }
}

/// In-memory roles (tests)
class MemoryRoleRepository : RoleRepository
{
    private Role[long] items;
    private long next = 1;
    private long delegate(string) countUsers;

    this(long delegate(string) countUsers = null) { this.countUsers = countUsers; }

    Role[] roles()
    {
        Role[] r;
        foreach (x; items) r ~= x;
        r.sort!((a, b) => a.builtin > b.builtin || (a.builtin == b.builtin && a.name < b.name));
        return r;
    }

    bool findRole(string name, out Role r)
    {
        foreach (x; items) if (x.name == name) { r = x; return true; }
        return false;
    }

    bool getRole(long id, out Role r)
    {
        if (auto p = id in items) { r = *p; return true; }
        return false;
    }

    Role addRole(Role r) { r.id = next++; items[r.id] = r; return r; }

    bool updateRole(Role r)
    {
        if ((r.id in items) is null) return false;
        items[r.id] = r;
        return true;
    }

    bool removeRole(long id) { return items.remove(id); }

    long usersWithRole(string name) { return countUsers ? countUsers(name) : 0; }
}
