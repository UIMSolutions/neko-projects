module uim.neko.infrastructure.configuration.config;

import std.conv : to;
import std.file : exists, readText;
import std.process : environment;
import vibe.data.json;

/// Environment variable NEKO_<name>; falls back to the legacy JIRA_<name> (before the rename to neko-projects)
string envVar(string name, string def = null)
{
    auto v = environment.get("NEKO_" ~ name, null);
    if (v.length) return v;
    v = environment.get("JIRA_" ~ name, null);
    return v.length ? v : def;
}

/// Before the rename the default database was jira.db. If the configured file does not exist yet but a
/// jira.db lies in the same directory, it is renamed (incl. -wal/-shm). Returns true if renamed.
bool migrateLegacyDatabase(string path)
{
    import std.file : rename;
    import std.path : buildPath, dirName;
    if (path == ":memory:" || exists(path)) return false;
    auto old = buildPath(dirName(path), "jira.db");
    if (old == path || !exists(old)) return false;
    rename(old, path);
    foreach (suf; ["-wal", "-shm"]) if (exists(old ~ suf)) rename(old ~ suf, path ~ suf);
    return true;
}

struct ServerConfig
{
    ushort port = 8080;
    string bind = "127.0.0.1";
    bool secureCookie = false;
    long maxRequestMB = 64;
}

struct DatabaseConfig { string path = "neko-projects.db"; }

struct WebConfig
{
    string workspaceOrigin;
    string publicDir = "public";
    string defaultLanguage = "en";
}

struct StorageConfig
{
    string driver = "filesystem";   // filesystem | memory
    string path = "data/files";
    long maxUploadMB = 25;
}

struct ExportConfig { string path = "exports"; }

struct LogConfig { string level = "info"; }

/// Type-safe configuration. Precedence: built-in defaults -> config file -> environment variables.
struct AppConfig
{
    ServerConfig server;
    DatabaseConfig database;
    WebConfig web;
    StorageConfig storage;
    ExportConfig exports;
    LogConfig log;

    /// Loads NEKO_CONFIG (default config/default.json, missing file = defaults) and applies environment variables
    static AppConfig load()
    {
        AppConfig c;
        auto file = envVar("CONFIG", "config/default.json");
        if (exists(file)) c.merge(parseJsonString(readText(file)));
        c.applyEnvironment();
        if (c.web.workspaceOrigin.length && !validCalendarOrigin(c.web.workspaceOrigin))
            throw new Exception("Invalid NEKO_WORKSPACE_ORIGIN");
        return c;
    }

    private void merge(Json j)
    {
        static void take(T)(Json o, string k, ref T dst)
        {
            if (o.type != Json.Type.object || o[k].type == Json.Type.undefined || o[k].type == Json.Type.null_) return;
            static if (is(T == bool)) dst = o[k].get!bool;
            else static if (is(T == string)) dst = o[k].get!string;
            else dst = o[k].to!long.to!T;
        }
        take(j["server"], "port", server.port);
        take(j["server"], "bind", server.bind);
        take(j["server"], "secureCookie", server.secureCookie);
        take(j["server"], "maxRequestMB", server.maxRequestMB);
        take(j["database"], "path", database.path);
        take(j["web"], "workspaceOrigin", web.workspaceOrigin);
        take(j["web"], "publicDir", web.publicDir);
        take(j["web"], "defaultLanguage", web.defaultLanguage);
        take(j["storage"], "driver", storage.driver);
        take(j["storage"], "path", storage.path);
        take(j["storage"], "maxUploadMB", storage.maxUploadMB);
        take(j["exports"], "path", exports.path);
        take(j["log"], "level", log.level);
    }

    private void applyEnvironment()
    {
        static void env(T)(string name, ref T dst)
        {
            auto v = envVar(name[5 .. $]);
            if (v.length == 0) return;
            static if (is(T == bool)) dst = v == "1" || v == "true" || v == "yes";
            else dst = v.to!T;
        }
        env("NEKO_PORT", server.port);
        env("NEKO_BIND", server.bind);
        env("NEKO_SECURE_COOKIE", server.secureCookie);
        env("NEKO_MAX_REQUEST_MB", server.maxRequestMB);
        env("NEKO_DB", database.path);
        env("NEKO_WORKSPACE_ORIGIN", web.workspaceOrigin);
        env("NEKO_PUBLIC", web.publicDir);
        env("NEKO_LANG", web.defaultLanguage);
        env("NEKO_STORAGE", storage.driver);
        env("NEKO_FILES", storage.path);
        env("NEKO_MAX_UPLOAD_MB", storage.maxUploadMB);
        env("NEKO_EXPORTS", exports.path);
        env("NEKO_LOG_LEVEL", log.level);
        if (server.maxRequestMB < storage.maxUploadMB + 1) server.maxRequestMB = storage.maxUploadMB + 1;
    }
}

/// A single HTTPS origin. Never interpret a path, wildcard or CSP directive as an origin.
private bool validCalendarOrigin(string origin) @safe
{
    import std.algorithm : startsWith;
    import std.string : split;
    if (!origin.startsWith("https://")) return false;
    auto parts = origin[8 .. $].split(":");
    if (!parts.length || parts.length > 2 || !parts[0].length || parts[0].length > 253) return false;
    foreach (label; parts[0].split("."))
    {
        if (!label.length || label.length > 63 || label[0] == '-' || label[$-1] == '-') return false;
        foreach (c; label)
            if (!(c >= 'a' && c <= 'z' || c >= 'A' && c <= 'Z' || c >= '0' && c <= '9' || c == '-'))
                return false;
    }
    if (parts.length == 2)
    {
        if (!parts[1].length || parts[1].length > 5) return false;
        uint port;
        foreach (c; parts[1])
        {
            if (c < '0' || c > '9') return false;
            port = port * 10 + c - '0';
        }
        if (!port || port > 65535) return false;
    }
    return true;
}

unittest
{
    assert(validCalendarOrigin("https://host.example:8443"));
    assert(validCalendarOrigin("https://host.example"));
    foreach (bad; ["", "http://host", "https://", "https://host/", "https://*.example",
                   "https://user@host", "https://host:65536", "https://host; script-src *", "https://host\nX:1"])
        assert(!validCalendarOrigin(bad));
}
