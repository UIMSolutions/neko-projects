module uim.neko.application.services.i18n;

import std.algorithm : canFind, startsWith;
import std.array : replace;
import std.conv : to;
import std.string : indexOf, split, strip, toLower;

/// Supported languages of the web interface and server messages
immutable string[] languages = ["en", "de"];
enum defaultLanguage = "en";

/// "de", "de-DE,de;q=0.9,en;q=0.8", "EN" -> supported language (fallback: given default)
string pickLanguage(string requested, string fallback = defaultLanguage)
{
    foreach (part; requested.split(","))
    {
        auto tag = part.strip.toLower;
        auto semi = tag.indexOf(';');
        if (semi >= 0) tag = tag[0 .. semi];
        if (tag.length >= 2 && languages.canFind(tag[0 .. 2])) return tag[0 .. 2];
    }
    return languages.canFind(fallback) ? fallback : defaultLanguage;
}

private __gshared string[string][string] catalog;

/// Translates key; {0}, {1}, ... are replaced by args. Arguments that are keys themselves (field.*) are translated too.
/// Unknown keys are returned unchanged (e.g. technical error messages).
string tr(string lang, string key, const(string)[] args = null)
{
    auto dict = lang in catalog;
    if (dict is null) dict = defaultLanguage in catalog;
    string s = key;
    if (auto v = key in *dict) s = *v;
    else if (auto e = key in catalog[defaultLanguage]) s = *e;
    foreach (i, a; args)
    {
        string arg = a;
        if (a.startsWith("field.") || a.startsWith("perm.")) arg = tr(lang, a);
        s = s.replace("{" ~ i.to!string ~ "}", arg);
    }
    return s;
}

shared static this()
{
    // ---- English
    catalog["en"] = [
        "field.name": "Name", "field.key": "Key", "field.title": "Title", "field.text": "Text",
        "err.required": "{0} is required",
        "err.points": "Points: 0-100",
        "err.projectKey": "Key: 2-10 letters/digits",
        "err.project.notFound": "Project not found",
        "err.project.exists": "Project {0} already exists",
        "err.board.notFound": "Board not found",
        "err.board.type": "Board type: scrum or kanban",
        "err.board.last": "A project needs at least one board",
        "err.sprint.notFound": "Sprint not found",
        "err.sprint.notPlanned": "Sprint is not planned",
        "err.sprint.alreadyActive": "A sprint is already running",
        "err.sprint.notActive": "Sprint is not active",
        "err.sprint.invalid": "Sprint does not belong to the project or is closed",
        "err.epic.notFound": "Epic not found",
        "err.epic.wrongProject": "Epic does not belong to the project",
        "err.issue.notFound": "Issue not found",
        "err.link.type": "Invalid link type",
        "err.link.self": "An issue cannot be linked to itself",
        "err.link.crossProject": "Links are only possible within one project",
        "err.link.exists": "This link already exists",
        "err.link.notFound": "Link not found",
        "err.login.failed": "Login failed",
        "err.login.locked": "Too many failed attempts – please try again in a few minutes",
        "err.notLoggedIn": "Not logged in",
        "err.forbidden": "Missing permission: {0}",
        "err.password.short": "Password: at least 8 characters",
        "err.password.wrong": "Current password is wrong",
        "err.password.same": "The new password must differ from the old one",
        "err.user.notFound": "User not found",
        "err.user.exists": "User {0} already exists",
        "err.user.name": "Name: at most 64 characters",
        "err.user.self": "You cannot delete your own user",
        "err.user.selfRole": "You cannot change your own role",
        "err.user.lastAdmin": "The last administrator cannot be removed or downgraded",
        "err.role.invalid": "Invalid role",
        "err.role.notFound": "Role not found",
        "err.role.name": "Role name: 2-32 characters a-z, 0-9, - and _",
        "err.role.exists": "Role {0} already exists",
        "err.role.builtin": "Built-in roles cannot be deleted",
        "err.role.inUse": "The role is still assigned to users",
        "err.role.permission": "Unknown permission: {0}",
        "err.role.adminFixed": "The admin role always has all permissions",
        "err.file.notFound": "File not found",
        "err.file.empty": "The file is empty",
        "err.file.tooLarge": "File too large (max. {0} MB)",
        "err.file.wrongIssue": "Issue does not belong to the project",
        "err.file.missing": "No file uploaded",
        "err.import.notExport": "Not a valid neko-projects export file",
        "err.import.version": "Unsupported format version",
        "err.import.key": "Invalid project key: {0}",
        "err.import.name": "Project name missing for {0}",
        "err.import.boardType": "Invalid board type in {0}",
        "err.import.issueTitle": "Issue without title in {0}",
        "err.csv.empty": "CSV contains no data rows",
        "err.csv.tooMany": "At most 5000 rows per import",
        "err.csv.title": "Column 'title' is missing",
        "err.badRequest": "Invalid request",
        "role.desc.admin": "Full access, incl. users, roles and projects",
        "role.desc.user": "Works on issues, sprints, epics and files",
        "role.desc.viewer": "Read only (view, export, download)",
        "field.responsible": "Responsible user",
        "err.responsible.invalid": "{0} is not an active user and cannot be responsible",
        "err.responsible.same": "Source and target user are the same",
        "err.date": "Invalid date: {0} (expected YYYY-MM-DD)",
        "err.dateOrder": "The due date must not be before the start date",
        "err.login.inactive": "This account is deactivated",
        "err.user.fullName": "Full name: at most 100 characters",
        "err.user.email": "Invalid e-mail address",
        "err.user.selfDeactivate": "You cannot deactivate your own account",
        "err.user.hasIssues": "The user is still responsible for {0} open issue(s) – reassign them first",
        "csv.assignee": "user '{0}' unknown or inactive, you were made responsible",
        "csv.noAssignee": "no responsible user, {0} used",
        "csv.date": "invalid date '{0}' ignored",
        "col.due": "Due",
        "csv.line": "Line {0}",
        "csv.epicRow": "epic row skipped (create epics in the Epics tab)",
        "csv.noTitle": "title missing – skipped",
        "csv.points": "invalid points, 0 used",
        "csv.type": "unknown type, task used",
        "csv.priority": "unknown priority, medium used",
        "csv.status": "unknown status, todo used",
        "csv.sprint": "sprint '{0}' not found, backlog used",
        "csv.epic": "epic '{0}' not found, imported without epic",
        "notify.assigned": "{0} assigned {1} to you",
        "notify.commented": "{0} commented on {1}",
        "perm.project.manage": "manage projects", "perm.sprint.manage": "manage sprints",
        "perm.issue.create": "create issues", "perm.issue.edit": "edit issues", "perm.issue.delete": "delete issues",
        "perm.comment.create": "comment", "perm.epic.manage": "manage epics", "perm.link.manage": "link issues",
        "perm.file.view": "view files", "perm.file.upload": "upload files", "perm.file.delete": "delete files",
        "perm.data.export": "export", "perm.data.import": "import", "perm.data.admin": "data administration",
        "perm.user.manage": "manage users", "perm.role.manage": "manage roles",
        // reports
        "rep.report": "Report", "rep.print": "Print", "rep.asOf": "As of", "rep.issues": "issues",
        "rep.ofWhich": "of which", "rep.done": "done", "rep.points": "Points", "rep.of": "of",
        "rep.noIssues": "no issues",
        "col.key": "Key", "col.title": "Title", "col.description": "Description", "col.type": "Type",
        "col.priority": "Priority", "col.status": "Status", "col.assignee": "Responsible", "col.sprint": "Sprint",
        "col.points": "Points", "col.epic": "Epic", "col.start": "Start", "col.end": "End", "col.issues": "Issues",
        "col.done": "Done",
        "status.todo": "To Do", "status.inprogress": "In Progress", "status.done": "Done",
        "type.story": "Story", "type.feature": "Feature", "type.improvement": "Improvement", "type.task": "Task", "type.subtask": "Sub-task", "type.bug": "Bug", "type.incident": "Incident", "type.spike": "Spike", "type.documentation": "Documentation",
        "state.active": "active", "state.planned": "planned", "state.closed": "closed",
    ];

    // ---- Deutsch
    catalog["de"] = [
        "field.name": "Name", "field.key": "Schlüssel", "field.title": "Titel", "field.text": "Text",
        "err.required": "{0} fehlt",
        "err.points": "Punkte: 0-100",
        "err.projectKey": "Schlüssel: 2-10 Buchstaben/Ziffern",
        "err.project.notFound": "Projekt nicht gefunden",
        "err.project.exists": "Projekt {0} existiert bereits",
        "err.board.notFound": "Board nicht gefunden",
        "err.board.type": "Board-Typ: scrum oder kanban",
        "err.board.last": "Ein Projekt braucht mindestens ein Board",
        "err.sprint.notFound": "Sprint nicht gefunden",
        "err.sprint.notPlanned": "Sprint ist nicht geplant",
        "err.sprint.alreadyActive": "Es läuft bereits ein Sprint",
        "err.sprint.notActive": "Sprint ist nicht aktiv",
        "err.sprint.invalid": "Sprint gehört nicht zum Projekt oder ist beendet",
        "err.epic.notFound": "Epic nicht gefunden",
        "err.epic.wrongProject": "Epic gehört nicht zum Projekt",
        "err.issue.notFound": "Issue nicht gefunden",
        "err.link.type": "Verknüpfungstyp ungültig",
        "err.link.self": "Ein Issue kann nicht mit sich selbst verknüpft werden",
        "err.link.crossProject": "Verknüpfungen sind nur innerhalb eines Projekts möglich",
        "err.link.exists": "Diese Verknüpfung existiert bereits",
        "err.link.notFound": "Verknüpfung nicht gefunden",
        "err.login.failed": "Login fehlgeschlagen",
        "err.login.locked": "Zu viele Fehlversuche – bitte in einigen Minuten erneut versuchen",
        "err.notLoggedIn": "Nicht angemeldet",
        "err.forbidden": "Fehlende Berechtigung: {0}",
        "err.password.short": "Passwort: mindestens 8 Zeichen",
        "err.password.wrong": "Aktuelles Passwort ist falsch",
        "err.password.same": "Das neue Passwort muss sich vom alten unterscheiden",
        "err.user.notFound": "Benutzer nicht gefunden",
        "err.user.exists": "Benutzer {0} existiert bereits",
        "err.user.name": "Name: höchstens 64 Zeichen",
        "err.user.self": "Eigenen Benutzer nicht löschen",
        "err.user.selfRole": "Die eigene Rolle kann nicht geändert werden",
        "err.user.lastAdmin": "Der letzte Administrator kann nicht entfernt oder herabgestuft werden",
        "err.role.invalid": "Rolle ungültig",
        "err.role.notFound": "Rolle nicht gefunden",
        "err.role.name": "Rollenname: 2-32 Zeichen a-z, 0-9, - und _",
        "err.role.exists": "Rolle {0} existiert bereits",
        "err.role.builtin": "Eingebaute Rollen können nicht gelöscht werden",
        "err.role.inUse": "Die Rolle ist noch Benutzern zugewiesen",
        "err.role.permission": "Unbekannte Berechtigung: {0}",
        "err.role.adminFixed": "Die Rolle admin hat immer alle Berechtigungen",
        "err.file.notFound": "Datei nicht gefunden",
        "err.file.empty": "Die Datei ist leer",
        "err.file.tooLarge": "Datei zu groß (max. {0} MB)",
        "err.file.wrongIssue": "Issue gehört nicht zum Projekt",
        "err.file.missing": "Keine Datei hochgeladen",
        "err.import.notExport": "Keine gültige neko-projects-Exportdatei",
        "err.import.version": "Nicht unterstützte Formatversion",
        "err.import.key": "Ungültiger Projektschlüssel: {0}",
        "err.import.name": "Projektname fehlt bei {0}",
        "err.import.boardType": "Board-Typ ungültig in {0}",
        "err.import.issueTitle": "Issue ohne Titel in {0}",
        "err.csv.empty": "CSV enthält keine Datenzeilen",
        "err.csv.tooMany": "Maximal 5000 Zeilen pro Import",
        "err.csv.title": "Spalte 'title' fehlt",
        "err.badRequest": "Ungültige Anfrage",
        "role.desc.admin": "Vollzugriff inkl. Benutzer, Rollen und Projekte",
        "role.desc.user": "Arbeitet an Issues, Sprints, Epics und Dateien",
        "role.desc.viewer": "Nur lesen (ansehen, exportieren, herunterladen)",
        "field.responsible": "Verantwortlich",
        "err.responsible.invalid": "{0} ist kein aktiver Benutzer und kann nicht verantwortlich sein",
        "err.responsible.same": "Quell- und Zielbenutzer sind identisch",
        "err.date": "Ungültiges Datum: {0} (erwartet JJJJ-MM-TT)",
        "err.dateOrder": "Das Fälligkeitsdatum darf nicht vor dem Start liegen",
        "err.login.inactive": "Dieses Konto ist deaktiviert",
        "err.user.fullName": "Vollständiger Name: höchstens 100 Zeichen",
        "err.user.email": "Ungültige E-Mail-Adresse",
        "err.user.selfDeactivate": "Das eigene Konto kann nicht deaktiviert werden",
        "err.user.hasIssues": "Der Benutzer ist noch für {0} offene(n) Vorgang/Vorgänge verantwortlich – bitte zuerst neu zuweisen",
        "csv.assignee": "Benutzer '{0}' unbekannt oder inaktiv, du wurdest verantwortlich gesetzt",
        "csv.noAssignee": "kein Verantwortlicher, {0} verwendet",
        "csv.date": "ungültiges Datum '{0}' ignoriert",
        "col.due": "Fällig",
        "csv.line": "Zeile {0}",
        "csv.epicRow": "Epic-Zeile übersprungen (Epics im Tab „Epics“ anlegen)",
        "csv.noTitle": "Titel fehlt – übersprungen",
        "csv.points": "ungültige Punkte, 0 verwendet",
        "csv.type": "unbekannter Typ, task verwendet",
        "csv.priority": "unbekannte Priorität, medium verwendet",
        "csv.status": "unbekannter Status, todo verwendet",
        "csv.sprint": "Sprint '{0}' nicht gefunden, Backlog verwendet",
        "csv.epic": "Epic '{0}' nicht gefunden, ohne Epic importiert",
        "notify.assigned": "{0} hat dir {1} zugewiesen",
        "notify.commented": "{0} hat {1} kommentiert",
        "perm.project.manage": "Projekte verwalten", "perm.sprint.manage": "Sprints verwalten",
        "perm.issue.create": "Issues anlegen", "perm.issue.edit": "Issues bearbeiten", "perm.issue.delete": "Issues löschen",
        "perm.comment.create": "Kommentieren", "perm.epic.manage": "Epics verwalten", "perm.link.manage": "Issues verknüpfen",
        "perm.file.view": "Dateien ansehen", "perm.file.upload": "Dateien hochladen", "perm.file.delete": "Dateien löschen",
        "perm.data.export": "Exportieren", "perm.data.import": "Importieren", "perm.data.admin": "Datenverwaltung",
        "perm.user.manage": "Benutzer verwalten", "perm.role.manage": "Rollen verwalten",
        "rep.report": "Bericht", "rep.print": "Drucken", "rep.asOf": "Stand", "rep.issues": "Issues",
        "rep.ofWhich": "davon", "rep.done": "erledigt", "rep.points": "Punkte", "rep.of": "von",
        "rep.noIssues": "keine Issues",
        "col.key": "Key", "col.title": "Titel", "col.description": "Beschreibung", "col.type": "Typ",
        "col.priority": "Priorität", "col.status": "Status", "col.assignee": "Verantwortlich", "col.sprint": "Sprint",
        "col.points": "Punkte", "col.epic": "Epic", "col.start": "Start", "col.end": "Ende", "col.issues": "Issues",
        "col.done": "Erledigt",
        "status.todo": "To Do", "status.inprogress": "In Arbeit", "status.done": "Erledigt",
        "type.story": "Story", "type.feature": "Neue Funktion", "type.improvement": "Verbesserung", "type.task": "Aufgabe", "type.subtask": "Teilaufgabe", "type.bug": "Fehler", "type.incident": "Störung", "type.spike": "Recherche", "type.documentation": "Dokumentation",
        "state.active": "aktiv", "state.planned": "geplant", "state.closed": "beendet",
    ];
}

unittest
{
    assert(pickLanguage("de-DE,de;q=0.9") == "de");
    assert(pickLanguage("fr, en;q=0.5") == "en");
    assert(pickLanguage("", "de") == "de");
    assert(tr("de", "err.required", ["field.title"]) == "Titel fehlt");
    assert(tr("en", "err.file.tooLarge", ["20"]) == "File too large (max. 20 MB)");
    assert(tr("xx", "unknown.key") == "unknown.key");
}
