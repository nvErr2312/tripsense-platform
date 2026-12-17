# Hướng dẫn bật push notification (Android + iOS)

Code đã viết xong. Phần còn lại là cấu hình và key. Khi chưa có key, app vẫn chạy bình thường: banner trong app và màn thông báo hoạt động, chỉ không có push lúc app ở nền hoặc đã tắt.

| Muốn có | Cần làm |
| --- | --- |
| Banner trong app, màn thông báo | Bước 0 |
| Push trên Android | Bước 0, 1, 2, 3 |
| Push trên iPhone | Bước 0, 1, 2, 4 |

Không commit file nào trong các bước dưới đây: `google-services.json`, `GoogleService-Info.plist`, file service account `.json`, key `.p8`.

## Bước 0. Deploy backend

1. Deploy lại 3 service: `social-service`, `trip-service`, `api-gateway`. Flyway tự tạo bảng mới khi service khởi động.
2. Kiểm tra `social-service` và `trip-service` có **cùng một giá trị** `COMMUNITY_IMPORT_INTERNAL_KEY`, dài từ 32 ký tự trở lên. `trip-service` dùng key này để gửi thông báo chuyến đi và đặt chỗ sang `social-service`. Thiếu key thì thông báo chuyến đi nằm chờ trong bảng `trip_notification_outbox`, không lỗi gì khác.

Deploy backend trước, phát hành app sau.

## Bước 1. Tạo app trong Firebase

Vào <https://console.firebase.google.com>, mở project TripSense (dùng luôn project của web push nếu đã có), chọn **Add app**:

| App | Định danh, nhập chính xác | File tải về |
| --- | --- | --- |
| Android bản thật | `com.tripsense.app` | `google-services.json` |
| Android bản dev | `com.tripsense.app.dev` | cùng file trên, tải lại sau khi thêm app này |
| iOS | `com.tripsense.travel` | `GoogleService-Info.plist` |

`google-services.json` phải chứa **cả hai** package Android. Thiếu `.dev` thì build flavor dev sẽ báo `No matching client found for package name`. Tải file sau khi đã thêm cả hai app.

## Bước 2. Đưa service account cho backend

1. Firebase Console > bánh răng **Project settings** > tab **Service accounts** > **Generate new private key**. Nhận được một file `.json`.
2. Đưa vào `social-service` bằng **một trong hai** biến:

```bash
# Cách A: nội dung file, gộp thành một dòng
FIREBASE_CREDENTIALS_JSON='{"type":"service_account", ... }'

# Cách B: đường dẫn tới file trong container
FIREBASE_CREDENTIALS_PATH=/run/secrets/firebase.json
```

Trên VPS, thêm vào file env mà `deploy/docker-compose.prod.yml` đang đọc (hai biến này đã được khai báo sẵn trong compose), rồi khởi động lại `social-service`.

3. Kiểm tra log của `social-service`, phải thấy dòng:

```text
[FCM] FirebaseApp initialized successfully
```

Nếu thấy `No Firebase credentials configured` thì biến chưa vào tới container.

Service account phải thuộc **cùng project Firebase** với hai file ở bước 1.

## Bước 3. Android

**Build trên máy:** đặt file vào đúng chỗ rồi build.

```text
apps/mobile/tripsense/android/app/google-services.json
```

```powershell
flutter build apk --debug --flavor dev
```

**Build trên Codemagic:** đặt biến `GOOGLE_SERVICES_JSON` trong group `tripsense_mobile`, giá trị là base64 của file. Lấy base64 trên Windows:

```powershell
[Convert]::ToBase64String([IO.File]::ReadAllBytes("google-services.json")) | Set-Clipboard
```

Không cần sửa code. Gradle tự bật plugin Firebase khi thấy file.

## Bước 4. iPhone

Cần tài khoản Apple Developer trả phí và **iPhone thật** để thử.

1. <https://developer.apple.com/account> > **Certificates, Identifiers & Profiles** > **Identifiers** > `com.tripsense.travel` > tick **Push Notifications** > **Save**.
2. Cũng trang đó > **Keys** > dấu **+** > tick **Apple Push Notifications service (APNs)**, môi trường chọn cả Sandbox và Production > tải file `.p8` (chỉ tải được một lần). Ghi lại **Key ID** và **Team ID**.
3. Firebase Console > **Project settings** > tab **Cloud Messaging** > app iOS > **APNs Authentication Key** > **Upload**: chọn file `.p8`, nhập Key ID và Team ID.
4. Vì vừa thêm capability, provisioning profile App Store cũ không còn dùng được. Vào **Profiles**, xoá profile App Store của `com.tripsense.travel`. Bước `fetch-signing-files --create` trong `codemagic.yaml` sẽ tạo profile mới ở lần build sau.
5. Codemagic, group `tripsense_mobile`, thêm 2 biến:
   - `GOOGLE_SERVICE_INFO_PLIST` = base64 của `GoogleService-Info.plist`
   - `ENABLE_IOS_PUSH` = `true`
6. Chạy workflow **iOS release**, cài bản mới từ TestFlight.

Chỉ đặt `ENABLE_IOS_PUSH=true` **sau khi** làm xong mục 1 và 4. Đặt trước thì build lỗi ký. Chưa đặt thì build iOS chạy như cũ.

## Bước 5. Thử

Cần 2 tài khoản, A trên web hoặc máy khác, B trên điện thoại thật.

1. Cài app, đăng nhập B, bấm **Cho phép** khi được hỏi quyền thông báo.
2. Kiểm tra token đã lên server:

```sql
SELECT device_type, locale, last_seen_at FROM chat_fcm_tokens WHERE device_type IN ('IOS','ANDROID');
```

3. Chạy lần lượt:

| Làm | Kết quả đúng |
| --- | --- |
| B để app mở, A nhắn cho B | Banner trượt xuống trong app, bấm vào mở đúng cuộc chat |
| B đang ở chính cuộc chat đó, A nhắn | Không có banner |
| B bấm Home, A nhắn | Push hệ thống, bấm vào mở cuộc chat |
| B vuốt tắt app, A bình luận bài của B | Push, bấm vào mở bài viết |
| A mời B vào chuyến đi | Push hoặc banner, lời mời nằm trong màn Thông báo |
| B vào Cài đặt > Thông báo, tắt Cộng đồng, A like bài | Không banner, không push, vẫn có dòng trong màn Thông báo |
| B đăng xuất, A nhắn | Không nhận push |

## Gặp lỗi

| Hiện tượng | Nguyên nhân thường gặp |
| --- | --- |
| Không có dòng nào trong `chat_fcm_tokens` | App build thiếu file Firebase, hoặc đã bấm Từ chối quyền (bật lại trong Cài đặt của máy) |
| Có token, không có push | `social-service` chưa có service account, hoặc service account khác project |
| Android có push, iPhone không | Chưa upload `.p8` lên Firebase, hoặc build khi chưa có `ENABLE_IOS_PUSH=true` |
| Build iOS lỗi `provisioning profile doesn't include the aps-environment entitlement` | Chưa xoá profile cũ (bước 4.4) |
| Chat có thông báo, chuyến đi không có | `COMMUNITY_IMPORT_INTERNAL_KEY` hai service khác nhau hoặc ngắn hơn 32 ký tự |
| Người mới đăng ký chưa từng mở bản app mới không nhận banner lời mời | Lời mời gửi theo email, server chỉ biết email sau lần đầu người đó mở app bản mới. Lời mời vẫn hiện trong màn Thông báo |
| Like liên tục mà chỉ có một push | Đúng thiết kế: cùng một bài chỉ push lại sau 10 phút, và một người like lại không tính |
