using System.Globalization;
using System.Text.Json;
using HairSalonApi.Models;
using Microsoft.Data.SqlClient;

namespace HairSalonApi.Middleware;

/// <summary>
/// Global exception handler returning Unified Error Envelope JSON without exposing stack traces or SQL internals.
/// </summary>
public sealed class GlobalExceptionMiddleware
{
    private static readonly JsonSerializerOptions JsonOptions = new()
    {
        PropertyNamingPolicy = JsonNamingPolicy.CamelCase
    };

    private readonly RequestDelegate _next;
    private readonly ILogger<GlobalExceptionMiddleware> _logger;

    public GlobalExceptionMiddleware(RequestDelegate next, ILogger<GlobalExceptionMiddleware> logger)
    {
        _next = next;
        _logger = logger;
    }

    public async Task InvokeAsync(HttpContext context)
    {
        if (context.Request.ContentLength is > 65_536)
        {
            _logger.LogWarning("Request body over 64KB rejected status=413 traceId={TraceId}", context.TraceIdentifier);
            await WriteErrorAsync(
                context,
                StatusCodes.Status413PayloadTooLarge,
                ErrorCodes.PayloadTooLarge,
                ErrorCodes.GetDefaultMessage(ErrorCodes.PayloadTooLarge),
                details: null,
                retryAfterSeconds: null);
            return;
        }

        try
        {
            await _next(context);
        }
        catch (ApiException ex)
        {
            await WriteErrorAsync(context, ex.StatusCode, ex.Code, ex.Message, ex.Details, ex.RetryAfterSeconds);
        }
        catch (BadHttpRequestException ex)
        {
            var statusCode = ex.StatusCode == StatusCodes.Status413PayloadTooLarge
                ? StatusCodes.Status413PayloadTooLarge
                : StatusCodes.Status400BadRequest;
            var code = statusCode == StatusCodes.Status413PayloadTooLarge
                ? ErrorCodes.PayloadTooLarge
                : ErrorCodes.ValidationError;

            _logger.LogWarning("BadHttpRequestException status={StatusCode} traceId={TraceId}", statusCode, context.TraceIdentifier);
            await WriteErrorAsync(context, statusCode, code, ErrorCodes.GetDefaultMessage(code), details: null, retryAfterSeconds: null);
        }
        catch (OperationCanceledException) when (context.RequestAborted.IsCancellationRequested)
        {
            // Client disconnected; do not treat as unhandled 500
        }
        catch (SqlException ex)
        {
            _logger.LogError(ex, "SQL error {SqlNumber} at {Path} traceId={TraceId}",
                ex.Number, context.Request.Path.Value, context.TraceIdentifier);

            var isUnavailable = ex.Number is -1 or -2 or 2 or 53 or 4060 or 18456;
            var statusCode = isUnavailable ? StatusCodes.Status503ServiceUnavailable : StatusCodes.Status500InternalServerError;
            var code = isUnavailable ? ErrorCodes.DatabaseUnavailable : ErrorCodes.InternalError;

            await WriteErrorAsync(context, statusCode, code, ErrorCodes.GetDefaultMessage(code), details: null, retryAfterSeconds: null);
        }
        catch (Exception ex)
        {
            _logger.LogError(ex, "Unhandled exception at {Path} traceId={TraceId}",
                context.Request.Path.Value, context.TraceIdentifier);

            await WriteErrorAsync(
                context,
                StatusCodes.Status500InternalServerError,
                ErrorCodes.InternalError,
                ErrorCodes.GetDefaultMessage(ErrorCodes.InternalError),
                details: null,
                retryAfterSeconds: null);
        }
    }

    private static async Task WriteErrorAsync(
        HttpContext context,
        int statusCode,
        string code,
        string message,
        object? details,
        int? retryAfterSeconds)
    {
        if (context.Response.HasStarted)
        {
            return;
        }

        context.Response.Clear();
        context.Response.StatusCode = statusCode;
        context.Response.ContentType = "application/json; charset=utf-8";

        if (retryAfterSeconds.HasValue && retryAfterSeconds.Value > 0)
        {
            context.Response.Headers.RetryAfter = retryAfterSeconds.Value.ToString(CultureInfo.InvariantCulture);
        }

        var payload = new ErrorResponse(code, message, details, context.TraceIdentifier);
        await context.Response.WriteAsync(JsonSerializer.Serialize(payload, JsonOptions));
    }
}
