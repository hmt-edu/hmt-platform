# Chi tiết lớp ở cổng Giáo viên: hàm đọc (A-30-15, migration 745)

Nguồn: BA Cổng Giáo viên 29/11 mục 8. Phần này mới có hàm đọc, chưa có giao diện.

## Hàm cho giáo viên

Quyền: Lớp · Xem. Hàm của một lớp còn đòi người gọi được phân công lớp đó (R-GV-08, R-GV-09).

| Hàm `app.*` | Trả về |
|---|---|
| `teacher_my_classes(gồm lớp đã kết thúc, số dòng, bỏ qua)` | danh sách lớp của tôi: môn, khối, cơ sở, lịch, số buổi Done/tổng, sĩ số, chuyên cần, vai, trạng thái |
| `teacher_class_student_stats(lớp, từ ngày, đến ngày)` | số cả lớp và từng em đang xếp lớp: chuyên cần, BTVN, điểm nhận xét TB, xu hướng, lý do cần chú ý |
| `teacher_class_homework(lớp, số dòng, bỏ qua, từ ngày, đến ngày)` | từng buổi giao bài, mới trước; bài Nộp sau chưa cập nhật đếm riêng |
| `teacher_class_review_trend(lớp, số buổi, từ ngày, đến ngày)` | đường điểm 3 nhóm của cả lớp, các buổi gần nhất, cũ trước |
| `teacher_class_overview` | thêm `grade_name`, `branch_name`, `curriculum_ref` vào `class` |
| `teacher_student_profile` | mỗi buổi thêm `exported_at`, `parent_message` |

## Cách tính

- Phạm vi buổi: buổi Đã chốt hoặc Done của lớp, mọi giáo viên, ngày không sau hôm nay, lọc theo khoảng ngày nếu có.
- Chuyên cần (R-GV-26): (Có mặt + Đi muộn) ÷ số dòng đã điểm danh; vắng có phép và không phép chỉ ở mẫu số; không tính học thử, không tính em đã bị loại khỏi danh sách buổi.
- BTVN (R-GV-12): tính ở buổi giao; Không áp dụng không tính; Nộp sau chưa cập nhật chưa tính; điểm TB không gộp Không làm thành 0.
- Điểm nhận xét: ô Đã đánh giá, tiêu chí đang bật, em có mặt (R-GV-04); trung bình theo ô.
- Số cả lớp dùng cùng công thức, gồm cả em đã rời lớp có dòng ở các buổi trong phạm vi.
- Giống báo cáo «Lớp học», BTVN và điểm nhận xét **có tính cả học thử** (chốt 30/11).
- «Lời nhắn đã gửi» chỉ có khi em đã được xuất phiếu (R-GV-22). Cờ không chụp nội dung: sửa lời nhắn sau khi xuất thì hiện bản mới.
- Số cũ của `teacher_class_overview` (chuyên cần, điểm TB từng em) giữ nguyên cách tính cũ, có cả học thử. Màn mới dùng `teacher_class_student_stats`.
- Chưa có hàm thứ hạng bài kiểm tra: thuộc phần hồ sơ học sinh.

## Xu hướng ↑↓→ (migration 752)

So điểm nhận xét trung bình của N buổi gần nhất với N buổi ngay trước đó, trong khoảng đang lọc (chỉ tính buổi em có điểm; điểm một buổi là trung bình các ô được tính). Đợt trước chưa đủ N buổi thì lấy số buổi đang có; không có buổi nào thì để trống. Mức chênh làm tròn một chữ số thập phân; từ mức tham số trở lên: `TANG` hoặc `GIAM`; nhỏ hơn: `NGANG`. `teacher_class_student_stats` trả `trend` và `trend_diff` (có dấu).

| Tham số (QT-09, nhóm SLA giáo viên, ghi đè theo cơ sở) | Mặc định |
|---|---|
| `teacher_trend_review_window` (N, số buổi mỗi đợt) | 5 |
| `teacher_trend_review_delta` (mức chênh) | 0,1 |

## Trạng thái lớp và vai

- `CHUA_KHAI_GIANG`: chưa tới ngày khai giảng; `DA_KET_THUC`: lớp Đã đóng; còn lại `DANG_HOC`. Mặc định ẩn lớp đã kết thúc. Lớp Huỷ, Từ chối không hiện.
- Vai: theo khung giờ đang dùng (`GIAO_VIEN`, `TRO_GIANG`). Chỉ có tên ở buổi lẻ: `DAY_THAY` hoặc `TRO_GIANG`.

## Dùng chung

`app.session_student_facts(buổi[])` và `app.session_review_facts(buổi[])` là nơi định nghĩa số liệu, không cấp cho người dùng. Báo cáo của tôi (migration 738) chưa gọi hai hàm này; chuyển ở PR sau.
