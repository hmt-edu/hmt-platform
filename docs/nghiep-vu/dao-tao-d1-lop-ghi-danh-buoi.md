# Đào tạo D1: Lớp, Ghi danh, Sổ giờ, Buổi học, Điểm danh (DB)

> **26/11/2026, anh Trường chốt luật điểm danh và Hoàn thành buổi mới (CHƯA làm trong mã):** R-DD-02 đến R-DD-06, R-GIO-06, R-GIO-07, R-GIO-09 đến R-GIO-12, R-GV-05, R-V2-35 (và làm rõ R-GV-04, R-V2-20: mã đã tính em Đi muộn) trong `docs/spec/04-luat-nghiep-vu.md`. Phần dưới mô tả mã đang chạy. Những chỗ mã sẽ phải đổi: điều kiện Hoàn thành xét thêm hai cột khớp; chép ô giáo viên sang ô vận hành; dấu Đúng/Trễ hạn tách khỏi lúc Hoàn thành; Hoàn thành tay, nhập thay, Hoàn thành hàng loạt; cờ vắng và báo cáo chỉ đọc cột giáo viên.

Làm bởi Code 2, 10/11/2026. Migration 100 (Lớp), 101 (Ghi danh, Sổ giờ), 102 (Buổi, Điểm danh, Trừ giờ). **Gộp sau #205 và Q-137.**
Luật: `docs/spec/04` mục 3 (R-GD), 4 (R-LOP), 5 (R-BUOI, R-GIO), 6 (R-DD), 7 (R-GV-08); R-V2-17..21. Chưa có giao diện (D3) và chưa nạp dữ liệu cũ (D1e).

## Bảng

| Bảng                                                          | Việc                                                                                                |
| ------------------------------------------------------------- | --------------------------------------------------------------------------------------------------- |
| `app.class_group`                                             | Nhóm lớp (R-LOP-14), không có mã riêng                                                              |
| `app.class`                                                   | Lớp; mã cấp bằng `issue_class_code`; tình trạng duyệt `status_code`                                 |
| `app.class_slot`                                              | Khung giờ thời khoá biểu (thứ, giờ, giáo viên, trợ giảng, phòng, lặp mỗi N tuần, ngày buổi đầu)     |
| `app.class_event`                                             | Lịch sử lớp (chỉ thêm)                                                                              |
| `app.class_session`                                           | Buổi học (không có mã cho người đọc, R-BUOI-08)                                                     |
| `app.enrollment`                                              | Ghi danh, mỗi dòng đơn một ghi danh (mã `GD` + 6 số)                                                |
| `app.enrollment_class`                                        | Dòng xếp lớp (lớp, ngày vào, ngày rời); một dòng đang mở                                            |
| `app.hour_ledger`                                             | Sổ giờ, chỉ thêm; số dư luôn tính từ đây                                                            |
| `app.session_attendance`                                      | Điểm danh: mỗi em một dòng mỗi buổi; ô vận hành và ô giáo viên riêng; dòng loại khỏi danh sách có lý do |

## Hàm giao diện được gọi (kiểm quyền bên trong)

| Hàm                                                                   | Ai                                | Luật                                          |
| --------------------------------------------------------------------- | --------------------------------- | --------------------------------------------- |
| `create_class(json)`                                                  | Lớp học · Tạo, cơ sở mình         | R-LOP-06, 08, 13, 14                          |
| `save_class_info(lớp, json)`                                          | Lớp học · Sửa                     | R-LOP-02                                      |
| `save_class_timetable(lớp, khung, ngày áp dụng, xem trước)`           | Lớp học · Sửa                     | R-LOP-02, 10, 13                              |
| `transition_class(lớp, đích, ghi chú)`                                | Sửa / Duyệt / Huỷ theo bước       | R-LOP-01, 02, 03, 04                          |
| `create_class_group(cơ sở, khối, tên)`                                | Lớp học · Tạo                     | R-LOP-14                                      |
| `preview_class_end_date(cơ sở, ngày bắt đầu, số buổi, khung giờ)`     | Lớp học · Xem, cơ sở của lớp      | R-LOP-09, 12, 13 (chỉ đọc, không ghi; migration 574) |
| `class_operating_status`, `class_clash_warnings`, `compute_class_schedule` | Đọc                          | R-LOP-05, 08, 09                              |
| `assign_enrollment_class(ghi danh, lớp, ngày vào)`                    | Ghi danh · Sửa                    | R-GD-05, 06, 08, 15                           |
| `adjust_enrollment_hours(ghi danh, giờ, lý do, ghi chú)`              | Ghi danh · Duyệt (Trưởng cơ sở, Admin) hoặc Kế toán · Duyệt (Kế toán); cả cộng và bớt (migration 690) | R-GD-04, R-GD-18                         |
| `close_session(buổi)`                                                 | Buổi học · Sửa (không phải GV)    | R-BUOI-02, R-GIO-02, 03, 04                   |
| `set_attendance_teacher(buổi, danh sách)`                             | Giáo viên được phân công          | R-DD-01, 02, R-GIO-08, R-GV-08                |
| `set_attendance_ops(buổi, danh sách)`                                 | Điểm danh · Sửa (không phải GV)   | R-DD-02, 03                                   |
| `cancel_session(buổi, kiểu, lý do, ghi chú)`                          | Buổi học · Sửa (không phải GV)    | R-BUOI-02, 06, 07, 09                         |
| `correct_attendance_after_done(buổi, em, trạng thái, lý do, ghi chú)` | Điểm danh · Duyệt                 | R-GIO-07                                      |
| `move_session`, `change_session_staff`                                | Buổi học · Sửa (không phải GV)    | R-LOP-08, 10, 11                              |
| `session_pending_reason(buổi)`                                        | Đọc                               | R-GIO-06                                      |
| `check_order_line_class(...)`                                         | Dòng đơn (đơn hàng gọi)           | R-GD-08 (thay thân hàm giữ chỗ ở migration 051) |

Mig 771 (anh Trường 01/12): lớp riêng cũng chia Cơ bản/Nâng cao. `create_class` nhận thêm `private_type_code` (CB/NC, chỉ khi `class_type_code` = LR, lưu ở cột `class.private_type_code`; lớp chung bỏ qua); `get_class_record` trả `private_type_code`, `private_type_name`. «Hình thức tổ chức» Lớp riêng vẫn là LR (mã lớp, luật trình độ không đổi). Lớp riêng có trước 771 đặt mặc định Cơ bản.

Mig 787 (D1(b), 02/12): `create_order_from_quotation` thêm bản 4 tham số `(báo giá, số dòng, điều khoản, p_line_classes jsonb)`: chọn lớp và ngày vào lớp ngay khi tạo đơn từ báo giá, `p_line_classes = [{line_no (dòng báo giá), class_id, enrol_start_date}]`, kiểm bằng `check_order_line_class` và `assert_enrol_start_date` như đường cơ hội (mig 778); đơn tái tục xếp lớp theo phiếu nên không nhận. Chữ ký 3 tham số cũ giữ làm lớp mỏng gọi bản mới, không truyền lớp.

Mig 1111 (25/12, Tester 15:39): mỗi dòng của `enrollment_list` trả thêm `class_teacher_names` (tên giáo viên các khung giờ đang dùng của lớp đang xếp, đọc qua `staff_display_name` nên Tuyển sinh cũng thấy) và `class_schedule` (các khung giờ đang dùng: thứ, giờ bắt đầu, giờ kết thúc, phòng). Chưa xếp lớp hay đã rời lớp thì null và mảng rỗng. Dùng cho cột Giáo viên, Lịch học ở tab Học tập hồ sơ học sinh. Lọc, sắp, nhóm, quyền như cũ.

Mig 1057 (23/12, Soi UX LOP-01 dòng 16): mỗi dòng của `enrollment_list` trả thêm `class_info` của lớp đang xếp (mã, tên môn, khối, phân loại, Cơ bản/Nâng cao của lớp riêng, trình độ; chưa có lớp thì null). Dữ liệu chỉ để tab Học tập ở hồ sơ học sinh ghép tên hiển thị lớp như danh sách Lớp. Lọc, sắp, nhóm, quyền như cũ.

Mig 957 (22/12, Soi UX LOP-03): `enrollment_list` và `enrollment_group_counts` thêm bộ lọc `fits_class_id`, dùng hàm con nội bộ `enrollment_fits_class(gói, môn, lớp)` (cùng luật môn, khối với `enrollment_matching_classes`, mig 931; không gọi thẳng được). Màn «Xếp thêm» của lớp truyền lớp đích.

Mig 784 (D2 phần đọc, 02/12): cờ «Lệch lịch» (mig 781) ra màn đọc. `enrollment_list` và `enrollment_group_counts` thêm bộ lọc `schedule_off` (true: đang lệch, false: không) và mỗi dòng trả `schedule_off`, `schedule_off_reason`; `list_classes` và `class_group_counts` thêm bộ lọc `schedule_off` (lớp có em đang lệch) và `list_classes` trả `schedule_off_count`. Quyền và phạm vi như cũ.

Mig 775 (Gói 2, 01/12): các màn ĐỌC lớp theo cấp thật. `list_classes` trả `private_type_code`, `private_type_name`; bộ lọc `class_type_code` CB/NC khớp cả lớp riêng cùng cấp (giá trị cũ LR vẫn lọc mọi lớp riêng để Favorites đã lưu không gãy); thêm bộ lọc `org_code` (CHUNG/RIENG, giá trị lạ báo HMT_THAM_SO_SAI). `class_group_counts` cùng bộ lọc, nhóm «Phân loại» theo `coalesce(private_type_code, class_type_code)`. `teacher_class_overview` trả `private_type_name` để tên lớp cổng GV ghi «Lớp riêng · Nâng cao».

`save_class_info` (sửa 30/11, migration 758): Nháp, Từ chối sửa được sĩ số tối đa, ngày khai giảng, tổng số buổi, khung chương trình, bài bắt đầu, CSKH phụ trách, mã lớp cũ, hình thức học, nhóm lớp (`group_id`; null là bỏ khỏi nhóm). Đã duyệt: như trên trừ ngày khai giảng và tổng số buổi. Đã trình, Đã xác nhận: khoá. Lớp chung không được xoá trống khung đã có (R-LOP-07). Đổi nhóm: cùng cơ sở, cùng khối, môn Đại hoặc Hình, mỗi môn một lớp (R-LOP-14). Không đổi trạng thái lớp; thay đổi được ghi vào nhật ký. Màn sửa: lớp Đã duyệt chỉ sửa thông tin thì không cần ngày áp dụng và không lưu Time Table; Đã trình, Đã xác nhận chỉ lưu Time Table.

## Hàm nội bộ (không cấp cho giao diện)

| Hàm                                              | Gọi từ đâu                                                           | Luật                  |
| ------------------------------------------------ | -------------------------------------------------------------------- | --------------------- |
| `create_enrollments_for_order(đơn)`              | **Nơi kế toán duyệt phiếu thu (Code 1, B2) cần gọi sau khi sinh khoản tiền vào** | R-TIEN-20, R-GD-01, 08 |
| `sync_enrollment_hours(đơn)`                     | Như trên (đã gọi trong hàm trên); chạy lại nhiều lần không đổi       | R-TIEN-21, 24, 26     |
| `move_enrollment_class(ghi danh, lớp, ngày, mã ticket)` | Ticket đề nghị đã duyệt (Aftersale A1)                       | R-GD-10               |
| `add_opening_hours(ghi danh, giờ, mã đợt)`       | Hàm nạp dữ liệu (D1e)                                                | R-V2-33               |
| `build_session_roster`, `deduct_session_hours`, `mark_session_done` | Chốt tay/tự chốt; Hoàn thành                                  | R-GIO-01..06          |
| `auto_close_sessions`, `auto_complete_sessions`  | Lịch hệ thống (pg_cron): **chưa đăng ký lịch**, chờ anh duyệt        | R-GIO-05, 06          |

## Điểm cần anh/Chat biết

- Tham số mới: `class_slot_repeat_weeks_max` (mặc định 4, khoảng 1 đến 8, R-LOP-13).
- Danh mục mới: `CLASS_STATUS`, `SESSION_STATUS` (kèm mã kỹ thuật `DA_THAY`: buổi Nháp bị thay khi sinh lại lịch, không xoá cứng); tình trạng ghi danh thêm `DA_XEP_LOP` (R-GD-05).
- Mã lớp gồm cơ sở, năm, môn, khối, phân loại, trình độ nên các trường đó **không sửa sau khi tạo** (nhầm thì Huỷ rồi tạo lớp mới). Đây là suy ra từ nguyên tắc "mã không đổi", chờ anh xác nhận.
- Khung chương trình (R-LOP-07) mới lưu mã khung và bài bắt đầu dạng chữ, chưa có bảng khung.
- Chưa có: bảo lưu, dừng, hoàn phí, chuyển phí (ticket A1); yêu cầu học bù, củng cố, bổ trợ, học thử; điều kiện nhận xét và BTVN khi Hoàn thành (D2); đăng ký lịch pg_cron.

## D2: nhận xét buổi, buổi Kiểm tra (migration 103, xếp chồng sau #209)

Luật: R-V2-18 (Q-176), R-V2-19, R-V2-20, R-V2-38, R-V2-39; R-GV-01, R-GV-04 đã sửa theo R-V2-19.

| Hàm | Ai | Việc |
| --- | --- | --- |
| `open_session_review(buổi)` | Điểm danh · Sửa (giáo viên được phân công, vận hành) | Chụp 9 tiêu chí của môn cho buổi thường |
| `set_review_criteria(buổi, [{criterion_id, enabled}])` | như trên | Công tắc tiêu chí: tắt = cả lớp Không áp dụng |
| `set_review_scores(buổi, [{student_id, criterion_id, state, score}])` | như trên | Chấm em có mặt: Đã đánh giá 1 đến 5 hoặc bỏ chọn (Chưa đánh giá); từ migration 819 chặn «Chưa đủ căn cứ» (HMT_NHAN_XET_PHAI_CHON_MUC), dữ liệu cũ giữ nguyên |
| `set_review_all_class(buổi, tiêu chí, mức)` | như trên | Nút "Cả lớp"; mức mặc định `review_all_class_level` |
| `set_student_review_note(buổi, em, nhận xét, định hướng)` | như trên | Không bắt buộc; giáo viên sửa tới khi Hoàn thành |
| `set_review_exported(buổi, em, đã xuất)` | Điểm danh · Xem | Cờ Đã xuất (R-V2-38), đặt được cả sau Hoàn thành |
| `set_exam_config(buổi, phạm vi, tối đa, cách nhập, tối đa 3 nhóm)` | Buổi học · Sửa (không phải giáo viên) | Cấu hình buổi Kiểm tra. Đã có điểm chấm: chỉ khoá Điểm tối đa (và cách nhập cũ), Phạm vi kiến thức vẫn sửa được (mig 908, Chat chốt 21/12) |
| `set_exam_scores(buổi, [{student_id, total?, status_code?}])` | giáo viên được phân công | Nhập điểm tổng và tình trạng bài kiểm tra (mig 905; bỏ nhập 3 nhóm) |
| `correct_exam_score_after_done(...)` | Điểm danh · Duyệt | Sửa điểm sau Hoàn thành, bắt buộc lý do |
| `review_average(dòng điểm danh)`, `parent_message_hint(buổi, em)` | đọc | Trung bình chưa làm tròn; mức 1 đến 4 và 3 câu mẫu |

Điều kiện Hoàn thành (`session_pending_reason`, tham số `session_done_requires_review`, Q-198: Tắt thì chỉ cần điểm danh xong): buổi thường không còn ô Chưa đánh giá; buổi Kiểm tra không còn em có mặt ở Chưa chấm. Không còn điều kiện BTVN (R-V2-35).
Bộ tiêu chí: Toán, Đại số, Hình học dùng bộ Toán; mọi môn còn lại dùng bộ môn phụ (Q-189); mô tả 5 mức và 24 mẫu câu là dữ liệu (Q-190). `review_criteria_for_subject(môn)` trả tiêu chí của môn; `session_review_sheet(buổi)` trả dữ liệu màn chấm trong một lần gọi.
Chưa có: bài tập về nhà, màn cấu hình đánh giá (CH-07, sau 17/11), ticket sửa nhận xét sau Hoàn thành.

## Lịch tự chạy (migration 104, PR pg_cron)

`app.sync_session_cron()` (Admin) đăng ký hai lịch pg_cron từ Cài đặt: `hmt-auto-close-sessions` gọi `app.auto_close_sessions()` mỗi `session_autoclose_before_minutes` phút (30), `hmt-auto-complete-sessions` gọi `app.auto_complete_sessions()` mỗi `session_autocomplete_minutes` phút (15). Đổi tham số xong thì gọi lại hàm này. Luật R-GIO-05, R-GIO-06, Q-180.

**Tự Hoàn thành không nuốt lỗi (P7, migration 128).** `app.auto_complete_sessions()` vẫn bắt lỗi từng buổi (một buổi lỗi không chặn buổi khác) nhưng ghi vào bảng `app.session_auto_done_error`: MỘT dòng mỗi buổi gồm mã lỗi (`HMT_*` hoặc sqlstate), câu lỗi, số lần thử (`attempts`, tăng mỗi lượt chạy mà buổi vẫn lỗi), lần đầu, lần cuối. Lần chạy sau vẫn thử lại buổi đó; Hoàn thành được thì `resolved_at` có giá trị và số lần thử dừng. Chỉ Quản trị đọc được bảng (RLS); không đổi luật trừ giờ. Xem lỗi chưa hết: `select * from app.session_auto_done_error where resolved_at is null order by last_error_at desc`.

## D1e: nạp dữ liệu đào tạo (migration 105)

`app.import_training_records(loại, hàng, nạp thật, tên file)` (Admin, cùng hợp đồng với `app.import_records`): loại LOP, GHI_DANH, BUOI_HOC, DIEM_DANH. Xem trước hoàn tác; nạp thật ghi nhật ký. Báo cáo có `summary.errors_by_type` (mã lỗi → số dòng) và `summary.classes_without_teacher`. Lớp nạp chỉ sinh buổi từ `opening_balance_date` (Q-199). Mỗi ghi danh một dòng Số dư đầu kỳ mang ngày chốt (`hour_ledger.entry_date`, Q-177). Buổi, điểm danh cũ vào `legacy_session_record`, `legacy_attendance_record` (chỉ đọc); `app.legacy_hours_reconciliation(mã lớp cũ, chỉ dòng lệch)` so giờ đã học ghi trong file với điểm danh cũ. Luật R-V2-30, R-V2-32, R-V2-33, Q-186..188, Q-199, Q-200.

Màn «Điểm danh» (migration 701, C-27-07): `attendance_board({from, to, branch_id, class_id, quick})` (Buổi học · Xem toàn hệ thống hoặc cơ sở mình; mỗi học sinh một dòng, kèm số đếm theo cột Vận hành và danh sách lớp); `attendance_call_list({from, to, branch_id, start_time, no_reason})` (Điểm danh · Sửa; vắng, đi muộn hoặc chưa ai điểm danh khi buổi đã bắt đầu, lấy cột Giáo viên trước; số điện thoại phụ huynh chỉ khi có Phụ huynh · Xem). Khoảng ngày tối đa: tham số `attendance_range_max_days`. Không theo công tắc `DIEM_DANH_TRONG_NGAY`. Gán cùng lúc (migration 702): gom theo buổi rồi gọi `app.set_attendance_ops` trong một giao dịch, không có luật ghi mới. Màn (#845, R-DD-07) ở `/crm/diem-danh`, thay «Điểm danh vận hành» và «Điểm danh trong ngày» (`/crm/diem-danh-trong-ngay` chuyển sang đây). **Từ 29/11 (R-DD-07, migration 714):** một bảng K03, mỗi dòng một học sinh trong một buổi, không tab. `attendance_board` nhận thêm `teacher_id`, `cskh_id`, `quick` (mảng: CHUA_VAO_LOP, VANG, DI_MUON, CHUA_DIEM_DANH, LECH; chọn nhiều là HOẶC), `group` (tối đa hai trong date, class, teacher, cskh); trả thêm phụ huynh, số điện thoại (chỉ khi có Phụ huynh · Xem), giờ giáo viên tích, phụ trách (CSKH của lớp), số đếm theo nhóm. Số đếm đầu màn và lọc lấy cột Giáo viên, trống thì cột Vận hành. «Chưa vào lớp» dùng đúng quy tắc của `attendance_call_list` (hàm giữ nguyên, màn không còn gọi). **Migration 903 (20/12):** mỗi dòng trả thêm `teacher_note`, ghi chú giáo viên gõ ở bước Điểm danh; màn hiện cột «Ghi chú GV», vận hành chỉ xem (R-DD-05).

## Cụm Ghi danh: hàm đọc và chọn lớp (migration 113, 114; GD-01, GD-02, GD-03, GD-04, GD-06, BH-08)

Luật: R-GD-05 (hàng chờ CHỈ ghi danh Chờ xếp lớp), R-GD-04 (sổ giờ chỉ thêm), R-GD-06, R-GD-08, R-GD-14, R-GD-15 (xếp lớp, ngày vào lớp, lớp luân phiên không báo trùng), R-GD-18 (chuyển phí kèm mã ticket), R-GV-13 (giáo viên không đọc ghi danh, sổ giờ). Giao diện không tính giờ; số do hàm trả.

| Hàm | Ai | Việc |
| --- | --- | --- |
| `enrollment_list(bộ lọc, sắp xếp, số dòng, bỏ qua)` | Ghi danh · Xem (toàn hệ thống, cơ sở) | GD-01. Lọc q, status[], branch_id, class_id, student_id, parent_id, order_id (ghi danh của một đơn, migration 772; `enrollment_group_counts` cùng bộ lọc), fits_class_id (chỉ ghi danh xếp được vào lớp đó theo môn, khối của gói, ghi danh không gói theo môn; «Xếp thêm», migration 957, cả hai hàm); sắp code_desc, code_asc, student_asc, student_desc, remaining_asc, remaining_desc; kết quả {total, rows} kèm giờ cấp, đã học, còn lại. |
| `enrollment_group_counts(bộ lọc, trường nhóm[])` | Ghi danh · Xem | Group By ở máy chủ (E65, migration 512): số đếm theo một đến hai trường (hình thức học, lớp hiện tại, tình trạng); cùng phạm vi và bộ lọc với `enrollment_list`, mở nhóm bằng `delivery_mode_code`, `class_id`, `status`, `no_class`. Lỗi `HMT_NHOM_SAI` khi trường lạ, trùng hoặc quá hai cấp. |
| `enrollment_queue(bộ lọc, số dòng, bỏ qua)` | Ghi danh · Sửa | GD-06. Chỉ ghi danh Chờ xếp lớp, cũ nhất trước. |
| `enrollment_record(id)` | Ghi danh · Xem | GD-02. Thông tin, quỹ giờ, dòng xếp lớp kèm giờ đã học tại lớp. Ngày hết giờ dự kiến và hạn gói chưa tính (null). |
| `enrollment_ledger(id, số dòng, bỏ qua)` | Ghi danh · Xem | GD-04. Mọi dòng sổ giờ, mới nhất trước, kèm số dư sau mỗi dòng; chuyển phí nêu mã ticket. |
| `enrollment_matching_classes(gói, cơ sở, học sinh, môn)` | Ghi danh · Sửa hoặc Đơn hàng · Sửa | BH-08, GD-03. Lớp đã duyệt, còn chỗ, đúng môn, khối của gói; kèm lịch, giáo viên, buổi sắp tới, số buổi trùng với lớp em đang học. Không có gói (ghi danh nạp đầu kỳ, mig 931): lọc theo `môn` truyền vào, mọi khối. |
| `enrollment_assign_options(ghi danh)` | Ghi danh · Sửa | GD-03. Ghi danh cùng học sinh đang chờ, lớp phù hợp, nhóm lớp (mỗi ghi danh một lớp trong nhóm, không trùng buổi). Mig 931: ghi danh không gói vẫn có lớp (cơ sở + môn của ghi danh); khối `enrollment` thêm `subject_code`, `student_grade_code` (khối hiện tại của học sinh) để điền sẵn ô Khối. Mig 933: học sinh chưa có khối thì lấy khối lớp gần nhất (`app.student_recent_class_grade`: lớp xếp có ngày vào lớp mới nhất, không có thì lớp cũ ghi khi nạp); chỉ gợi ý, không ghi vào hồ sơ. |
| `assign_enrollments_to_classes([{enrollment_id, class_id, start_date}])` | Ghi danh · Sửa | GD-03. Xếp nhiều ghi danh một giao dịch, gọi lại `assign_enrollment_class`; một dòng lỗi thì không xếp dòng nào. |
| `class_assign_precheck(lớp, ghi danh[], ngày vào)` | Ghi danh · Sửa (cơ sở của lớp) | LOP-03 «Xếp thêm» nhiều em (mig 1063). CHỈ ĐỌC: gọi lại các bước kiểm của `assign_enrollment_class` (R-GD-05, R-GD-08, ngày vào lớp, trùng giờ) cho từng em, chỗ trống tính dồn trong lô; trả từng em `ok` hoặc mã lỗi và câu. Giao diện chỉ xếp các em `ok` bằng `assign_enrollments_to_classes`. |
| `class_assign_dates(lớp)` | Ghi danh · Sửa (cơ sở của lớp) | Buổi sắp tới của một lớp cho ô «Ngày vào lớp» ở hộp Xếp n em (cùng cách tính `upcoming` của `enrollment_matching_classes`). |
| `set_order_line_class(đơn, số dòng, lớp, ngày)` | Đơn hàng · Sửa | BH-08. Gắn lớp, ngày vào lớp cho dòng đơn Nháp; lớp null = chưa chọn lớp. Ghi nhật ký đơn. |
| `order_line_classes(đơn)` | Đơn hàng · Xem | Mã lớp, ngày vào lớp của từng dòng đơn. |

Migration 778 (R-GD-06): `create_order_from_opportunity` và `edit_order` (phần tử `add`) kiểm ngày vào lớp như `set_order_line_class` (`assert_enrol_start_date`). `enrollment_matching_classes` trả trong `upcoming` ít nhất 8 buổi sắp tới và đủ mọi buổi trong một tháng.

Migration 781 (R-GD-06): cờ «Lệch lịch» lưu sẵn ở `enrollment_class` (`schedule_off_at`, `schedule_off_reason`, `schedule_off_resolved_at`, `schedule_off_resolve_kind`). Đặt khi lớp có buổi hiệu lực nhưng ngày vào lớp không còn buổi nào và em chưa vào buổi nào; tính bằng constraint trigger hoãn trên `class_session` (một lớp mỗi lần). Gỡ: ngày vào lớp lại có buổi (`TU_HET`), vận hành `reselect_enrollment_start` (`DOI_NGAY`), em đã vào buổi (`DA_HOC`), vận hành `confirm_schedule_off` kèm ghi chú (`VAN_HANH_XAC_NHAN`). Không tự đổi ngày vào lớp, không đụng tiền, buổi, giờ.

Chưa làm ở cụm này: Điều chỉnh giờ (GD-05), Tạo ticket (CS-04), ghi chú và hoạt động của ghi danh, hồ sơ học sinh; cột Phiếu thu, Khoản tiền của sổ giờ (sổ giờ chưa lưu liên kết tới phiếu thu).

## GV: dữ liệu đọc cho cổng Giáo viên, nội dung buổi (migration 107)

Luật: R-GV-08, R-GV-13, R-GIO-06, R-GIO-08, R-V2-35, R-V2-37, Q-208. Điều kiện nội dung buổi theo Q-231 (chờ anh "OK ĐƯA VÀO LUẬT", chưa vào spec 04).

| Hàm                                               | Ai                                 | Việc                                                                                                                              |
| ------------------------------------------------- | ---------------------------------- | --------------------------------------------------------------------------------------------------------------------------------- |
| `teacher_my_sessions(chế độ, từ, đến, limit, offset, nhãn, lớp)` (lọc lớp: migration 741, chỉ thu hẹp trong buổi của mình) | Người là giáo viên hoặc trợ giảng | `NGAY`: buổi trong khoảng ngày (GV-02, GV-03, không buổi huỷ). `CAN_LAM`: buổi đã kết thúc chưa Hoàn thành, kể cả quá hạn (GV-12). Tối đa 100 dòng |
| `teacher_sessions_by_student(mã buổi[], chữ tìm)` (migration 1133, Chat 22:51 28/12) | Người là giáo viên hoặc trợ giảng (ATTENDANCE · XEM) | Ô tìm Lịch dạy theo tên học sinh: trong các buổi màn đang hiện (tối đa 100), trả mã những buổi CỦA NGƯỜI GỌI có em trùng tên (bỏ dấu, không phân biệt hoa thường). Em của buổi: dòng điểm danh; buổi chưa có dòng điểm danh thì em đang xếp lớp. Buổi của người khác bỏ qua (R-GV-08); chỉ trả mã buổi (R-GV-13) |
| `teacher_class_overview(lớp)` | Giáo viên hoặc trợ giảng được phân công lớp (R-GV-08) | GV-11: lớp, lịch học, học sinh (chuyên cần = số buổi có mặt/đi muộn ÷ số buổi đã điểm danh; điểm TB tiêu chí chưa làm tròn, chỉ điểm Đã đánh giá của em có mặt), tối đa 100 buổi mới nhất kèm hạn hoàn tất, nhãn Trễ hạn (chỉ buổi chưa Hoàn thành mà quá hạn; buổi Hoàn thành không nhãn, quyết định Chat 13/11) và BTVN. Không có thông tin phụ huynh (R-GV-13) |
| `teacher_session_students(buổi)`                  | Điểm danh · Xem, buổi của mình     | Danh sách em chỉ khi buổi Chốt lịch hoặc Hoàn thành (R-GIO-08); chỉ tên, mã, trạng thái điểm danh (R-GV-13)                                |
| `session_overview(buổi)`                          | như trên                           | Tiến độ cho GV-04: điểm danh, nội dung, BTVN, hạn hoàn tất, lý do chưa Hoàn thành; từ 734 thêm `room_name`, `teacher_name`, `assistant_name` (bọc `session_overview_base`) |
| `save_session_content(buổi, các dòng, BTVN)`      | Điểm danh · Sửa, buổi của mình     | Lưu cả bộ nội dung một lần; cần ít nhất một dòng; BTVN trống = không giao (R-V2-35); buổi Hoàn thành thì chặn                            |
| `save_session_content(…, p_homework_mode)` (bản 873) | như trên | thêm chế độ `GIAO` / `KHONG_GIAO` (null = chưa chọn); Không giao mà có chữ BTVN → `HMT_BTVN_MAU_THUAN`; chế độ lạ → `HMT_BTVN_CHE_DO_SAI`; không gửi chế độ thì có chữ = Giao. `session_has_content` (nội bộ) buổi thường chỉ đủ bước khi đã chọn (Giao kèm chữ, hoặc Không giao); buổi Kiểm tra không đòi chọn. `session_overview` trả thêm `homework_mode` |
| `set_session_exam_flag(buổi, là_kiểm_tra)` (874) | giáo viên, trợ giảng được phân công; vận hành có Điểm danh · Sửa | đổi loại buổi giữa CHINH/CUNG_CO và KIEM_TRA (nhớ loại gốc ở `base_type_code`), form nhận xét tự đổi theo; buổi chưa Done; chặn khi đã có điểm `HMT_BUOI_DA_CO_DIEM`, loại khác `HMT_SAI_LOAI_BUOI`; bật dấu tự tạo cấu hình kiểm tra mặc định |

Bảng: `session_content` (BTVN giao mới, một dòng mỗi buổi) và `session_content_line` (các dòng nội dung; dòng bị bỏ đặt `is_active = false`).

Điều kiện Hoàn thành (`session_pending_reason`): buổi thường cần ít nhất một dòng nội dung ở cả hai nhánh Bật và Tắt của `session_done_requires_review`; buổi Kiểm tra không đòi dòng nội dung, chỉ giữ điều kiện cấu hình điểm của D2.

## Cụm Lớp: hàm đọc cho LOP-01, LOP-02, LOP-03, LOP-08 (migration 116)

Luật: R-LOP-01, R-LOP-05, R-LOP-08, R-LOP-14, R-LOP-15. Chỉ đọc; ghi vẫn qua `create_class`, `save_class_info`, `save_class_timetable`, `transition_class` (migration 100). Phạm vi theo quyền Lớp học · Xem (toàn hệ thống, cơ sở mình, lớp được phân công).

| Hàm                                                  | Việc                                                                                                                                  |
| ---------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------- |
| `list_classes(bộ lọc, sắp xếp, limit, offset)`       | LOP-01: lọc tình trạng duyệt, vận hành, cơ sở, môn, khối, phân loại; tìm theo mã lớp hoặc mã cũ; sĩ số, chỗ còn lại, lịch học, giáo viên |
| `get_class_record(lớp)`                              | LOP-02: thông tin, khung giờ, học sinh đang xếp (không số điện thoại), đếm buổi, 100 buổi, cảnh báo trùng, 20 sự kiện gần nhất; sự kiện kèm tên người làm (mig 689) |
| `week_sessions(cơ sở, từ ngày, đến ngày)`            | LOP-08: buổi trong tối đa 14 ngày, cờ trùng phòng (mig 1093: buổi chưa Done vi phạm luật phòng học, như lúc lưu bị chặn), trùng giáo viên ở cấp buổi thật                                      |
| `list_class_form_options(cơ sở)`                     | LOP-03: giáo viên, trợ giảng, CSKH, phòng, nhóm lớp của cơ sở                                                                         |

Giao diện: danh sách và Kanban theo bước duyệt (LOP-01), hồ sơ với Trình, Xác nhận, Duyệt, Từ chối, Đưa về Nháp, Đóng, Huỷ (LOP-02, LOP-05, LOP-06), biểu mẫu tạo/sửa có Time Table (LOP-03), lịch tuần (LOP-08). Chưa làm: Hình thức học và Tổ chức lớp (cần cột mới, sau 17/11), Xuất CSV, nút Yêu cầu bổ trợ, bản điện thoại dạng thẻ.

## Cụm Buổi A: các hàm đọc cho BUOI-01, 02, 03, 11 (migration 120)

Không đổi luật ghi; chỉ thêm hàm đọc (security definer, kiểm quyền bên trong, phân trang ở máy chủ). Ghi dùng lại hàm D1c: `close_session`, `set_attendance_ops`.

| Hàm | Ai gọi | Việc |
|---|---|---|
| `session_list(bộ lọc, sắp xếp, số dòng, bỏ qua)` | Buổi học · Xem (toàn hệ thống hoặc cơ sở) | BUOI-01: lọc ngày, lớp, giáo viên, cơ sở, tình trạng, mã lớp; cột Ghi chú = lý do chưa Hoàn thành của buổi Chốt lịch |
| `session_group_counts(bộ lọc, trường nhóm[])` | Buổi học · Xem | Group By ở máy chủ (E65, migration 513): số đếm theo một đến hai trường (ngày, lớp, cơ sở, giáo viên, loại buổi, tình trạng); cùng phạm vi và bộ lọc với `session_list`; `session_list` thêm bộ lọc `type_code`, `no_teacher` để mở nhóm. Lỗi `HMT_NHOM_SAI`. |
| `session_record(buổi)` | như trên (không phải giáo viên "được phân công") | BUOI-02: thông tin buổi, danh sách hai cột điểm danh (thẻ Lệch), em không vào danh sách kèm lý do, nhận xét, hạn giáo viên hoàn tất (R-GV-05) |
| `session_ops_sheet(buổi)` | Điểm danh · Sửa (vận hành) | BUOI-03: bảng điểm danh vận hành, danh mục trạng thái và lý do liên hệ |
| `absent_today_list(bộ lọc, số dòng, bỏ qua)` | Điểm danh · Sửa (vận hành) | BUOI-11: em vắng hoặc chưa đến của buổi Chốt lịch hôm nay. Quy tắc hiển thị TẠM (Chat 10/11, chưa vào luật): ô giáo viên quyết định; giáo viên đã chọn Có mặt thì không hiện dù vận hành ghi gì; ô vận hành chỉ dùng khi ô giáo viên trống; Chưa đến = buổi đã bắt đầu mà cả hai ô trống |
| `teacher_attendance_sheet(buổi)` (bản 734) | giáo viên, trợ giảng được phân công | trả `ops_status_code` (trạng thái phía vận hành, chỉ xem, R-DD-05); migration 734 bỏ `contact_reason_name` (giáo viên không thấy liên hệ phụ huynh) |
| `teacher_attendance_sheet(buổi)` (bản 872) | như trên | thêm `ops_visible_note` («Ghi chú gửi giáo viên» của vận hành, chỉ xem) và `teacher_note` (ghi chú của giáo viên); vẫn KHÔNG trả `ops_note`, `contact_reason_code` (R-DD-05, R-GV-13) |
| `teacher_attendance_sheet(buổi)` (bản 884) | như trên | thêm `excluded` = `[{reason_code, count}]`: SỐ em bị loại khỏi buổi lúc chốt theo lý do (`excluded_reason`: HET_GIO, BAO_LUU, KET_THUC, CHUA_TOI_NGAY_VAO; R-GIO-03), chỉ số đếm, không tên em (R-GV-13). Màn Điểm danh, Nhận xét, Chấm BTVN dùng để nói vì sao buổi không còn em (anh chốt 09:47 15/12) |
| `set_attendance_teacher_note(buổi, [{student_id, note}])` (872) | giáo viên, trợ giảng được phân công, hoặc nhập thay | ghi `teacher_note` (tối đa 500 ký tự, rỗng = xoá); buổi phải Đã chốt, Done thì chặn `HMT_BUOI_DA_DONE` |
| `set_attendance_teacher_note(buổi, [{student_id, note?, reason_code?}])` (bản 904) | như trên | ghi thêm lý do đi muộn, vắng (R-DD-08); khoá vắng thì giữ nguyên. `HMT_LY_DO_SAI_TRANG_THAI` khi em Có mặt hoặc chưa điểm danh, `HMT_CAN_GHI_CHU` khi mục cần ghi chú, `HMT_DANH_MUC_KHONG_CO` khi mục đã Ngừng |
| `teacher_attendance_sheet(buổi)` (bản 904) | như trên | thêm `reasons` (mục còn dùng), `teacher_reason_code`, `teacher_reason_name` từng em; `ops_synced_at`: giờ gần nhất vận hành tự tích trong buổi, một mốc chung |
| `attendance_board` (bản 904) | như bản 903 | thêm `teacher_reason_name` từng dòng, chỉ xem |
| `attendance_board` (bản 1079) | như bản 904 | nhóm tối đa **ba** tầng, thêm trường `start_time` (giờ bắt đầu, khoá HH24:MI); không gửi `group` thì mặc định `[cskh, start_time, class]` (anh Trường 24/12); dòng và `groups` trả thêm `k3`; sắp: ngày mới trước, trường chữ tăng dần, «Chưa giao» sau cùng. Hàm con `attendance_group_key` (không cấp cho ai gọi thẳng) |
| `set_attendance_ops_visible_note(buổi, [{student_id, note}])` (872) | vận hành có quyền Điểm danh · Sửa (không phải giáo viên) | ghi `ops_visible_note`; buổi phải Đã chốt. Màn Điểm danh CRM có cột «Ghi chú gửi GV» gọi hàm này |

Chưa có: lý do huỷ buổi (cụm Buổi B, BUOI-04), "Báo nghỉ trước", dòng thời gian của buổi, ghi lý do hàng loạt, lọc theo giáo viên ở BUOI-01.

## GV-08 · Chấm BTVN buổi trước (migration 121)

Luật: R-GV-10, R-GV-11, R-GV-12, R-GV-08, R-GV-13, R-GIO-06, R-V2-35. Điều kiện chặn Hoàn thành theo Q-272 (chờ anh "OK ĐƯA VÀO LUẬT", chưa vào spec 04).

| Hàm                                                                     | Ai                                          | Việc                                                                                                                                                                  |
| ----------------------------------------------------------------------- | ------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `homework_grading_sheet(buổi)`                                          | Điểm danh · Xem, buổi của mình              | Dữ liệu màn GV-08 một lần gọi: trạng thái (`DAU_LOP`, `KHONG_GIAO`, `CAN_CHAM`), BTVN buổi trước, em có mặt kèm kết quả, em vắng buổi này, bài Nộp sau chờ cập nhật |
| `save_homework_grading(buổi, [{student_id, status_code, score, note, expected_version}])` | Điểm danh · Sửa, buổi Chốt lịch               | Chấm em có mặt; điểm (bản 875: thang 10, bước 0,5, theo `homework_max_score` và `homework_score_step`; điểm cũ ×2, gốc ở `score_legacy`) chỉ cho Đã chấm, Làm chưa xong; lệch phiên bản dòng báo `HMT_XUNG_DOT`, cả lô không ghi                                                      |
| `teacher_my_late_homework(số ngày)` | Điểm danh · Xem, lớp có buổi của mình | GV-12: bài Nộp sau chờ cập nhật của mọi lớp tôi trong một lần gọi (migration 805); cùng luật với `homework_grading_sheet` qua hàm con `homework_late_items` (không cấp cho người dùng) |
| `teacher_my_homework_to_grade(giới hạn, vị trí)` | Điểm danh · Xem, buổi mình là giáo viên hoặc trợ giảng | «Bài tập cần chấm» (migration 887 chồng 888, màn `/gv/bai-can-cham`): cặp (buổi giao có BTVN, buổi chấm kế tiếp) còn em chưa có trạng thái nào theo `homework_roster` (mig 888, dùng chung, không chép luật); dòng dẫn tới buổi CHẤM; buổi giao chưa có buổi kế thì không có; bài Nộp sau vẫn do `teacher_my_late_homework`; trả `{total, pending_total, rows[]}`, phân trang ở máy chủ, chỉ số đếm |
| `update_late_homework(buổi giao bài, em, trạng thái, điểm, ghi chú, phiên bản)` | Điểm danh · Sửa của buổi giao bài, kể cả khi buổi đã Hoàn thành | Cập nhật bài đang Nộp sau (hoặc em vắng buổi chấm chưa có dòng) mà không mở lại buổi cũ                                                                      |
| Điểm BTVN thang 10 (875) | `save_homework_grading`, `update_late_homework`, `lms_save_grade`, `lms_save_grades` | điểm là `numeric` (có nửa điểm), kiểm trong `assert_homework_entry` theo tham số `homework_max_score` (10) và `homework_score_step` (0,5); lỗi `HMT_DIEM_KHONG_HOP_LE`. Điểm cũ 1–5 đã ×2, gốc ở `homework_result.score_legacy`. View `report.homework_summary` dựng lại |
| `homework_progress(buổi)`, `previous_session(buổi)`                     | nội bộ                                      | Tiến độ bước chấm BTVN cho `session_overview` và `session_pending_reason`                                                                                            |
| Chấm BTVN cả lớp (888) | `homework_roster` (nội bộ, mới), `homework_progress`, `homework_grading_sheet`, `save_homework_grading` | Danh sách chấm = cả danh sách buổi chấm (kể cả em vắng hôm nay, em chưa điểm danh). Chưa có dòng kết quả thì đặt sẵn: vắng buổi giao bài → Không áp dụng; có mặt buổi giao bài mà vắng hôm nay → Nộp sau (Chat 02:00 16/12). «Đủ» = mỗi em có một trạng thái; khoá `present` nay là số em cả lớp. Màn chấm thêm khoá `class_students` (cờ `absent_today`, `default_status`), giữ `students`, `absent_now`. Lưu được cho mọi em trong danh sách buổi, kể cả trước khi điểm danh; em ngoài danh sách: `HMT_EM_KHONG_TRONG_DANH_SACH` (thay `HMT_EM_KHONG_CO_MAT`) |
| Số «Đã chấm» (892) | `homework_progress`, `homework_grading_sheet`, `session_progress`, `session_overview_base` thêm khoá `graded` / `homework_graded` = số em có trạng thái chốt (Đã chấm, Làm chưa xong, Không làm, Không áp dụng). **`done` = điều kiện hoàn tất buổi (một trạng thái bất kỳ, kể cả Nộp sau); `graded` = chỉ để hiển thị «Đã chấm n/N».** | nội bộ / như hàm gốc |

Bảng `homework_result` (một dòng mỗi em mỗi bài BTVN, có `version`). Em vắng buổi giao bài: không có dòng, màn đặt sẵn Không áp dụng và tính là đã có trạng thái. **Bài Nộp sau suy từ điểm danh:** em có mặt ở buổi giao bài, vắng buổi kế tiếp và chưa có dòng nào thì màn GV-08 liệt kê trong «Bài Nộp sau chờ cập nhật» mà không ghi dòng sẵn. Ví dụ: BTVN giao ở buổi 4, em Dũng có mặt buổi 4, vắng có phép buổi 5; ở buổi 5 em Dũng nằm ở mục «Em vắng buổi này», và từ buổi 6 trở đi nằm trong Bài Nộp sau cho tới khi giáo viên cập nhật.

Điều kiện Hoàn thành: tham số `session_done_requires_review` Bật và buổi trước có giao BTVN thì mọi em có mặt phải có trạng thái BTVN; Tắt thì bước này không chặn.

## GV-07 · Chấm nhận xét từng em (migration 121, bố cục «Theo em»)

Luật: R-V2-19, R-GV-02, R-GV-03, R-GV-04, R-GV-08, R-GV-13. Các hàm ghi (`open_session_review`, `set_review_criteria`, `set_review_scores`, `set_student_review_note`) có từ migration 103; migration 121 thêm hai hàm cho màn.

| Hàm                                                        | Ai                                        | Việc                                                                                                                                              |
| ---------------------------------------------------------- | ----------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------- |
| `review_grading_sheet(buổi)`                               | Điểm danh · Xem, buổi của mình            | Một lần gọi cho cả màn: buổi, tiêu chí đã mở (kèm bật/tắt, gợi ý, mô tả 5 mức), mọi em kèm điểm từng tiêu chí, nhận xét, định hướng, điểm trung bình do DB tính |
| `save_review_grading(buổi, công tắc tiêu chí, điểm, nhận xét)` | Điểm danh · Sửa, buổi Chốt lịch             | Một giao dịch: mở nhận xét nếu chưa mở, rồi tắt/bật tiêu chí, ghi điểm, ghi nhận xét. Hoặc lưu hết hoặc không lưu gì                                |

Chưa làm (ghi trong báo cáo): «Theo tiêu chí» (chấm theo cột), «Cả lớp», xuất nhận xét (GV07X), màn nhập điểm Kiểm tra (GV-07K), chống ghi đè nhận xét (sau 17/11).

Ghi nhiều buổi một lượt (migration 702, màn «Điểm danh»): `set_attendance_ops_bulk([{session_id, student_id, status_code}])`. Gom theo buổi rồi gọi `set_attendance_ops`, một giao dịch, tối đa `list_page_size_max` dòng; quyền, khoá buổi Hoàn thành và tự Hoàn thành như ghi từng buổi.

## Cụm Buổi B: huỷ, dời, theo dõi buổi chưa hoàn tất (migration 123)

Thêm cột `cancel_reason_code`, `cancel_note` cho buổi (lưu lý do huỷ; buổi huỷ trước migration 123 để trống). `app.cancel_session` thay bản 102, luật huỷ giữ nguyên, chỉ thêm lưu lý do. `session_list`, `session_record` (migration 120) thay bản mới hiện lý do huỷ.

| Hàm | Ai gọi | Việc |
|---|---|---|
| `session_cancel_preview(buổi)` | Buổi học · Sửa (vận hành) | BUOI-04 xem trước: số buổi và ngày buổi sẽ thêm vào cuối lịch khi trung tâm huỷ (R-BUOI-06). Chỉ đọc |
| `session_move_options(buổi)` | như trên | BUOI-05: phòng đang dùng của cơ sở để chọn |
| `session_move_check(buổi, ngày, giờ, giờ, phòng)` | như trên | BUOI-05 kiểm TRƯỚC khi lưu: luật phòng học (mig 1082; mig 1093 trả riêng room_block câu chặn, room_note câu nhắc sĩ số, room_clash gộp cả hai) và trùng giờ giáo viên (R-LOP-08). Chỉ đọc |
| `session_pending_list(bộ lọc, số dòng, bỏ qua)` | Buổi học · Xem (toàn hệ thống hoặc cơ sở) | BUOI-12: buổi Chốt lịch đã kết thúc mà giáo viên chưa hoàn tất; hạn = giờ kết thúc + `teacher_session_complete_hours` (R-GV-05); lý do chưa Hoàn thành (R-GIO-06) |
| `remind_teacher_session(buổi)` | Buổi học · Sửa (vận hành) | BUOI-12 "Nhắc GV": ghi một thông báo (loại `NHAC_HOAN_TAT_BUOI`) cho giáo viên của buổi Chốt lịch. Cổng giáo viên chưa có chỗ đọc thông báo (làm sau) |

Ghi dùng lại hàm D1c: `cancel_session`, `move_session`. Chưa có: ghi chú, dòng thời gian của buổi; "Nhãn bài dời theo" ở xem trước huỷ (buổi chưa có nhãn bài riêng); đổi giáo viên (BUOI-13), thêm học thử (BUOI-06), sửa sau Hoàn thành (BUOI-14).

## GV-07K · Chấm kiểm tra (migration 124)

Luật: R-V2-20, R-GV-04, R-GV-08, R-GV-13. Các hàm ghi điểm (`set_exam_scores`) và nhận xét (`set_student_review_note`) có từ migration 103; cấu hình buổi Kiểm tra do vận hành đặt (`set_exam_config`).

| Hàm                                              | Ai                                   | Việc                                                                                                                                                  |
| ------------------------------------------------ | ------------------------------------ | ----------------------------------------------------------------------------------------------------------------------------------------------------- |
| `exam_grading_sheet(buổi)`                       | Điểm danh · Xem, buổi của mình       | Một lần gọi cho cả màn: buổi, cấu hình (phạm vi, điểm tối đa, cách nhập, tối đa 3 nhóm; null nếu chưa đặt), mọi em kèm điểm danh, điểm, nhận xét       |
| `save_exam_grading(buổi, điểm, nhận xét)`        | Điểm danh · Sửa, buổi Chốt lịch       | Một giao dịch: ghi điểm (tổng hoặc 3 nhóm, tổng tự cộng) và nhận xét; em vắng không nhập điểm; ngoài giới hạn hoặc buổi Hoàn thành thì chặn, không ghi gì |

**Tình trạng bài kiểm tra từng em (mig 905, Q-58, R-V2-20).** Cột `exam_score.work_status_code` (`DA_LAM`, `KIEM_TRA_BU`, `VANG`) chỉ lưu khi thầy cô chọn khác mức suy từ điểm danh; tình trạng đang có hiệu lực luôn đọc qua `app.exam_work_status(điểm danh, đã chọn)` (nội bộ). Nhờ vậy đổi điểm danh thì tình trạng đi theo, và điểm của em đổi sang vắng vẫn giữ trong dữ liệu nhưng không tính (R-GV-04).

- `set_exam_scores`, `save_exam_grading`: `status_code` = `DA_LAM` kèm `total` thì chấm, `total: null` thì về Chưa chấm, không gửi `total` thì giữ điểm đang có; `KIEM_TRA_BU`, `VANG` thì bỏ điểm. Lỗi: `HMT_EM_CHUA_LAM_BAI`, `HMT_TINH_TRANG_BAI_SAI`, `HMT_DIEM_KHONG_HOP_LE` (thiếu điểm tổng, kể cả lời gọi cũ gửi 3 nhóm), `HMT_DIEM_VUOT_TOI_DA`, `HMT_EM_KHONG_CO_MAT`.
- `exam_grading_sheet` trả thêm `is_trial`, `exam_status_code`, `exam_status_by_attendance`; `entry_mode` luôn là `TONG`. `student_exam_rows` trả thêm `exam_status_code`.
- Tiến độ, điều kiện Hoàn thành, trung bình, hạng, phổ điểm, gợi ý lời nhắn đều tính theo em Đã làm bài. Buổi Kiểm tra ghi nhận xét được cho mọi em đã điểm danh; buổi thường giữ nguyên.
- `correct_exam_score_after_done`: nhập điểm được cho em Kiểm tra bù, em đó thành Đã làm bài.

Chưa làm: sửa điểm sau Hoàn thành (qua ticket, chỉ quản lý đào tạo), «Theo tiêu chí», «Cả lớp», xuất nhận xét (sau 17/11).

## Hình thức học của lớp, Tổ chức lớp, xem trước ngày kết thúc (migration 574, LOP-02/03, anh Trường chốt 20/11/2026)

- **Hình thức học**: cột `class.delivery_mode_code` (OFF, ONL, OMO; lớp cũ mặc định OFF), danh mục `CLASS_DELIVERY` riêng, KHÔNG thêm OMO vào `STUDY_MODE` (hình thức bán của ghi danh và bảng giá). `create_class` nhận `delivery_mode_code` (mặc định OFF); `save_class_info` sửa được ở Nháp, Từ chối (lớp Đã duyệt bị khoá như các thông tin khác, R-LOP-02); `get_class_record` trả `delivery_mode_code`, `delivery_mode_name`; `enrollment_matching_classes` trả `delivery_mode_code` mỗi lớp. Mã không có trong danh mục: `HMT_DANH_MUC_KHONG_CO`.
- **Xếp lớp lệch hình thức chỉ CẢNH BÁO, không chặn**: ở hộp Xếp lớp (GD-03) lớp Offline nhận ghi danh Online (hoặc ngược lại) hiện dòng nhắc; lớp OMO nhận cả hai. Máy chủ không chặn.
- **Tổ chức lớp** không còn là ô nhập, không cột DB: hiện chữ tự suy từ Phân loại (Lớp riêng = Học riêng, còn lại = Học chung).
- **Tạo lớp còn lại cho nhóm này** (hồ sơ lớp): mở màn Tạo lớp với nhóm, cơ sở, năm, khối, phân loại điền sẵn; môn, trình độ, giáo viên, lịch để trống; mỗi lớp trong nhóm vẫn độc lập (R-LOP-14). Không migration.
- **Xem trước ngày kết thúc dự kiến**: `preview_class_end_date` (security definer, chỉ đọc) tính từ khung giờ đang nhập, dùng `class_normalize_slots` và `compute_class_schedule` như lúc sinh buổi nên bỏ cả ngày nghỉ lễ (R-LOP-12). Trả null khi chưa có khung giờ hoặc số buổi; khung sai báo lỗi có mã như lúc lưu.
- Luật R-LOP-14 «kiểm môn theo khối khi tạo lớp» CHƯA quyết, không làm.
- Kiểm thử: pgTAP `574_lop02_03_hinh_thuc_hoc_xem_truoc.test.sql`; Vitest `classForm.test.ts`, `enrollLogic.test.ts`; e2e `lop.spec.ts`.

- **R-LOP-14 kiểm môn theo khối (migration 589)**: `create_class` chặn khi tham số `class_subject_grade_check_enabled` bật: khối từ `algebra_geometry_split_grade` trở lên không tạo lớp chung `TOAN`, khối dưới không tạo `DAI`, `HINH`, lớp riêng `LR` được miễn; lỗi `HMT_LOP_MON_SAI_KHOI`. Mặc định TẮT, Admin bật khi go-live. Kiểm thử pgTAP `589_rlop14_kiem_mon_theo_khoi.test.sql`.
- **R-LOP-07 khung chương trình khi trình lớp (migration 689)**: `transition_class` gọi `assert_class_curriculum` khi trình; tham số `class_curriculum_required_enabled` bật thì lớp chung chưa có khung không trình được (`HMT_LOP_THIEU_KHUNG_CHUONG_TRINH`), lớp riêng `LR` được miễn, lưu nháp không bị chặn. Mặc định TẮT, Admin bật khi go-live. Khi bật, nạp lớp từ Sheet và dữ liệu mẫu không có khung cũng bị chặn. Kiểm thử pgTAP `689_rlop07_khung_bat_buoc_khi_trinh.test.sql`.

**Nhãn buổi học bù, bổ trợ (A-23-18, G18, migration 630).** `app.renumber_class_sessions` chỉ đánh «Buổi N» cho buổi mà `app.session_type_numbered(loại)` trả đúng (mọi loại trừ HOC_BU, BO_TRO; củng cố, kiểm tra vẫn chiếm số). Buổi bù, bổ trợ có `session_no` null, giao diện hiện tên loại buổi (danh mục SESSION_TYPE). `session_cancel_preview` và `generate_class_sessions` dùng chung quy tắc này. Trừ giờ, chốt tháng, sổ giờ không dùng `session_no`.

**Hoàn thành ngay khi giáo viên lưu bước cuối (A-23-12, migration 624, QĐ-Đ294).** `app.complete_session_if_ready(buổi)` (nội bộ, không ai gọi trực tiếp) được `set_attendance_teacher`, `save_session_content`, `save_review_grading`, `save_homework_grading`, `save_exam_grading` gọi ở cuối: khoá buổi; Chốt lịch và `session_pending_reason` trống thì gọi `mark_session_done` (trừ giờ một lần, đóng dấu Đúng/Trễ hạn). Chưa đủ, chưa hết giờ hoặc đã Hoàn thành thì không làm gì. Lỗi (vd. `HMT_QUY_GIO_AM`) được bắt: lưu của giáo viên vẫn thành công, buổi giữ Chốt lịch, lỗi ghi `app.session_auto_done_error`. Lịch tự Hoàn thành vẫn chạy cho buổi còn lại.

**Tự lưu không chốt buổi (migration 822, Chat 09/12/2026 02:48).** `set_attendance_teacher`, `save_attendance_teacher`, `save_session_content` có thêm tham số cuối `p_complete boolean default true`. `true` (mặc định, mọi lời gọi cũ) như A-23-12; `false` thì ghi dữ liệu nhưng không gọi `complete_session_if_ready`. Cổng Giáo viên tự lưu điểm danh, nội dung buổi với `p_complete = false` để buổi không thành Hoàn thành giữa lúc giáo viên còn gõ. Chốt buổi: giáo viên bấm «Tiếp: Nhận xét» ở màn Buổi dạy (giao diện gọi `save_attendance_teacher(buổi, '[]', true)`: không ghi ô nào, chỉ chốt nếu đủ điều kiện), lưu ở màn Nhận xét, BTVN, kiểm tra (như cũ), hoặc pg_cron `auto_complete_sessions` (như cũ). Thư Chat 03:14: `save_review_grading`, `save_homework_grading`, `save_exam_grading` cũng có `p_complete` (tự lưu ở Nhận xét, Chấm BTVN, Chấm kiểm tra gửi `false`); nút «‹ Về buổi dạy» ở màn Nhận xét, Chấm BTVN lưu nốt rồi gọi chốt buổi; màn Chấm kiểm tra không có nút này nên trông vào «Tiếp» ở màn Buổi dạy hoặc pg_cron. Nhập thay (`apply_proxy_entry`) gọi kiểu cũ nên vẫn chốt. Kiểm thử: `822_tu_luu_khong_chot_buoi.test.sql`.

**LOP-09 một dòng mỗi em (A-23-13, migration 624).** `app.list_class_students` và `app.class_student_group_counts` chỉ giữ một dòng đang học mỗi em trong lớp (ghi danh cũ nhất); `hours_left` là tổng giờ còn của các ghi danh còn hiệu lực của em trong lớp. Trừ giờ buổi: `build_session_roster` chọn ghi danh cũ nhất đủ giờ cho cả buổi (R-GIO-04).

## Hai cột điểm danh (migration 685, DD1 phần 1, anh Trường duyệt 26/11)

Luật: R-DD-02 đến R-DD-05.

| Hàm | Thay đổi |
| --- | --- |
| `set_attendance_teacher` | Lưu ô giáo viên thì chép sang ô vận hành khi ô đó trống hoặc còn là ô chép (`ops_source = 'GIAO_VIEN'`); giáo viên bỏ trống thì ô chép trống theo. Ô vận hành tự ghi không bị đè |
| `set_attendance_ops` | Mỗi dòng chỉ ghi khoá được gửi (`status_code`, `contact_reason_code`, `note`). Trạng thái khác giá trị đang có thì thành ô vận hành tự ghi (`ops_source = 'VAN_HANH'`, kèm người và giờ) |
| `write_attendance_ops` | Nội bộ: ghi một dòng phía vận hành |
| `upsale_candidates`, `get_upsale_ticket`, view `report.class_attendance` | Số buổi vắng, chuyên cần chỉ đọc cột giáo viên |

`absent_today_list` và `absent_today_group_counts` (gọi nhắc trong ngày) vẫn đọc cả cột vận hành. Buổi giáo viên đã ghi trước migration này không được chép bù. Điều kiện Hoàn thành mới (khớp hai cột, Hoàn thành tay) thuộc phần 2.

## Điều kiện Hoàn thành, Hoàn thành tay, Hoàn thành hàng loạt, nhập thay (C-26-05 PR-DD2, migration 686–688)

Luật R-GIO-06, 07, 09, 11, 12; R-GV-05. Sổ giờ (`deduct_session_hours`) không đổi.

| Hàm | Ai gọi | Làm gì |
|---|---|---|
| `finish_session(buổi)` | Điểm danh · Sửa theo phạm vi (giáo viên, trợ giảng của buổi; vận hành, quản lý cơ sở, Admin) | Hoàn thành tay. Đủ điều kiện thì Hoàn thành; chưa đủ thì trả `{done:false, missing:[…]}` |
| `bulk_finish_sessions(buổi[], lý do)` | Điểm danh · Duyệt ở cơ sở của từng buổi | Hoàn thành hàng loạt; trả `{done, skipped:[{session_id, class_code, session_no, reason}]}`. Số buổi tối đa: tham số `session_bulk_done_max` |
| `bulk_finish_sessions_preview(buổi[])` | Như Done hàng loạt | Mig 965: xem trước, chạy đúng luật loại buổi trong giao dịch con rồi hoàn lại (không ghi gì); trả `{ready:[{session_id, class_code, session_no}], skipped:[…, reason]}`. Hộp Hoàn thành hàng loạt gọi khi mở. |
| `enter_for_teacher(buổi, loại, dữ liệu, lý do)` | Điểm danh · Duyệt | Nhập thay `DIEM_DANH`, `NHAN_XET`, `DIEM`, `BTVN` khi buổi chưa Hoàn thành; ghi `session_proxy_entry` |
| `session_done_info(buổi)` | Buổi · Xem phía vận hành (như `session_record`) | Cho BUOI-02 (mig 692): cách hoàn tất, người bấm, lý do, cờ Thiếu nhận xét, điều còn thiếu, các lượt nhập thay (mig 698: chỉ người có Điểm danh · Duyệt thấy) |

- Điều kiện Hoàn thành thêm: ô vận hành bằng ô giáo viên ở mọi dòng. `session_pending_reason` trả **mọi** điều còn thiếu, nối bằng dấu cách. Vận hành sửa cho khớp thì Hoàn thành ngay.
- Dấu Đúng hạn hoặc Trễ hạn đóng khi phần giáo viên đủ (`stamp_teacher_completion`), không chờ khớp; đóng một lần.
- `class_session`: `done_mode` (`TU_DONG`, `TAY`, `HANG_LOAT`), `done_by`, `done_reason`, `done_missing_review` (cờ Thiếu nhận xét).
- Người không phải giáo viên, trợ giảng của buổi không gọi thẳng được hàm ghi điểm danh, nhận xét, điểm, chấm BTVN (`HMT_CAN_NHAP_THAY`).
- Nội bộ (mig 907, Q-59): `session_exam_missing(buổi)` trả việc chấm còn thiếu của buổi Kiểm tra; `session_teacher_missing` luôn gọi hàm này với buổi Kiểm tra, kể cả khi tham số Tắt
- Nội bộ: `session_teacher_missing`, `session_review_missing`, `session_missing`, `apply_session_done`, `bulk_finish_one`, `assert_bulk_finish_input`, `assert_teacher_or_proxy`, `apply_proxy_entry`.

## Tên trạng thái buổi học (migration 807, KHO 2.1, anh chốt 08/12/2026)
- Chỉ đổi chữ danh mục `SESSION_STATUS`, mã giữ nguyên, không đổi luật: `NHAP` Nháp · `DA_CHOT` Chốt lịch · `DONE` Hoàn thành · `HUY_KHONG_PHI` «Huỷ · Được tạo lại» · `HUY_CO_PHI` «Huỷ · Không tạo lại».
- Hai mã huỷ có `extra.stage = 'Huỷ'` và `extra.sub_stage` («Được tạo lại» / «Không tạo lại») cho chỗ cần hiện tách Stage, Sub-stage.
- Các hàm đọc `status_name` từ danh mục (migration 513, 760, 788) tự theo chữ mới. Câu lỗi viết trong các hàm cũ (chữ «Done», «Đã chốt») chưa đổi ở migration này.
- Nút hành động «Chốt danh sách» ở bản ghi buổi giữ tên (tránh trùng tên với bước «Chốt lịch» trên thanh trạng thái).

## Chặn giáo viên, trợ giảng trùng giờ (migration 808, KHO 2.2, anh chốt 08/12/2026)
| Hàm | Ai gọi | Việc |
|---|---|---|
| `app.session_staff_clash(buổi)` | Nội bộ (trigger) | Câu báo buổi đầu tiên chồng giờ với giáo viên hoặc trợ giảng của buổi đã cho (buổi khác còn sống: Nháp, Chốt lịch, Hoàn thành; cùng ngày; giờ giao nhau, chạm đầu mút không tính; tính chéo vai), NULL nếu không trùng. |
| `app.person_session_clash(người, ngày, giờ đầu, giờ cuối, buổi bỏ qua)` | Nội bộ | Buổi đầu tiên còn sống của một người (GV hoặc TG) chồng khung giờ đã cho, hoặc null; trả vai, tên, mã lớp, dòng mô tả. Dùng chung cho trigger, huỷ, xem trước huỷ. |
| `app.staff_drop_note(bỏ GV, bỏ TG)` | Nội bộ | Nhãn «Cần xếp giáo viên/trợ giảng (trùng giờ khi thêm buổi bù)». |
| `app.assert_no_session_staff_clash()` | Trigger `class_session_staff_clash_ins` (AFTER) | Gọi hàm trên; trùng thì lỗi `HMT_TRUNG_GIO_NGUOI_DAY`, cả giao dịch lùi lại. Chạy khi thêm buổi sống, hoặc đổi ngày, giờ, giáo viên, trợ giảng, hoặc buổi sống lại; đổi trạng thái giữa các trạng thái sống thì không kiểm (dữ liệu cũ không bị chặn khi tự chốt, tự hoàn thành). |
| `app.assert_no_session_staff_clash_upd()` (mig 1058) | Trigger `class_session_staff_clash_upd` (AFTER) | Sửa buổi: chỉ đổi trợ giảng thì chỉ kiểm trùng giờ trợ giảng mới; chỉ đổi giáo viên thì chỉ kiểm giáo viên mới (trùng cũ của người kia không chặn); đổi ngày, giờ hoặc buổi sống lại thì kiểm cả hai. Trùng thì lỗi `HMT_TRUNG_GIO_NGUOI_DAY`, cùng câu báo. |
| `app.staff_clash_message(jsonb)` (mig 1058) | Nội bộ | Câu báo trùng giờ từ kết quả `person_session_clash` (cùng dạng câu của `session_staff_clash`). |
- Vì kiểm ở bảng buổi nên mọi đường sinh, đổi buổi đều qua: duyệt lớp, sinh lại lịch, duyệt yêu cầu buổi, dạy thay, dời buổi, đổi lịch qua phiếu. Lớp luân phiên Đại/Hình khác ngày nên không trùng.
- Hàm xem trước `session_move_check`, `session_request_clash_check` giữ nguyên; giao diện dùng kết quả `teacher_clash` để chặn sớm, `room_clash` vẫn chỉ cảnh báo.
- Trung tâm huỷ → tự thêm buổi cuối lịch (`app.cancel_session`, chốt Chat 08/12 theo Ra soát #1212): người dạy (xét riêng GV, TG) đã có buổi chồng giờ thì buổi VẪN được thêm (Nháp) nhưng bỏ người đó, ghi cột mới `class_session.staff_note` «Cần xếp giáo viên (trùng giờ khi thêm buổi bù)»; huỷ không bị lùi. `app.session_cancel_preview` trả thêm `staff_clash` (mảng câu cảnh báo); hộp Huỷ hiện vàng, không chặn.
- Người dạy chưa có tên: câu lỗi bỏ phần tên (không hai dấu cách).
- Chỉ mục dùng: `class_session_teacher_idx (teacher_id, session_date)`, `class_session_assistant_idx (assistant_id, session_date)` có sẵn.

## Nhãn «Cần xếp giáo viên» (migration 818, KHO 4.3, 08/12/2026)
| Hàm | Ai gọi | Việc |
|---|---|---|
| `app.session_labels(buổi)` | Nội bộ (danh sách, bản ghi buổi, cổng GV) | Thêm nhãn `CAN_XEP_GV` (warning, chữ = `class_session.staff_note`) khi buổi còn sống có nhãn vận hành của mig 808. |
| `app.refresh_staff_note()` | Trigger `class_session_refresh_staff_note` (BEFORE UPDATE OF teacher_id, assistant_id, khi có staff_note) | Tính lại nhãn theo vai còn thiếu: gán giáo viên thì nhãn còn «Cần xếp trợ giảng» (nếu thiếu), gán đủ thì nhãn về NULL. Mọi đường gán người (đổi người dạy, dạy thay) đều qua. |
- Giao diện: bộ lọc Nhãn của danh sách buổi có «Cần xếp giáo viên» (`filters.labels = ['CAN_XEP_GV']`); tab Buổi học của lớp mở danh sách buổi lọc theo lớp nên cũng hiện nhãn.

## Huỷ lớp: buổi «Huỷ · Theo lớp» (migration 943, Soi UX 22/12)
- Cột `class_session.cancelled_with_class` (mặc định false). `app.transition_class` khi huỷ lớp: buổi Nháp, Chốt lịch chuyển `HUY_KHONG_PHI` như cũ (không tính phí, đếm là buổi huỷ) và bật cờ; huỷ lớp bắt buộc lý do (`HMT_LOP_CAN_LY_DO`). Dữ liệu cũ: buổi `HUY_KHONG_PHI` của lớp đang Huỷ được bật cờ.
- `app.session_status_display_name(tên danh mục, cờ)`: có cờ thì «Huỷ · Theo lớp». `app.session_list`, `app.session_record` dùng tên này ở `status_name` và trả thêm `cancelled_with_class`.
- `app.class_cancel_preview(lớp)` (Lớp · Xem): `{sessions, students}` cho hộp Huỷ lớp nêu hậu quả.
- Chưa đổi: Group By theo tình trạng vẫn gom theo mã; cổng Giáo viên chỉ hiện «Huỷ»; màn Ngày nghỉ dùng nhãn theo mã.
- Kiểm thử: `supabase/tests/database/943_huy_lop_buoi_theo_lop.test.sql`.

## Dời buổi: chặn ngày đã qua (migration 944, Soi UX 22/12)
- `app.move_session`: dời sang ngày trước hôm nay (giờ Việt Nam) bị chặn `HMT_BUOI_NGAY_DA_QUA`. Giữ nguyên ngày cũ (buổi đã qua chưa Done, chỉ đổi giờ, phòng) vẫn được. Ngày trước ngày khai giảng của lớp: CHỈ cảnh báo, thêm câu vào `warnings` của kết quả.
- `app.session_move_check` trả thêm `past_date` (ngày bị chặn) và `before_start` (câu cảnh báo trước khai giảng hoặc null). Hàm con nội bộ: `app.session_move_is_past`, `app.session_move_before_start_warning` (không cấp cho giao diện).
- Không đổi: phiếu Đổi lịch đã duyệt (`app.apply_session_move`, mig 429) không chặn ngày đã qua.
- Hộp Dời buổi: khoá Xác nhận khi ngày đã qua hoặc không đổi gì (`canSubmitMove`), hiện cảnh báo trước khai giảng.
- Kiểm thử: `supabase/tests/database/944_doi_buoi_chan_ngay_da_qua.test.sql`, `src/pages/buoi/sessionLogic.test.ts`.

## Dời buổi: lý do (migration 1033, Soi UX Đào tạo dòng 115)
- `app.move_session(buổi, ngày, giờ bắt đầu, giờ kết thúc, phòng, lý do)`: thêm `p_reason`, không bắt buộc (Chat 12:09 23/12). Có lý do (đã bỏ dấu cách thừa) thì ghi một ghi chú hệ thống vào nhật ký buổi (`app.add_system_note`, `CLASS_SESSION`): «Dời buổi từ ngày giờ cũ sang ngày giờ mới. Lý do: …». Không có thì không ghi thêm.
- Đổi chữ ký nên drop bản 5 tham số; quyền gọi: authenticated (như cũ).
- Hộp Dời buổi có ô «Lý do dời» (không bắt buộc).
- Kiểm thử: `supabase/tests/database/123_cum_buoi_b_huy_doi_theo_doi.test.sql`.

## Hết giờ dự kiến một cách cho mọi màn (migration 980, Code D 22/12/2026)

- Cách tính (Chat chốt 22/12 20:52): lịch buổi thật trước (`app.enrollment_expected_end`, mig 712); lịch hiện có chưa đủ giờ thì ước tính theo Time Table (giờ còn / giờ mỗi tuần × 7 ngày, `app.class_timetable_end`); không có cả hai thì trống, giao diện ghi «Chưa có lịch».
- `app.enrollment_projected_end(ghi danh)` cho GD-01, GD-02; `app.class_member_projected_end(học sinh, lớp)` cho GD-07, LOP-03 (gom mọi ghi danh còn hiệu lực của em ở lớp). Hai hàm trong, chỉ gọi từ hàm đọc; pgTAP 980 so bốn màn ra cùng một ngày.
- `app.enrollment_record`: `hours.adjusted` (Điều chỉnh + Chuyển phí), để Cấp + Tặng − Học ± Điều chỉnh = Còn lại.
- `app.enrollment_list`: `gifted_hours`, `class_start_date`, `expected_end` (chỉ dòng của trang).
- `app.list_expiring_enrollments`: sắp theo Giờ còn (`p_filters.sort` = `hours_asc` mặc định | `hours_desc`); ngày hiện ra tính như trên chỉ cho dòng của trang. Cờ tình trạng (Sắp hết giờ…) vẫn theo ước tính Time Table của `app.expiring_enrollment_rows` (tính cho mọi dòng). Không sắp theo Hết giờ dự kiến (phải tính cho mọi dòng).
- Mig 1068 (Soi UX Đào tạo dòng 72, 73): `app.list_expiring_enrollments` sắp thêm `end_asc` | `end_desc` (Hết giờ dự kiến, theo đúng ngày đang hiện; chỉ khi chọn sắp này mới tính ngày cho mọi dòng trong phạm vi; dòng chưa có ngày xếp cuối) và `validity_asc` | `validity_desc` (Hạn gói). Mỗi dòng trả thêm `enrollments` [{id, code}] để cột Ghi danh là liên kết; `enrollment_codes` giữ nguyên.
- `app.list_class_students`: `expected_end`, `below_threshold` (giờ còn ≤ ngưỡng theo loại lớp và khối, `app.renew_hours_threshold`, mig 1086; trước đó `upsale_hours_left_threshold`, của cơ sở lớp).

## Đào tạo Lô 3 phần máy chủ (migration 973, Code D 22/12/2026)

- Huỷ buổi: lý do của trung tâm thêm «Khác» (`TT_KHAC`, cần ghi chú). `app.cancel_session` (chép bản 808) xét trung tâm/học sinh theo cột `applies_to` (anh chốt 16/10), không theo tiền tố mã; giao diện cũng lọc lý do theo cột này. Buổi huỷ nhớ buổi thêm vào cuối lịch (`class_session.replacement_session_id`); `app.session_replacement(buổi)` (Buổi · Xem) trả buổi đó để trang buổi hiện «Buổi thay thế».
- Đóng lớp: `app.class_close_check(lớp)` (Lớp · Xem ở cơ sở lớp) liệt kê em còn giờ (ghi danh, số giờ) để hộp Đóng lớp báo trước và khoá nút; luật chặn vẫn ở `app.transition_class` (R-LOP-04).
- Bảng Điểm danh: bấm lại ô «Vận hành» đang chọn thì xoá về trống khi buổi chưa Done (Chat chốt 22/12, dòng 106); buổi Done khoá như cũ.
- Người trình không tự Xác nhận, Duyệt lớp của mình (Soi UX dòng 119, Chat chọn B 22/12): `app.transition_class` (chép bản 689) báo `HMT_LOP_TU_DUYET`, trừ Admin. Tham số `class_self_approval_allowed` (BOOL, mặc định Không, ghi đè theo cơ sở) cho cơ sở chỉ có một người duyệt. `supabase/seed.sql` chỉ bật Có ở local và CI (biến `hmt.cho_phep_seed_local`), staging và chạy thật theo mặc định.

## Hình thức học của em lấy theo lớp (migration 995, Code D 23/12/2026)

- Soi UX Đào tạo dòng 27: LOP-03 Học sinh của lớp ghi «—» ở cột Hình thức học khi ghi danh không ghi riêng.
- Luật: ghi danh không ghi riêng hình thức học thì lấy theo lớp, chỉ khi hình thức của lớp có trong danh mục STUDY_MODE (Offline, Online); lớp OMO nhận cả hai nên để trống, không đoán. Không ghi đè dữ liệu ghi danh.
- `app.class_study_mode(mã lớp)` (hàm trong); `app.list_class_students` chép bản 980, `app.class_student_group_counts` chép bản 865, mỗi hàm chỉ đổi dòng chọn và dòng lọc hình thức học, nên hiện, lọc, Group By ra cùng một giá trị.
- Kiểm thử: `995_lop_hoc_sinh_hinh_thuc_theo_lop`; bài 614b đổi lớp mẫu sang OMO để giữ nghĩa nhóm «Chưa có».

## Danh sách Lớp sắp xếp nhiều cột (migration 1015, Code D 23/12/2026; trước đánh số 1010)

- Soi UX Đào tạo dòng 11: `app.list_classes` nhận thêm `p_sort` = `subject_asc|desc` (theo tên môn), `branch_asc|desc` (mã cơ sở), `size_asc|desc` (sĩ số đang xếp), `start_asc` (ngoài `code_asc|desc`, `start_desc`). Sắp ở máy chủ trên toàn bộ dòng đã lọc rồi mới phân trang; giá trị lạ về theo mã.
- Sửa thẳng trên thân đang chạy (`pg_get_functiondef`, hai chỗ thay), giữ bản vá che mã cũ của 1011.
- Kiểm thử: `1015_lop_sap_xep_cot`.

## Kết thúc dự kiến của lớp chưa sinh buổi (migration 1013, Code D 23/12/2026)

- Soi UX Đào tạo dòng 109: lớp Nháp, Đã trình… (chưa có buổi) xem trước có «Kết thúc dự kiến» nhưng hồ sơ lớp ghi «chưa tính», vì `class.expected_end_date` chỉ ghi khi sinh buổi.
- `app.class_projected_end_date(lớp)` (hàm trong): lớp chưa có buổi nào thì tính từ Time Table đang dùng bằng `app.compute_class_schedule` (cùng cách `app.preview_class_end_date`, bỏ ngày nghỉ lễ); đã có buổi thì null.
- `app.get_class_record` (sửa thẳng trên thân đang chạy bằng `pg_get_functiondef`, giữ bản vá của migration khác như 1011) trả `expected_end_date` = ngày đã lưu, không có thì (1). Chỉ đọc, không ghi bảng.
- Kiểm thử: `1013_lop_ket_thuc_du_kien_truoc_duyet`.

## Lớp lọc theo Giáo viên, Thứ, Phòng (migration 1016, Code D 23/12/2026)

- Soi UX Đào tạo dòng 6: `app.list_classes`, `app.class_group_counts` nhận thêm khoá lọc `teacher_id`, `weekday` (1 = Thứ 2 … 7 = Chủ nhật), `room_id`: lớp có khung giờ đang dùng khớp; chọn nhiều khoá thì cùng một khung giờ phải khớp tất cả.
- Sửa thẳng trên thân đang chạy (`pg_get_functiondef`), giữ bản vá của 1011, 1015. Chỉ mục dùng sẵn của `app.class_slot` (mig 100).
- Giao diện: Lọc nâng cao thêm Giáo viên, Thứ, Phòng; danh sách Giáo viên, Phòng lấy theo cơ sở đang xem (hoặc cơ sở đã lọc) qua `list_class_form_options`. Chưa có Group By theo Giáo viên, Thứ.
- Kiểm thử: `1016_lop_loc_giao_vien_thu_phong`, Vitest `classFilters.test.ts`.

## Ghi danh: Cơ sở, Môn, Khối ở danh sách (migration 991, Soi UX Đào tạo dòng 39, 22/12)
- `app.enrollment_list` trả thêm `branch_id`, `branch_code`, `subject_code`, `subject_name`, `grade_code`, `grade_name`. `p_filters` nhận `subject_code[]` (môn của ghi danh) và `grade_code[]`.
- Khối của ghi danh = khối của lớp đang xếp (Chat chọn (a) 23:44 22/12). Ghi danh không có cột khối, gói có khoảng khối. Chưa có lớp thì khối trống: nhóm «Chưa có», không khớp lọc Khối.
- `app.enrollment_group_counts` nhóm thêm theo `branch`, `subject`, `grade`. `app.enrollment_group_label` có nhãn cho ba trường này (Cơ sở bằng mã).
- `app.enrollment_list` chép bản 980 (#1677: giờ tặng, ngày vào lớp, hết giờ dự kiến), `app.enrollment_group_counts` chép bản 957. Quyền, phạm vi cơ sở không đổi.
- Giao diện GD-01: Filters Môn, Khối; Group By Cơ sở, Môn, Khối; cột Cơ sở, Môn, Khối ẩn mặc định (khung GD01 không vẽ), bật ở «Cột».
- Kiểm thử: `supabase/tests/database/991_ghi_danh_co_so_mon_khoi.test.sql`, `src/pages/ghi-danh/enrollGroup.test.ts`.

## Lớp nạp học dở: Đang học, bỏ Lệch lịch giả (migration 1020, Code D 23/12/2026)

- Chat chốt (a) + (b) lúc 07:57 (Soi UX Đào tạo vòng 2 dòng 133, 142; Migrate 07:54: lớp nạp chỉ có buổi sinh sau ngày chốt). Phần (a) Migrate điền số buổi đã học ở vòng nạp sau.
- `app.class_operating_status` (chép bản 100): «Đang học» khi có buổi Done, hoặc `legacy_sessions_done > 0`, hoặc lớp nạp (không có buổi nào ngày ≤ ngày khai giảng) đã tới ngày khai giảng. Giới hạn: lớp mới có ngày khai giảng lệch thứ của khung giờ có thể hiện «Đang học» sớm vài ngày trước buổi đầu.
- `app.refresh_schedule_flags` (chép bản 781): dòng xếp lớp có ngày vào lớp trước ngày hệ thống sinh buổi đầu tiên cho lớp (ngày tạo buổi sớm nhất, không phải ngày của buổi: buổi dời, huỷ đúng ngày vào lớp vẫn báo lệch) thì không đặt cờ Lệch lịch; cờ đang bật thì gỡ (TU_HET). Migration gỡ một lần các cờ giả đã có.
- Kiểm thử: `1020_lop_nap_dang_hoc_bo_lech_lich_gia`.

## Danh sách Lớp: chip «Chưa có lịch», «Chưa có giáo viên» (migration 1021, Code D 23/12/2026)

- Chat 08:37 (Soi UX Đào tạo vòng 2): cơ sở cần tìm nhanh lớp nạp còn thiếu Time Table, thiếu giáo viên để xếp dần.
- `app.list_classes`, `app.class_group_counts` nhận khoá `missing` (mảng, chọn nhiều là HOẶC): `SCHEDULE` lớp không có khung giờ đang dùng; `TEACHER` lớp không có khung giờ đang dùng nào có giáo viên (gồm lớp chưa có lịch). Vá trên thân đang chạy, giữ 1011, 1015, 1016.
- Giao diện: nhóm chip «Còn thiếu»; lớp Đã duyệt chưa có lịch hiện nhãn «Chưa có lịch» ở cột Thứ; ô Phòng, Vận hành trống để trắng (anh chốt 26/11); dòng phụ «mã cũ LR» (mã đã che chỉ còn tiền tố) không hiện.
- Kiểm thử: `1021_lop_loc_chua_co_lich_giao_vien`, `classFilters.test.ts`, `maCu.test.ts`.

## Migration 1056 (23/12/2026, Soi UX 2 khung SOI2_YC02_form, SOI2_YC02_xung_dot_gv): lịch lớp, gợi ý khung trống, trùng giờ khi tạo yêu cầu buổi

| Hàm | Ai | Việc |
| --- | --- | --- |
| `session_request_planner(lớp, tháng, giáo viên, ngày, giờ bắt đầu, giờ kết thúc)` | SESSION · Tạo trong cơ sở của lớp | Chỉ đọc. Trả buổi của lớp trong tháng (lịch), câu trùng giờ giáo viên ở giờ đang chọn (dạy chính hoặc trợ giảng; chỉ báo, duyệt vẫn chặn theo R-LOP-08), và gợi ý khung trống. Giáo viên rỗng thì lấy theo Time Table của lớp. |
| `request_planner_sessions`, `request_planner_clash`, `request_planner_suggestions`, `request_teacher_busy`, `request_free_room` | nội bộ | Các phần của hàm trên. |

Luật gợi ý (Chat chốt 16:04): khung giờ lấy từ Time Table của chính lớp; ngày từ hôm nay tới hết tháng, bỏ ngày lớp đã có buổi và ngày nghỉ (`is_holiday`), hôm nay bỏ giờ đã qua; giáo viên rảnh và còn phòng của cơ sở rảnh (phòng của ca lớp ưu tiên); tối đa `request_slot_suggest_max` (mặc định 3). Yêu cầu đang Chờ duyệt chưa giữ phòng, giờ (chỉ buổi đã sinh mới tính).

Giao diện: ba biểu mẫu Học bù, Củng cố, Bổ trợ có cột phải «Lịch lớp tháng M/YYYY» (bấm ngày để điền ngày) và «Gợi ý khung trống» (bấm Chọn thì điền ngày, giờ, phòng); cảnh báo trùng giờ giáo viên hiện dưới ô giờ.

## Mig 1082: chặn xếp phòng sai (Q-176, anh chốt 10:02 24/12; thay phần phòng của R-LOP-08)
- Trigger `class_session_room_rule_ins`, `class_session_room_rule_upd` (hàm `app.assert_session_room_rule`) trên `app.class_session`: một chỗ cho đổi buổi, xếp lịch, sinh buổi, yêu cầu buổi, buổi bù. Chỉ kiểm buổi vừa thêm, vừa đổi phòng, ngày, giờ hoặc vừa sống lại; bỏ qua khi chạy migration (`hmt.migration`), đang nạp theo gói (`hmt.import_run`) hoặc nạp lẻ một tab qua hàm cổng (`hmt.import_gate`).
- Hàm cổng nạp (Chat 14:29, cách (a)): `app.import_records`, `app.import_training_records` nay là vỏ mỏng cùng chữ ký, đặt `hmt.import_gate = 'on'` trong lúc gọi bản `app.import_records_core`, `app.import_training_records_core` (thân nạp cũ, đổi tên), xong trả cờ về giá trị cũ. Cờ chỉ nới luật phòng. **Sửa thân nạp sau này thì sửa bản `*_core`.**
- `app.room_rule_violation(phòng, ngày, giờ đầu, giờ cuối, lớp, buổi bỏ qua)` (nội bộ) trả `{code, message}` hoặc NULL:
  - `HMT_PHONG_SAI_LOAI_LOP`: phòng khai chỉ lớp nhóm mà xếp lớp riêng, hoặc ngược lại.
  - `HMT_PHONG_TRUNG_LOP_NHOM`: hai lớp nhóm chồng giờ trong một phòng.
  - `HMT_PHONG_NHOM_CHUNG_RIENG`: lớp nhóm chung giờ với lớp riêng.
  - `HMT_PHONG_DU_LOP_RIENG`: số lớp riêng CÙNG LÚC (đỉnh chồng giờ) vượt `app.room_private_max(phòng)` (mig 1078).
- `app.room_capacity_note(phòng, lớp)` (nội bộ): câu nhắc khi sĩ số đông hơn số chỗ (`app.room.capacity`), không chặn.
- `app.session_move_check`, `app.session_request_clash_check`: `room_clash` nay là câu chặn của luật mới và câu nhắc sĩ số. `app.class_clash_warnings` chỉ đếm buổi sai luật mới. Hai lớp riêng chung phòng trong mức không còn bị báo nhầm.

## Buổi 0 em không vào «Buổi chưa hoàn tất» (migration 1096)
Chat 17:25 24/12, Soi UX dao-tao 175; nối mig 1032. Kiểm thử: `1096_buoi_0_em_khong_chua_hoan_tat.test.sql`.
- `app.session_pending_list` và `app.session_pending_group_counts` chỉ lấy buổi Đã chốt có ít nhất một dòng điểm danh đang hiệu lực.
- Buổi 0 em không có hạn, không có việc (mig 1032), nên không vào lọc Chưa hoàn tất, không hiện Quá hạn, không đếm vào Group By.
- Quyền, phạm vi, trạng thái buổi, trừ giờ không đổi.

### Mig 1093: tách chặn và nhắc về phòng; lịch tuần theo luật phòng (Chat 16:41 24/12)
- `app.session_move_check`, `app.session_request_clash_check`: thêm `room_block` (câu chặn của luật phòng: lưu hoặc duyệt sẽ bị từ chối) và `room_note` (câu nhắc sĩ số vượt số chỗ, không chặn). `room_clash` giữ là gộp cả hai.
- Giao diện: hộp Dời buổi khoá nút Xác nhận khi `room_block` có câu (câu hiện đỏ, câu nhắc hiện vàng). Duyệt yêu cầu buổi: có câu chặn thì báo lỗi, không duyệt; chỉ có câu nhắc thì hỏi lại «Vẫn duyệt».
- `app.week_sessions`: cờ `room_clash` = buổi chưa Done vi phạm `app.room_rule_violation`. Hai lớp riêng chung phòng trong mức không còn bị tô. Luật phòng không miễn lớp luân phiên cùng nhóm (trigger cũng không miễn). Cờ trùng giáo viên giữ nguyên.
- pgTAP: `1093_phong_tach_chan_nhac.test.sql`.
## Mig 1098: «Cần kiểm giờ» ở màn nhân viên (Q-192, 24/12/2026)

Dấu là `app.legacy_enrollment_check.hours_unknown` (mig 1069, 1097). Chỉ `app.mark_enrollment_hours_checked` (mig 1097) gỡ được dấu; Điều chỉnh giờ không gỡ. Mig này chỉ đổi bốn hàm đọc:
- `app.enrollment_list`, `app.enrollment_group_counts`: `p_filters.hours_check`. `true` giữ ghi danh còn dấu, `false` giữ ghi danh không có dấu. Mỗi dòng của `enrollment_list` trả thêm `hours_unknown` và `file_hours_left`.
- `app.enrollment_record`: trả thêm `hours_check` gồm `needed`, `file_hours_left`, `checked_at`, `checked_by_name`, `checked_note`, `opening_hours_checked`. Ghi danh không có dấu và chưa từng kiểm thì giá trị là null.
- `app.list_class_students`: mỗi dòng trả thêm `hours_unknown`.
- Các hàm của cổng Giáo viên, Học tập, Phụ huynh không đổi, nên người ngoài nhân viên không thấy dấu.


## Mig 1112: «Cần kiểm giờ» lọc được ở lớp và hồ sơ học sinh (Q-192, Chat 16:18 25/12/2026)

- `app.list_class_students`, `app.class_student_group_counts`: `p_filters` nhận `hours_check` (true: chỉ em có ghi danh còn dấu; false: chỉ em không có dấu). Dấu lấy như cột `hours_unknown` của mig 1098. Phạm vi «được phân công» (giáo viên) không thấy dấu nên lọc true ra rỗng. Vá trên thân đang chạy.
- Giao diện:
  - LOP-09 Học sinh của lớp: chip «Cần kiểm giờ» ở nhóm Giờ, như danh sách Ghi danh.
  - Hồ sơ học sinh, tab Học tập: ô lọc «Giờ» và nhãn «Cần kiểm giờ» ở cột Tình trạng. Tab đọc bằng `app.enrollment_list` (lọc `hours_check` của mig 1098), không đổi DB.
- Kiểm thử: `supabase/tests/database/1112_can_kiem_gio_loc_lop.test.sql`.

**Mig 1116 (Soi UX Đào tạo dòng 119, Chat 21:57 25/12): người trình lớp không thấy việc duyệt lớp của mình.** Cùng điều kiện luật 973 (người trình không tự Xác nhận, Duyệt; trừ Admin; trừ khi cơ sở bật `class_self_approval_allowed`):
- `my_approval_items`, nhánh LOP: bỏ lớp do chính người gọi trình. «Việc chờ tôi duyệt» và thông báo chuông «Chờ bạn duyệt» (sinh từ danh sách này, mig 1106) không còn đưa lớp đó cho người trình.
- `get_class_record` trả `self_approval_blocked` (boolean). Hồ sơ lớp bỏ «Xác nhận», «Duyệt» khỏi menu Hành động khi cờ bật. Luật vẫn kiểm ở `transition_class` (`HMT_LOP_TU_DUYET`).

**Em Dừng nạp thiếu ngày dừng ở LOP-09 (mig 1121, Tester 18:57 26/12).** Bộ nạp (mig 947, 966) không tạo dòng xếp lớp cho ghi danh Dừng thiếu ngày dừng; ghi danh chỉ trỏ lớp qua `app.legacy_enrollment_check.class_id`.
- `app.class_placement_rows(lớp)` (hàm trong, không cấp cho người dùng): trả các dòng xếp lớp của lớp, cộng một dòng ảo cho mỗi ghi danh Dừng có dòng đối chiếu ở lớp mà không có dòng xếp lớp ở lớp đó. Dòng ảo có `left_no_date` true; bên trong mang `end_date` '-infinity' để các phép «đã rời» sẵn có tính đúng.
- `app.list_class_students`, `app.class_student_group_counts` đọc từ hàm này. Dòng ảo trả `end_date` null và `left` true; giao diện hiện «Đã rời lớp», ngày rời để trống. Dòng nằm ở lọc «Đã rời lớp», và Group By đếm cùng phép. Sĩ số lớp không đổi.
- Chỉ mục: dùng `legacy_enrollment_check_class_idx` có sẵn (mig 105).

## Mig 1125: hồ sơ ghi danh Dừng, Hoàn thành hiện giờ còn của file cũ (Chat 16:03 27/12/2026)

- `app.enrollment_record`: trả thêm `closed_file_hours_left`. Giá trị là `app.legacy_enrollment_check.file_hours_left` (mig 1097) khi ghi danh ở tình trạng Dừng hoặc Hoàn thành và file còn giờ (lớn hơn 0); trường hợp khác là null. Chỉ để đọc: sổ giờ và dấu «Cần kiểm giờ» không đổi. Ai đọc được hồ sơ ghi danh thì thấy (giáo viên không đọc được). Vá trên thân đang chạy.
- Giao diện GD-02, khối Quỹ giờ: dòng chữ phụ «File cũ: còn N giờ», cùng chữ của khối kiểm giờ (`fileHoursText`). Khi ghi danh đã có khối kiểm giờ thì không hiện dòng này, để chữ không lặp.
- Ô «Mã cũ» của GD-02 đọc theo vai (`maCuTheoVai`): máy chủ đã che theo vai (mig 1115). Trước đây giao diện che thêm một lần nên Quản trị chỉ thấy «M».
- pgTAP: `1125_ghi_danh_ket_thuc_gio_file_cu.test.sql`.
