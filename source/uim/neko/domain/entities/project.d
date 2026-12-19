module uim.neko.domain.entities.project;

struct Project { long id; string key; string name; }

/// state: "planned" | "active" | "closed"
struct Sprint { long id; long projectId; string name; string state = "planned"; string startedAt; string endedAt; }

/// Board of a project. type: "scrum" (active sprint) | "kanban" (all running issues)
struct Board { long id; long projectId; string name; string type = "scrum"; }

/// Epic: parent topic for issues of one project. status: "open" | "done"
struct Epic { long id; long projectId; string key; string name; string description; string color = "blue"; string status = "open"; }
