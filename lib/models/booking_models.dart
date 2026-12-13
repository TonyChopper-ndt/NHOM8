enum BookingStatus {
  confirmed('CONFIRMED', 'Đã đặt'),
  checkedIn('CHECKED_IN', 'Đã đến tiệm'),
  inProgress('IN_PROGRESS', 'Đang phục vụ'),
  completed('COMPLETED', 'Hoàn thành'),
  cancelled('CANCELLED', 'Đã hủy'),
  noShow('NO_SHOW', 'Không đến');

  const BookingStatus(this.apiCode, this.labelVi);
  final String apiCode;
  final String labelVi;

  static BookingStatus fromApi(String? code) {
    for (final value in BookingStatus.values) {
      if (value.apiCode == code) return value;
    }
    return BookingStatus.confirmed;
  }
}

class BookingItem {
  const BookingItem({
    required this.bookingId,
    required this.bookingCode,
    required this.branchId,
    required this.barberId,
    required this.barberName,
    required this.serviceNameSnapshot,
    required this.priceSnapshot,
    required this.durationSnapshot,
    required this.bufferMinutesSnapshot,
    required this.bookingDateLocal,
    required this.startTime,
    required this.endTime,
    required this.startTimeUtc,
    required this.endTimeUtc,
    required this.status,
    required this.statusLabelVi,
    required this.createdAtUtc,
    this.serviceId,
    this.notes,
    this.cancelReason,
    this.idempotentReplay = false,
  });

  final int bookingId;
  final String bookingCode;
  final int branchId;
  final int barberId;
  final String barberName;
  final int? serviceId;
  final String serviceNameSnapshot;
  final int priceSnapshot;
  final int durationSnapshot;
  final int bufferMinutesSnapshot;
  final String bookingDateLocal;
  final String startTime;
  final String endTime;
  final String startTimeUtc;
  final String endTimeUtc;
  final BookingStatus status;
  final String statusLabelVi;
  final String? notes;
  final String? cancelReason;
  final bool idempotentReplay;
  final String createdAtUtc;

  factory BookingItem.fromJson(Map<String, dynamic> json) {
    final status = BookingStatus.fromApi(json['status'] as String?);
    return BookingItem(
      bookingId: (json['bookingId'] as num).toInt(),
      bookingCode: (json['bookingCode'] as String?) ?? '',
      branchId: (json['branchId'] as num?)?.toInt() ?? 1,
      barberId: (json['barberId'] as num).toInt(),
      barberName: (json['barberName'] as String?) ?? '',
      serviceId: (json['serviceId'] as num?)?.toInt(),
      serviceNameSnapshot: (json['serviceNameSnapshot'] as String?) ?? '',
      priceSnapshot: (json['priceSnapshot'] as num).round(),
      durationSnapshot: (json['durationSnapshot'] as num).toInt(),
      bufferMinutesSnapshot:
          (json['bufferMinutesSnapshot'] as num?)?.toInt() ?? 10,
      bookingDateLocal: (json['bookingDateLocal'] as String?) ?? '',
      startTime: (json['startTime'] as String?) ?? '',
      endTime: (json['endTime'] as String?) ?? '',
      startTimeUtc: (json['startTimeUtc'] as String?) ?? '',
      endTimeUtc: (json['endTimeUtc'] as String?) ?? '',
      status: status,
      statusLabelVi: (json['statusLabelVi'] as String?) ?? status.labelVi,
      notes: json['notes'] as String?,
      cancelReason: json['cancelReason'] as String?,
      idempotentReplay: (json['idempotentReplay'] as bool?) ?? false,
      createdAtUtc: (json['createdAtUtc'] as String?) ?? '',
    );
  }
}
