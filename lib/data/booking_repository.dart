import '../core/api_client.dart';
import '../models/booking_models.dart';
import '../models/slot_models.dart';

class BookingRepository {
  BookingRepository({required ApiClient apiClient}) : _apiClient = apiClient;

  final ApiClient _apiClient;

  Future<BarberSlotsResponse> getBarberSlots({
    required int barberId,
    required String date,
    required int serviceId,
  }) async {
    final res = await _apiClient.get<Map<String, dynamic>>(
      '/api/v1/barbers/$barberId/slots',
      queryParameters: <String, dynamic>{
        'date': date,
        'serviceId': serviceId,
      },
    );
    return BarberSlotsResponse.fromJson(res.data!);
  }

  Future<BookingItem> createBooking({
    required int barberId,
    required int serviceId,
    required String startTime,
    required String idempotencyKey,
    String? notes,
  }) async {
    final res = await _apiClient.post<Map<String, dynamic>>(
      '/api/v1/bookings',
      idempotencyKey: idempotencyKey,
      data: <String, dynamic>{
        'barberId': barberId,
        'serviceId': serviceId,
        'startTime': startTime,
        if (notes != null && notes.trim().isNotEmpty) 'notes': notes.trim(),
      },
    );
    return BookingItem.fromJson(res.data!);
  }

  Future<List<BookingItem>> getMyBookings({
    int page = 1,
    int pageSize = 50,
    String? status,
  }) async {
    final res = await _apiClient.get<Map<String, dynamic>>(
      '/api/v1/bookings/my',
      queryParameters: <String, dynamic>{
        'page': page,
        'pageSize': pageSize,
        if (status != null && status.isNotEmpty) 'status': status,
      },
    );
    final items = (res.data?['items'] as List<dynamic>?) ?? const <dynamic>[];
    return items
        .map((e) => BookingItem.fromJson(e as Map<String, dynamic>))
        .toList();
  }
}
