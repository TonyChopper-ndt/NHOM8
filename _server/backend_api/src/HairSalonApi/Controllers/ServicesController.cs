using HairSalonApi.Services;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;

namespace HairSalonApi.Controllers;

[ApiController]
[Route("api/v1/services")]
[Authorize]
public sealed class ServicesController : ControllerBase
{
    private readonly ICatalogService _catalogService;

    public ServicesController(ICatalogService catalogService)
    {
        _catalogService = catalogService;
    }

    [HttpGet]
    public async Task<IActionResult> GetServices(
        [FromQuery] int page = 1,
        [FromQuery] int pageSize = 20,
        CancellationToken cancellationToken = default)
    {
        var result = await _catalogService.GetServicesAsync(page, pageSize, cancellationToken);
        return Ok(result);
    }
}
