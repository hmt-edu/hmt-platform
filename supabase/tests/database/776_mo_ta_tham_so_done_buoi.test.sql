-- Migration 776: mô tả tham số session_done_requires_review nêu đủ điều kiện Done (R-GIO-06, R-DD-04, Q-198, Q-231).
begin;
create extension if not exists pgtap with schema extensions;
select plan(4);

select ok(description like '%buổi thường có nội dung buổi%', 'Mô tả nêu buổi thường cần nội dung buổi (Q-231)')
  from app.setting_def where key = 'session_done_requires_review';
select ok(description like '%điểm danh xong và khớp với vận hành%', 'Mô tả nêu điểm danh khớp với vận hành (R-DD-04)')
  from app.setting_def where key = 'session_done_requires_review';
select ok(description like 'Luôn cần:%Bật: cần thêm chấm BTVN buổi trước%Tắt: không đòi các việc này%',
          'Mô tả tách phần luôn cần, phần thêm khi Bật và khi Tắt (Q-198, Q-272)')
  from app.setting_def where key = 'session_done_requires_review';
select is(value, 'false', 'Giá trị chung giữ Tắt (migration 110); migration 776 chỉ đổi chữ')
  from app.setting_def where key = 'session_done_requires_review';

select * from finish();
rollback;
