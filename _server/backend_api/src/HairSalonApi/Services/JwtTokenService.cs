using System.Globalization;
using System.Security.Claims;
using System.Security.Cryptography;
using System.Text;
using HairSalonApi.Config;
using Microsoft.Extensions.Options;
using Microsoft.IdentityModel.JsonWebTokens;
using Microsoft.IdentityModel.Tokens;

namespace HairSalonApi.Services;

public sealed record GeneratedJwtResult(
    string AccessToken,
    DateTime ExpiresAtUtc,
    int ExpiresInSeconds,
    string TokenHash);

public interface IJwtTokenService
{
    GeneratedJwtResult CreateToken(int userId, Guid sessionId, string role, DateTime issuedAtUtc);
}

public sealed class JwtTokenService : IJwtTokenService
{
    private readonly JwtOptions _options;
    private readonly JwtKeyProvider _keyProvider;
    private readonly JsonWebTokenHandler _tokenHandler = new();

    public JwtTokenService(IOptions<JwtOptions> options, JwtKeyProvider keyProvider)
    {
        _options = options.Value;
        _keyProvider = keyProvider;
    }

    public GeneratedJwtResult CreateToken(int userId, Guid sessionId, string role, DateTime issuedAtUtc)
    {
        var utcIssued = DateTime.SpecifyKind(issuedAtUtc, DateTimeKind.Utc);
        var expiryDays = _options.ExpiryDays > 0 ? _options.ExpiryDays : 7;
        var utcExpires = utcIssued.AddDays(expiryDays);
        var expiresInSeconds = (int)(utcExpires - utcIssued).TotalSeconds;

        var claims = new Dictionary<string, object>
        {
            ["sub"] = userId.ToString(CultureInfo.InvariantCulture),
            ["sid"] = sessionId.ToString("D"),
            ["role"] = role,
            [ClaimTypes.NameIdentifier] = userId.ToString(CultureInfo.InvariantCulture)
        };

        var descriptor = new SecurityTokenDescriptor
        {
            Issuer = _options.Issuer,
            Audience = _options.Audience,
            IssuedAt = utcIssued,
            NotBefore = utcIssued,
            Expires = utcExpires,
            Claims = claims,
            SigningCredentials = new SigningCredentials(_keyProvider.GetSigningKey(), SecurityAlgorithms.HmacSha256)
        };

        var accessToken = _tokenHandler.CreateToken(descriptor);
        var tokenHash = Convert.ToHexStringLower(SHA256.HashData(Encoding.UTF8.GetBytes(accessToken)));

        return new GeneratedJwtResult(accessToken, utcExpires, expiresInSeconds, tokenHash);
    }
}
