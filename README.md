# Neko-Projects

Project and issue tracking (Jira-like): **vibe.d 0.10.7** backend (D, clean hexagonal architecture), **tabler.io** frontend rendered from Diet templates, optional **webview** desktop window, **SQLite** persistence and a pluggable **file storage**.

## Personal project calendar

Open `/calendar` after signing in to Projects. The monthly agenda lists the start and due
dates of open issues assigned to the signed-in Projects user. Use `?lang=de` or `?lang=en`.
The read-only `GET /api/me/calendar` endpoint checks the current session on every request.
It returns only key, title, startDate and dueDate. Calendar dates stay in YYYY-MM-DD form.
There is no cross-origin API access, server-to-server credential or offline copy.

Embedding is disabled by default. To enable the [Workspace calendar](https://github.com/UIMSolutions/neko-workspace#projektkalender)
set `NEKO_WORKSPACE_ORIGIN=https://workspace.example.org` (or `web.workspaceOrigin` in JSON)
on Projects. Set `NEKO_PROJECTS_ORIGIN=https://projects.example.org` on Workspace.
Use separate trusted HTTPS hosts on the same site, secure host-only session cookies
(`NEKO_SECURE_COOKIE=true` on Projects) and exact origins without a trailing slash.
Only the calendar page allows that frame ancestor. Preserve its CSP and ensure proxy
framing rules permit this page only. Keep other pages protected. A Workspace session
does not authenticate a Projects user. Sign out of both applications on shared devices.

Build the server with `dub build -c server --compiler=ldc2` and run `python3 tests/entry_links.py`
with Playwright and Chromium. The two-server test lives in Workspace.

## Features
- Projects with boards (scrum/kanban), sprints (plan, start, complete), backlog, kanban board with drag & drop
- Issues with type (story, feature, improvement, task, sub-task, bug, incident, spike, documentation), priority, **responsible user** (mandatory), story points, epic, sprint, start and due date; comments; links (blocks / relates / duplicates)
- Epics with colour, status and progress; dashboard with KPIs, distributions, velocity and burndown
- Search across projects, filter bar, notifications
- Import/export: JSON, CSV (incl. Jira CSV), Excel, Markdown, print-ready HTML; print views
- **Collapsible left sidebar** – project/board selection and navigation; collapses to an icon rail (`«` or key `[`), overlay on small screens
- **Collapsible right side panel** – notifications and a project overview (active sprint, my open issues, recent files); toggle with 🔔 or `]`
- **Roles & permissions (RBAC)** – 16 fine-grained permissions, built-in roles `admin`, `user`, `viewer`, custom roles, permission matrix UI; enforced on every API request, the UI hides what you may not do
- **English and German** – UI, server error messages, notifications and reports; switch in the header, default from browser/`Accept-Language`
- **File storage** – project files and issue attachments, drag & drop upload, size limit, safe download (no inline HTML/SVG), files are deleted with their issue/project
- **User management** – create users with full name, e-mail, role; edit, (de)activate, reset password; see each user's open issues and hand them over to another user. Inactive users cannot log in or be made responsible. A user with open issues can only be deleted after reassignment; the last active admin and your own account are protected
- **One responsible user per issue** – every issue has exactly one responsible, active user (defaults to the creator); CSV/JSON imports fall back to the importing user and report a warning
- **Timeline (Gantt)** – bars from start to due date, zoom day/week/month, grouping by epic, sprint or responsible user, sprint/epic summary bars, today line, overdue marking, "blocks" dependency arrows with conflict warning; drag a bar to move it, drag its edges to change start/due; unscheduled issues listed with one-click planning

## Quick start
    dub run                        # desktop window (needs libwebview)
    dub build -c server && ./neko-projects   # headless server on http://127.0.0.1:8080
    dub test -c unittest           # unit tests

On first start the user **admin** is created with a random password, printed once on the console – or with the password from `NEKO_ADMIN_PASSWORD` (min. 8 characters) if set. Change it after login (click your name).

Lost the admin password? `./neko-projects --reset-admin [password]` sets a new one (random if omitted), makes `admin` an active administrator again and exits. In Docker: `docker exec neko /app/neko-projects --reset-admin` (stop the container first if the database is busy).

Databases from earlier versions are upgraded in place (new tables `roles`, `attachments`; existing users keep their role `admin`/`user`).

**Renamed from jira-vibed:** the old variables `JIRA_*` are still read when the matching `NEKO_*` is not set. If the configured database file does not exist yet but a `jira.db` lies in the same directory, it is renamed (with `-wal`/`-shm`) on start – quit the old program first. JSON exports of jira-vibed can still be imported.

## Application links

Open these paths on the Neko Projects server, with or without a trailing slash.

| Path | View in the selected project |
| --- | --- |
| `/apps/projects` | Dashboard |
| `/apps/kanban` | Board |
| `/apps/todos` | Backlog with the existing issue filters |
| `/apps/gantt` | Timeline |

The first three paths match earlier UIM application mounts. Gantt is a new shortcut.
These links select existing views once after authentication. They keep the saved view
preference and use normal access checks. The backlog includes the project's issues,
not just tasks assigned to the signed-in user. No data is imported.

To test the links, build the server with `dub build -c server` and run
`python3 tests/entry_links.py` with Python Playwright and its Chromium installed (or set `CHROMIUM_PATH` to a Chromium executable).
The test starts a loopback server with a temporary database and blocks external browser requests.

## Configuration
Defaults → `config/default.json` (path: `NEKO_CONFIG`) → environment variables (highest priority).

| Variable | Default | Meaning |
|---|---|---|
| `NEKO_PORT` / `NEKO_BIND` | `8080` / `127.0.0.1` | listener |
| `NEKO_SECURE_COOKIE` | `0` | `1`: session cookie only via HTTPS (behind a TLS proxy) |
| `NEKO_DB` | `neko-projects.db` | SQLite file |
| `NEKO_PUBLIC` | `public` | static assets (css, js, vendor) |
| `NEKO_LANG` | `en` | default language (`en`, `de`) when the browser sends nothing usable |
| `NEKO_STORAGE` | `filesystem` | `filesystem` or `memory` (files lost on restart) |
| `NEKO_FILES` | `data/files` | root directory of the file storage |
| `NEKO_MAX_UPLOAD_MB` | `25` | max. size per file |
| `NEKO_MAX_REQUEST_MB` | `64` | max. request size (raised automatically above the upload limit) |
| `NEKO_EXPORTS` | `exports` | target of "save on server" |
| `NEKO_ADMIN_PASSWORD` | – | password of `admin` on first start (otherwise random) |
| `NEKO_LOG_LEVEL` | `info` | `debug`, `info`, `warn`, `error` |

## Roles & permissions
| Permission | admin | user | viewer |
|---|:-:|:-:|:-:|
| `project.manage` (projects, boards) | ✓ | | |
| `sprint.manage` | ✓ | ✓ | |
| `issue.create` / `issue.edit` / `issue.delete` | ✓ | ✓ | |
| `comment.create`, `epic.manage`, `link.manage` | ✓ | ✓ | |
| `file.view` | ✓ | ✓ | ✓ |
| `file.upload` / `file.delete` | ✓ | ✓ | |
| `data.export` | ✓ | ✓ | ✓ |
| `data.import` (CSV into a project) | ✓ | ✓ | |
| `data.admin` (export all, JSON import, save on server) | ✓ | | |
| `user.manage`, `role.manage` | ✓ | | |

Rules: `admin` always has every permission; built-in roles cannot be deleted; a role in use cannot be deleted; you cannot change your own role; the last administrator cannot be removed or downgraded. Roles are resolved from the database on every request, so changes apply immediately.

## Architecture
Clean hexagonal architecture under `source/uim/neko/` – see [docs/uml.md](docs/uml.md) and [docs/naf.md](docs/naf.md).

| Layer | Content |
|---|---|
| `domain/` | entities (project, issue, user, role, attachment), enumerations (issue, permission), types, exceptions (message keys), rules |
| `ports/` | driven ports: repositories, `BlobStorage`, `PasswordHasher` |
| `application/` | services (project, issue, epic, link, auth, role, file, transfer, dashboard, report, i18n), DTOs, use cases (remove project/issue incl. files) |
| `infrastructure/` | configuration (`AppConfig`), security (password hashing, login throttle), logging |
| `persistence/` | `SqliteStore` (all repositories), in-memory repositories, filesystem/memory blob storage, schema |
| `presentation/` | `http/` REST API with permission guard and translated errors, `web/` Diet page |
| `views/` | Diet templates: layout, sidebars, header, dialogs |
| `public/` | `js/app.js` (views), `js/i18n.js` (EN/DE texts), `css/app.css` |

## REST API (selection)
All routes under `/api`, JSON, session cookie. Errors: `{"error": "..."}` in the request language (`X-Lang` header, `?lang=`, cookie `lang` or `Accept-Language`); 401 not logged in, 403 missing permission, 404 not found, 400 invalid.

| Method & path | Permission |
|---|---|
| `GET /api/me` → name, fullName, role, permissions | logged in |
| `GET /api/me/issues` (my open issues), `GET /api/users/directory` (active users: name, fullName) | logged in |
| `PUT /api/issues/:id/schedule` `{startDate, dueDate}` (YYYY-MM-DD, may be empty) | `issue.edit` |
| `GET /api/users` (incl. `openIssues`), `POST /api/users` `{name, password, role, fullName, email}` | `user.manage` |
| `PUT /api/users/:id` `{fullName, email, active}`, `GET /api/users/:id/issues` | `user.manage` |
| `POST /api/users/:id/reassign` `{to}` → `{moved}`; `DELETE /api/users/:id` (refused while open issues exist) | `user.manage` |
| `GET/POST /api/roles`, `PUT/DELETE /api/roles/:id`, `GET /api/permissions` | `role.manage` (read also `user.manage`) |
| `PUT /api/users/:id/role` | `user.manage` |
| `GET /api/projects/:pid/files[?issue=n]`, `GET /api/files/:id[?inline=1]` | `file.view` |
| `POST /api/projects/:pid/files` (multipart `file`, optional `issue`) | `file.upload` |
| `DELETE /api/files/:id` | `file.delete` |
| `PUT /api/issues/:id/status` | `issue.edit` |

## Deployment (Docker / Podman)
    docker build -t neko-projects .
    docker run -d --name neko -p 127.0.0.1:8080:8080 -v neko-data:/data neko-projects
    docker logs neko          # first admin password

Database, files (`/data/files`) and exports live in the volume `/data`; backup = back up the volume. Compose: `docker compose up -d --build`; Podman quadlet: `deploy/neko-projects.container`. Put a TLS reverse proxy in front and set `NEKO_SECURE_COOKIE=1`.

## Offline
Tabler is loaded from `public/vendor/` if present, otherwise from the CDN (see `public/vendor/README.txt`).

## Known limitations
- Permissions are global (per role), not per project.
- Sessions and the login throttle live in memory (restart = log in again).
- Password hash: salted, iterated SHA-256 (kept for compatibility) – replace with Argon2/bcrypt for production.
- File attachments are not part of the JSON export.
- Existing databases are migrated on start (new columns `issues.start_date/due_date`, `users.full_name/email/active`); issues without a responsible user keep their empty value until they are next edited.
