using HairSalonApi.Services;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;

namespace HairSalonApi.Controllers;

[ApiController]
[Route("api/v1/barbers")]
[Authorize]
public sealed class BarbersController : ControllerBase
{
    private readonly ICatalogService _catalogService;
    private readonly ISlotCalculatorService _slotCalculatorService;

    public BarbersController(
        ICatalogService catalogService,
        ISlotCalculatorService slotCalculatorService)
    {
        _catalogService = catalogService;
        _slotCalculatorService = slotCalculatorService;
    }

    [HttpGet]
    public async Task<IActionResult> GetBarbers(
        [FromQuery] int page = 1,
        [FromQuery] int pageSize = 20,
        CancellationToken cancellationToken = default)
    {
        var result = await _catalogService.GetBarbersAsync(page, pageSize, cancellationToken);
        return Ok(result);
    }

    [HttpGet("{barberId:int}/slots")]
    public async Task<IActionResult> GetBarberSlots(
        [FromRoute] int barberId,
        [FromQuery] string? date,
        [FromQuery] int serviceId,
        CancellationToken cancellationToken = default)
    {
        var result = await _slotCalculatorService.GetBarberSlotsAsync(
            barberId, date, serviceId, cancellationToken);
        return Ok(result);
    }
}
