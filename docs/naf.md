# NAF v4 description – Neko-Projects

## C1 Concepts (capabilities)
| Capability | Description |
|---|---|
| Work planning | projects, boards, sprints, backlog, epics, timeline (Gantt) with start/due dates and dependencies |
| Work tracking | issues, status flow todo → in progress → done, links, comments, notifications |
| Reporting | dashboard, burndown, velocity, reports (Markdown/HTML/Excel), printing |
| Data exchange | JSON/CSV import and export |
| Document management | project files and issue attachments |
| Access control | authentication, role-based permissions, user administration (profile, activation, reassignment) |
| Responsibility | exactly one active responsible user per issue |
| Localisation | English and German user interface and messages |

## L Logical specifications
- **L2 Logical scenario** – a user signs in, selects project and board in the left sidebar, works on issues (board/backlog), attaches files in the issue dialog, follows notifications in the right side panel; an administrator maintains users, roles and the permission matrix.
- **L4 Logical activities** – create/edit/move issue, start/complete sprint, upload/download/delete file, export/import, assign role, create/deactivate user, reassign open issues, reschedule issue in the timeline.
- **L7 Logical data model** – Project 1–n Board, Sprint, Epic, Issue; Issue 1–n Comment, Attachment, IssueLink, StatusLog; User n–1 Role; Issue n–1 User (responsible, mandatory); Role n–n Permission (set of strings); Attachment → blob in BlobStorage.

## P Physical resources
| Resource | Technology |
|---|---|
| Web/API server | D, vibe.d 0.10.7 (HTTP, sessions, Diet templates) |
| Client | browser or webview desktop window; tabler.io, vanilla JS |
| Database | SQLite (d2sqlite3), file `neko-projects.db`, WAL |
| File storage | filesystem (`data/files`, sharded by project) or memory |
| Deployment | single binary; Docker/Podman image, volume `/data`, TLS reverse proxy |

## S Service specifications
- **REST service** `/api/*` – JSON, session cookie, permission per route, translated errors.
- **Web service** `/` – server-rendered shell (Diet) plus static assets.

## A Architecture meta data
- Style: clean hexagonal architecture (domain → ports → application → adapters).
- Quality attributes: least privilege (server-side checks on every request, role resolved per request), safe file handling (sanitised names, opaque storage keys, no inline HTML/SVG, nosniff, CSP sandbox), configurability (defaults → config file → environment), offline capability (local vendor assets).
