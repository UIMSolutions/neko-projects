module services_test;

import std.algorithm : canFind;
import std.exception : assertThrown;
import uim.neko.domain;
import uim.neko.application;
import uim.neko.infrastructure.security.password;
import uim.neko.persistence;

private struct Fixture
{
    SqliteStore store;
    RoleService roles;
    AuthService auth;
    ProjectService projects;
    IssueService issues;
    FileService files;
    MemoryBlobStorage blobs;
}

private Fixture fixture()
{
    Fixture f;
    f.store = new SqliteStore(":memory:");
    scope(failure) f.store.close();
    f.roles = new RoleService(f.store);
    f.roles.ensureBuiltins();
    f.auth = new AuthService(f.store, f.store, new Sha256PasswordHasher);
    f.projects = new ProjectService(f.store, f.store, f.store, f.store, f.store);
    f.issues = new IssueService(f.store, f.store, f.store, f.store, f.store, f.store, f.store, f.store);
    f.blobs = new MemoryBlobStorage;
    f.files = new FileService(f.store, f.blobs, f.store, f.store, 1024);
    return f;
}

unittest // built-in roles and permission checks
{
    auto f = fixture();
    scope(exit) f.store.close();
    assert(f.roles.can("admin", Permission.roleManage));
    assert(f.roles.can("user", Permission.issueCreate));
    assert(!f.roles.can("user", Permission.userManage));
    assert(!f.roles.can("viewer", Permission.issueEdit));
    assert(f.roles.can("viewer", Permission.fileView));
    assertThrown!ForbiddenException(f.roles.authorize("viewer", Permission.fileUpload));
    assertThrown!ValidationException(f.roles.remove(f.roles.list()[0].id));   // built-in
}

unittest // custom roles: create, validate, in use
{
    auto f = fixture();
    scope(exit) f.store.close();
    auto r = f.roles.create("qa", "Testers", ["issue.create", "file.view", "issue.create"]);
    assert(r.permissions == ["file.view", "issue.create"]);
    assertThrown!ValidationException(f.roles.create("QA!", "", []));
    assertThrown!ValidationException(f.roles.create("bad", "", ["nope.nope"]));
    f.auth.ensureAdmin();
    auto u = f.auth.create("tina", "secret123", "qa");
    assertThrown!ValidationException(f.roles.remove(r.id));                 // in use
    f.auth.setRole(u.id, "viewer", "admin");
    f.roles.remove(r.id);
}

unittest // lockout protection
{
    auto f = fixture();
    scope(exit) f.store.close();
    assert(f.auth.ensureAdmin().length > 0);
    assert(f.auth.ensureAdmin() is null);
    User admin;
    assert(f.auth.find("admin", admin));
    assertThrown!ValidationException(f.auth.setRole(admin.id, "user", "someoneElse"));  // last admin
    assertThrown!ValidationException(f.auth.remove(admin.id, "admin"));                 // self
    assertThrown!ValidationException(f.auth.create("x", "short", "user"));
    assertThrown!ValidationException(f.auth.create("y", "longenough", "ghost"));
}

unittest // file storage: upload, limits, type safety, cascade on issue/project removal
{
    auto f = fixture();
    scope(exit) f.store.close();
    auto p = f.projects.createProject(Project(0, "TST", "Test"));
    f.auth.ensureAdmin();
    Issue i;
    i.title = "With file";
    i.assignee = "admin";
    auto saved = f.issues.create(p.id, i, "me");

    auto a = f.files.upload(p.id, saved.id, "../../etc/passwd.txt", "text/plain", cast(ubyte[]) "hi", "me");
    assert(a.name == "passwd.txt");
    assert(f.files.content(a) == cast(ubyte[]) "hi");
    auto svg = f.files.upload(p.id, 0, "x.svg", "image/svg+xml", cast(ubyte[]) "<svg/>", "me");
    assert(svg.contentType == "application/octet-stream");
    assert(!FileService.inlineSafe(svg.contentType));
    assertThrown!ValidationException(f.files.upload(p.id, 0, "big.bin", "", new ubyte[2048], "me"));
    assertThrown!ValidationException(f.files.upload(p.id, 0, "empty.txt", "", [], "me"));
    assertThrown!ValidationException(f.files.upload(p.id, 999, "a.txt", "", cast(ubyte[]) "x", "me"));
    assert(f.files.list(p.id).length == 2);
    assert(f.files.list(p.id, saved.id).length == 1);

    new RemoveIssueUseCase(f.issues, f.files).execute(saved.id);
    assert(f.files.list(p.id).length == 1);
    assert(!f.blobs.exists(a.storageKey));

    new RemoveProjectUseCase(f.projects, f.files).execute(p.id);
    assert(!f.blobs.exists(svg.storageKey));
}

unittest // translated business errors
{
    auto f = fixture();
    scope(exit) f.store.close();
    try { f.projects.createProject(Project(0, "x", "")); assert(false); }
    catch (ValidationException e)
    {
        assert(tr("de", e.msg, e.args) == "Name fehlt");
        assert(tr("en", e.msg, e.args) == "Name is required");
    }
}

unittest // every issue has exactly one active responsible user
{
    auto f = fixture();
    scope(exit) f.store.close();
    f.auth.ensureAdmin();
    auto bob = f.auth.create("bob", "secret123", "user", "Bob Builder", "bob@example.org");
    auto p = f.projects.createProject(Project(0, "RSP", "Resp"));
    Issue i;
    i.title = "No owner";
    assertThrown!ValidationException(f.issues.create(p.id, i, "admin"));     // missing
    i.assignee = "ghost";
    assertThrown!ValidationException(f.issues.create(p.id, i, "admin"));     // unknown
    i.assignee = "bob";
    auto saved = f.issues.create(p.id, i, "admin");
    assert(saved.assignee == "bob");

    // deactivated: cannot become responsible, but an unchanged assignment stays editable
    f.auth.updateProfile(bob.id, "Bob Builder", "bob@example.org", false, "admin");
    assert(!f.auth.isActive("bob"));
    assertThrown!AuthException(f.auth.login("bob", "secret123"));
    saved.title = "Renamed";
    f.issues.update(saved.id, saved, "admin");
    Issue j;
    j.title = "Another";
    j.assignee = "bob";
    assertThrown!ValidationException(f.issues.create(p.id, j, "admin"));

    // deleting needs reassignment first
    auto rm = new RemoveUserUseCase(f.auth, f.issues);
    assertThrown!ValidationException(rm.execute(bob.id, "admin"));
    assert(f.issues.reassignOpen("bob", "admin", "admin") == 1);
    rm.execute(bob.id, "admin");
    assert(f.issues.get(saved.id).assignee == "admin");
}

unittest // user profile validation and lockout
{
    auto f = fixture();
    scope(exit) f.store.close();
    f.auth.ensureAdmin();
    User admin;
    f.auth.find("admin", admin);
    assertThrown!ValidationException(f.auth.create("eve", "secret123", "user", "", "not-an-email"));
    assertThrown!ValidationException(f.auth.updateProfile(admin.id, "", "", false, "admin"));     // self
    auto a2 = f.auth.create("root2", "secret123", "admin");
    f.auth.updateProfile(admin.id, "Admin", "", false, "root2");            // another active admin exists
    assertThrown!ValidationException(f.auth.updateProfile(a2.id, "", "", false, "x"));   // last active admin
}

unittest // planned period (Gantt)
{
    auto f = fixture();
    scope(exit) f.store.close();
    f.auth.ensureAdmin();
    auto p = f.projects.createProject(Project(0, "GNT", "Gantt"));
    Issue i;
    i.title = "Planned";
    i.assignee = "admin";
    i.startDate = "2026-01-10";
    i.dueDate = "2026-01-05";
    assertThrown!ValidationException(f.issues.create(p.id, i, "admin"));     // due before start
    i.dueDate = "2026-02-30";
    assertThrown!ValidationException(f.issues.create(p.id, i, "admin"));     // no such day
    i.dueDate = "2026-01-20";
    auto s = f.issues.create(p.id, i, "admin");
    auto m = f.issues.schedule(s.id, "2026-01-12", "2026-01-22");
    assert(f.issues.get(s.id).startDate == "2026-01-12" && m.dueDate == "2026-01-22");
    f.issues.schedule(s.id, "", "");
    assert(f.issues.get(s.id).startDate == "");
}

unittest // extended issue types: persisted, CSV synonyms (incl. German), translated labels
{
    import std.conv : to;
    auto f = fixture();
    scope(exit) f.store.close();
    f.auth.ensureAdmin();
    auto p = f.projects.createProject(Project(0, "TYP", "Types"));
    foreach (t; allIssueTypes)
    {
        Issue i;
        i.title = "T " ~ t;
        i.assignee = "admin";
        i.type = t.to!IssueType;
        auto s = f.issues.create(p.id, i, "admin");
        assert(f.issues.get(s.id).type == t.to!IssueType);
        assert(tr("de", "type." ~ t) != "type." ~ t && tr("en", "type." ~ t) != "type." ~ t);
    }
    auto x = new TransferService(f.store, f.store, f.store, f.store, f.store, f.store, f.store, f.store, f.store);
    auto r = x.importCsv(p.id, "title;type;assignee\nA;Verbesserung;admin\nB;New Feature;admin\nC;Sub-task;admin\nD;Störung;admin\nE;Spike;admin\nF;Dokumentation;admin\nG;Fehler;admin\n", false, "admin");
    assert(r.imported == 7 && r.warnings.length == 0);
    string[string] got;
    foreach (i; f.store.issuesOf(p.id)) got[i.title] = i.type.to!string;
    assert(got["A"] == "improvement" && got["B"] == "feature" && got["C"] == "subtask" && got["D"] == "incident"
        && got["E"] == "spike" && got["F"] == "documentation" && got["G"] == "bug");
}
