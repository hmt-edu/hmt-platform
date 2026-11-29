# Cổng Giáo viên theo BA 29/11: phần DB (C-29-02, migration 726–729)

Nguồn: BA Cổng Giáo viên bản 1 (anh Trường OK 29/11/2026 21:25) mục 7.2, 7.5, 7.6, 9, 11. Luật: R-V2-21, R-V2-38, R-GV-08, R-GIO-07, AS-05, AS-06, AS-08.
Chỉ có phần DB; giao diện làm sau khi Design vẽ khung laptop (thứ tự trong BA).

## 726: Nhận xét chung cả lớp (BA 7.2)
- Cột `app.session_content.class_comment` (không bắt buộc, không thuộc điều kiện Done).
- `app.save_session_content(buổi, dòng, BTVN, phiên bản, p_class_comment)`: thêm tham số cuối. `null` = giữ nguyên (giao diện cũ gọi không làm mất), chuỗi rỗng = xoá. Sửa tới khi Done (sau Done: `HMT_BUOI_DA_DONE`).
- `app.session_overview(buổi)` trả thêm `class_comment`.

## 727: Cờ Đã xuất ghi người xuất (R-V2-38, BA 11)
- Cột `exported_by`, `exported_at` ở `app.session_student_review`; có cờ thì có lúc xuất (ràng buộc). Dòng cũ lấy giờ sửa cuối làm mốc, người xuất trống.
- `app.set_review_exported(buổi, em, cờ)`: ghi người, lúc xuất; bỏ cờ thì xoá. Quyền giữ nguyên: Điểm danh · Xem trong phạm vi buổi, nên CSKH cùng cơ sở xuất thay được.
- Mới: `app.review_export_marks(buổi)` → `[{student_id, exported_at, exported_by_name}]` cho «Đã gửi PH x/y».

## 728: Danh mục ticket giáo viên mục 9.2 (AS-05, AS-06)
| Nhóm | Nhóm con | Tính chất | Mức độ |
| --- | --- | --- | --- |
| GV_10 Buổi học | 01 Xin buổi củng cố · 02 Xin buổi bổ trợ · 03 Xin buổi học bù · 04 Nhờ dạy thay, đổi giáo viên một buổi · 05 Xin nghỉ · 06 Đổi giờ, đổi phòng | Cần hỗ trợ | Thường |
| GV_11 Sửa sau Done | 01 Sửa điểm danh (`edit_target` DIEM_DANH) · 02 Sửa nhận xét (NHAN_XET); bắt buộc lớp + học sinh + buổi | Cần hỗ trợ | Thường |
| GV_01 Học sinh | 10 Nhờ liên hệ phụ huynh · 01 Học kém · 05 Nghỉ nhiều (hai mục này bắt buộc lớp + học sinh) · 04 Đề nghị chuyển lớp, đổi trình độ · 08 An toàn, sức khoẻ | Phản ánh | Thường; An toàn, sức khoẻ: Khẩn |
| GV_06 Cơ sở vật chất, học liệu | 01 Phòng, máy chiếu, mạng · 02 Tài liệu, đề | Phản ánh | Thường |
| GV_12 Công việc của tôi | 01 Giờ dạy, thù lao giờ · 02 Tài khoản · 03 Việc khác | Cần hỗ trợ | Thường |

Mã cũ trùng nghĩa giữ nguyên (ticket cũ vẫn trỏ đúng), chỉ đổi tên. Nhóm, nhóm con cũ không còn trong 9.2 chỉ Ngừng (GV_02, 03, 04, 05, 07, 08, 09 và GV_01_02, 03, 06, 07, 09), không xoá. Admin vẫn sửa tên, thứ tự, mức độ ở màn cấu hình; `edit_target` là luật lõi, chỉ đặt bằng migration.

## 729: Ticket sửa sau Done (R-V2-21, BA 7.6, 11)
Bảng `app.session_edit_request` (một yêu cầu cho mỗi ticket; mỗi em, mỗi loại chỉ một yêu cầu đang mở) và `app.session_edit_log` (mỗi ô đổi một dòng: ô, cũ, mới, lý do, người, lúc; chỉ thêm). RLS đọc theo `app.session_visible`.

| Hàm | Ai gọi | Làm gì | Lỗi chính |
| --- | --- | --- | --- |
| `app.teacher_create_ticket(dữ liệu)` (thêm nhánh) | Giáo viên, trợ giảng của buổi | Nhóm con có `edit_target`: cần `class_id`, `session_id`, `student_id`; buổi Done; em trong danh sách (sửa nhận xét: em có mặt). Tạo ticket + yêu cầu Chờ duyệt, lý do = mô tả ticket | `HMT_THIEU_THONG_TIN`, `HMT_BUOI_CHUA_DONE`, `HMT_EM_KHONG_CO_MAT`, `HMT_DA_CO_YEU_CAU_SUA`, `HMT_KHONG_CO_QUYEN` |
| `app.decide_session_edit_request(ticket, duyệt, ghi chú)` | Quản lý đào tạo: Điểm danh · Duyệt ở cơ sở của buổi (cùng quyền sửa điểm sau Done) | Duyệt hoặc từ chối (từ chối phải ghi lý do); một lần | `HMT_KHONG_CO_QUYEN`, `HMT_CAN_GHI_CHU`, `HMT_YEU_CAU_DA_XU_LY` |
| `app.apply_session_edit(ticket, dữ liệu)` | Giáo viên, trợ giảng của buổi | Sửa đúng em, đúng loại đã duyệt, một lần. NHAN_XET `{scores:[{criterion_id,state,score}], comment?, improvement?}`; DIEM_DANH `{status_code, reason_code, note?}` (lý do theo danh mục như R-GIO-07, sửa cột giáo viên). Ghi nhật ký, chuyển Đã sửa | `HMT_YEU_CAU_CHUA_DUYET`, `HMT_YEU_CAU_DA_XU_LY`, `HMT_KHONG_CO_THAY_DOI`, `HMT_DIEM_KHONG_HOP_LE`, `HMT_THIEU_THONG_TIN`, `HMT_CAN_GHI_CHU` |
| `app.session_edit_requests(buổi)` | Ai xem được buổi | Danh sách yêu cầu của buổi để màn Buổi dạy mở đúng ô | `HMT_KHONG_CO_QUYEN` |

Ticket vẫn đi luồng 7 bước chung (AS-02): các hàm trên không tự đổi trạng thái ticket; người phụ trách đóng như thường.

Kiểm thử: `supabase/tests/database/726_cong_gv_nhan_xet_lop_xuat_ticket_sua.test.sql`.
