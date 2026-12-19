module uim.neko.persistence.storages.sqlite;

import d2sqlite3;

/// Opens (or creates) the SQLite database and applies the schema. All statements are idempotent,
/// so databases of older versions are upgraded in place (new tables: roles, attachments).
Database openDatabase(string path)
{
    auto db = Database(path);
    db.run(`PRAGMA journal_mode=WAL;`);
    db.run(`PRAGMA foreign_keys=ON;
            CREATE TABLE IF NOT EXISTS projects(id INTEGER PRIMARY KEY, proj_key TEXT UNIQUE NOT NULL, name TEXT NOT NULL);
            CREATE TABLE IF NOT EXISTS sprints(id INTEGER PRIMARY KEY, project_id INTEGER NOT NULL REFERENCES projects(id) ON DELETE CASCADE, name TEXT NOT NULL, state TEXT NOT NULL,
                started_at TEXT NOT NULL DEFAULT '', ended_at TEXT NOT NULL DEFAULT '');
            CREATE TABLE IF NOT EXISTS issues(id INTEGER PRIMARY KEY, project_id INTEGER NOT NULL REFERENCES projects(id) ON DELETE CASCADE, sprint_id INTEGER NOT NULL DEFAULT 0,
                issue_key TEXT NOT NULL DEFAULT '', title TEXT NOT NULL, description TEXT NOT NULL DEFAULT '',
                kind TEXT NOT NULL, priority TEXT NOT NULL, status TEXT NOT NULL, assignee TEXT NOT NULL DEFAULT '', points INTEGER NOT NULL DEFAULT 0,
                epic_id INTEGER NOT NULL DEFAULT 0);
            CREATE TABLE IF NOT EXISTS comments(id INTEGER PRIMARY KEY, issue_id INTEGER NOT NULL REFERENCES issues(id) ON DELETE CASCADE,
                author TEXT NOT NULL, text TEXT NOT NULL, created TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP);
            CREATE TABLE IF NOT EXISTS users(id INTEGER PRIMARY KEY, name TEXT UNIQUE NOT NULL, role TEXT NOT NULL,
                salt TEXT NOT NULL, hash TEXT NOT NULL);
            CREATE TABLE IF NOT EXISTS issue_links(id INTEGER PRIMARY KEY, from_id INTEGER NOT NULL REFERENCES issues(id) ON DELETE CASCADE,
                to_id INTEGER NOT NULL REFERENCES issues(id) ON DELETE CASCADE, kind TEXT NOT NULL, UNIQUE(from_id, to_id, kind));
            CREATE TABLE IF NOT EXISTS epics(id INTEGER PRIMARY KEY, project_id INTEGER NOT NULL REFERENCES projects(id) ON DELETE CASCADE,
                epic_key TEXT NOT NULL DEFAULT '', name TEXT NOT NULL, description TEXT NOT NULL DEFAULT '',
                color TEXT NOT NULL DEFAULT 'blue', status TEXT NOT NULL DEFAULT 'open');
            CREATE TABLE IF NOT EXISTS issue_log(id INTEGER PRIMARY KEY, project_id INTEGER NOT NULL REFERENCES projects(id) ON DELETE CASCADE,
                issue_id INTEGER NOT NULL REFERENCES issues(id) ON DELETE CASCADE, sprint_id INTEGER NOT NULL, status TEXT NOT NULL,
                points INTEGER NOT NULL, logged_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP);
            CREATE TABLE IF NOT EXISTS boards(id INTEGER PRIMARY KEY, project_id INTEGER NOT NULL REFERENCES projects(id) ON DELETE CASCADE,
                name TEXT NOT NULL, kind TEXT NOT NULL);
            CREATE TABLE IF NOT EXISTS roles(id INTEGER PRIMARY KEY, name TEXT UNIQUE NOT NULL, description TEXT NOT NULL DEFAULT '',
                permissions TEXT NOT NULL DEFAULT '', builtin INTEGER NOT NULL DEFAULT 0);
            CREATE TABLE IF NOT EXISTS attachments(id INTEGER PRIMARY KEY, project_id INTEGER NOT NULL REFERENCES projects(id) ON DELETE CASCADE,
                issue_id INTEGER NOT NULL DEFAULT 0, name TEXT NOT NULL, content_type TEXT NOT NULL, size INTEGER NOT NULL,
                storage_key TEXT UNIQUE NOT NULL, uploaded_by TEXT NOT NULL, created TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP);
            CREATE INDEX IF NOT EXISTS attachments_project ON attachments(project_id, issue_id);
            CREATE TABLE IF NOT EXISTS notifications(id INTEGER PRIMARY KEY, user_name TEXT NOT NULL, project_id INTEGER NOT NULL,
                issue_id INTEGER NOT NULL, text TEXT NOT NULL, is_read INTEGER NOT NULL DEFAULT 0, created TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP);`);
    migrate(db);
    return db;
}

/// Adds columns introduced after the first release (CREATE TABLE IF NOT EXISTS does not change existing tables)
private void migrate(ref Database db)
{
    static bool hasColumn(ref Database db, string table, string column)
    {
        foreach (row; db.execute("PRAGMA table_info(" ~ table ~ ")"))
            if (row.peek!string(1) == column) return true;
        return false;
    }
    static immutable string[3][] columns = [
        ["issues", "start_date", "TEXT NOT NULL DEFAULT ''"],
        ["issues", "due_date", "TEXT NOT NULL DEFAULT ''"],
        ["users", "full_name", "TEXT NOT NULL DEFAULT ''"],
        ["users", "email", "TEXT NOT NULL DEFAULT ''"],
        ["users", "active", "INTEGER NOT NULL DEFAULT 1"]];
    foreach (c; columns)
        if (!hasColumn(db, c[0], c[1]))
            db.run("ALTER TABLE " ~ c[0] ~ " ADD COLUMN " ~ c[1] ~ " " ~ c[2]);
    db.run("CREATE INDEX IF NOT EXISTS issues_assignee ON issues(assignee)");
}
