enum SlotStatus {
  available,
  booked,
  past;

  static SlotStatus fromString(String? raw) {
    switch (raw) {
      case 'available':
        return SlotStatus.available;
      case 'booked':
        return SlotStatus.booked;
      case 'past':
      default:
        return SlotStatus.past;
    }
  }
}

class SlotItem {
  const SlotItem({
    required this.startTime,
    required this.endTime,
    required this.startTimeUtc,
    required this.label,
    required this.status,
    this.reason,
  });

  final String startTime;
  final String endTime;
  final String startTimeUtc;
  final String label;
  final SlotStatus status;
  final String? reason;

  bool get isAvailable => status == SlotStatus.available;

  String get statusHintVi {
    if (status == SlotStatus.past || reason == 'TOO_SOON') {
      return 'Qua';
    }
    if (reason == 'BUFFER_BLOCKED') {
      return 'Đệm 10p';
    }
    if (status == SlotStatus.booked || reason == 'BARBER_BOOKED') {
      return 'Bận';
    }
    return '';
  }

  factory SlotItem.fromJson(Map<String, dynamic> json) {
    return SlotItem(
      startTime: (json['startTime'] as String?) ?? '',
      endTime: (json['endTime'] as String?) ?? '',
      startTimeUtc: (json['startTimeUtc'] as String?) ?? '',
      label: (json['label'] as String?) ?? '',
      status: SlotStatus.fromString(json['status'] as String?),
      reason: json['reason'] as String?,
    );
  }
}

class BarberSlotsResponse {
  const BarberSlotsResponse({
    required this.barberId,
    required this.serviceId,
    required this.serviceDurationMinutes,
    required this.bufferMinutes,
    required this.date,
    required this.isWorkingDay,
    required this.serverTimeUtc7,
    required this.slots,
    this.shiftStart,
    this.shiftEnd,
  });

  final int barberId;
  final int serviceId;
  final int serviceDurationMinutes;
  final int bufferMinutes;
  final String date;
  final String? shiftStart;
  final String? shiftEnd;
  final bool isWorkingDay;
  final String serverTimeUtc7;
  final List<SlotItem> slots;

  List<SlotItem> get availableSlots =>
      slots.where((s) => s.status == SlotStatus.available).toList();

  factory BarberSlotsResponse.fromJson(Map<String, dynamic> json) {
    final rawSlots = (json['slots'] as List<dynamic>?) ?? const <dynamic>[];
    return BarberSlotsResponse(
      barberId: (json['barberId'] as num).toInt(),
      serviceId: (json['serviceId'] as num).toInt(),
      serviceDurationMinutes: (json['serviceDurationMinutes'] as num).toInt(),
      bufferMinutes: (json['bufferMinutes'] as num?)?.toInt() ?? 10,
      date: (json['date'] as String?) ?? '',
      shiftStart: json['shiftStart'] as String?,
      shiftEnd: json['shiftEnd'] as String?,
      isWorkingDay: (json['isWorkingDay'] as bool?) ?? true,
      serverTimeUtc7: (json['serverTimeUtc7'] as String?) ?? '',
      slots: rawSlots
          .map((e) => SlotItem.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }
}
