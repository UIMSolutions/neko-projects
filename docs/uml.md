# UML – Neko-Projects

## Component diagram (hexagonal)
```mermaid
flowchart LR
  subgraph Presentation
    WEB[web/pages.d<br/>Diet: views/index.dt]
    API[http/api.d<br/>REST routes]
    CTX[http/context.d<br/>RouteFactory: session, permission, i18n errors]
  end
  subgraph Application
    AUTH[AuthService]; ROLE[RoleService]; PROJ[ProjectService]; ISS[IssueService]
    EPIC[EpicService]; LINK[LinkService]; FILE[FileService]; TX[TransferService]
    DASH[DashboardService]; REP[ReportService]; I18N[i18n tr()]
    UC[RemoveProjectUseCase<br/>RemoveIssueUseCase]
  end
  subgraph Domain
    ENT[Entities: Project, Sprint, Board, Epic, Issue, Comment, IssueLink, User, Role, Attachment]
    PERM[Permission, BuiltinRole]; EXC[DomainException + key]
  end
  subgraph Ports
    REPO[Repositories]; BLOB[BlobStorage]; HASH[PasswordHasher]
  end
  subgraph Persistence
    SQL[SqliteStore]; MEMR[Memory*Repository]; FS[FilesystemBlobStorage]; MEMB[MemoryBlobStorage]
  end
  subgraph Infrastructure
    CFG[AppConfig]; SEC[Sha256PasswordHasher, LoginThrottle]; LOG[logging]
  end
  WEB --> CTX
  API --> CTX --> AUTH & ROLE
  API --> PROJ & ISS & EPIC & LINK & FILE & TX & DASH & REP & UC
  UC --> PROJ & ISS & FILE
  Application --> Domain
  Application --> Ports
  SQL -.implements.-> REPO
  MEMR -.implements.-> REPO
  FS -.implements.-> BLOB
  MEMB -.implements.-> BLOB
  SEC -.implements.-> HASH
```

## Class diagram – roles, permissions, files
```mermaid
classDiagram
  class Role { long id; string name; string description; string[] permissions; bool builtin; has(p) bool }
  class User { long id; string name; string role; string fullName; string email; bool active }
  class Issue { long id; string key; string assignee; string startDate; string dueDate; Status status }
  class Attachment { long id; long projectId; long issueId; string name; string contentType; long size; string storageKey; string uploadedBy; string created }
  class RoleRepository { <<interface>> roles(); findRole(); getRole(); addRole(); updateRole(); removeRole(); usersWithRole() }
  class AttachmentRepository { <<interface>> attachmentsOf(); getAttachment(); addAttachment(); removeAttachment(); usage() }
  class BlobStorage { <<interface>> put(); get(); exists(); remove() }
  class RoleService { ensureBuiltins(); create(); update(); remove(); permissionsOf(role); can(); authorize() }
  class AuthService { login(); find(); isActive(); people(); create(); updateProfile(); setRole(); remove(); changePassword(); resetPassword(); ensureAdmin() }
  class IssueService { create(); update(); schedule(); assignedTo(); reassignOpen(); checkResponsible() }
  class RemoveUserUseCase { execute(id, actor) }
  class FileService { upload(); list(); get(); content(); remove(); removeForProject(); removeForIssue(); inlineSafe() }
  User --> Role : role name
  Issue --> User : responsible (1)
  IssueService --> UserRepository : responsible must be active
  RemoveUserUseCase --> AuthService
  RemoveUserUseCase --> IssueService : no open issues
  RoleService --> RoleRepository
  AuthService --> RoleRepository
  FileService --> AttachmentRepository
  FileService --> BlobStorage
  SqliteStore ..|> RoleRepository
  SqliteStore ..|> AttachmentRepository
  MemoryAttachmentRepository ..|> AttachmentRepository
  FilesystemBlobStorage ..|> BlobStorage
  MemoryBlobStorage ..|> BlobStorage
```

## Sequence – protected request
```mermaid
sequenceDiagram
  participant B as Browser (app.js)
  participant R as RouteFactory.secured(perm)
  participant A as AuthService
  participant RS as RoleService
  participant S as Service
  B->>R: POST /api/projects/1/files (X-Lang: de)
  R->>A: find(session user)
  A-->>R: User(role)
  R->>RS: permissionsOf(role)
  alt missing permission
    R-->>B: 403 {"error":"Fehlende Berechtigung: Dateien hochladen"}
  else allowed
    R->>S: upload(...)
    S-->>R: Attachment / DomainException(key,args)
    R-->>B: 201 AttachmentDto / 4xx tr(lang,key,args)
  end
```

## Sequence – move a bar in the timeline
```mermaid
sequenceDiagram
  participant B as Browser (Gantt)
  participant A as API
  participant I as IssueService
  participant R as IssueRepository
  B->>A: PUT /api/issues/:id/schedule {startDate, dueDate}
  A->>A: require issue.edit
  A->>I: schedule(id, start, due)
  I->>I: checkSchedule (valid dates, start <= due)
  I->>R: update(issue)
  A-->>B: 200 issue
```
