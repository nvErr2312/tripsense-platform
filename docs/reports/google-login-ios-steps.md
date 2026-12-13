# Đăng nhập Google trên iOS: các bước cần làm

Người làm: người có quyền vào Google Cloud project của TripSense (project số `307438795460`), sau đó người phát triển app thêm cấu hình vào code. iOS không build được trên Windows, nên bản thử là TestFlight qua Codemagic.

Thông tin cố định:
- Bundle ID: `com.tripsense.travel`
- URL production (API và web): `https://tripsense.duckdns.org`
- Client web (đã có, không tạo mới): `307438795460-goi2m1lbak8db8v7vv2vuqfqpn131u1l.apps.googleusercontent.com`

## Bước 1. Tạo client iOS (người giữ Google Cloud)
1. Vào https://console.cloud.google.com và chọn đúng project `307438795460`.
2. APIs & Services → Credentials → Create credentials → OAuth client ID.
3. Application type: **iOS**. Bundle ID: `com.tripsense.travel`.
4. Create. Ghi lại hai giá trị hiện ra:
   - **Client ID** (dạng `<số>-<chuỗi>.apps.googleusercontent.com`)
   - **iOS URL scheme** (dạng `com.googleusercontent.apps.<số>-<chuỗi>`)
5. Gửi hai giá trị này cho người phát triển app.

## Bước 2. Màn hình đồng ý OAuth
Giống Android: Testing thì thêm Test users, hoặc **Publish app**.

## Bước 3. Thêm cấu hình vào app (người phát triển)
Mở `apps/mobile/tripsense/ios/Runner/Info.plist` và thêm:
1. Khóa `GIDClientID` có giá trị là **Client ID** ở Bước 1.
2. Trong `CFBundleURLTypes`, thêm một mục có `CFBundleURLSchemes` chứa **iOS URL scheme** ở Bước 1 (giữ nguyên mục `tripsense` đang có).
Rồi commit và push.

## Bước 4. Codemagic
Group `tripsense_mobile` phải có `GOOGLE_SERVER_CLIENT_ID` = client web ở trên (không cần Secure). Thiếu thì bản build không hiện nút Google.

## Bước 5. Backend
Trên VPS, `user-service` có `GOOGLE_CLIENT_ID` = client web ở trên, rồi khởi động lại.
Kiểm tra: gọi POST `https://tripsense.duckdns.org/api/auth/google` với body rỗng phải trả 400 (không phải 404/502).

## Bước 6. Build và kiểm tra
1. Chạy workflow `ios-release` trên Codemagic, đẩy lên TestFlight.
2. Cài từ TestFlight, bấm "Tiếp tục với Google", chọn tài khoản, vào được màn Khám phá.
Lỗi thường gặp: hộp thoại không mở hoặc app thoát = thiếu `GIDClientID` hoặc URL scheme sai.

## Gửi lại cho người phát triển
- [ ] Client ID và iOS URL scheme (Bước 1)
- [ ] Xác nhận Bước 2, 4, 5 xong
