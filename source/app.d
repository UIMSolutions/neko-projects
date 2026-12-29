module app;

import core.thread;
import core.time;
import std.conv : to;
import std.stdio : writeln;
import std.string : toStringz;
import vibe.core.core : runEventLoop;
import vibe.core.log;
import vibe.http.router;
import vibe.http.server;
import vibe.http.session;
import uim.neko.application;
import uim.neko.domain : DomainException;
import uim.neko.infrastructure.configuration.config;
import uim.neko.infrastructure.logging.logger;
import uim.neko.infrastructure.security.password;
import uim.neko.infrastructure.security.throttle;
import uim.neko.persistence;
import uim.neko.ports;
import uim.neko.presentation.http.api;
import uim.neko.presentation.web.pages;

version (Headless) {}
else
{
    // Minimal bindings to the webview C library (https://github.com/webview/webview)
    extern (C) nothrow @nogc
    {
        alias webview_t = void*;
        webview_t webview_create(int debug_, void* window);
        void webview_destroy(webview_t w);
        void webview_run(webview_t w);
        void webview_set_title(webview_t w, const(char)* title);
        void webview_set_size(webview_t w, int width, int height, int hints);
        void webview_navigate(webview_t w, const(char)* url);
    }
}

/// Composition root: wires persistence -> application -> presentation (see docs/uml.md)
void main(string[] args)
{
    auto cfg = AppConfig.load();
    import std.process : environment;
    configureLogging(cfg.log.level);

    // ---- Persistence (driven adapters)
    if (migrateLegacyDatabase(cfg.database.path))
        logInfo("Renamed legacy database jira.db to %s", cfg.database.path);
    auto store = new SqliteStore(cfg.database.path);
    BlobStorage blobs;
    AttachmentRepository attachments;
    if (cfg.storage.driver == "memory")
    {
        blobs = new MemoryBlobStorage;
        attachments = new MemoryAttachmentRepository;
        logWarn("File storage: memory (files are lost on restart)");
    }
    else
    {
        blobs = new FilesystemBlobStorage(cfg.storage.path);
        attachments = store;
    }

    // ---- Application
    auto roles = new RoleService(store);
    roles.ensureBuiltins();
    auto auth = new AuthService(store, store, new Sha256PasswordHasher);
    // Recovery: neko-projects --reset-admin [password]  -> sets the admin password and exits
    if (args.length > 1 && args[1] == "--reset-admin")
    {
        try
        {
            auto pw = auth.resetAdmin("admin", args.length > 2 ? args[2] : null);
            writeln("User 'admin' (active, role admin), password: ", pw);
        }
        catch (DomainException e) { writeln("Error: ", tr("en", e.msg.idup, e.args)); }
        return;
    }
    if (auto pw = auth.ensureAdmin(envVar("ADMIN_PASSWORD")))
        writeln("=== First start: user 'admin', password '", pw, "' – please change it after login ===");
    auto projects = new ProjectService(store, store, store, store, store);
    auto issues = new IssueService(store, store, store, store, store, store, store, store);
    seedDemo(projects, issues, "admin");
    projects.ensureBoards();
    auto files = new FileService(attachments, blobs, store, store, cfg.storage.maxUploadMB * 1024 * 1024);

    ApiServices api;
    api.auth = auth;
    api.roles = roles;
    api.projects = projects;
    api.issues = issues;
    api.epics = new EpicService(store, store);
    api.links = new LinkService(store, store);
    api.transfer = new TransferService(store, store, store, store, store, store, store, store, store);
    api.dashboard = new DashboardService(store, store, store, store);
    api.reports = new ReportService(store, store, store, store);
    api.files = files;
    api.removeProject = new RemoveProjectUseCase(projects, files);
    api.removeIssue = new RemoveIssueUseCase(issues, files);
    api.removeUser = new RemoveUserUseCase(auth, issues);
    api.throttle = new LoginThrottle;
    api.exportDir = cfg.exports.path;
    api.defaultLanguage = pickLanguage(cfg.web.defaultLanguage);

    // ---- Presentation (driving adapters)
    auto router = new URLRouter;
    registerApi(router, api);
    registerWeb(router, cfg.web.publicDir, api.defaultLanguage, cfg.web.workspaceOrigin);

    auto settings = new HTTPServerSettings;
    settings.port = cfg.server.port;
    settings.bindAddresses = [cfg.server.bind];
    settings.sessionStore = new MemorySessionStore;
    settings.sessionOptions = cfg.server.secureCookie
        ? cast(SessionOption)(SessionOption.httpOnly | SessionOption.secure)
        : SessionOption.httpOnly;
    settings.maxRequestSize = cfg.server.maxRequestMB * 1024 * 1024;

    version (Headless)
    {
        listenHTTP(settings, router);
        logInfo("Neko-Projects running on http://%s:%s", cfg.server.bind, cfg.server.port);
        runEventLoop();
    }
    else
    {
        // vibe.d in a background thread, webview needs the main thread
        auto server = new Thread({
            listenHTTP(settings, router);
            runEventLoop();
        });
        server.isDaemon = true;
        server.start();
        Thread.sleep(500.msecs);

        auto w = webview_create(0, null);
        webview_set_title(w, "Neko-Projects");
        webview_set_size(w, 1400, 860, 0);
        webview_navigate(w, toStringz("http://127.0.0.1:" ~ cfg.server.port.to!string ~ "/"));
        webview_run(w);
        webview_destroy(w);
    }
}
