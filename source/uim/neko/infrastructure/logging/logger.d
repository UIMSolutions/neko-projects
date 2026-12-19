module uim.neko.infrastructure.logging.logger;

import vibe.core.log;

/// Sets the vibe.d log level from the configuration ("debug", "info", "warn", "error")
void configureLogging(string level)
{
    switch (level)
    {
        case "debug": setLogLevel(LogLevel.debug_); break;
        case "warn": setLogLevel(LogLevel.warn); break;
        case "error": setLogLevel(LogLevel.error); break;
        default: setLogLevel(LogLevel.info); break;
    }
}
