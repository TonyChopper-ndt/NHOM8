namespace HairSalonApi.Config;

/// <summary>
/// Strongly-typed Demo Mode and reset PIN configuration options.
/// </summary>
public sealed class DemoOptions
{
    public const string SectionName = "DemoMode";

    public bool Enabled { get; set; }
    public string ResetPin { get; set; } = string.Empty;
}
