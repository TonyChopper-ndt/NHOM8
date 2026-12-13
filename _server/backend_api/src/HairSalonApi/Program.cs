using System.Globalization;
using System.Text.Json;
using System.Threading.RateLimiting;
using HairSalonApi.Config;
using HairSalonApi.Middleware;
using HairSalonApi.Models;
using HairSalonApi.Repositories;
using HairSalonApi.Services;
using Microsoft.AspNetCore.Authentication.JwtBearer;
using Microsoft.AspNetCore.Mvc;
using Microsoft.Extensions.Options;

var builder = WebApplication.CreateBuilder(args);

DotEnvLoader.LoadLocalConfiguration(builder);

// Kestrel body limit = 64 KB & suppress server banner (YC-020, YC-024, YC-027)
builder.WebHost.ConfigureKestrel(options =>
{
    options.AddServerHeader = false;
    options.Limits.MaxRequestBodySize = 65_536;
});

// Rolling file logger: logs/api-.log (10 MB x 3 files, UTC+7, JWT redaction)
builder.Services.AddSingleton<ILoggerProvider>(sp =>
{
    var cfg = sp.GetRequiredService<IConfiguration>();
    var env = sp.GetRequiredService<IWebHostEnvironment>();
    var logDir = cfg["Logging:LogDirectory"];
    var resolvedLogDir = string.IsNullOrWhiteSpace(logDir)
        ? Path.Combine(env.ContentRootPath, "logs")
        : (Path.IsPathRooted(logDir) ? logDir : Path.Combine(env.ContentRootPath, logDir));
    return new RollingFileLoggerProvider(resolvedLogDir, LogLevel.Information);
});

// Strongly-typed options
builder.Services.Configure<JwtOptions>(builder.Configuration.GetSection(JwtOptions.SectionName));
builder.Services.Configure<BookingRuleOptions>(builder.Configuration.GetSection(BookingRuleOptions.SectionName));
builder.Services.Configure<DemoOptions>(builder.Configuration.GetSection(DemoOptions.SectionName));
builder.Services.Configure<RateLimitOptions>(builder.Configuration.GetSection(RateLimitOptions.SectionName));

// Core infrastructure
builder.Services.AddSingleton<JwtKeyProvider>();
builder.Services.AddSingleton<IClockProvider, Utc7Clock>();
builder.Services.AddSingleton<IPasswordHasher, Sha256BcryptPasswordHasher>();
builder.Services.AddSingleton<IJwtTokenService, JwtTokenService>();
builder.Services.AddSingleton<ISecurityAuditLogger, SecurityAuditLogger>();

// Repositories (100% SqlParameter + SP)
builder.Services.AddScoped<IDbConnectionFactory, SqlDbConnectionFactory>();
builder.Services.AddScoped<IHealthRepository, HealthRepository>();
builder.Services.AddScoped<IUserRepository, UserRepository>();
builder.Services.AddScoped<ISessionRepository, SessionRepository>();
builder.Services.AddScoped<ICatalogRepository, CatalogRepository>();
builder.Services.AddScoped<IBookingRepository, BookingRepository>();
builder.Services.AddScoped<IDemoRepository, DemoRepository>();

// Business Services
builder.Services.AddScoped<IHealthService, HealthService>();
builder.Services.AddScoped<IAuthService, AuthService>();
builder.Services.AddScoped<ICatalogService, CatalogService>();
builder.Services.AddScoped<ISlotCalculatorService, SlotCalculatorService>();
builder.Services.AddScoped<IBookingService, BookingService>();
builder.Services.AddScoped<IDemoService, DemoService>();

// Filters
builder.Services.AddScoped<DemoPinFilter>();

// Controllers & Unified Error Envelope for model binding / JSON syntax errors
builder.Services.AddControllers()
    .AddJsonOptions(options =>
    {
        options.JsonSerializerOptions.PropertyNamingPolicy = JsonNamingPolicy.CamelCase;
    });

builder.Services.Configure<ApiBehaviorOptions>(options =>
{
    options.InvalidModelStateResponseFactory = actionContext =>
    {
        var traceId = actionContext.HttpContext.TraceIdentifier;
        var fieldErrors = actionContext.ModelState
            .Where(kv => kv.Value?.Errors.Count > 0)
            .ToDictionary(
                kv => string.IsNullOrEmpty(kv.Key) ? "body" : kv.Key,
                kv => kv.Value!.Errors.Select(e =>
                    string.IsNullOrWhiteSpace(e.ErrorMessage) ? "Giá trị không hợp lệ." : e.ErrorMessage).ToArray());

        var payload = new ErrorResponse(
            ErrorCodes.ValidationError,
            ErrorCodes.GetDefaultMessage(ErrorCodes.ValidationError),
            fieldErrors,
            traceId);

        return new BadRequestObjectResult(payload);
    };
});

// JWT Bearer Authentication (HS256 + Session validation in UserSessions)
builder.Services.AddAuthentication(JwtBearerDefaults.AuthenticationScheme)
    .AddJwtBearer();
builder.Services.AddSingleton<IConfigureOptions<JwtBearerOptions>, JwtBearerOptionsSetup>();
builder.Services.AddAuthorization();

// Rate Limiting (api.md Section 1.5)
builder.Services.AddRateLimiter(options =>
{
    options.RejectionStatusCode = StatusCodes.Status429TooManyRequests;

    options.AddPolicy("login", httpContext =>
    {
        var rl = httpContext.RequestServices.GetRequiredService<IOptions<RateLimitOptions>>().Value;
        return RateLimitPartition.GetFixedWindowLimiter(
            partitionKey: $"login:{GetNormalizedRemoteIp(httpContext)}",
            factory: _ => new FixedWindowRateLimiterOptions
            {
                PermitLimit = rl.LoginPermitLimit,
                Window = TimeSpan.FromSeconds(rl.LoginWindowSeconds),
                QueueProcessingOrder = QueueProcessingOrder.OldestFirst,
                QueueLimit = 0,
                AutoReplenishment = true
            });
    });

    options.AddPolicy("register", httpContext =>
    {
        var rl = httpContext.RequestServices.GetRequiredService<IOptions<RateLimitOptions>>().Value;
        return RateLimitPartition.GetFixedWindowLimiter(
            partitionKey: $"register:{GetNormalizedRemoteIp(httpContext)}",
            factory: _ => new FixedWindowRateLimiterOptions
            {
                PermitLimit = rl.RegisterPermitLimit,
                Window = TimeSpan.FromSeconds(rl.RegisterWindowSeconds),
                QueueProcessingOrder = QueueProcessingOrder.OldestFirst,
                QueueLimit = 0,
                AutoReplenishment = true
            });
    });

    options.AddPolicy("bookings", httpContext =>
    {
        var rl = httpContext.RequestServices.GetRequiredService<IOptions<RateLimitOptions>>().Value;
        var userId = httpContext.User?.FindFirst("sub")?.Value;
        var key = !string.IsNullOrWhiteSpace(userId)
            ? $"bookings:user:{userId}"
            : $"bookings:ip:{GetNormalizedRemoteIp(httpContext)}";

        return RateLimitPartition.GetFixedWindowLimiter(
            partitionKey: key,
            factory: _ => new FixedWindowRateLimiterOptions
            {
                PermitLimit = rl.BookingsPermitLimit,
                Window = TimeSpan.FromSeconds(rl.BookingsWindowSeconds),
                QueueProcessingOrder = QueueProcessingOrder.OldestFirst,
                QueueLimit = 0,
                AutoReplenishment = true
            });
    });

    options.AddPolicy("demo-reset", httpContext =>
    {
        var rl = httpContext.RequestServices.GetRequiredService<IOptions<RateLimitOptions>>().Value;
        return RateLimitPartition.GetFixedWindowLimiter(
            partitionKey: $"demo-reset:{GetNormalizedRemoteIp(httpContext)}",
            factory: _ => new FixedWindowRateLimiterOptions
            {
                PermitLimit = rl.DemoResetPermitLimit,
                Window = TimeSpan.FromSeconds(rl.DemoResetWindowSeconds),
                QueueProcessingOrder = QueueProcessingOrder.OldestFirst,
                QueueLimit = 0,
                AutoReplenishment = true
            });
    });

    options.OnRejected = async (rejectedContext, token) =>
    {
        var httpContext = rejectedContext.HttpContext;
        var traceId = httpContext.TraceIdentifier;
        var retryAfterSeconds = rejectedContext.Lease.TryGetMetadata(MetadataName.RetryAfter, out var retryAfter)
            ? Math.Max(1, (int)Math.Ceiling(retryAfter.TotalSeconds))
            : 60;

        var remoteIp = GetNormalizedRemoteIp(httpContext);
        var path = httpContext.Request.Path.Value ?? string.Empty;
        var auditLogger = httpContext.RequestServices.GetRequiredService<ISecurityAuditLogger>();

        if (path.StartsWith("/api/v1/demo/reset", StringComparison.OrdinalIgnoreCase))
        {
            auditLogger.LogDemoReset(traceId, remoteIp, allowed: false, ErrorCodes.RateLimitExceeded);
        }
        else
        {
            int? userId = int.TryParse(httpContext.User?.FindFirst("sub")?.Value, out var uid) ? uid : null;
            auditLogger.LogAuthzDenied(
                traceId,
                path,
                httpContext.Request.Method,
                StatusCodes.Status429TooManyRequests,
                userId,
                remoteIp,
                ErrorCodes.RateLimitExceeded);
        }

        if (!httpContext.Response.HasStarted)
        {
            httpContext.Response.StatusCode = StatusCodes.Status429TooManyRequests;
            httpContext.Response.Headers.RetryAfter = retryAfterSeconds.ToString(CultureInfo.InvariantCulture);
            httpContext.Response.ContentType = "application/json; charset=utf-8";

            var payload = new ErrorResponse(
                ErrorCodes.RateLimitExceeded,
                ErrorCodes.GetDefaultMessage(ErrorCodes.RateLimitExceeded),
                new { retryAfterSeconds },
                traceId);

            await httpContext.Response.WriteAsync(
                JsonSerializer.Serialize(payload, new JsonSerializerOptions
                {
                    PropertyNamingPolicy = JsonNamingPolicy.CamelCase
                }),
                token);
        }
    };
});

builder.Services.AddOpenApi();

var app = builder.Build();

// Validate JWT signing key early at startup (fail fast in Production; auto-provision git-ignored local secret in Dev)
app.Services.GetRequiredService<JwtKeyProvider>().EnsureInitialized();

app.UseMiddleware<CorrelationAndSecurityHeadersMiddleware>();
app.UseMiddleware<GlobalExceptionMiddleware>();

if (app.Environment.IsDevelopment())
{
    app.MapOpenApi();
}

// Note: No UseHttpsRedirection() so local USB adb reverse http://127.0.0.1:5000 works smoothly.
app.UseAuthentication();
app.UseAuthorization();
app.UseRateLimiter();

app.MapControllers();

app.Run();

static string GetNormalizedRemoteIp(HttpContext context)
{
    var ip = context.Connection.RemoteIpAddress;
    if (ip is null)
    {
        return "unknown";
    }

    if (ip.IsIPv4MappedToIPv6)
    {
        ip = ip.MapToIPv4();
    }

    return ip.ToString();
}

public partial class Program;
