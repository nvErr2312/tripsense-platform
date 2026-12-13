# Audit UI mobile app TripSense (2026-12-10)

Phạm vi: `apps/mobile/tripsense`, nhánh `redesign-mobile-app` (`159287c0`).

**Cách làm:** chạy bản dev debug trên máy ảo Pixel 9 Pro, backend docker compose local, tài khoản test của repo; kết hợp đọc code theme và các màn chính.

## Kết luận

App chạy được và đủ tính năng, nhưng **chưa đủ để làm demo chính**. Nó trông như một bộ khung: không có ảnh, một màu cam phủ khắp nơi, các màn dịch vụ chỉ là danh sách chữ.

## P0 — Lộ ra ngay khi demo

| # | Vấn đề | Bằng chứng | Hướng sửa |
|---|---|---|---|
| 1 | Địa điểm không có ảnh: mỗi thẻ là một khối gradient cam, tên bị in hai lần | Explore, Chi tiết địa điểm (`place_card.dart`, `_Fallback`) | Ảnh thật cho địa điểm demo; fallback theo loại, không lặp tên |
| 2 | Bản đồ đen hoàn toàn: tải style bị `401`, không chuyển sang bản đồ dự phòng | logcat `loading style failed: HTTP status code 401`; cả key web local và key mặc định trong compose đều `401` khi gọi trực tiếp | Lấy key hợp lệ; thêm fallback khi style lỗi |
| 3 | Mọi chuyến Đà Nẵng dùng chung một ảnh Cầu Vàng | Trips (`destination_cover.dart`, chỉ có 3 ảnh đóng gói) | Ảnh bìa theo điểm đến trong lịch trình hoặc cho người dùng chọn |
| 4 | Dữ liệu demo là dữ liệu rác: "audit seeded post", "reply live 1795524057313", "HDV mẫu … hư cấu để test", "Which do bien", xe cho thuê bị trùng | Community, Chat, Guides, Profile, Rentals | Viết bộ seed demo riêng |
| 5 | Số liệu "1420 shares" là số gán sẵn ở backend | `SocialDestinationServiceImpl.java:38` (`baseShareCount(1420)`) | Hiện số thật hoặc bỏ |
| 6 | Thanh trạng thái chữ trắng trên nền sáng, gần như mất | Màn Đăng ký (`AuthFormPage` khi có app bar trong suốt) | Đặt `systemOverlayStyle` theo độ sáng nền |

## P1 — Hệ thống thiết kế

1. **Cam ở khắp nơi.** Hero, logo, nút, badge, tab đang chọn, fallback ảnh, số ngày, banner đều cùng gradient/cam. Không còn điểm nhấn.
2. **Tương phản dưới chuẩn** (tính theo WCAG, cần 4.5:1 cho chữ thường):
   - Chữ trắng trên đầu sáng của gradient `#FF9A3D`: khoảng 2.1:1 (lời chào ở Explore).
   - Nhãn "Draft" vàng trên nền kem: khoảng 2:1.
   - Chữ trắng trên nút `#D9480F`: khoảng 4.3:1.
3. **Mọi thứ đều bo tròn kiểu viên thuốc**, kể cả ô "Notes" nhiều dòng (thành hình bầu dục).
4. **Chữ quá đậm:** `w800`/`w900` xuất hiện 78 lần, nên tiêu đề, nhãn và giá trị không còn phân cấp.
5. **Màu gạch icon ngẫu nhiên** (cam, hồng, nâu, xanh) không mang nghĩa, lặp ở Explore, Trip detail, Profile, Settings.
6. **Màu và cỡ chữ gõ cứng** ngoài token (`color_tiles.dart`, `explore_header.dart`, `live_map.dart`, nhiều chỗ `fontSize: 26`).
7. **Trạng thái tải:** 33 chỗ dùng vòng xoay, chỉ Explore có skeleton.
8. **Không có cảm giác chuyển động:** không có shared-element transition, không có haptic.

## P1 — Theo màn hình

| Màn | Vấn đề |
|---|---|
| Explore | Header + hero + danh mục chiếm khoảng nửa màn hình, chỉ thấy một thẻ. Lượn sóng là trang trí thuần |
| Chi tiết địa điểm | Mô tả là một khối chữ dài, không thu gọn |
| Trip detail | Mỗi mục lịch trình có số, icon, tay kéo, menu ba chấm: rối. Mô tả bị cắt. Không thấy bản đồ hành trình |
| Trips | Thẻ cao, hai chuyến đã chiếm hết màn; không tách chuyến sắp đi và đã đi |
| Planner (điểm bán chính) | Nút "View itinerary" mờ nằm đầu màn khi chưa có gì; màn chào giống chatbot chung chung |
| Reservations, Restaurants, Guides, Rentals | Danh sách chữ, không ảnh, không giá nổi bật, giống trang quản trị |
| Community | Thời tiết, trending, creators đẩy bài viết xuống dưới; nút "New post" che nội dung |
| Saved | Báo chưa lưu gì trong khi bộ sưu tập có 1 địa điểm (cần xác minh có phải cố ý) |

## P2 — Ngôn ngữ

- Giao diện tiếng Anh trộn nội dung tiếng Việt vì tài khoản test đang chọn English. Demo nên đặt tiếng Việt.
- "1 nights" sai số nhiều (`hotelsNights`).
- Ô tìm kiếm Rentals chỉ ghi "Rentals".

## Chưa kiểm tra

Chia sẻ vị trí nhóm, Planner khi đã có đề xuất, onboarding, đặt phòng, lịch, dark mode bên trong app, iOS, máy thật, font cỡ lớn, TalkBack.

Backend chạy từ image build ngày 2026-12-05, chưa gồm các thay đổi service ngày 07/12.

## Đề xuất thứ tự làm

1. Seed demo + ảnh + key bản đồ (rẻ nhất, thay đổi cảm nhận nhiều nhất).
2. Chốt lại design token: màu, bo góc, thang chữ, component thẻ/danh sách.
3. Làm lại luồng demo: Explore → Chi tiết → Planner → Trip detail → Bản đồ nhóm.
4. Các màn dịch vụ và phụ.

## Ảnh chụp

![Các tab](redesign-mobile-app-audit/01-tabs.jpg)
![Chi tiết](redesign-mobile-app-audit/02-detail.jpg)
![Dịch vụ](redesign-mobile-app-audit/03-services.jpg)
![Tài khoản](redesign-mobile-app-audit/04-account.jpg)

---

# Sau khi redesign (2026-12-10)

Hướng thiết kế: [apps/mobile/tripsense/DESIGN.md](../../apps/mobile/tripsense/DESIGN.md). Bộ lọc: anti-slop 4.1.0
(core, ui, layoutmobile, human) và skill frontend-design.

Design read: app lên kế hoạch du lịch cho người Việt, nền trắng, nút đen như web, cam làm điểm nhấn,
font Nunito; ENERGY 2 / RHYTHM 2 / MOTION 1.

## Đã làm

- Token, theme, thẻ, header, trạng thái rỗng dùng chung một kiểu.
- Bỏ thanh logo lặp ở đầu mỗi tab; Planner lên giữa thanh tab; dịch vụ và cộng đồng có lối vào ở Explore.
- Làm lại Explore, chi tiết địa điểm, Trips, chi tiết chuyến, Planner, Chat, Đã lưu, hồ sơ, cài đặt,
  đặt chỗ, nhà hàng, hướng dẫn viên, thuê đồ, cộng đồng.
- Logo web làm icon app (Android, iOS), splash và logo trong app (`tool/generate_icons.py`).
- Bản đồ: style MapVina không tải được sau 6 giây thì chuyển sang OpenStreetMap.
- Bỏ số "shares" (backend cộng sẵn số gốc), sửa "1 nights", sửa thanh trạng thái ở màn đăng ký.

## Delivery gate

| Mục | Kết quả | Bằng chứng |
| --- | --- | --- |
| R-02 dấu gạch dài | PASS | đã bỏ khỏi chuỗi chia sẻ và `exportHeader` |
| R-03 mobile | PASS | chụp Pixel 9 Pro, cỡ chữ 1.3 không tràn ở các tab |
| R-17/R-38 số liệu | PASS ở app | số "shares" đã bỏ; dữ liệu rác trong DB local vẫn còn |
| R-25 tương phản | PASS | `test/app/app_theme_test.dart` kiểm 4.5:1 cho các cặp token |
| R-26 nút chết | PASS phần đã bấm | các tab, chi tiết, bản đồ, vị trí nhóm, đăng xuất, đăng nhập |
| R-27 trạng thái | PASS | rỗng, tải, lỗi giữ nguyên; test widget qua |
| R-34 dark mode | PASS | chụp Explore, Trips, chi tiết chuyến |
| R-35 đã chạy | PASS một phần | `flutter test` 479 qua, 4 bỏ qua; chưa bấm hết mọi màn phụ |

## Còn lại trước khi demo (không sửa được bằng UI)

1. Planner AI lỗi: thiếu `GOOGLE_GENERATIVE_AI_API_KEY` trong `env/.env`.
2. Key MapVina trả `401`; đang chạy bằng OpenStreetMap (chỉ phù hợp dùng nhẹ).
3. Địa điểm không có ảnh; mọi chuyến Đà Nẵng chung một ảnh.
4. Dữ liệu demo trong DB local là dữ liệu test; "Đã lưu" trống dù bộ sưu tập ghi 1 địa điểm.
5. Chưa kiểm iOS, máy thật, TalkBack, onboarding, lịch, đặt phòng đến bước cuối.

## Vòng audit 2 (màn phụ và bottom sheet)

Đã xem trên máy ảo: lịch, ngân sách, công cụ chuyến đi, chi tiết nhà hàng và hướng dẫn viên, bài viết,
trang người dùng, tin nhắn mới, người đã chặn, tham gia chuyến, thẻ đề xuất của Planner, các sheet chọn
điểm đến, lưu bộ sưu tập, thêm vào chuyến, thành viên, thêm mục, thuê đồ, lịch sử Planner.

Đã sửa thêm: chi tiết địa điểm không còn khung ảnh trống; chuyến phụ ở Trips hiện khối ngày thay vì
lặp ảnh; mục lịch trình gọn hơn; chi tiết nhà hàng có nút gửi ghim đáy; chi tiết hướng dẫn viên có
phần giới thiệu và giá rõ; ô chọn ở onboarding cùng kiểu bo góc.

Quên, đặt lại mật khẩu, xác minh email và đăng ký đã xem trên máy. Onboarding 10 bước và màn xem
trước đề xuất được dựng bằng golden test tạm (dữ liệu giả). Chỉ còn chi tiết đặt phòng là chưa xem vì
tài khoản test chưa có đơn nào.

Onboarding sửa thêm: bỏ logo lặp ở mỗi bước, bỏ cờ giống nhau trên mọi điểm đến trong nước.

## Vòng audit 3 (component riêng, header, slop)

- Header: chuông và menu avatar thả xuống gộp thành một nút avatar có số thông báo chưa đọc; bấm mở
  bảng tài khoản (hồ sơ, thông báo, đặt chỗ, cộng đồng, cài đặt, hỗ trợ, đăng xuất). Mỗi tab còn tối
  đa hai nút riêng.
- Thay component Material mặc định bằng component riêng trên toàn app (xem bảng trong DESIGN.md):
  thanh tab dưới, chip, tab trong màn, công tắc, ô chọn, hàng danh sách, menu "thêm" (thành sheet,
  thao tác xóa/hủy màu đỏ), hộp thoại, nút nổi, mục mở rộng.
- Sinh động hơn bằng dữ liệu thật: Khám phá mở đầu bằng ảnh điểm đến (bấm để đổi thành phố, nút Bản
  đồ trên ảnh); chuyến sắp đi có nhãn "Còn N ngày" hoặc "Đang diễn ra"; gợi ý của Kế hoạch có ảnh.
- Gỡ AI slop: biểu tượng lấp lánh của Kế hoạch đổi thành biểu tượng lộ trình; bỏ câu "thông minh cùng
  AI" ở đăng nhập; xóa chuỗi không dùng "Trợ lý du lịch AI thế hệ mới"; "Dành cho bạn" bỏ icon lửa.
- Đã bấm thử trên máy: các tab, bảng tài khoản, menu chuyến đi, tab công cụ, công tắc nhắc việc, tìm
  phòng, tìm người nhắn tin, cài đặt, hỗ trợ.

## Vòng audit 4 (sắp xếp tính năng, dễ dùng)

Sắp xếp lại chỗ đặt tính năng:

- Khám phá: thứ tự mới là ảnh điểm đến, ô tìm kiếm, lối tắt dịch vụ, rồi tiêu đề "Địa điểm ở {thành
  phố}" và chip lọc ngay trên danh sách. Trước đây chip nằm trên lối tắt và "Lưu trú" xuất hiện hai
  lần với hai nghĩa khác nhau; lối tắt giờ ghi "Khách sạn".
- Hồ sơ: bỏ nút cài đặt trùng trên header; lối tắt bỏ Chuyến đi và Đã lưu (đã có ở tab dưới), thay
  bằng Bộ sưu tập và Lịch (trước đây khó tìm).
- Tin nhắn: nút "Người đã chặn" rời header, chuyển vào Cài đặt > Tài khoản; "Đăng xuất khỏi mọi thiết
  bị" xuống cuối nhóm.
- Chi tiết chuyến đi: bỏ nút Thành viên trùng trên header; menu "⋮" bỏ Ngân sách, Checklist, Chia sẻ
  (đã có nút ngay trên màn).
- Chuyến đi: nút nổi ghi "Tạo chuyến đi" thay "Lên kế hoạch" để khỏi nhầm với tab Kế hoạch.
- Kế hoạch: nút "cuộc trò chuyện mới" dùng biểu tượng bút như tab Tin nhắn.

Làm lại bố cục:

- Lịch trình dạng dòng thời gian: giờ bắt đầu và kết thúc ở cột trái, đường nối có chấm (xanh khi
  đã xong), không còn khung viền, số thứ tự và tay kéo chồng lên nhau; nhấn giữ để đổi thứ tự. Nút
  thêm điểm thành nhãn "+ Thêm điểm".
- Lịch: ngày trống hiện "Chuyến đi sắp tới" (ba chuyến gần nhất, kèm ngày).
- Chat: mốc giờ ở đầu cuộc trò chuyện và sau mỗi khoảng lặng trên 30 phút; xem trước tin của mình
  ghi "Bạn:" thay emoji mũi tên.
- Cộng đồng: "Theo dõi" thành nút viên thuốc rõ ràng (đen, xám khi đã theo dõi).
- Hướng dẫn viên: hai hàng chip có nhãn "Khu vực" và "Chủ đề"; header ghi chữ "Yêu cầu đã gửi" thay
  icon bìa kẹp hồ sơ.
- Đặt chỗ: bảng "+" có tiêu đề "Đặt dịch vụ" và icon từng loại. Lịch sử Kế hoạch có tiêu đề.
- Chỉnh sửa hồ sơ: ảnh đại diện có chữ cái giữa vòng tròn, nút máy ảnh nhỏ lại và không che chữ.

Lỗi sửa trong vòng này:

- Bản đồ hiện màu đen vài giây khi tải: giờ có lớp nền nhạt và vòng xoay; nếu lần trước bản đồ vector
  hỏng thì các bản đồ sau dùng ngay OpenStreetMap.
- Giờ mở cửa dạng OpenStreetMap ("Mo-Su 07:30-11:30,13:30-17:30") bị cắt thành "Mo-Su 07" và
  "30-11:30…". Đã đọc đúng, hiện "Hằng ngày" và tìm được giờ hôm nay (thẻ địa điểm giờ có dòng "Hôm
  nay: …"). Có test.
- Chia sẻ lịch trình: giờ "08:00:00" và ngày ISO thô thành "08:00" và "Ngày 1 · 25/12/2026".
- Thuê đồ: máy ảnh, lều, xe đạp, ô tô có icon riêng thay vì cùng icon xe máy.

![Khám phá, lịch trình, hồ sơ](redesign-mobile-app-audit/after-08-explore-timeline-profile.png)
![Chat, cộng đồng, thuê đồ, lịch](redesign-mobile-app-audit/after-09-chat-community-rentals-calendar.png)
![Các bảng](redesign-mobile-app-audit/after-10-sheets.png)

## Vòng audit 5 (đưa màu cam trở lại, bo tròn)

Phản hồi: giao diện đơn điệu, thiếu màu cam làm điểm nhấn như bản cũ. Hướng được chọn (A): dải cam ở đầu
Khám phá, tấm trắng bo 28 đè lên, bo góc lớn và nút dạng viên thuốc theo ảnh tham khảo app du lịch.
Quy tắc chi tiết và lý do từng chỗ dùng màu cam nằm trong `apps/mobile/tripsense/DESIGN.md`.

Thay đổi:

- Token: thêm `brandDeep` `#C2410C` (chữ trắng 5.2:1) cho mặt cam có chữ; bo góc 14 ảnh nhỏ, 16 ô nhập,
  20 thẻ, 24 thẻ ảnh, 28 sheet; mọi nút là viên thuốc.
- Khám phá: dải cam (gradient một sắc từ `#EA580C` xuống `#C2410C`) gồm tên app, tài khoản, thành phố
  cỡ 32, nút Bản đồ, nút chuyển nhanh sang thành phố khác và ảnh thành phố; tấm trắng bo tròn chứa ô
  tìm kiếm dạng viên thuốc, lối tắt dịch vụ trong vòng tròn cam nhạt, thẻ đen "Lên lịch trình đi
  {thành phố}" mở tab Kế hoạch.
- Thanh tab: viên trắng nổi, tab đang chọn có nền cam nhạt sau icon cam.
- Lịch trình: số ngày là viên cam "Ngày N", ngày tháng bên cạnh màu xám.
- Ô ngày trên thẻ chuyến đi, ảnh thay thế khi thiếu ảnh, vòng tròn trạng thái trống, icon bảng tài
  khoản và ghim bản đồ chuyển sang cam; chi tiết địa điểm có nhãn danh mục cam.
- Chữ trắng trên cam `#EA580C` chỉ 3.6:1 nên dải cam chỉ có chữ lớn; chữ nhỏ nằm trong viên trắng hoặc
  viên tối 20%.

Lỗi tìm thấy và sửa trong vòng này:

- Bấm back khi đang xem bản đồ làm thoát app; giờ back đưa về danh sách.
- Sau khi rời Khám phá, giờ và pin trên thanh trạng thái thành chữ trắng trên nền trắng; giờ các tab
  khác dùng icon tối.
- Cuộn Khám phá làm danh sách chạy dưới giờ và pin; giờ có dải nền trắng hiện dần khi dải cam đã khuất.
- Test "lists trips with status and dates" hỏng theo ngày chạy ("In 13 days" chứa "3 days"); đã sửa
  test cho khớp chính xác.

Kiểm tra: build bản dev, xem trên máy ảo các tab, Khám phá (đầu trang, khi cuộn, chế độ bản đồ, Huế),
chi tiết chuyến đi, chi tiết địa điểm, bảng tài khoản, cộng đồng, đặt chỗ; `flutter analyze` sạch,
`flutter test` 481 qua, 4 bỏ qua.

![Khám phá mới: đầu trang, khi cuộn, bản đồ, Huế](redesign-mobile-app-audit/after-11-orange-explore.jpg)
![Chuyến đi, lịch trình, địa điểm, tài khoản, đã lưu](redesign-mobile-app-audit/after-12-orange-screens.jpg)

## Vòng audit 6 (chế độ tối, mở bằng link)

- Chế độ tối: đã bật trong Cài đặt và xem Khám phá, khi cuộn, Chuyến đi, chi tiết chuyến đi. Lỗi tìm
  thấy: phần trên dải cam dùng cam nhạt của theme tối (`#FB923C`) nên chữ trắng mờ; dải cam giờ luôn đi
  từ `#EA580C` xuống `brandDeep` (theme tối `#9A3412`, chữ trắng 7.3:1).
- Màn mở thẳng từ link ngoài (ví dụ `tripsense://settings`) không có nút quay lại. Thêm `linkBack` cho
  mọi AppBar của màn đẩy lên: còn màn phía sau thì giữ mũi tên mặc định, mở một mình thì mũi tên đưa về
  Khám phá. Trang địa điểm dùng `popOr`. Nút back hệ thống giữ chuẩn Android (về app đã mở link). Có test.
- `flutter analyze` sạch, `flutter test` 483 qua, 4 bỏ qua.

![Chế độ tối, Cài đặt mở từ link, quay về Khám phá](redesign-mobile-app-audit/after-13-dark-linkback.jpg)

## Vòng audit 7 (rà lại toàn bộ màn hình)

Đã chụp lại sau mọi thay đổi: Lịch, Bộ sưu tập, Thông báo, Cộng đồng, Đặt chỗ, Khách sạn, Nhà hàng,
Hướng dẫn viên, Thuê đồ, Hồ sơ, Chỉnh sửa hồ sơ, Hỗ trợ, Người đã chặn, Tin nhắn mới, Kế hoạch, Tin nhắn,
khung chat. Mọi màn mở bằng link đều có nút quay lại. Hai chỗ còn lệch đã sửa:

- Khách sạn: ô ngày là nút viền mảnh chữ đậm, khác hẳn ô "Điểm đến" ngay trên. Giờ dùng nền, bo góc và
  cỡ chữ của ô nhập.
- Chỉnh sửa hồ sơ: ảnh bìa trống là khối xám. Giờ là nền cam nhạt như các ảnh thiếu khác, bo góc 24.

`flutter analyze` sạch, `flutter test` 483 qua.

![Rà lại toàn bộ màn hình](redesign-mobile-app-audit/after-14-full-pass.jpg)

## Vòng audit 8 (phản hồi: trang chủ mất card lớn, hiệu ứng cuộn sai)

Sửa:

- Khám phá trở lại card lớn có hình. Máy chủ local không có ảnh địa điểm nào (`place_media_assets` rỗng),
  nên card vẽ cảnh minh hoạ theo loại (`PlaceArt`). Khi có ảnh thật, ảnh thay hình vẽ.
- Cuộn xuống: thanh tab ẩn, Khám phá hiện thanh cam gọn (thành phố, tìm, bản đồ, danh mục). Cuộn lên:
  thanh tab hiện lại.
- Chi tiết địa điểm có ảnh đầu trang; biểu tượng trạng thái đổi màu theo nền.
- Chi tiết chuyến đi: tiêu đề ngày dính đầu màn hình.
- Ô chọn ngày trong các form dùng chung kiểu ô nhập (`pickerFieldStyle`).

Đã xem trên máy ảo: card lớn, thanh cam gọn, thanh tab ẩn/hiện. Đã kiểm bằng widget test
(`test/features/shell/scroll_behaviour_test.dart`): thanh cam gọn, thanh tab ẩn/hiện, tiêu đề ngày dính,
biểu tượng trạng thái ở trang chi tiết. `flutter test` 487 qua. Sau đó đã rà lại trên máy ảo toàn bộ các tab, các trang đẩy lên, bản đồ, bảng tài khoản và các form;
log không có exception hay tràn giao diện. Thêm một chỗ lệch được sửa: ô ngày ở "Chuyến đi mới", ô giờ
khi thêm điểm và ô nhận, trả đồ khi thuê vẫn là nút viền; giờ dùng chung kiểu ô nhập.

![Rà lại sau khi đưa card lớn về](redesign-mobile-app-audit/after-15-large-cards.jpg)

## Vòng 9 (điều hướng kiểu Threads, màn trống)

- Thanh dưới: Khám phá, Chuyến đi, nút +, Trò chuyện, avatar (Hồ sơ). Header có nút menu mở bảng trượt.
  Kế hoạch và Địa điểm đã lưu thành trang riêng có nút quay lại.
- Màn trống dùng bộ hình vẽ riêng (`EmptyArt`) thay cho icon trong vòng tròn.
- `flutter analyze` sạch, `flutter test` 489 qua. Đã xem trên máy ảo: header, menu, bảng +, các tab, màn
  trống Đã lưu. Sau đó đã xem thêm trên máy ảo: Thông báo, Đặt chỗ, Người đã chặn, Yêu cầu hướng dẫn viên (màn trống)
và chế độ tối của khung mới, menu, bảng +. Trang Hồ sơ bỏ các mục đã có trong menu, chỉ còn thông tin,
Chỉnh sửa hồ sơ và nút Cài đặt.

![Khung điều hướng mới](redesign-mobile-app-audit/after-16-threads-shell.jpg)
![Hình cho màn trống](redesign-mobile-app-audit/after-17-empty-art.jpg)
![Màn trống và chế độ tối](redesign-mobile-app-audit/after-18-dark-and-empty.jpg)

## Vòng 10 (menu đẩy màn hình như Threads)

`Drawer` của Flutter đè lên trang; Threads đẩy cả trang sang phải. Tự viết `PushDrawer` (Stack +
AnimationController, không thêm gói): trang và thanh tab trượt sang phải, bo góc, mờ đi, menu nằm phía
sau; chạm hoặc vuốt trái để đóng, vuốt phải để mở, nút back đóng menu trước. Vùng vuốt mở bắt đầu sau
vùng cử chỉ quay lại của Android. Đã thử trên máy ảo: mở, đóng bằng chạm, đóng bằng vuốt, chọn mục rồi
quay lại. `flutter test` 492 qua.

![Menu đẩy trang sang bên](redesign-mobile-app-audit/after-19-push-drawer.jpg)

## Vòng 11 (tìm kiếm khi đã cuộn)

Lỗi: bấm biểu tượng tìm kiếm ở thanh gọn thì trang tự cuộn lên đầu rồi mới focus, và khi hiện gợi ý thì
bố cục bị thay bằng header cố định (mất vị trí đang đọc). Sửa: tìm kiếm mở thành một lớp riêng phủ lên
trang (quay lại, ô gõ đã focus, gợi ý bên dưới) từ cả ô tìm kiếm, biểu tượng ở dải cam và thanh gọn.
Trang phía dưới giữ nguyên vị trí; đóng lớp thì về đúng chỗ cũ; tìm xong thì kết quả hiện từ đầu.
Sửa kèm: ở trạng thái đang tải, header của Khám phá tràn màn hình thấp (4px); vùng đó giờ cuộn được.
Có test cho cả hai. `flutter test` 494 qua.

## Lỗi backend thấy khi audit (chưa sửa, ngoài phạm vi UI)

Đã đọc code và log để tìm nguyên nhân; chưa sửa vì sửa service cần kế hoạch được duyệt (`AGENTS.md`).

- Hỗ trợ → "Yêu cầu của tôi" báo không tìm thấy. `GatewayRoutesConfig` (route trip-service) có
  `/api/partner-support-cases/**` nhưng thiếu `/api/me/partner-support-cases`, trong khi
  `PartnerSupportCaseController` có sẵn endpoint đó. Sửa: thêm một dòng path vào route.
- `ClassCastException` (`Object[]` sang `Number`) ở `social-service`. Báo cáo trước ghi nhầm là "Bài viết
  đã lưu"; log cho thấy lỗi ở `PlaceReviewService.list` dòng 63, tức danh sách đánh giá địa điểm.
  `PlaceReviewRepository.summarize` khai báo `Object[]` cho một dòng hai cột, Spring Data trả về mảng
  lồng `[[count, avg]]`. Sửa: đổi sang projection (interface có `count` và `average`) hoặc bóc lớp ngoài.
- "Đã lưu" trống dù bộ sưu tập ghi 1 địa điểm. Code không sai: địa điểm duy nhất đã lưu (`seed-6`,
  "Bánh xèo Bà Dưỡng") có `lifecycleStatus = ARCHIVED`, nên `getSnapshots` bỏ nó đi. Lệch ở chỗ số đếm
  của bộ sưu tập vẫn tính địa điểm đã lưu trữ. Cần quyết định sản phẩm: ẩn khỏi số đếm, hoặc vẫn hiện
  với nhãn "Không còn hoạt động".

## Ảnh sau

![Các tab](redesign-mobile-app-audit/after-01-tabs.jpg)
![Chi tiết](redesign-mobile-app-audit/after-02-detail.jpg)
![Dịch vụ](redesign-mobile-app-audit/after-03-services.jpg)
![Logo và vị trí nhóm](redesign-mobile-app-audit/after-04-logo-live.jpg)
