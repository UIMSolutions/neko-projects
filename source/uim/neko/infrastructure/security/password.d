module uim.neko.infrastructure.security.password;

import std.digest : toHexString;
import std.digest.sha : sha256Of;
import std.stdio : File;
import std.uuid : randomUUID;
import uim.neko.ports.services.security;

/// Salted, iterated SHA-256 (compatible with existing databases). For production replace with Argon2/bcrypt.
class Sha256PasswordHasher : PasswordHasher
{
    string newSalt() { return randomUUID().toString(); }

    string hash(string salt, string pw)
    {
        auto h = sha256Of(salt ~ pw);
        foreach (_; 0 .. 20_000) h = sha256Of(h[], salt, pw);
        return toHexString(h).idup;
    }

    bool verify(string salt, string pw, string expected)
    {
        auto a = hash(salt, pw);
        if (a.length != expected.length) return false;
        ubyte d = 0;
        foreach (i; 0 .. a.length) d |= cast(ubyte)(a[i] ^ expected[i]);
        return d == 0;
    }

    string randomPassword()
    {
        ubyte[12] buf;
        try
        {
            auto f = File("/dev/urandom", "rb");
            f.rawRead(buf[]);
            return toHexString(buf[]).idup;
        }
        catch (Exception)   // no /dev/urandom (non-Linux): UUID v4 from the system RNG
            return randomUUID().toString()[0 .. 24];
    }
}
