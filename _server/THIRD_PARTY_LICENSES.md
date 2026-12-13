# DANH MỤC GIẤY PHÉP BÊN THỨ BA (`THIRD_PARTY_LICENSES.md` — `YC-035`)

Tài liệu ghi nhận giấy phép các thư viện, runtime và mô hình AI mã nguồn mở miễn phí (`0 VNĐ`) được sử dụng trong `SOURCE_CODE/`.

## 1. Backend API (`ASP.NET Core 10` — `SOURCE_CODE/backend_api/`)

| Thành phần / NuGet | Phiên bản | Giấy phép | Nguồn |
|---|---|---|---|
| .NET 10 / ASP.NET Core 10 | `10.0.404` | MIT | https://dotnet.microsoft.com/ |
| `Microsoft.Data.SqlClient` | `8.0.0` | MIT | https://www.nuget.org/packages/Microsoft.Data.SqlClient |
| `BCrypt.Net-Next` | `4.2.0` | MIT | https://www.nuget.org/packages/BCrypt.Net-Next |
| `System.IdentityModel.Tokens.Jwt` | `8.25.0` | MIT | https://www.nuget.org/packages/System.IdentityModel.Tokens.Jwt |
| `Microsoft.AspNetCore.Authentication.JwtBearer` | `10.0.15` | MIT | https://www.nuget.org/packages/Microsoft.AspNetCore.Authentication.JwtBearer |
| `Microsoft.AspNetCore.OpenApi` | `10.0.15` | MIT | https://www.nuget.org/packages/Microsoft.AspNetCore.OpenApi |

## 2. Mobile App (`Flutter` — `SOURCE_CODE/mobile_app/`)

| Package (`pub.dev`) | Ràng buộc `pubspec.yaml` | Giấy phép | Nguồn |
|---|---|---|---|
| Flutter SDK & Dart | `3.50.2` / `3.14.2` | BSD-3-Clause | https://flutter.dev |
| `flutter_riverpod` | `^3.5.0` | MIT | https://pub.dev/packages/flutter_riverpod |
| `dio` | `^5.11.1` | MIT | https://pub.dev/packages/dio |
| `flutter_secure_storage` | `^11.2.0` | BSD-3-Clause | https://pub.dev/packages/flutter_secure_storage |
| `shared_preferences` | `^2.5.6` | BSD-3-Clause | https://pub.dev/packages/shared_preferences |
| `permission_handler` | `^13.1.0` | MIT | https://pub.dev/packages/permission_handler |
| `intl` | `^0.20.3` | BSD-3-Clause | https://pub.dev/packages/intl |
| `camera` | `^0.12.2` | BSD-3-Clause | https://pub.dev/packages/camera |
| `image_picker` | `^1.2.4` | Apache-2.0 | https://pub.dev/packages/image_picker |
| `image` | `^4.13.0` | MIT | https://pub.dev/packages/image |
| `tflite_flutter` | `^0.12.1` | Apache-2.0 | https://pub.dev/packages/tflite_flutter |

## 3. Mô hình AI (`SOURCE_CODE/mobile_app/assets/models/`)

| Tệp | Nguồn tải | Giấy phép | Lưu ý sử dụng |
|---|---|---|---|
| `hair_segmenter.tflite` (`781,618 bytes`) | `litert-community/MediaPipe-ImageSegmenter-Hair` (Hugging Face) | **Apache-2.0** | Tự do dùng cho cả đồ án học tập và thương mại hóa khi giữ ghi nhận bản quyền. |
| `yolo_hairstyle_fp16.tflite` (`3,408,272 bytes`) | `krzysztof-witkowski/yolov8-demo-models` (`tflite/yolov8n.tflite` — Ultralytics YOLOv8n COCO-80 placeholder) | **AGPL-3.0** *(theo Ultralytics YOLOv8)* | Hợp lệ miễn phí cho đồ án học tập/nghiên cứu cục bộ; nếu thương mại hóa đóng nguồn cần Enterprise License của Ultralytics hoặc thay bằng kiến trúc Apache-2.0/MIT. Hiện là file placeholder kỹ thuật chờ fine-tune 9 lớp kiểu tóc VN ở PoC-2. |
