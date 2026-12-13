namespace HairSalonApi.Config;

/// <summary>
/// Strongly-typed booking business rule configuration options.
/// </summary>
public sealed class BookingRuleOptions
{
    public const string SectionName = "BookingRules";

    public string TimeZoneId { get; set; } = "SE Asia Standard Time";
    public int MinLeadMinutes { get; set; } = 30;
    public int MaxAdvanceDays { get; set; } = 14;
    public int SlotStepMinutes { get; set; } = 30;
    public int MaxActiveConfirmed { get; set; } = 3;
}
