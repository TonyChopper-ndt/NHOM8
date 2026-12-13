class ServiceItem {
  const ServiceItem({
    required this.serviceId,
    required this.branchId,
    required this.name,
    required this.category,
    required this.price,
    required this.durationMinutes,
    required this.displayOrder,
    this.description,
    this.imageUrl,
  });

  final int serviceId;
  final int branchId;
  final String name;
  final String category; // Nam | Nữ | Chung
  final int price;
  final int durationMinutes;
  final String? description;
  final String? imageUrl;
  final int displayOrder;

  factory ServiceItem.fromJson(Map<String, dynamic> json) {
    return ServiceItem(
      serviceId: (json['serviceId'] as num).toInt(),
      branchId: (json['branchId'] as num?)?.toInt() ?? 1,
      name: (json['name'] as String?) ?? '',
      category: (json['category'] as String?) ?? 'Chung',
      price: (json['price'] as num).round(),
      durationMinutes: (json['durationMinutes'] as num).toInt(),
      description: json['description'] as String?,
      imageUrl: json['imageUrl'] as String?,
      displayOrder: (json['displayOrder'] as num?)?.toInt() ?? 0,
    );
  }
}
