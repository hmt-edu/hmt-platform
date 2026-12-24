# TT-01..04 Phiếu tái tục: đề xuất làm (Code C, 18/11/2026, chờ Chat/anh OK)

Căn cứ: Chat 10:10 18/11 (GIỮ TT-01..04 theo canvas 9933 và abea); luật R-GD-13 (spec 04, dòng 127) làm lại sau khi R-V2-25 chốt lại (PR #83); ban-do-man-hinh TT-01..TT-03; canvas `TT01*`, `TT02*`, `TT03_tao`, `TT04*`. Mã `TT` + 6 số (spec 02). Quyền: module `UPSALE` đã có trong ma trận (không có Duyệt; Trưởng cơ sở chỉ Xem, Giao việc). Tham số đã có: `upsale_hours_left_threshold` (10), `upsale_days_left_threshold` (30), `absence_risk_sessions` (3), `absence_risk_window_days` (30).

Hiện chưa có bảng nào cho phiếu tái tục (chỉ có quyền, tham số, danh mục giai đoạn 8 + 5 nhóm con). Đây là phân hệ mới, nên xin chia 5 PR, mỗi PR một việc:

| PR | Nội dung | Migration | Mức |
|---|---|---|---|
| TT-A | Bảng `upsale_ticket` (một phiếu mở tối đa cho mỗi học sinh + lớp, chỉ mục riêng), `upsale_ticket_event` (lịch sử), cấp mã `TT`, RLS, hàm tạo tay (TT-03), đổi giai đoạn (L1..L7, L5 bắt buộc lý do), giao việc, sửa hai ô tự do; pgTAP | 410 | CAO (quyền) |
| TT-B | Tự sinh: hàm `generate_upsale_tickets` tính theo (học sinh, lớp), giờ còn = tổng ghi danh còn hiệu lực, ngày hết dự kiến từ lịch buổi, cờ vắng; pg_cron mỗi đêm; móc bảo lưu (dừng sinh), dừng học (đóng), chuyển lớp (chuyển theo); L5 không sinh lại | 411 | CAO |
| TT-C | Giao diện TT-01 (danh sách K03 + kanban L1..L8) và TT-03 (hộp tạo tay), điều hướng «Tái tục» | không | TB |
| TT-D | TT-02 bản ghi (giờ còn, ngày hết dự kiến, vắng, email phụ huynh chỉ đọc, hai ô tự do, tab Tình hình học tập mờ) và nút Tạo báo giá, Tạo đơn: L7A, L7B, vào BH-02/BH-05 theo canvas abea; đơn đóng đủ thì L8A | 412 | CAO (tiền) |
| TT-E | TT-04 «Đối chiếu tái tục theo tháng» (view báo cáo: học sinh + lớp hết giờ trong tháng, đã có phiếu, còn thiếu, theo cơ sở; nút «Tạo phiếu tái tục sớm») | 413 | THẤP |

## Câu hỏi cần chốt trước khi làm TT-A
1. **Ngày hết giờ dự kiến**: có hàm nào trong main tính từ lịch buổi sắp tới của lớp (đã trừ nghỉ lễ, dời buổi) chưa? Nếu chưa, TT-B tự viết, hay dùng hàm dự báo của GD-07 (Code A) khi xong?
2. **TT-04**: canvas hiện số «87 học sinh + lớp hết giờ trong tháng, 79 đã có phiếu, 8 thiếu». Nguồn «hết giờ trong tháng» lấy theo ngày hết giờ dự kiến hay theo giờ còn = 0? Đề xuất: theo ngày hết giờ dự kiến (cùng với TT-01 cột «Hết giờ dự kiến»).
3. **Campaign «Tái tục 10/2026»** ở TT-01, TT-04: là nhãn theo tháng hết giờ (sinh tự động theo tháng) hay là chiến dịch tuyển sinh có sẵn? Đề xuất: nhãn tháng tính ra, không tạo bản ghi chiến dịch.
4. **Đẩy khoảng PR**: TT-B phụ thuộc hàm ngày hết giờ (câu 1); nếu chưa có thì làm TT-A, TT-C trước.

## Không làm trong đợt này
Tab Tình hình học tập (hiện mờ, chưa dùng); phiếu chuyển phí (xem BH, theo R-V2-25 vẫn qua ticket Đề nghị).

## Tái tục Toán lớp chung theo em (migration 963, Q-133, anh chốt 22/12)
- **Đơn vị phiếu:**
  - Toán lớp chung (lớp môn DAI, HINH, TOAN, không phải kèm riêng; `app.is_math_group_class`) có MỘT phiếu đang mở mỗi em (`upsale_ticket.unit_code = 'TOAN_CHUNG'`, chỉ mục `upsale_ticket_math_open_uq`), kể cả em Mix hai nhóm, kể cả lớp ở cơ sở khác.
  - Môn khác và lớp kèm riêng giữ phiếu theo (em, lớp).
  - Phiếu cũ giữ đơn vị LOP. Em còn phiếu theo lớp đang mở ở một lớp Toán chung thì chưa sinh phiếu theo em.
- **Bảng `app.upsale_ticket_class`:** các lớp của phiếu Toán (giờ còn, ngày hết từng lớp; `is_active = false` khi em rời lớp).
  - `upsale_ticket.class_id` là lớp đại diện (lớp hết sớm hơn).
  - Giờ, ngày của phiếu là tổng giờ (cộng theo ghi danh, không cộng trùng) và ngày hết sớm nhất.
  - Phiếu thuộc cơ sở tiếp nhận học sinh.
- **Hàm:**
  - `app.upsale_math_agg` (số theo em);
  - `app.upsale_math_refresh` (đóng khi dừng học; đồng bộ lớp, gồm chuyển lớp);
  - `app.upsale_math_generate` (sinh khi TỔNG giờ ≤ ngưỡng giờ, hoặc lớp hết sớm hơn còn ≤ ngưỡng ngày);
  - `app.create_upsale_math_ticket` (tạo tay qua `app.create_upsale_ticket`).
  - `app.generate_upsale_tickets` gọi refresh và generate; phần theo lớp bỏ qua lớp Toán chung.
- **Kết quả:**
  - Theo em (`app.bckd_e_tickets`): L8 là Chốt khi đơn đã duyệt có ít nhất một dòng Toán lớp chung (`app.upsale_has_math_line`); đơn chỉ có môn khác thì Mất.
  - Cột `partial` («Một phần») khi còn lớp đang học chưa được đơn phủ (`app.upsale_class_renewed`: dòng đúng lớp, cùng môn, hoặc môn Toán).
  - Chiều khối của phiếu Toán theo khối học sinh (mig 950).
- **Báo cáo:**
  - M09, M11, M12, đến hạn: đếm theo phiếu (= em). Em chưa có phiếu đến hạn đếm một dòng mỗi em (`app.bckd_e_due`).
  - M10: thêm `partial` (trong đó N em một phần).
  - Theo lớp (M17, bảng lớp): `app.bckd_e_ticket_classes`, kết quả từng lớp, lọc theo cơ sở của lớp.
- **Chưa làm (PR b):** giao diện hồ sơ phiếu (bảng Các lớp), danh sách CSKH, Sắp hết giờ (cột lớp «8A1-Đ, 8A1-H»); đối chiếu tái tục theo tháng (`app.upsale_reconcile_base`) và đơn từ phiếu (`app.create_order_from_upsale_ticket`) vẫn dùng lớp đại diện.
- **Kiểm thử:** `supabase/tests/database/963_tai_tuc_toan_theo_em.test.sql`; bài 415 đổi lớp thử sang môn Văn để giữ luật phiếu theo lớp.

### Phần b (migration 967, Chat 17:26 và 17:42 22/12)
- `app.upsale_has_math_line`, `app.upsale_class_renewed`: chỉ dòng gắn lớp Toán lớp chung, hoặc dòng gói Lớp chung (LC) môn Toán không gắn lớp, mới tính là gia hạn. Dòng gói kèm riêng (KR, VIP, VNN) không tính (tránh tỉ lệ tái tục cao giả).
- M10 theo chuyên cần: `app.bckd_e_ticket_attend` gộp chuyên cần mọi lớp đang học của phiếu Toán (Đại + Hình); phiếu theo lớp như cũ.
- `app.upsale_ticket_row`: cột Lớp của phiếu Toán là mọi lớp đang học («8A1-Đ, 8A1-H»), thêm `unit_code`. Danh sách CSKH và Sắp hết giờ dùng hàm này.
- `app.get_upsale_ticket`: thêm `classes` (từng lớp: mã, môn, cơ sở, giờ còn, ngày hết). Hồ sơ phiếu hiện từng lớp ở ô Lớp.
- `app.create_order_from_upsale_ticket`: dòng ghi danh nhận `class_id` là một lớp đang học của phiếu; lớp ngoài phiếu bị chặn `HMT_LOP_KHONG_THUOC_PHIEU`. Không gửi `class_id` thì dùng lớp đại diện như cũ.
- `app.upsale_reconcile_base`: Toán lớp chung đối chiếu một dòng mỗi em (lớp đại diện, tổng giờ, ngày sớm nhất, phiếu Toán theo em).
- Kiểm thử: `supabase/tests/database/967_tai_tuc_toan_theo_em_b.test.sql`.

## Migration 1086 (Q-183, 24/12/2026): ngưỡng giờ nhắc tái tục theo loại lớp và khối

- **Bốn tham số mới** (giá trị chung, ghi đè theo cơ sở, phân hệ BAN_HANG):
  - `renew_hours_private` = 10 (lớp riêng, loại LR);
  - `renew_hours_group_low` = 15 (lớp chung);
  - `renew_hours_group_high` = 20 (lớp chung khối cao);
  - `renew_group_high_grades` (TEXT) = `K08,K09,K10,K11,K12`.
  - Danh mục Khối là danh mục mở, nên nhóm khối cao là danh sách mã. Khối không có trong danh sách, hoặc lớp chưa có khối, dùng ngưỡng lớp chung.
- **Hàm:**
  - `app.renew_hours_threshold(cơ sở, loại lớp, khối)`: một chỗ trả ngưỡng.
  - `app.renew_hours_pick`: luật chọn thuần, để các hàm danh sách đọc tham số một lần mỗi cơ sở.
  - `app.renew_high_grades`, `app.renew_setting_raw`: đọc tham số không qua kiểm quyền (cổng Phụ huynh cần). Nội bộ, thu quyền.
- **Chỗ đổi** (vá thân đang chạy):
  - `expiring_enrollment_rows` (Sắp hết giờ, Group By);
  - `generate_upsale_tickets`, `upsale_math_generate` (tự sinh phiếu; Toán lớp chung: tổng giờ Đại + Hình theo em, ngưỡng lớp chung theo khối của lớp đại diện, Q-133);
  - `work_renewals` (Việc của tôi; phiếu không còn lớp thì dùng ngưỡng lớp chung);
  - `list_class_students` (cờ `below_threshold`);
  - `ph_hours_orders` (cổng Phụ huynh, qua `app.portal_low_hours_threshold_student`: ngưỡng cao nhất trong các lớp em đang học, vì giờ còn ở đó là tổng các ghi danh);
  - màn Sắp hết giờ: câu «Cách tính» hiện ba ngưỡng.
- `upsale_hours_left_threshold`: **ngừng đọc hẳn**, không làm giá trị dự phòng (Chat 11:00). Migration tự kiểm không còn hàm nào đọc. Ngưỡng ngày `upsale_days_left_threshold` giữ nguyên.
- Kiểm thử: `1086_nguong_tai_tuc_loai_lop_khoi.test.sql`. Bài 980 và 1001 ghi giá trị cho ba tham số mới cùng tham số cũ.

