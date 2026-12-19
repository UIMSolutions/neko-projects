module uim.neko.presentation.http.context;

import std.algorithm : canFind;
import std.conv : ConvException;
import vibe.core.log;
import vibe.data.json;
import vibe.http.server;
import uim.neko.domain;
import uim.neko.application.services.auth;
import uim.neko.application.services.i18n;
import uim.neko.application.services.role;

/// Per-request state of a logged-in user
struct RequestContext
{
    string user;
    string role;
    string lang;
    string[] permissions;

    bool can(string p) const { return permissions.canFind(p); }

    void require(string p) const
    {
        if (!can(p)) throw new ForbiddenException("err.forbidden", ["perm." ~ p]);
    }
}

alias ContextHandler = void delegate(HTTPServerRequest, HTTPServerResponse, ref RequestContext);
alias PlainHandler = void delegate(HTTPServerRequest, HTTPServerResponse);

/// Language of the request: X-Lang header > ?lang= > cookie "lang" > Accept-Language > configured default
string requestLanguage(HTTPServerRequest req, string fallback)
{
    if (auto h = "X-Lang" in req.headers) return pickLanguage(*h, fallback);
    auto q = req.query.get("lang", "");
    if (q.length) return pickLanguage(q, fallback);
    auto c = req.cookies.get("lang", "");
    if (c.length) return pickLanguage(c, fallback);
    return pickLanguage(req.headers.get("Accept-Language", ""), fallback);
}

void sendError(HTTPServerResponse res, int code, string message)
{
    if (res.headerWritten) return;
    res.writeJsonBody(["error": message], code);
}

/// Builds route handlers: translated errors, session check and permission check
class RouteFactory
{
    private AuthService auth;
    private RoleService roles;
    private string defaultLang;

    this(AuthService a, RoleService r, string defaultLang) { auth = a; roles = r; this.defaultLang = defaultLang; }

    string lang(HTTPServerRequest req) { return requestLanguage(req, defaultLang); }

    /// Maps exceptions to JSON error responses in the request language
    private void run(HTTPServerRequest req, HTTPServerResponse res, scope void delegate() body_) @trusted
    {
        auto l = lang(req);
        try body_();
        catch (AuthException e) sendError(res, 401, tr(l, e.msg, e.args));
        catch (ForbiddenException e) sendError(res, 403, tr(l, e.msg, e.args));
        catch (NotFoundException e) sendError(res, 404, tr(l, e.msg, e.args));
        catch (DomainException e) sendError(res, 400, tr(l, e.msg, e.args));
        catch (JSONException e) sendError(res, 400, tr(l, "err.badRequest") ~ ": " ~ e.msg);
        catch (ConvException e) sendError(res, 400, tr(l, "err.badRequest"));
        catch (Exception e)
        {
            logError("%s %s: %s", req.method, req.requestURI, e.toString());
            sendError(res, 500, e.msg);
        }
    }

    /// Route without login (login, logout)
    HTTPServerRequestDelegate open(PlainHandler h)
    {
        return (HTTPServerRequest req, HTTPServerResponse res) @trusted { run(req, res, () => h(req, res)); };
    }

    /// Route for logged-in users; permission "" = any logged-in user
    HTTPServerRequestDelegate secured(string permission, ContextHandler h)
    {
        return (HTTPServerRequest req, HTTPServerResponse res) @trusted {
            run(req, res, () {
                auto ctx = context(req);
                if (permission.length) ctx.require(permission);
                h(req, res, ctx);
            });
        };
    }

    /// Resolves the session; the role is read from the database on every request, so changes apply at once
    RequestContext context(HTTPServerRequest req)
    {
        if (!req.session) throw new AuthException("err.notLoggedIn");
        auto name = req.session.get!string("user");
        User u;
        if (!name.length || !auth.find(name, u)) throw new AuthException("err.notLoggedIn");
        return RequestContext(u.name, u.role, lang(req), roles.permissionsOf(u.role));
    }
}
