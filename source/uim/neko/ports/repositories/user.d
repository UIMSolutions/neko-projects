module uim.neko.ports.repositories.user;

import uim.neko.domain;

/// Driven ports: users, roles, notifications
interface UserRepository
{
    User[] users();
    bool findUser(string name, out UserRecord u);
    User addUser(UserRecord u);
    bool removeUser(long id);
    long countUsers();
    bool setPassword(long id, string salt, string hash);
    bool setRole(long id, string role);
    bool updateProfile(long id, string fullName, string email, bool active);
}

interface RoleRepository
{
    Role[] roles();
    bool findRole(string name, out Role r);
    bool getRole(long id, out Role r);
    Role addRole(Role r);
    bool updateRole(Role r);
    bool removeRole(long id);
    long usersWithRole(string name);
}

interface NotificationRepository
{
    Notification[] notificationsOf(string user);
    Notification addNotification(Notification n);
    /// id 0 = mark all as read
    void markRead(string user, long id);
}
