module uim.neko.domain.entities.user;

/// role: name of a Role. Inactive users cannot log in and cannot become responsible for issues.
struct User { long id; string name; string role = "user"; string fullName; string email; bool active = true; }

/// Internal only (password hash)
struct UserRecord { long id; string name; string role; string salt; string hash; string fullName; string email; bool active = true; }

/// Notification for a user. text is a message key with arguments: "key|arg1|arg2" (older rows: plain text)
struct Notification { long id; string user; long projectId; long issueId; string text; bool read; string created; }
