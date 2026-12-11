# Cổng Giáo viên theo BA 29/11: phần DB (C-29-02, migration 726–729)

Nguồn: BA Cổng Giáo viên bản 1 (anh Trường OK 29/11/2026 21:25) mục 7.2, 7.5, 7.6, 9, 11. Luật: R-V2-21, R-V2-38, R-GV-08, R-GV-23, R-GIO-07, AS-05, AS-06, AS-08.
Chỉ có phần DB; giao diện làm sau khi Design vẽ khung laptop (thứ tự trong BA).

## 726: Nhận xét chung cả lớp (BA 7.2)
- Cột `app.session_content.class_comment` (không bắt buộc, không thuộc điều kiện Hoàn thành).
- `app.save_session_content(buổi, dòng, BTVN, phiên bản, p_class_comment)`: thêm tham số cuối. `null` = giữ nguyên (giao diện cũ gọi không làm mất), chuỗi rỗng = xoá. Sửa tới khi Hoàn thành (sau Hoàn thành: `HMT_BUOI_DA_DONE`).
- `app.session_overview(buổi)` trả thêm `class_comment`.

## 727: Cờ Đã xuất ghi người xuất (R-V2-38, BA 11)
- Cột `exported_by`, `exported_at` ở `app.session_student_review`; có cờ thì có lúc xuất (ràng buộc). Dòng cũ lấy giờ sửa cuối làm mốc, người xuất trống.
- `app.set_review_exported(buổi, em, cờ)`: ghi người, lúc xuất; bỏ cờ thì xoá. Quyền giữ nguyên: Điểm danh · Xem trong phạm vi buổi, nên CSKH cùng cơ sở xuất thay được.
- Mới: `app.review_export_marks(buổi)` → `[{student_id, exported_at, exported_by_name}]` cho «Đã gửi PH x/y».

## 728: Danh mục ticket giáo viên mục 9.2 (AS-05, AS-06)
| Nhóm | Nhóm con | Tính chất | Mức độ |
| --- | --- | --- | --- |
| GV_10 Buổi học | 01 Xin buổi củng cố · 02 Xin buổi bổ trợ · 03 Xin buổi học bù · 04 Nhờ dạy thay, đổi giáo viên một buổi · 05 Xin nghỉ · 06 Đổi giờ, đổi phòng | Cần hỗ trợ | Thường |
| GV_11 Sửa sau Hoàn thành | 01 Sửa điểm danh (`edit_target` DIEM_DANH) · 02 Sửa nhận xét (NHAN_XET); bắt buộc lớp + học sinh + buổi. **Tạm ẩn khỏi form GV-14** (`teacher_ticket_options` lọc `edit_target`) cho tới khi form có ô Buổi | Cần hỗ trợ | Thường |
| GV_01 Học sinh | 10 Nhờ liên hệ phụ huynh · 01 Học kém · 05 Nghỉ nhiều (hai mục này bắt buộc lớp + học sinh) · 04 Đề nghị chuyển lớp, đổi trình độ · 08 An toàn, sức khoẻ | Phản ánh | Thường; An toàn, sức khoẻ: Khẩn |
| GV_06 Cơ sở vật chất, học liệu | 01 Phòng, máy chiếu, mạng · 02 Tài liệu, đề | Phản ánh | Thường |
| GV_12 Công việc của tôi | 01 Giờ dạy, thù lao giờ · 02 Tài khoản · 03 Việc khác | Cần hỗ trợ | Thường |

Mã cũ trùng nghĩa giữ nguyên (ticket cũ vẫn trỏ đúng), chỉ đổi tên. Nhóm, nhóm con cũ không còn trong 9.2 chỉ Ngừng (GV_02, 03, 04, 05, 07, 08, 09 và GV_01_02, 03, 06, 07, 09), không xoá. Admin vẫn sửa tên, thứ tự, mức độ ở màn cấu hình; `edit_target` là luật lõi, chỉ đặt bằng migration.

## 729: Ticket sửa sau Hoàn thành (R-V2-21, BA 7.6, 11)
Bảng `app.session_edit_request` (một yêu cầu cho mỗi ticket; mỗi em, mỗi loại chỉ một yêu cầu đang mở; trạng thái Chờ duyệt, Đã duyệt, Từ chối, Đã sửa, Đã đóng) và `app.session_edit_log` (mỗi ô đổi một dòng: ô, cũ, mới, lý do, người, lúc; chỉ thêm; `request_id` rỗng khi quản lý sửa điểm danh không qua ticket). RLS đọc theo `app.session_visible`.

| Hàm | Ai gọi | Làm gì | Lỗi chính |
| --- | --- | --- | --- |
| `app.teacher_create_ticket(dữ liệu)` (thêm nhánh) | Giáo viên, trợ giảng của buổi | Nhóm con có `edit_target`: cần `class_id`, `session_id`, `student_id`; buổi Hoàn thành; em trong danh sách (sửa nhận xét: em có mặt). Tạo ticket + yêu cầu Chờ duyệt, lý do = mô tả ticket | `HMT_THIEU_THONG_TIN`, `HMT_BUOI_CHUA_DONE`, `HMT_EM_KHONG_CO_MAT`, `HMT_DA_CO_YEU_CAU_SUA`, `HMT_KHONG_CO_QUYEN` |
| `app.decide_session_edit_request(ticket, duyệt, ghi chú)` | Người có Điểm danh · Duyệt ở cơ sở của buổi (cùng quyền sửa điểm sau Hoàn thành). Sửa điểm danh: Quản lý cơ sở hoặc Admin (anh chốt 30/11 10:48). Sửa nhận xét: quản lý đào tạo theo R-GV-23; danh mục chưa có vai này nên hôm nay cũng là Quản lý cơ sở, Admin | NHAN_XET: duyệt hoặc từ chối (từ chối phải ghi lý do); một lần. DIEM_DANH: chỉ từ chối (duyệt bị chặn, quản lý sửa thẳng). Ticket đã huỷ/đóng thì chặn | `HMT_KHONG_CO_QUYEN`, `HMT_CAN_GHI_CHU`, `HMT_YEU_CAU_DA_XU_LY`, `HMT_DIEM_DANH_QUAN_LY_SUA`, `HMT_TICKET_DA_DONG` |
| `app.apply_session_edit(ticket, dữ liệu)` | Giáo viên, trợ giảng của buổi | Chỉ NHAN_XET: sửa đúng em đã duyệt, một lần, `{scores:[{criterion_id,state,score}], comment?, improvement?}`. Ghi nhật ký, chuyển Đã sửa. DIEM_DANH bị chặn (R-GIO-07, R-GV-23) | `HMT_YEU_CAU_CHUA_DUYET`, `HMT_YEU_CAU_DA_XU_LY`, `HMT_KHONG_CO_THAY_DOI`, `HMT_DIEM_KHONG_HOP_LE`, `HMT_DIEM_DANH_QUAN_LY_SUA`, `HMT_TICKET_DA_DONG` |
| `app.correct_attendance_after_done(buổi, em, trạng thái, lý do, ghi chú)` (thêm) | Quản lý cơ sở, Admin (Điểm danh · Duyệt) | Như cũ (R-GIO-07); thêm: ghi `session_edit_log` cũ/mới/lý do; em có yêu cầu «Sửa điểm danh» Chờ duyệt thì yêu cầu chuyển Đã sửa | như cũ |
| `app.session_edit_requests(buổi)` | Ai xem được buổi | Danh sách yêu cầu của buổi để màn Buổi dạy mở đúng ô | `HMT_KHONG_CO_QUYEN` |

Ticket vẫn đi luồng 7 bước chung (AS-02): các hàm trên không tự đổi trạng thái ticket; người phụ trách đóng như thường. Ngược lại, ticket chuyển Đã huỷ hoặc Đã đóng thì trigger `ticket_close_edit_request` đóng yêu cầu còn mở (Đã đóng), nhả chỗ cho yêu cầu mới. Mở lại ticket không mở lại yêu cầu: gửi ticket mới.

Màn CRM (C-30-15, không migration): trang Buổi học (BUOI-02) có thẻ «Yêu cầu sửa» khi buổi Hoàn thành, đọc `app.session_edit_requests`. Điểm danh: người có Điểm danh · Duyệt (Quản lý cơ sở, Admin) bấm «Sửa điểm danh» (hộp BUOI-14 chọn sẵn em, yêu cầu tự chuyển Đã sửa) hoặc «Từ chối» (bắt buộc lý do). Nhận xét: «Duyệt» hoặc «Từ chối» TẠM chỉ hiện cho Admin vì chưa có vai quản lý đào tạo; hàm DB vẫn cho mọi người có Điểm danh · Duyệt (cả Quản lý cơ sở) gọi. Chưa có danh sách yêu cầu toàn cơ sở; giáo viên chưa có đường tạo yêu cầu (form ticket giáo viên đang ẩn hai nhóm con).

Việc tiếp, chưa làm (Ra soát RS-30-01): sửa sau Hoàn thành chưa đặt lại cờ Đã xuất, Đã gửi PH (cần chốt); quản lý đồng thời là giáo viên của buổi vẫn tự duyệt nhận xét được; `create_ticket`, `change_ticket_category` gọi thẳng chưa kiểm `edit_target`.

Kiểm thử: `supabase/tests/database/726_cong_gv_nhan_xet_lop_xuat_ticket_sua.test.sql`.

## Migration 767 (B-30-30, 30/11): `app.session_overview` trả thêm `class_id`

Hàm bọc của 734 thêm mã lớp của buổi để ngăn kéo nhận xét một em (khung GV2-01_ngan_keo) đọc `app.teacher_student_dashboard` (radar «So với trung bình n buổi trước», số buổi là tham số `teacher_trend_review_window`; «BTVN buổi trước»). Không đổi quyền xem: kiểm quyền vẫn ở `app.session_overview_base`. Phần tiến độ không đổi.

## Migration 825 (KHO 5.8, 11/12): `app.session_overview` trả thêm «Buổi trước»

Thêm `total_sessions` (tổng số buổi của lớp), `prev_session_date`, `prev_lines` (nội dung buổi liền trước còn sống), `prev_homework_text` (BTVN cần chấm). Buổi đầu lớp: ngày và BTVN null, `prev_lines` rỗng. Quyền theo buổi đang mở: người dạy thay đọc được nội dung, BTVN buổi trước. Không trả ghi chú vận hành (R-GV-13). Kiểm thử: `supabase/tests/database/825_tong_quan_buoi_buoi_truoc.test.sql`.

## Migration 826 (KHO 5.14, 11/12): `app.session_overview` trả thêm `class_name`, `branch_name`

`class_name` = tên hiển thị của lớp, cùng cách ghép với tiêu đề màn Lớp CRM (`app.class_title`, ví dụ «Đại số 9 · cơ bản A»); `branch_name` = tên cơ sở của buổi; tên phòng dùng `room_name` đã có. Sửa cách ghép tên ở `classTitleLabel` thì sửa cả `app.class_title`. Kiểm thử: `supabase/tests/database/826_tong_quan_buoi_ten_lop_co_so.test.sql`.
