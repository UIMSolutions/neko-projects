module uim.neko.presentation.web.pages;

import vibe.http.router;
import vibe.http.server;
import vibe.http.fileserver;
import uim.neko.presentation.http.context : requestLanguage;

/// Server-side rendered shell (Diet template views/index.dt, tabler.io); the views are filled by public/js/app.js
void registerWeb(URLRouter r, string publicDir, string defaultLanguage)
{
    r.get("/", (HTTPServerRequest req, HTTPServerResponse res) @trusted {
        string lang = requestLanguage(req, defaultLanguage);
        res.headers["Cache-Control"] = "no-cache";
        res.headers["X-Content-Type-Options"] = "nosniff";
        res.headers["Referrer-Policy"] = "same-origin";
        res.render!("index.dt", lang);
    });
    auto fs = new HTTPFileServerSettings;
    fs.maxAge = 0.seconds;
    r.get("*", serveStaticFiles(publicDir ~ "/", fs));
}

private import core.time : seconds;
