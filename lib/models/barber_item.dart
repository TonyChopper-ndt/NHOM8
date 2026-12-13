class BarberItem {
  const BarberItem({
    required this.barberId,
    required this.branchId,
    required this.fullName,
    required this.level,
    required this.specialty,
    required this.experienceYears,
    required this.rating,
    this.avatarUrl,
  });

  final int barberId;
  final int branchId;
  final String fullName;
  final String level; // Master | Chuyên gia | Thợ chính
  final String specialty;
  final int experienceYears;
  final double rating;
  final String? avatarUrl;

  factory BarberItem.fromJson(Map<String, dynamic> json) {
    return BarberItem(
      barberId: (json['barberId'] as num).toInt(),
      branchId: (json['branchId'] as num?)?.toInt() ?? 1,
      fullName: (json['fullName'] as String?) ?? '',
      level: (json['level'] as String?) ?? 'Thợ chính',
      specialty: (json['specialty'] as String?) ?? '',
      experienceYears: (json['experienceYears'] as num?)?.toInt() ?? 1,
      rating: (json['rating'] as num?)?.toDouble() ?? 4.8,
      avatarUrl: json['avatarUrl'] as String?,
    );
  }
}
