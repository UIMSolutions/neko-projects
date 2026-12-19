module uim.neko.domain.exceptions;

/// Base of all business errors. msg is a message key (see application.services.i18n), args fill {0}, {1}, ...
class DomainException : Exception
{
    string[] args;
    this(string key, string[] args = null, string file = __FILE__, size_t line = __LINE__)
    {
        super(key, file, line);
        this.args = args;
    }
}

/// 400: invalid input or business rule violated
class ValidationException : DomainException
{
    this(string key, string[] args = null, string file = __FILE__, size_t line = __LINE__) { super(key, args, file, line); }
}

/// 404: entity not found
class NotFoundException : DomainException
{
    this(string key, string[] args = null, string file = __FILE__, size_t line = __LINE__) { super(key, args, file, line); }
}

/// 401: not logged in or login failed
class AuthException : DomainException
{
    this(string key, string[] args = null, string file = __FILE__, size_t line = __LINE__) { super(key, args, file, line); }
}

/// 403: logged in but missing a permission
class ForbiddenException : DomainException
{
    this(string key, string[] args = null, string file = __FILE__, size_t line = __LINE__) { super(key, args, file, line); }
}
