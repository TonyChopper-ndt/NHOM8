using HairSalonApi.Middleware;
using HairSalonApi.Services;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.RateLimiting;

namespace HairSalonApi.Controllers;

[ApiController]
[Route("api/v1/demo")]
public sealed class DemoController : ControllerBase
{
    private readonly IDemoService _demoService;

    public DemoController(IDemoService demoService)
    {
        _demoService = demoService;
    }

    [HttpPost("reset")]
    [AllowAnonymous]
    [EnableRateLimiting("demo-reset")]
    [ServiceFilter(typeof(DemoPinFilter))]
    public async Task<IActionResult> ResetDemoData(CancellationToken cancellationToken)
    {
        var remoteIp = HttpContext.Connection.RemoteIpAddress;
        if (remoteIp is not null && remoteIp.IsIPv4MappedToIPv6)
        {
            remoteIp = remoteIp.MapToIPv4();
        }

        var result = await _demoService.ResetDemoDataAsync(
            HttpContext.TraceIdentifier,
            remoteIp?.ToString() ?? "unknown",
            cancellationToken);

        return Ok(result);
    }
}
