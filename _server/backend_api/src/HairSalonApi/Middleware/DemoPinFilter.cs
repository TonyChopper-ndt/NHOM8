using System.Net;
using System.Security.Cryptography;
using System.Text;
using HairSalonApi.Config;
using HairSalonApi.Models;
using HairSalonApi.Services;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.Filters;
using Microsoft.Extensions.Options;

namespace HairSalonApi.Middleware;

/// <summary>
/// Enforces 3-layer protection on POST /api/v1/demo/reset:
/// 1) DemoMode:Enabled == true
/// 2) Loopback remote IP (127.0.0.1 / ::1)
/// 3) X-Demo-Pin matches configured DemoMode:ResetPin using constant-time SHA-256 comparison.
/// </summary>
public sealed class DemoPinFilter : IAsyncActionFilter
{
    private const string PinHeaderName = "X-Demo-Pin";
    private readonly IOptionsSnapshot<DemoOptions> _demoOptions;
    private readonly ISecurityAuditLogger _auditLogger;

    public DemoPinFilter(
        IOptionsSnapshot<DemoOptions> demoOptions,
        ISecurityAuditLogger auditLogger)
    {
        _demoOptions = demoOptions;
        _auditLogger = auditLogger;
    }

    public Task OnActionExecutionAsync(ActionExecutingContext context, ActionExecutionDelegate next)
    {
        var httpContext = context.HttpContext;
        var traceId = httpContext.TraceIdentifier;
        var remoteIp = httpContext.Connection.RemoteIpAddress;
        if (remoteIp is not null && remoteIp.IsIPv4MappedToIPv6)
        {
            remoteIp = remoteIp.MapToIPv4();
        }

        var remoteIpText = remoteIp?.ToString() ?? "unknown";
        var options = _demoOptions.Value;

        // Layer 1: DemoMode must be enabled
        if (!options.Enabled)
        {
            _auditLogger.LogDemoReset(traceId, remoteIpText, allowed: false, ErrorCodes.DemoModeDisabled);
            context.Result = CreateForbiddenResult(ErrorCodes.DemoModeDisabled, traceId);
            return Task.CompletedTask;
        }

        // Layer 2: Loopback IP only
        if (remoteIp is null || !IPAddress.IsLoopback(remoteIp))
        {
            _auditLogger.LogDemoReset(traceId, remoteIpText, allowed: false, ErrorCodes.DemoLoopbackOnly);
            context.Result = CreateForbiddenResult(ErrorCodes.DemoLoopbackOnly, traceId);
            return Task.CompletedTask;
        }

        // Layer 3: X-Demo-Pin constant-time verification
        var expectedPin = options.ResetPin?.Trim();
        var providedPin = httpContext.Request.Headers[PinHeaderName].FirstOrDefault()?.Trim();

        if (string.IsNullOrWhiteSpace(expectedPin)
            || expectedPin.StartsWith("CHANGE_ME", StringComparison.OrdinalIgnoreCase)
            || string.IsNullOrWhiteSpace(providedPin))
        {
            _auditLogger.LogDemoReset(traceId, remoteIpText, allowed: false, ErrorCodes.DemoPinInvalid);
            context.Result = CreateForbiddenResult(ErrorCodes.DemoPinInvalid, traceId);
            return Task.CompletedTask;
        }

        var expectedHash = SHA256.HashData(Encoding.UTF8.GetBytes(expectedPin));
        var providedHash = SHA256.HashData(Encoding.UTF8.GetBytes(providedPin));

        if (!CryptographicOperations.FixedTimeEquals(expectedHash, providedHash))
        {
            _auditLogger.LogDemoReset(traceId, remoteIpText, allowed: false, ErrorCodes.DemoPinInvalid);
            context.Result = CreateForbiddenResult(ErrorCodes.DemoPinInvalid, traceId);
            return Task.CompletedTask;
        }

        return next();
    }

    private static ObjectResult CreateForbiddenResult(string code, string traceId)
    {
        var payload = new ErrorResponse(
            code,
            ErrorCodes.GetDefaultMessage(code),
            null,
            traceId);

        return new ObjectResult(payload)
        {
            StatusCode = StatusCodes.Status403Forbidden
        };
    }
}
