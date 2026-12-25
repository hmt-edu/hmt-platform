# Tuyển sinh (P3): dữ liệu, hàm, quyền

Đặc tả: `docs/design/dac-ta/P3-tuyen-sinh.md`. Luật: `docs/spec/04` mục 1 (R-CRM-01…23). Gói thiết kế: `design/hmt-p3/`.
Kiểm thử: `supabase/tests/database/017_ts_lead_lich_hen.test.sql` (P3b1). File này cập nhật theo từng PR của P3.

## Ba ô nguồn trên màn (30/11, A-30-25, migration 759)
Nhãn: **Source** (`source_type_code`), **Channel** (`source_code`), **Medium** (`channel_code`); xem spec 06 mục 1.1. Form tạo, sửa Lead, tạo Cơ hội và giá trị mặc định khi nhập Lead: Source lọc Channel, Channel lọc Medium; đổi ô trên thì xoá ô dưới; Channel có Medium thì bắt buộc chọn. Mục cha đã Ngừng thì mục con không chọn được (kể cả khi ghép từ file ở hộp nhập Lead); bản ghi cũ vẫn hiện giá trị đã lưu. `source_type_code` gửi lên hàm lấy theo Channel đã chọn.

Migration 759: «Ban Giám Đốc» thành Channel của Marketing; lead, cơ hội cũ đổi `source_type_code` sang MARKETING; loại cũ Ngừng; hàm nạp cơ hội không còn suy "BGĐ" thành loại riêng.

## P3b1: nền, lead, lịch hẹn (migration `20261017000023` … `025`)

### Bảng
| Bảng | Ý chính |
|---|---|
| `app.campaign` | Chiến dịch marketing (tên không trùng, từ ngày, đến ngày). Màn quản lý CH-08 làm sau |
| `app.parent`, `app.student` | Phụ huynh, học sinh tối giản; tạo khi bấm "Tạo cơ hội" (P3b2). Mã PH, HS cấp bằng `app.issue_person_code` |
| `app.lead` | Mã `LD` + 6 số cấp lúc Lưu; thông tin phụ huynh, học sinh dạng chữ; nguồn 3 cấp (danh mục 9); giai đoạn C1–C4 + nhóm con; `record_status` Đang dùng / Đã gộp; `next_appointment_at` do trigger tự tính |
| `app.appointment` | Gắn **đúng một** hồ sơ (hiện chỉ lead; P3b2 thêm cơ hội, phiếu); trạng thái Chưa làm / Hoàn thành / Huỷ; lý do huỷ (danh mục 34) |

Mọi bảng: RLS bật, đọc theo ma trận quyền (phạm vi toàn hệ thống hoặc đúng cơ sở), ghi chỉ qua hàm, nhật ký, không xoá cứng.
Chính sách dùng `(select app.permission_scope(...))` để tính một lần. Ghi chú và lịch sử gắn được vào `LEAD`.

### Danh mục, mã, tham số
- L5Q (nhóm con cơ hội), lý do huỷ test "Trung tâm không xếp được lịch test" (nối L5Q) và "Tạo phiếu sai" (không nối),
  danh mục 34 `APPOINTMENT_CANCEL_REASON`; phiếu: "Chờ giáo viên chấm", bỏ "Từ chối".
- Mã `LD`, `CO`, `PKT` (6 số, toàn hệ thống): `app.issue_crm_code` (hàm nội bộ, giao diện không gọi).
- Tham số: `test_reminder_time_minutes` (1020 = 17:00), `test_reminder_short_window_hours` (24), `test_reminder_short_lead_hours` (2),
  `lead_import_max_rows` (500), `list_page_size_default` (50), `list_page_size_max` (100). Giá trị chung, không ghi đè theo cơ sở.

### Hàm
| Hàm | Làm gì | Quyền | Luật |
|---|---|---|---|
| `app.find_duplicate_contacts(SĐT)` | Lead và phụ huynh trùng số; hồ sơ ngoài phạm vi chỉ lộ mã và cơ sở | Lead · Tạo | TS-03, TS-14 |
| `app.create_lead(dữ liệu, xác nhận trùng, phụ huynh)` | Tạo lead C1, cấp mã LD; trùng SĐT cần xác nhận lần hai, hoặc gắn vào phụ huynh có sẵn | Lead · Tạo (cơ sở); giao người khác cần Giao việc | R-CRM-01, 19 |
| `app.update_lead(id, dữ liệu, xác nhận trùng)` | Sửa các ô thông tin; bản "Đã gộp" chỉ đọc | Lead · Sửa | R-CRM-22 |
| `app.change_lead_stage(id, giai đoạn, nhóm con, giai đoạn mong đợi, nhóm con mong đợi)` | Đổi giai đoạn lead tự do hai chiều; C4D chỉ hệ thống; sang C2, C3, C4 bắt buộc chọn nhóm con, thiếu thì `HMT_THIEU_NHOM_CON` (migration 049, bài kiểm 041) | Lead · Sửa | R-CRM-09, R-CRM-41. Mig 938: hai tham số mong đợi (tuỳ chọn) dùng cho nút Hoàn tác trên toast; lead đã khác trạng thái thao tác vừa đặt thì `HMT_HOAN_TAC_DA_DOI` |
| `app.assign_owner('LEAD', ids, người)` | Giao người phụ trách (tối đa `list_page_size_max` bản ghi), cùng cơ sở | Lead · Giao việc | TS-05 |
| `app.create_appointment(...)` | Tạo lịch hẹn gắn lead; không có lịch mồ côi | Lịch hẹn · Tạo | R-CRM-04 |
| `app.reschedule_appointment`, `complete_appointment`, `cancel_appointment`, `reopen_appointment` | Dời (chỉ Chưa làm); Hoàn thành bấm một lần; Huỷ bắt buộc lý do danh mục 34 ("Khác" bắt ghi chú); Mở lại về Chưa làm. Không đổi giai đoạn, không tạo việc, không gửi thông báo | Sửa (dời, hoàn thành, mở lại), Huỷ (huỷ) | R-CRM-04, R-HT-04 |
| `app.list_leads(bộ lọc, sắp xếp, cỡ trang, bắt đầu)` | Danh sách phân trang ở DB, trả `{total, rows}` chỉ các cột màn hiện | Lead · Xem | CLAUDE.md Hiệu năng |
| `app.list_appointments(...)`, `app.appointment_overdue_count(mốc, của tôi)` | Như trên cho lịch hẹn; dải nhắc "Quá hạn" | Lịch hẹn · Xem | |

`list_leads`, `list_appointments` là `security definer` có chủ ý: dưới RLS, toán tử LIKE không "leakproof" nên chỉ mục
trigram không dùng được cho ô tìm kiếm (đo: quét cả bảng). Hàm tự áp đúng luật của chính sách đọc, lấy phạm vi từ
`app.permission_scope` (một nơi duy nhất).

### Khoá nhóm con
C4D khoá từ PR 6a. Các nhóm con còn lại khoá **cùng hàm dùng chúng**: L5A, L5B, L5P, L5C…L5Q, L6A, L8A, L8B, L8C ở P3b2 (đổi giai đoạn
cơ hội, tính lại L5/L6, R-CRM-15, 16, 17); L7A, L7B, L8A của giai đoạn phiếu tái tục khi viết hàm tái tục.

### Hiệu năng (đo trên `supabase/seed-lon.sql`: 50.000 lead, 30.000 phụ huynh, 100.000 lịch hẹn)
Mọi lệnh dưới 20 ms trừ lúc đếm tổng. Chi tiết EXPLAIN nằm trong mô tả PR P3b1. Chỉ mục có lý do ghi ngay trong migration `024`.

### Lưu ý về phạm vi quyền (cần xử lý sau)
Các hàm và chính sách đọc hiện coi mọi phạm vi khác "toàn hệ thống" là "cùng cơ sở" (như `app.can_see_branch`: phạm vi `CUA_TOI`, `DUOC_PHAN_CONG`,
`CHINH_MINH` đều so cơ sở). Hiện chưa sao vì các vai trò dùng phân hệ Tuyển sinh chỉ có phạm vi toàn hệ thống hoặc cơ sở mình. Khi có vai trò dùng
phạm vi **được phân công** (giáo viên chấm phiếu kiểm tra, P3e) cần tính riêng: phiếu mà người đó là giáo viên chấm hoặc người phụ trách.

## P3b2a: cơ hội (migration `20261018000028`)
Kiểm thử: `supabase/tests/database/020_co_hoi.test.sql` (134 bài). Luật: R-CRM-01, 02, 03, 09, 13, 14, 16, 23, 26, 27, 28, 34, 35.

### Bảng
| Bảng | Ý chính |
|---|---|
| `app.opportunity` | Mã `CO` + 6 số cấp lúc Lưu; lead gốc, phụ huynh, cơ sở, người phụ trách, người hỗ trợ, nguồn (chép từ lead), giai đoạn L1–L8 + nhóm con, lý do bỏ qua test (danh mục 33), `record_status` Đang dùng / Đã gộp (hàm gộp ở P3b3), `next_appointment_at` do trigger tính, ô tìm kiếm do trigger giữ (đổi theo khi phụ huynh đổi tên, SĐT). Thông tin học sinh giữ dạng chữ; `student_id` gắn khi có hồ sơ học sinh (phiếu kiểm tra, duyệt đơn: R-CRM-27) |
| `app.appointment` | Thêm `opportunity_id`; ràng buộc "đúng một hồ sơ" gồm lead hoặc cơ hội (phiếu thêm ở P3b2b); trigger tính lịch kế tiếp cho cả cơ hội |

Chặn ngay ở bảng (trigger): giai đoạn không lùi (R-CRM-02, trừ người chạy migration), từ L5 bắt tên và năm sinh học sinh (R-CRM-03), nguồn, kênh, nhóm con đúng cấp, không ghi cơ sở văn phòng.

### Hàm
| Hàm | Làm gì | Quyền | Luật |
|---|---|---|---|
| `app.create_opportunity(lead, dữ liệu, xác nhận)` | Lead đã có cơ hội thì chặn kèm mã (`HMT_LEAD_DA_CO_CO_HOI`), xác nhận lần hai mới tạo thêm; lead phải ở nhóm con C4C (hoặc C4D, đã tạo rồi) mới tạo được, chưa đủ thì chặn `HMT_LEAD_CHUA_DU_DIEU_KIEN` (migration 048, luật R-CRM-40 ở #90). Tìm hoặc tạo phụ huynh, cấp mã CO, giai đoạn đầu L1, đưa lead về C4D | Cơ hội · Tạo, Lead · Xem (cơ sở); giao người khác cần Giao việc | R-CRM-01, 09, 19, 27 |
| `app.update_opportunity(id, dữ liệu)` | Sửa nhu cầu, học sinh, người hỗ trợ. Đã có hồ sơ học sinh thì sửa luôn hồ sơ đó (cần Học sinh · Sửa ở cơ sở của hồ sơ) | Cơ hội · Sửa | R-CRM-03, 26, 27 |
| `app.change_opportunity_stage(id, giai đoạn, nhóm con, lý do bỏ qua, ghi chú, xác nhận L8)` | Chỉ đi tới; từ L5 bắt học sinh; người dùng không bấm L6; vào L5 hệ thống gắn nhóm con; sang L7, L8: chặn phiếu dang dở, không có phiếu hoàn thành bắt lý do bỏ qua test; sang L8 chỉ bắt xác nhận, nhóm con do hệ thống đặt theo đơn (migration 789, 05/12; nhóm con gửi lên bị bỏ qua). Cùng giai đoạn (R-CRM-35): đổi nhóm con được, cả lùi, trừ đổi tay nhóm con L8 (`HMT_NHOM_CON_L8_HE_THONG`), đổi tay nhóm con L5, chọn lại L6A; ở L6 người dùng chọn L6B…L6F (R-CRM-34) | Cơ hội · Sửa | R-CRM-02, 03, 12, 13, 14, 15, 16, 17 |
| `app.set_opportunity_l8d(id, ngày chốt, ghi chú)` | Mig 850 (13/12): sale chọn tay nhóm con L8D «Đã chốt – đơn trên Sheet». Chỉ khi cơ hội ở L8 (`HMT_L8D_CHUA_O_L8`), cơ sở bật tham số `opp_l8_external_order_enabled` mặc định tắt (`HMT_L8D_TAT`), chưa có đơn còn sống (`HMT_L8D_DA_CO_DON`), có ngày chốt không ở tương lai (`HMT_L8D_THIEU_NGAY`, `HMT_L8D_NGAY_TUONG_LAI`); lưu `external_order_closed_on`, ghi «Chọn L8D». Có đơn gắn cơ hội thì L8D bị thay bằng L8B, L8C (trigger đơn hàng, chỉ đi tới); nạp đơn đầu kỳ cho em của cơ hội L8D thì chuyển L8C | Cơ hội · Sửa | R-CRM-17 (ngoại lệ L8D) |
| `app.opp_l8_substage(cơ hội)`, `app.opp_sync_l8(cơ hội)`, trigger `sales_order_opp_l8` (migration 789, C-1205-02, R-CRM-17 sửa 05/12) | Nhóm con L8 của cơ hội theo tiến độ đơn: không đơn còn sống L8A, mọi đơn còn sống đã duyệt L8C, còn lại L8B; không xét tiền. Trigger gọi đồng bộ sau tạo đơn, đổi trạng thái, gắn cơ hội; chỉ đi tới; ghi «Hệ thống chuyển L8B/L8C». Nội bộ, người dùng không gọi. Dữ liệu cũ tính lại ngay trong migration. `app.approve_receipt_accounting` bỏ khối tự lên L8C theo tiền. |
| `app.assign_owner('OPPORTUNITY', ids, người)` | Mở rộng hàm có sẵn cho cơ hội | Cơ hội · Giao việc | TS-05 |
| `app.assign_with_stage(loại, ids, người, stage, sub-stage, xác nhận L8)` (mig 894, việc 7.3 18/12) | Hộp Giao: giao kèm Stage, Sub-stage (không bắt buộc), lead và cơ hội, một hoặc hàng loạt. Mỗi bản ghi gọi đúng `app.assign_owner` rồi `app.change_opportunity_stage` / `app.change_lead_stage` (mọi luật chuyển giai đoạn giữ nguyên). Một bản ghi: báo lỗi. Hàng loạt: bản không qua luật bỏ qua cả bản (không giao, không đổi), trả `{assigned, skipped:[{code, reason}]}`. Không chọn Stage (mig 898): chỉ giao người phụ trách, hàng loạt cũng bỏ qua từng bản không qua luật (ví dụ cơ hội đã gộp), không từ chối cả lô. Cơ hội đang dừng chăm sóc: giao người được, kèm Stage thì bị bỏ qua. Hàm con `app.assign_apply_stage` không cấp cho giao diện. Kiểm thử `894_giao_kem_giai_doan.test.sql`, `898_giao_lo_bo_qua_tung_ban.test.sql` | Lead/Cơ hội · Giao việc (+ Sửa khi đổi giai đoạn) | TS-05 |
| `app.create_appointment(lead, …, cơ hội)` | Thêm tham số cuối `p_opportunity_id`; đúng một trong lead, cơ hội | Lịch hẹn · Tạo | R-CRM-04 |
| `app.list_opportunities(...)`, `app.opportunity_board(bộ lọc, số thẻ)` | Danh sách phân trang; Kanban L1–L8 một lần gọi (tổng mỗi cột + N thẻ mới nhất, N theo tham số `kanban_cards_per_column`) | Cơ hội · Xem | CLAUDE.md Hiệu năng |
| `app.list_appointments(...)` | Thêm bộ lọc `opportunity_id`; cột `opportunity_id`, `record_code`, `record_label` | Lịch hẹn · Xem | |
| `app.list_appointments(...)` (037) | Thêm bộ lọc `q` (tên, SĐT, mã của lead hoặc cơ hội gắn) và `owner_id` (người phụ trách) cho màn Lịch hẹn TS-11 | Lịch hẹn · Xem | |
| `app.find_or_create_parent`, `app.find_or_create_student`, `app.normalize_person_name` | **Nội bộ** (giao diện không gọi). Phụ huynh khớp SĐT chuẩn hoá (cũ nhất nếu nhiều), không ghi đè tên; học sinh khớp phụ huynh + tên chuẩn hoá + năm sinh, cùng tên khác năm sinh là hai hồ sơ | | R-CRM-27, 28 |
| `app.opportunity_test_state`, `app.opportunity_l5_substage` | Trạng thái phiếu của cơ hội (dang dở, hoàn thành, huỷ) và nhóm con L5 theo phiếu; từ P3b2b dùng bảng phiếu thật | | R-CRM-12, 14, 15 |

### Chưa làm
R-CRM-16 phần chặn tạo đơn, R-CRM-17 (nhóm con L8 theo đơn, sửa 05/12 ở migration 789), R-CRM-18 (bỏ 05/12). Hàm gộp (R-CRM-22) ở P3b3.

### Khoá nhóm con
L5A, L5B, L5P, L5C…L5Q, L6A, L8A, L8B, L8C đã khoá. L7A, L7B của giai đoạn phiếu tái tục khoá khi viết hàm tái tục.

### Hiệu năng (đo trên `seed-lon`: 50.000 lead, 20.000 cơ hội)
Số đo và EXPLAIN nằm trong mô tả PR P3b2a. Sửa kèm: `list_leads` và `list_appointments` thêm `not materialized` cho CTE dùng hai lần (trước đó quét cả bảng rồi sắp xếp).

## P3b2b: phiếu kiểm tra (migration `20261018000030`)
Kiểm thử: `supabase/tests/database/022_phieu_kiem_tra.test.sql` (174 bài). Luật: R-CRM-05, 06, 10, 11, 12, 13, 14, 15, 21, 27. Màn: TS-15 (K4), TS-16 (K1, K2, K5), TS-17 (K3), dựng ở P3e.

### Bảng
| Bảng | Ý chính |
|---|---|
| `app.student_test` | Mã `PKT` cấp lúc Lưu. Cơ hội, học sinh (tìm hoặc tạo lúc tạo phiếu), môn, khối, hình thức (`TEST_MODE`), cấp độ đề (`TEST_LEVEL`), tên đề, giờ test, `branch_id` (cơ sở của cơ hội, dùng cho RLS), `test_branch_id` (cơ sở test), `created_branch_id` (tự ghi), phòng, giáo viên chấm, người phụ trách, trạng thái (Nháp, Đang test, Chờ giáo viên chấm, Hoàn thành, Đã huỷ), lý do huỷ, kết quả (điểm 0 đến 10 một số lẻ, nhận xét, trình độ S/A/B/C, phân loại CB/NC), người nhập và cờ "nhập thay" |
| `app.appointment` | Thêm `student_test_id`, `is_auto_reminder`, `auto_scheduled_at`; "đúng một hồ sơ" gồm lead, cơ hội hoặc phiếu |

RLS đọc theo phạm vi của ô Xem: toàn hệ thống, đúng cơ sở của cơ hội, hoặc **được phân công** (giáo viên chấm hoặc người phụ trách phiếu).

### Hàm
| Hàm | Làm gì | Quyền | Luật |
|---|---|---|---|
| `app.create_student_test(cơ hội, dữ liệu, giờ nhắc, loại nhắc)` | Cơ hội từ L5; ngày giờ bắt buộc, ở tương lai; tìm hoặc tạo hồ sơ học sinh; tự sinh lịch hẹn nhắc; nhiều phiếu một cơ hội | Kiểm tra đầu vào · Tạo | R-CRM-05, 27 |
| `app.reschedule_student_test` | Đổi lịch phiếu Nháp; lịch nhắc đổi theo nếu chưa sửa tay | Sửa | TS-15 |
| `app.update_student_test` | Người phụ trách, cơ sở test, phòng, giáo viên chấm, tên đề | Sửa (Giao việc nếu đổi người phụ trách) | R-CRM-21 |
| `app.start_student_test`, `submit_student_test` | Nháp → Đang test → Chờ giáo viên chấm | Sửa | R-CRM-10 |
| `app.enter_test_result` | Điểm, nhận xét, trình độ, phân loại; người phụ trách nhập thay thì ghi "nhập thay" | Sửa | R-CRM-10, 11 |
| `app.complete_student_test` | Chỉ cần điểm (01/12/2026, mig 779; giáo viên chấm, nhận xét không bắt buộc); cơ hội ở L5 trở xuống tự lên L6B; đang L6A (do nộp bài) chuyển L6B | Sửa | R-CRM-13 |
| `app.step_back_student_test` | Lùi một bước; Hoàn thành về Nháp bắt lý do; cơ hội không lùi | Sửa | R-CRM-21, 02 |
| `app.cancel_student_test` | Bắt lý do danh mục 13; Hoàn thành phải về Nháp trước; huỷ lịch nhắc tự sinh | Huỷ | R-CRM-06 |
| `app.reopen_student_test` | Phiếu huỷ về Nháp, bắt lý do; bật lại lịch nhắc | Sửa | R-CRM-10 |
| `app.file_authorize_upload('BAI_TEST', p_test_id => …)` | Ảnh bài làm của phiếu (mig 782): xin tải lên khi có quyền Sửa phiếu và phiếu chưa Huỷ; ảnh thang xám; hạn xoá theo `file_retention_days` | Sửa | R-CRM-10 |
| `app.file_authorize_view`, `app.list_test_files` | Xem và liệt kê ảnh đang dùng của phiếu khi có quyền Xem phiếu; học sinh, phụ huynh không xem | Xem | R-CRM-10 |
| `app.delete_test_file` | Xoá một ảnh bài làm đang dùng (mig 1091, Q-190): quyền Sửa phiếu, phiếu chưa Huỷ; đổi `DA_XOA`, ghi người xoá, lúc xoá; tệp trên Drive do việc dọn đêm xoá | Sửa | R-CRM-10, Q-190 |
| `app.list_student_tests`, `app.student_test_board` | Danh sách phân trang; Kanban 4 cột + Đã huỷ một lần gọi | Xem | CLAUDE.md Hiệu năng |
| `app.opportunity_test_state`, `app.opportunity_l5_substage`, `app.refresh_opportunity_l5_substage` | Nội bộ: trạng thái phiếu của cơ hội, nhóm con L5 theo thứ tự ưu tiên R-CRM-15, tính lại sau mỗi lần phiếu đổi | | R-CRM-12, 14, 15 |
| `app.test_reminder_time`, `app.ensure_test_reminder`, `app.cancel_test_reminder`, `app.test_scope_ok` | Nội bộ: giờ nhắc theo ba tham số `test_reminder_*`, sinh, huỷ lịch nhắc; quyền theo phạm vi phiếu | | R-CRM-05 |

### Hiệu năng (đo trên `seed-lon`: 15.000 phiếu)
Số đo và EXPLAIN nằm trong mô tả PR P3b2b.

## P3b3a: gộp trùng (migration `20261018000031`)
Kiểm thử: `supabase/tests/database/023_gop_trung.test.sql` (106 bài), `022` thêm 25 bài lịch nhắc tự đóng. Luật: R-CRM-22, 25, 37. Màn: TS-10, KH-07 (K4), dựng ở P3f.

### Bảng
`app.parent`, `app.student` thêm `record_status` ("Đang dùng" hoặc "Đã gộp") và `merged_into_id` (như lead, cơ hội); ghi chú gắn được vào Phụ huynh, Học sinh.

### Hàm
| Hàm | Làm gì | Luật |
|---|---|---|
| `app.merge_preview(loại, giữ, gộp)` | Xem trước: số bản ghi sẽ chuyển, điều kiện chặn, cảnh báo; cùng kiểm quyền như gộp thật | TS-10, KH-07 |
| `app.merge_leads` | Chuyển lịch hẹn, ghi chú, cơ hội sang lead giữ lại | R-CRM-22 |
| `app.merge_opportunities` | Chuyển lịch hẹn, ghi chú, phiếu; ô trống của bản giữ lại lấy của bản kia; **giai đoạn bản giữ lại giữ nguyên**; chặn: khác phụ huynh, khác học sinh, bản bị gộp có báo giá hoặc đơn; cảnh báo: bản bị gộp ở giai đoạn cao hơn | R-CRM-22, 37(a), 02 |
| `app.merge_students` | Chuyển TOÀN BỘ dữ liệu có khoá học sinh (danh sách em, phiếu kiểm tra, ghi danh, sổ số dư, điểm danh, BTVN...) sang học sinh giữ lại; kiểm tổng số dư, giờ, tiền trước = sau (HMT_GOP_LECH_TIEN); chặn nếu khác phụ huynh, cùng ghi danh hiệu lực ở cùng lớp (HMT_GOP_CUNG_LOP) hoặc hai lớp trùng giờ (HMT_GOP_TRUNG_GIO); trùng ràng buộc duy nhất thì HMT_GOP_XUNG_DOT (migration 583) | R-CRM-25, R-CRM-37(b) |
| `app.merge_candidates_people` | Gợi ý bản trùng cho phụ huynh (cùng SĐT hoặc SĐT 2) và học sinh (cùng phụ huynh, em cùng tên và năm sinh xếp trước), kèm can_merge và lý do chặn đầu tiên; quyền Duyệt, hồ sơ gốc ngoài phạm vi Xem coi như không có (migration 596) | R-CRM-25 |
| `app.merge_side_people` (nội bộ) | Một bên của hộp so sánh KH-07 (thông tin và số dòng theo nhóm dữ liệu sẽ chuyển) | R-CRM-25 |
| `app.merge_preview` | Nay trả thêm cho phụ huynh, học sinh: sides, move đầy đủ (đơn, phiếu thu, ghi danh, số dư...), money (số dư sẽ chuyển) (migration 596) | R-CRM-25 |
| `app.merge_move_refs` (nội bộ) | Duyệt pg_constraint, đổi mọi khoá ngoại trỏ hồ sơ bị gộp sang hồ sơ giữ lại (SQL động có chủ đích); lead đã huỷ giữ nguyên; bật cờ giao dịch hmt.merge cho trigger sổ chỉ-thêm | R-CRM-25 |
| `app.merge_totals`, `app.merge_assert_totals` (nội bộ) | Tổng số dư, đơn, phiếu thu, tiền vào, phiếu chi, giờ, số ghi danh để so trước và sau gộp | R-CRM-25 |
| `app.merge_parents` | Chuyển TOÀN BỘ dữ liệu có khoá phụ huynh (lead, cơ hội, học sinh, báo giá, đơn, phiếu thu, tiền vào, số dư, ghi danh...) sang phụ huynh giữ lại; kiểm tổng tiền, giờ trước = sau; không tự gộp học sinh; trả danh sách học sinh trùng (migration 583) | R-CRM-25, R-CRM-37(c) |
| `app.duplicate_students_of_parent` | Các cặp học sinh trùng tên (chuẩn hoá) và năm sinh dưới một phụ huynh; chỉ nêu học sinh trong phạm vi Xem của người gọi (migration 572) | R-CRM-37(c) |
| Nội bộ: `merge_common`, `merge_check_opportunities`, `merge_check_students`, `move_notes`, `add_system_note`, `opportunity_sales_documents` | Kiểm chung, điều kiện chặn từng loại, chuyển ghi chú (cờ trong giao dịch), ghi chú hệ thống, điểm nối báo giá và đơn (rỗng, P5 thay thân) | |

Quyền: hành động Duyệt của phân hệ, kiểm cho **cả hai** hồ sơ; người một cơ sở chỉ gộp khi cả hai ở cơ sở mình; hai cơ sở khác nhau chỉ Admin. Không hoàn tác, cần xác nhận. Làm phẳng chuỗi gộp (A→B rồi B→C thì A cũng trỏ về C). Tìm hoặc tạo phụ huynh, học sinh và dò trùng SĐT gặp hồ sơ đã gộp thì trỏ về bản giữ lại; danh sách lead, cơ hội: bản đã gộp vẫn tìm được bằng mã.

### Lịch nhắc của phiếu
`start_student_test` đóng (Huỷ, lý do Khác, ghi chú "Phiếu đã bắt đầu") lịch nhắc tự sinh còn Chưa làm và chưa sửa tay; lịch người dùng sửa tay hoặc tự tạo giữ nguyên. Lùi về Nháp, đổi lịch sau đó: không mở lại, không sinh mới. Mở lại phiếu đã huỷ: chỉ bật lại lịch nhắc bị huỷ theo phiếu.

### Hiệu năng
Số đo và EXPLAIN trên `seed-lon` nằm trong mô tả PR P3b3a.

## P3b3b: nhập lô lead (migration `20261019000032`)
Kiểm thử: `supabase/tests/database/024_nhap_lo_lead.test.sql` (53 bài). Luật: R-CRM-11 (giữ như bản cũ), `lead_import_max_rows`. Màn: TS-04 (K4b), dựng ở P3f.

| Hàm, bảng | Làm gì | Quyền |
|---|---|---|
| `app.import_leads(hàng, nhập thật?, mặc định, tên file)` | Mỗi hàng chạy qua `create_lead` trong một khối con bắt lỗi: HOP_LE (kèm mã), TRUNG (kèm mã bản có sẵn, kể cả dòng trước trong file), LOI (câu tiếng Việt; mig 986: SĐT cũng trùng thì câu nối «Cũng trùng SĐT với <mã>.», trả `duplicate = true`). Xem trước chạy hết rồi hoàn tác nên khớp nhập thật, mã không nhảy số. Nhập thật: một giao dịch, bỏ dòng lỗi và trùng, ghi nhật ký. Tối đa `lead_import_max_rows` hàng, quá thì chặn cả lô | Lead · Tạo ở cơ sở nhập (CSKH nhập được) |
| `app.import_one_lead` | Nội bộ: ghép hàng với giá trị mặc định rồi gọi `create_lead`. **Mig 1048 (Soi UX TS 56):** năm sinh không đủ 4 số hoặc nhỏ hơn 1900 thì báo `HMT_NAM_SINH_SAI` «Năm sinh ghi đủ 4 số, ví dụ 2012.» ngay sau khi đọc, trước bước kiểm trùng SĐT, nên dòng trùng báo cả hai | |
| `app.lead_import_log` | Một dòng mỗi lần nhập thật: người nhập, cơ sở, tên file, số liệu | Người nhập, Admin đọc |

Cột của hàng: `parent_name`, `parent_phone`, `student_name`, `student_birth_year`, `source_type_code`, `source_code`, `channel_code`, `need` (ô "ghi chú" của file), `owner_email` (chỉ có tác dụng khi người nhập có Giao việc, cùng cơ sở). Mặc định chọn một lần: nguồn, kênh, chiến dịch, cơ sở, người phụ trách. Hàng có nguồn riêng thì không thừa kế kênh mặc định.

### Hiệu năng
Số đo trên `seed-lon` nằm trong mô tả PR P3b3b.

## P3c-1a: dữ liệu màn Lead danh sách và Kanban (migration `20261019000033`)
Kiểm thử: `supabase/tests/database/025_lead_danh_sach.test.sql` (49 bài). Luật: R-CRM-07 (lọc nhanh), R-CRM-09 (C4D chỉ hệ thống gắn), R-CRM-22 (bản "Đã gộp"), R-CRM-29 (xuất file). Màn: TS-01, TS-01b, TS-05 (dựng ở P3c-1b). Tham số mới: `export_max_rows` (5.000 dòng, 1 đến 20.000).

| Hàm | Làm gì | Quyền |
|---|---|---|
| `app.list_leads(bộ lọc, sắp xếp, limit, offset)` | Thêm bộ lọc `channel`, `campaign_id`, `next_from`, `next_to`, `next_before` (quá hạn), `no_appointment`, `only_merged`; thêm cột `supporter_name`, `campaign_name`, `assigned_at`, `student_birth_year` | Lead · Xem |
| `app.lead_board(bộ lọc, số thẻ/cột)` | Bốn cột C1 đến C4: tổng cột, N thẻ mới nhất, số đếm thanh màu (còn xa, hôm nay, quá hạn, chưa có lịch) tính trên CẢ cột, "hôm nay" theo giờ Việt Nam | Lead · Xem |
| `app.lead_group_counts(bộ lọc, trường nhóm[])` | Đếm cho Group By một đến hai cấp (giai đoạn, nhóm con, loại nguồn, nguồn, người phụ trách, cơ sở); chỗ rỗng là "Chưa có"; lỗi `HMT_NHOM_SAI` | Lead · Xem |
| `app.list_assignable_staff(loại bản ghi, cơ sở)` | Nhân sự đang hoạt động có vai trò ở cổng CRM, đúng cơ sở, cho hộp Giao (LEAD, OPPORTUNITY, STUDENT_TEST, APPOINTMENT) | Quyền Giao việc của loại đó |
| `app.export_leads(bộ lọc, p_sort)` | Kiểm quyền, ghi nhật ký xuất, lấy tối đa `export_max_rows` dòng (có tên danh mục) trong một giao dịch; quá thì `truncated`. Nhận thêm `p_sort` như hàm danh sách của màn, file xếp dòng như bảng (mig 902). Mig 1039: `bộ lọc.ids` (mảng id) chỉ xuất các lead đã chọn, VÀ với phạm vi, bộ lọc; id ngoài phạm vi bị bỏ không báo; quá `export_max_rows` id thì `HMT_QUA_NHIEU_DONG` | Lead · Xuất |

### P3d-1: dữ liệu màn Cơ hội (migration `20261019000038`)

| Hàm | Việc | Quyền |
|---|---|---|
| `app.get_opportunity(id)` | Một lần gọi cho trang bản ghi (TS-08): cột cơ hội, phụ huynh (mã, tên, SĐT, tỉnh, phường, địa chỉ), tên người phụ trách, hỗ trợ, tạo, sửa, cơ sở, chiến dịch, lead gốc, bản giữ lại; số đếm cho sáu nút liên kết; trạng thái phiếu test (cho hộp chặn R-CRM-12, 14); danh sách phiếu kiểm tra (tab "Kiểm tra đầu vào", chỉ khi người gọi có Phiếu kiểm tra · Xem) | Cơ hội · Xem ở cơ sở của cơ hội |
| `app.list_opportunities(...)`, `app.opportunity_board(...)` (thay thân) | Thêm bộ lọc nguồn, loại nguồn, kênh, chiến dịch, lịch hẹn (`appointment[]`: Quá hạn, Hôm nay, Sắp tới, Chưa có), `mine_roles[]`, `only_merged`; cột nguồn, chiến dịch, người hỗ trợ; Kanban có thanh màu tính cả cột (`bar`), thẻ có SĐT và nguồn | Cơ hội · Xem |
| `app.opportunity_group_counts(bộ lọc, trường nhóm[])` | Đếm cho Group By một đến hai cấp (giai đoạn, nhóm con, loại nguồn, nguồn, người phụ trách, cơ sở) | Cơ hội · Xem |
| `app.export_opportunities(bộ lọc, p_sort)` | Kiểm quyền, ghi nhật ký xuất, tối đa `export_max_rows` dòng có tên danh mục trong một giao dịch; kèm Ngày giao, Ngày chuyển giai đoạn, Hoạt động gần nhất, mã Stage và Sub-stage (mig 901; danh sách trả thêm Trường, Nhu cầu, Nhóm lý do dừng, Lý do dừng cho các cột bật ở nút «Cột»). Nhận thêm `p_sort` như hàm danh sách của màn, file xếp dòng như bảng (mig 902) | Cơ hội · Xuất (Trưởng cơ sở trong cơ sở mình, Admin) |

Cùng khuôn bộ lọc với Lead (R-CRM-07: cùng nhóm HOẶC, khác nhóm VÀ). Không bảng mới, không chỉ mục mới. Kiểm thử: `supabase/tests/database/030_co_hoi_ban_ghi.test.sql`. Đo trên `seed-lon` (50.000 lead, 20.000 cơ hội; Trưởng cơ sở CS1 chỉ thấy một nửa vì lọc theo cơ sở), Trưởng cơ sở CS1: danh sách 12 đến 38 ms, lọc lịch hẹn và nguồn 14 ms, Kanban 15 ms, Group By hai cấp 11 ms, `get_opportunity` 15 ms.

### P3e-1: dữ liệu màn Phiếu kiểm tra (migration `20261023000039`)

| Hàm | Việc | Quyền |
|---|---|---|
| `app.get_student_test(id)` | Một lần gọi cho trang phiếu (TS-17): cột phiếu, tên danh mục (trạng thái, môn, khối, hình thức, cấp độ, trình độ và phân loại đề xuất, lý do huỷ), cơ sở của cơ hội và cơ sở test, phòng (tên, sức chứa), giáo viên chấm, người phụ trách, người tạo, người nhập kết quả (cờ "nhập thay"), học sinh, phụ huynh, cơ hội, lead gốc, số lịch hẹn | Kiểm tra đầu vào · Xem theo phạm vi của phiếu (toàn hệ thống, cơ sở, được phân công) |
| `app.list_student_tests(...)`, `app.student_test_board(...)` (thay thân) | Thêm lọc môn, hình thức, cấp độ; `mine_roles[]` (tôi phụ trách, tôi tạo, tôi chấm: HOẶC); `when[]` (quá hạn là phiếu Nháp quá giờ test, hôm nay, sắp tới: HOẶC, mốc theo giờ Việt Nam); cột người tạo; Kanban có `bar` (sắp tới, hôm nay, quá giờ) tính trên cả cột | Kiểm tra đầu vào · Xem |
| `app.student_test_group_counts(bộ lọc, trường nhóm[])` | Đếm cho Group By một đến hai cấp (trạng thái, môn, hình thức, cấp độ, người phụ trách, giáo viên chấm, cơ sở test) | Kiểm tra đầu vào · Xem |
| `app.export_student_tests(bộ lọc, p_sort)` | Kiểm quyền, ghi nhật ký xuất, tối đa `export_max_rows` dòng có tên danh mục trong một giao dịch; kèm Stage, Sub-stage của cơ hội gốc (mig 901). Nhận thêm `p_sort` như hàm danh sách của màn, file xếp dòng như bảng (mig 902) | Kiểm tra đầu vào · Xuất (Trưởng cơ sở trong cơ sở mình, Admin) |
| `app.list_test_graders(cơ sở)`, `app.list_test_rooms(cơ sở)` | Giáo viên đang hoạt động của cơ sở, phòng đang dùng (kèm sức chứa) để chọn trong hộp tạo, sửa phiếu | Kiểm tra đầu vào · Tạo hoặc Sửa |

Không bảng mới, không chỉ mục mới. Kiểm thử: `supabase/tests/database/031_phieu_kiem_tra_ban_ghi.test.sql`. Đo trên `seed-lon` (15.000 phiếu; Trưởng cơ sở CS1 thấy 10.000), danh sách 8 đến 35 ms (lần đầu), tìm `q` 11 ms, Kanban 3 đến 30 ms, Group By hai cấp 12 ms, `get_student_test` 7 ms.

Bốn hàm danh sách dùng chung một khuôn bộ lọc; bài kiểm đối chiếu tổng giữa `list_leads`, `lead_board`, `lead_group_counts`. Bài kiểm `change_lead_stage`: kéo sang C4 không tự gắn C4D, người dùng không gắn được C4D, lead rời rồi về C4 không lấy lại C4D.

### Hiệu năng
Đo trên `seed-lon` (50.000 lead), tài khoản Admin (phạm vi rộng nhất): `list_leads` 22 đến 31 ms, `lead_board` 36 đến 40 ms, `lead_group_counts` 24 đến 29 ms, `list_assignable_staff` 2 ms, `export_leads` 5.000 dòng 376 ms. Không thêm chỉ mục mới (dùng chỉ mục sẵn có của lead).

## P3c-1b: lọc nhiều lựa chọn cùng nhóm (migration `20261019000034`)
Kiểm thử: thêm vào `supabase/tests/database/025_lead_danh_sach.test.sql` (15 bài). Luật: R-CRM-07 (cùng nhóm HOẶC, khác nhóm VÀ). Thay thân bốn hàm P3c-1a (`list_leads`, `lead_board`, `lead_group_counts`, `export_leads`), thêm hai bộ lọc dạng danh sách:

| Khoá lọc | Giá trị | Nghĩa |
|---|---|---|
| `appointment[]` | `OVERDUE`, `TODAY`, `UPCOMING`, `NONE` | Lịch hẹn kế tiếp: trước đầu ngày hôm nay, hôm nay, từ ngày mai, chưa có. Chọn nhiều thì HOẶC. Mốc ngày tính trong DB theo giờ Việt Nam |
| `mine_roles[]` | `OWNER`, `SUPPORT` | Tôi phụ trách, tôi hỗ trợ. Chọn nhiều thì HOẶC |

Các bộ lọc cũ (`next_from`, `next_to`, `next_before`, `no_appointment`, `mine`, `supporter_mine`) vẫn dùng được. Ở `lead_board`, `appointment` lọc tổng và thẻ của cột như `next_*`, không đổi số đếm thanh màu.

### Hiệu năng
Đo trên `seed-lon` (50.000 lead), Admin: `list_leads` với `appointment` hai mốc 81 ms (lần đầu), `appointment` + `mine_roles` 2 ms, `lead_board` 32 ms, `lead_group_counts` hai cấp 31 ms, dòng của một nhóm lá 13 ms. Không thêm chỉ mục.

## P3c-2a: `get_lead` và dời lịch hẹn (migration `20261019000035`)
Kiểm thử: `supabase/tests/database/026_lead_ban_ghi.test.sql` (42 bài). Luật: R-CRM-04, R-CRM-22 (bản "Đã gộp" chỉ đọc), R-CRM-38 (dời lịch hẹn, vào luật 19/10). Màn dùng hai hàm này (trang Lead TS-02, hộp Dời lịch hẹn TS-13) làm ở PR giao diện P3c-2.

| Hàm | Làm gì | Quyền |
|---|---|---|
| `app.get_lead(id)` | Một lần gọi đủ cho trang bản ghi: các cột của lead (trừ cột tìm kiếm), tên người phụ trách, hỗ trợ, tạo, sửa, cơ sở, chiến dịch, mã bản giữ lại (bản "Đã gộp"), số lịch hẹn (tổng, chưa làm), số cơ hội đang dùng | Lead · Xem ở cơ sở của lead |
| `app.reschedule_appointment(id, giờ mới, người phụ trách mới, ghi chú)` | Thay hàm hai tham số: dời lịch Chưa làm; đổi người phụ trách khi dời cần quyền Lịch hẹn · Giao việc (người mới đúng cơ sở); ghi nhật ký của lịch hẹn (giờ, người phụ trách) và **một ghi chú trên hồ sơ gắn** (lead, cơ hội hoặc phiếu) nêu giờ cũ, giờ mới, người phụ trách mới, ghi chú | Lịch hẹn · Sửa; đổi người: thêm Giao việc |

**Ghi chú khi dời lưu ở đâu:** trong ghi chú của hồ sơ gắn (cột "Ghi chú và hoạt động"), cùng dòng "Dời lịch hẹn "…" từ … sang …"; không ghi đè cột `note` của lịch hẹn. Lỗi: `HMT_LICH_HEN_TRANG_THAI_SAI` (không còn Chưa làm), `HMT_KHONG_CO_QUYEN` (đổi người phụ trách thiếu Giao việc), `HMT_NGUOI_PHU_TRACH_SAI` (người mới khác cơ sở), `HMT_THIEU_THONG_TIN` (thiếu giờ mới).

### Hiệu năng
Đo trên `seed-lon` (50.000 lead, 120.000 lịch hẹn), Trưởng cơ sở CS5: `get_lead` 3 ms (lead có nhiều lịch hẹn nhất); 10 lead liên tiếp 21 ms. Dùng chỉ mục sẵn có (`appointment_lead_idx`, `opportunity_lead_idx`), không thêm chỉ mục.

## P3c-2b: giao diện trang Lead (không migration mới)
Kiểm thử: `supabase/tests/database/027_lead_giai_doan_khoi_dau.test.sql` (9 bài, R-CRM-39). Màn: TS-02 `/crm/lead/:id`, TS-03 `/crm/lead/moi`, TS-14 (hộp trùng SĐT), TS-13 (hộp Tạo, Dời lịch hẹn), Huỷ lịch hẹn chọn lý do. Dùng `get_lead`, `create_lead`, `update_lead`, `change_lead_stage`, `find_duplicate_contacts`, các hàm lịch hẹn, `record_notes`, `record_history`. `create_lead` luôn đặt lead mới ở C1, bỏ qua giai đoạn người gọi truyền vào (R-CRM-39).

### P3f-1: dữ liệu hộp Gộp trùng TS-10 (migration `20261023000040`)

| Hàm | Việc | Quyền |
|---|---|---|
| `app.merge_candidates(loại, id)` | Gợi ý "bản kia" cho lead (cùng SĐT chuẩn hoá) hoặc cơ hội (cùng phụ huynh): mã, nhãn, cơ sở, giai đoạn, `can_merge` kèm mã và câu tiếng Việt khi không gộp được; tối đa `merge_preview_max_items` dòng, mới nhất trước. **Chỉ trả bản trong phạm vi xem của người gọi** (như RLS): người không phải Admin không thấy bản ở cơ sở khác; hồ sơ gốc ngoài phạm vi trả `HMT_KHONG_TIM_THAY`. `HMT_GOP_KHAC_CO_SO` chỉ gặp ở người xem được nhiều cơ sở mà không phải Admin. Báo giá, đơn của bản bị gộp phụ thuộc chiều gộp nên để `merge_preview` báo | Lead, Cơ hội · Duyệt (R-CRM-22) |
| `app.merge_preview(...)` (thay thân) | Thêm `sides` (so sánh hai bên: mã, phụ huynh, SĐT, học sinh, nguồn hoặc giai đoạn, người phụ trách, cơ sở, ngày tạo, số lịch hẹn, ghi chú, cơ hội hoặc phiếu) và `items` (lịch hẹn: tiêu đề, giờ, trạng thái; ghi chú: người viết, giờ, 200 ký tự đầu) của bản bị gộp, chỉ cho lead và cơ hội; số thật vẫn ở `move` | như gộp thật |

Hàm nội bộ: `app.merge_side`, `app.merge_items` (không cấp cho giao diện). Tham số mới `merge_preview_max_items` (INT, mục, 5 đến 100, mặc định 20). Không bảng mới, không chỉ mục mới (dùng `lead_phone_idx`, `opportunity_parent_idx`, `appointment_lead_idx`, `note_entity_idx`). Luật gộp (`merge_leads`, `merge_opportunities`) giữ nguyên. Gộp Phụ huynh, Học sinh và điều kiện lớp trùng giờ ở phân hệ Khách hàng, Ghi danh (QĐ-P3f-1); KD6 (học sinh trùng tên, năm sinh dưới một phụ huynh) giữ nguyên hành vi (QĐ-P3f-2). Mã lỗi dùng lại mã đã có. Kiểm thử: `supabase/tests/database/032_gop_trung_goi_y.test.sql`.

### P3f-2: giao diện Gộp trùng và Nhập file (không đổi DB)
Hộp TS-10 gọi `merge_candidates`, `merge_preview`, `merge_leads`, `merge_opportunities`; hộp TS-04 gọi `import_leads` (xem trước `p_commit = false`, nhập `p_commit = true`). Luật và quyền do hàm kiểm; giao diện chỉ hiện kết quả và lỗi. CSV đọc ở trình duyệt (UTF-8 có hoặc không BOM; dấu "," hoặc ";"); nguồn, kênh trong file là tên hoặc mã, đổi sang mã theo danh mục, không khớp thì gửi nguyên chữ để hàm báo lỗi. Không khớp thì bước Xem trước thêm câu đỏ gọi đúng tên cột, kê Channel hoặc Medium hợp lệ (`sourceHints`, kiểm staging 22/12). Giá trị mặc định (nguồn, kênh, chiến dịch; cơ sở, người phụ trách khi có quyền Giao việc) chọn ở bước ghép cột.

### Lịch hẹn bổ sung-1: Xuất, Group By, giao hàng loạt (migration `20261024000041`)

| Hàm | Việc | Quyền |
|---|---|---|
| `app.export_appointments(bộ lọc)` | Xuất danh sách lịch hẹn: loại và mã hồ sơ gắn, hoạt động, tiêu đề, giờ hẹn, trạng thái, người phụ trách, cơ sở, đánh dấu lịch nhắc tự sinh, lý do huỷ. Tên danh mục (không phải mã). Tối đa `export_max_rows` dòng, báo `truncated` và tổng số thật. **Ghi nhật ký xuất** (`app.log_export`: ai, module `APPOINTMENT`, bộ lọc, số dòng) trong cùng giao dịch. `export_student_tests` cũng đã ghi nhật ký xuất như vậy (kiểm lại 24/10), nên không có việc sửa ở PR khác | Lịch hẹn · Xuất (Trưởng cơ sở trong cơ sở mình, Admin mọi cơ sở) |
| `app.appointment_group_counts(bộ lọc, trường[])` | Đếm cho Group By một đến hai cấp (Đ35): `status`, `activity`, `owner`, `branch`, `kind` (lead, cơ hội, phiếu). Nhãn tiếng Việt. Trường lạ, quá hai cấp, hai cấp trùng: `HMT_NHOM_SAI` | Lịch hẹn · Xem |
| `app.assign_appointments(ids[], người phụ trách)` | Giao nhiều lịch hẹn một lần (tối đa `list_page_size_max`), **giao phần hợp lệ** và trả `{requested, assigned, skipped, reasons: [{code, message, count, ids}]}`, không im lặng bỏ dòng. Chỉ giao lịch **Chưa làm** (Đ33, R-CRM-38; `HMT_LICH_HEN_TRANG_THAI_SAI`); **lịch nhắc tự sinh của phiếu không giao tay** (Đ36; `HMT_LICH_NHAC_THEO_PHIEU`); người nhận phải thuộc đúng cơ sở của lịch (`HMT_NGUOI_PHU_TRACH_SAI`); lịch đã do người đó phụ trách (`HMT_GIAO_CUNG_NGUOI`); lịch ngoài cơ sở của người gọi coi như không thấy (`HMT_KHONG_TIM_THAY`). **Chỉ đổi người phụ trách của lịch hẹn, KHÔNG đổi người phụ trách của lead, cơ hội, phiếu mà lịch gắn vào.** Mỗi lịch đã giao ghi một ghi chú hệ thống trên hồ sơ gắn; nhật ký thao tác tự ghi người cũ, người mới | Lịch hẹn · Giao việc (Trưởng cơ sở trong cơ sở mình, Admin) |
| `app.list_appointments` (thay thân) | Thêm bộ lọc `kind` (LEAD, OPPORTUNITY, STUDENT_TEST) để mở một nhóm của Group By | Lịch hẹn · Xem |

| `app.reschedule_appointment` (thay thân, Đ37) | Dời lịch hẹn như cũ (R-CRM-38: chỉ lịch Chưa làm; đổi người phụ trách cần Giao việc và người mới đúng cơ sở; ghi chú hệ thống trên hồ sơ gắn). **Thêm:** lịch nhắc tự sinh của phiếu kiểm tra **không đổi người phụ trách bằng tay**, kể cả Trưởng cơ sở và Admin: `HMT_LICH_NHAC_THEO_PHIEU` (đi theo người phụ trách phiếu). Chỉ chặn việc đổi người; dời giờ, đổi ghi chú vẫn được; truyền chính người phụ trách hiện tại không tính là đổi | Lịch hẹn · Sửa (+ Giao việc để đổi người) |

Hàm nội bộ `app.appointment_group_label`. Không bảng mới, không chỉ mục mới (bộ lọc dùng `appointment_branch_time_idx`, `appointment_owner_idx`, `appointment_status_time_idx`, các chỉ mục khoá ngoại). `app.assign_owner` giữ nguyên (lead, cơ hội), vì trả một số nguyên còn lô lịch hẹn cần trả lý do từng nhóm. Lịch "Theo người" (Đ34) không cần hàm mới. Kiểm thử: `supabase/tests/database/033_lich_hen_bo_sung.test.sql`.

### Lịch hẹn bổ sung-2: giao diện (không đổi DB)
Nút Xuất gọi `export_appointments` theo bộ lọc đang xem (CSV, cắt ở `export_max_rows`, báo khi bị cắt); Group By gọi `appointment_group_counts` rồi tải dòng từng nhóm bằng `list_appointments` kèm bộ lọc của nhóm; chọn hàng loạt chỉ hiện với người có quyền Giao việc, kết quả của `assign_appointments` hiện trong hộp nêu số giao được, số bị bỏ và lý do từng nhóm (lịch Hoàn thành, Huỷ; lịch nhắc tự sinh của phiếu; lịch đã do người đó phụ trách; lịch ngoài cơ sở). Lịch "Theo người" (Đ34, Đ38): trong chế độ Ngày, mỗi người có lịch hẹn trong ngày là một cột, xếp theo tên, trong phạm vi lịch mà người xem được xem theo ma trận quyền hiện có (Tuyển sinh, CSKH vẫn xem mọi lịch của cơ sở mình; không thu hẹp quyền); không có "Theo phòng".


## P5a-DB0: cấu hình bán hàng (migration `20261025000044`, QĐ-Đ100 đến Đ107, Đ117 đến Đ120)
Kiểm thử: `supabase/tests/database/036_p5a_cau_hinh.test.sql` (122 bài); sửa 3 file cũ (006, 013, 018) theo số liệu mới. Luật: R-TIEN-07, 10, 14, 15, 29, 30, 36. Cấu hình chỉ Admin ghi (Cấu hình bán hàng · Tạo / Sửa, toàn hệ thống); mọi vai bán hàng đọc (Cấu hình bán hàng · Xem); giáo viên, học sinh đọc 0 dòng.

| Đối tượng | Làm gì |
|---|---|
| `app.sales_package` | Gói bán (CH-01): mã `Loại-Môn-Khối` hoặc `Loại-Môn-KhốiđầuKhốicuối` (DV, TL: `Loại-TÊN`), không chứa hình thức, không số giờ, không loại lớp (R-TIEN-36); mã, loại, môn, khối không đổi; Ngừng bằng `is_active` |
| `app.package_price` | Bảng giá (CH-03): giá theo gói, hình thức (OFF, ONL), `effective_from`; giá `null` = ngừng bán hình thức từ ngày đó; chỉ thêm, không sửa, không xoá; DV, TL không có giá online |
| `app.package_price_at(gói, hình thức, ngày)` | Giá hiệu lực tại một ngày (null nếu chưa có hoặc đã ngừng bán) |
| `app.discount_policy` | Chiết khấu (CH-04): PERCENT hoặc GIFT_HOURS, `max_value`, `fixed_value` (bật: áp đúng mức; tắt: nhân viên điền từ 0 đến mức; tặng giờ luôn loại điền), `requires_approval` (dùng chung ô tích với vượt trần, Đ102), hiệu lực, loại gói, cơ sở. **Từ migration 085 (R-V2-45):** cột `is_flexible`; chính sách hệ thống `UU_DAI_LINH_HOAT` (PERCENT, nhân viên nhập tay): hạn mức mỗi dòng đọc từ tham số `flexible_discount_max_percent` (mặc định 5%, Admin sửa 0 đến 20%, không ghi đè cơ sở), nhập quá thì `HMT_UU_DAI_VUOT_MUC` "Ưu đãi linh hoạt tối đa N%", thiếu thì `HMT_UU_DAI_THIEU_MUC`; không sửa, không ngừng, không tạo thêm ở màn Chiết khấu (`HMT_CHINH_SACH_HE_THONG`); `price_apply_discounts` và `list_applicable_discount_policies` (trả `is_flexible` và mức tối đa từ tham số) đã đổi. **Nhật ký đơn (Q-145):** hàm mới `app.order_flexible_note(đơn, từ báo giá?)` (hàm trợ giúp nội bộ: migration 086 thu quyền thực thi của người dùng, chỉ ba hàm tạo, sửa đơn security definer gọi được); sự kiện TAO (`create_order_from_opportunity`, `create_order_from_quotation`) và SUA (`edit_order`) thêm dòng "Ưu đãi linh hoạt X% ở dòng N" (đơn từ báo giá: cuối dòng "(nhập ở báo giá BG-…)"), không ghi tên người; Báo giá chỉ dựa audit_log |
| `app.gift_policy` | Quà tặng (R-TIEN-30): gói quà phải là DV hoặc TL, số lượng tối đa, cần duyệt, hiệu lực |
| `app.payment_term`, `app.payment_term_installment` | Điều khoản thanh toán (CH-09): mẫu chia đợt theo `(code, version)`; đợt 1 có thể là số tiền cố định (cọc), các đợt sau chia % của phần còn lại, tổng 100%; số ngày đến hạn tính từ ngày duyệt đơn; không sửa, chỉ tạo bản mới |
| `app.payment_term_amounts(điều khoản, tổng đơn)` | Chia tiền từng đợt: cọc A < tổng; phần còn lại chia % (làm tròn xuống), đợt cuối nhận phần dư |
| `app.package_unit(loại gói)` | Đơn vị: DV tháng, TL bộ, còn lại giờ (Đ101); dòng báo giá, đơn (DB1) chụp lại `quantity` và đơn vị |
| `app.save_sales_package`, `add_package_price`, `save_discount_policy`, `save_gift_policy`, `create_payment_term`, `set_config_active` | Hàm ghi của Admin (kiểm quyền bên trong, mã lỗi tiếng Việt) |
| Danh mục | `PACKAGE_UNIT` (Giờ, Tháng, Bộ); `ORDER_CANCEL_REASON` sáu lý do (Đ104); `applies_to` của lý do từ chối (Đ103) |
| Tham số | `debt_due_soon_days` (1 đến 30, mặc định 3, không ghi đè theo cơ sở; Đ107) |
| Ma trận quyền | Phiên bản mới (Đ105): Sale, CSKH bỏ Xuất báo giá; Kế toán thêm Xem và Xuất báo giá (toàn hệ thống). Xuất đơn, phiếu thu giữ nguyên (Trưởng cơ sở cơ sở mình, Kế toán, Admin) |

### Hiệu năng
Đo trên `seed-lon` (355 gói, 2.120 dòng giá): tra giá hiệu lực một gói Index Scan Backward trên chỉ mục duy nhất `(gói, hình thức, ngày)` 0,09 ms; danh sách gói đang bán theo loại 0,65 ms; chính sách đang hiệu lực 0,06 ms; chia tiền một điều khoản 1,4 ms.

## Danh sách em của lead và cơ hội, DB-1 (migration `20261025000043`, QĐ-Đ75, Đ81, Đ86, Đ88)
Kiểm thử: `supabase/tests/database/035_danh_sach_em_nen.test.sql` (69 bài) và 34 file cũ (1.861 bài). Giữ đúng hành vi cũ: mỗi hồ sơ vẫn một em (dòng 1). Luật mới (thêm, sửa, bỏ em, kiểm trùng, tối đa số em, gộp hợp danh sách, ít nhất một em đủ tên và năm sinh) làm ở PR DB-2.

| Đối tượng | Làm gì | Quyền |
|---|---|---|
| Bảng `app.prospect_student` | Một dòng một em, của lead HOẶC của cơ hội; `branch_id` chép từ hồ sơ cha (đổi theo khi cha đổi cơ sở); gắn hồ sơ học sinh (`student_id`) thì tên, năm sinh, trường, học lực, mục tiêu đọc thẳng từ hồ sơ, dòng không giữ bản sao | Đọc theo Lead · Xem / Cơ hội · Xem ở đúng cơ sở; ghi chỉ qua hàm |
| `app.prospect_student_v` | Dạng đã giải (đọc từ hồ sơ học sinh khi đã gắn) | Chỉ hàm nghiệp vụ |
| `app.lead_first(id)`, `app.opp_first(id)` | Em đầu của lead, cơ hội | Hàm nội bộ |
| `app.set_first_prospect(...)` | Ghi em đầu từ dữ liệu kiểu cũ (`student_name`, `student_birth_year`…): `create_lead`, `update_lead`, `create_opportunity`, `update_opportunity` gọi; R-CRM-26, 27 (em đã gắn hồ sơ thì sửa hồ sơ), R-CRM-03 (từ L5 không xoá tên, năm sinh) | Hàm nội bộ |
| Các hàm đọc cũ (`list_leads`, `list_opportunities`, hai bảng Kanban, hai hàm xuất, lịch hẹn, gợi ý và xem trước gộp…) | Vẫn trả `student_name`, `student_birth_year`… của em đầu; `get_lead`, `get_opportunity` thêm mảng `students` | Như cũ |
| `create_student_test` | Phiếu dùng em đầu; gắn hồ sơ học sinh vào dòng em; `student_test.prospect_student_id` | Như cũ |
| Tham số `prospect_max_students` | Số em tối đa (1 đến 20, mặc định 5; Đ88); kiểm ở DB-2 | Cài đặt |

Chuyển dữ liệu: mỗi lead, cơ hội có thông tin học sinh thành dòng 1; migration tự kiểm số dòng trước và sau, lệch thì huỷ. Các cột chữ cũ trên lead và cơ hội (và `opportunity.student_id`) đã bỏ; `lead.search_text` chuyển từ cột sinh sang trigger (như cơ hội), cả hai tính cả tên các em.

### Hiệu năng
Đo trên `seed-lon` (50.000 lead, 20.000 cơ hội, 65.000 dòng em của lead, 26.000 của cơ hội), Admin: `list_leads` tìm theo tên em (11.426 kết quả) 82 ms, một trang 28 ms; `list_opportunities` một trang 3 ms; sắp xếp theo tên em đầu (quét 20.000 cơ hội) 289 ms; `get_opportunity` 10 ms. Danh sách em của một cơ hội: Index Scan `prospect_student_opp_pos_uidx`, 0,02 ms. Chỉ mục mới và lý do ghi trong migration.

## Cơ hội hiện ghi chú của lead gốc (migration `20261026000047`, lỗi 26/10)
Kiểm thử: `supabase/tests/database/039_co_hoi_doc_ghi_chu_lead.test.sql` (12 bài); Vitest `entries`; Playwright `co-hoi.spec.ts`.

`app.record_notes(loại, id)` thêm cột `source_label`. Với cơ hội, hàm trả ghi chú của chính cơ hội cộng ghi chú của lead gốc (`opportunity.lead_id`), nhãn "Lead <mã lead>"; chỉ hiện ghi chú lead nếu người xem cũng thấy được lead (Lead · Xem ở cơ sở của lead). Ghi chú chỉ nằm một bản ở lead, không sao chép; ghi chú viết thêm ở lead sau khi tạo cơ hội cũng hiện ở cơ hội; ghi chú viết ở cơ hội không hiện ở lead; ghi chú đã huỷ không hiện. Dòng thời gian hiện nhãn "Từ Lead LD…" cạnh chữ "Ghi chú". Lịch sử đổi trường của lead và lịch hẹn của lead không hiện ở cơ hội.
## Lịch hẹn: Hoàn thành, Mở lại, Huỷ ghi dòng vào dòng thời gian (migration `20261026000046`, R-CRM-04)
Kiểm thử: `supabase/tests/database/038_lich_hen_ghi_chu_he_thong.test.sql` (25 bài); Playwright `lich-hen-dong-bo.spec.ts`. Trước đây chỉ Dời (R-CRM-38 c) ghi dòng lên hồ sơ gắn; Hoàn thành, Mở lại, Huỷ không ghi gì nên trang Cơ hội (hoặc Lead, Phiếu) không thấy việc đã làm.

| Hàm | Dòng ghi lên hồ sơ gắn (lead, cơ hội hoặc phiếu kiểm tra) |
|---|---|
| `app.complete_appointment(id)` | `Hoàn thành lịch hẹn "<tiêu đề>" (hẹn lúc dd/mm/yyyy hh:mm).` |
| `app.reopen_appointment(id, trạng thái mong đợi)` (mig 938: Hoàn tác trên toast gửi HOAN_THANH hoặc HUY; lịch đã khác thì `HMT_HOAN_TAC_DA_DOI`) | `Mở lại lịch hẹn "<tiêu đề>" (hẹn lúc …), trước đó đã hoàn thành` hoặc `đã huỷ` |
| `app.cancel_appointment(id, lý do, ghi chú)` | `Huỷ lịch hẹn "<tiêu đề>" (hẹn lúc …). Lý do: <tên lý do>. Ghi chú: <ghi chú>` |
| `app.add_appointment_note(lịch hẹn, chữ)` | Hàm nội bộ ghi dòng hệ thống lên hồ sơ gắn |

Không đổi giai đoạn, không tạo việc, không gửi thông báo (R-CRM-04 giữ nguyên). Lần thao tác bị từ chối không ghi dòng nào.

Giao diện: một hàm làm mới chung `useRefreshAppointmentData` (`appointmentApi.ts`) làm mới mọi dữ liệu liên quan lịch hẹn (màn Lịch hẹn, lead, cơ hội, phiếu, dòng thời gian). Màn Lịch hẹn và các trang bản ghi đều gọi hàm này sau khi ghi, nên hai chiều luôn đồng bộ (trước đây màn Lịch hẹn chỉ làm mới lead; trang Cơ hội không làm mới màn Lịch hẹn).
## P5a-DB1a: báo giá (migration `20261026000045`, QĐ-Đ83, Đ93, Đ101, Đ102, Đ105, Đ106, Đ169 đến Đ174)
Kiểm thử: `supabase/tests/database/037_p5a_bao_gia.test.sql` (161 bài); sửa bài 006 (25 danh mục hệ thống). Luật: R-CRM-19, 20, 22; R-TIEN-02, 05, 10, 13, 14, 15, 29, 30, 35, 36. Hàm trong schema `app` (đặc tả viết `crm.`). Công tắc BAN_HANG (Đ173) kiểm trong lưu, gửi, từ chối, huỷ qua `app.require_feature`; hàm đọc không chặn (Đ181); giao diện ẩn mục báo giá khi tắt.

| Đối tượng | Làm gì | Quyền |
|---|---|---|
| `app.quotation`, `quotation_line`, `quotation_line_discount` | Báo giá Nháp, Đã gửi, Từ chối, Huỷ (Đã chuyển đơn tính từ dòng, không lưu); mã `BG-CS1-AAMM-STT` cấp lúc Lưu; dòng chụp lại gói, đơn giá, số lượng, đơn vị, chiết khấu từng chính sách | Đọc theo Báo giá · Xem ở đúng cơ sở; ghi chỉ qua hàm |
| `app.price_line`, `price_apply_discounts` | Nơi duy nhất tính tiền báo giá và đơn: thành tiền = số lượng × đơn giá; chiết khấu % cộng dồn; giờ tặng quy ra % tính vào trần; tiền chiết khấu làm tròn xuống đồng (Đ172); một dòng tối đa một chính sách tặng giờ (Đ174); quà tặng giá 0, ngoài trần; cờ cần người duyệt tích chung (Đ102) | Hàm nội bộ |
| `app.save_quotation(id, cơ hội, dòng)` | Tạo hoặc sửa Nháp, tính lại theo bảng giá hiệu lực lúc lưu (Đ169); trả cảnh báo vượt trần, không chặn (D3) | Báo giá · Tạo / Sửa |
| `app.send_quotation(id)` | Nháp → Đã gửi: tính lại mọi dòng theo giá và chính sách ngày Gửi rồi đóng băng (Đ175), trả `{id, total_amount, previous_total, warnings}` (cảnh báo `HMT_TONG_TIEN_DOI` khi tổng đổi); cần dòng; mọi em đủ họ tên, năm sinh (Đ170); hạn = ngày gửi + `quotation_validity_days` | Báo giá · Sửa |
| `app.reject_quotation`, `app.cancel_quotation` | Từ chối (lý do áp dụng cho báo giá, "Khác" bắt ghi chú); Huỷ (Đ171). Chặn khi đã có đơn đang sống (DB1b) | Báo giá · Sửa |
| `app.get_quotation` (từ migration 056 mỗi dòng trả thêm `order_id`, `order_code`, `order_status_code` của đơn đang sống sinh từ dòng đó; cấp báo giá trả `live_order_count`), `list_quotations` (từ migration 053 trả thêm `student_names`: mảng tên các em theo thứ tự dòng, cho cột Học sinh của BH-01), `export_quotations` (từ migration 054 có bộ lọc `converted`: true chỉ báo giá Đã gửi đã lên đơn còn sống, false loại các báo giá đó); từ migration 057 (Đ243) khoá `status` lọc theo tình trạng hiển thị: nhận thêm `DA_CHUYEN_DON`, các giá trị nối bằng HOẶC, `DA_GUI` chỉ gồm báo giá Đã gửi chưa chuyển hết | Bản ghi kèm dòng, chiết khấu, em; danh sách phân trang ở máy chủ, tìm theo mã, phụ huynh, SĐT, tên em (D17); xuất theo Đ105 (Trưởng cơ sở, Kế toán, Admin) | Báo giá · Xem / Xuất |
| `app.list_quotations`: sắp theo Mã (mig 1026) | `p_sort` thêm `code_desc`, `code_asc`: so chính mã theo byte (`collate "C"`), không theo `created_at` (báo giá nạp từ Sheet có `created_at` là lúc nạp). Cột Mã của BH-01 dùng hai kiểu này, mặc định `code_desc`. Các kiểu cũ giữ nguyên. |
| `app.opportunity_sales_documents` | Mã báo giá còn hiệu lực của cơ hội (trừ Từ chối và Huỷ, Đ106); DB1b thêm mã đơn | Hàm nội bộ |

Làm tròn: Đ172, Đ176 đã vào docs/spec/04 (R-TIEN-37).

### Hiệu năng
Đo trên `seed-lon` (15.000 báo giá, 30.000 dòng), Admin: `list_quotations` một trang 36 ms, trạng thái Đã gửi 17 ms, tìm tên em 14 ms, lọc theo cơ hội 2,5 ms; `get_quotation` 4 ms; `export_quotations` 5.000 dòng 215 ms. Danh sách mặc định dùng chỉ mục `quotation_branch_created_idx` (Index Only Scan, 0,29 ms).

## P5a-DB1b-1: đơn hàng, bảng và hàm ghi (migration `20261027000051`, QĐ-Đ201 đến Đ205, Đ187)
Kiểm thử: `supabase/tests/database/043_p5a_don_hang.test.sql` (148 bài), `043b_p5a_don_hang_doc_lap.test.sql` (172 bài, do agent kiểm độc lập viết, Đ209); sửa bài 006 (26 danh mục hệ thống). Luật: R-TIEN-01, 02, 03, 06, 07, 14, 35, 37, 38; R-GD-06, R-GD-08; R-CRM-16, 27; R-HT-01, 06. Hàm đọc, xuất đơn để DB1b-2.

| Hàm / bảng | Làm gì | Quyền |
|---|---|---|
| `app.sales_order`, `sales_order_line`, `sales_order_line_discount`, `sales_order_installment`, `sales_order_event` | Đơn (Nháp, Đã trình, Đã duyệt, Huỷ), dòng chụp lại giá, chiết khấu, lịch đóng tiền từng đợt, lịch sử (tạo, trình, duyệt, từ chối, huỷ). Đúng một gốc: cơ hội hoặc phiếu tái tục (`renewal_ticket_id` chưa có khoá ngoại, chờ P5b). Cờ `is_live` trên dòng đơn + chỉ mục duy nhất từng phần: một dòng báo giá không nằm trong hai đơn sống | RLS theo Đơn hàng · Xem |
| `app.create_order_from_quotation(báo giá, số dòng, điều khoản)` (migration 061: thêm điều khoản tuỳ chọn, áp trong cùng giao dịch, Đ260) | Chỉ báo giá Đã gửi; cơ hội phải L8 (R-CRM-16); dòng sao nguyên giá đã đóng băng lúc Gửi, kể cả quá hạn (R-TIEN-14) | Đơn hàng · Tạo |
| `app.create_order_from_opportunity(cơ hội, dòng, điều khoản)` (migration 061: thêm điều khoản tuỳ chọn, áp trong cùng giao dịch, Đ260) | Đơn thẳng, cơ hội phải L8; tính theo giá ngày tạo đơn bằng `price_line` | Đơn hàng · Tạo |
| `app.save_order(id, dòng, điều khoản)` | Sửa Nháp: điều khoản, lớp, ngày vào lớp (đơn từ báo giá); dòng và giờ (đơn thẳng); lịch đóng tiền tính lại | Đơn hàng · Sửa |
| `app.preview_order_students(đơn)` (migration 061, BH-07) | Mỗi dòng ghi hệ thống sẽ làm gì với em khi duyệt: `DA_CO_HO_SO`, `DUNG_HO_SO` (khớp hồ sơ có sẵn, R-CRM-27), `TAO_MOI`, `THIEU_THONG_TIN` (R-TIEN-35); kèm `duplicates` (hai em trùng họ tên và năm sinh, KD6). Hàm đọc thuần, không bị chặn khi tắt Bán hàng (Đ181) | Đơn hàng · Xem |
| Hàm nội bộ (migration 061, không mở cho rpc) | `app.find_student_match` (tách từ `find_or_create_student`), `app.order_student_duplicates` (tách từ `order_link_students`), `app.order_apply_term` (dùng chung `save_order` và hai hàm tạo đơn). Các tách này không đổi hành vi | — |
| `app.submit_order(id)` | Em đủ họ tên, năm sinh (R-TIEN-35); điều khoản; chốt người duyệt theo NGƯỜI LẬP (R-HT-06); chặn khi người duyệt không có quyền Duyệt (Đ205) | Đơn hàng · Sửa |
| `app.approve_order(id, đồng ý)` | Cần có quyền Duyệt VÀ đúng người đã chốt hoặc Admin thay (aal2); tích đồng ý khi vượt trần (Đ102); tìm hoặc tạo hồ sơ học sinh (R-CRM-27); hai em trùng tên và năm sinh thì chặn (KD6); chốt hạn đóng từng đợt; khoá đơn (R-TIEN-03) | Đơn hàng · Duyệt |
| `app.reject_order(id, lý do, ghi chú)` | Đã trình → Nháp, lý do dành cho đơn, "Khác" bắt ghi chú; lịch sử giữ lần từ chối (R-TIEN-06) | Đơn hàng · Duyệt |
| `app.cancel_order(id, lý do, ghi chú)` | R-TIEN-38, Đ202, Đ204: đơn Nháp chỉ người lập huỷ; đơn Đã trình, Đã duyệt do người duyệt đã chốt (Admin thay); chỉ khi chưa có phiếu thu; trả dòng về báo giá | Đơn hàng · Huỷ |
| `app.check_order_line_class` | Kiểm lớp (R-GD-08): bảng lớp thuộc P5b chưa có nên lớp có giá trị thì báo `HMT_LOP_CHUA_CO_BANG`; P5b thay thân hàm | Hàm nội bộ |
| `app.order_has_receipt` | Đơn đã có phiếu thu chưa: trả false cho tới DB2 | Hàm nội bộ |
| `app.quotation_has_live_order`, `quotation_converted`, `opportunity_sales_documents` | Thay hàm trống của DB1a: báo giá có đơn sống, "Đã chuyển đơn" khi mọi dòng nằm trong đơn sống; giấy tờ của cơ hội thêm mã đơn chưa huỷ (Đ106) | Hàm nội bộ |

Mã lỗi có mã `HMT_…` kèm câu tiếng Việt: `HMT_CHUA_O_L8`, `HMT_BAO_GIA_CHUA_GUI`, `HMT_DONG_DA_CO_DON`, `HMT_KHONG_CO_DONG_DE_CHUYEN`, `HMT_THIEU_DIEU_KHOAN`, `HMT_EM_THIEU_THONG_TIN`, `HMT_KHONG_CO_QUAN_LY`, `HMT_NGUOI_DUYET_THIEU_QUYEN`, `HMT_KHONG_PHAI_NGUOI_DUYET`, `HMT_CAN_TICH_DONG_Y`, `HMT_EM_TRUNG_TEN_NAM_SINH`, `HMT_KHONG_DUOC_HUY_DON`, `HMT_DON_DA_CO_PHIEU_THU`, `HMT_DON_DA_KHOA`, `HMT_LOP_CHUA_CO_BANG`.

### Hiệu năng
Đo trên `seed-lon` thêm 8.000 đơn: danh sách trang 1 theo cơ sở 4,6 ms (chỉ mục `sales_order_branch_created_idx`), lọc Đã duyệt 1,8 ms, tìm theo mã 1,7 ms, đơn của một cơ hội 4,1 ms, dòng của một đơn 2,5 ms. Tìm theo chữ quét tuần tự 12 ms ở 8.000 đơn (bảng nhỏ); khi ép dùng chỉ mục trigram thì 1 ms.

## P5a-DB1b-2: đơn hàng, hàm đọc và xuất (migration `20261027000052`, Đ105, Đ181)
Kiểm thử: `supabase/tests/database/044_p5a_don_hang_doc.test.sql` (87 bài). PR chỉ thêm hàm mới. Hàm đọc không chặn theo công tắc BAN_HANG (Đ181).

| Hàm | Làm gì | Quyền |
|---|---|---|
| `app.get_order(id)` (từ migration 062 trả thêm `gross_total`, `discount_total`; với đơn Nháp trả thêm `expected_route`, `expected_approver_id`, `expected_approver_name`, `expected_approver_can_approve`) | Bản ghi đơn (BH-05): cột đơn, tên trạng thái, mã và tên liên quan (cơ hội, báo giá, phụ huynh, điều khoản), người lập, người trình, người duyệt đã chốt, lý do huỷ, dòng kèm chiết khấu và em, lịch đóng tiền, lịch sử theo thứ tự ghi | Đơn hàng · Xem |
| `app.list_orders(bộ lọc, sắp xếp, giới hạn, vị trí)` (từ migration 060 mỗi dòng trả thêm `student_names`, mảng tên các em theo thứ tự dòng, chỉ gom cho trang đang hiện) | Danh sách phân trang ở máy chủ (50 mặc định, tối đa 100): lọc q (mã, phụ huynh, SĐT, tên em), trạng thái, cơ sở, cơ hội, báo giá, phụ huynh, của tôi, chờ tôi duyệt, ngày tạo; sắp xếp mới, cũ, tổng tiền | Đơn hàng · Xem |
| `app.export_orders(bộ lọc)` | Xuất theo cùng bộ lọc (từ migration 717 gồm cả lọc phiếu tái tục `upsale_ticket_id`; `export_quotations` và `quotation_group_counts` cũng vậy), tối đa `export_max_rows`, ghi nhật ký xuất trước khi trả (Đ105: Trưởng cơ sở trong cơ sở, Kế toán, Admin) | Đơn hàng · Xuất |

### Hiệu năng
Đo trên `seed-lon` (8.000 đơn), Trưởng cơ sở CS1: `list_orders` một trang 9 ms (lần đầu 32 ms), lọc Đã duyệt 9 ms, tìm theo mã 4 ms, tìm theo chữ 8 ms, theo cơ hội 4 ms, chờ tôi duyệt 12 ms, trang thứ 20 là 19 ms; `get_order` 4 ms (lần đầu 13 ms); `export_orders` 4.000 dòng 608 ms.
## P5a-DB1c-2: báo giá, xem thử, gói bán, chính sách chiết khấu, ghi chú (migration `20261027000055`, Đ226, Đ228)
Kiểm thử: `supabase/tests/database/046_p5a_bao_gia_xem_thu_goi_y.test.sql` (80 bài). Hàm chỉ đọc (không ghi tiền, không ghi nhật ký); công tắc BAN_HANG kiểm như `save_quotation` (Đ173). Mục d (mã đơn từng dòng trong `get_quotation`) làm sau khi đơn hàng (#107) gộp.

| Hàm | Làm gì | Quyền |
|---|---|---|
| `app.preview_quotation_lines(cơ hội, dòng)` | Xem thử báo giá khi sửa dòng: cùng khuôn đầu vào `save_quotation`, gọi CÙNG `app.price_line` với đường lưu, cùng ngày tính giá; trả từng dòng (đơn giá, giảm, thành tiền, cờ vượt trần), tổng, cảnh báo `HMT_VUOT_TRAN`; không ghi gì | Báo giá · Tạo hoặc Sửa ở cơ sở của cơ hội |
| `app.list_sellable_packages(cơ hội, loại, chữ tìm)` | Gói đang bán hôm nay kèm giá theo hình thức (giá trống = không bán), loại gói để lọc, nhóm "Hay dùng" (N gói chọn nhiều nhất trên báo giá của chính mình trong M ngày, Đ228), nhóm "Gợi ý theo cơ hội" (môn, khối của phiếu kiểm tra chưa huỷ của cơ hội); tối đa `list_page_size_max` gói | như trên (Sale không cần quyền Cấu hình bán hàng) |
| `app.list_applicable_discount_policies(cơ hội)` | Chính sách chiết khấu hiệu lực hôm nay, đúng cơ sở: mã, tên, loại (%, giờ tặng), mức tối đa, áp đúng mức, cần duyệt, loại gói áp dụng | như trên |
| `app.list_applicable_gift_policies(cơ hội)` (migration 058) | Chính sách quà tặng hiệu lực hôm nay đúng cơ sở, gói quà còn bán: mã, tên, mức số lượng tối đa, cờ cần duyệt, gói quà (mã, tên, đơn vị); cho hộp "Chọn chính sách quà tặng" của BH-02 (K06c, R-TIEN-30). Câu lỗi quà vượt mức in số lượng bỏ số 0 thừa ("không quá 2.") | Như hàm trên |
| `app.price_line` (migration 059) | Trả thêm `total_discount_percent` = % chiết khấu + giờ tặng quy ra % (số so với trần R-TIEN-29), đi vào xem thử và dòng lưu không đổi; BH-02 hiện "Tổng chiết khấu" từ số này, giao diện không tự cộng | Hàm trong, không gọi trực tiếp |
| Quyền của các hàm đọc phụ (migration 060, Đ256) | `assert_quotation_helper_access` cho phép Báo giá Tạo/Sửa HOẶC Đơn hàng Tạo/Sửa ở cơ sở của cơ hội (vẫn kiểm công tắc Bán hàng, Đ173, và cơ hội đã gộp) cho `preview_quotation_lines`, `list_sellable_packages`, `list_applicable_discount_policies`, `list_applicable_gift_policies`; đơn tạo thẳng từ cơ hội dùng được. Hàm đọc thuần của bản ghi, danh sách không bị chặn khi tắt Bán hàng (Đ181) | Báo giá hoặc Đơn hàng · Tạo, Sửa |
| Ghi chú báo giá | `QUOTATION` đăng ký trong `note_target`; `can_see_note_target` thêm loại này (quyền Báo giá · Xem ở cơ sở của báo giá); dùng `add_note`, `record_notes`, `record_history` chung | Báo giá · Xem |

Tham số mới: `quotation_popular_packages_count` (mặc định 5), `quotation_popular_window_days` (mặc định 90). "Gợi ý theo cơ hội" lấy môn, khối từ phiếu kiểm tra của cơ hội vì cơ hội chưa có cột môn, khối riêng (chờ Chat xác nhận cách lấy).

### Hiệu năng
Đo trên `seed-lon` (355 gói, 30.000 dòng báo giá), Sale CS5: `preview_quotation_lines` 3 dòng 11 ms (lần sau 3 ms); `list_sellable_packages` 100 gói 65 ms lần đầu, 23 ms lần sau; lọc loại 9 ms; tìm chữ 7 ms; `list_applicable_discount_policies` 3 ms; `record_notes` báo giá 7 ms.

## P5a-DB-O1c: tổng niêm yết, tổng chiết khấu, người duyệt dự kiến, ghi chú đơn (migration `20261028000062`, Đ270, Đ271; R-TIEN-13, R-TIEN-30, R-HT-06)
Kiểm thử: `supabase/tests/database/054_p5a_don_hang_tong_nguoi_duyet_ghi_chu.test.sql` (77 bài). Chỉ đọc; không bảng, chỉ mục mới; không đổi ma trận quyền.

| Hàm | Làm gì | Quyền |
|---|---|---|
| `app.get_quotation(id)` | Thêm `gross_total` (tổng niêm yết) và `discount_total` (tổng chiết khấu), bigint, DB cộng từ các dòng đã đóng băng (dòng ENROL; quà tặng không tính, R-TIEN-30). Tổng niêm yết trừ tổng chiết khấu bằng tổng thành tiền | Báo giá · Xem (không đổi) |
| `app.get_order(id)` | Thêm `gross_total`, `discount_total` như trên. Chỉ khi đơn Nháp: `expected_route` (QUAN_LY, TU_DUYET, THIEU), `expected_approver_id`, `expected_approver_name`, `expected_approver_can_approve` (Đ205), tính bằng `app.approval_route(created_by)` đúng như `submit_order` chốt người duyệt. Người lập chưa có quản lý trực tiếp: THIEU, người duyệt rỗng, KHÔNG báo lỗi. Đơn đã trình trở đi: các khoá này rỗng | Đơn hàng · Xem (không đổi) |
| `app.can_see_note_target` | Thêm loại `SALES_ORDER` (đăng ký ở `note_target`): Đơn hàng · Xem ở cơ sở của đơn, giống hệt nhánh báo giá của migration 055; không chặn theo công tắc Bán hàng (Đ181). Dùng cho `add_note`, `record_notes`, `record_history` | Đơn hàng · Xem |

### Hiệu năng
Đo trên `seed-lon` (8.000 đơn, 15.000 báo giá), Trưởng cơ sở CS5: `get_order` 22 ms lần đầu, 4 ms lần sau; `get_quotation` 10 ms lần đầu, 5 ms lần sau; hai phép cộng tổng đi qua chỉ mục `(order_id, line_no)` và `(quotation_id, line_no)`; quyền xem ghi chú đơn 3 ms.

## P5a-DB-O2c: tự duyệt khi Trưởng cơ sở trình, bốn cờ quyền của đơn (migration `20261029000063`, Đ283; Q-P6, Đ102, R-HT-06)
Kiểm thử: `supabase/tests/database/055_p5a_don_hang_tu_duyet_co_quyen.test.sql` (67 bài) và 043b (sửa theo luật mới). Đụng đường ghi tiền (duyệt đơn) nên có kiểm độc lập (Đ209, Đ216).

| Hàm | Làm gì | Quyền |
|---|---|---|
| `app.order_approve_core(đơn, đã tích, duyệt thay, ghi chú)` (nội bộ, không mở cho rpc) | Lõi của duyệt đơn tách từ `approve_order`: đọc LẠI đơn theo id; Đ102 (cần tích mà chưa tích thì `HMT_CAN_TICH_DONG_Y`); R-TIEN-35 (em đủ họ tên, năm sinh); R-GD-08 (lớp); R-CRM-27 và KD6 (tìm hoặc tạo hồ sơ học sinh, trùng thì chặn); chốt hạn đóng tiền; chuyển Đã duyệt; sự kiện `DUYET` kèm ghi chú | Chỉ gọi từ `approve_order`, `submit_order` sau khi các hàm đó đã kiểm quyền |
| `app.approve_order(đơn, đã tích)` | Giữ chữ ký, quyền, các kiểm (trạng thái Đã trình, đúng người duyệt đã chốt, Bán hàng bật); thân gọi lõi | Đơn hàng · Duyệt ở cơ sở |
| `app.submit_order(đơn, đã tích = false)` (bỏ chữ ký một tham số, lời gọi một tham số vẫn chạy nhờ mặc định) | Trình như cũ. **Đường TU_DUYET mà người gọi chính là người lập (Trưởng cơ sở):** trong cùng giao dịch Đã trình (sự kiện `TRINH`) rồi Đã duyệt (sự kiện `DUYET`, ghi chú "Tự duyệt"), đúng mọi điều kiện của `approve_order` (kể cả Đ102 với `p_acknowledged`); lỗi thì lùi cả giao dịch, đơn vẫn Nháp. Người khác trình đơn Nháp của Trưởng cơ sở thì chỉ thành Đã trình. Đường QUAN_LY giữ nguyên, `p_acknowledged` bị bỏ qua. Kết quả `{id, approver_id, route, status, auto_approved}` | Đơn hàng · Sửa ở cơ sở của đơn |
| `app.get_order(id)` | Thêm `can_submit`, `can_cancel`, `can_approve`, `can_reject`: tính bằng đúng các hàm không báo lỗi mà hàm ghi dùng (`can_see_branch`, `feature_enabled`, `can_approve_as_manager`, `order_has_receipt`); chỉ xét quyền và trạng thái, không xét dữ liệu (thiếu điều khoản, em thiếu năm sinh, chưa có quản lý... do hàm ghi báo lúc bấm) | Đơn hàng · Xem (không đổi) |

Bài 055 so mọi cờ với việc hàm ghi chạy được hay bị chặn (11 vai x 6 đơn x 4 cờ, kể cả Admin chưa xác thực hai bước, tắt Bán hàng, đơn cơ sở khác). `order_has_receipt` vẫn là bản tạm (luôn trả không) tới DB2 (Đ284).

### Hiệu năng
Đo trên `seed-lon` (8.000 đơn), Trưởng cơ sở CS5: `get_order` 26 ms lần đầu, 5 ms lần sau (đơn Nháp, có cờ); đơn Đã trình 5 ms. Không bảng, chỉ mục mới.


## T2 (04/11/2026, migration 065; Đ286, spec 04 R-V2-04, R-V2-31)
- **SĐT thứ hai:** `app.parent.phone_2` và `app.lead.parent_phone_2` (đúng 10 số bắt đầu 0, như số chính). Chỉ mục `parent_phone_2_idx`, `lead_phone_2_idx` (khớp, kiểm trùng); ô tìm kiếm phụ huynh (`search_text`) tìm được cả số thứ hai.
- **Khớp phụ huynh theo cả hai số:** `app.find_or_create_parent(..., p_phone_2 default null)`: số chính hoặc số thứ hai trùng số chính hoặc số thứ hai của hồ sơ nào thì dùng hồ sơ đó (còn dùng trước, rồi cũ nhất; không ghi đè tên); hồ sơ chưa có số thứ hai thì được điền số thứ hai mới. Không khớp thì tạo mới. Sai độ dài báo `HMT_SDT_SAI`.
- **Kiểm trùng khi tạo lead:** `app.find_duplicate_contacts` khớp cả số thứ hai; vẫn chỉ cảnh báo.
- **Cột mới:** phụ huynh `relative_name` (người thân); học sinh `gender` (NAM, NU), `school_type`, `grade` (1 đến 12, chỉ mục `student_grade_idx`). Học sinh không có SĐT riêng (anh chốt 04/11).
- Hàm tạo cơ hội từ lead chưa truyền số thứ hai của lead (làm cùng nạp cơ hội ở T4).

## T3 (04/11/2026): nhóm con mới, danh mục 33 (migration 066)

- **Nhóm con mới** (chỉ dữ liệu, không hàm mới): L4E đến L4H dưới L4; L7M đến L7S dưới L7 (tên theo Config mới 04/11). Xếp liền sau L4D và L7L. Người dùng chọn tay như các nhóm con L4, L7 khác.
- **Danh mục 33 "Lý do bỏ qua test"** (dùng ở `app.change_opportunity_stage`, R-CRM-14, R-V2-03): giá trị còn hiệu lực là `BQ1` đến `BQ5`; `BQ5` "Lý do khác" bắt buộc ghi chú. Bốn mã cũ (`HOC_SINH_CU`, `PH_KHONG_MUON`, `CO_KET_QUA_NOI_KHAC`, `KHAC`) chuyển Ngừng, không xoá, vì cơ hội đã ghi có thể đang dùng.

## T3b (04/11/2026): nhóm con L5, L6 theo Config mới (migration 067)

Anh Trường chốt theo Config mới (bản cuối). Dữ liệu hiện chỉ là dữ liệu giả nên không chuyển mã cũ sang mã mới trong migration.

- **Danh mục:** L6 đánh lại A đến G (L6A chưa có kết quả test, L6B có kết quả cần phân loại, L6C xuất sắc … L6G yếu; mã L6A đến L6F đổi nghĩa một lần). L5B đổi tên theo Config (nghĩa giữ: đã xếp lịch test). L5P, L5Q chuyển Ngừng. Lý do huỷ test "Trung tâm không xếp được lịch test" giữ, nối sang L5M.
- **Hàm đổi (migration 067):**
  - `app.opportunity_l5_substage`: bỏ nhánh L5P.
  - `app.submit_student_test` (Nộp bài): cơ hội từ L5 trở xuống tự lên L6, nhóm con L6A (R-CRM-13).
  - `app.complete_student_test` (Hoàn thành): cơ hội từ L5 trở xuống lên L6B; đang L6A chuyển L6B; nhóm con L6 khác (đã chọn tay) giữ nguyên.
  - `app.change_opportunity_stage`: người dùng không tay đổi về L6A, L6B (mã lỗi `HMT_L6A_HE_THONG`, câu lỗi nêu cả hai); chọn tay L6C đến L6G.
- **Giao diện:** `oppStage.ts` ô Sub-stage ở L6 không cho chọn L6A, L6B.

## Bảng giá theo gói, thêm nhiều giá một lần (migration 075, anh chốt 06/11)

- Màn Bảng giá (CH-03) làm **theo gói**: giá lưu từng gói (R-TIEN-10, spec 02), không có "bản bảng giá" và dòng theo nhóm như khung CH03 (khung vẽ theo nhóm Loại gói · Môn · Khối). Nhóm Loại gói, Môn, Khối chỉ là nhóm hiển thị. Nếu về sau muốn giá theo nhóm thì là thay đổi lớn, cần phân tích riêng.
- `app.list_package_prices(ngày, bộ lọc, limit, offset)`: gói kèm giá hiệu lực offline, online tại ngày; trạng thái `CO_GIA`, `CHUA_CO_GIA` (chưa có dòng giá, chờ cập nhật), `KHONG_BAN` (dòng giá để trống, hoặc dịch vụ, tài liệu không có online, R-TIEN-15); xếp theo loại gói, môn, khối; phân trang ở máy chủ. Quyền Cấu hình bán hàng · Xem.
- `app.package_ids_for_filter(bộ lọc)` (Admin): chọn tất cả gói đang bán theo bộ lọc, kèm loại gói.
- `app.add_package_prices(ngày hiệu lực, dòng)` (Admin): thêm nhiều dòng giá một giao dịch qua `add_package_price`; sai một dòng thì hoàn tác cả lần. Dòng giá chỉ thêm, không sửa (R-TIEN-14).
- Gói bán (CH-01): không cần hàm mới; dùng `save_sales_package` và `set_config_active` (Ngừng bán, Dùng lại).

## Duyệt, Từ chối đơn hàng và vượt trần chỉ cảnh báo (migration 077, anh chốt 06/11: A1, A4)

- Giao diện BH-07: nút **Duyệt**, **Từ chối** ở đơn Đã trình theo `get_order.can_approve`, `can_reject` (người duyệt đã chốt lúc trình, Admin duyệt thay khi vắng). Hộp Duyệt: tóm tắt, từng dòng (hồ sơ học sinh "dùng HS… / sẽ tạo hồ sơ mới"), cảnh báo vượt trần, bấm Duyệt hoặc Từ chối. Từ chối chọn lý do từ danh mục "Lý do từ chối" áp dụng cho đơn; "Khác" bắt ghi chú; đơn về Nháp.
- `app.order_approve_core` (dùng chung cho `approve_order` và tự duyệt khi Trưởng cơ sở trình): bỏ yêu cầu tích đồng ý (`HMT_CAN_TICH_DONG_Y`); `p_acknowledged` giữ cho tương thích, không còn tác dụng. Sự kiện DUYET ghi "Duyệt đơn vượt trần N%: dòng X Y%". Trần = tham số `discount_total_cap_percent`.
- Còn chờ: sửa đơn Nháp (UI-O3), tạo đơn từ cơ hội (UI-O4, BH-11), chip chiết khấu, BH03_in, ưu đãi linh hoạt (chờ anh chốt A2), nạp Số dư.

## Sửa đơn Nháp, trình lại chưa sửa (migration 079, anh chốt 06/11: B1, B2, Q-29, Q-31)

- `app.edit_order(đơn, danh sách sửa, điều khoản)`: sửa đơn **Nháp** tại chỗ, cả đơn lập thẳng từ cơ hội và đơn chuyển từ báo giá (B1). Mỗi phần tử `{line_no, quantity?, delivery_mode_code?, discounts?, remove?}`; dòng không nêu giữ nguyên. Tính lại bằng `price_line` theo bảng giá tại ngày tính giá của đơn (R-TIEN-14) **cho mọi dòng được sửa** (anh chốt 07/11: báo giá chỉ là giấy in gửi phụ huynh, chuyển lên đơn là đi tắt; đóng băng chỉ áp dụng lúc chuyển báo giá thành đơn, không áp dụng sau khi sửa đơn); dòng giữ học sinh, gói, liên kết dòng báo giá; bỏ dòng thì đánh lại số dòng; đơn cần ít nhất một dòng. `save_order` giữ nguyên (lớp, ngày vào lớp). Thêm dòng, thêm em: để bước Tạo đơn từ cơ hội (B2).
- Sự kiện mới `SUA` ghi mỗi lần sửa có đổi: "Sửa đơn: …" hoặc, với đơn từ báo giá, "Đơn đã sửa so với báo giá <mã>: …" kèm giá trị cũ, mới (Q-31); không đổi gì thì không ghi.
- `app.submit_order` giữ mọi kiểm cũ; thêm ghi chú "Trình lại, chưa sửa từ lần bị từ chối" vào sự kiện Trình khi đơn vừa bị từ chối và chưa có sự kiện SUA sau đó (Q-29, `order_resubmitted_unedited`).
- **Dòng thời gian một cột (migration 080; Q-48, Q-51, Q-52, Q-53):** Đơn hàng và Phiếu thu hiện mọi sự kiện ở cột phải "Ghi chú & hoạt động", mỗi lần lưu một mục; bỏ khối "Lịch sử xử lý" cuối trang đơn và nhãn "Lịch sử xử lý" của phiếu thu. `sales_order_event.total_amount` là ảnh chụp tổng tiền lúc ghi sự kiện (`order_add_event` ghi cho mọi sự kiện mới, sự kiện cũ để trống): giao diện hiện "Tổng tiền" ở Tạo, Duyệt, và cũ → mới ở Sửa (cũ lấy từ sự kiện liền trước), nên các trường tình trạng, tổng tiền, điều khoản, lý do huỷ không còn hiện thành mục "thay đổi" riêng. `edit_order` ghi lời nhật ký SUA là một tiêu đề cộng mỗi thay đổi một dòng. `get_order` trả `total_amount` của từng sự kiện. Phiếu thu thành loại ghi chú `RECEIPT`: xem và viết ghi chú theo quyền Phiếu thu · Xem ở cơ sở của phiếu (Kế toán toàn hệ thống và Admin thấy mọi cơ sở). Báo giá và các màn khác không đổi.
- **Nút và bảng dòng khi sửa (canvas bổ sung v6, Q-49, Q-50, Q-56, Q-58):** Đơn hàng và Phiếu thu: xem thì thanh tiêu đề có Sửa đơn (phiếu thu: Sửa) và Hành động, hàng dưới chỉ có nút chuyển giai đoạn (Trình duyệt, Trình quản lý; Trình lại khi vừa bị từ chối); đang sửa thì thanh tiêu đề có Lưu (nút chính), Huỷ và Hành động, nút trình khoá kèm "Lưu hoặc Huỷ rồi mới trình". Bảng dòng đơn (xem và sửa) đủ 11 cột (Học sinh, Sản phẩm, Hình thức, Mã lớp, Ngày vào lớp, Số lượng, Đơn giá, Loại chiết khấu, %, Giảm, Thành tiền; Mã lớp, Ngày vào lớp để trống chờ Đào tạo); khi sửa chỉ Hình thức, Số lượng, chiết khấu là ô nhập, đổi gì đó thì các số tiền hiện mờ (giữ giá trị lần lưu trước) kèm dòng "Chưa tính lại, bấm Lưu để cập nhật." ngay trên bảng; giao diện không tính tiền. Trình lại mà chưa sửa từ lần bị từ chối thì hiện hộp xác nhận (không chặn). **Migration 081:** `app.receipt_resubmitted_unedited` và `submit_receipt` ghi "Gửi lại, chưa sửa từ lần bị từ chối" vào sự kiện Gửi (GUI) như đơn (Q-29); phiếu bị kế toán từ chối thì gửi lại vẫn đi từ bước quản lý (R-TIEN-06, TD14), hộp xác nhận nhắc điều này.
- **Thêm dòng khi sửa đơn Nháp và người duyệt bị khoá (migration 082; Q-63, Q-67):** `app.edit_order` nhận thêm phần tử `{add: {kind, prospect_student_id, package_id, delivery_mode_code, quantity, discounts, gift_policy_id}}` (hàm nội bộ `app.order_add_priced_line` dựng dòng: tính giá `price_line` theo ngày tính giá của đơn, kiểm em thuộc cơ hội Đ83, nối số dòng); nhật ký SUA ghi "thêm dòng N (mã gói)". Đơn không sinh từ cơ hội thì chặn `HMT_DON_KHONG_CO_CO_HOI`. Dòng mới chọn chiết khấu (loại, %) ngay lúc thêm như dòng cũ, máy chủ tính khi Lưu, một lần Lưu là xong (Q-69); vượt trần chiết khấu chỉ cảnh báo (R-V2-11); nhật ký ghi "thêm dòng N (mã gói): số giờ, chiết khấu %, tặng giờ". `submit_order`, `submit_receipt`: người duyệt đã chốt đang BỊ KHOÁ thì mã `HMT_NGUOI_DUYET_BI_KHOA` với câu "Quản lý trực tiếp của người lập đang bị khoá nên chưa trình được. Nhờ Admin mở khoá hoặc đặt lại Quản lý trực tiếp."; thiếu quyền Duyệt ở cơ sở giữ `HMT_NGUOI_DUYET_THIEU_QUYEN`. `get_order.expected_block` (chỉ đơn Nháp: `KHONG_CO_QUAN_LY`, `NGUOI_DUYET_BI_KHOA`, `NGUOI_DUYET_THIEU_QUYEN`, null) để dải thông báo cạnh nút trình (Q-62) dùng lại. Giao diện: nút "Thêm dòng" dưới bảng sửa mở hộp Chọn gói của Báo giá; dòng mới chọn em, hình thức, số lượng, máy chủ tính giá khi Lưu. Khung `BH05_vao_tai_tuc_sua` (đơn từ phiếu tái tục) chưa làm vì chưa có phiếu tái tục; `BH05_chan_em_sua`, `BH05_chua_ql_sua` đã áp (em thiếu năm sinh báo ngay khi sửa; người lập chưa có quản lý thấy "bạn chưa có quản lý trực tiếp").
- Giao diện: nút **Sửa đơn** ở đơn Nháp (quyền Sửa, máy tính); đơn bị từ chối: "Sửa đơn" là nút chính, "Trình duyệt" phụ kèm nhắc lý do, banner có đường dẫn "Sửa đơn"; Trình khi chưa sửa thì hộp xác nhận "Đơn chưa sửa từ lần bị từ chối. Vẫn trình?" (khuôn K08, canvas chưa có khung). Dòng thời gian hiện **tên** điều khoản thay mã nội bộ; hộp Duyệt hiện dòng "Đơn đã sửa so với báo giá".

## E60 / CHUNG-20: Huỷ lead nhập nhầm (migration `20261119000508`)

Anh Trường duyệt 19/11/2026, phương án A (chỉ Lead; cơ hội, phụ huynh, học sinh không đổi). Không xoá cứng.

**26/11/2026 (anh chốt, migration `20261127000704`):** không còn chỉ Admin; thêm huỷ hàng loạt, khôi phục, «Thùng rác» (R-CRM-45, R-CRM-46). Giao diện: nút «Huỷ», «Khôi phục» khi chọn dòng ở danh sách Lead; mục tương ứng ở menu «Hành động» của bản ghi.

| Hàm hoặc đối tượng | Việc |
|---|---|
| `app.cancel_wrong_lead(p_id, p_reason)` | Quyền Lead · Huỷ (R-CRM-45): toàn hệ thống (Admin), cơ sở mình (Trưởng cơ sở), lead mình phụ trách (Tư vấn). Lý do bắt buộc. Chỉ lead Đang dùng. Chặn khi lead đã có cơ hội (`HMT_LEAD_CO_CO_HOI`) hoặc lịch hẹn (`HMT_LEAD_CO_LICH_HEN`). Đổi sang `DA_HUY`, ghi ghi chú, nhật ký. |
| `app.cancel_wrong_leads(p_ids, p_reason)` | Huỷ nhiều lead một lý do. Cần phạm vi cơ sở trở lên; phạm vi cơ sở tối đa `lead_cancel_bulk_max` mỗi lần (`HMT_HUY_QUA_NHIEU`). Mỗi lead qua đủ luật huỷ từng cái; trả `{done, skipped: [{id, code, reason}]}`. |
| `app.restore_cancelled_leads(p_ids)` | Chỉ Admin (R-CRM-46). Lead `DA_HUY` về `DANG_DUNG`; số điện thoại đang có lead hoặc cơ hội Đang dùng thì bỏ qua kèm mã bản đó; lý do huỷ cũ ghi vào ghi chú. |
| `app.lead_cancel_options()` | `{single, bulk, bulk_max, restore}` để giao diện ẩn hiện nút. |
| `app.list_lead_import_batches()` | (mig 711) Các lần nhập còn gắn lead, cho ô lọc «Lần nhập»; phạm vi theo Lead · Xem. `app.import_leads` ghi `lead.import_batch_id` = dòng `lead_import_log`; `list_leads`, `lead_board`, `lead_group_counts`, `export_leads` nhận bộ lọc `import_batch_id`. Huỷ cả lô: lọc rồi huỷ hàng loạt (R-CRM-45). |
| Bộ lọc `trash` của `list_leads`, `lead_group_counts`, `export_leads` | «Thùng rác»: chỉ `DA_GOP`, `DA_HUY`, kèm `cancel_reason`. `include_merged` không còn kéo theo lead đã huỷ. |
| `app.lead.record_status = 'DA_HUY'` + cột `cancel_reason`, `cancelled_at`, `cancelled_by` | Ràng buộc: có `DA_HUY` thì có đủ ba cột này, và ngược lại. |
| Trigger `lead_a_da_huy_chi_xem` | Lead đã huỷ không sửa được (`HMT_LEAD_DA_HUY`), kể cả gộp trùng, đổi giai đoạn. |
| Trigger `opportunity_chan_lead_da_huy`, `appointment_chan_lead_da_huy` | Không tạo cơ hội, lịch hẹn mới cho lead đã huỷ (`HMT_LEAD_DA_HUY`). |

Lead đã huỷ tự ẩn khỏi danh sách mặc định và không tính trùng SĐT vì các hàm đang lọc `record_status = 'DANG_DUNG'`. Giao diện (hộp K08, chip «Đã huỷ» của Admin, banner ở bản ghi lead) làm ở PR sau.

## E67 (KHẨN): cảnh báo trùng SĐT không lộ hồ sơ ngoài phạm vi (migration `20261121000514`)

`app.find_duplicate_contacts(p_phone, p_exclude_lead_id)` (TS-03, TS-14): hồ sơ ngoài phạm vi người xem (`visible = false`) trả `id`, `code`, `label`, `branch_code` đều `null`; người xem chỉ biết «đã có trong hệ thống» (giao diện hiện «Hồ sơ ngoài phạm vi bạn xem»). Hồ sơ trong phạm vi trả đủ như cũ. Thay quy ước cũ «lộ mã và cơ sở, không lộ tên» (bài 017 đã sửa).

## Danh sách em: Thêm, Sửa, Bỏ em (migration 586, Code B, 20/11/2026)
Dùng cho thẻ em và hộp «Thêm em» ở hồ sơ lead, cơ hội (TS-02, TS-06, TS-08, TS-15). Cả ba trả lại DANH SÁCH EM đầy đủ (cùng dạng `prospect_students_json` của get_lead, get_opportunity) để màn tải lại một lần.
| Hàm | Ai gọi | Việc | Luật, lỗi |
|---|---|---|---|
| `app.add_prospect_student(loại, id hồ sơ cha, dữ liệu)` | Quyền Sửa lead hoặc cơ hội ở cơ sở của hồ sơ | Em mới (`full_name` bắt buộc, `birth_date`, `birth_year`, `school`, `self_rating`, `goal`) hoặc, chỉ cơ hội, `student_id` = chọn con có sẵn của phụ huynh | R-CRM-23: tối đa `prospect_max_students` (HMT_EM_TOI_DA); em mới chỉ bắt buộc họ tên (HMT_THIEU_TEN_EM); năm sinh 4 chữ số (HMT_NAM_SINH_SAI); chọn con có sẵn chỉ ở cơ hội (HMT_EM_CHI_O_CO_HOI), con của phụ huynh đó (HMT_EM_KHAC_PHU_HUYNH), chưa có trong danh sách (HMT_EM_TRUNG). R-CRM-03: từ L5 bắt buộc năm sinh (HMT_THIEU_HOC_SINH). Không tạo hồ sơ học sinh (R-CRM-27) |
| `app.update_prospect_student(id dòng em, dữ liệu)` | Quyền Sửa hồ sơ cha; dòng đã gắn học sinh cần thêm Học sinh · Sửa | Ghi đè ô nào có trong dữ liệu; dòng gắn học sinh thì sửa luôn hồ sơ học sinh | R-CRM-26, 27; không xoá trống họ tên; từ L5 giữ tên và năm sinh |
| `app.remove_prospect_student(id dòng em)` | Quyền Sửa hồ sơ cha | Bỏ em khỏi danh sách (không xoá hồ sơ học sinh) | Em đã có phiếu kiểm tra, dòng báo giá hoặc dòng đơn thì không bỏ (HMT_EM_DANG_DUNG); từ L5 cơ hội còn ít nhất một em (HMT_EM_CUOI) |
Chung: hồ sơ đã gộp chỉ xem (HMT_BAN_GHI_DA_GOP); hàm trong `app.prospect_guard` khoá hồ sơ cha, kiểm quyền; khách (anon) không gọi được.
**Bỏ em là xoá dòng thật** (khác quy ước «không xoá cứng»): dòng em chỉ là ghi nhận trong danh sách, không phải hồ sơ nghiệp vụ. Trigger chặn xoá của bảng `prospect_student` được thay bằng bản chỉ mở khi `remove_prospect_student` bật cờ `hmt.prospect_remove` trong giao dịch của nó; mọi đường xoá khác vẫn báo HMT_KHONG_XOA; `audit_log` vẫn ghi dòng bị bỏ.

## Chọn em khi tạo cơ hội, Thêm em vào cơ hội cũ (migration 595, Code B, 21/11/2026)
Dùng cho hộp TS-06 «Tạo cơ hội từ lead». Trước đây chỉ chép em đầu của lead.
| Hàm | Ai gọi | Việc | Luật, lỗi |
|---|---|---|---|
| `app.create_opportunity(lead, p_data, p_confirm_existing, p_student_ids)` | Quyền Cơ hội · Tạo và Lead · Xem ở cơ sở của lead (như trước) | Thêm tham số `p_student_ids` (id dòng em của lead): `null` = chép TẤT CẢ em, mảng rỗng = 0 em. Bản ba tham số bị bỏ (gọi cũ vẫn chạy, `p_data` ghi đè em đầu như trước) | R-CRM-23: mặc định chọn hết, được chọn 0 em; em không thuộc lead (HMT_EM_KHONG_THUOC_LEAD); em trùng (cùng hồ sơ học sinh, hoặc cùng họ tên chuẩn hoá và năm sinh) chỉ chép một dòng; vượt `prospect_max_students` (HMT_EM_TOI_DA). Các luật khác giữ nguyên (C4C, R-CRM-01, R-CRM-09) |
| `app.add_lead_students_to_opportunity(cơ hội, p_student_ids)` | Quyền Sửa cơ hội và Xem lead ở cơ sở của cơ hội | «Thêm em vào cơ hội cũ»: chép em của CHÍNH lead đã sinh cơ hội đó (`null` = tất cả); bỏ em đã có; trả danh sách em đầy đủ | HMT_EM_KHONG_THUOC_LEAD; HMT_EM_TOI_DA (chặn cả thao tác); từ L5 mỗi em phải có tên và năm sinh (R-CRM-03, HMT_THIEU_HOC_SINH); cơ hội đã gộp chỉ xem (HMT_BAN_GHI_DA_GOP) |
Hàm trong `app.prospect_copy_lines` dùng chung hai hàm trên (không mở cho API).

## Tạo cơ hội trực tiếp, không qua lead (migration 672, Code E, 26/11/2026)
`app.opportunity.lead_id` được phép trống; **trống = cơ hội tạo trực tiếp** (báo cáo dùng điều kiện này). Phần giao diện làm ở thẻ sau.

| Hàm | Ai gọi | Việc | Luật, lỗi |
|---|---|---|---|
| `app.create_opportunity_direct(p_data, p_students, p_confirm_duplicate, p_parent_id)` | Quyền Cơ hội · Tạo ở cơ sở của cơ hội; giao người khác cần Giao việc; có em thì cần thêm Cơ hội · Sửa | Tạo cơ hội L1 với phụ huynh có sẵn (`p_parent_id`) hoặc mới (`parent_name`, `parent_phone`), nguồn, người phụ trách, nhu cầu, danh sách em. Trả `{id, code, parent_id, parent_code}` | R-CRM-01: trùng SĐT với lead, cơ hội đang dùng thì `HMT_SDT_TRUNG` kèm mã (ngoài phạm vi không lộ mã), xác nhận lần hai mới tạo. R-CRM-23 (`HMT_EM_TOI_DA`, `HMT_THIEU_TEN_EM`), R-CRM-27/28, spec 06 mục 1.1 (`HMT_THIEU_NGUON`, `HMT_NGUON_SAI`) |

Hàm trong (không mở cho API): `app.assert_new_source`, `app.assert_no_phone_duplicate`. `list_opportunities`, `export_opportunities` nối lead bằng left join; `add_lead_students_to_opportunity` báo `HMT_CO_HOI_KHONG_CO_LEAD` khi cơ hội không có lead. R-CRM-03 (từ L5 em đủ tên, năm sinh) vẫn do trigger cơ hội kiểm.

Lọc «Tạo trực tiếp» (migration 706, E-27-14): `list_opportunities`, `opportunity_board`, `opportunity_group_counts`, `export_opportunities` nhận thêm `p_filters.direct_only` (true = chỉ cơ hội có `lead_id` trống, R-CRM-01). Quyền và phạm vi cơ sở không đổi. Màn Cơ hội: lọc nhanh «Cách tạo · Tạo trực tiếp (n)», n = tổng của danh sách đang xem khi thêm lọc này. Kiểm thử: `supabase/tests/database/706_co_hoi_loc_tao_truc_tiep.test.sql`.

Hình thức học (migration 851, anh chốt 13/12/2026): cột `study_mode_code` (danh mục `STUDY_MODE`: Offline, Online; trống được, không mặc định) trên `app.lead` và `app.opportunity`. `create_lead`, `update_lead`, `create_opportunity` (chép từ lead, `p_data` ghi đè), `create_opportunity_direct`, `update_opportunity` nhận `study_mode_code` (kiểm danh mục còn dùng). `list_leads`, `lead_board`, `list_opportunities`, `opportunity_board`, `export_*` nhận lọc `p_filters.study_mode` (mảng mã) và trả `study_mode_code`; `lead_group_counts`, `opportunity_group_counts` nhận Group By `study_mode`. Nạp `05_COHOI` (`app.import_one_opportunity`) thêm hai cột tuỳ chọn: `hinh_thuc` (tên hoặc mã; trống thì để trống; sai thì `HMT_NAP_HINH_THUC_SAI`) và `ngay_chot_don_sheet` (yyyy-mm-dd, bắt buộc khi `nhom_con` = L8D, không ở tương lai; chỉ dùng cho L8D). L8D chỉ nhận khi giai đoạn L8 và cơ sở đã bật `opp_l8_external_order_enabled` (`HMT_NAP_L8D_TAT`).

## Lead có cơ hội không về C1 (migration 945, Q-123, anh OK 22/12)
- `app.change_lead_stage`: lead có cơ hội đang dùng (`opportunity.record_status = 'DANG_DUNG'`) không chuyển về C1 «Data mới» (`HMT_LEAD_CO_CO_HOI_VE_C1`). Áp cho mọi đường đổi giai đoạn: kéo thả Kanban, chọn ở bản ghi, giao kèm giai đoạn. Lead đang ở C1 sẵn thì không chặn.
- `app.lead_board`: mỗi thẻ thêm `has_opportunity`; giao diện Kanban và thanh giai đoạn ở bản ghi lead báo lỗi ngay, không gọi máy chủ.
- Kiểm thử: `supabase/tests/database/945_lead_co_co_hoi_khong_ve_c1.test.sql`, Vitest `leadStage.test.ts`.

Sắp xếp hai chiều ở danh sách Lead (migration 956, Soi UX 22/12 lô TS-L4): `app.list_leads` và `app.export_leads` nhận thêm `p_sort` = `name_desc`, `next_appointment_desc`, `code_asc`, `code_desc`, `stage_asc`, `stage_desc` (giá trị cũ giữ nghĩa; giá trị lạ về mặc định mới nhất trước; thứ tự phụ luôn mới nhất trước rồi `id`). Màn Lead: bấm tiêu đề cột Phụ huynh, Mã, Stage, Lịch hẹn kế tiếp đi tăng → giảm → bỏ. Chưa sắp theo Sale phụ trách.

Mig 1002 (Soi UX Tuyển sinh 23/12, TS 34, 42, 48, 56):
- `app.list_my_work` (chép mig 972): việc chờ duyệt không gắn phụ huynh gom MỘT thẻ (`group_key = 'APPROVAL'`) thay vì mỗi việc một thẻ cùng tên. Số đếm theo việc không đổi. Luật «chờ duyệt quá N giờ lên Làm ngay» chưa làm (chờ chốt).
- `app.import_leads` (chép mig 986): dòng Trùng SĐT trả thêm `dup_id`, `dup_kind` (LEAD/PARENT) khi người nhập xem được hồ sơ trùng; ngoài phạm vi thì null (E67). Màn Nhập lead: mã trùng là liên kết mở tab mới.
- Mig 1117 (Soi UX TS 56, vá thân `app.import_leads` đúng một chỗ): dòng Lỗi mà SĐT cũng trùng trả thêm `dup_id`, `dup_kind`, `dup_code`, cùng luật 1002: ngoài phạm vi thì null (E67); trùng lead của dòng trước trong file thì không có id, mã vẫn có. Màn Nhập lead: mã trong câu «Cũng trùng SĐT với …» là liên kết mở tab mới. File không có cột Channel mà ghi Medium thì `sourceHints` kiểm Medium theo Channel mặc định; chưa chọn Channel mặc định thì báo «Medium … cần Channel».
- `app.list_student_tests` (chép mig 773): trả thêm `parent_phone`; danh sách Phiếu Test hiện SĐT dưới tên phụ huynh.
- `app.test_grade_suggestion(năm sinh, cơ sở)` (mới, người đã đăng nhập gọi được): mã Khối gợi ý theo luật khối mig 950 (`app.student_grade`), chỉ trả mã có trong danh mục GRADE đang dùng. Hộp Tạo phiếu Test điền sẵn Khối, người dùng đổi được.
- Kiểm thử: `supabase/tests/database/1002_viec_cho_duyet_mot_the_ma_trung_mo_duoc.test.sql`, Vitest `importMapping.test.ts` (`dupHref`).

- **R-GV-13 (Ra soát, Chat 03:40):** phạm vi DUOC_PHAN_CONG (giáo viên, trợ giảng chấm test) không thấy tên, SĐT phụ huynh.
  - `list_student_tests`, `export_student_tests` (chép 902) trả null cho hai cột này.
  - `student_test_filtered` (chép 863) với phạm vi này chỉ tìm theo mã phiếu, tên học sinh, tên đề (không theo mã cũ: mã cũ dữ liệu nạp có dạng «SĐT|tên|ngày sinh»). Trước đây tìm cả `search_text` (có SĐT phụ huynh) nên giáo viên gõ SĐT là dò được: lỗi có từ mig 030, sửa ở đây.
