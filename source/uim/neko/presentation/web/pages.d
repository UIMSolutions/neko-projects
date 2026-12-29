module uim.neko.presentation.web.pages;

import vibe.http.router;
import vibe.http.server;
import vibe.http.fileserver;
import uim.neko.presentation.http.context : requestLanguage;

/// Server-side rendered shell (Diet template views/index.dt, tabler.io); the views are filled by public/js/app.js
void registerWeb(URLRouter r, string publicDir, string defaultLanguage, string workspaceOrigin = "")
{
    r.get("/", (HTTPServerRequest req, HTTPServerResponse res) @trusted {
        string lang = requestLanguage(req, defaultLanguage);
        res.headers["Cache-Control"] = "no-cache";
        res.headers["X-Content-Type-Options"] = "nosniff";
        res.headers["Referrer-Policy"] = "same-origin";
        res.render!("index.dt", lang);
    });
    // Fixed destinations only. Keep the shell, login and API checks at the root.
    static foreach (app; ["projects", "kanban", "todos", "gantt"])
    {
        static foreach (suffix; ["", "/"])
        {
            r.get("/apps/" ~ app ~ suffix, (HTTPServerRequest req, HTTPServerResponse res) @safe {
                res.headers["Cache-Control"] = "no-store";
                res.redirect("/?start=" ~ app);
            });
        }
    }
    r.get("/calendar", (HTTPServerRequest req, HTTPServerResponse res) @trusted {
        res.headers["Cache-Control"] = "no-store";
        res.headers["Referrer-Policy"] = "no-referrer";
        res.headers["Content-Security-Policy"] = "default-src 'none'; script-src 'self'; style-src 'self'; connect-src 'self'; base-uri 'none'; frame-ancestors "
            ~ (workspaceOrigin.length ? workspaceOrigin : "'none'");
        res.writeBody(import("calendar.html"), 200, "text/html; charset=utf-8");
    });
    auto fs = new HTTPFileServerSettings;
    fs.maxAge = 0.seconds;
    r.get("*", serveStaticFiles(publicDir ~ "/", fs));
}

private import core.time : seconds;
