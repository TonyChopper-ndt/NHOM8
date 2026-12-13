using HairSalonApi.Models;
using HairSalonApi.Repositories;
using HairSalonApi.Services;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.RateLimiting;

namespace HairSalonApi.Controllers;

[ApiController]
[Route("api/v1/auth")]
public sealed class AuthController : ControllerBase
{
    private readonly IAuthService _authService;
    private readonly ISessionRepository _sessionRepository;

    public AuthController(IAuthService authService, ISessionRepository sessionRepository)
    {
        _authService = authService;
        _sessionRepository = sessionRepository;
    }

    [HttpPost("register")]
    [AllowAnonymous]
    [EnableRateLimiting("register")]
    public async Task<IActionResult> Register(
        [FromBody] RegisterRequest request,
        CancellationToken cancellationToken)
    {
        var result = await _authService.RegisterAsync(request, HttpContext.TraceIdentifier, cancellationToken);
        return StatusCode(StatusCodes.Status201Created, result);
    }

    [HttpPost("login")]
    [AllowAnonymous]
    [EnableRateLimiting("login")]
    public async Task<IActionResult> Login(
        [FromBody] LoginRequest request,
        CancellationToken cancellationToken)
    {
        var result = await _authService.LoginAsync(request, HttpContext.TraceIdentifier, cancellationToken);
        return Ok(result);
    }

    [HttpPost("logout")]
    [Authorize]
    public async Task<IActionResult> Logout(CancellationToken cancellationToken)
    {
        var (userId, sessionId) = ExtractUserAndSessionClaims();
        var result = await _authService.LogoutAsync(userId, sessionId, HttpContext.TraceIdentifier, cancellationToken);
        return Ok(result);
    }

    [HttpGet("me")]
    [Authorize]
    public async Task<IActionResult> GetMe(CancellationToken cancellationToken)
    {
        if (HttpContext.Items.TryGetValue("ValidatedSession", out var obj)
            && obj is SessionValidationRecord cachedSession)
        {
            var me = await _authService.GetMeAsync(cachedSession, cancellationToken);
            return Ok(me);
        }

        var (userId, sessionId) = ExtractUserAndSessionClaims();
        var session = await _sessionRepository.GetSessionForValidationAsync(sessionId, userId, cancellationToken);
        if (session is null || session.IsRevoked || !session.UserIsActive)
        {
            throw new ApiException(401, ErrorCodes.SessionRevoked);
        }

        var result = await _authService.GetMeAsync(session, cancellationToken);
        return Ok(result);
    }

    private (int UserId, Guid SessionId) ExtractUserAndSessionClaims()
    {
        var sub = User.FindFirst("sub")?.Value;
        var sid = User.FindFirst("sid")?.Value;

        if (!int.TryParse(sub, out var userId) || !Guid.TryParse(sid, out var sessionId))
        {
            throw new ApiException(401, ErrorCodes.Unauthorized);
        }

        return (userId, sessionId);
    }
}
