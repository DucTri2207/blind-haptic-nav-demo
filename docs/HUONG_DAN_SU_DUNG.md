# Tài Liệu Hướng Dẫn Cài Đặt & Sử Dụng — Haptic Blind Nav Demo

Ứng dụng Flutter minh họa hệ thống **cảnh báo vật cản và dẫn đường xúc giác cho người khiếm thị**, kết hợp **Camera AI ngoại tuyến** (`google_mlkit_object_detection` + TensorFlow Lite), **phản hồi xúc giác** (`vibration`) và **cảm biến từ kế** (`sensors_plus`).

- **Video demo trên YouTube:** [Xem Video Demo](https://youtube.com/shorts/jQ8pQN0q-gQ)
- **Slide thuyết trình:** [PDF](Slide_Cam_Bien_Rung_Smartphone.pdf) | [PowerPoint (.pptx)](Slide_Cam_Bien_Rung_Smartphone.pptx) | [Canva](https://www.canva.com/d/IAFtDYMH9f2JEva)

---

## 1. Yêu cầu môi trường & phần cứng

- **Flutter SDK** hỗ trợ Dart SDK `^3.14.0` (theo khai báo trong `pubspec.yaml`).
- **Android SDK** (`minSdk = 24`) hoặc trình duyệt Web để chạy thử giao diện.
- **Thiết bị Android thật (khuyến nghị):** Để trải nghiệm trực tiếp mô-tơ rung (LRA/ERM), Camera AI thời gian thực và cảm biến từ kế (`Magnetometer`).
- **Android Emulator / Web:** Vẫn sử dụng đầy đủ biểu đồ sóng rung trực quan (`HapticWaveformHud`), chế độ mô phỏng vật cản và xoay la bàn bằng cảm ứng.

---

## 2. Hướng dẫn cài đặt & khởi chạy

### Bước 1: Tải mã nguồn
```bash
git clone https://github.com/DucTri2207/blind-haptic-nav-demo.git
cd blind-haptic-nav-demo
```

### Bước 2: Cài đặt các thư viện phụ thuộc
```bash
flutter pub get
```

### Bước 3: Kiểm tra thiết bị đã kết nối
```bash
flutter devices
```

### Bước 4: Chạy ứng dụng
```bash
flutter run
```
*(Nếu chạy trên điện thoại Android thật, hãy bật **USB Debugging** trong Tùy chọn nhà phát triển và cấp quyền **Camera** khi ứng dụng hỏi lần đầu.)*

### Bước 5: Kiểm tra phân tích mã nguồn & chạy bộ test tự động
```bash
flutter analyze
flutter test
```
Kết quả chuẩn: `flutter analyze` báo **No issues found** và `flutter test` pass **8/8 bài kiểm thử** (gồm unit test logic vật cản/nhịp rung và widget test chuyển tab).

---

## 3. Quyền hệ thống trên Android

Các quyền cần thiết đã được khai báo sẵn trong `android/app/src/main/AndroidManifest.xml`:
- `android.permission.VIBRATE`: Điều khiển mô-tơ rung, mẫu nhịp (`pattern`) và biên độ lực (`intensities`).
- `android.permission.CAMERA`: Đọc luồng hình ảnh từ camera phục vụ nhận diện vật cản ngoại tuyến.

---

## 4. Hướng dẫn sử dụng ứng dụng

### 4.1. Thanh giám sát sóng rung cố định (`HapticWaveformHud`)
Luôn hiển thị ở phần trên cùng của cả 3 tab:
- **Nhãn trạng thái phần cứng:** Hiển thị máy có mô-tơ rung (`hasVibrator`) và có hỗ trợ điều khiển biên độ 1–255 (`Amplitude Control`) hay chạy chế độ tương thích ERM.
- **Nút bật/tắt `ERM ≥90ms`:** Giả lập thiết bị Android phổ thông không hỗ trợ chỉnh biên độ lực; ứng dụng tự chuyển sang độ rộng xung tối thiểu `≥ 90 ms` và tăng số nhịp dồn.
- **Nút bật/tắt `Âm bíp`:** Phát âm thanh phụ trợ đồng bộ với nhịp rung (hữu ích khi trình diễn trên máy ảo hoặc trên lớp).
- **Nút đỏ `NGẮT`:** Gọi `Vibration.cancel()` để dừng rung lập tức và đưa sóng về `0`.
- **Biểu đồ Oscilloscope & thông số:** Hiển thị cường độ (`Lực: 0–255`), chu kỳ hoạt động (`Chu kỳ: %` — giữ dưới ngưỡng chống tê tay) và lệnh API rung gần nhất.

---

### 4.2. Tab 1 — `Camera Vật Cản`
Tab này có 2 chế độ làm việc:

1. **Chế độ Camera AI trực tiếp:**
   - Hướng camera về phía trước; mô hình TFLite ngoại tuyến (`assets/ml/object_labeler.tflite`) nhận diện vật thể, khoanh khung màu theo mức nguy hiểm và chia khung hình thành **3 làn lối đi** (*Bên trái / Chính diện / Bên phải*).
   - Tự động phát nhịp rung radar theo khoảng cách ước lượng:
     | Khoảng cách | Mức cảnh báo | Phản hồi xúc giác |
     | --- | --- | --- |
     | `< 1.0 m` | Nguy hiểm sát gần | 3 xung dồn lực tối đa (`255`) |
     | `1.0 – 2.5 m` | Cảnh báo tầm trung | 2 xung vừa (`155`) |
     | `2.5 – 3.5 m` | Nhắc sớm từ xa | 1 xung nhẹ (`75`) |
     | `> 3.5 m` | Đường thông thoáng | Tự động gọi `Vibration.cancel()` ngắt rung |
   - **Phát hiện che ống kính:** Nếu dùng tay bịt kín camera, màn hình hiện cảnh báo đỏ **"ỐNG KÍNH CAMERA BỊ CHE!"** kèm nhịp rung gõ kép.
   - Góc trên phải có nút **Đổi Camera Trước / Sau** và nút **Tạm dừng / Quét tiếp**.

2. **Chế độ Mô phỏng (khi dùng Emulator hoặc kiểm thử nhanh):**
   - Kéo thanh trượt khoảng cách từ `0.3 m` đến `4.5 m`, hoặc bấm nhanh 4 nút kịch bản:
     - `0.6m • Nguy hiểm`
     - `1.6m • Cảnh báo`
     - `3.0m • Từ xa`
     - `4.2m • Thoáng (Ngắt)`
   - Chọn làn vật cản (`Bên trái` / `Chính diện` / `Bên phải`) và công tắc **Giả lập ngón tay che ống kính Camera** để quan sát sóng rung tương ứng trên HUD.

---

### 4.3. Tab 2 — `Dẫn Đường & SOS`
Giao diện nút thẻ lớn, độ tương phản cao giúp thử nghiệm từng mã nhịp xúc giác đặc trưng:

| Nút chức năng | Mã nhịp rung & cường độ | Ý nghĩa |
| --- | --- | --- |
| **Rẽ Trái** | 2 nhịp ngắn • Lực `210` | Báo rẽ sang trái |
| **Rẽ Phải** | 3 nhịp ngắn • Lực `210` | Báo rẽ sang phải |
| **Đi Thẳng** | 1 nhịp êm • Lực `120` | Xác nhận giữ nguyên hướng đi |
| **Đã Tới Đích** | Xung tăng dần `130 → 240` | Thông báo đã đến điểm đích |
| **Cảnh báo Tay che Ống kính Camera** | Nhịp gõ kép đứt quãng | Nhắc bỏ tay khỏi camera, phân biệt với vật cản |
| **PHÁT RUNG SOS MORSE (`... --- ...`)** | 3 ngắn (`100ms`) – 3 dài (`300ms`) – 3 ngắn (`100ms`) • Lực `255` | Phát tín hiệu khẩn cấp chuẩn Morse kèm 9 đèn hiển thị đồng bộ |

---

### 4.4. Tab 3 — `La Bàn 360°`
1. **Chọn hướng đích:** Bấm một trong các nút nhanh trong mục **"Đặt hướng đích dẫn đường"**: `Bắc (0°)`, `Đông (90°)`, `Nam (180°)`, `Tây (270°)`.
2. **Xoay hướng di chuyển:**
   - **Trên thiết bị thật:** Bật công tắc **"Dùng cảm biến Từ kế thật (sensors_plus)"** và xoay điện thoại theo các hướng.
   - **Trên Emulator / kiểm thử tay:** Kéo trực tiếp trên mặt la bàn 360° hoặc kéo thanh trượt góc `0° – 359°`.
3. **Quy tắc phản hồi góc lệch:**
   - **Lệch `≤ 10°` (`ĐÚNG HƯỚNG`):** Phát 1 nhịp xác nhận êm và giữ trạng thái đúng hướng.
   - **Lệch `10° – 30°` (`Vùng đệm`):** Không rung để tránh nhiễu khi tay hơi lắc.
   - **Lệch `> 30°` (`QUAY TRÁI` / `QUAY PHẢI`):** Phát nhịp rung chỉ hướng (2 nhịp ngắn quay trái, 3 nhịp ngắn quay phải) cho tới khi người dùng xoay về đúng hướng đích.

---

## 5. Xử lý sự cố thường gặp

- **Điện thoại thật không rung:** Kiểm tra cài đặt hệ thống Android xem có đang tắt rung/haptic feedback hoặc bật chế độ Tiết kiệm pin quá mức không; thử bật chip `ERM ≥90ms` trên thanh HUD nếu máy không hỗ trợ điều khiển biên độ.
- **Không mở được Camera trên Emulator:** Bấm nút **`Dùng Mô phỏng`** hiển thị trên màn hình Tab 1 để chuyển sang chế độ giả lập khoảng cách và tiếp tục kiểm thử toàn bộ tính năng rung.
- **Máy không có cảm biến từ kế:** Công tắc cảm biến ở Tab 3 sẽ tự chuyển về chế độ xoay cảm ứng trên màn hình.
