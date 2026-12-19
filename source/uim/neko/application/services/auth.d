module uim.neko.application.services.auth;

import std.algorithm : canFind;
import uim.neko.domain;
import uim.neko.ports;

/// Login, accounts and passwords
class AuthService
{
    private UserRepository repo;
    private RoleRepository roles;
    private PasswordHasher hasher;

    enum minPasswordLength = 8;

    this(UserRepository r, RoleRepository ro, PasswordHasher h) { repo = r; roles = ro; hasher = h; }

    User login(string name, string pw)
    {
        UserRecord r;
        if (!repo.findUser(name, r) || !hasher.verify(r.salt, pw, r.hash))
            throw new AuthException("err.login.failed");
        if (!r.active) throw new AuthException("err.login.inactive");
        return toUser(r);
    }

    private static User toUser(UserRecord r) { return User(r.id, r.name, r.role, r.fullName, r.email, r.active); }

    /// Current account of a session; false if it was deleted or deactivated meanwhile
    bool find(string name, out User u)
    {
        UserRecord r;
        if (!repo.findUser(name, r) || !r.active) return false;
        u = toUser(r);
        return true;
    }

    /// true if name is an existing, active user (may be made responsible for issues)
    bool isActive(string name)
    {
        UserRecord r;
        return repo.findUser(name, r) && r.active;
    }

    /// Active users (selection of the responsible user)
    User[] people()
    {
        User[] r;
        foreach (u; repo.users()) if (u.active) r ~= u;
        return r;
    }

    User[] list() { return repo.users(); }

    /// Names of all active users
    string[] names()
    {
        string[] r;
        foreach (u; people()) r ~= u.name;
        return r;
    }

    private void checkPassword(string pw)
    {
        if (pw.length < minPasswordLength) throw new ValidationException("err.password.short");
    }

    private void checkRole(string role)
    {
        Role r;
        if (!roles.findRole(role, r)) throw new ValidationException("err.role.invalid");
    }

    User userById(long id)
    {
        foreach (u; repo.users()) if (u.id == id) return u;
        throw new NotFoundException("err.user.notFound");
    }

    /// true if u is the only active user with the admin role
    private bool lastAdmin(User u)
    {
        if (u.role != BuiltinRole.admin || !u.active) return false;
        long n = 0;
        foreach (o; repo.users()) if (o.role == BuiltinRole.admin && o.active) n++;
        return n <= 1;
    }

    private static void checkProfile(ref string fullName, ref string email)
    {
        import std.string : strip;
        fullName = fullName.strip;
        email = email.strip;
        if (fullName.length > 100) throw new ValidationException("err.user.fullName");
        if (!validEmail(email)) throw new ValidationException("err.user.email");
    }

    User create(string name, string pw, string role, string fullName = "", string email = "")
    {
        name = need(name, "field.name");
        if (name.length > 64 || name.canFind('|')) throw new ValidationException("err.user.name");
        checkProfile(fullName, email);
        UserRecord existing;
        if (repo.findUser(name, existing)) throw new ValidationException("err.user.exists", [name]);
        checkPassword(pw);
        checkRole(role);
        return store(name, pw, role, fullName, email);
    }

    private User store(string name, string pw, string role, string fullName = "", string email = "")
    {
        auto salt = hasher.newSalt();
        return repo.addUser(UserRecord(0, name, role, salt, hasher.hash(salt, pw), fullName, email, true));
    }

    /// Edits full name, e-mail and status. Own account and the last administrator cannot be deactivated.
    User updateProfile(long id, string fullName, string email, bool active, string currentUser)
    {
        auto u = userById(id);
        checkProfile(fullName, email);
        if (!active && u.active)
        {
            if (u.name == currentUser) throw new ValidationException("err.user.selfDeactivate");
            if (lastAdmin(u)) throw new ValidationException("err.user.lastAdmin");
        }
        repo.updateProfile(id, fullName, email, active);
        u.fullName = fullName;
        u.email = email;
        u.active = active;
        return u;
    }

    /// Assigns another role. Own role and the last administrator cannot be changed (lockout protection).
    User setRole(long id, string role, string currentUser)
    {
        checkRole(role);
        auto u = userById(id);
        if (u.name == currentUser) throw new ValidationException("err.user.selfRole");
        if (role != BuiltinRole.admin && lastAdmin(u)) throw new ValidationException("err.user.lastAdmin");
        repo.setRole(id, role);
        u.role = role;
        return u;
    }

    void changePassword(string name, string oldPw, string newPw)
    {
        UserRecord r;
        if (!repo.findUser(name, r) || !hasher.verify(r.salt, oldPw, r.hash))
            throw new ValidationException("err.password.wrong");
        checkPassword(newPw);
        if (newPw == oldPw) throw new ValidationException("err.password.same");
        auto salt = hasher.newSalt();
        repo.setPassword(r.id, salt, hasher.hash(salt, newPw));
    }

    /// Administrator sets a new password for a user
    void resetPassword(long id, string newPw)
    {
        checkPassword(newPw);
        auto salt = hasher.newSalt();
        if (!repo.setPassword(id, salt, hasher.hash(salt, newPw))) throw new NotFoundException("err.user.notFound");
    }

    void remove(long id, string currentUser)
    {
        auto u = userById(id);
        if (u.name == currentUser) throw new ValidationException("err.user.self");
        if (lastAdmin(u)) throw new ValidationException("err.user.lastAdmin");
        repo.removeUser(id);
    }

    /// First start: administrator with a random password. Returns the password, or null if users exist.
    /// Creates user "admin" on an empty database. `initial` (e.g. NEKO_ADMIN_PASSWORD) is used if given,
    /// otherwise a random password is generated. Returns the password, or null if users already exist.
    string ensureAdmin(string initial = null)
    {
        if (repo.countUsers() != 0) return null;
        auto pw = initial.length ? initial : hasher.randomPassword();
        checkPassword(pw);
        store("admin", pw, BuiltinRole.admin);
        return pw;
    }

    /// Recovery (CLI): sets the password of `name` (random if empty), makes it an active administrator;
    /// creates the user if missing. Returns the password.
    string resetAdmin(string name = "admin", string pw = null)
    {
        if (!pw.length) pw = hasher.randomPassword();
        checkPassword(pw);
        UserRecord r;
        if (!repo.findUser(name, r)) { store(name, pw, BuiltinRole.admin); return pw; }
        auto salt = hasher.newSalt();
        repo.setPassword(r.id, salt, hasher.hash(salt, pw));
        repo.setRole(r.id, BuiltinRole.admin);
        repo.updateProfile(r.id, r.fullName, r.email, true);
        return pw;
    }
}
