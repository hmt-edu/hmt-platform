# TT-A Phiếu tái tục: nền dữ liệu và thao tác tay (migration 410)

Luật: R-GD-13 (spec 04), R-V2-25 chốt lại 18/11. Đề xuất chia PR: `tt-phieu-tai-tuc-de-xuat.md`.

| Hàm | Ai gọi | Việc |
|---|---|---|
| `app.create_upsale_ticket(student, class, note)` | Quyền UPSALE · Tạo ở cơ sở của lớp | Tạo phiếu tay (TT-03), L1B; học sinh phải đang học ở lớp; tối đa một phiếu đang mở cho mỗi (học sinh, lớp). Lỗi: `HMT_HOC_SINH_KHONG_O_LOP`, `HMT_DA_CO_PHIEU_TAI_TUC` |
| `app.assign_upsale_ticket(id, owner)` | UPSALE · Giao việc | Giao người phụ trách (cùng cơ sở); phiếu L5, L8 không giao |
| `app.change_upsale_stage(id, to, reason, note)` | UPSALE · Sửa | Đổi tay giữa L1..L4, sang L6 hoặc L5 (bắt buộc lý do `RENEWAL_LOST_REASON`, «Khác» cần ghi chú). L7, L8 do hàm báo giá, đơn (TT-D). Lỗi: `HMT_GIAI_DOAN_KHONG_HOP_LE`, `HMT_PHIEU_KHONG_DOI_TAY`, `HMT_LY_DO_THIEU` |
| `app.update_upsale_notes(id, goal, roadmap)` | UPSALE · Sửa | Sửa hai ô tự do, nhật ký ghi tên ô đổi |
| `app.issue_upsale_code()` | Nội bộ | Cấp mã `TT` + 6 số (không mở cho người dùng) |

Bảng: `app.upsale_ticket`, `app.upsale_ticket_event` (chỉ thêm). RLS đọc theo quyền UPSALE · Xem (toàn hệ thống hoặc cơ sở của người xem). Ghi chỉ qua hàm. Chưa có: tự sinh theo ngưỡng (TT-B), danh sách, Kanban, bản ghi (TT-C, TT-D), đối chiếu (TT-E).

## TT-C (migration 414): đọc danh sách, Kanban, tạo theo mã ghi danh

| Hàm | Ai gọi | Việc |
|---|---|---|
| `app.list_upsale_tickets(bộ lọc, số dòng, bỏ qua)` | Người có quyền UPSALE · Xem (RLS lọc) | Danh sách phân trang ở máy chủ. Lọc: `stage_code`, `branch_id`, `owner` (mine, unassigned), `campaign_month` (YYYY-MM theo ngày hết giờ dự kiến), `risk`, `q` |
| `app.upsale_board(bộ lọc, số dòng mỗi cột)` | như trên | Kanban L1..L8 một lần gọi |
| `app.preview_upsale_enrollment(mã ghi danh)` | UPSALE · Tạo | Xem học sinh, lớp, số ghi danh, phiếu đang mở trước khi tạo |
| `app.create_upsale_ticket_from_enrollment(mã ghi danh, ghi chú)` | UPSALE · Tạo | Hộp «Tạo phiếu tái tục thủ công» (TT-03): tìm (học sinh, lớp) từ ghi danh rồi dùng `create_upsale_ticket` |
| `app.list_upsale_assignees(phiếu)` | UPSALE · Giao việc | Người nhận giao của cơ sở phiếu |

Nhãn «Tái tục MM/YYYY» tính từ ngày hết giờ dự kiến, không có bản ghi chiến dịch. Giao diện: `src/pages/tai-tuc/` (danh sách, Kanban, hộp Tạo, hộp Giao); bản ghi TT-02 làm ở TT-D.

## TT-B (migration 415): tự sinh và đối soát

- `app.upsale_candidates()` (nội bộ, KHÔNG mở cho người dùng): mỗi (học sinh, lớp) có ghi danh còn hiệu lực (Đã xếp lớp, Đang học) kèm giờ còn, `expected_end_date`, `risk_flag`. Cùng cách tính với GD-07: hết giờ dự kiến = hôm nay + giờ còn / giờ học mỗi tuần của lớp × 7 ngày. **Báo cáo TT-04 (Code F) gọi hàm này từ hàm security definer của mình** để lấy «ngày hết giờ dự kiến».
- `app.generate_upsale_tickets()`: cron hoặc Admin (hai bước). Chỉ cơ sở bật `upsale_auto_generate_enabled` (tắt mặc định) và công tắc Bán hàng. Đối soát: dừng học đóng phiếu (L5, lý do Khác kèm ghi chú «Học sinh đã dừng học»), chuyển lớp chuyển phiếu; cập nhật giờ còn, ngày hết giờ, cờ rủi ro của phiếu mở L1..L4; sinh phiếu L1A cho cặp chạm ngưỡng giờ hoặc ngày, chưa có phiếu mở, chưa từng L5 (R-GD-13). Bảo lưu: không sinh.
- `app.sync_upsale_cron()`: đăng ký lịch 02:00 giờ Việt Nam. **Không tự chạy trong migration; chờ anh duyệt đăng ký.**
- Tham số mới: `upsale_auto_generate_enabled` (tắt), `absence_risk_window_days` (30).
- Sửa theo nhắc của Chat 12:25, 12:35: `create_upsale_ticket` kiểm học sinh cùng cơ sở với lớp (`HMT_HOC_SINH_KHAC_CO_SO`); `preview_upsale_enrollment` kiểm quyền trước, mã ở cơ sở ngoài phạm vi báo như mã không có.

## TT-D1 (migration 416): bản ghi TT-02

`app.get_upsale_ticket(phiếu)` trả một lần: phiếu, phụ huynh, học sinh, lớp và giáo viên lớp, ghi danh liên quan kèm giờ còn, giờ đã mua và đã học, số buổi vắng trong `absence_risk_window_days` ngày, sự kiện, và `actions` (giao, doi_giai_doan, sua_ghi_chu theo quyền người gọi). Màn `/crm/tai-tuc/:id` (K06): thanh giai đoạn chỉ đọc, nút «Chuyển giai đoạn» (L5 bắt buộc lý do), «Giao», hai ô tự do + Lưu, tab Giờ học, Báo giá và đơn (chưa có), Tình hình học tập (chưa dùng).

**Chưa làm, cần Chat/anh quyết (ghi ở PR):**
1. **Email, Zalo phụ huynh**: spec nói lấy từ hồ sơ phụ huynh nhưng bảng `app.parent` chưa có cột email, Zalo: màn hiện «—». Cần quyết thêm cột ở hồ sơ phụ huynh (việc của Khách hàng).
2. **Deadline, Stage Deadline, Next Activity, Assign Date, Nhân sự hỗ trợ, Lần liên hệ gần nhất** (khối «Xem thêm (6 trường)» của canvas): chưa có luật và cột; không làm.
3. **Ghi chú tự do (Chatter) và lịch hẹn của phiếu**: cần đăng ký loại ghi chú `UPSALE` ở `note_target` và sửa `can_see_note_target` (hàm dùng chung nhiều PR); dòng thời gian hiện chỉ có sự kiện nghiệp vụ. Nút «Thêm lịch hẹn» chưa có.
4. **TT-D2 (đề xuất, chưa làm, dính tiền):** «Tạo báo giá», «Tạo đơn» từ phiếu ở L6, L7A, L7B, L8A. Bảng `app.quotation` đã có `renewal_ticket_id`, nhưng `sales_order` và hàm tính dòng (`order_write_priced_lines`) đang lấy học sinh từ cơ hội (`prospect_student`); đơn từ phiếu cần dòng gắn `student_id`, lớp và hình thức học giữ như ghi danh cũ (R-GD-13), cùng móc đơn đóng đủ thì phiếu sang L8A. Xin Chat duyệt thiết kế trước khi viết.

## TT-D2a (migration 417): tạo đơn từ phiếu tái tục

- `app.create_order_from_upsale_ticket(phiếu, dòng, điều khoản, ngày vào lớp)`: cần **cả hai** quyền Đơn hàng · Tạo và Phiếu tái tục · Sửa (Chat 13:20, mỗi bước kiểm riêng), một giao dịch: đơn Nháp (gốc là phiếu, không cơ hội), dòng gắn học sinh và lớp CỦA PHIẾU (không nhận từ đầu vào), hình thức học giữ như ghi danh cũ, giá `price_line` như đơn thường, điều khoản, phiếu L6 → L7B. Chặn: phiếu chưa L6 (`HMT_PHIEU_CHUA_DONG_Y`), đã có đơn đang sống (`HMT_PHIEU_DA_CO_DON`), học sinh không còn học ở lớp (`HMT_HOC_SINH_KHONG_O_LOP`), ngày vào lớp không phải buổi của lớp (`HMT_NGAY_VAO_LOP_SAI`; mặc định lấy buổi sắp tới gần nhất).
- `app.list_upsale_orders(phiếu)`: đơn của phiếu cho tab «Báo giá và đơn».
- `app.reconcile_upsale_orders()`: đơn Đã duyệt đã thu đủ thì phiếu sang L8A; mọi đơn Huỷ thì về L6. Chạy cùng lịch đêm (`sync_upsale_cron` nay lên lịch cả hai việc; vẫn chờ anh duyệt đăng ký).
- Ghi danh mới: hàm sẵn có `create_enrollments_for_order` đã xếp thẳng vào lớp của phiếu (pgTAP chứng minh), không vào hàng chờ xếp lớp.
- **Chưa làm:** hộp «Tạo đơn» trên màn TT-02 (chọn gói), báo giá từ phiếu (bảng báo giá còn bắt buộc cơ hội), sửa đơn Nháp từ phiếu bằng `save_order`.

## TT-D2b (migration 418): hộp «Tạo đơn» ở TT-02

`app.list_upsale_order_options(phiếu)` (chỉ đọc; cần cả Đơn hàng · Tạo và Phiếu tái tục · Sửa) trả gói bán được cho lớp (đúng môn, tính theo giờ, có giá hôm nay), hình thức học giữ như ghi danh cũ, điều khoản thanh toán đang dùng, các buổi sắp tới của lớp. Màn TT-02 ở L6 có nút «Tạo đơn» (hộp: gói, số giờ, ngày vào lớp, điều khoản); tạo xong mở trang đơn Nháp; tab «Báo giá và đơn» liệt kê đơn của phiếu. Giá chỉ để xem; tiền tính ở máy chủ. Báo giá từ phiếu: chưa làm (chờ Chat chốt).

## C-27-10 (migration 707, anh chốt 27/11): báo giá và đơn từ phiếu ở mọi giai đoạn

Phần này thay các câu ở trên về «chỉ L6», «một đơn đang sống» và đối soát tự chuyển giai đoạn.

- `app.quotation` có đúng một trong `opportunity_id` và `upsale_ticket_id`; cơ sở, phụ huynh lấy từ phiếu; mọi dòng là em của phiếu.
- `save_quotation(null, mã, dòng)`, `preview_quotation_lines`, `list_sellable_packages`, `list_applicable_discount_policies`, `list_applicable_gift_policies`: tham số `p_opportunity_id` nhận mã cơ hội HOẶC mã phiếu.
- Quyền trên phiếu: Báo giá (hoặc Đơn hàng) như cũ và Phiếu tái tục · Sửa.
- `create_order_from_quotation` cho báo giá của phiếu: đơn gắn phiếu và lớp, không đòi cơ hội ở L8.
- `create_order_from_upsale_ticket`: mọi giai đoạn, không giới hạn số đơn, không đổi giai đoạn.
- Bỏ `reconcile_upsale_orders`; lịch đêm chỉ còn sinh phiếu. Giai đoạn đổi bằng tay.
- Sửa báo giá Nháp của phiếu cũng cần Phiếu tái tục · Sửa.
- Giao diện: TT-02 có «Tạo báo giá», «Tạo đơn» theo `actions` của `get_upsale_ticket` ở mọi giai đoạn; form báo giá dùng chung (`/crm/bao-gia/tao?phieu=`), học sinh là em của phiếu; tab «Báo giá và đơn» và banner đọc theo số đếm thật.
- `change_upsale_stage(phiếu, giai đoạn, lý do, ghi chú, nhóm con)`: đổi tay giữa mọi giai đoạn L1 đến L8. L5 bắt lý do; L7 chọn L7A hoặc L7B; L8 là L8A; vào L5, L8 ghi ngày đóng, rời ra thì bỏ; mở lại bị chặn nếu (học sinh, lớp) đã có phiếu mở khác.

## Cập nhật 28/11/2026 (migration 708, 709)

- `app.upsale_ticket_live(phiếu)`: giờ còn, ngày hết giờ dự kiến tính lúc đọc (R-GD-13); danh sách, Kanban, bản ghi dùng số này. Lọc, sắp xếp vẫn theo cột đã ghi.
- `app.get_upsale_ticket` gọi thêm `upsale_hours_info`, `upsale_last_purchase`, `upsale_class_info`, `upsale_contact_info` (hàm nội bộ).
- Trưởng cơ sở có Phiếu tái tục · Sửa ở cơ sở mình (709): chuyển giai đoạn, ghi chú; tạo báo giá, đơn khi có thêm quyền Báo giá · Tạo, Đơn hàng · Tạo.
- `app.parent.email` (709): không bắt buộc, chữ thường; sửa bằng `app.update_parent` (lỗi `HMT_EMAIL_SAI`).

## Cập nhật 28/11/2026 (migration 710)

- `app.upsale_live(các phiếu)`: giờ còn, ngày hết giờ dự kiến tính một lượt; bản ghi, danh sách, bộ lọc Campaign, sắp xếp, Group By dùng chung. `upsale_ticket_live` gọi lại hàm này. Màn Đối chiếu vẫn theo cột đã ghi.
- Dòng danh sách, Kanban, bản ghi trả thêm `parent_name`, `subject_code`, `last_contact` (`app.upsale_row_extra`).
- `get_upsale_ticket`: mỗi ghi danh có `subject_code`, `expected_end_date` (trừ lần lượt theo R-GIO-04); `last_review` = nhận xét giáo viên gần nhất ở buổi đã Hoàn thành mà người xem được thấy. `list_upsale_orders` trả `paid_amount`.

## Cập nhật 28/11/2026 (migration 712, C-27-18)

- `create_order_from_upsale_ticket`, `create_order_from_quotation` (báo giá của phiếu): chỉ khi phiếu ở L8, không giới hạn số đơn (lỗi `HMT_PHIEU_CHUA_O_L8`, R-GD-13). `actions` chỉ có `tao_don` ở L8; `tao_bao_gia` mọi giai đoạn.
- Ngày dự kiến hết giờ theo lịch buổi thật: `app.class_schedule` (buổi từ hôm nay, Nháp hoặc Chốt lịch, loại buổi trừ giờ). Dùng cho `upsale_live`, `upsale_candidates`, `app.enrollment_expected_end` (trang Ghi danh, ghi danh trên phiếu).
- Chưa có lớp, hết giờ, hoặc lịch đã sinh không đủ học hết số giờ còn: để trống.
- Tab Tái tục ở hồ sơ phụ huynh, học sinh trả giờ còn, ngày hết giờ tính lúc đọc.

## Cập nhật 28/11/2026 (migration 713, C-27-20, 20b)

- Bộ giai đoạn, giai đoạn con theo `docs/spec/06` mục 1.4.
- `app.upsale_is_closed(giai đoạn, giai đoạn con)`: kết thúc khi L5 hoặc L8C; `closed_at` đặt đúng hai trường hợp đó. «Phiếu đang mở» ở mọi hàm và chỉ mục = `closed_at` rỗng.
- `change_upsale_stage`: giai đoạn con bắt buộc, thuộc giai đoạn đích; L5 không bắt lý do danh mục. L8 không chọn giai đoạn con.
- L8 theo tiến độ đơn (20d): `app.upsale_l8_substage` (không đơn còn sống L8A, mọi đơn đã duyệt L8C, còn lại L8B); trigger `sales_order_upsale_l8` gọi `app.upsale_sync_l8` trong cùng giao dịch, chỉ đi tới, ghi «Hệ thống chuyển L8B» hoặc L8C.
- Dữ liệu cũ: giai đoạn con rỗng hoặc sai thì lấy con đầu; L5 theo lý do cũ (HOC_PHI L5A, LICH_HOC L5B, CHUYEN_NHA L5C, CHAT_LUONG L5D, DU_MUC_TIEU L5E, HOC_NOI_KHAC L5F, còn lại L5G); L8 cũ thành L8C, giữ đóng (29/11). L7 còn L7A đến L7C.
- `list_orders`, `order_group_counts` nhận bộ lọc `upsale_ticket_id` (đơn của một phiếu).

## A-1205-06 · «Quay xe» L5 → L6 giữ lý do (migration 800, RS-1205-04 mục 5)
- `app.change_upsale_stage` (chép bản 713, chỉ thêm hai luật): **rời L5 «Không tái tục» bắt buộc ghi chú** (lỗi `HMT_THIEU_GHI_CHU`, giao diện khoá nút tới khi nhập); và **dòng nhật ký đổi giai đoạn nhiều dòng**: giai đoạn con cũ → mới, lý do không tái tục (khi vào L5), khi rời L5 thì ghi lại lý do và ghi chú lúc không tái tục (phiếu vẫn bỏ hai trường này), rồi ghi chú vừa nhập.
- Dòng thời gian của phiếu tái tục mở sẵn «Tất cả» (Chatter có prop tuỳ chọn `initialFilter`, các màn khác vẫn mở «Ghi chú»), mỗi dòng nhật ký hiện thành một hàng.
- Kiểm thử: `707_tai_tuc_bao_gia_don.test.sql` (thêm 6 bài: chặn thiếu ghi chú, ghi chú trống, nhật ký vào L5 và quay xe); fixture ở 707, 717 đang đi thẳng từ L5 sang L8 nay có ghi chú.

## Mig 983: lọc «Đang mở», Môn theo lớp (Soi UX CSKH Lô 9, 22/12/2026)
- `app.upsale_filtered` (chép bản 710): khoá lọc `open` = true chỉ lấy phiếu chưa kết thúc (`closed_at` rỗng, định nghĩa của mig 713: L5 và L8C có `closed_at`). Dùng chung cho danh sách, Kanban, Group By.
- `app.upsale_enrollments` (chép bản 712): Môn lấy theo lớp trước, ghi danh sau, để bản ghi phiếu khớp dòng danh sách (`app.upsale_row_extra`, mig 710).
- Giao diện TT-01: cột Phụ huynh, Môn, Liên hệ gần nhất hiện dữ liệu có sẵn từ mig 710 (trước đây luôn «—»); lọc nhanh «Tình trạng: Đang mở».
- Kiểm thử: `983_tai_tuc_dang_mo_mon_theo_lop`.

## Mig 1042: hết giờ dự kiến của phiếu khi lịch chưa đủ (Soi UX CSKH vòng hai, 23/12/2026)
- `app.upsale_live` (vá thân bản 863): lịch buổi đã sinh đủ giờ còn thì lấy ngày buổi đó; chưa đủ thì ước tính theo Time Table của lớp (`app.class_timetable_end`, như mig 980); không có cả hai thì trống. Dùng cho danh sách TT-01, Kanban, hồ sơ TT-02, lọc và nhóm theo tháng (Campaign).
- Đợt quét sinh phiếu (`app.upsale_candidates`, ngưỡng `upsale_days_left_threshold`) **không đổi**: vẫn chỉ theo lịch buổi thật (Chat chọn phương án chỉ đọc, 13:33).
- Giao diện: còn 0 giờ thì ô «Hết giờ dự kiến» ghi «Đã hết giờ» thay ô trống.
- Kiểm thử: `1042_tai_tuc_het_gio_cong_no_sdt`.
