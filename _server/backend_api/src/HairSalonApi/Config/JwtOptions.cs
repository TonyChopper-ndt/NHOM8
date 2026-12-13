namespace HairSalonApi.Config;

/// <summary>
/// Strongly-typed JWT configuration options.
/// </summary>
public sealed class JwtOptions
{
    public const string SectionName = "Jwt";

    public string Issuer { get; set; } = "HairSalonApi";
    public string Audience { get; set; } = "HairSalonMobile";
    public int ExpiryDays { get; set; } = 7;
    public string Secret { get; set; } = string.Empty;
}
