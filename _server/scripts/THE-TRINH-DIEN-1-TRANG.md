# THẺ TRÌNH DIỄN 1 TRANG — NHÓM 8 HAIR STUDIO (DEMO 5 PHÚT)

> **Khởi chạy 1 chạm:** Bấm đúp `SOURCE_CODE\MO-DAT-LICH-CAT-TOC.bat`  
> **Làm sạch dữ liệu trước khi vào phòng chấm (3 giây):** Bấm đúp `SOURCE_CODE\scripts\reset-demo-db.bat` → bấm `Y`

---

## 1. THÔNG TIN CẦN NHỚ NGAY

| Mục | Giá trị |
|---|---|
| **Tài khoản chính (Demo)** | `0912345678` / `Salon@2026` (Nguyễn Hoàng Nam) |
| **Tài khoản phụ (Test chống trùng)** | `0901000002` / `Salon@2026` (Trần Thị Bình) |
| **API Health Check** | `http://127.0.0.1:5000/api/v1/health` → trả `200 OK` (`overallStatus: "healthy"`) |
| **Khung giờ đặt lịch CHÍNH** | **Ngày mai · 10:30** · Thợ **Nguyễn Minh Tuấn** · *Cắt gội tạo kiểu* (120.000đ / 45 phút) |
| **Khung giờ đặt lịch DỰ PHÒNG** | **Ngày mai · 14:00** hoặc **15:30** · Thợ **Lê Hoàng Nam** · *Cắt Fade / Undercut chuẩn* (100.000đ / 30 phút) |

*(Lưu ý: Dữ liệu seed đã có sẵn `BK-SEED-0001` ngày mai lúc 09:00 với thợ Nguyễn Minh Tuấn — cố tình để thầy thấy slot 09:00 đã bị khóa/chiếm chỗ!)*

---

## 2. KỊCH BẢN 6 BƯỚC DEMO TRONG 5 PHÚT

1. **0:00 – 0:30 · Khởi chạy & Kiểm tra kết nối:** Mở app trên điện thoại thật (cắm USB, không phụ thuộc Wi-Fi trường nhờ `adb reverse tcp:5000 tcp:5000`). Chỉ nhanh cửa sổ API + SQL Server Express đang xanh `200 OK`.
2. **0:30 – 1:15 · Đăng nhập & Bảo mật:** Đăng nhập `0912345678` / `Salon@2026`. Nhấn mạnh mật khẩu băm SHA-256 + BCrypt (WorkFactor 11), phiên quản lý tối đa 3 thiết bị trong `dbo.UserSessions`.
3. **1:15 – 2:15 · Khám phá Dịch vụ & Thợ:** Lướt 10 dịch vụ tiếng Việt (lọc Nam / Nữ / Chung, giá + thời lượng rõ ràng) và 5 thợ cắt tóc. Chọn **Cắt gội tạo kiểu (120.000đ / 45p)**.
4. **2:15 – 3:15 · Đặt lịch chống trùng khung giờ:** Chọn ngày mai + thợ **Nguyễn Minh Tuấn** → chỉ ra **09:00 đã bị chặn** (vì `BK-SEED-0001` 45p + 10p đệm) → chọn khung giờ chính **10:30** → xác nhận đặt lịch thành công, sinh mã `BK-...` tự động từ `dbo.SeqBookingCode`.
5. **3:15 – 4:00 · Lịch sử đặt lịch & đối chiếu SQL Server:** Mở tab **Lịch sử** → thấy ngay mã lịch `BK-...` vừa đặt nằm trên cùng (cùng 5 lịch mẫu đủ trạng thái Đã đặt / Hoàn thành / Đã hủy), bấm **Sao chép mã lịch** và chỉ cho thầy thấy bản ghi thật trong bảng `dbo.Bookings` trên SQL Server (giữ cứng giá lúc đặt).
6. **4:00 – 5:00 · Hai công cụ AI on-device & Kiểm tra 4 đèn Hệ thống:**
   - Mở **Thử màu nhuộm TFLite (`hair_segmenter.tflite`)** → chọn ảnh mẫu / ảnh thư viện → thử chuyển đổi giữa 10 màu nhuộm, kéo thanh **Trước / Sau**, chỉnh thanh cường độ (`Về 75%`) — chỉ rõ dòng khuyến cáo *"Màu mô phỏng, thợ sẽ tư vấn khi xem tóc"* và 0 byte ảnh gửi lên server.
   - Mở **Camera YOLO (`yolo_hairstyle_fp16.tflite`)** → xem nhận diện trực tiếp bằng camera (hoặc chế độ ảnh mẫu trên Emulator) và mở tab **Hệ thống** chỉ **4/4 đèn XANH** (`API`, `SQL Server`, `YOLO`, `TFLite`).

---

## 3. PHƯƠNG ÁN DỰ PHÒNG NHANH KHI CẮM USB GẶP TRỤC TRẶC

- **Nếu `adb devices` báo `unauthorized`:** Mở khóa màn hình điện thoại → bấm **Cho phép (Allow)** trên hộp thoại *Gỡ lỗi USB* → chạy lại `MO-DAT-LICH-CAT-TOC.bat`.
- **Nếu cáp USB lỏng / không nhận máy → Chuyển sang Android Emulator `SchoolLA_API36` trong 30 giây:**
  1. Mở PowerShell/CMD gõ: `emulator -avd SchoolLA_API36`
  2. Chờ máy ảo lên màn hình chính, sau đó bấm đúp lại `MO-DAT-LICH-CAT-TOC.bat` (script tự nhận Emulator và truyền `--dart-define=API_BASE_URL=http://10.0.2.2:5000`).
  3. Hoặc chạy tay:
     ```bat
     cd /d "d:\VĂN PHÒNG AI\du-an\dat-lich-cat-toc\SOURCE_CODE\mobile_app"
     flutter run --dart-define=API_BASE_URL=http://10.0.2.2:5000
     ```

---

## 4. GỢI Ý TRẢ LỜI NHANH CÂU HỎI CỦA THẦY

- **Tại sao dùng Flutter + Riverpod?**
  - Một codebase Dart chạy mượt 60fps trên Android thật; `flutter_riverpod` tách bạch state và UI, dễ test; gọi REST API qua `dio` và lưu token an toàn bằng `flutter_secure_storage`.
- **SQL Server chống đặt trùng giờ đồng thời (race condition) như thế nào?**
  - Toàn bộ nghiệp vụ đặt lịch nằm trong **Stored Procedure** có transaction + khóa phạm vi (`UPDLOCK`/`HOLDLOCK`) trên bảng `dbo.Bookings` (có Filtered Index `IX_Bookings_Barber_Date_Active`), tính cả thời lượng dịch vụ + **10 phút đệm (`BufferMinutes`)** lưu vào `BlockedUntilUtc`, và hỗ trợ `IdempotencyKey` chống bấm đúp.
- **Tại sao không upload ảnh khách hàng lên Backend API?**
  - Thiết kế **Privacy-by-Design**: Kestrel API giới hạn `MaxRequestBodySize = 64 KB` (chỉ nhận JSON thuần). Ảnh khuôn mặt/mái tóc được xử lý hoàn toàn **on-device** bằng `tflite_flutter`, giảm tải server và không lưu ảnh nhạy cảm của khách.
- **Mô hình YOLO / TFLite trong app hoạt động thế nào?**
  - App đóng gói 2 file `.tflite` trong `assets/models/`: `yolo_hairstyle_fp16.tflite` (YOLOv8n TFLite input `512×512` chạy qua `tflite_flutter` + ánh xạ nhãn tiếng Việt `yolo_labels_vi.json`, ngưỡng tin cậy `0.55`) và `hair_segmenter.tflite` tách vùng tóc.
  - *(Trả lời trung thực nếu thầy hỏi sâu về độ chính xác tập dữ liệu)*: Pipeline suy luận TFLite trên thiết bị và bản đồ 9 lớp kiểu tóc Việt Nam đã hoàn chỉnh; trọng số hiện tại dùng bản pretrained YOLOv8n (`PRETRAINED_COCO_PLACEHOLDER`) làm mốc kỹ thuật C1, sẵn sàng thay file `.tflite` fine-tune tập ảnh tóc Việt Nam mà không cần sửa code app.
