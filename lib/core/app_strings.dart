/// Centralized Vietnamese copy deck for NHOM8 HAIR STUDIO.
/// Strictly follows `noi-dung.md` and Chairman's final overrides
/// (no MH-xx codes, no English marketing markers, no top Motion/System corner buttons).
abstract final class AppStrings {
  static const String brandMain = 'NHOM8';
  static const String brandSub = 'HAIR STUDIO';
  static const String salonFullAddress = 'Tiệm Tóc AI Salon · 123 Nguyễn Huệ · 08:30 – 20:30';

  // Common buttons & labels
  static const String btnRetry = 'Thử lại';
  static const String btnCheckSystem = 'Mở Kiểm tra hệ thống';
  static const String btnBack = 'Quay lại';
  static const String btnClose = 'Đóng';
  static const String btnCancel = 'Hủy';
  static const String btnUnderstood = 'Đã hiểu';
  static const String btnRefresh = 'Làm mới';
  static const String btnCopyCode = 'Sao chép mã lịch';
  static const String btnCopyShort = 'Sao chép';

  static String toastCopiedCode(String code) => 'Đã sao chép mã lịch $code';

  // Network & session errors
  static const String sessionExpired =
      'Phiên đăng nhập đã hết hạn, vui lòng đăng nhập lại.';
  static const String networkGeneric =
      'Không kết nối được tới máy chủ cục bộ. Hãy kiểm tra cáp USB hoặc mở Kiểm tra hệ thống.';
  static const String serverGeneric =
      'Hệ thống đang bận xử lý. Bạn vui lòng thử lại sau ít giây.';

  // Login
  static const String heroTagline = 'NGHỆ THUẬT TẠO KIỂU';
  static const String heroHeadlineTop = 'Tóc là';
  static const String heroHeadlineAccent = 'nghệ thuật.';
  static const String drag3dHint = 'KÉO ĐỂ XOAY 3D';
  static const String loginHeading = 'Chào bạn trở lại.';
  static const String loginSub = 'Một diện mạo mới. Một phiên bản mới.';
  static const String quickDemoLabel = 'TK mẫu: 0912345678 · Salon@2026';
  static const String quickDemoBtn = '✧ Điền nhanh';
  static const String phoneLabel = 'SỐ ĐIỆN THOẠI';
  static const String phoneHint = 'Nhập số điện thoại 10 số';
  static const String passwordLabel = 'MẬT KHẨU';
  static const String passwordHint = 'Nhập mật khẩu (6–50 ký tự)';
  static const String forgotPassword = 'Quên mật khẩu?';
  static const String loginBtn = 'Đăng nhập ngay';
  static const String loginLoadingBtn = 'Đang đăng nhập...';
  static const String noAccountYet = 'Chưa có tài khoản?';
  static const String registerNow = 'Đăng ký ngay';
  static const String forgotPwBody =
      'Phiên bản trình diễn cục bộ chưa hỗ trợ gửi mã SMS. Bạn vui lòng liên hệ quầy lễ tân hoặc tạo tài khoản mới để tiếp tục trải nghiệm.';
  static const String registerNew = 'Đăng ký mới';

  // Register
  static const String regHeroTagline = 'TẠO TÀI KHOẢN MỚI';
  static const String regHeroTop = 'Tạo phiên';
  static const String regHeroAccent = 'bản mới.';
  static const String regTitle = 'Đăng ký tài khoản mới';
  static const String regSub =
      'Tạo tài khoản nhanh để đặt lịch cắt tóc và lưu lịch sử hẹn.';
  static const String fullNameLabel = 'HỌ VÀ TÊN';
  static const String fullNameHint = 'Ví dụ: Trần Minh Khôi';
  static const String regPasswordLabel = 'MẬT KHẨU (6–50 KÝ TỰ)';
  static const String confirmPasswordLabel = 'NHẬP LẠI MẬT KHẨU';
  static const String confirmPasswordHint = 'Nhập lại giống mật khẩu trên';
  static const String regPrivacyNote =
      'Ứng dụng chỉ lưu họ tên và số điện thoại để xác nhận lịch hẹn.';
  static const String regBtn = 'Tạo tài khoản';
  static const String regLoadingBtn = 'Đang tạo tài khoản...';
  static const String alreadyHaveAccount = 'Đã có tài khoản?';
  static const String loginNow = 'Đăng nhập ngay';

  // Validation messages
  static const String errPhoneEmpty = 'Vui lòng nhập số điện thoại.';
  static const String errPhoneInvalid =
      'Số điện thoại gồm 10 chữ số, bắt đầu bằng 03, 05, 07, 08 hoặc 09.';
  static const String errFullNameInvalid =
      'Họ và tên cần từ 2 đến 60 ký tự. Bạn vui lòng nhập đầy đủ.';
  static const String errPasswordEmpty = 'Vui lòng nhập mật khẩu.';
  static const String errPasswordInvalid =
      'Mật khẩu phải từ 6 đến 50 ký tự và không có khoảng trắng ở đầu hoặc cuối.';
  static const String errConfirmMismatch =
      'Mật khẩu nhập lại chưa khớp. Bạn hãy kiểm tra lại.';

  // Home
  static const String tabHome = 'Trang chủ';
  static const String tabBooking = 'Đặt lịch';
  static const String tabHistory = 'Lịch sử';
  static const String tabSystem = 'Hệ thống';

  static const String homeOfflineBanner =
      'Chưa kết nối được tới máy chủ cục bộ — Các tính năng AI trên máy vẫn dùng bình thường.';
  static const String homeBookingEyebrow = '✳ ĐẶT LỊCH NHANH ≤ 5 CHẠM';
  static const String homeBookingTitle = 'Đặt lịch cắt tóc';
  static const String homeBookingSub =
      'Chọn dịch vụ, thợ quen và khung giờ trống chuẩn UTC+7 trong chưa tới 60 giây.';
  static const String homeBookingCta = 'ĐẶT LỊCH NGAY';
  static const String homeServicesTitle = 'Dịch vụ';
  static const String homeServicesSub = 'Bảng giá & thời lượng';
  static const String homeBarbersTitle = 'Chọn thợ';
  static const String homeBarbersSub = 'Đội ngũ thợ tại tiệm';
  static const String homeHistoryTitle = 'Lịch sử đặt lịch của tôi';
  static const String homeAiSectionTitle = 'Công cụ AI Tóc';
  static const String homeAiSectionBadge = 'Chạy trên máy';
  static const String homeYoloTitle = 'Nhận diện kiểu tóc';
  static const String homeYoloSub = 'Quét trực tiếp camera YOLO';
  static const String homeTfliteTitle = 'Thử màu nhuộm tóc';
  static const String homeTfliteSub = 'TFLite · 10 màu nhuộm';
  static const String homePrivacyStrip =
      'Xử lý trực tiếp trên điện thoại · 0 byte ảnh gửi đi';

  // Services
  static const String servicesTitle = 'Danh sách dịch vụ';
  static const String servicesGuide =
      'Chọn 1 dịch vụ bên dưới để chuyển thẳng sang đặt lịch.';
  static const String servicesEmptyTitle = 'Chưa có dịch vụ nào đang mở';
  static const String servicesEmptyBody =
      'Hiện tiệm chưa mở danh mục dịch vụ đặt lịch. Bạn hãy kéo xuống hoặc bấm Tải lại.';
  static const String servicesError =
      'Không tải được danh sách dịch vụ do mất kết nối máy chủ. Hãy kiểm tra cáp USB rồi bấm Thử lại.';

  // Barbers
  static const String barbersTitle = 'Chọn thợ cắt tóc';
  static const String barbersEmptyTitle = 'Chưa có thợ đang nhận lịch';
  static const String barbersEmptyBody =
      'Hiện chưa có thợ cắt tóc nào mở lịch hôm nay. Bạn hãy thử tải lại sau.';
  static const String barbersError =
      'Không tải được danh sách thợ do mất kết nối máy chủ. Hãy kiểm tra cáp USB rồi bấm Thử lại.';

  // Booking
  static const String bookingTitle = 'Đặt lịch cắt tóc';
  static const String bookingFastBadge = '≤ 5 chạm';
  static const String bookingStep1 = '1. Chọn dịch vụ';
  static const String bookingStep2 = '2. Chọn thợ cắt tóc';
  static const String bookingStep3 = '3. Chọn ngày hẹn (15 ngày tới)';
  static const String bookingStep4 = '4. Chọn khung giờ trống';
  static const String bookingSeeAll = 'Xem tất cả';
  static const String bookingAutoTomorrowHint =
      'Hôm nay đã hết khung giờ trống, ứng dụng đang hiển thị lịch Ngày mai.';
  static const String bookingPickServiceBarberPrompt =
      'Hãy chọn 1 dịch vụ và 1 thợ cắt tóc để xem các khung giờ còn trống.';
  static const String bookingSummaryTitle = '✳ TÓM TẮT LỊCH HẸN';
  static const String bookingConfirmCta = 'XÁC NHẬN ĐẶT LỊCH';
  static const String bookingConfirmMissingCta = 'Vui lòng chọn đủ dịch vụ, thợ và giờ';
  static const String bookingSubmittingCta = 'Đang giữ chỗ...';
  static const String bookingSuccessTitle = 'Đặt lịch thành công!';
  static const String bookingSuccessViewHistory = 'Xem Lịch sử đặt lịch';
  static const String bookingSuccessHome = 'Về Trang chủ';
  static const String bookingUsbLostTitle = 'Chưa xác nhận được kết nối';
  static const String bookingUsbLostBody =
      'Kết nối tới máy chủ bị gián đoạn khi đang gửi đặt lịch. Lựa chọn của bạn vẫn được giữ nguyên. Hãy cắm lại cáp USB rồi đối chiếu Lịch sử để tránh đặt trùng.';
  static const String bookingReconcileBtn = 'Kiểm tra kết nối & Đối chiếu Lịch sử';
  static const String bookingCloseCheckBtn = 'Đóng để kiểm tra lại';
  static const String bookingReconcileFound =
      'Lịch hẹn của bạn đã được lưu thành công trước khi mất kết nối.';
  static const String bookingReconcileNotFound =
      'Lịch hẹn chưa được lưu trên máy chủ. Lựa chọn của bạn vẫn giữ nguyên, bạn có thể bấm Xác nhận đặt lịch lại ngay.';

  // History
  static const String historyTitle = 'Lịch sử đặt lịch';
  static const String historyPullHint = 'Kéo xuống để cập nhật danh sách lịch hẹn';
  static const String historyEmptyTitle = 'Bạn chưa có lịch hẹn nào';
  static const String historyEmptyBody =
      'Hãy chọn dịch vụ và thợ yêu thích để đặt lịch đầu tiên của bạn.';
  static const String historyError =
      'Không tải được lịch sử đặt lịch do mất kết nối máy chủ. Hãy kiểm tra cáp USB rồi bấm Thử lại.';
  static const String historyDetailTitle = 'Chi tiết lịch hẹn';
  static const String historySnapshotNote =
      'Giá và thời lượng được chốt bất biến tại thời điểm đặt lịch.';

  // System screen
  static const String systemTitle = 'Kiểm tra hệ thống & Trình diễn';
  static const String systemFourLightsHeading = 'Trạng thái 4 thành phần';
  static const String systemRecheckBtn = 'Kiểm tra lại';
  static const String systemRecheckingBtn = 'Đang kiểm tra 4 thành phần...';
  static const String systemApiUrlHeading = 'Địa chỉ máy chủ cục bộ';
  static const String systemDemoHeading = 'Chế độ trình diễn';
  static const String systemDemoSwitchTitle = 'Hiện thông số AI & tiện ích trình diễn';
  static const String systemDemoSwitchSub =
      'Hiện lớp thông số FPS/ms ở màn Camera AI và Thử màu, đồng thời mở khóa nút Khôi phục dữ liệu mẫu.';
  static const String systemPinDialogTitle = 'Xác thực Chế độ trình diễn';
  static const String systemPinDialogBody =
      'Nhập mã PIN trình diễn cục bộ để bật chế độ trình diễn và mở khóa nút khôi phục dữ liệu mẫu.';
  static const String systemPinInvalid =
      'Mã PIN chưa đúng hoặc bạn không có quyền thực hiện thao tác này. Vui lòng thử lại.';
  static const String systemResetBtn = 'Khôi phục dữ liệu mẫu';
  static const String systemResetStep1Title = 'Khôi phục dữ liệu mẫu?';
  static const String systemResetStep1Body =
      'Thao tác này sẽ xóa toàn bộ tài khoản và lịch hẹn vừa tạo thử, đưa hệ thống về bộ dữ liệu mẫu ban đầu.';
  static const String systemResetStep1Continue = 'Tiếp tục';
  static const String systemResetStep2Title = 'Xác nhận khôi phục lần cuối';
  static const String systemResetStep2Body =
      'Bạn chắc chắn muốn khôi phục dữ liệu mẫu ngay bây giờ? Dữ liệu tạo thử sẽ không thể hoàn tác.';
  static const String systemResetStep2Confirm = 'Xác nhận khôi phục';
  static const String systemResetSuccess = 'Đã khôi phục sạch dữ liệu mẫu ban đầu.';
  static const String systemAccountHeading = 'Tài khoản đang đăng nhập';
  static const String systemLogoutBtn = 'Đăng xuất';
  static const String systemLogoutTitle = 'Đăng xuất khỏi tài khoản?';
  static const String systemLogoutBody =
      'Bạn có chắc muốn đăng xuất khỏi tài khoản trên thiết bị này không?';
}
