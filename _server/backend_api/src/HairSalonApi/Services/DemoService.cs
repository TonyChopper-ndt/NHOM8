using System.Diagnostics;
using System.Globalization;
using HairSalonApi.Models;
using HairSalonApi.Repositories;

namespace HairSalonApi.Services;

public interface IDemoService
{
    Task<DemoResetResponse> ResetDemoDataAsync(
        string correlationId,
        string remoteIp,
        CancellationToken cancellationToken = default);
}

public sealed class DemoService : IDemoService
{
    private readonly IDemoRepository _demoRepository;
    private readonly IClockProvider _clock;
    private readonly ISecurityAuditLogger _auditLogger;

    public DemoService(
        IDemoRepository demoRepository,
        IClockProvider clock,
        ISecurityAuditLogger auditLogger)
    {
        _demoRepository = demoRepository;
        _clock = clock;
        _auditLogger = auditLogger;
    }

    public async Task<DemoResetResponse> ResetDemoDataAsync(
        string correlationId,
        string remoteIp,
        CancellationToken cancellationToken = default)
    {
        var sw = Stopwatch.StartNew();
        var counts = await _demoRepository.ResetDemoDataAsync(cancellationToken);
        sw.Stop();

        _auditLogger.LogDemoReset(correlationId, remoteIp, allowed: true, reasonCode: "RESET_OK");

        return new DemoResetResponse(
            Reset: true,
            DurationMs: sw.ElapsedMilliseconds,
            Counts: counts,
            ServerTimeUtc7: _clock.Utc7Now.ToString("yyyy-MM-ddTHH:mm:ss+07:00", CultureInfo.InvariantCulture),
            Message: "Đã khôi phục bộ dữ liệu mẫu chuẩn thành công.");
    }
}
