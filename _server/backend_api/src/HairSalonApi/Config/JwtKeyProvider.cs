using System.Security.Cryptography;
using System.Text;
using System.Text.Json;
using Microsoft.Extensions.Options;
using Microsoft.IdentityModel.Tokens;

namespace HairSalonApi.Config;

/// <summary>
/// Resolves and holds the active HS256 JWT signing key without hardcoding secrets in tracked code.
/// </summary>
public sealed class JwtKeyProvider
{
    private readonly IConfiguration _configuration;
    private readonly IHostEnvironment _environment;
    private readonly IOptions<JwtOptions> _jwtOptions;
    private readonly object _sync = new();
    private SymmetricSecurityKey? _signingKey;

    public JwtKeyProvider(
        IConfiguration configuration,
        IHostEnvironment environment,
        IOptions<JwtOptions> jwtOptions)
    {
        _configuration = configuration;
        _environment = environment;
        _jwtOptions = jwtOptions;
    }

    public SymmetricSecurityKey GetSigningKey()
    {
        if (_signingKey is not null)
        {
            return _signingKey;
        }

        lock (_sync)
        {
            if (_signingKey is not null)
            {
                return _signingKey;
            }

            var secret = ResolveSecret();
            var keyBytes = Encoding.UTF8.GetBytes(secret);
            if (keyBytes.Length < 32)
            {
                throw new InvalidOperationException(
                    "JWT signing secret must be at least 32 bytes (256-bit). Configure JWT_SECRET.");
            }

            _signingKey = new SymmetricSecurityKey(keyBytes);
            return _signingKey;
        }
    }

    public void EnsureInitialized() => _ = GetSigningKey();

    private string ResolveSecret()
    {
        var configured = _jwtOptions.Value.Secret;
        if (string.IsNullOrWhiteSpace(configured))
        {
            configured = _configuration["JWT_SECRET"];
        }

        if (!IsMissingOrPlaceholder(configured))
        {
            return configured!.Trim();
        }

        if (!_environment.IsDevelopment())
        {
            throw new InvalidOperationException(
                "JWT_SECRET environment variable or Jwt:Secret must be configured (>= 256-bit) outside Development.");
        }

        var localPath = Path.Combine(_environment.ContentRootPath, "appsettings.Local.json");
        if (File.Exists(localPath))
        {
            try
            {
                using var doc = JsonDocument.Parse(File.ReadAllText(localPath));
                if (doc.RootElement.TryGetProperty("Jwt", out var jwtEl)
                    && jwtEl.TryGetProperty("Secret", out var secretEl))
                {
                    var existing = secretEl.GetString();
                    if (!IsMissingOrPlaceholder(existing))
                    {
                        return existing!.Trim();
                    }
                }
            }
            catch
            {
                // Regenerate below if unreadable
            }
        }

        var generated = Convert.ToHexStringLower(RandomNumberGenerator.GetBytes(32));
        try
        {
            var payload = JsonSerializer.Serialize(
                new { Jwt = new { Secret = generated } },
                new JsonSerializerOptions { WriteIndented = true });
            File.WriteAllText(localPath, payload);
        }
        catch
        {
            // Keep generated secret in memory if file cannot be written
        }

        return generated;
    }

    private static bool IsMissingOrPlaceholder(string? secret)
    {
        if (string.IsNullOrWhiteSpace(secret))
        {
            return true;
        }

        var trimmed = secret.Trim();
        return trimmed.StartsWith("CHANGE_ME", StringComparison.OrdinalIgnoreCase)
            || Encoding.UTF8.GetByteCount(trimmed) < 32;
    }
}
