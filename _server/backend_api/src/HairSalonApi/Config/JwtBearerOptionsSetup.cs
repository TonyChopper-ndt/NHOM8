using System.Text.Json;
using HairSalonApi.Models;
using HairSalonApi.Repositories;
using HairSalonApi.Services;
using Microsoft.AspNetCore.Authentication.JwtBearer;
using Microsoft.Extensions.Options;
using Microsoft.IdentityModel.Tokens;

namespace HairSalonApi.Config;

/// <summary>
/// Configures JwtBearer authentication with HS256 enforcement, server-side session validation,
/// security audit logging, and Unified Error Envelope 401/403 responses.
/// </summary>
public sealed class JwtBearerOptionsSetup : IConfigureNamedOptions<JwtBearerOptions>
{
    private const string AuthErrorCodeKey = "AuthErrorCode";
    private const string ValidatedSessionKey = "ValidatedSession";

    private static readonly JsonSerializerOptions JsonOptions = new()
    {
        PropertyNamingPolicy = JsonNamingPolicy.CamelCase
    };

    private readonly IOptions<JwtOptions> _jwtOptions;
    private readonly JwtKeyProvider _jwtKeyProvider;
    private readonly IClockProvider _clock;

    public JwtBearerOptionsSetup(IOptions<JwtOptions> jwtOptions, JwtKeyProvider jwtKeyProvider, IClockProvider clock)
    {
        _jwtOptions = jwtOptions;
        _jwtKeyProvider = jwtKeyProvider;
        _clock = clock;
    }

    public void Configure(string? name, JwtBearerOptions options)
    {
        if (!string.Equals(name, JwtBearerDefaults.AuthenticationScheme, StringComparison.Ordinal))
        {
            return;
        }

        var jwt = _jwtOptions.Value;
        options.MapInboundClaims = false;
        options.RequireHttpsMetadata = false;
        options.TokenValidationParameters = new TokenValidationParameters
        {
            NameClaimType = "sub",
            RoleClaimType = "role",
            ValidAlgorithms = [SecurityAlgorithms.HmacSha256],
            ValidateIssuer = true,
            ValidIssuer = jwt.Issuer,
            ValidateAudience = true,
            ValidAudience = jwt.Audience,
            ValidateIssuerSigningKey = true,
            IssuerSigningKey = _jwtKeyProvider.GetSigningKey(),
            ValidateLifetime = true,
            ClockSkew = TimeSpan.FromMinutes(1),
            LifetimeValidator = (notBefore, expires, _, _) =>
            {
                var now = _clock.UtcNow;
                var nbfOk = !notBefore.HasValue || now >= notBefore.Value.AddMinutes(-1);
                var expOk = !expires.HasValue || now <= expires.Value.AddMinutes(1);
                return nbfOk && expOk;
            }
        };

        options.Events = new JwtBearerEvents
        {
            OnTokenValidated = async context =>
            {
                var subValue = context.Principal?.FindFirst("sub")?.Value;
                var sidValue = context.Principal?.FindFirst("sid")?.Value;

                if (!int.TryParse(subValue, out var userId) || !Guid.TryParse(sidValue, out var sessionId))
                {
                    context.HttpContext.Items[AuthErrorCodeKey] = ErrorCodes.Unauthorized;
                    context.Fail("Missing required sub or sid claims.");
                    return;
                }

                var sessionRepo = context.HttpContext.RequestServices.GetRequiredService<ISessionRepository>();
                var clock = context.HttpContext.RequestServices.GetRequiredService<IClockProvider>();

                var session = await sessionRepo.GetSessionForValidationAsync(
                    sessionId, userId, context.HttpContext.RequestAborted);

                if (session is null || !session.UserIsActive || session.IsRevoked)
                {
                    context.HttpContext.Items[AuthErrorCodeKey] = ErrorCodes.SessionRevoked;
                    context.Fail("Session has been revoked or does not exist.");
                    return;
                }

                if (session.ExpiresAtUtc <= clock.UtcNow)
                {
                    context.HttpContext.Items[AuthErrorCodeKey] = ErrorCodes.Unauthorized;
                    context.Fail("Session has expired.");
                    return;
                }

                context.HttpContext.Items[ValidatedSessionKey] = session;
            },
            OnAuthenticationFailed = context =>
            {
                if (!context.HttpContext.Items.ContainsKey(AuthErrorCodeKey))
                {
                    context.HttpContext.Items[AuthErrorCodeKey] = ErrorCodes.Unauthorized;
                }

                return Task.CompletedTask;
            },
            OnChallenge = async context =>
            {
                context.HandleResponse();
                if (context.Response.HasStarted)
                {
                    return;
                }

                var code = context.HttpContext.Items.TryGetValue(AuthErrorCodeKey, out var val) && val is string s
                    ? s
                    : ErrorCodes.Unauthorized;

                var auditLogger = context.HttpContext.RequestServices.GetRequiredService<ISecurityAuditLogger>();
                var traceId = context.HttpContext.TraceIdentifier;
                var remoteIp = context.HttpContext.Connection.RemoteIpAddress?.ToString() ?? "unknown";
                int? userId = int.TryParse(context.HttpContext.User?.FindFirst("sub")?.Value, out var uid) ? uid : null;

                auditLogger.LogAuthzDenied(
                    traceId,
                    context.Request.Path.Value ?? "/",
                    context.Request.Method,
                    StatusCodes.Status401Unauthorized,
                    userId,
                    remoteIp,
                    code);

                context.Response.StatusCode = StatusCodes.Status401Unauthorized;
                context.Response.ContentType = "application/json; charset=utf-8";
                var payload = new ErrorResponse(
                    code,
                    ErrorCodes.GetDefaultMessage(code),
                    null,
                    traceId);
                await context.Response.WriteAsync(JsonSerializer.Serialize(payload, JsonOptions));
            },
            OnForbidden = async context =>
            {
                if (context.Response.HasStarted)
                {
                    return;
                }

                var auditLogger = context.HttpContext.RequestServices.GetRequiredService<ISecurityAuditLogger>();
                var traceId = context.HttpContext.TraceIdentifier;
                var remoteIp = context.HttpContext.Connection.RemoteIpAddress?.ToString() ?? "unknown";
                int? userId = int.TryParse(context.HttpContext.User?.FindFirst("sub")?.Value, out var uid) ? uid : null;

                auditLogger.LogAuthzDenied(
                    traceId,
                    context.Request.Path.Value ?? "/",
                    context.Request.Method,
                    StatusCodes.Status403Forbidden,
                    userId,
                    remoteIp,
                    ErrorCodes.Forbidden);

                context.Response.StatusCode = StatusCodes.Status403Forbidden;
                context.Response.ContentType = "application/json; charset=utf-8";
                var payload = new ErrorResponse(
                    ErrorCodes.Forbidden,
                    ErrorCodes.GetDefaultMessage(ErrorCodes.Forbidden),
                    null,
                    traceId);
                await context.Response.WriteAsync(JsonSerializer.Serialize(payload, JsonOptions));
            }
        };
    }

    public void Configure(JwtBearerOptions options) =>
        Configure(JwtBearerDefaults.AuthenticationScheme, options);
}
