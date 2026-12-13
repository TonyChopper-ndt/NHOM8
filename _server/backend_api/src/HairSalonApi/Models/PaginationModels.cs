namespace HairSalonApi.Models;

public sealed record PaginationMeta(
    int Page,
    int PageSize,
    int TotalItems,
    int TotalPages);

public sealed record PagedResponse<T>(
    IReadOnlyList<T> Items,
    PaginationMeta Pagination);
