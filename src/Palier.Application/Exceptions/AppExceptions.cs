using Palier.Application.Localization;

namespace Palier.Application.Exceptions;

public abstract class AppException(string message) : Exception(message);

public sealed class NotFoundException(string message) : AppException(message);

public sealed class ConflictException(string message) : AppException(message);

public sealed class ForbiddenException(string message) : AppException(message);

public sealed class UnauthorizedException(string? message = null)
    : AppException(message ?? Lang.T("Not signed in.", "Non connecté."));

public sealed class ValidationException(IDictionary<string, string[]> errors)
    : AppException(string.Join(" ", errors.Values.SelectMany(e => e)))
{
    public IDictionary<string, string[]> Errors { get; } = errors;

    public ValidationException(string field, string error)
        : this(new Dictionary<string, string[]> { [field] = [error] }) { }
}
