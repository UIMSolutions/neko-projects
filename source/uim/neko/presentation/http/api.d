module uim.neko.presentation.http.api;

import std.algorithm : startsWith;
import std.array : split;
import std.conv : to;
import std.file : mkdirRecurse, readFile = read, writeFile = write;
import std.format : format;
import std.path : absolutePath, buildPath;
import std.string : indexOf;
import vibe.data.json;
import vibe.http.router;
import vibe.http.server;
import uim.neko.domain;
import uim.neko.application;
import uim.neko.infrastructure.security.throttle;
import uim.neko.presentation.http.context;

/// Everything the REST adapter needs (built by the composition root in app.d)
struct ApiServices
{
    AuthService auth;
    RoleService roles;
    ProjectService projects;
    IssueService issues;
    EpicService epics;
    LinkService links;
    TransferService transfer;
    DashboardService dashboard;
    ReportService reports;
    FileService files;
    RemoveProjectUseCase removeProject;
    RemoveIssueUseCase removeIssue;
    RemoveUserUseCase removeUser;
    LoginThrottle throttle;
    string exportDir;
    string defaultLanguage;
}

/// Lenient deserialization: missing or null fields keep their default value (vibe's deserializeJson requires all
/// fields). Works recursively for nested structs and arrays of structs (e.g. older export files without new fields).
private T fromJson(T)(Json j)
{
    import std.traits : FieldNameTuple, isSomeString;
    import std.range : ElementType;
    static if (is(T == struct))
    {
        T v;
        if (j.type != Json.Type.object) throw new ValidationException("err.badRequest");
        foreach (name; FieldNameTuple!T)
        {
            auto f = j[name];
            if (f.type != Json.Type.undefined && f.type != Json.Type.null_)
                __traits(getMember, v, name) = fromJson!(typeof(__traits(getMember, v, name)))(f);
        }
        return v;
    }
    else static if (is(T == E[], E) && is(E == struct))
    {
        if (j.type != Json.Type.array) throw new ValidationException("err.badRequest");
        T r;
        foreach (e; j) r ~= fromJson!E(e);
        return r;
    }
    else return deserializeJson!T(j);
}

/// User as shown in the administration, with the number of open issues they are responsible for
private struct UserView { long id; string name; string fullName; string email; string role; bool active; long openIssues; }

private long idParam(HTTPServerRequest req, string name = "id") { return req.params[name].to!long; }
private long queryLong(HTTPServerRequest req, string name, long def = 0) { return req.query.get(name, def.to!string).to!long; }
private bool dryRun(HTTPServerRequest req) { return req.query.get("dry", "0") == "1"; }

private void noContent(HTTPServerResponse res)
{
    res.statusCode = 204;
    res.writeVoidBody();
}

private void created(T)(HTTPServerResponse res, T body_)
{
    res.statusCode = 201;
    res.writeJsonBody(body_);
}

/// RFC 5987 encoding for Content-Disposition (UTF-8 file names)
private string rfc5987(string s)
{
    string o;
    foreach (ubyte c; cast(const(ubyte)[]) s)
    {
        if ((c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || (c >= '0' && c <= '9') || c == '.' || c == '-' || c == '_')
            o ~= cast(char) c;
        else o ~= format("%%%02X", c);
    }
    return o;
}

/// Translates a stored notification "key|arg1|arg2" (older rows contain plain text)
private string notificationText(string lang, string raw)
{
    if (!raw.startsWith("notify.") || raw.indexOf('|') < 0) return raw;
    auto parts = raw.split("|");
    return tr(lang, parts[0], parts[1 .. $]);
}

/// Driving adapter: REST/JSON with session login and permission checks
void registerApi(URLRouter r, ApiServices s)
{
    auto f = new RouteFactory(s.auth, s.roles, s.defaultLanguage);
    alias P = Permission;

    // ---- Login (no session needed)
    r.post("/api/login", f.open((req, res) {
        auto j = req.json;
        auto name = j["name"].get!string;
        if (s.throttle.locked(name)) throw new AuthException("err.login.locked");
        User u;
        try u = s.auth.login(name, j["password"].get!string);
        catch (AuthException e) { s.throttle.failure(name); throw e; }
        s.throttle.success(name);
        auto session = res.startSession();
        session.set("user", u.name);
        res.writeJsonBody(u);
    }));
    r.post("/api/logout", f.open((req, res) {
        if (req.session) res.terminateSession();
        noContent(res);
    }));

    // ---- Account
    r.get("/api/me", f.secured("", (req, res, ref ctx) {
        auto j = Json.emptyObject;
        j["name"] = ctx.user;
        j["role"] = ctx.role;
        User u;
        if (s.auth.find(ctx.user, u)) j["fullName"] = u.fullName;
        j["permissions"] = serializeToJson(ctx.permissions);
        j["maxUploadMB"] = s.files.maxUploadBytes / (1024 * 1024);
        res.writeJsonBody(j);
    }));
    r.post("/api/me/password", f.secured("", (req, res, ref ctx) {
        auto j = req.json;
        s.auth.changePassword(ctx.user, j["oldPassword"].get!string, j["newPassword"].get!string);
        noContent(res);
    }));
    r.get("/api/users/names", f.secured("", (req, res, ref ctx) { res.writeJsonBody(s.auth.names()); }));
    // Active users for the selection of the responsible user (no e-mail addresses)
    r.get("/api/users/directory", f.secured("", (req, res, ref ctx) {
        Json[] list;
        foreach (u; s.auth.people())
        {
            auto j = Json.emptyObject;
            j["name"] = u.name;
            j["fullName"] = u.fullName;
            list ~= j;
        }
        res.writeJsonBody(list);
    }));
    // Same identity and visibility as /api/me/issues. No arbitrary user or project selection.
    r.get("/api/me/calendar", f.secured("", (req, res, ref ctx) {
        struct Entry { string key, title, startDate, dueDate; }
        Entry[] entries;
        foreach (issue; s.issues.assignedTo(ctx.user, true))
            if (issue.startDate.length || issue.dueDate.length)
                entries ~= Entry(issue.key, issue.title, issue.startDate, issue.dueDate);
        res.headers["Cache-Control"] = "private, no-store";
        res.headers["X-Content-Type-Options"] = "nosniff";
        res.writeJsonBody(entries.length ? serializeToJson(entries) : Json.emptyArray);
    }));
    r.get("/api/me/issues", f.secured("", (req, res, ref ctx) { res.writeJsonBody(s.issues.assignedTo(ctx.user, true)); }));

    // ---- Projects
    r.get("/api/projects", f.secured("", (req, res, ref ctx) { res.writeJsonBody(s.projects.listProjects()); }));
    r.post("/api/projects", f.secured(P.projectManage, (req, res, ref ctx) {
        created(res, s.projects.createProject(fromJson!Project(req.json)));
    }));
    r.put("/api/projects/:pid", f.secured(P.projectManage, (req, res, ref ctx) {
        res.writeJsonBody(s.projects.renameProject(idParam(req, "pid"), req.json["name"].get!string));
    }));
    r.delete_("/api/projects/:pid", f.secured(P.projectManage, (req, res, ref ctx) {
        s.removeProject.execute(idParam(req, "pid"));
        noContent(res);
    }));

    // ---- Sprints
    r.get("/api/projects/:pid/sprints", f.secured("", (req, res, ref ctx) {
        res.writeJsonBody(s.projects.listSprints(idParam(req, "pid")));
    }));
    r.post("/api/projects/:pid/sprints", f.secured(P.sprintManage, (req, res, ref ctx) {
        created(res, s.projects.createSprint(idParam(req, "pid"), req.json["name"].get!string));
    }));
    r.post("/api/sprints/:id/start", f.secured(P.sprintManage, (req, res, ref ctx) {
        res.writeJsonBody(s.projects.startSprint(idParam(req)));
    }));
    r.post("/api/sprints/:id/complete", f.secured(P.sprintManage, (req, res, ref ctx) {
        res.writeJsonBody(s.projects.completeSprint(idParam(req)));
    }));

    // ---- Boards
    r.get("/api/boards", f.secured("", (req, res, ref ctx) { res.writeJsonBody(s.projects.listBoards()); }));
    r.post("/api/projects/:pid/boards", f.secured(P.projectManage, (req, res, ref ctx) {
        auto j = req.json;
        created(res, s.projects.createBoard(idParam(req, "pid"), j["name"].get!string, j["type"].get!string));
    }));
    r.put("/api/boards/:id", f.secured(P.projectManage, (req, res, ref ctx) {
        auto j = req.json;
        res.writeJsonBody(s.projects.updateBoard(idParam(req), j["name"].get!string, j["type"].get!string));
    }));
    r.delete_("/api/boards/:id", f.secured(P.projectManage, (req, res, ref ctx) {
        s.projects.removeBoard(idParam(req));
        noContent(res);
    }));

    // ---- Issues
    r.get("/api/projects/:pid/issues", f.secured("", (req, res, ref ctx) {
        res.writeJsonBody(s.issues.list(idParam(req, "pid")));
    }));
    r.post("/api/projects/:pid/issues", f.secured(P.issueCreate, (req, res, ref ctx) {
        created(res, s.issues.create(idParam(req, "pid"), fromJson!Issue(req.json), ctx.user));
    }));
    r.put("/api/issues/:id", f.secured(P.issueEdit, (req, res, ref ctx) {
        res.writeJsonBody(s.issues.update(idParam(req), fromJson!Issue(req.json), ctx.user));
    }));
    r.put("/api/issues/:id/schedule", f.secured(P.issueEdit, (req, res, ref ctx) {
        auto j = req.json;
        res.writeJsonBody(s.issues.schedule(idParam(req), j["startDate"].opt!string(""), j["dueDate"].opt!string("")));
    }));
    r.put("/api/issues/:id/status", f.secured(P.issueEdit, (req, res, ref ctx) {
        res.writeJsonBody(s.issues.move(idParam(req), req.json["status"].get!string.to!Status));
    }));
    r.delete_("/api/issues/:id", f.secured(P.issueDelete, (req, res, ref ctx) {
        s.removeIssue.execute(idParam(req));
        noContent(res);
    }));

    // ---- Comments
    r.get("/api/issues/:id/comments", f.secured("", (req, res, ref ctx) { res.writeJsonBody(s.issues.commentsOf(idParam(req))); }));
    r.post("/api/issues/:id/comments", f.secured(P.commentCreate, (req, res, ref ctx) {
        created(res, s.issues.addComment(idParam(req), ctx.user, req.json["text"].get!string));
    }));

    // ---- Links
    r.get("/api/projects/:pid/links", f.secured("", (req, res, ref ctx) { res.writeJsonBody(s.links.ofProject(idParam(req, "pid"))); }));
    r.get("/api/issues/:id/links", f.secured("", (req, res, ref ctx) { res.writeJsonBody(s.links.ofIssue(idParam(req))); }));
    r.post("/api/issues/:id/links", f.secured(P.linkManage, (req, res, ref ctx) {
        auto j = req.json;
        created(res, s.links.add(idParam(req), j["toId"].get!long, j["type"].get!string));
    }));
    r.delete_("/api/links/:id", f.secured(P.linkManage, (req, res, ref ctx) {
        s.links.remove(idParam(req));
        noContent(res);
    }));

    // ---- Epics
    r.get("/api/projects/:pid/epics", f.secured("", (req, res, ref ctx) { res.writeJsonBody(s.epics.list(idParam(req, "pid"))); }));
    r.post("/api/projects/:pid/epics", f.secured(P.epicManage, (req, res, ref ctx) {
        created(res, s.epics.create(idParam(req, "pid"), fromJson!Epic(req.json)));
    }));
    r.put("/api/epics/:id", f.secured(P.epicManage, (req, res, ref ctx) {
        res.writeJsonBody(s.epics.update(idParam(req), fromJson!Epic(req.json)));
    }));
    r.delete_("/api/epics/:id", f.secured(P.epicManage, (req, res, ref ctx) {
        s.epics.remove(idParam(req));
        noContent(res);
    }));

    // ---- Dashboard
    r.get("/api/projects/:pid/dashboard", f.secured("", (req, res, ref ctx) {
        res.writeJsonBody(s.dashboard.dashboard(idParam(req, "pid")));
    }));
    r.get("/api/sprints/:id/burndown", f.secured("", (req, res, ref ctx) {
        res.writeJsonBody(s.dashboard.burndown(idParam(req), req.query.get("points", "0") == "1"));
    }));

    // ---- Files (project files and issue attachments)
    r.get("/api/projects/:pid/files", f.secured(P.fileView, (req, res, ref ctx) {
        res.writeJsonBody(AttachmentDto.of(s.files.list(idParam(req, "pid"), queryLong(req, "issue", -1))));
    }));
    r.get("/api/projects/:pid/files/usage", f.secured(P.fileView, (req, res, ref ctx) {
        long count, bytes;
        s.files.usage(idParam(req, "pid"), count, bytes);
        res.writeJsonBody(["count": count, "bytes": bytes, "maxUploadBytes": s.files.maxUploadBytes]);
    }));
    r.post("/api/projects/:pid/files", f.secured(P.fileUpload, (req, res, ref ctx) {
        auto fp = "file" in req.files;
        if (fp is null) throw new ValidationException("err.file.missing");
        auto data = cast(ubyte[]) readFile(fp.tempPath.toString());
        auto issueId = req.form.get("issue", "0").to!long;
        created(res, AttachmentDto.of(s.files.upload(idParam(req, "pid"), issueId, fp.filename.name,
            fp.headers.get("Content-Type", ""), data, ctx.user)));
    }));
    r.get("/api/files/:id", f.secured(P.fileView, (req, res, ref ctx) {
        auto a = s.files.get(idParam(req));
        auto data = s.files.content(a);
        bool inline = req.query.get("inline", "0") == "1" && FileService.inlineSafe(a.contentType);
        res.headers["Content-Disposition"] = (inline ? "inline" : "attachment") ~ "; filename*=UTF-8''" ~ rfc5987(a.name);
        res.headers["X-Content-Type-Options"] = "nosniff";
        res.headers["Content-Security-Policy"] = "default-src 'none'; img-src 'self'; style-src 'unsafe-inline'; sandbox";
        res.headers["Cache-Control"] = "private, max-age=0";
        res.writeBody(data, inline ? a.contentType : "application/octet-stream");
    }));
    r.delete_("/api/files/:id", f.secured(P.fileDelete, (req, res, ref ctx) {
        s.files.remove(idParam(req));
        noContent(res);
    }));

    // ---- Export
    r.get("/api/export/json", f.secured(P.dataExport, (req, res, ref ctx) {
        auto pid = queryLong(req, "project");
        if (pid == 0) ctx.require(P.dataAdmin);
        res.writeJsonBody(s.transfer.exportProjects(pid));
    }));
    r.get("/api/export/csv", f.secured(P.dataExport, (req, res, ref ctx) {
        res.writeBody(s.transfer.issuesCsv(queryLong(req, "project")), 200, "text/csv; charset=utf-8");
    }));
    r.get("/api/export/md", f.secured(P.dataExport, (req, res, ref ctx) {
        res.writeBody(s.reports.markdown(queryLong(req, "project"), ctx.lang), 200, "text/markdown; charset=utf-8");
    }));
    r.get("/api/export/html", f.secured(P.dataExport, (req, res, ref ctx) {
        res.writeBody(s.reports.html(queryLong(req, "project"), ctx.lang), 200, "text/html; charset=utf-8");
    }));
    r.get("/api/export/xlsx", f.secured(P.dataExport, (req, res, ref ctx) {
        res.writeBody(s.reports.xlsx(queryLong(req, "project"), ctx.lang), 200,
            "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet");
    }));
    r.post("/api/export/save-xlsx", f.secured(P.dataAdmin, (req, res, ref ctx) {
        auto pid = req.json["project"].get!long;
        mkdirRecurse(s.exportDir);
        auto path = buildPath(s.exportDir, safeFileName(s.reports.fileBase(pid) ~ "-issues.xlsx", "export.xlsx"));
        writeFile(path, s.reports.xlsx(pid, ctx.lang));
        res.writeJsonBody(["path": absolutePath(path)]);
    }));
    r.post("/api/export/save", f.secured(P.dataAdmin, (req, res, ref ctx) {
        auto j = req.json;
        auto name = safeFileName(j["name"].get!string, "export.txt");
        auto content = j["content"].get!string;
        if (name.length > 4 && name[$ - 4 .. $] == ".csv" && !content.startsWith("\uFEFF")) content = "\uFEFF" ~ content;
        mkdirRecurse(s.exportDir);
        auto path = buildPath(s.exportDir, name);
        writeFile(path, content);
        res.writeJsonBody(["path": absolutePath(path)]);
    }));

    // ---- Import
    r.post("/api/import/json", f.secured(P.dataAdmin, (req, res, ref ctx) {
        ctx.require(P.projectManage);
        res.writeJsonBody(s.transfer.importFile(fromJson!ExportFile(req.json), dryRun(req), ctx.user));
    }));
    r.post("/api/projects/:pid/import/csv", f.secured(P.dataImport, (req, res, ref ctx) {
        ctx.require(P.issueCreate);
        auto result = s.transfer.importCsv(idParam(req, "pid"), req.json["csv"].get!string, dryRun(req), ctx.user);
        auto j = Json.emptyObject;
        j["imported"] = result.imported;
        j["dryRun"] = result.dryRun;
        j["preview"] = serializeToJson(result.preview);
        string[] warnings;
        foreach (w; result.warnings)
            warnings ~= tr(ctx.lang, "csv.line", [w.line.to!string]) ~ ": " ~ tr(ctx.lang, w.code, [w.arg]);
        j["errors"] = serializeToJson(warnings);
        res.writeJsonBody(j);
    }));

    // ---- Search & notifications
    r.get("/api/search", f.secured("", (req, res, ref ctx) {
        SearchQuery sq;
        sq.q = req.query.get("q", "");
        sq.projectId = queryLong(req, "project");
        sq.type = req.query.get("type", "");
        sq.priority = req.query.get("priority", "");
        sq.status = req.query.get("status", "");
        sq.assignee = req.query.get("assignee", "");
        sq.inComments = req.query.get("comments", "0") == "1";
        sq.limit = req.query.get("limit", "20").to!int;
        res.writeJsonBody(s.issues.search(sq));
    }));
    r.get("/api/notifications", f.secured("", (req, res, ref ctx) {
        auto list = s.issues.notifications(ctx.user);
        foreach (ref n; list) n.text = notificationText(ctx.lang, n.text);
        res.writeJsonBody(list);
    }));
    r.post("/api/notifications/:id/read", f.secured("", (req, res, ref ctx) {
        s.issues.markRead(ctx.user, idParam(req));
        noContent(res);
    }));

    // ---- Users (user.manage)
    r.get("/api/users", f.secured(P.userManage, (req, res, ref ctx) {
        UserView[] list;
        foreach (u; s.auth.list())
            list ~= UserView(u.id, u.name, u.fullName, u.email, u.role, u.active, s.issues.assignedTo(u.name, true).length);
        res.writeJsonBody(list);
    }));
    r.post("/api/users", f.secured(P.userManage, (req, res, ref ctx) {
        auto j = req.json;
        created(res, s.auth.create(j["name"].get!string, j["password"].get!string, j["role"].get!string,
            j["fullName"].opt!string(""), j["email"].opt!string("")));
    }));
    r.put("/api/users/:id", f.secured(P.userManage, (req, res, ref ctx) {
        auto j = req.json;
        res.writeJsonBody(s.auth.updateProfile(idParam(req), j["fullName"].opt!string(""), j["email"].opt!string(""),
            j["active"].opt!bool(true), ctx.user));
    }));
    r.get("/api/users/:id/issues", f.secured(P.userManage, (req, res, ref ctx) {
        res.writeJsonBody(s.issues.assignedTo(s.auth.userById(idParam(req)).name, req.query.get("all", "0") != "1"));
    }));
    r.post("/api/users/:id/reassign", f.secured(P.userManage, (req, res, ref ctx) {
        auto from = s.auth.userById(idParam(req)).name;
        res.writeJsonBody(["moved": s.issues.reassignOpen(from, req.json["to"].get!string, ctx.user)]);
    }));
    r.put("/api/users/:id/role", f.secured(P.userManage, (req, res, ref ctx) {
        res.writeJsonBody(s.auth.setRole(idParam(req), req.json["role"].get!string, ctx.user));
    }));
    r.post("/api/users/:id/password", f.secured(P.userManage, (req, res, ref ctx) {
        s.auth.resetPassword(idParam(req), req.json["password"].get!string);
        noContent(res);
    }));
    r.delete_("/api/users/:id", f.secured(P.userManage, (req, res, ref ctx) {
        s.removeUser.execute(idParam(req), ctx.user);
        noContent(res);
    }));

    // ---- Roles & rights (role.manage; reading also for user.manage, to assign roles)
    r.get("/api/permissions", f.secured("", (req, res, ref ctx) { res.writeJsonBody(allPermissions); }));
    r.get("/api/roles", f.secured("", (req, res, ref ctx) {
        if (!ctx.can(P.roleManage)) ctx.require(P.userManage);
        auto list = s.roles.list();
        foreach (ref role; list)
            if (role.description.startsWith("role.desc.")) role.description = tr(ctx.lang, role.description);
        res.writeJsonBody(list);
    }));
    r.post("/api/roles", f.secured(P.roleManage, (req, res, ref ctx) {
        auto j = req.json;
        created(res, s.roles.create(j["name"].get!string, j["description"].opt!string(""),
            deserializeJson!(string[])(j["permissions"])));
    }));
    r.put("/api/roles/:id", f.secured(P.roleManage, (req, res, ref ctx) {
        auto j = req.json;
        res.writeJsonBody(s.roles.update(idParam(req), j["description"].opt!string(""),
            deserializeJson!(string[])(j["permissions"])));
    }));
    r.delete_("/api/roles/:id", f.secured(P.roleManage, (req, res, ref ctx) {
        s.roles.remove(idParam(req));
        noContent(res);
    }));

    // Unknown API route
    r.any("/api/*", f.open((req, res) { sendError(res, 404, "Not found"); }));
}
