import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/ai_contracts.dart';
import '../core/api_client.dart';
import '../core/api_exception.dart';
import '../core/app_config.dart';
import '../core/app_strings.dart';
import '../core/formatters.dart';
import '../core/secure_session_storage.dart';
import '../data/ai_health_service_impl.dart';
import '../data/auth_repository.dart';
import '../data/booking_repository.dart';
import '../data/catalog_repository.dart';
import '../data/system_repository.dart';
import '../models/auth_models.dart';
import '../models/barber_item.dart';
import '../models/booking_models.dart';
import '../models/health_models.dart';
import '../models/service_item.dart';
import '../models/slot_models.dart';

// ---------------------------------------------------------------------------
// Core & Repository Providers
// ---------------------------------------------------------------------------

final sessionStorageProvider = Provider<SecureSessionStorage>(
  (ref) => SecureSessionStorage(),
);

final aiHealthServiceProvider = Provider<AiHealthService>(
  (ref) => const DefaultAiHealthService(),
);

class ConfigState {
  const ConfigState({
    required this.config,
    this.demoPinUnlocked = false,
  });

  final AppConfig config;
  final bool demoPinUnlocked;

  ConfigState copyWith({
    AppConfig? config,
    bool? demoPinUnlocked,
  }) {
    return ConfigState(
      config: config ?? this.config,
      demoPinUnlocked: demoPinUnlocked ?? this.demoPinUnlocked,
    );
  }
}

class ConfigNotifier extends Notifier<ConfigState> {
  @override
  ConfigState build() => ConfigState(config: AppConfig.defaults());

  Future<void> hydrate() async {
    final loaded = await AppConfig.load();
    // Always require PIN 2026 per session before revealing Reset Data button.
    state = ConfigState(config: loaded, demoPinUnlocked: false);
    ref.read(apiClientProvider).updateBaseUrl(loaded.apiBaseUrl);
  }

  Future<void> switchBaseUrl(String url) async {
    await AppConfig.saveBaseUrl(url);
    ref.read(apiClientProvider).updateBaseUrl(url);
    state = state.copyWith(config: state.config.copyWith(apiBaseUrl: url));
  }

  Future<void> setDemoMode(bool enabled) async {
    await AppConfig.saveDemoMode(enabled);
    state = state.copyWith(
      config: state.config.copyWith(demoMode: enabled),
      demoPinUnlocked: enabled,
    );
  }

  Future<bool> unlockDemoWithPin(String pin) async {
    if (pin.trim() != '2026') {
      return false;
    }
    await AppConfig.saveDemoMode(true);
    state = state.copyWith(
      config: state.config.copyWith(demoMode: true),
      demoPinUnlocked: true,
    );
    return true;
  }

  Future<void> disableDemoMode() async {
    await AppConfig.saveDemoMode(false);
    state = state.copyWith(
      config: state.config.copyWith(demoMode: false),
      demoPinUnlocked: false,
    );
  }
}

final configProvider = NotifierProvider<ConfigNotifier, ConfigState>(
  ConfigNotifier.new,
);

final apiClientProvider = Provider<ApiClient>((ref) {
  final storage = ref.read(sessionStorageProvider);
  final client = ApiClient(
    sessionStorage: storage,
    initialBaseUrl: AppConfig.envDefaultBaseUrl,
  );
  client.setUnauthorizedHandler(() {
    ref.read(authProvider.notifier).handleSessionExpired();
  });
  return client;
});

final authRepositoryProvider = Provider<AuthRepository>((ref) {
  return AuthRepository(
    apiClient: ref.read(apiClientProvider),
    sessionStorage: ref.read(sessionStorageProvider),
  );
});

final catalogRepositoryProvider = Provider<CatalogRepository>((ref) {
  return CatalogRepository(apiClient: ref.read(apiClientProvider));
});

final bookingRepositoryProvider = Provider<BookingRepository>((ref) {
  return BookingRepository(apiClient: ref.read(apiClientProvider));
});

final systemRepositoryProvider = Provider<SystemRepository>((ref) {
  return SystemRepository(
    apiClient: ref.read(apiClientProvider),
    aiHealthService: ref.read(aiHealthServiceProvider),
  );
});

// ---------------------------------------------------------------------------
// Auth & Navigation Providers
// ---------------------------------------------------------------------------

enum AuthPhase { bootstrapping, unauthenticated, authenticated }

class AuthState {
  const AuthState({
    required this.phase,
    this.user,
    this.bannerMessage,
    this.isOfflineSession = false,
  });

  final AuthPhase phase;
  final UserProfile? user;
  final String? bannerMessage;
  final bool isOfflineSession;

  bool get isAuthenticated => phase == AuthPhase.authenticated && user != null;

  AuthState copyWith({
    AuthPhase? phase,
    UserProfile? user,
    String? bannerMessage,
    bool clearBanner = false,
    bool clearUser = false,
    bool? isOfflineSession,
  }) {
    return AuthState(
      phase: phase ?? this.phase,
      user: clearUser ? null : (user ?? this.user),
      bannerMessage: clearBanner ? null : (bannerMessage ?? this.bannerMessage),
      isOfflineSession: isOfflineSession ?? this.isOfflineSession,
    );
  }
}

class AuthNotifier extends Notifier<AuthState> {
  @override
  AuthState build() => const AuthState(phase: AuthPhase.bootstrapping);

  Future<void> bootstrap() async {
    await ref.read(configProvider.notifier).hydrate();
    final storage = ref.read(sessionStorageProvider);
    final token = await storage.readToken();
    final cachedUser = await storage.readUser();

    if (token == null || token.isEmpty) {
      state = const AuthState(phase: AuthPhase.unauthenticated);
      return;
    }

    try {
      final me = await ref.read(authRepositoryProvider).me();
      state = AuthState(
        phase: AuthPhase.authenticated,
        user: me.user,
        isOfflineSession: false,
      );
    } on ApiException catch (e) {
      if (e.isUnauthorized) {
        await storage.clear();
        state = const AuthState(
          phase: AuthPhase.unauthenticated,
          bannerMessage: AppStrings.sessionExpired,
        );
      } else if (e.isNetworkError && cachedUser != null) {
        // Keep session alive offline so on-device AI tools remain usable.
        state = AuthState(
          phase: AuthPhase.authenticated,
          user: cachedUser,
          isOfflineSession: true,
        );
      } else {
        await storage.clear();
        state = const AuthState(phase: AuthPhase.unauthenticated);
      }
    }
  }

  void completeAuth(AuthResponse response) {
    ref.read(navTabProvider.notifier).setTab(0);
    ref.read(bookingFlowProvider.notifier).resetAll();
    ref.read(myBookingsProvider.notifier).clear();
    state = AuthState(
      phase: AuthPhase.authenticated,
      user: response.user,
      isOfflineSession: false,
    );
  }

  void markOnline() {
    if (state.isOfflineSession) {
      state = state.copyWith(isOfflineSession: false);
    }
  }

  Future<void> logout() async {
    await ref.read(authRepositoryProvider).logout();
    _resetUserScopedProviders();
    state = const AuthState(phase: AuthPhase.unauthenticated);
  }

  Future<void> handleSessionExpired() async {
    if (state.phase == AuthPhase.unauthenticated) return;
    await ref.read(sessionStorageProvider).clear();
    _resetUserScopedProviders();
    state = const AuthState(
      phase: AuthPhase.unauthenticated,
      bannerMessage: AppStrings.sessionExpired,
    );
  }

  void clearBanner() {
    if (state.bannerMessage != null) {
      state = state.copyWith(clearBanner: true);
    }
  }

  void _resetUserScopedProviders() {
    ref.read(navTabProvider.notifier).setTab(0);
    ref.read(bookingFlowProvider.notifier).resetAll();
    ref.read(myBookingsProvider.notifier).clear();
  }
}

final authProvider = NotifierProvider<AuthNotifier, AuthState>(
  AuthNotifier.new,
);

class NavTabNotifier extends Notifier<int> {
  @override
  int build() => 0;

  void setTab(int index) {
    if (index >= 0 && index <= 3 && state != index) {
      state = index;
    }
  }
}

final navTabProvider = NotifierProvider<NavTabNotifier, int>(
  NavTabNotifier.new,
);

// ---------------------------------------------------------------------------
// Catalog Providers (Services & Barbers)
// ---------------------------------------------------------------------------

class CatalogListState<T> {
  const CatalogListState({
    this.items = const [],
    this.loading = false,
    this.loadedOnce = false,
    this.errorMessage,
    this.isNetworkError = false,
  });

  final List<T> items;
  final bool loading;
  final bool loadedOnce;
  final String? errorMessage;
  final bool isNetworkError;

  CatalogListState<T> copyWith({
    List<T>? items,
    bool? loading,
    bool? loadedOnce,
    String? errorMessage,
    bool clearError = false,
    bool? isNetworkError,
  }) {
    return CatalogListState<T>(
      items: items ?? this.items,
      loading: loading ?? this.loading,
      loadedOnce: loadedOnce ?? this.loadedOnce,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      isNetworkError: isNetworkError ?? this.isNetworkError,
    );
  }
}

class ServicesNotifier extends Notifier<CatalogListState<ServiceItem>> {
  @override
  CatalogListState<ServiceItem> build() => const CatalogListState<ServiceItem>();

  Future<void> load({bool force = false}) async {
    if (state.loading) return;
    if (state.loadedOnce && !force && state.errorMessage == null) return;

    state = state.copyWith(loading: true, clearError: true, isNetworkError: false);
    try {
      final items = await ref.read(catalogRepositoryProvider).getServices();
      ref.read(authProvider.notifier).markOnline();
      state = CatalogListState<ServiceItem>(
        items: items,
        loading: false,
        loadedOnce: true,
      );
    } on ApiException catch (e) {
      state = state.copyWith(
        loading: false,
        loadedOnce: true,
        errorMessage: e.isNetworkError ? AppStrings.servicesError : e.message,
        isNetworkError: e.isNetworkError,
      );
    }
  }
}

final servicesProvider =
    NotifierProvider<ServicesNotifier, CatalogListState<ServiceItem>>(
  ServicesNotifier.new,
);

class BarbersNotifier extends Notifier<CatalogListState<BarberItem>> {
  @override
  CatalogListState<BarberItem> build() => const CatalogListState<BarberItem>();

  Future<void> load({bool force = false}) async {
    if (state.loading) return;
    if (state.loadedOnce && !force && state.errorMessage == null) return;

    state = state.copyWith(loading: true, clearError: true, isNetworkError: false);
    try {
      final items = await ref.read(catalogRepositoryProvider).getBarbers();
      ref.read(authProvider.notifier).markOnline();
      state = CatalogListState<BarberItem>(
        items: items,
        loading: false,
        loadedOnce: true,
      );
    } on ApiException catch (e) {
      state = state.copyWith(
        loading: false,
        loadedOnce: true,
        errorMessage: e.isNetworkError ? AppStrings.barbersError : e.message,
        isNetworkError: e.isNetworkError,
      );
    }
  }
}

final barbersProvider =
    NotifierProvider<BarbersNotifier, CatalogListState<BarberItem>>(
  BarbersNotifier.new,
);

// ---------------------------------------------------------------------------
// Booking Flow Provider (MH-06)
// ---------------------------------------------------------------------------

sealed class BookingSubmitResult {
  const BookingSubmitResult();
}

class BookingSubmitSuccess extends BookingSubmitResult {
  const BookingSubmitSuccess(this.booking);
  final BookingItem booking;
}

class BookingSubmitNetworkLost extends BookingSubmitResult {
  const BookingSubmitNetworkLost(this.error);
  final ApiException error;
}

class BookingSubmitError extends BookingSubmitResult {
  const BookingSubmitError(this.error);
  final ApiException error;
}

class BookingFlowState {
  const BookingFlowState({
    required this.selectedDate,
    required this.baseTodayDate,
    this.selectedService,
    this.selectedBarber,
    this.autoAdvancedToTomorrow = false,
    this.userPickedDateManually = false,
    this.slotsResponse,
    this.loadingSlots = false,
    this.slotsError,
    this.slotsNetworkError = false,
    this.selectedSlot,
    this.submitting = false,
    this.pendingIdempotencyKey,
    this.notes = '',
  });

  final ServiceItem? selectedService;
  final BarberItem? selectedBarber;
  final String selectedDate;
  final String baseTodayDate;
  final bool autoAdvancedToTomorrow;
  final bool userPickedDateManually;
  final BarberSlotsResponse? slotsResponse;
  final bool loadingSlots;
  final String? slotsError;
  final bool slotsNetworkError;
  final SlotItem? selectedSlot; // NEVER pre-selected
  final bool submitting;
  final String? pendingIdempotencyKey;
  final String notes;

  bool get isReadyToFetchSlots =>
      selectedService != null && selectedBarber != null;

  bool get isReadyToSubmit =>
      selectedService != null &&
      selectedBarber != null &&
      selectedSlot != null &&
      !submitting;

  int get progressPercent {
    var steps = 0;
    if (selectedService != null) steps++;
    if (selectedBarber != null) steps++;
    if (selectedDate.isNotEmpty) steps++;
    if (selectedSlot != null) steps++;
    return steps * 25;
  }

  BookingFlowState copyWith({
    ServiceItem? selectedService,
    bool clearService = false,
    BarberItem? selectedBarber,
    bool clearBarber = false,
    String? selectedDate,
    String? baseTodayDate,
    bool? autoAdvancedToTomorrow,
    bool? userPickedDateManually,
    BarberSlotsResponse? slotsResponse,
    bool clearSlots = false,
    bool? loadingSlots,
    String? slotsError,
    bool clearSlotsError = false,
    bool? slotsNetworkError,
    SlotItem? selectedSlot,
    bool clearSelectedSlot = false,
    bool? submitting,
    String? pendingIdempotencyKey,
    bool clearIdempotencyKey = false,
    String? notes,
  }) {
    return BookingFlowState(
      selectedService:
          clearService ? null : (selectedService ?? this.selectedService),
      selectedBarber:
          clearBarber ? null : (selectedBarber ?? this.selectedBarber),
      selectedDate: selectedDate ?? this.selectedDate,
      baseTodayDate: baseTodayDate ?? this.baseTodayDate,
      autoAdvancedToTomorrow:
          autoAdvancedToTomorrow ?? this.autoAdvancedToTomorrow,
      userPickedDateManually:
          userPickedDateManually ?? this.userPickedDateManually,
      slotsResponse: clearSlots ? null : (slotsResponse ?? this.slotsResponse),
      loadingSlots: loadingSlots ?? this.loadingSlots,
      slotsError: clearSlotsError ? null : (slotsError ?? this.slotsError),
      slotsNetworkError: slotsNetworkError ?? this.slotsNetworkError,
      selectedSlot:
          clearSelectedSlot ? null : (selectedSlot ?? this.selectedSlot),
      submitting: submitting ?? this.submitting,
      pendingIdempotencyKey: clearIdempotencyKey
          ? null
          : (pendingIdempotencyKey ?? this.pendingIdempotencyKey),
      notes: notes ?? this.notes,
    );
  }
}

class BookingFlowNotifier extends Notifier<BookingFlowState> {
  int _slotsRequestSeq = 0;

  @override
  BookingFlowState build() {
    _slotsRequestSeq = 0;
    final todayIso = AppFormatters.formatIsoDate(AppFormatters.nowUtc7());
    return BookingFlowState(
      selectedDate: todayIso,
      baseTodayDate: todayIso,
    );
  }

  bool _matchesSlotRequest({
    required int seq,
    required int barberId,
    required int serviceId,
    required String date,
  }) {
    return seq == _slotsRequestSeq &&
        state.selectedBarber?.barberId == barberId &&
        state.selectedService?.serviceId == serviceId &&
        state.selectedDate == date;
  }

  void syncServerDateUtc7(String? serverTimeUtc7) {
    if (serverTimeUtc7 == null || serverTimeUtc7.isEmpty) return;
    try {
      final serverDate = AppFormatters.formatIsoDate(
        AppFormatters.toUtc7WallClock(serverTimeUtc7),
      );
      if (serverDate != state.baseTodayDate) {
        final shouldMoveSelected =
            !state.userPickedDateManually && state.selectedDate == state.baseTodayDate;
        state = state.copyWith(
          baseTodayDate: serverDate,
          selectedDate: shouldMoveSelected ? serverDate : state.selectedDate,
        );
      }
    } catch (_) {}
  }

  void selectService(ServiceItem service) {
    if (state.submitting) return;
    _slotsRequestSeq++;
    state = state.copyWith(
      selectedService: service,
      clearSelectedSlot: true,
      clearIdempotencyKey: true,
      clearSlotsError: true,
    );
    if (state.selectedBarber != null) {
      loadSlots();
    }
  }

  void selectBarber(BarberItem barber) {
    if (state.submitting) return;
    _slotsRequestSeq++;
    state = state.copyWith(
      selectedBarber: barber,
      clearSelectedSlot: true,
      clearIdempotencyKey: true,
      clearSlotsError: true,
    );
    if (state.selectedService != null) {
      loadSlots();
    }
  }

  void selectDate(String isoDate) {
    if (state.submitting) return;
    _slotsRequestSeq++;
    state = state.copyWith(
      selectedDate: isoDate,
      userPickedDateManually: true,
      autoAdvancedToTomorrow: false,
      clearSelectedSlot: true,
      clearIdempotencyKey: true,
      clearSlotsError: true,
    );
    if (state.isReadyToFetchSlots) {
      loadSlots();
    }
  }

  void selectSlot(SlotItem slot) {
    if (state.submitting || !slot.isAvailable) return;
    try {
      final slotDateIso = AppFormatters.formatIsoDate(
        AppFormatters.toUtc7WallClock(slot.startTime),
      );
      if (slotDateIso != state.selectedDate) return;
    } catch (_) {
      return;
    }
    state = state.copyWith(
      selectedSlot: slot,
      clearIdempotencyKey: true,
    );
  }

  void updateNotes(String notes) {
    state = state.copyWith(notes: notes);
  }

  Future<void> loadSlots() async {
    final service = state.selectedService;
    final barber = state.selectedBarber;
    if (service == null || barber == null) return;

    final requestedDate = state.selectedDate;
    final requestedManualPick = state.userPickedDateManually;
    final seq = ++_slotsRequestSeq;

    state = state.copyWith(
      loadingSlots: true,
      clearSlotsError: true,
      slotsNetworkError: false,
      clearSelectedSlot: true,
    );

    try {
      final repo = ref.read(bookingRepositoryProvider);
      var res = await repo.getBarberSlots(
        barberId: barber.barberId,
        date: requestedDate,
        serviceId: service.serviceId,
      );
      if (!_matchesSlotRequest(
        seq: seq,
        barberId: barber.barberId,
        serviceId: service.serviceId,
        date: requestedDate,
      )) {
        return;
      }

      ref.read(authProvider.notifier).markOnline();
      syncServerDateUtc7(res.serverTimeUtc7);

      var autoTomorrow = state.autoAdvancedToTomorrow;
      var effectiveDate = requestedDate;

      // Smart default: if Today has 0 available slots and user didn't pick manually,
      // automatically jump to Tomorrow.
      if (!requestedManualPick &&
          requestedDate == state.baseTodayDate &&
          res.availableSlots.isEmpty) {
        final todayDt = DateTime.parse('${state.baseTodayDate}T00:00:00');
        final tomorrowIso = AppFormatters.formatIsoDate(
          todayDt.add(const Duration(days: 1)),
        );
        final tmrRes = await repo.getBarberSlots(
          barberId: barber.barberId,
          date: tomorrowIso,
          serviceId: service.serviceId,
        );
        if (!_matchesSlotRequest(
          seq: seq,
          barberId: barber.barberId,
          serviceId: service.serviceId,
          date: requestedDate,
        )) {
          return;
        }
        if (tmrRes.availableSlots.isNotEmpty) {
          res = tmrRes;
          effectiveDate = tomorrowIso;
          autoTomorrow = true;
        }
      }

      if (!_matchesSlotRequest(
        seq: seq,
        barberId: barber.barberId,
        serviceId: service.serviceId,
        date: requestedDate,
      )) {
        return;
      }

      state = state.copyWith(
        selectedDate: effectiveDate,
        autoAdvancedToTomorrow: autoTomorrow,
        slotsResponse: res,
        loadingSlots: false,
        clearSelectedSlot: true,
      );
    } on ApiException catch (e) {
      if (!_matchesSlotRequest(
        seq: seq,
        barberId: barber.barberId,
        serviceId: service.serviceId,
        date: requestedDate,
      )) {
        return;
      }
      state = state.copyWith(
        loadingSlots: false,
        slotsError: e.isNetworkError
            ? 'Không tải được khung giờ trống do mất kết nối máy chủ. Hãy kiểm tra cáp USB và thử lại.'
            : e.message,
        slotsNetworkError: e.isNetworkError,
      );
    }
  }

  Future<BookingSubmitResult> submitBooking() async {
    final service = state.selectedService;
    final barber = state.selectedBarber;
    final slot = state.selectedSlot;
    if (service == null || barber == null || slot == null || state.submitting) {
      return const BookingSubmitError(
        ApiException(
          code: 'VALIDATION_ERROR',
          message: AppStrings.bookingConfirmMissingCta,
        ),
      );
    }

    // Xác nhận ngày của khung giờ khớp tuyệt đối với ngày đang hiển thị trước khi gửi API.
    try {
      final slotDateIso = AppFormatters.formatIsoDate(
        AppFormatters.toUtc7WallClock(slot.startTime),
      );
      if (slotDateIso != state.selectedDate) {
        state = state.copyWith(
          clearSelectedSlot: true,
          clearIdempotencyKey: true,
        );
        loadSlots();
        return const BookingSubmitError(
          ApiException(
            code: 'SLOT_DATE_MISMATCH',
            message:
                'Khung giờ vừa chọn không khớp với ngày đang hiển thị. Đang tải lại khung giờ mới nhất.',
          ),
        );
      }
    } catch (_) {
      return const BookingSubmitError(
        ApiException(
          code: 'VALIDATION_ERROR',
          message: 'Khung giờ không hợp lệ. Vui lòng chọn lại.',
        ),
      );
    }

    final key = state.pendingIdempotencyKey ??
        ref.read(apiClientProvider).createIdempotencyKey();

    state = state.copyWith(
      submitting: true,
      pendingIdempotencyKey: key,
    );

    try {
      final created = await ref.read(bookingRepositoryProvider).createBooking(
            barberId: barber.barberId,
            serviceId: service.serviceId,
            startTime: slot.startTime,
            idempotencyKey: key,
            notes: state.notes,
          );
      ref.read(authProvider.notifier).markOnline();
      ref.read(myBookingsProvider.notifier).prependOrUpdate(created);
      state = state.copyWith(
        submitting: false,
        clearSelectedSlot: true,
        clearIdempotencyKey: true,
        notes: '',
      );
      // Refresh slots quietly in background so grid reflects the newly booked slot.
      loadSlots();
      return BookingSubmitSuccess(created);
    } on ApiException catch (e) {
      state = state.copyWith(submitting: false);
      if (e.isNetworkError) {
        // Keep ALL selections and pendingIdempotencyKey intact for USB reconciliation.
        return BookingSubmitNetworkLost(e);
      }
      state = state.copyWith(clearIdempotencyKey: true);
      if (e.code == 'SLOT_CONFLICT' || e.code == 'BUFFER_CONFLICT') {
        state = state.copyWith(clearSelectedSlot: true);
        loadSlots();
      }
      return BookingSubmitError(e);
    }
  }

  /// Queries `GET /api/v1/bookings/my` after USB disconnect to avoid duplicate booking.
  Future<({bool connected, BookingItem? matchedBooking, String? errorMessage})>
      reconcileAfterDisconnect() async {
    final service = state.selectedService;
    final barber = state.selectedBarber;
    final slot = state.selectedSlot;

    try {
      final items = await ref.read(bookingRepositoryProvider).getMyBookings();
      ref.read(authProvider.notifier).markOnline();
      ref.read(myBookingsProvider.notifier).replaceWith(items);

      BookingItem? matched;
      if (service != null && barber != null && slot != null) {
        final targetUtc = AppFormatters.toUtc7WallClock(slot.startTime);
        for (final item in items) {
          if (item.barberId == barber.barberId &&
              item.serviceId == service.serviceId &&
              item.status == BookingStatus.confirmed) {
            final itemUtc7 = AppFormatters.toUtc7WallClock(item.startTime);
            if (itemUtc7.year == targetUtc.year &&
                itemUtc7.month == targetUtc.month &&
                itemUtc7.day == targetUtc.day &&
                itemUtc7.hour == targetUtc.hour &&
                itemUtc7.minute == targetUtc.minute) {
              matched = item;
              break;
            }
          }
        }
      }

      if (matched != null) {
        state = state.copyWith(
          clearSelectedSlot: true,
          clearIdempotencyKey: true,
          notes: '',
        );
      }

      return (connected: true, matchedBooking: matched, errorMessage: null);
    } on ApiException catch (e) {
      return (
        connected: false,
        matchedBooking: null,
        errorMessage: e.message,
      );
    }
  }

  void resetAll() {
    _slotsRequestSeq++;
    final todayIso = AppFormatters.formatIsoDate(AppFormatters.nowUtc7());
    state = BookingFlowState(
      selectedDate: todayIso,
      baseTodayDate: todayIso,
    );
  }
}

final bookingFlowProvider =
    NotifierProvider<BookingFlowNotifier, BookingFlowState>(
  BookingFlowNotifier.new,
);

// ---------------------------------------------------------------------------
// My Bookings History Provider (MH-07)
// ---------------------------------------------------------------------------

class MyBookingsState {
  const MyBookingsState({
    this.items = const [],
    this.loading = false,
    this.loadedOnce = false,
    this.errorMessage,
    this.isNetworkError = false,
  });

  final List<BookingItem> items;
  final bool loading;
  final bool loadedOnce;
  final String? errorMessage;
  final bool isNetworkError;

  int get confirmedCount =>
      items.where((b) => b.status == BookingStatus.confirmed).length;

  MyBookingsState copyWith({
    List<BookingItem>? items,
    bool? loading,
    bool? loadedOnce,
    String? errorMessage,
    bool clearError = false,
    bool? isNetworkError,
  }) {
    return MyBookingsState(
      items: items ?? this.items,
      loading: loading ?? this.loading,
      loadedOnce: loadedOnce ?? this.loadedOnce,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      isNetworkError: isNetworkError ?? this.isNetworkError,
    );
  }
}

class MyBookingsNotifier extends Notifier<MyBookingsState> {
  @override
  MyBookingsState build() => const MyBookingsState();

  Future<void> load({bool force = false}) async {
    if (state.loading) return;
    if (state.loadedOnce && !force && state.errorMessage == null) return;

    state = state.copyWith(loading: true, clearError: true, isNetworkError: false);
    try {
      final items = await ref.read(bookingRepositoryProvider).getMyBookings();
      ref.read(authProvider.notifier).markOnline();
      state = MyBookingsState(
        items: items,
        loading: false,
        loadedOnce: true,
      );
    } on ApiException catch (e) {
      state = state.copyWith(
        loading: false,
        loadedOnce: true,
        errorMessage: e.isNetworkError ? AppStrings.historyError : e.message,
        isNetworkError: e.isNetworkError,
      );
    }
  }

  void prependOrUpdate(BookingItem item) {
    final existing = state.items.where((b) => b.bookingId != item.bookingId).toList();
    state = state.copyWith(
      items: [item, ...existing],
      loadedOnce: true,
      clearError: true,
    );
  }

  void replaceWith(List<BookingItem> items) {
    state = MyBookingsState(
      items: items,
      loading: false,
      loadedOnce: true,
    );
  }

  void clear() {
    state = const MyBookingsState();
  }
}

final myBookingsProvider =
    NotifierProvider<MyBookingsNotifier, MyBookingsState>(
  MyBookingsNotifier.new,
);

// ---------------------------------------------------------------------------
// System Health & Demo Mode Provider (MH-10)
// ---------------------------------------------------------------------------

class SystemHealthState {
  const SystemHealthState({
    this.snapshot,
    this.checking = false,
    this.resetting = false,
  });

  final SystemHealthSnapshot? snapshot;
  final bool checking;
  final bool resetting;

  SystemHealthState copyWith({
    SystemHealthSnapshot? snapshot,
    bool? checking,
    bool? resetting,
  }) {
    return SystemHealthState(
      snapshot: snapshot ?? this.snapshot,
      checking: checking ?? this.checking,
      resetting: resetting ?? this.resetting,
    );
  }
}

class SystemHealthNotifier extends Notifier<SystemHealthState> {
  @override
  SystemHealthState build() => const SystemHealthState();

  Future<void> checkAll() async {
    if (state.checking) return;
    state = state.copyWith(checking: true);
    try {
      final snap = await ref.read(systemRepositoryProvider).checkAllComponents();
      ref
          .read(bookingFlowProvider.notifier)
          .syncServerDateUtc7(snap.serverTimeUtc7);
      if (snap.api.ok) {
        ref.read(authProvider.notifier).markOnline();
      }
      state = SystemHealthState(
        snapshot: snap,
        checking: false,
        resetting: state.resetting,
      );
    } catch (_) {
      state = state.copyWith(checking: false);
    }
  }

  Future<DemoResetResponse> resetDemoData(String pin) async {
    state = state.copyWith(resetting: true);
    try {
      final res =
          await ref.read(systemRepositoryProvider).resetDemoData(pin: pin);
      state = state.copyWith(resetting: false);

      // Re-verify session after seed reset (in case test user or UserSessions were reset).
      final currentUser = ref.read(authProvider).user;
      try {
        await ref.read(authRepositoryProvider).me();
        ref.read(bookingFlowProvider.notifier).resetAll();
        await ref.read(servicesProvider.notifier).load(force: true);
        await ref.read(barbersProvider.notifier).load(force: true);
        await ref.read(myBookingsProvider.notifier).load(force: true);
      } on ApiException catch (e) {
        if (e.isUnauthorized || currentUser != null) {
          await ref.read(authProvider.notifier).handleSessionExpired();
        }
      }

      return res;
    } catch (e) {
      state = state.copyWith(resetting: false);
      rethrow;
    }
  }
}

final systemHealthProvider =
    NotifierProvider<SystemHealthNotifier, SystemHealthState>(
  SystemHealthNotifier.new,
);
