# Đăng nhập Google trên Android: các bước cần làm

Người làm: người có quyền vào Google Cloud project của TripSense (project số `307438795460`) và, cho bản release, người giữ keystore/Codemagic.

Thông tin cố định:
- Package name: `com.tripsense.app`
- URL production (API và web): `https://tripsense.duckdns.org`
- SHA-1 debug (máy dev): `EB:2F:B5:22:E2:5D:20:68:2B:BC:71:6C:46:69:8F:9D:EE:E7:06:6B`
- Client web (đã có, không tạo mới): `307438795460-goi2m1lbak8db8v7vv2vuqfqpn131u1l.apps.googleusercontent.com`

## Bước 1. Tạo client Android cho bản debug (để dev thử)
1. Vào https://console.cloud.google.com và chọn đúng project `307438795460`.
2. APIs & Services → Credentials → Create credentials → OAuth client ID.
3. Application type: **Android**.
4. Package name: `com.tripsense.app`. SHA-1: dán SHA-1 debug ở trên.
5. Create. Chờ vài phút.

## Bước 2. Màn hình đồng ý OAuth
1. APIs & Services → OAuth consent screen.
2. Nếu đang **Testing**: thêm email Google của người thử vào **Test users**.
3. Muốn mọi người dùng được: bấm **Publish app**.

## Bước 3. Lấy SHA-1 của bản release
Làm một trong hai, tùy cách phát hành:
- **Codemagic, cài APK trực tiếp:** lấy file keystore `tripsense_release_keystore` rồi chạy
  `keytool -list -v -keystore <file.jks> -alias <alias>` và copy dòng **SHA1**.
- **Google Play (Play App Signing):** Play Console → app → Setup → App integrity → App signing key certificate → copy **SHA-1**.

## Bước 4. Tạo client Android cho bản release
Lặp lại Bước 1 với package `com.tripsense.app` và SHA-1 lấy ở Bước 3. Mỗi SHA-1 một client riêng (debug, release, Play).

## Bước 5. Codemagic
Codemagic → app → Environment variables → group `tripsense_mobile` → thêm
`GOOGLE_SERVER_CLIENT_ID` = client web ở trên (không cần đánh dấu Secure).
Thiếu biến này thì bản build không hiện nút Google.

## Bước 6. Backend
Trên VPS, container `user-service` phải có `GOOGLE_CLIENT_ID` = client web ở trên, rồi khởi động lại.
Kiểm tra: mở `https://tripsense.duckdns.org/api/auth/google` bằng POST với body rỗng phải trả 400 (không phải 404/502).

## Bước 7. Kiểm tra
Cài bản build, bấm "Tiếp tục với Google", chọn tài khoản, vào được màn Khám phá.
Lỗi thường gặp: "developer error" hoặc không hiện hộp thoại = SHA-1/package sai hoặc chưa chờ đủ vài phút.

## Gửi lại cho người phát triển
- [ ] Xác nhận Bước 1 và Bước 4 xong (kèm SHA-1 release đã đăng ký)
- [ ] Xác nhận Bước 2, 5, 6 xong
