# Ảnh địa điểm trong lịch trình và địa điểm lịch trình trên bản đồ nhóm — Specification & Implementation Plan

`STATUS: APPROVED` (người dùng duyệt 2026-12-07)

- **Owner**: client (`apps/mobile/tripsense`, `apps/web/tripsense`); dữ liệu địa điểm thuộc `services/place-service`, lịch trình thuộc `services/trip-service`
- **Affected Components**: hai client. **Không** đổi backend, hợp đồng API hay cơ sở dữ liệu
- **Created Date**: 2026-12-07
- **Liên quan**: [group-live-location](./group-live-location.md), [group-live-routes](./group-live-routes.md)

## 1. Goal & Requirements

### 1.1 Mục tiêu
1. Mỗi mục lịch trình hiện **ảnh của địa điểm** thay cho icon.
2. Bản đồ nhóm hiện **các địa điểm trong lịch trình**, cho chọn **từng ngày** hoặc **tất cả**.

### 1.2 Hiện trạng (đã kiểm)
- Web đã hiện ảnh trong lịch trình (`use-itinerary-place-photos.ts`). Mobile chỉ hiện icon theo loại.
- Cơ sở dữ liệu local: **60/60** mục lịch trình (đều do AI tạo) không có `place_ref`, `place_id`, tên địa điểm hay tọa độ; chỉ có tiêu đề. Chưa kiểm server thật.
- Local: khóa ZioMap hết hạn mức (403 `API usage credit exceeded`) và collection `places` rỗng, nên chưa tìm được ảnh nào ở local.

Hệ quả: cả ảnh lẫn ghim phải **tra theo tiêu đề** khi mục chưa gắn địa điểm.

### 1.3 Luồng người dùng
- Mở chuyến đi: mỗi mục có ảnh vuông bên trái. Chưa có ảnh thì giữ icon như hiện nay.
- Mở Vị trí nhóm: một hàng chọn `Tất cả · Ngày 1 · Ngày 2 · … · Ẩn`. Mặc định là ngày hôm nay nếu đang trong chuyến, ngoài ra là `Tất cả`.
- Ghim địa điểm đánh số theo thứ tự trong ngày, mỗi ngày một màu, hình khác chấm thành viên.
- Chạm ghim: thấy ảnh, tên, giờ.
- Mục không xác định được vị trí: ghi "N điểm chưa có vị trí", không ghim đoán.

### 1.4 Scope
- **In**: ảnh lịch trình trên mobile; ghim và bộ chọn ngày trên bản đồ nhóm (mobile + web).
- **Out**: lưu tọa độ vào `trip-service`; sửa `ai-service` để gắn địa điểm khi tạo lịch trình; vẽ đường nối các điểm; cắm cờ tập trung từ một ghim.

### 1.5 Acceptance Criteria
- [ ] AC-1: Mục có ảnh được duyệt thì hiện ảnh; tải lỗi hoặc không có thì hiện icon, bố cục không đổi.
- [ ] AC-2: Chọn một ngày chỉ hiện ghim của ngày đó; `Tất cả` hiện mọi ngày; `Ẩn` không hiện ghim nào.
- [ ] AC-3: Ghim không che chấm thành viên và đường đi tới cờ.
- [ ] AC-4: Kết quả tra theo tên cách điểm đến quá 50 km bị loại.
- [ ] AC-5: Tra địa điểm lỗi không làm hỏng màn lịch trình hay bản đồ; không hiện lỗi thô của server.
- [ ] AC-6: Chuỗi giao diện có đủ vi và en.

## 2. Architecture

Dùng API sẵn có qua Gateway:

| Thứ tự | Nguồn | Cho |
| --- | --- | --- |
| 1 | `latSnapshot`, `lngSnapshot` của mục (mobile cần đọc thêm hai trường này) | tọa độ |
| 2 | Mục có `placeRef`: app và web cùng dùng `POST /api/places/batch-snapshots?includePhoto=true`, thiếu ảnh thì tra theo tên | ảnh, tọa độ |
| 3 | `GET /api/places/search` với `<tiêu đề> <điểm đến>`, tối đa 3 yêu cầu song song | ảnh, tọa độ |

Mỗi mục chỉ tra một lần trong một phiên, kết quả dùng chung cho màn lịch trình và bản đồ.

## 3. API, dữ liệu, bảo mật
- Không có endpoint, DTO, bảng hay migration mới.
- Quyền xem lịch trình vẫn do `trip-service` kiểm. Khóa nhà cung cấp vẫn ở backend.
- Truy vấn tra cứu chỉ gồm tên địa điểm và điểm đến, không kèm người dùng hay vị trí thành viên.

## 4. Rủi ro và lựa chọn đã loại
| Vấn đề | Xử lý |
| --- | --- |
| Tiêu đề kiểu "Ăn tối hải sản" khớp sai địa điểm | Lọc 50 km; không tra cho mục di chuyển; vẫn có thể sai, cần chấp nhận hoặc làm Phase lưu địa điểm sau |
| Tốn hạn mức ZioMap | Cache theo phiên, giới hạn song song; `Ẩn` thì không tra |
| Hết hạn mức ZioMap | Giữ icon, ghim chỉ cho mục đã có tọa độ. **Cần khóa ZioMap còn hạn mức để thử** |
| Lưu tọa độ vào `trip-service` (loại ở đợt này) | Đúng hơn và rẻ hơn về lâu dài, nhưng phải đổi backend và luồng AI |

## 5. Tasks & Tests
| Phase | Việc | Kiểm chứng |
| --- | --- | --- |
| 1 | Mobile: bộ tra địa điểm dùng chung + ảnh trong lịch trình | Test đơn vị (thứ tự nguồn, lọc 50 km), widget test ảnh/icon |
| 2 | Mobile: ghim và bộ chọn ngày | Test lọc theo ngày; xem trên A50s và A07 |
| 3 | Web: ghim và bộ chọn ngày (tái dùng logic tra ảnh sẵn có) | Vitest, i18n check, xem bằng mắt |

## 6. Kết quả triển khai (2026-12-07)
- Phase 1, 2, 3 đã viết xong. App: `flutter analyze` sạch, `flutter test` xanh. Web: vitest, tsc, eslint (không lỗi), i18n check đạt.
- App chỉ có điểm tham chiếu 50 km cho Đà Nẵng, Huế, Hội An; điểm đến khác thì kết quả phải ghi tên điểm đến trong địa chỉ.
- **Chưa kiểm bằng mắt** ảnh và ghim với dữ liệu thật (khóa ZioMap local hết hạn mức, mục lịch trình local không có tọa độ). Các ô AC để trống đến khi kiểm xong.

## 7. Chỉnh sau khi người dùng xem (2026-12-07)
- Ghim đổi thành thẻ lớn: icon theo loại, số thứ tự trên huy hiệu màu của ngày, tên, sao (nếu có). Các ghim được phép chồng lên nhau, không ghim nào bị ẩn.
- App lấy ảnh cùng nguồn với web (trước đó gọi API chi tiết).
- Đã xem ghim trên Samsung A07 với tọa độ gắn tạm ở local. Ghim web và ảnh thật chưa được xem.

## 8. Sửa lỗi ảnh và đánh số theo ngày (2026-12-07)
- Lỗi: app gửi danh sách mã tới `batch-snapshots` không khai báo JSON nên server trả 500, và bước tra theo tên bị bỏ qua. Đã sửa cả hai, có test.
- Danh sách lịch trình (app) và ghim đánh số theo từng ngày, bắt đầu từ 1; mục di chuyển và ghi chú không có số.
- Đã xem trên Samsung A50s với server thật: ảnh trong lịch trình, ghim có tên, sao, số. Web chưa xem bằng mắt.
