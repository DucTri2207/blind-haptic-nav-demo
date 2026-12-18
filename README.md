# Haptic Blind Nav Demo — Ứng Dụng Cảnh Báo Vật Cản & Dẫn Đường Xúc Giác (Camera AI + Cảm Biến Rung)

Ứng dụng di động Flutter (`blind_haptic_nav_demo`) minh họa giải pháp **dẫn đường và cảnh báo vật cản cho người khiếm thị**, kết hợp **Camera AI nhận diện vật thể ngoại tuyến** (Google ML Kit + TensorFlow Lite) với **phản hồi xúc giác (Haptic / Vibration)** và **cảm biến từ kế (Magnetometer)**.

---

## Thành phần nộp bài (Video Demo, Slide & Tài liệu hướng dẫn)

| Tài liệu | Định dạng | Đường dẫn |
| --- | --- | --- |
| **Video Demo ứng dụng** | YouTube | [Xem Video Demo trên YouTube](https://youtube.com/shorts/jQ8pQN0q-gQ) |
| **Tài liệu hướng dẫn cài đặt & sử dụng** | Markdown (xem trực tiếp) | [docs/HUONG_DAN_SU_DUNG.md](docs/HUONG_DAN_SU_DUNG.md) |
| **Slide: Cảm biến rung smartphone** (9 trang) | PDF (xem trực tiếp trên GitHub) | [docs/Slide_Cam_Bien_Rung_Smartphone.pdf](docs/Slide_Cam_Bien_Rung_Smartphone.pdf) |
| **Slide: Cảm biến rung smartphone** (bản chỉnh sửa) | PowerPoint (`.pptx`) | [docs/Slide_Cam_Bien_Rung_Smartphone.pptx](docs/Slide_Cam_Bien_Rung_Smartphone.pptx) |
| **Slide gốc trên Canva** | Canva View Link | [Xem trên Canva]([https://www.canva.com/d/IAFtDYMH9f2JEva](https://www.canva.com/design/DAHdNc8h2-8/j7QI4rXjd7G0oAwbVeLHFw/edit)) |

---

## Tính năng chính

### Thanh giám sát sóng rung trực quan (`HapticWaveformHud`)
Hiển thị cố định ở đầu ứng dụng xuyên suốt 3 tab:
- Trạng thái phần cứng động cơ rung (`hasVibrator`, hỗ trợ điều khiển biên độ `Amplitude Control` / LRA hay chế độ tương thích ERM).
- Biểu đồ sóng nhịp rung thời gian thực, chu kỳ hoạt động (Duty Cycle) và lệnh API rung gần nhất.
- Tùy chọn bật/tắt **ERM Fallback** (giả lập máy không hỗ trợ chỉnh biên độ) và **Audio Cue** (âm thanh phụ trợ khi thuyết trình).

### Tab 1: Camera Vật Cản (`Camera Vật Cản`)
- Sử dụng luồng **Camera thời gian thực** (`camera`) kết hợp **Google ML Kit Object Detection** (`google_mlkit_object_detection`) và mô hình TFLite ngoại tuyến tích hợp sẵn (`assets/ml/object_labeler.tflite`).
- Nhận diện vật cản phía trước, ước lượng mức độ gần/nguy hiểm theo kích thước vùng khung hình và vị trí (trái / giữa / phải).
- Tự động phát nhịp **radar xúc giác** (tần suất và cường độ rung tăng dần khi vật cản càng gần).
- Hỗ trợ chế độ mô phỏng để kiểm thử và trình diễn thuận tiện khi không hướng camera vào vật cản thật.

### Tab 2: Dẫn Đường & SOS (`Dẫn Đường & SOS`)
Giao diện thẻ bấm lớn, độ tương phản cao cho từng lệnh mã nhịp xúc giác:
- **Rẽ Trái**: 2 nhịp ngắn (cường độ 210).
- **Rẽ Phải**: 3 nhịp ngắn (cường độ 210).
- **Đi Thẳng / Đã Đến Nơi / Cảnh báo che ống kính**: Các mẫu nhịp phân biệt rõ ràng.
- **Tín hiệu khẩn cấp SOS Mã Morse** (`· · · — — — · · ·`): Phát chuỗi rung chuẩn Morse kèm hiệu ứng đồng bộ từng ký hiệu trên màn hình.

### Tab 3: La Bàn Xúc Giác 360° (`La Bàn 360°`)
- Đọc hướng di chuyển trực tiếp từ cảm biến **Từ kế (`sensors_plus` — Magnetometer)** trên điện thoại, hoặc chuyển sang **xoay cảm ứng bằng tay** trên màn hình để demo trên máy ảo / thiết bị không có từ kế.
- Tính góc lệch ngắn nhất trong khoảng `[-180°, +180°]` giữa hướng hiện tại và hướng đích, phát tín hiệu rung giúp người dùng xoay đúng về hướng mục tiêu.

---

## Hướng dẫn cài đặt & sử dụng

### Yêu cầu môi trường
- **Flutter SDK** (Dart SDK `^3.14.0` theo `pubspec.yaml`).
- **Thiết bị Android thật** (khuyến nghị mạnh mẽ để cảm nhận trực tiếp động cơ rung LRA/ERM, Camera AI thời gian thực và cảm biến từ kế).
- Nếu chạy trên Emulator/Web: ứng dụng vẫn chạy đầy đủ giao diện, sóng rung trực quan `HapticWaveformHud`, chế độ mô phỏng vật cản và xoay la bàn bằng cảm ứng.

### Các bước chạy dự án

1. **Clone repository**
   ```bash
   git clone https://github.com/DucTri2207/blind-haptic-nav-demo.git
   cd blind-haptic-nav-demo
   ```

2. **Cài đặt thư viện**
   ```bash
   flutter pub get
   ```

3. **Kiểm tra thiết bị đã kết nối**
   ```bash
   flutter devices
   ```

4. **Chạy ứng dụng**
   ```bash
   flutter run
   ```

5. **Chạy kiểm thử tự động (Unit & Widget tests)**
   ```bash
   flutter test
   ```

### Quyền ứng dụng (Android)
Đã khai báo sẵn trong `android/app/src/main/AndroidManifest.xml`:
- `android.permission.VIBRATE`: Điều khiển mô-tơ rung và biên độ xung xúc giác.
- `android.permission.CAMERA`: Truy cập camera sau cho chức năng nhận diện vật cản AI thời gian thực.

---

## Cấu trúc thư mục

```text
.
├── docs/
│   ├── HUONG_DAN_SU_DUNG.md                   # Tài liệu hướng dẫn cài đặt & sử dụng
│   ├── Slide_Cam_Bien_Rung_Smartphone.pdf     # Slide thuyết trình (PDF)
│   └── Slide_Cam_Bien_Rung_Smartphone.pptx    # Slide thuyết trình (PowerPoint)
├── assets/
│   └── ml/
│       └── object_labeler.tflite              # Mô hình TFLite nhận diện vật thể ngoại tuyến
├── lib/
│   ├── main.dart                              # Điểm vào ứng dụng & 3 tab điều hướng
│   ├── models/
│   │   └── obstacle_reading.dart              # Mô hình dữ liệu vật cản & mức độ nguy hiểm
│   ├── screens/
│   │   ├── camera_obstacle_tab.dart           # Tab 1: Camera AI nhận diện vật cản
│   │   ├── navigation_sos_tab.dart            # Tab 2: Lệnh dẫn đường xúc giác & SOS Morse
│   │   └── haptic_compass_tab.dart            # Tab 3: La bàn xúc giác 360° (Magnetometer)
│   ├── services/
│   │   ├── haptic_nav_service.dart            # Động cơ sinh sóng rung & mẫu nhịp xúc giác
│   │   └── obstacle_detector_service.dart     # Dịch vụ suy luận ML Kit Object Detection
│   └── widgets/
│       └── haptic_waveform_hud.dart           # HUD hiển thị sóng rung trực quan
├── test/
│   ├── obstacle_and_haptic_test.dart          # Unit test logic vật cản & mẫu nhịp rung
│   └── widget_test.dart                       # Widget test giao diện chính
├── android/                                   # Cấu hình Android
├── web/                                       # Cấu hình Web
└── pubspec.yaml                               # Khai báo dependencies & tài nguyên
```

---

## Công nghệ sử dụng

- **Flutter & Material 3**
- **`vibration`** — Điều khiển mô-tơ rung, mẫu nhịp (`pattern`) và cường độ biên độ (`intensities`)
- **`camera`** — Luồng hình ảnh camera thời gian thực
- **`google_mlkit_object_detection`** + **TensorFlow Lite (`object_labeler.tflite`)** — Nhận diện vật cản ngay trên thiết bị (on-device)
- **`sensors_plus`** — Đọc cảm biến từ kế (`Magnetometer`) cho La bàn 360°
