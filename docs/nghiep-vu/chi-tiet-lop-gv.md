# Chi tiết lớp ở cổng Giáo viên: hàm đọc (A-30-15, migration 745)

Nguồn: BA Cổng Giáo viên 29/11 mục 8. Phần này mới có hàm đọc, chưa có giao diện.

## Hàm cho giáo viên

Quyền: Lớp · Xem. Hàm của một lớp còn đòi người gọi được phân công lớp đó (R-GV-08, R-GV-09).

| Hàm `app.*` | Trả về |
|---|---|
| `teacher_my_classes(gồm lớp đã kết thúc, số dòng, bỏ qua)` | danh sách lớp của tôi: môn, khối, cơ sở, lịch, số buổi Hoàn thành/tổng, sĩ số, chuyên cần, vai, trạng thái |
| `teacher_class_student_stats(lớp, từ ngày, đến ngày)` | số cả lớp và từng em đang xếp lớp: chuyên cần, BTVN, Điểm TB nhận xét, xu hướng, lý do cần chú ý |
| `teacher_class_homework(lớp, số dòng, bỏ qua, từ ngày, đến ngày)` | từng buổi giao bài, mới trước; bài Nộp sau chưa cập nhật đếm riêng |
| `teacher_class_review_trend(lớp, số buổi, từ ngày, đến ngày)` | đường điểm 3 nhóm của cả lớp, các buổi gần nhất, cũ trước |
| `teacher_class_overview` | thêm `grade_name`, `branch_name`, `curriculum_ref` vào `class` |
| `teacher_student_profile` | mỗi buổi thêm `exported_at`, `parent_message` |

## Cách tính

- Phạm vi buổi: buổi Chốt lịch hoặc Hoàn thành của lớp, mọi giáo viên, ngày không sau hôm nay, lọc theo khoảng ngày nếu có.
- Chuyên cần (R-GV-26): (Có mặt + Đi muộn) ÷ số dòng đã điểm danh; vắng có phép và không phép chỉ ở mẫu số; không tính học thử, không tính em đã bị loại khỏi danh sách buổi.
- BTVN (R-GV-12): tính ở buổi giao; Không áp dụng không tính; Nộp sau chưa cập nhật chưa tính; điểm TB không gộp Không làm thành 0.
- Điểm nhận xét: ô Đã đánh giá, tiêu chí đang bật, em có mặt (R-GV-04); trung bình theo ô.
- Số cả lớp dùng cùng công thức, gồm cả em đã rời lớp có dòng ở các buổi trong phạm vi.
- Giống báo cáo «Lớp học», BTVN và điểm nhận xét **có tính cả học thử** (chốt 30/11).
- «Lời nhắn đã gửi» chỉ có khi em đã được xuất phiếu (R-GV-22). Cờ không chụp nội dung: sửa lời nhắn sau khi xuất thì hiện bản mới.
- Số cũ của `teacher_class_overview` (chuyên cần, điểm TB từng em) giữ nguyên cách tính cũ, có cả học thử. Màn mới dùng `teacher_class_student_stats`.
- Thứ hạng bài kiểm tra (R-GV-13, anh chốt 30/11) trả ở hàm Hồ sơ học sinh bên dưới.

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

## Hồ sơ học sinh: `app.teacher_student_dashboard(lớp, học sinh, từ ngày, đến ngày)` (D-30-14, migration 756)

Quyền như các hàm của một lớp, và em phải từng thuộc lớp đó (cùng điều kiện `teacher_student_profile`). Chỉ đọc. Phạm vi buổi như mục «Cách tính». Ba số tổng (chuyên cần, BTVN, điểm nhận xét TB của em và cả lớp) vẫn lấy ở `teacher_class_student_stats`. Giao diện chưa gọi hàm này; nối ở PR sau.

| Khoá | Nội dung | Cách tính |
|---|---|---|
| `attendance_counts` | số buổi theo từng trạng thái, kèm số buổi | dòng đã điểm danh, không tính học thử (R-GV-26) |
| `absent_streak` | chuỗi vắng liền nhau tới buổi đã điểm danh gần nhất | cả hai loại vắng; luôn tính trên toàn khoá |
| `review_change` | xu hướng và mức chênh điểm nhận xét của em | cùng hàm `session_review_trend` với tab Học sinh (mục «Xu hướng», migration 752), trong khoảng lọc |
| `sessions` | theo buổi, cũ trước: điểm danh, tỷ lệ đi học của lớp, điểm 3 nhóm của em và lớp, BTVN và điểm TB lớp | R-GV-04, R-GV-12 |
| `criteria` | từng tiêu chí, TB em và lớp | cùng điều kiện lọc ô điểm như điểm nhận xét; tên theo bản chụp ở buổi gần nhất |
| `exams` | tổng hợp, phổ điểm bài gần nhất, từng bài kèm TB lớp, chênh, thứ hạng, nhận xét | chỉ em có mặt và đã chấm; TB lớp, thứ hạng, phổ điểm không tính học thử; đồng điểm đồng hạng |
| `messages` | lời nhắn đã gửi, tên người xuất, cờ xuất thay | R-GV-22; xuất thay = người xuất không phải giáo viên, trợ giảng của buổi hay của khung giờ lớp |

Không trả: ghi chú và lý do liên hệ của Vận hành (R-DD-05, R-GV-13), số điện thoại, phụ huynh, tiền, tên hay điểm của em khác.

Hai điểm **chờ chốt**:

- Các bài khác điểm tối đa thì không tính điểm kiểm tra trung bình (không tự quy đổi). Phổ điểm chỉ có khi bài gần nhất thang 10.
- Học thử không vào TB lớp và thứ hạng bài kiểm tra; còn điểm nhận xét và BTVN có tính học thử (R-GV-26, chốt 30/11). Luật chưa nói về bài kiểm tra.

Hàm nội bộ (không cấp cho người dùng): `student_attendance_counts`, `student_absent_streak`, `student_session_series`, `student_review_change`, `student_criteria_averages`, `session_exam_graded`, `student_exam_rows`, `exam_score_distribution`, `student_exams`, `student_exported_messages`.

## Sửa 14/12/2026 (migration 845, vai ở «Lớp của tôi»)
`app.teacher_my_classes` cột `my_role`: Giáo viên (tên ở khung giờ) > Trợ giảng (khung giờ) > **Dạy thay** (mình dạy buổi và khung giờ lớp có giáo viên KHÁC mình) > Giáo viên (mình dạy buổi, khung giờ không có giáo viên nào) > Trợ giảng (chỉ trợ giảng buổi). Trước đó lớp chưa gán giáo viên khung giờ bị ghi «Dạy thay» nhầm.
## Hàm mới 14/12/2026 (migration 846, ba thẻ số «Lớp của tôi»)
`app.teacher_classes_overview()` → `{classes, active, students, attendance_rate, month_start}`: số lớp chưa kết thúc của người gọi, số lớp đang học, số học sinh khác nhau, chuyên cần **tháng này** (buổi của tôi từ ngày 1 đến hôm nay, cùng công thức báo cáo R-GV-26; chưa có buổi điểm danh thì null). Quyền: Lớp · Xem; chỉ lớp của chính người gọi (R-GV-08). Giao diện vẽ vòng % từ `attendance_rate`.

## Sĩ số không tính em Bảo lưu (Q-205, mig 1123, 1124)
- `app.list_classes`: `enrolled` chỉ đếm ghi danh Đã xếp lớp, Đang học có dòng xếp lớp đang mở; `on_hold` = số em Bảo lưu. Sắp theo Sĩ số đếm cùng phép.
- `app.teacher_my_classes`: `student_count` cùng phép với `enrolled`; `on_hold_count` = số em Bảo lưu. `app.teacher_classes_overview.students` cùng phép.
- Giao diện hiện «6, bảo lưu 1» (`classSizeText`); không có em bảo lưu thì chỉ «6».
- Giữ nguyên: `app.class_seats_left`, `app.assert_class_fits`, `app.room_capacity_note` vẫn giữ chỗ cho em Bảo lưu.
