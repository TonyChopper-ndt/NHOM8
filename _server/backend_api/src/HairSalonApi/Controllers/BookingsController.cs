using HairSalonApi.Models;
using HairSalonApi.Services;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.RateLimiting;

namespace HairSalonApi.Controllers;

[ApiController]
[Route("api/v1/bookings")]
[Authorize]
public sealed class BookingsController : ControllerBase
{
    private readonly IBookingService _bookingService;

    public BookingsController(IBookingService bookingService)
    {
        _bookingService = bookingService;
    }

    [HttpPost]
    [EnableRateLimiting("bookings")]
    public async Task<IActionResult> CreateBooking(
        [FromBody] CreateBookingRequest request,
        CancellationToken cancellationToken)
    {
        var customerId = ExtractCustomerIdFromJwt();
        var hasIdempotencyHeader = Request.Headers.TryGetValue("Idempotency-Key", out var idempotencyValues);
        var rawIdempotencyKey = hasIdempotencyHeader ? idempotencyValues.FirstOrDefault() : null;

        var booking = await _bookingService.CreateBookingAsync(
            customerId,
            request,
            rawIdempotencyKey,
            hasIdempotencyHeader,
            HttpContext.TraceIdentifier,
            cancellationToken);

        return StatusCode(StatusCodes.Status201Created, booking);
    }

    [HttpGet("my")]
    public async Task<IActionResult> GetMyBookings(
        [FromQuery] int page = 1,
        [FromQuery] int pageSize = 20,
        [FromQuery] string? status = null,
        CancellationToken cancellationToken = default)
    {
        var customerId = ExtractCustomerIdFromJwt();
        var result = await _bookingService.GetMyBookingsAsync(
            customerId, page, pageSize, status, cancellationToken);
        return Ok(result);
    }

    private int ExtractCustomerIdFromJwt()
    {
        var sub = User.FindFirst("sub")?.Value;
        if (!int.TryParse(sub, out var customerId) || customerId < 1)
        {
            throw new ApiException(401, ErrorCodes.Unauthorized);
        }

        return customerId;
    }
}
