# Cấu hình đăng nhập Google và Apple cho app mobile (production)

Tài liệu gửi người giữ Google Cloud, VPS, Codemagic và tài khoản Apple Developer. Code đã xong (xem `docs/features/mobile-social-login.md`); còn các cấu hình dưới đây. **Không gửi mật khẩu hay khóa riêng vào chat**, chỉ gửi các ID công khai ghi trong mục "Gửi lại".

Thông tin cố định:

| Mục | Giá trị |
|---|---|
| Android package (prod) | `com.tripsense.app` |
| iOS bundle ID | `com.tripsense.travel` |
| Google project | project chứa client web `307438795460-goi2m1lbak8db8v7vv2vuqfqpn131u1l.apps.googleusercontent.com` (số project `307438795460`) |
| API production | `https://tripsense.duckdns.org` |

---

## A. Google Cloud Console (người có quyền vào project)

### A1. Màn hình đồng ý OAuth
APIs & Services → OAuth consent screen. Nếu đang ở **Testing**, chỉ email trong Test users mới đăng nhập được. Muốn mọi người dùng thì bấm **Publish app** (email/profile là scope cơ bản, thường không cần duyệt).

### A2. Client Android (bắt buộc, mỗi chữ ký một client)
Credentials → Create credentials → OAuth client ID → **Android**.

| Client | Package name | SHA-1 |
|---|---|---|
| Debug (máy dev) | `com.tripsense.app` | `EB:2F:B5:22:E2:5D:20:68:2B:BC:71:6C:46:69:8F:9D:EE:E7:06:6B` |
| Release (Codemagic) | `com.tripsense.app` | SHA-1 của keystore `tripsense_release_keystore` (lấy bằng lệnh bên dưới) |
| Google Play (nếu dùng Play App Signing) | `com.tripsense.app` | SHA-1 "App signing key certificate" trong Play Console → App integrity |

Lấy SHA-1 của keystore release:
```
keytool -list -v -keystore <file.jks> -alias <alias>
```
Tạo xong chờ vài phút. Không cần build lại app.

### A3. Client iOS
Create OAuth client ID → **iOS**, Bundle ID `com.tripsense.travel`. Ghi lại **Client ID** và **iOS URL scheme** (dạng `com.googleusercontent.apps.<số>-<chuỗi>`).

### A4. Không cần làm
Client web đã có. Không tạo client mới thay nó: backend và app dùng chính client web này làm audience.

---

## B. VPS (backend production)

Deploy `user-service` bản mới (có `POST /api/auth/apple` và Google nhiều audience), rồi đặt biến môi trường cho container `user-service` (file `.env` của stack `deploy/docker-compose.prod.yml`):

```
GOOGLE_CLIENT_ID=307438795460-goi2m1lbak8db8v7vv2vuqfqpn131u1l.apps.googleusercontent.com
APPLE_CLIENT_IDS=com.tripsense.travel
# Không bắt buộc: chỉ khi có client Google khác cần làm audience, ngăn cách bằng dấu phẩy
GOOGLE_EXTRA_CLIENT_IDS=
```

Sau đó khởi động lại `user-service` và kiểm tra:
- Log khởi động có dòng `GoogleTokenVerifier initialized` (không có cảnh báo `GOOGLE_CLIENT_ID is not configured`).
- `POST https://tripsense.duckdns.org/api/auth/apple` với body `{}` trả **400**. Trả 404 hoặc 500 nghĩa là chưa chạy bản mới (đo ngày 2026-12-13: đang trả 500).

---

## C. Codemagic (build Android và iOS production)

Trong Codemagic → app → Environment variables → group `tripsense_mobile`, thêm:

| Biến | Giá trị | Secure |
|---|---|---|
| `GOOGLE_SERVER_CLIENT_ID` | `307438795460-goi2m1lbak8db8v7vv2vuqfqpn131u1l.apps.googleusercontent.com` | Không cần (ID công khai) |

`codemagic.yaml` đã truyền biến này vào các lệnh build. Thiếu biến thì bản build **không hiện nút Google**.

---

## D. Apple (người giữ tài khoản Apple Developer trả phí)

1. developer.apple.com → Certificates, Identifiers & Profiles → Identifiers → App ID `com.tripsense.travel` → bật capability **Sign in with Apple** → Save.
2. Nếu dùng profile tự quản: tạo lại provisioning profile App Store sau khi bật capability. Nếu dùng Codemagic `app-store-connect fetch-signing-files` (như trong `codemagic.yaml`) thì profile được lấy lại tự động ở lần build sau.
3. Không cần Services ID, khóa `.p8` hay client secret: backend chỉ kiểm tra token bằng khóa công khai của Apple.

Điều kiện khác: tài khoản Developer đang còn hạn, App Store Connect integration `tripsense_app_store_connect` trong Codemagic còn hoạt động.

---

## E. Phần code còn lại (người phát triển app làm sau khi nhận A3)

Gửi cho người phát triển: **iOS Client ID** và **iOS URL scheme** từ mục A3. Họ sẽ thêm vào `ios/Runner/Info.plist` các khóa `GIDClientID` và URL scheme đảo ngược. Không có hai giá trị này thì nút Google trên iOS không mở được.

---

## Gửi lại

- [ ] SHA-1 đã đăng ký cho client Android release (và Play App Signing nếu có)
- [ ] iOS Client ID và iOS URL scheme
- [ ] Xác nhận đã đặt `APPLE_CLIENT_IDS` và deploy `user-service` (kèm kết quả kiểm tra 400 ở mục B)
- [ ] Xác nhận App ID đã bật Sign in with Apple
- [ ] Xác nhận màn hình đồng ý OAuth đã Publish hoặc đã thêm Test users

## Cách thử sau khi xong

1. Android: cài bản release, bấm "Tiếp tục với Google", chọn tài khoản, vào được Khám phá.
2. iOS (TestFlight): thử cả Google và Apple; với Apple thử cả "Ẩn email của tôi".
3. Email đã đăng ký bằng mật khẩu rồi đăng nhập bằng Google/Apple cùng email: app báo tài khoản đã tồn tại (đúng thiết kế, không tạo trùng).
