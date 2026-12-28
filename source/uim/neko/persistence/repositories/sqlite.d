module uim.neko.persistence.repositories.sqlite;

import std.conv : to;
import std.array : replace;
import d2sqlite3;
import std.algorithm : filter;
import std.array : array, join, split;
import uim.neko.domain;
import uim.neko.ports;
import uim.neko.persistence.storages.sqlite : openDatabase;

/// Driven adapter: SQLite (all repositories in one database)
class SqliteStore : ProjectRepository, SprintRepository, IssueRepository, CommentRepository, UserRepository, RoleRepository,
    NotificationRepository, BoardRepository, HistoryRepository, EpicRepository, LinkRepository, AttachmentRepository
{
    private Database db;

    this(string path)
    {
        db = openDatabase(path);
    }

    /// Release the connection once all consumers have finished.
    void close()
    {
        db.close();
    }

    /// Binds a named parameter; a null D string becomes '' (d2sqlite3 would bind SQL NULL)
    private static void bindv(T)(ref Statement st, string name, T v)
    {
        static if (is(T : const(char)[])) st.bind(name, v is null ? "" : v);
        else st.bind(name, v);
    }

    /// Executes a statement whose parameters were bound by name (Statement.inject() would re-check the count)
    private static void exec(ref Statement st)
    {
        st.execute();
        st.reset();
    }

    // ---- Projekte
    Project[] projects()
    {
        Project[] r;
        foreach (row; db.execute("SELECT id, proj_key, name FROM projects ORDER BY id"))
            r ~= Project(row.peek!long(0), row.peek!string(1), row.peek!string(2));
        return r;
    }

    bool getProject(long id, out Project p)
    {
        auto st = db.prepare("SELECT id, proj_key, name FROM projects WHERE id=:i");
        bindv(st, ":i", id);
        foreach (row; st.execute()) { p = Project(row.peek!long(0), row.peek!string(1), row.peek!string(2)); return true; }
        return false;
    }

    Project addProject(Project p)
    {
        auto st = db.prepare("INSERT INTO projects(proj_key, name) VALUES(:k, :n)");
        bindv(st, ":k", p.key); bindv(st, ":n", p.name); exec(st);
        p.id = db.lastInsertRowid;
        return p;
    }

    bool updateProject(Project p)
    {
        auto st = db.prepare("UPDATE projects SET name=:n WHERE id=:i");
        bindv(st, ":n", p.name); bindv(st, ":i", p.id); exec(st);
        return db.changes > 0;
    }

    bool removeProject(long id)
    {
        auto st = db.prepare("DELETE FROM projects WHERE id=:i");
        bindv(st, ":i", id); exec(st);
        return db.changes > 0;
    }

    // ---- Sprints
    private static Sprint rowSprint(Row r)
    {
        return Sprint(r.peek!long(0), r.peek!long(1), r.peek!string(2), r.peek!string(3), r.peek!string(4), r.peek!string(5));
    }

    Sprint[] sprintsOf(long projectId)
    {
        Sprint[] r;
        auto st = db.prepare("SELECT id, project_id, name, state, started_at, ended_at FROM sprints WHERE project_id=:p ORDER BY id");
        bindv(st, ":p", projectId);
        foreach (row; st.execute()) r ~= rowSprint(row);
        return r;
    }

    bool getSprint(long id, out Sprint s)
    {
        auto st = db.prepare("SELECT id, project_id, name, state, started_at, ended_at FROM sprints WHERE id=:i");
        bindv(st, ":i", id);
        foreach (row; st.execute()) { s = rowSprint(row); return true; }
        return false;
    }

    Sprint addSprint(Sprint s)
    {
        auto st = db.prepare("INSERT INTO sprints(project_id, name, state, started_at, ended_at) VALUES(:p, :n, :s, CASE WHEN :s IN ('active','closed') THEN CURRENT_TIMESTAMP ELSE '' END, CASE WHEN :s='closed' THEN CURRENT_TIMESTAMP ELSE '' END)");
        bindv(st, ":p", s.projectId); bindv(st, ":n", s.name); bindv(st, ":s", s.state); exec(st);
        s.id = db.lastInsertRowid;
        return s;
    }

    bool updateSprint(Sprint s)
    {
        auto st = db.prepare("UPDATE sprints SET name=:n, state=:s, started_at=CASE WHEN started_at='' AND :s IN ('active','closed') THEN CURRENT_TIMESTAMP ELSE started_at END, ended_at=CASE WHEN ended_at='' AND :s='closed' THEN CURRENT_TIMESTAMP ELSE ended_at END WHERE id=:i");
        bindv(st, ":n", s.name); bindv(st, ":s", s.state); bindv(st, ":i", s.id); exec(st);
        return db.changes > 0;
    }

    // ---- Issues
    private enum cols = "id, project_id, sprint_id, issue_key, title, description, kind, priority, status, assignee, points, epic_id, start_date, due_date";

    private static Issue rowIssue(Row r)
    {
        Issue i;
        i.id = r.peek!long(0); i.projectId = r.peek!long(1); i.sprintId = r.peek!long(2);
        i.key = r.peek!string(3); i.title = r.peek!string(4); i.description = r.peek!string(5);
        i.type = r.peek!string(6).to!IssueType;
        i.priority = r.peek!string(7).to!Priority;
        i.status = r.peek!string(8).to!Status;
        i.assignee = r.peek!string(9);
        i.points = cast(int) r.peek!long(10);
        i.epicId = r.peek!long(11);
        i.startDate = r.peek!string(12);
        i.dueDate = r.peek!string(13);
        return i;
    }

    Issue[] issuesOf(long projectId)
    {
        Issue[] r;
        auto st = db.prepare("SELECT " ~ cols ~ " FROM issues WHERE project_id=:p ORDER BY id");
        bindv(st, ":p", projectId);
        foreach (row; st.execute()) r ~= rowIssue(row);
        return r;
    }

    bool getIssue(long id, out Issue i)
    {
        auto st = db.prepare("SELECT " ~ cols ~ " FROM issues WHERE id=:i");
        bindv(st, ":i", id);
        foreach (row; st.execute()) { i = rowIssue(row); return true; }
        return false;
    }

    Issue addIssue(Issue i)
    {
        auto st = db.prepare("INSERT INTO issues(project_id, sprint_id, issue_key, title, description, kind, priority, status, assignee, points, epic_id, start_date, due_date)
            VALUES(:p, :s, :k, :t, :d, :ty, :pr, :st, :a, :pt, :ep, :sd, :dd)");
        bindv(st, ":sd", i.startDate); bindv(st, ":dd", i.dueDate);
        bindv(st, ":p", i.projectId); bindv(st, ":s", i.sprintId); bindv(st, ":k", i.key);
        bindv(st, ":t", i.title); bindv(st, ":d", i.description); bindv(st, ":ty", i.type.to!string);
        bindv(st, ":pr", i.priority.to!string); bindv(st, ":st", i.status.to!string); bindv(st, ":a", i.assignee);
        bindv(st, ":pt", cast(long) i.points); bindv(st, ":ep", i.epicId);
        exec(st);
        i.id = db.lastInsertRowid;
        return i;
    }

    bool updateIssue(Issue i)
    {
        auto st = db.prepare("UPDATE issues SET sprint_id=:s, issue_key=:k, title=:t, description=:d, kind=:ty,
            priority=:pr, status=:st, assignee=:a, points=:pt, epic_id=:ep, start_date=:sd, due_date=:dd WHERE id=:i");
        bindv(st, ":sd", i.startDate); bindv(st, ":dd", i.dueDate);
        bindv(st, ":s", i.sprintId); bindv(st, ":k", i.key); bindv(st, ":t", i.title); bindv(st, ":d", i.description);
        bindv(st, ":ty", i.type.to!string); bindv(st, ":pr", i.priority.to!string); bindv(st, ":st", i.status.to!string);
        bindv(st, ":a", i.assignee); bindv(st, ":pt", cast(long) i.points); bindv(st, ":ep", i.epicId); bindv(st, ":i", i.id); exec(st);
        return db.changes > 0;
    }

    Issue[] assignedTo(string user, bool openOnly)
    {
        Issue[] r;
        auto st = db.prepare("SELECT " ~ cols ~ " FROM issues WHERE assignee=:a" ~ (openOnly ? " AND status<>'done'" : "") ~ " ORDER BY project_id, id");
        bindv(st, ":a", user);
        foreach (row; st.execute()) r ~= rowIssue(row);
        return r;
    }

    bool removeIssue(long id)
    {
        auto st = db.prepare("DELETE FROM issues WHERE id=:i");
        bindv(st, ":i", id); exec(st);
        return db.changes > 0;
    }

    Issue[] searchIssues(SearchQuery sq)
    {
        enum esc = " ESCAPE '\\'";
        static string like(string x) { return "%" ~ x.replace("\\", "\\\\").replace("%", "\\%").replace("_", "\\_") ~ "%"; }

        string sql = "SELECT " ~ cols ~ " FROM issues WHERE 1=1";
        if (sq.projectId != 0) sql ~= " AND project_id=:p";
        if (sq.type.length) sql ~= " AND kind=:k";
        if (sq.priority.length) sql ~= " AND priority=:pr";
        if (sq.status.length) sql ~= " AND status=:s";
        if (sq.assignee.length) sql ~= " AND assignee LIKE :a" ~ esc;
        if (sq.q.length)
        {
            sql ~= " AND (title LIKE :q" ~ esc ~ " OR issue_key LIKE :q" ~ esc ~ " OR description LIKE :q" ~ esc
                ~ " OR assignee LIKE :q" ~ esc;
            if (sq.inComments)
                sql ~= " OR id IN (SELECT issue_id FROM comments WHERE text LIKE :q" ~ esc ~ ")";
            sql ~= ")";
        }
        sql ~= " ORDER BY id DESC LIMIT :lim";

        auto st = db.prepare(sql);
        if (sq.projectId != 0) bindv(st, ":p", sq.projectId);
        if (sq.type.length) bindv(st, ":k", sq.type);
        if (sq.priority.length) bindv(st, ":pr", sq.priority);
        if (sq.status.length) bindv(st, ":s", sq.status);
        if (sq.assignee.length) bindv(st, ":a", like(sq.assignee));
        if (sq.q.length) bindv(st, ":q", like(sq.q));
        bindv(st, ":lim", cast(long) sq.limit);

        Issue[] r;
        foreach (row; st.execute()) r ~= rowIssue(row);
        return r;
    }

    // ---- Kommentare
    Comment[] commentsOf(long issueId)
    {
        Comment[] r;
        auto st = db.prepare("SELECT id, issue_id, author, text, created FROM comments WHERE issue_id=:i ORDER BY id");
        bindv(st, ":i", issueId);
        foreach (row; st.execute())
            r ~= Comment(row.peek!long(0), row.peek!long(1), row.peek!string(2), row.peek!string(3), row.peek!string(4));
        return r;
    }

    Comment addComment(Comment c)
    {
        auto st = db.prepare("INSERT INTO comments(issue_id, author, text, created) VALUES(:i, :a, :t, COALESCE(NULLIF(:c, ''), CURRENT_TIMESTAMP))");
        bindv(st, ":i", c.issueId); bindv(st, ":a", c.author); bindv(st, ":t", c.text); bindv(st, ":c", c.created); exec(st);
        c.id = db.lastInsertRowid;
        return c;
    }

    // ---- Boards
    Board[] boards()
    {
        Board[] r;
        foreach (row; db.execute("SELECT id, project_id, name, kind FROM boards ORDER BY id"))
            r ~= Board(row.peek!long(0), row.peek!long(1), row.peek!string(2), row.peek!string(3));
        return r;
    }

    bool getBoard(long id, out Board b)
    {
        auto st = db.prepare("SELECT id, project_id, name, kind FROM boards WHERE id=:i");
        bindv(st, ":i", id);
        foreach (row; st.execute())
        {
            b = Board(row.peek!long(0), row.peek!long(1), row.peek!string(2), row.peek!string(3));
            return true;
        }
        return false;
    }

    Board addBoard(Board b)
    {
        auto st = db.prepare("INSERT INTO boards(project_id, name, kind) VALUES(:p, :n, :k)");
        bindv(st, ":p", b.projectId); bindv(st, ":n", b.name); bindv(st, ":k", b.type); exec(st);
        b.id = db.lastInsertRowid;
        return b;
    }

    bool updateBoard(Board b)
    {
        auto st = db.prepare("UPDATE boards SET name=:n, kind=:k WHERE id=:i");
        bindv(st, ":n", b.name); bindv(st, ":k", b.type); bindv(st, ":i", b.id); exec(st);
        return db.changes > 0;
    }

    bool removeBoard(long id)
    {
        auto st = db.prepare("DELETE FROM boards WHERE id=:i");
        bindv(st, ":i", id); exec(st);
        return db.changes > 0;
    }

    // ---- Verknüpfungen
    private static IssueLink rowLink(Row r) { return IssueLink(r.peek!long(0), r.peek!long(1), r.peek!long(2), r.peek!string(3)); }

    IssueLink[] linksOfIssue(long issueId)
    {
        IssueLink[] r;
        auto st = db.prepare("SELECT id, from_id, to_id, kind FROM issue_links WHERE from_id=:i OR to_id=:i ORDER BY id");
        bindv(st, ":i", issueId);
        foreach (row; st.execute()) r ~= rowLink(row);
        return r;
    }

    IssueLink[] linksOfProject(long projectId)
    {
        IssueLink[] r;
        auto st = db.prepare("SELECT l.id, l.from_id, l.to_id, l.kind FROM issue_links l JOIN issues i ON i.id = l.from_id WHERE i.project_id=:p ORDER BY l.id");
        bindv(st, ":p", projectId);
        foreach (row; st.execute()) r ~= rowLink(row);
        return r;
    }

    bool hasLink(long fromId, long toId, string type)
    {
        auto st = db.prepare("SELECT 1 FROM issue_links WHERE from_id=:f AND to_id=:t AND kind=:k");
        bindv(st, ":f", fromId); bindv(st, ":t", toId); bindv(st, ":k", type);
        foreach (row; st.execute()) return true;
        return false;
    }

    IssueLink addLink(IssueLink l)
    {
        auto st = db.prepare("INSERT INTO issue_links(from_id, to_id, kind) VALUES(:f, :t, :k)");
        bindv(st, ":f", l.fromId); bindv(st, ":t", l.toId); bindv(st, ":k", l.type); exec(st);
        l.id = db.lastInsertRowid;
        return l;
    }

    bool removeLink(long id)
    {
        auto st = db.prepare("DELETE FROM issue_links WHERE id=:i");
        bindv(st, ":i", id); exec(st);
        return db.changes > 0;
    }

    // ---- Epics
    private static Epic rowEpic(Row r)
    {
        return Epic(r.peek!long(0), r.peek!long(1), r.peek!string(2), r.peek!string(3), r.peek!string(4), r.peek!string(5), r.peek!string(6));
    }

    Epic[] epicsOf(long projectId)
    {
        Epic[] r;
        auto st = db.prepare("SELECT id, project_id, epic_key, name, description, color, status FROM epics WHERE project_id=:p ORDER BY id");
        bindv(st, ":p", projectId);
        foreach (row; st.execute()) r ~= rowEpic(row);
        return r;
    }

    bool getEpic(long id, out Epic e)
    {
        auto st = db.prepare("SELECT id, project_id, epic_key, name, description, color, status FROM epics WHERE id=:i");
        bindv(st, ":i", id);
        foreach (row; st.execute()) { e = rowEpic(row); return true; }
        return false;
    }

    Epic addEpic(Epic e)
    {
        auto st = db.prepare("INSERT INTO epics(project_id, epic_key, name, description, color, status) VALUES(:p, :k, :n, :d, :c, :s)");
        bindv(st, ":p", e.projectId); bindv(st, ":k", e.key); bindv(st, ":n", e.name); bindv(st, ":d", e.description);
        bindv(st, ":c", e.color); bindv(st, ":s", e.status); exec(st);
        e.id = db.lastInsertRowid;
        return e;
    }

    bool updateEpic(Epic e)
    {
        auto st = db.prepare("UPDATE epics SET epic_key=:k, name=:n, description=:d, color=:c, status=:s WHERE id=:i");
        bindv(st, ":k", e.key); bindv(st, ":n", e.name); bindv(st, ":d", e.description);
        bindv(st, ":c", e.color); bindv(st, ":s", e.status); bindv(st, ":i", e.id); exec(st);
        return db.changes > 0;
    }

    bool removeEpic(long id)
    {
        auto u = db.prepare("UPDATE issues SET epic_id=0 WHERE epic_id=:i");
        bindv(u, ":i", id); exec(u);
        auto st = db.prepare("DELETE FROM epics WHERE id=:i");
        bindv(st, ":i", id); exec(st);
        return db.changes > 0;
    }

    // ---- Verlauf (Burndown/Velocity)
    void record(Issue i)
    {
        auto st = db.prepare("INSERT INTO issue_log(project_id, issue_id, sprint_id, status, points) VALUES(:p, :i, :s, :st, :pt)");
        bindv(st, ":p", i.projectId); bindv(st, ":i", i.id); bindv(st, ":s", i.sprintId);
        bindv(st, ":st", i.status.to!string); bindv(st, ":pt", cast(long) i.points); exec(st);
    }

    StatusLog[] logOf(long projectId)
    {
        StatusLog[] r;
        auto st = db.prepare("SELECT issue_id, sprint_id, status, points, logged_at FROM issue_log WHERE project_id=:p ORDER BY id");
        bindv(st, ":p", projectId);
        foreach (row; st.execute())
            r ~= StatusLog(row.peek!long(0), row.peek!long(1), row.peek!string(2), cast(int) row.peek!long(3), row.peek!string(4));
        return r;
    }

    // ---- Benachrichtigungen
    Notification[] notificationsOf(string user)
    {
        Notification[] r;
        auto st = db.prepare("SELECT id, user_name, project_id, issue_id, text, is_read, created FROM notifications
            WHERE user_name=:u ORDER BY id DESC LIMIT 30");
        bindv(st, ":u", user);
        foreach (row; st.execute())
            r ~= Notification(row.peek!long(0), row.peek!string(1), row.peek!long(2), row.peek!long(3),
                row.peek!string(4), row.peek!long(5) != 0, row.peek!string(6));
        return r;
    }

    Notification addNotification(Notification n)
    {
        auto st = db.prepare("INSERT INTO notifications(user_name, project_id, issue_id, text) VALUES(:u, :p, :i, :t)");
        bindv(st, ":u", n.user); bindv(st, ":p", n.projectId); bindv(st, ":i", n.issueId); bindv(st, ":t", n.text); exec(st);
        n.id = db.lastInsertRowid;
        return n;
    }

    void markRead(string user, long id)
    {
        auto st = db.prepare("UPDATE notifications SET is_read=1 WHERE user_name=:u AND (:i=0 OR id=:i)");
        bindv(st, ":u", user); bindv(st, ":i", id); exec(st);
    }

    // ---- Benutzer
    User[] users()
    {
        User[] r;
        foreach (row; db.execute("SELECT id, name, role, full_name, email, active FROM users ORDER BY name"))
            r ~= User(row.peek!long(0), row.peek!string(1), row.peek!string(2), row.peek!string(3), row.peek!string(4), row.peek!long(5) != 0);
        return r;
    }

    bool findUser(string name, out UserRecord u)
    {
        auto st = db.prepare("SELECT id, name, role, salt, hash, full_name, email, active FROM users WHERE name=:n");
        bindv(st, ":n", name);
        foreach (row; st.execute())
        {
            u = UserRecord(row.peek!long(0), row.peek!string(1), row.peek!string(2), row.peek!string(3), row.peek!string(4),
                row.peek!string(5), row.peek!string(6), row.peek!long(7) != 0);
            return true;
        }
        return false;
    }

    User addUser(UserRecord u)
    {
        auto st = db.prepare("INSERT INTO users(name, role, salt, hash, full_name, email, active) VALUES(:n, :r, :s, :h, :f, :e, :ac)");
        bindv(st, ":n", u.name); bindv(st, ":r", u.role); bindv(st, ":s", u.salt); bindv(st, ":h", u.hash);
        bindv(st, ":f", u.fullName); bindv(st, ":e", u.email); bindv(st, ":ac", u.active ? 1L : 0L); exec(st);
        return User(db.lastInsertRowid, u.name, u.role, u.fullName, u.email, u.active);
    }

    bool updateProfile(long id, string fullName, string email, bool active)
    {
        auto st = db.prepare("UPDATE users SET full_name=:f, email=:e, active=:ac WHERE id=:i");
        bindv(st, ":f", fullName); bindv(st, ":e", email); bindv(st, ":ac", active ? 1L : 0L); bindv(st, ":i", id); exec(st);
        return db.changes > 0;
    }

    bool removeUser(long id)
    {
        auto st = db.prepare("DELETE FROM users WHERE id=:i");
        bindv(st, ":i", id); exec(st);
        return db.changes > 0;
    }

    bool setPassword(long id, string salt, string hash)
    {
        auto st = db.prepare("UPDATE users SET salt=:s, hash=:h WHERE id=:i");
        bindv(st, ":s", salt); bindv(st, ":h", hash); bindv(st, ":i", id); exec(st);
        return db.changes > 0;
    }

    long countUsers() { return db.execute("SELECT COUNT(*) FROM users").oneValue!long; }

    bool setRole(long id, string role)
    {
        auto st = db.prepare("UPDATE users SET role=:r WHERE id=:i");
        bindv(st, ":r", role); bindv(st, ":i", id); exec(st);
        return db.changes > 0;
    }

    // ---- Roles
    private static Role rowRole(Row r)
    {
        auto perms = r.peek!string(3).split(",").filter!(p => p.length > 0).array;
        return Role(r.peek!long(0), r.peek!string(1), r.peek!string(2), perms, r.peek!long(4) != 0);
    }

    Role[] roles()
    {
        Role[] r;
        foreach (row; db.execute("SELECT id, name, description, permissions, builtin FROM roles ORDER BY builtin DESC, name"))
            r ~= rowRole(row);
        return r;
    }

    bool findRole(string name, out Role r)
    {
        auto st = db.prepare("SELECT id, name, description, permissions, builtin FROM roles WHERE name=:n");
        bindv(st, ":n", name);
        foreach (row; st.execute()) { r = rowRole(row); return true; }
        return false;
    }

    bool getRole(long id, out Role r)
    {
        auto st = db.prepare("SELECT id, name, description, permissions, builtin FROM roles WHERE id=:i");
        bindv(st, ":i", id);
        foreach (row; st.execute()) { r = rowRole(row); return true; }
        return false;
    }

    Role addRole(Role r)
    {
        auto st = db.prepare("INSERT INTO roles(name, description, permissions, builtin) VALUES(:n, :d, :p, :b)");
        bindv(st, ":n", r.name); bindv(st, ":d", r.description); bindv(st, ":p", r.permissions.join(","));
        bindv(st, ":b", r.builtin ? 1L : 0L); exec(st);
        r.id = db.lastInsertRowid;
        return r;
    }

    bool updateRole(Role r)
    {
        auto st = db.prepare("UPDATE roles SET description=:d, permissions=:p WHERE id=:i");
        bindv(st, ":d", r.description); bindv(st, ":p", r.permissions.join(",")); bindv(st, ":i", r.id); exec(st);
        return db.changes > 0;
    }

    bool removeRole(long id)
    {
        auto st = db.prepare("DELETE FROM roles WHERE id=:i AND builtin=0");
        bindv(st, ":i", id); exec(st);
        return db.changes > 0;
    }

    long usersWithRole(string name)
    {
        auto st = db.prepare("SELECT COUNT(*) FROM users WHERE role=:n");
        bindv(st, ":n", name);
        return st.execute().oneValue!long;
    }

    // ---- Attachments (metadata; content lives in the BlobStorage)
    private enum acols = "id, project_id, issue_id, name, content_type, size, storage_key, uploaded_by, created";

    private static Attachment rowAttachment(Row r)
    {
        return Attachment(r.peek!long(0), r.peek!long(1), r.peek!long(2), r.peek!string(3), r.peek!string(4),
            r.peek!long(5), r.peek!string(6), r.peek!string(7), r.peek!string(8));
    }

    Attachment[] attachmentsOf(long projectId, long issueId = -1)
    {
        Attachment[] r;
        auto st = db.prepare("SELECT " ~ acols ~ " FROM attachments WHERE project_id=:p AND (:i < 0 OR issue_id=:i) ORDER BY id DESC");
        bindv(st, ":p", projectId); bindv(st, ":i", issueId);
        foreach (row; st.execute()) r ~= rowAttachment(row);
        return r;
    }

    bool getAttachment(long id, out Attachment a)
    {
        auto st = db.prepare("SELECT " ~ acols ~ " FROM attachments WHERE id=:i");
        bindv(st, ":i", id);
        foreach (row; st.execute()) { a = rowAttachment(row); return true; }
        return false;
    }

    Attachment addAttachment(Attachment a)
    {
        auto st = db.prepare("INSERT INTO attachments(project_id, issue_id, name, content_type, size, storage_key, uploaded_by)
            VALUES(:p, :i, :n, :t, :s, :k, :u)");
        bindv(st, ":p", a.projectId); bindv(st, ":i", a.issueId); bindv(st, ":n", a.name); bindv(st, ":t", a.contentType);
        bindv(st, ":s", a.size); bindv(st, ":k", a.storageKey); bindv(st, ":u", a.uploadedBy); exec(st);
        a.id = db.lastInsertRowid;
        Attachment saved;
        if (getAttachment(a.id, saved)) return saved;   // with created timestamp
        return a;
    }

    bool removeAttachment(long id)
    {
        auto st = db.prepare("DELETE FROM attachments WHERE id=:i");
        bindv(st, ":i", id); exec(st);
        return db.changes > 0;
    }

    void usage(long projectId, out long count, out long bytes)
    {
        auto st = db.prepare("SELECT COUNT(*), COALESCE(SUM(size), 0) FROM attachments WHERE project_id=:p");
        bindv(st, ":p", projectId);
        foreach (row; st.execute()) { count = row.peek!long(0); bytes = row.peek!long(1); }
    }
}
