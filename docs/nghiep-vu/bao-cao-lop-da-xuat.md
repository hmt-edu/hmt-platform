# Cờ buổi «Đã xuất báo cáo lớp» (C-30-05, migration 731)

Nguồn: BA Cổng Giáo viên 29/11 mục 7.1, 7.5; anh Trường OK 30/11 01:30. Báo cáo lớp gửi nhóm Zalo (không điểm từng em) xuất một lần cho cả buổi.

- Bảng `app.session_class_report`: một dòng mỗi buổi (`session_id` duy nhất): `last_exported_by`, `last_exported_at`, `export_count`. Không có dòng = chưa xuất.
- Bảng `app.session_class_report_export`: nhật ký, mỗi lần xuất một dòng (`exported_by`, `exported_at`). Chỉ thêm.
- RLS đọc theo `app.session_visible` (giáo viên, trợ giảng của buổi; vận hành theo phạm vi Điểm danh · Xem). Ghi chỉ qua hàm.

| Hàm | Ai gọi | Làm gì | Lỗi chính |
| --- | --- | --- | --- |
| `app.mark_class_report_exported(buổi)` | Giáo viên, trợ giảng của buổi; CSKH, vận hành cùng cơ sở (như `set_review_exported`) | Ghi một dòng nhật ký; ghi đè người, lúc xuất lần cuối, cộng số lần. Trả `{session_id, exported_at, exported_by, exported_by_name, export_count}` | `HMT_KHONG_TIM_THAY`, `HMT_KHONG_CO_QUYEN`, `HMT_BUOI_CHUA_XUAT_DUOC` |

Chỉ nhận buổi Đã chốt hoặc Done và đã tới giờ bắt đầu (giờ Việt Nam); buổi Nháp, Huỷ, chưa diễn ra báo `HMT_BUOI_CHUA_XUAT_DUOC` (Ra soát 02:24, C-30-07). Mốc tính là giờ bắt đầu, chưa chốt: Chat chọn giờ kết thúc thì đổi một dòng trong hàm.

Cờ Đã xuất từng em (`app.set_review_exported`, R-V2-38) giữ làm theo dõi, không dùng tính hạn. Nhãn «Đã xuất báo cáo lớp», «Chưa xuất báo cáo lớp» (mã `CHUA_GUI_PH`, chữ đổi ở migration 743) (quá `teacher_parent_send_due_hours` sau giờ kết thúc mà buổi chưa có dòng trong `app.session_class_report`) do Code B dựng (thẻ B-30-02).

Kiểm thử: `supabase/tests/database/731_bao_cao_lop_da_xuat.test.sql`.
