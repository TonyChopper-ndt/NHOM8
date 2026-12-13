import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nhom8_hair_studio/core/ai_contracts.dart';
import 'package:nhom8_hair_studio/core/api_client.dart';
import 'package:nhom8_hair_studio/core/app_config.dart';
import 'package:nhom8_hair_studio/core/app_theme.dart';
import 'package:nhom8_hair_studio/core/formatters.dart';
import 'package:nhom8_hair_studio/core/secure_session_storage.dart';
import 'package:nhom8_hair_studio/core/validators.dart';
import 'package:nhom8_hair_studio/data/booking_repository.dart';
import 'package:nhom8_hair_studio/features/ai_hair_color/ai_hair_color_screen.dart';
import 'package:nhom8_hair_studio/features/ai_hair_color/hair_color_models.dart';
import 'package:nhom8_hair_studio/features/auth/login_screen.dart';
import 'package:nhom8_hair_studio/features/auth/register_screen.dart';
import 'package:nhom8_hair_studio/features/barbers/barbers_screen.dart';
import 'package:nhom8_hair_studio/features/booking/booking_screen.dart';
import 'package:nhom8_hair_studio/features/history/history_screen.dart';
import 'package:nhom8_hair_studio/features/home/main_shell.dart';
import 'package:nhom8_hair_studio/features/services/services_screen.dart';
import 'package:nhom8_hair_studio/features/system/system_screen.dart';
import 'package:nhom8_hair_studio/models/auth_models.dart';
import 'package:nhom8_hair_studio/models/barber_item.dart';
import 'package:nhom8_hair_studio/models/booking_models.dart';
import 'package:nhom8_hair_studio/models/health_models.dart';
import 'package:nhom8_hair_studio/models/service_item.dart';
import 'package:nhom8_hair_studio/models/slot_models.dart';
import 'package:nhom8_hair_studio/providers/app_providers.dart';
import 'package:nhom8_hair_studio/shared/widgets/sculptural_3d_art.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeAiHealthService implements AiHealthService {
  @override
  Future<AiProbeResult> checkTflite() async =>
      (ok: true, detail: 'Đã nạp hair_segmenter.tflite', ms: 14);

  @override
  Future<AiProbeResult> checkYolo() async =>
      (ok: true, detail: 'Đã nạp yolo_hairstyle_fp16.tflite', ms: 18);
}

class _FakeAuthNotifier extends AuthNotifier {
  _FakeAuthNotifier(this._initial);
  final AuthState _initial;

  @override
  AuthState build() => _initial;

  @override
  Future<void> bootstrap() async {}
}

class _FakeServicesNotifier extends ServicesNotifier {
  _FakeServicesNotifier(this._initial);
  final CatalogListState<ServiceItem> _initial;

  @override
  CatalogListState<ServiceItem> build() => _initial;

  @override
  Future<void> load({bool force = false}) async {}
}

class _FakeBarbersNotifier extends BarbersNotifier {
  _FakeBarbersNotifier(this._initial);
  final CatalogListState<BarberItem> _initial;

  @override
  CatalogListState<BarberItem> build() => _initial;

  @override
  Future<void> load({bool force = false}) async {}
}

class _FakeBookingsNotifier extends MyBookingsNotifier {
  _FakeBookingsNotifier(this._initial);
  final MyBookingsState _initial;

  @override
  MyBookingsState build() => _initial;

  @override
  Future<void> load({bool force = false}) async {}
}

class _FakeSystemHealthNotifier extends SystemHealthNotifier {
  _FakeSystemHealthNotifier(this._initial, {this.onResetPin});
  final SystemHealthState _initial;
  final void Function(String pin)? onResetPin;

  @override
  SystemHealthState build() => _initial;

  @override
  Future<void> checkAll() async {}

  @override
  Future<DemoResetResponse> resetDemoData(String pin) async {
    onResetPin?.call(pin);
    return const DemoResetResponse(
      reset: true,
      durationMs: 42,
      message: 'Đã khôi phục sạch dữ liệu mẫu.',
      serverTimeUtc7: '2026-12-09T14:50:00+07:00',
    );
  }
}

class _DelayedSlotsBookingRepository extends BookingRepository {
  _DelayedSlotsBookingRepository(this._completers)
      : super(
          apiClient: ApiClient(
            sessionStorage: SecureSessionStorage(),
            initialBaseUrl: AppConfig.usbReverseUrl,
          ),
        );

  final Map<String, Completer<BarberSlotsResponse>> _completers;

  @override
  Future<BarberSlotsResponse> getBarberSlots({
    required int barberId,
    required String date,
    required int serviceId,
  }) {
    return (_completers[date] ?? Completer<BarberSlotsResponse>()).future;
  }
}

class _FakeBookingFlowNotifier extends BookingFlowNotifier {
  _FakeBookingFlowNotifier(this._initial);
  final BookingFlowState _initial;

  @override
  BookingFlowState build() => _initial;

  @override
  Future<void> loadSlots() async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
  });

  group('Validators & Formatters', () {
    test('Phone validation enforces 10-digit VN prefixes 03/05/07/08/09', () {
      expect(AppValidators.isValidPhone('0912345678'), isTrue);
      expect(AppValidators.isValidPhone('0356789012'), isTrue);
      expect(AppValidators.isValidPhone('0123456789'), isFalse);
      expect(AppValidators.isValidPhone('091234567'), isFalse);
    });

    test('Password validation handles 40 Vietnamese Unicode chars and rejects spaces', () {
      final unicode40 = List.filled(40, 'á').join();
      expect(AppValidators.isValidPassword(unicode40), isTrue);
      expect(AppValidators.isValidPassword(' Salon@2026'), isFalse);
      expect(AppValidators.isValidPassword('Salon@2026 '), isFalse);
      expect(AppValidators.isValidPassword('12345'), isFalse);
    });

    test('VND formatting & UUID v4 & UTC+7 conversion', () {
      expect(AppFormatters.formatVnd(120000), '120.000 đ');
      expect(AppFormatters.formatVnd(70000), '70.000 đ');
      final uuid = AppFormatters.newUuidV4();
      expect(
        RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$')
            .hasMatch(uuid),
        isTrue,
      );
      final dt = AppFormatters.toUtc7WallClock('2026-12-10T15:00:00+07:00');
      expect(dt.hour, 15);
      expect(dt.minute, 0);
    });
  });

  group('NHOM8 HAIR STUDIO UI & Flows', () {
    testWidgets('Sculptural3DArt rotates and cycles material palettes under disableAnimations', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.build(),
          home: MediaQuery(
            data: const MediaQueryData(disableAnimations: true),
            child: const Scaffold(
              body: SizedBox(
                height: 280,
                child: Sculptural3DArt(showDragHint: true),
              ),
            ),
          ),
        ),
      );

      expect(find.text('01 / FLOW'), findsOneWidget);
      await tester.tap(find.text('◐'));
      await tester.pump();
      expect(find.text('02 / SCULPT'), findsOneWidget);

      await tester.tap(find.text('↻'));
      await tester.pump();
      expect(find.text('02 / SCULPT'), findsOneWidget);
    });

    testWidgets('LoginScreen matches Chairman rules (no forbidden buttons/markers/MH codes) & quick-fill works at 360x640 1.3x', (tester) async {
      await tester.binding.setSurfaceSize(const Size(360, 640));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authProvider.overrideWith(
              () => _FakeAuthNotifier(
                const AuthState(phase: AuthPhase.unauthenticated),
              ),
            ),
            aiHealthServiceProvider.overrideWithValue(_FakeAiHealthService()),
          ],
          child: MaterialApp(
            theme: AppTheme.build(),
            home: MediaQuery(
              data: const MediaQueryData(
                size: Size(360, 640),
                textScaler: TextScaler.linear(1.3),
                disableAnimations: true,
              ),
              child: const LoginScreen(),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('NHOM8'), findsOneWidget);
      expect(find.text('HAIR STUDIO'), findsOneWidget);
      expect(find.text('Chào bạn trở lại.'), findsOneWidget);

      expect(find.textContaining('Motion'), findsNothing);
      expect(find.textContaining('BEGIN YOUR TRANSFORMATION'), findsNothing);
      expect(find.textContaining('CREATE YOUR STUDIO PASS'), findsNothing);
      expect(find.textContaining('MH-01'), findsNothing);

      await tester.tap(find.text('✧ Điền nhanh'));
      await tester.pump();
      expect(find.text('0912345678'), findsOneWidget);
      expect(find.text('Salon@2026'), findsOneWidget);
    });

    testWidgets('RegisterScreen renders clean without MH-02 or forbidden markers', (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            aiHealthServiceProvider.overrideWithValue(_FakeAiHealthService()),
          ],
          child: MaterialApp(
            theme: AppTheme.build(),
            home: MediaQuery(
              data: const MediaQueryData(disableAnimations: true),
              child: const RegisterScreen(),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('Đăng ký tài khoản mới'), findsOneWidget);
      expect(find.text('Tạo tài khoản'), findsOneWidget);
      expect(find.textContaining('MH-02'), findsNothing);
      expect(find.textContaining('CREATE YOUR STUDIO PASS'), findsNothing);
      expect(find.textContaining('Motion'), findsNothing);
    });

    testWidgets('MainShell Home, Services, Barbers, Booking, History, and System screens render cleanly', (tester) async {
      const demoUser = UserProfile(
        userId: 1,
        phone: '0912345678',
        fullName: 'Nguyễn Hoàng Nam',
        role: 'Customer',
      );
      const service = ServiceItem(
        serviceId: 1,
        branchId: 1,
        name: 'Cắt gội tạo kiểu',
        category: 'Chung',
        price: 120000,
        durationMinutes: 45,
        description: 'Cắt tạo kiểu theo dáng mặt',
        displayOrder: 1,
      );
      const barber = BarberItem(
        barberId: 1,
        branchId: 1,
        fullName: 'Nguyễn Minh Tuấn',
        level: 'Master',
        specialty: 'Fade, Undercut',
        experienceYears: 8,
        rating: 4.9,
      );
      const slotsRes = BarberSlotsResponse(
        barberId: 1,
        serviceId: 1,
        serviceDurationMinutes: 45,
        bufferMinutes: 10,
        date: '2026-12-10',
        isWorkingDay: true,
        serverTimeUtc7: '2026-12-10T10:00:00+07:00',
        slots: [
          SlotItem(
            startTime: '2026-12-10T15:00:00+07:00',
            endTime: '2026-12-10T15:45:00+07:00',
            startTimeUtc: '2026-12-10T08:00:00Z',
            label: '15:00',
            status: SlotStatus.available,
          ),
          SlotItem(
            startTime: '2026-12-10T16:00:00+07:00',
            endTime: '2026-12-10T16:45:00+07:00',
            startTimeUtc: '2026-12-10T09:00:00Z',
            label: '16:00',
            status: SlotStatus.booked,
            reason: 'BARBER_BOOKED',
          ),
        ],
      );
      const sampleBooking = BookingItem(
        bookingId: 1,
        bookingCode: 'BK-SEED-0001',
        branchId: 1,
        barberId: 1,
        barberName: 'Nguyễn Minh Tuấn',
        serviceId: 1,
        serviceNameSnapshot: 'Cắt gội tạo kiểu',
        priceSnapshot: 120000,
        durationSnapshot: 45,
        bufferMinutesSnapshot: 10,
        bookingDateLocal: '2026-12-10',
        startTime: '2026-12-10T09:00:00+07:00',
        endTime: '2026-12-10T09:45:00+07:00',
        startTimeUtc: '2026-12-10T02:00:00Z',
        endTimeUtc: '2026-12-10T02:45:00Z',
        status: BookingStatus.confirmed,
        statusLabelVi: 'Đã đặt',
        createdAtUtc: '2026-12-08T07:00:00Z',
      );

      final fakeSnap = SystemHealthSnapshot(
        api: const HealthLightStatus(
          keyName: 'api',
          title: 'API cục bộ',
          ok: true,
          detail: 'Hoạt động · 12 ms',
          latencyMs: 12,
        ),
        sqlServer: const HealthLightStatus(
          keyName: 'sql',
          title: 'SQL Server & Dữ liệu mẫu',
          ok: true,
          detail: 'Sẵn sàng',
          latencyMs: 7,
        ),
        yolo: const HealthLightStatus(
          keyName: 'yolo',
          title: 'Mô hình YOLO on-device',
          ok: true,
          detail: 'Sẵn sàng',
          latencyMs: 15,
        ),
        tflite: const HealthLightStatus(
          keyName: 'tflite',
          title: 'Mô hình TFLite tách tóc',
          ok: true,
          detail: 'Sẵn sàng',
          latencyMs: 14,
        ),
        checkedAt: DateTime(2026, 12, 8, 14, 30),
        serverTimeUtc7: '2026-12-08T14:30:00+07:00',
      );

      buildOverrides() => [
            aiHealthServiceProvider.overrideWithValue(_FakeAiHealthService()),
            authProvider.overrideWith(
              () => _FakeAuthNotifier(
                const AuthState(phase: AuthPhase.authenticated, user: demoUser),
              ),
            ),
            servicesProvider.overrideWith(
              () => _FakeServicesNotifier(
                const CatalogListState<ServiceItem>(
                  items: [service],
                  loadedOnce: true,
                ),
              ),
            ),
            barbersProvider.overrideWith(
              () => _FakeBarbersNotifier(
                const CatalogListState<BarberItem>(
                  items: [barber],
                  loadedOnce: true,
                ),
              ),
            ),
            myBookingsProvider.overrideWith(
              () => _FakeBookingsNotifier(
                const MyBookingsState(items: [sampleBooking], loadedOnce: true),
              ),
            ),
            systemHealthProvider.overrideWith(
              () => _FakeSystemHealthNotifier(
                SystemHealthState(snapshot: fakeSnap),
              ),
            ),
            bookingFlowProvider.overrideWith(
              () => _FakeBookingFlowNotifier(
                const BookingFlowState(
                  selectedService: service,
                  selectedBarber: barber,
                  selectedDate: '2026-12-10',
                  baseTodayDate: '2026-12-10',
                  slotsResponse: slotsRes,
                ),
              ),
            ),
          ];

      // 1. MainShell (Home)
      await tester.pumpWidget(
        ProviderScope(
          overrides: buildOverrides(),
          child: MaterialApp(
            theme: AppTheme.build(),
            home: MediaQuery(
              data: const MediaQueryData(disableAnimations: true),
              child: const MainShell(),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.text('Xin chào, Nguyễn Hoàng Nam'), findsOneWidget);
      expect(find.text('ĐẶT LỊCH NGAY'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Công cụ AI Tóc'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Công cụ AI Tóc'), findsOneWidget);
      expect(find.textContaining('MH-'), findsNothing);
      expect(find.textContaining('Motion'), findsNothing);

      // 2. ServicesScreen
      await tester.pumpWidget(
        ProviderScope(
          overrides: buildOverrides(),
          child: MaterialApp(theme: AppTheme.build(), home: const ServicesScreen()),
        ),
      );
      await tester.pump();
      expect(find.text('Danh sách dịch vụ'), findsOneWidget);
      expect(find.text('120.000 đ'), findsOneWidget);

      // 3. BarbersScreen
      await tester.pumpWidget(
        ProviderScope(
          overrides: buildOverrides(),
          child: MaterialApp(theme: AppTheme.build(), home: const BarbersScreen()),
        ),
      );
      await tester.pump();
      expect(find.text('Chọn thợ cắt tóc'), findsOneWidget);
      expect(find.text('Nguyễn Minh Tuấn'), findsOneWidget);

      // 4. BookingScreen (verify NO slot pre-selected!)
      await tester.pumpWidget(
        ProviderScope(
          overrides: buildOverrides(),
          child: MaterialApp(theme: AppTheme.build(), home: const BookingScreen()),
        ),
      );
      await tester.pump();
      expect(find.text('Đặt lịch cắt tóc'), findsOneWidget);
      expect(find.text('15:00'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Vui lòng chọn đủ dịch vụ, thợ và giờ'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Vui lòng chọn đủ dịch vụ, thợ và giờ'), findsOneWidget);

      // 5. HistoryScreen
      await tester.pumpWidget(
        ProviderScope(
          overrides: buildOverrides(),
          child: MaterialApp(theme: AppTheme.build(), home: const HistoryScreen()),
        ),
      );
      await tester.pump();
      expect(find.text('Lịch sử đặt lịch'), findsOneWidget);
      expect(find.text('BK-SEED-0001'), findsOneWidget);
      expect(find.text('Sao chép'), findsOneWidget);

      // 6. SystemScreen (Reset hidden until PIN 2026, endpoint switcher present)
      await tester.pumpWidget(
        ProviderScope(
          overrides: buildOverrides(),
          child: MaterialApp(
            theme: AppTheme.build(),
            home: const SystemScreen(key: ValueKey('demo-on')),
          ),
        ),
      );
      await tester.pump();
      expect(find.text('API cục bộ'), findsOneWidget);
      expect(find.text('SQL Server & Dữ liệu mẫu'), findsOneWidget);
      expect(find.text('Mô hình YOLO on-device'), findsOneWidget);
      expect(find.text('Mô hình TFLite tách tóc'), findsOneWidget);
      expect(find.text('Khôi phục dữ liệu mẫu'), findsNothing);
      expect(find.text(AppConfig.usbReverseUrl.replaceFirst('http://', '')), findsOneWidget);
      expect(find.text(AppConfig.emulatorUrl.replaceFirst('http://', '')), findsOneWidget);
    });

    testWidgets('AiHairColorScreen shows 10 dye presets, 75% default intensity, samples, and disclaimer', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.build(),
          home: const AiHairColorScreen(),
        ),
      );
      await tester.pump();

      expect(find.text('Thử màu nhuộm tóc'), findsOneWidget);
      expect(find.text('Thư viện'), findsOneWidget);
      expect(find.text('Chụp ảnh'), findsOneWidget);
      expect(find.text(kHairSampleAssets[0].label), findsOneWidget);
      expect(find.text(kHairSampleAssets[1].label), findsOneWidget);

      await tester.scrollUntilVisible(
        find.text('Màu mô phỏng, thợ sẽ tư vấn khi xem tóc'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('75%'), findsOneWidget);
      expect(find.text('Về 75%'), findsOneWidget);
      expect(find.text('Màu mô phỏng, thợ sẽ tư vấn khi xem tóc'), findsOneWidget);
      expect(find.text(kHairDyePresets.first.name), findsWidgets);
      expect(find.text(kHairDyePresets.last.name), findsOneWidget);
    });

    test('BookingFlowNotifier drops stale slot responses when date changes rapidly', () async {
      const service = ServiceItem(
        serviceId: 1,
        branchId: 1,
        name: 'Cắt gội tạo kiểu',
        category: 'Chung',
        price: 120000,
        durationMinutes: 45,
        description: '',
        displayOrder: 1,
      );
      const barber = BarberItem(
        barberId: 1,
        branchId: 1,
        fullName: 'Nguyễn Minh Tuấn',
        level: 'Master',
        specialty: 'Fade',
        experienceYears: 8,
        rating: 4.9,
      );

      final friCompleter = Completer<BarberSlotsResponse>();
      final satCompleter = Completer<BarberSlotsResponse>();
      final repo = _DelayedSlotsBookingRepository({
        '2026-12-11': friCompleter,
        '2026-12-12': satCompleter,
      });

      final container = ProviderContainer(
        overrides: [
          bookingRepositoryProvider.overrideWithValue(repo),
        ],
      );
      addTearDown(container.dispose);

      final notifier = container.read(bookingFlowProvider.notifier);
      notifier.selectService(service);
      notifier.selectBarber(barber);

      // Select Friday (slow), then rapidly switch to Saturday (fast)
      notifier.selectDate('2026-12-11');
      notifier.selectDate('2026-12-12');

      satCompleter.complete(
        const BarberSlotsResponse(
          barberId: 1,
          serviceId: 1,
          serviceDurationMinutes: 45,
          bufferMinutes: 10,
          date: '2026-12-12',
          isWorkingDay: true,
          serverTimeUtc7: '2026-12-10T10:00:00+07:00',
          slots: [
            SlotItem(
              startTime: '2026-12-12T10:00:00+07:00',
              endTime: '2026-12-12T10:45:00+07:00',
              startTimeUtc: '2026-12-12T03:00:00Z',
              label: '10:00',
              status: SlotStatus.available,
            ),
          ],
        ),
      );
      await Future<void>.delayed(Duration.zero);

      expect(container.read(bookingFlowProvider).selectedDate, '2026-12-12');
      expect(container.read(bookingFlowProvider).slotsResponse?.date, '2026-12-12');

      // Stale Friday response arrives late — MUST be ignored!
      friCompleter.complete(
        const BarberSlotsResponse(
          barberId: 1,
          serviceId: 1,
          serviceDurationMinutes: 45,
          bufferMinutes: 10,
          date: '2026-12-11',
          isWorkingDay: true,
          serverTimeUtc7: '2026-12-10T10:00:00+07:00',
          slots: [
            SlotItem(
              startTime: '2026-12-11T09:00:00+07:00',
              endTime: '2026-12-11T09:45:00+07:00',
              startTimeUtc: '2026-12-11T02:00:00Z',
              label: '09:00',
              status: SlotStatus.available,
            ),
          ],
        ),
      );
      await Future<void>.delayed(Duration.zero);

      expect(container.read(bookingFlowProvider).selectedDate, '2026-12-12');
      expect(container.read(bookingFlowProvider).slotsResponse?.date, '2026-12-12');
      expect(
        container.read(bookingFlowProvider).slotsResponse?.slots.first.label,
        '10:00',
      );
    });

    testWidgets('SystemScreen syncs Reset button with serverDemoMode and sends user-entered PIN', (tester) async {
      const demoUser = UserProfile(
        userId: 1,
        phone: '0912345678',
        fullName: 'Nguyễn Hoàng Nam',
        role: 'Customer',
      );
      SystemHealthSnapshot makeSnap(bool serverDemoMode) => SystemHealthSnapshot(
            api: const HealthLightStatus(
              keyName: 'api',
              title: 'API cục bộ',
              ok: true,
              detail: 'Hoạt động · 10 ms',
              latencyMs: 10,
            ),
            sqlServer: const HealthLightStatus(
              keyName: 'sql',
              title: 'SQL Server & Dữ liệu mẫu',
              ok: true,
              detail: 'Sẵn sàng',
              latencyMs: 6,
            ),
            yolo: const HealthLightStatus(
              keyName: 'yolo',
              title: 'Mô hình YOLO on-device',
              ok: true,
              detail: 'Sẵn sàng',
              latencyMs: 12,
            ),
            tflite: const HealthLightStatus(
              keyName: 'tflite',
              title: 'Mô hình TFLite tách tóc',
              ok: true,
              detail: 'Sẵn sàng',
              latencyMs: 14,
            ),
            checkedAt: DateTime(2026, 12, 9, 14, 50),
            serverTimeUtc7: '2026-12-09T14:50:00+07:00',
            serverDemoMode: serverDemoMode,
          );

      // 1) Server Demo Mode OFF -> Reset button hidden, explanation shown
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            aiHealthServiceProvider.overrideWithValue(_FakeAiHealthService()),
            authProvider.overrideWith(
              () => _FakeAuthNotifier(
                const AuthState(phase: AuthPhase.authenticated, user: demoUser),
              ),
            ),
            systemHealthProvider.overrideWith(
              () => _FakeSystemHealthNotifier(
                SystemHealthState(snapshot: makeSnap(false)),
              ),
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.build(),
            home: const SystemScreen(key: ValueKey('demo-on')),
          ),
        ),
      );
      await tester.pump();
      await tester.scrollUntilVisible(
        find.textContaining('Demo:Enabled = false'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Khôi phục dữ liệu mẫu'), findsNothing);
      expect(find.textContaining('Demo:Enabled = false'), findsOneWidget);

      // 2) Server Demo Mode ON -> Reset button shown, sends custom entered PIN
      String? sentPin;
      await tester.pumpWidget(
        ProviderScope(
          key: const ValueKey('scope-demo-on'),
          overrides: [
            aiHealthServiceProvider.overrideWithValue(_FakeAiHealthService()),
            authProvider.overrideWith(
              () => _FakeAuthNotifier(
                const AuthState(phase: AuthPhase.authenticated, user: demoUser),
              ),
            ),
            systemHealthProvider.overrideWith(
              () => _FakeSystemHealthNotifier(
                SystemHealthState(snapshot: makeSnap(true)),
                onResetPin: (pin) => sentPin = pin,
              ),
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.build(),
            home: const SystemScreen(key: ValueKey('demo-on-2')),
          ),
        ),
      );
      await tester.pump();
      await tester.scrollUntilVisible(
        find.text('Khôi phục dữ liệu mẫu'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('Khôi phục dữ liệu mẫu'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Tiếp tục'));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), '9876');
      await tester.tap(find.text('Xác nhận khôi phục'));
      await tester.pumpAndSettle();

      expect(sentPin, '9876');
    });
  });
}
