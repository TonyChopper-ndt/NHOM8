using HairSalonApi.Models;
using HairSalonApi.Repositories;

namespace HairSalonApi.Services;

public interface ICatalogService
{
    Task<PagedResponse<ServiceItem>> GetServicesAsync(int page, int pageSize, CancellationToken cancellationToken = default);
    Task<PagedResponse<BarberItem>> GetBarbersAsync(int page, int pageSize, CancellationToken cancellationToken = default);
}

public sealed class CatalogService : ICatalogService
{
    private readonly ICatalogRepository _catalogRepository;

    public CatalogService(ICatalogRepository catalogRepository)
    {
        _catalogRepository = catalogRepository;
    }

    public async Task<PagedResponse<ServiceItem>> GetServicesAsync(
        int page,
        int pageSize,
        CancellationToken cancellationToken = default)
    {
        ValidatePagination(page, pageSize);

        var (items, totalItems) = await _catalogRepository.GetActiveServicesAsync(page, pageSize, cancellationToken);
        var totalPages = totalItems == 0 ? 0 : (int)Math.Ceiling(totalItems / (double)pageSize);

        return new PagedResponse<ServiceItem>(
            Items: items,
            Pagination: new PaginationMeta(page, pageSize, totalItems, totalPages));
    }

    public async Task<PagedResponse<BarberItem>> GetBarbersAsync(
        int page,
        int pageSize,
        CancellationToken cancellationToken = default)
    {
        ValidatePagination(page, pageSize);

        var (items, totalItems) = await _catalogRepository.GetActiveBarbersAsync(page, pageSize, cancellationToken);
        var totalPages = totalItems == 0 ? 0 : (int)Math.Ceiling(totalItems / (double)pageSize);

        return new PagedResponse<BarberItem>(
            Items: items,
            Pagination: new PaginationMeta(page, pageSize, totalItems, totalPages));
    }

    public static void ValidatePagination(int page, int pageSize)
    {
        if (page < 1 || pageSize < 1 || pageSize > 50)
        {
            throw new ApiException(
                400,
                ErrorCodes.ValidationError,
                details: new { page, pageSize, constraint = "page >= 1 and 1 <= pageSize <= 50" });
        }
    }
}
