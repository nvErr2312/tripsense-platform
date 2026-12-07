# Landing Page Interactive User Guide Section — Specification & Implementation Plan

`STATUS: DONE`

- **Owner Service**: `apps/web/tripsense` (Frontend only; static educational guide mapped 1:1 to real platform routes & flows)
- **Affected Components**: `apps/web/tripsense` (`src/app/page.tsx`, `src/components/layout/landing/landing-header.tsx`, `src/features/explore/**`, `src/locales/{en,vi}.json`)
- **Created Date**: 2026-12-07
- **Target PR Boundaries**: Landing Page User Guide Section & i18n

---

## 1. Goal & Requirements

### 1.1 Problem Statement & User Goal
- **Vấn đề**: Trang Landing Page (`/`) hiện giới thiệu tổng quan hero, AI demo và danh sách tính năng, nhưng người dùng mới lần đầu vào web chưa có một lộ trình hướng dẫn từng bước rõ ràng từ lúc **Đăng ký → Thiết lập sở thích → Khám phá địa điểm → Nhờ AI lập lịch trình & Đặt dịch vụ → Đi nhóm & Chia sẻ**.
- **Mục tiêu**: Thêm section **Hướng dẫn sử dụng (`LandingUserGuide`, `id="user-guide"`)** cực kỳ dễ hiểu, trực quan, bám sát **100% các luồng thực tế đang chạy trong code** của TripSense, kèm nút điều hướng nhanh trên `LandingHeader` và hỗ trợ đầy đủ **EN / VI**.

### 1.2 User Flows & Content Structure (Grounded in Codebase)
Section `LandingUserGuide` gồm 2 phần ngắn gọn, dễ đọc:

1. **Lộ trình 4 bước sử dụng TripSense (Step-by-Step Guide)**:
   - **Bước 1 — Đăng ký & Thiết lập Gu Du Lịch (`/register` → `/onboarding`)**:
     - Tạo tài khoản hoặc đăng nhập Google; lần đầu đăng nhập hoàn thành nhanh khảo sát sở thích (thành phố, điểm muốn đi, ngân sách/ngày, phong cách lưu trú, ẩm thực, hoạt động) để AI hiểu gu riêng của bạn.
   - **Bước 2 — Khám phá Địa Điểm & Lưu Bộ Sưu Tập (`/explore`, `/collections`, `/saved`)**:
     - Tìm địa điểm trên danh sách kết hợp bản đồ tương tác, lọc theo danh mục (Điểm tham quan, Quán cà phê, Nhà hàng, Lưu trú), xem đánh giá và lưu vào bộ sưu tập cá nhân.
   - **Bước 3 — Lên Lịch Trình AI & Đặt Dịch Vụ (`/ai-planner`, `/hotels`, `/services`, `/reservations`)**:
     - Nhắn nhu cầu cho TripSense AI (đi đâu, mấy ngày, đi với ai, ngân sách) để AI xếp lịch trình từng ngày, áp dụng thành chuyến đi thật (`/trips`), và đặt khách sạn, nhà hàng, thuê xe hoặc hỏi hướng dẫn viên ngay trên nền tảng.
   - **Bước 4 — Đi Chung Nhóm & Chia Sẻ Cộng Đồng (`/trips/[tripId]`, `/community`)**:
     - Mời bạn bè vào chuyến đi để cùng chỉnh sửa và bình chọn địa điểm thời gian thực, bật chia sẻ vị trí nhóm (`Live Location`) khi di chuyển, xuất lịch `.ics`/in lịch trình, và chia sẻ bài viết lên Cộng đồng để mọi người tham khảo hoặc clone về dùng.

2. **Giải đáp nhanh cho người mới (Quick FAQ / Tips — 4 mục thu gọn mở/đóng mượt)**:
   - *Mới vào web nên bắt đầu từ đâu?* → Dùng thanh **Hỏi AI** hoặc bấm **Bắt đầu chuyến đi**; sau khi thiết lập sở thích xong bạn có thể dùng ngay `/explore` hoặc `/ai-planner`.
   - *Làm sao rủ bạn bè cùng chỉnh sửa 1 lịch trình?* → Vào chuyến đi → **Thành viên** → gửi email hoặc copy link mời (`/trips/join`); mọi thay đổi và bình chọn đồng bộ trực tiếp.
   - *Quản lý đơn đặt phòng, nhà hàng, thuê xe ở đâu?* → Tất cả tập trung tại mục **Đặt chỗ của tôi (`/reservations`)**, hỗ trợ nhắn tin trực tiếp với đối tác qua **Chat (`/chat`)**.
   - *Có mang lịch trình theo khi đi du lịch được không?* → Có: xem trên **Lịch (`/calendar`)**, **Xuất file `.ics`**, **In lịch trình**, dùng **Checklist & Cẩm nang an toàn**, và chia sẻ vị trí nhóm.

3. **Khối quảng bá "Trở thành Đối tác TripSense" (`/partner`)**:
   - Đặt card nổi bật ngay trong section `#user-guide` dành cho chủ **Khách sạn, Nhà hàng/Quán ăn, Cho thuê xe, và Hướng dẫn viên du lịch**.
   - Nêu rõ **4 lợi ích thực tế** (khớp 100% với `features/partner`):
     1. **Được AI gợi ý đúng khách hàng:** Cơ sở đã duyệt xuất hiện trên `/hotels`, `/services` và được AI Planner đề xuất trực tiếp khi du khách lập lịch trình.
     2. **Quản lý tập trung dịch vụ & đơn đặt (`/partner/services`, `/partner/bookings`):** Chủ động cập nhật phòng, menu (hỗ trợ AI upload menu), xe cho thuê, và xác nhận đơn đặt trực tiếp hoặc qua **Chat (`/chat`)**.
     3. **Thống kê hiệu quả & doanh thu (`/partner/analytics`):** Theo dõi lượt tiếp cận, đơn đặt chỗ và doanh thu theo thời gian thực.
     4. **Gói Pro & Huy hiệu xác minh (`/partner/subscription`):** Mở huy hiệu xác minh (*Verified*) và mở rộng độ phủ tiếp cận du khách từ AI.
   - Kèm nút CTA **"Trở thành Đối tác"** mở `AuthModal("signup", "/partner")`.

4. **CTA cuối mục**:
   - Nút **Bắt đầu ngay** (mở `AuthModal` chế độ `signup` hoặc điều hướng `/ai-planner` nếu đã đăng nhập).

### 1.3 Scope Boundaries
- **In-Scope**:
  - Tạo component `LandingUserGuide` trong `apps/web/tripsense/src/features/explore/components/landing-user-guide.tsx` và export qua `src/features/explore/index.ts`.
  - Chèn `<LandingUserGuide onOpenAuthModal={handleOpenAuthModal} />` vào `src/app/page.tsx` (ngay sau `LandingHowItWorks`).
  - Thêm link `#user-guide` (`nav.userGuide`: `"User Guide"` / `"Hướng dẫn"`) vào `LandingHeader` (desktop + mobile drawer).
  - Thêm toàn bộ key `landing.userGuide.*` và `nav.userGuide` vào `src/locales/en.json` và `src/locales/vi.json`, chạy `npm run i18n:sort && npm run i18n:check`.
  - Cập nhật `landing-sections.test.tsx` kiểm tra render 4 bước + FAQ + chuyển đổi EN/VI + click CTA.
- **Out-of-Scope**:
  - Không thay đổi backend services, API, database, hoặc luồng auth hiện có.
  - Không thêm tính năng không tồn tại trong app.

### 1.4 Acceptance Criteria
- [ ] AC-1: Người dùng mới thấy rõ lộ trình 4 bước từ Đăng ký/Onboarding → Khám phá → AI Planner & Đặt dịch vụ → Đi nhóm & Cộng đồng trên `/`.
- [ ] AC-2: Bấm link `User Guide` / `Hướng dẫn` trên Header cuộn mượt tới `#user-guide` trên desktop và mobile.
- [ ] AC-3: Đổi ngôn ngữ `EN` ↔ `VI` cập nhật toàn bộ nội dung `LandingUserGuide` và `nav.userGuide`.
- [ ] AC-4: `npm run i18n:check`, `npm run type-check`, ESLint, Vitest (`landing-sections.test.tsx`, `typography-contract.test.ts`), và `npm run build` đều pass.

---

## 2. Architecture & Service Boundaries

- Thuần túy Frontend UI (`apps/web/tripsense`), không phát sinh API call hay service boundary mới.

---

## 3. API & Data Contracts

- Không thay đổi REST/Kafka contracts.
- i18n keys mới:
  - `nav.userGuide`: `"User Guide"` / `"Hướng dẫn"`
  - `landing.userGuide.*`: `badge`, `title`, `subtitle`, `steps.step1..4.{label,title,desc,highlight}`, `faqTitle`, `faq.q1..q4.{q,a}`, `cta`.

---

## 4. Database & Migrations

- Không có thay đổi database hoặc migration.

---

## 5. Security & Trust Boundaries

- Không nhận input từ URL/server; nội dung tĩnh render qua `t(...)`.
- Tuân thủ `typography-contract.test.ts` (không dùng font size nhỏ hơn quy chuẩn sản phẩm).

---

## 6. Devil's Advocate & Technical Trade-offs

| Khía cạnh | Vấn đề / Lựa chọn | Quyết định |
| --- | --- | --- |
| **Vị trí trên Landing Page** | Đặt cuối trang (dưới Testimonials) thì ít người kéo tới; đặt trên Hero thì rối. | Đặt **ngay sau `LandingHowItWorks`** và thêm link trên `LandingHeader` để người mới thấy ngay khi kéo xuống. |
| **Độ dài chữ** | Giải thích hết mọi màn hình sẽ bị dài, khó đọc. | Gom thành **4 bước ngắn gọn** (mỗi bước 1–2 câu + tag tính năng) + **4 FAQ đóng/mở** cho ai muốn xem thêm. |

---

## 7. Phased Implementation Tasks & Verification

### Phase 1: i18n & Component
- [x] Task 1.1: Thêm `nav.userGuide` và `landing.userGuide.*` vào `en.json` và `vi.json`; chạy `npm run i18n:sort && npm run i18n:check`.
- [x] Task 1.2: Tạo `LandingUserGuide` (`src/features/explore/components/landing-user-guide.tsx`) với 4 step cards + 4 interactive FAQ items + nút CTA mở `AuthModal`.
- [x] Task 1.3: Tích hợp `LandingUserGuide` vào `src/app/page.tsx` và thêm link `#user-guide` vào `LandingHeader`.

### Phase 2: Tests & Verification
- [x] Task 2.1: Bổ sung test render EN/VI, mở FAQ, và click CTA trong `landing-sections.test.tsx`.
- [x] Task 2.2: Chạy `i18n:check`, `type-check`, `eslint`, `vitest`, và `npm run build`.

### Phase 3: Partner Promotion inside User Guide
- [x] Task 3.1: Thêm `landing.userGuide.partner.*` (badge, title, subtitle, 4 loại hình đối tác, 4 lợi ích, CTA) vào `en.json` và `vi.json`; chạy `npm run i18n:sort && npm run i18n:check`.
- [x] Task 3.2: Thêm card quảng bá **Trở thành Đối tác** vào `LandingUserGuide` với nút CTA mở `AuthModal("signup", "/partner")`.
- [x] Task 3.3: Cập nhật test trong `landing-sections.test.tsx` và chạy verify (`i18n:check`, `type-check`, `eslint`, `vitest`).

---

## Human Approval Gate

```text
STATUS: DONE
```
> Vui lòng phản hồi `Approved`, `Implement` hoặc `Proceed` để tôi bắt đầu triển khai mục Hướng dẫn sử dụng trên Landing Page.

