module uim.neko.ports.services.security;

/// Driven port: password hashing and secrets (implemented in infrastructure.security)
interface PasswordHasher
{
    string newSalt();
    string hash(string salt, string password);
    bool verify(string salt, string password, string expectedHash);
    /// Random password for the first administrator
    string randomPassword();
}
