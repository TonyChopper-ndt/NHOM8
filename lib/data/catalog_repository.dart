import '../core/api_client.dart';
import '../models/barber_item.dart';
import '../models/service_item.dart';

class CatalogRepository {
  CatalogRepository({required ApiClient apiClient}) : _apiClient = apiClient;

  final ApiClient _apiClient;

  Future<List<ServiceItem>> getServices({int page = 1, int pageSize = 50}) async {
    final res = await _apiClient.get<Map<String, dynamic>>(
      '/api/v1/services',
      queryParameters: <String, dynamic>{
        'page': page,
        'pageSize': pageSize,
      },
    );
    final items = (res.data?['items'] as List<dynamic>?) ?? const <dynamic>[];
    return items
        .map((e) => ServiceItem.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<List<BarberItem>> getBarbers({int page = 1, int pageSize = 50}) async {
    final res = await _apiClient.get<Map<String, dynamic>>(
      '/api/v1/barbers',
      queryParameters: <String, dynamic>{
        'page': page,
        'pageSize': pageSize,
      },
    );
    final items = (res.data?['items'] as List<dynamic>?) ?? const <dynamic>[];
    return items
        .map((e) => BarberItem.fromJson(e as Map<String, dynamic>))
        .toList();
  }
}
