module uim.neko.domain.services.rules;

import std.algorithm : all, canFind;
import std.path : baseName;
import std.string : strip;
import std.uni : isAlphaNum;
import uim.neko.domain.exceptions;

/// Trims s; throws "err.required" if it is empty. what is a message key of the field name.
string need(string s, string what)
{
    s = s.strip;
    if (s.length == 0) throw new ValidationException("err.required", [what]);
    return s;
}

immutable string[] epicColors = ["blue", "azure", "green", "teal", "yellow", "orange", "red", "pink", "purple"];

string epicColor(string c) { return epicColors.canFind(c) ? c : "blue"; }

void checkPoints(int p)
{
    if (p < 0 || p > 100) throw new ValidationException("err.points");
}

bool validProjectKey(string k) { return k.length >= 2 && k.length <= 10 && k.all!isAlphaNum; }

bool validBoardType(string t) { return t == "scrum" || t == "kanban"; }

immutable string[] linkTypes = ["blocks", "relates", "duplicates"];

/// Role names: 2-32 chars, lower-case letters, digits, '-', '_'
bool validRoleName(string n)
{
    if (n.length < 2 || n.length > 32) return false;
    foreach (c; n)
        if (!((c >= 'a' && c <= 'z') || (c >= '0' && c <= '9') || c == '-' || c == '_')) return false;
    return true;
}

/// File name without path, only safe ASCII characters, no leading dots
string safeFileName(string n, string fallback = "file")
{
    n = baseName(n.strip);
    string o;
    foreach (dchar c; n)
        o ~= (c < 128 && (isAlphaNum(c) || c == '.' || c == '-' || c == '_')) ? cast(char) c : '_';
    while (o.length && o[0] == '.') o = o[1 .. $];
    if (o.length > 120) o = o[$ - 120 .. $];
    return o.length ? o : fallback;
}

/// File name for display: no path, no control characters, unicode kept, max. 200 bytes
string displayFileName(string n)
{
    import std.string : lastIndexOf;
    n = n.strip;
    auto s = n.lastIndexOf('/');
    if (s >= 0) n = n[s + 1 .. $];
    s = n.lastIndexOf('\\');
    if (s >= 0) n = n[s + 1 .. $];
    string o;
    foreach (dchar c; n)
    {
        if (c < 0x20 || c == 0x7f || c == '"') continue;
        import std.utf : encode;
        char[4] buf;
        auto len = encode(buf, c);
        if (o.length + len > 200) break;
        o ~= buf[0 .. len];
    }
    while (o.length && o[0] == '.') o = o[1 .. $];
    return o.length ? o : "file";
}

/// "YYYY-MM-DD" with a real calendar date
bool validDate(string d)
{
    import std.datetime.date : Date;
    if (d.length != 10) return false;
    try { Date.fromISOExtString(d); return true; }
    catch (Exception) return false;
}

/// Plausible e-mail address ("" = none)
bool validEmail(string e)
{
    import std.string : indexOf, lastIndexOf;
    if (e.length == 0) return true;
    auto at = e.indexOf('@');
    return e.length <= 200 && at > 0 && at == e.lastIndexOf('@') && e.lastIndexOf('.') > at + 1
        && e[$ - 1] != '.' && e.indexOf(' ') < 0;
}

/// Validates the planned period of an issue (both optional; due date not before start)
void checkSchedule(string start, string due)
{
    if (start.length && !validDate(start)) throw new ValidationException("err.date", [start]);
    if (due.length && !validDate(due)) throw new ValidationException("err.date", [due]);
    if (start.length && due.length && due < start) throw new ValidationException("err.dateOrder");
}
