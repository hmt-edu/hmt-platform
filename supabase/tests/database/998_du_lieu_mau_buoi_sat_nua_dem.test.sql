-- Migration 998: khung giờ buổi mẫu «đến giờ điểm danh» sát nửa đêm (bài 835 đỏ từ 00:00 tới khoảng 00:05 giờ VN). Dữ liệu giả.
begin;
create extension if not exists pgtap with schema extensions;
select no_plan();

-- Tái hiện lỗi: 00:03 giờ VN, mốc nhắc 10 phút → bắt đầu 23:58 hôm qua. Trước mig 998 khung là cả ngày 00:00–23:59.
select is((select (w.start_time, w.end_time)::text from app.demo_attendance_window(timestamp '2026-12-23 00:03', 10, interval '90 minutes') w),
          '(00:00:00,01:30:00)', 'Sát nửa đêm: khung 00:00 tới 00:00 + độ dài buổi, không phải cả ngày');
select is((select (w.start_time, w.end_time)::text from app.demo_attendance_window(timestamp '2026-12-23 12:00', 10, interval '90 minutes') w),
          '(11:55:00,13:25:00)', 'Giữa ngày: bắt đầu cách đây nửa mốc nhắc, dài một buổi');
select is((select (w.start_time, w.end_time)::text from app.demo_attendance_window(timestamp '2026-12-23 23:50', 10, interval '90 minutes') w),
          '(23:45:00,23:59:00)', 'Sát cuối ngày: cắt ở 23:59 cho khỏi sang ngày khác');
select ok((select w.end_time - w.start_time <= interval '90 minutes' from app.demo_attendance_window(timestamp '2026-12-23 00:01', 0, interval '90 minutes') w),
          'Mốc nhắc 0 phút lúc 00:01: khung không dài quá một buổi');

-- Bị chặn: hàm nội bộ, người dùng không gọi thẳng.
select ok(not has_function_privilege('authenticated', 'app.demo_attendance_window(timestamp, integer, interval)', 'execute'),
          'Chặn: người dùng không gọi thẳng hàm khung giờ mẫu');
select ok(not has_function_privilege('anon', 'app.demo_attendance_window(timestamp, integer, interval)', 'execute'),
          'Chặn: người chưa đăng nhập không gọi được hàm khung giờ mẫu');

select * from finish();
rollback;
