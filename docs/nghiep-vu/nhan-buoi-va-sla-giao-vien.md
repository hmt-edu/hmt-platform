# Nhãn buổi và SLA giáo viên (B-29-01, migration 721–724; B-30-02, migration 732–733; B-30-05, migration 736–737; B-30-07, migration 743; B-30-11, migration 747)

Nguồn: BA Cổng Giáo viên bản 1 (anh Trường OK 29/11/2026), mục 2 (trạng thái và nhãn), mục 3 (SLA), mục 11 (đồng bộ CRM).
Nhãn không phải trạng thái: 5 trạng thái buổi giữ nguyên.

## Tham số mới (QT-09, nhóm `SLA_GIAO_VIEN`, ghi đè theo cơ sở)

| Khoá | Mặc định | Đơn vị | Dùng ở |
| --- | --- | --- | --- |
| `teacher_attendance_due_minutes` | 15 | phút | nhãn «Chưa điểm danh» |
| `teacher_attendance_remind_minutes` | 10 | phút | `app.teacher_reminders` (nhắc điểm danh) |
| `teacher_complete_remind_hours` | 2 | giờ | `app.teacher_reminders` (nhắc hoàn tất) |
| `teacher_parent_send_due_hours` | 12 | giờ | nhãn «Chưa xuất báo cáo lớp» |
| `teacher_late_homework_due` | 1 | buổi | nhãn «BTVN treo» |

`teacher_session_complete_hours` (8 giờ) giữ nguyên.

## Hàm

| Hàm | Việc | Ai gọi |
| --- | --- | --- |
| `app.session_progress(buổi)` | số đếm tiến độ: điểm danh, nội dung, nhận xét, BTVN buổi trước, đã xuất từng em (chỉ theo dõi), lệch hai cột; báo cáo lớp: `class_report_exported_at` (null = chưa xuất), `class_report_exported_by_name`, `class_report_due_at` (giờ kết thúc + `teacher_parent_send_due_hours`) | nội bộ |
| `app.session_labels(buổi)` | MỘT nơi tính nhãn: `{codes, labels, progress}`; mỗi nhãn `{code, text, tone, count_done?, count_total?, hours?}` | nội bộ |
| `app.stamp_session_tasks(buổi)` | ghi lần đầu giờ xong: `attendance_done_at`, `review_done_at`, `homework_done_at`, `parent_sent_at` (= lần đầu xuất báo cáo lớp, mig 733) | trigger trên điểm danh, nhận xét, điểm kiểm tra, cờ đã xuất, kết quả BTVN, `app.session_class_report` |
| `app.late_homework_overdue(buổi)` | số bài Nộp sau chấm ở buổi này đã qua hạn hoàn tất của buổi thứ `teacher_late_homework_due` sau buổi này (cùng lớp); lớp chưa có buổi đó thì 0 | nội bộ (`session_labels`) |
| `app.session_reminders(buổi)` | việc cần nhắc của một buổi Chốt lịch: `DIEM_DANH` (từ mốc nhắc, quá hạn điểm danh thì `overdue`), `HOAN_TAT` (từ hạn hoàn tất − `teacher_complete_remind_hours`, còn thiếu nội dung, nhận xét, BTVN) | nội bộ |
| `app.teacher_reminders()` | «ai cần nhắc» gom theo người (giáo viên, trợ giảng): `[{teacher_id, teacher_name, items}]`, buổi Chốt lịch trong cửa sổ hôm nay − (ceil(H/24) + 1) ngày, H = `teacher_session_complete_hours` lớn nhất giữa giá trị chung và ghi đè theo cơ sở; chỉ đọc, chưa gửi thông báo | giáo viên (việc của mình), vận hành, quản lý (theo cơ sở); không quyền: `HMT_KHONG_CO_QUYEN` |
| trigger `class_session_closed_at` | ghi `closed_at` khi buổi Nháp sang Chốt lịch | hệ thống |
| `app.teacher_my_sessions(..., p_labels)` | thêm lọc nhãn, mỗi dòng có `labels`, `progress` | giáo viên, trợ giảng |
| `app.session_list(p_filters.labels)` | thêm lọc nhãn, mỗi dòng có `labels`, `progress` | CRM Buổi học |
| `app.session_group_counts(p_filters.labels)` | cùng bộ lọc nhãn | CRM Buổi học |
| `app.session_list` (mig 751) | mỗi dòng thêm `complete_due_at` = giờ kết thúc + `teacher_session_complete_hours` (cơ sở của buổi), chỉ buổi Chốt lịch, Hoàn thành; cột «Hạn hoàn tất» GV2-08 | CRM Buổi học |
| `app.session_record` (mig 751) | thêm `complete_due_at` (Chốt lịch và Hoàn thành; `complete_deadline` cũ chỉ Chốt lịch, giữ nguyên), `labels`, `progress` (cùng `app.session_labels`): khối «Báo cáo lớp và phiếu từng em», nút «Phiếu từng em x/y». Quyền như cũ | CRM chi tiết buổi |

## Mã nhãn

| Mã | Chữ | Tone | Khi nào |
| --- | --- | --- | --- |
| `DANG_DIEN_RA` | Đang diễn ra | info | Chốt lịch, trong giờ học |
| `CON_THIEU` | Còn thiếu: Điểm danh x/y, Nội dung, Nhận xét x/y, BTVN x/y | warning | Chốt lịch, hết giờ, chưa quá hạn, phần giáo viên chưa đủ |
| `QUA_HAN` | Quá hạn | danger | Chốt lịch, quá hạn hoàn tất, chưa đóng dấu |
| `DUNG_HAN` / `TRE_HAN` | Đúng hạn / Trễ hạn Xh | success / danger | Hoàn thành, theo dấu R-GV-05 |
| `THIEU_NHAN_XET` | Thiếu nhận xét | warning | Hoàn thành hàng loạt còn thiếu (R-GIO-12) |
| `LECH_DIEM_DANH` | Lệch điểm danh | warning | chưa Hoàn thành, hai cột đều có mà khác (R-DD-06) |
| `DA_XUAT_BAO_CAO_LOP` | Đã xuất báo cáo lớp | neutral | buổi đã xuất báo cáo lớp (cờ mức buổi `app.session_class_report`, mig 731) |
| `CHUA_GUI_PH` | Chưa xuất báo cáo lớp (mig 743; mã giữ nguyên) | warning (mig 747, canvas GV2 v7) | Chốt lịch hoặc Hoàn thành, quá `teacher_parent_send_due_hours` sau giờ kết thúc mà buổi chưa xuất báo cáo lớp |
| `BTVN_TREO` | BTVN treo n bài | warning | Chốt lịch hoặc Hoàn thành, có bài Nộp sau chấm ở buổi này quá hạn cập nhật (R-GV-16), chỉ tính em còn trong lớp ở buổi sau; không chặn Hoàn thành |
| `CHUA_CHOT_DS` | Chưa chốt danh sách | danger | tới giờ học mà vẫn Nháp |
| `CHUA_DIEM_DANH` | Chưa điểm danh | danger | quá hạn điểm danh (từ giờ bắt đầu, hoặc từ lúc chốt nếu chốt muộn) |
| `DAY_THAY` | Dạy thay | neutral | giáo viên của buổi khác giáo viên của khung giờ |

Buổi Chốt lịch chưa tới giờ: không nhãn (ngoài Dạy thay). Kiểm thử: `supabase/tests/database/721_b29_nhan_buoi_sla.test.sql`.

B-30-02 (anh OK 30/11 01:30): bỏ mã `DA_GUI_PH` «Đã gửi PH x/y». Cờ Đã xuất từng em (`app.set_review_exported`, R-V2-38) vẫn đếm trong `progress.exported_done/exported_total` để theo dõi, không tính hạn, không ra nhãn.

B-30-05: «BTVN treo» chỉ tính dòng Nộp sau thật; em vắng buổi chấm mà có mặt buổi giao (R-GV-11, chưa có dòng kết quả) chưa tính. Chuông nhắc chưa có giao diện, chưa gửi thông báo; nhắc «Gửi PH khi buổi vừa Hoàn thành» chưa làm.

## Trường riêng của buổi cho Lịch dạy GV (migration 809, KHO 2.3, quyết định anh Trường 08/12/2026)

Nhãn thành các TRƯỜNG riêng để Danh sách của Lịch dạy (/gv/lich) có cột, lọc, Group By. Không thêm bảng: tính từ chính kết quả `app.session_labels` (một nguồn).

| Hàm | Làm gì | Ai gọi |
|---|---|---|
| `app.session_missing_items(buổi, tiến độ)` | danh sách việc còn thiếu «Điểm danh x/y, Nội dung, Nhận xét x/y, BTVN x/y» (R-GIO-06, Q-198; buổi Kiểm tra luôn nêu điểm, Q-59); tách từ `session_labels`, không đổi luật | nội bộ (`session_labels`, `session_fields`) |
| `app.session_deadline_field(buổi)` | trường «Hạn hoàn tất»: `QUA_HAN` Quá hạn (qua hạn, chưa đóng dấu, cả buổi Nháp) · `SAP_QUA_HAN` Sắp quá hạn (đã kết thúc, hạn còn dưới `teacher_deadline_soon_hours`) · `CON_HAN` Còn hạn · `DUNG_HAN` / `TRE_HAN` theo dấu R-GV-05. Null: buổi Huỷ, Done chưa có dấu. «Trễ hạn» KHÔNG dùng cho buổi chưa xong (F2) | nội bộ (`session_fields`, `teacher_class_overview`) |
| `app.session_fields(buổi, kết quả nhãn)` | `{work, deadline, class_report, attendance_match, substitute}`. Tiến độ việc: Chưa tới giờ · Chưa chốt danh sách · Đang diễn ra · Chưa điểm danh · Còn thiếu: … · Đã đủ · Thiếu nhận xét · BTVN treo n bài. Báo cáo lớp (Đã chốt, Done): Đã xuất · Chưa xuất · Chưa tới hạn. Điểm danh khớp vận hành (Đã chốt, đã tới giờ): Lệch n em · Không lệch. Dạy thay: true/false (R-LOP-11) | nội bộ (`teacher_my_sessions`) |
| `app.teacher_my_sessions` (809) | thêm `fields` mỗi dòng; thêm `grid_first_hour`, `grid_last_hour` (khung giờ lưới, tham số chung). Không đổi chữ ký, quyền, phạm vi | /gv Lịch dạy |
| `app.teacher_class_overview` (809) | `sessions[].timeliness` (ghi «Trễ hạn» cho buổi CHƯA Done, F2) thay bằng `sessions[].deadline` = `app.session_deadline_field` | /gv Chi tiết lớp, tab Buổi học |

Tham số mới (QT-09): `teacher_schedule_grid_first_hour` (7 giờ), `teacher_schedule_grid_last_hour` (22 giờ), nhóm Cổng giáo viên, không ghi đè theo cơ sở; `teacher_deadline_soon_hours` (24 giờ), nhóm SLA giáo viên, ghi đè theo cơ sở được.
Kiểm thử: `supabase/tests/database/809_gv_lich_day_truong_buoi.test.sql`, thêm ở `760_…` và `127_…`.

## Đồng hồ điểm danh (migration 824)

`app.session_attendance_clock(buổi)` → `{state, server_now, start_at, due_at, seconds_left, attendance_done, attendance_total}`. Quyền: Điểm danh · Xem trên buổi. Giờ tính ở máy chủ; giao diện đếm lùi từ `seconds_left`, hết thì gọi lại.

| `state` | Khi nào | `seconds_left` |
|---|---|---|
| `CHUA_DEN_GIO` | chưa tới giờ bắt đầu | tới giờ học |
| `DEN_GIO` | đã tới giờ, chưa tới mốc nhắc | tới hạn điểm danh |
| `SAP_HET_HAN` | từ `teacher_attendance_remind_minutes` tới hạn | tới hạn |
| `QUA_HAN` («Quá hạn điểm danh») | quá `teacher_attendance_due_minutes` mà còn em chưa tích | 0 |
| `DA_DIEM_DANH` | đã chốt, không còn em chưa tích | trống |
| `CHUA_CHOT_DS` | tới giờ mà buổi còn Nháp | trống |
| trống | buổi Hoàn thành, Huỷ, Đã thay | trống |

Mốc tính từ giờ bắt đầu, hoặc lúc chốt danh sách nếu chốt muộn (R-GV-16). Hạn chỉ để hiển thị, gắn nhãn, báo cáo: không chặn điểm danh. Kiểm thử: `supabase/tests/database/824_dong_ho_diem_danh.test.sql`.
