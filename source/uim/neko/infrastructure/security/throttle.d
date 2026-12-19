module uim.neko.infrastructure.security.throttle;

import std.datetime.systime : Clock;

/// Simple brake against password guessing: n failures per user name -> lock for some seconds (in memory)
class LoginThrottle
{
    private struct Attempts { int fails; long lockedUntil; }
    private Attempts[string] attempts;
    private int maxFails;
    private long lockSeconds;

    this(int maxFails = 5, long lockSeconds = 300) { this.maxFails = maxFails; this.lockSeconds = lockSeconds; }

    bool locked(string name)
    {
        auto a = name in attempts;
        return a && a.lockedUntil > Clock.currTime.toUnixTime();
    }

    void success(string name) { attempts.remove(name); }

    void failure(string name)
    {
        if (attempts.length > 10_000) attempts = null;   // bound memory
        auto b = name in attempts;
        if (!b) { attempts[name] = Attempts(); b = name in attempts; }
        if (++b.fails >= maxFails) { b.fails = 0; b.lockedUntil = Clock.currTime.toUnixTime() + lockSeconds; }
    }
}
