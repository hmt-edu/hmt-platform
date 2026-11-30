-- A-30-23 (migration 752): xu hướng điểm nhận xét = TB N buổi gần nhất so với TB N buổi trước đó, trả mức chênh. Dữ liệu giả.
-- Luật: R-GV-26 (phần xu hướng). Điểm trong mảng xếp MỚI NHẤT TRƯỚC. Phần ghép với dữ liệu lớp được kiểm ở bài 745.
begin;
create extension if not exists pgtap with schema extensions;
select plan(12);

create function pg_temp.t(p_scores numeric[], p_window integer default 5, p_delta numeric default 0.1) returns text language sql as $$
  select coalesce(x.trend, '-') || ' ' || coalesce(x.diff::text, '-') from app.review_trend_of(p_scores, p_window, p_delta) x $$;

select is(pg_temp.t(array[4,4,4,4,4, 3,3,3,3,3]::numeric[]), 'TANG 1.0', 'Xu hướng: 5 buổi gần nhất cao hơn 5 buổi trước thì Tăng');
select is(pg_temp.t(array[3,3,3,3,3, 4,4,4,4,4]::numeric[]), 'GIAM -1.0', 'Xu hướng: thấp hơn thì Giảm, mức chênh có dấu');
select is(pg_temp.t(array[4,4,4,4,4, 4,4,4,4,4]::numeric[]), 'NGANG 0.0', 'Xu hướng: bằng nhau thì Giữ nguyên');
select is(pg_temp.t(array[4,4,4,4,4, 4,4,4,4,4, 1,1,1]::numeric[]), 'NGANG 0.0', 'Xu hướng: buổi cũ hơn hai đợt không tính');
select is(pg_temp.t(array[2,4,4,4,4, 4,4,4,4,4]::numeric[]), 'GIAM -0.4', 'Xu hướng: so trung bình cả đợt, không so riêng buổi cuối');
select is(pg_temp.t(array[4,4,4,4,4, 3,3]::numeric[]), 'TANG 1.0', 'Xu hướng: đợt trước chưa đủ N buổi thì lấy số buổi đang có');
select is(pg_temp.t(array[4,4,4,4,4]::numeric[]), '- -', 'Xu hướng: không có buổi nào ở đợt trước thì không có');
select is(pg_temp.t(array[4.04, 4]::numeric[], 1), 'NGANG 0.0', 'Xu hướng: chênh dưới ngưỡng sau làm tròn thì Giữ nguyên');
select is(pg_temp.t(array[4.06, 4]::numeric[], 1), 'TANG 0.1', 'Xu hướng: mức chênh làm tròn đạt ngưỡng thì Tăng');
select is((select value from app.setting_def where key = 'teacher_trend_review_window'), '5', 'Tham số số buổi mỗi đợt mặc định 5');
select is((select value from app.setting_def where key = 'teacher_trend_review_delta'), '0.1', 'Tham số ngưỡng mặc định 0,1');
select ok(not has_function_privilege('authenticated', 'app.session_review_trend(uuid[], integer, numeric)', 'execute')
          and not has_function_privilege('authenticated', 'app.review_trend_of(numeric[], integer, numeric)', 'execute'),
          'Hàm tính xu hướng là hàm nội bộ, người dùng không gọi được');
select * from finish();
rollback;
