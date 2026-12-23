-- Migration 776: sửa chữ mô tả tham số session_done_requires_review (QT-09) cho đủ điều kiện Done hiện hành (hàm của migration 686).
-- Chữ cũ (migration 103) thiếu: buổi thường cần nội dung buổi, điểm danh giáo viên khớp vận hành, chấm BTVN buổi trước.
-- Luật: R-GIO-06, R-DD-04, Q-198, Q-231, Q-272, R-V2-19, R-V2-20. Chỉ đổi mô tả; không đổi giá trị, ghi đè theo cơ sở, hàm hay quyền.
-- Chạy lại không lỗi.
select set_config('hmt.migration', 'on', false);
update app.setting_def
   set description = 'Luôn cần: buổi đã kết thúc, giáo viên điểm danh xong và khớp với vận hành; buổi thường có nội dung buổi (Q-231, R-GIO-06). Bật: cần thêm chấm BTVN buổi trước (nếu có giao); buổi thường hết ô nhận xét Chưa đánh giá, buổi Kiểm tra đã chấm đủ em có mặt (R-V2-19, R-V2-20). Tắt: không đòi các việc này; giờ vẫn trừ (Q-198).'
 where key = 'session_done_requires_review';
select set_config('hmt.migration', '', false);
