namespace HairSalonApi.Middleware;

/// <summary>
/// Propagates/generates X-Correlation-Id and enforces standard HTTP security headers
/// including Cache-Control: no-store on sensitive routes (/auth/*, /bookings/*, /demo/*).
/// </summary>
public sealed class CorrelationAndSecurityHeadersMiddleware
{
    private const string CorrelationHeader = "X-Correlation-Id";
    private readonly RequestDelegate _next;

    public CorrelationAndSecurityHeadersMiddleware(RequestDelegate next)
    {
        _next = next;
    }

    public Task InvokeAsync(HttpContext context)
    {
        if (context.Request.Headers.TryGetValue(CorrelationHeader, out var incomingValues))
        {
            var incoming = incomingValues.FirstOrDefault()?.Trim();
            if (!string.IsNullOrEmpty(incoming)
                && incoming.Length <= 64
                && incoming.All(c => char.IsLetterOrDigit(c) || c is '-' or '_' or ':' or '.'))
            {
                context.TraceIdentifier = incoming;
            }
        }

        var traceId = context.TraceIdentifier;
        var path = context.Request.Path.Value ?? string.Empty;
        var requiresNoStore =
            path.StartsWith("/api/v1/auth", StringComparison.OrdinalIgnoreCase)
            || path.StartsWith("/api/v1/bookings", StringComparison.OrdinalIgnoreCase)
            || path.StartsWith("/api/v1/demo", StringComparison.OrdinalIgnoreCase);

        context.Response.OnStarting(() =>
        {
            var headers = context.Response.Headers;
            headers["X-Content-Type-Options"] = "nosniff";
            headers["X-Frame-Options"] = "DENY";
            headers["Referrer-Policy"] = "no-referrer";
            headers[CorrelationHeader] = traceId;

            if (requiresNoStore)
            {
                headers.CacheControl = "no-store";
                headers.Pragma = "no-cache";
            }

            return Task.CompletedTask;
        });

        return _next(context);
    }
}
