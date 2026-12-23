-- ĐO TỐC ĐỘ app.report_business trên staging (Ra soát 04:55, Chat 04:58 23/12: rpc Chi tiết cơ sở 1–6,5 giây, có lượt hết giờ 57014).
-- Chạy bởi .github/workflows/kiem-staging.yml (ô «buoc» = do-bao-cao-kd). Mọi câu trong MỘT giao dịch kết thúc bằng ROLLBACK:
-- người dùng giả (miền .invalid) và bảng tạm không để lại gì. Không sửa dữ liệu nghiệp vụ.
-- Log Actions của repo công khai: CHỈ in mã cơ sở, kỳ, phần, số mili giây và kế hoạch chạy (tên bảng, chỉ mục, số dòng ước/thật).
-- Không in kết quả của hàm (không số tiền, không tên, không SĐT). Kế hoạch chạy có thể chứa hằng số ngày và uuid cơ sở: không phải dữ liệu cá nhân.
\pset pager off
\pset footer off

-- auto_explain in kế hoạch của từng câu lồng trong hàm (plpgsql) ra NOTICE cho psql. Không nạp được thì vẫn đo thời gian.
\set ON_ERROR_STOP off
load 'auto_explain';
\set ON_ERROR_STOP on

begin;
-- Mỗi khối DO đo là MỘT câu lệnh (88 lần gọi): giới hạn cả khối 15 phút; job workflow 20 phút.
set local statement_timeout = '900s';

create function pg_temp.claims(p_user uuid) returns void language plpgsql security definer as $$
declare v_result jsonb;
begin
  v_result := app.custom_access_token_hook(jsonb_build_object('user_id', p_user,
                'claims', jsonb_build_object('sub', p_user, 'role', 'authenticated', 'aal', 'aal2')));
  perform set_config('request.jwt.claims', (v_result -> 'claims')::text, true);
end $$;

-- Người dùng giả vai Admin (phạm vi Toàn hệ thống), như tài khoản xem báo cáo thật.
create temp table u (id uuid primary key default gen_random_uuid());
insert into u default values;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', 'do-bckd@kiem-staging.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả đo báo cáo', 'do-bckd@kiem-staging.invalid', (select id from app.branch where code = 'CS1'), false from u;
insert into app.user_role (user_id, role_code) select id, 'ADMIN' from u;
select pg_temp.claims((select id from u));

-- Kỳ như màn gửi: tháng 12 (đang chạy, tới hôm nay theo giờ VN), tháng 11; cả năm chỉ đo ở Tổng quan (T1).
create temp table k (ky text, d0 date, d1 date);
insert into k values
  ('T12', date '2026-12-01', (now() at time zone 'Asia/Ho_Chi_Minh')::date),
  ('T11', date '2026-11-01', date '2026-11-30'),
  ('NAM', date '2026-01-01', (now() at time zone 'Asia/Ho_Chi_Minh')::date);
create temp table kq (lan int, tang text, co_so text, ky text, phan text, ms numeric);
grant select, insert on k, kq to authenticated;
grant select on u to authenticated;

\echo === 1. Thời gian mỗi lần gọi (ms). Lần 1 = bộ nhớ đệm nguội, lần 2 = ấm. Chỉ in thời gian, bỏ kết quả hàm.
set local role authenticated;
do $$
declare
  r record;
  t0 timestamptz;
  v jsonb;
begin
  for lan in 1..2 loop
    for r in
      select 'T2' as tang, b.code, b.id as bid, k.ky, k.d0, k.d1, s.phan
        from app.branch b cross join k cross join unnest(array['KET_QUA', 'TUYEN_SINH', 'TAI_TUC', 'LOP']) as s (phan)
       where b.code in ('CS1', 'CS2', 'CS4', 'CS5') and k.ky <> 'NAM'
      union all
      select 'T1', 'TOAN', null, k.ky, k.d0, k.d1, s.phan
        from k cross join unnest(array['KET_QUA', 'TUYEN_SINH', 'TAI_TUC', 'LOP']) as s (phan)
       order by 1, 2, 4, 7
    loop
      t0 := clock_timestamp();
      v := app.report_business(r.tang, r.phan, r.d0, r.d1, r.bid, 'prev', false);
      insert into kq values (lan, r.tang, r.code, r.ky, r.phan,
                             round(extract(epoch from clock_timestamp() - t0)::numeric * 1000, 1));
    end loop;
  end loop;
end $$;
reset role;

select tang, co_so, ky, phan,
       max(ms) filter (where lan = 1) as ms_lan1,
       max(ms) filter (where lan = 2) as ms_lan2
  from kq group by 1, 2, 3, 4 order by ms_lan2 desc nulls last, 1, 2, 3, 4;

\echo === 2. Tổng theo phần (ms, lần 2), để biết phần nào nặng nhất
select tang, phan, count(*) as so_lan, round(avg(ms), 1) as tb_ms, max(ms) as max_ms
  from kq where lan = 2 group by 1, 2 order by max_ms desc;

\echo === 3. Kế hoạch chạy các câu trên 200 ms trong phần chậm nhất của Chi tiết cơ sở (auto_explain, analyze, không in dòng dữ liệu)
-- Chỉ chạy lại MỘT lần: cơ sở + kỳ + phần chậm nhất ở lần 2.
create temp table cham as
select k2.co_so, k2.ky, k2.phan from kq k2 where k2.lan = 2 and k2.tang = 'T2' order by k2.ms desc limit 1;
grant select on cham to authenticated;
\set ON_ERROR_STOP off
set local auto_explain.log_min_duration = 200;
set local auto_explain.log_analyze = on;
set local auto_explain.log_buffers = on;
set local auto_explain.log_timing = on;
set local auto_explain.log_nested_statements = on;
set local auto_explain.log_level = 'notice';
\set ON_ERROR_STOP on
select co_so, ky, phan from cham;
set local role authenticated;
do $$
declare
  r record;
  v jsonb;
begin
  select b.id as bid, k.d0, k.d1, c.phan into r
    from cham c join app.branch b on b.code = c.co_so join k on k.ky = c.ky;
  v := app.report_business('T2', r.phan, r.d0, r.d1, r.bid, 'prev', false);
end $$;
reset role;

\echo === 4. Bốn danh sách (Chat 06:55: Ghi danh CS9 24 dòng mất 5–6 giây). Trang đầu 50 dòng, sắp mặc định; ms lần 1 nguội, lần 2 ấm.
-- auto_explain (bật ở phần 3, ngưỡng 200 ms) in kế hoạch các câu lồng chậm của từng hàm. Không in kết quả hàm.
create temp table kq2 (lan int, ham text, co_so text, ms numeric);
grant select, insert on kq2 to authenticated;
set local role authenticated;
do $$
declare
  r record;
  t0 timestamptz;
  v jsonb;
  f jsonb;
begin
  for lan in 1..2 loop
    for r in
      select h.ham, b.code, b.id as bid
        from unnest(array['enrollment_list', 'list_classes', 'list_students', 'list_opportunities']) as h (ham)
        cross join (select code, id from app.branch where code in ('CS1', 'CS2', 'CS4', 'CS5', 'CS9')
                    union all select 'TOAN', null) b
       order by 1, 2
    loop
      f := case when r.bid is null then '{}'::jsonb else jsonb_build_object('branch_id', r.bid) end;
      t0 := clock_timestamp();
      case r.ham
        when 'enrollment_list' then v := app.enrollment_list(f, 'code_desc', 50, 0);
        when 'list_classes' then v := app.list_classes(f, 'code_asc', 50, 0);
        when 'list_students' then v := app.list_students(f, 'code_asc', 50, 0);
        else v := app.list_opportunities(f, 'created_desc', 50, 0);
      end case;
      insert into kq2 values (lan, r.ham, r.code, round(extract(epoch from clock_timestamp() - t0)::numeric * 1000, 1));
    end loop;
  end loop;
end $$;
reset role;
select ham, co_so,
       max(ms) filter (where lan = 1) as ms_lan1,
       max(ms) filter (where lan = 2) as ms_lan2
  from kq2 group by 1, 2 order by ms_lan2 desc nulls last, 1, 2;

\echo === 5. enrollment_list trước và sau ANALYZE (Code E 07:08): Admin và CSKH CS9, trang 25 và 50, sắp mã giảm và giờ còn tăng. ms tốt nhất của 3 lần.
-- ANALYZE chạy trong cùng giao dịch nên bị ROLLBACK cùng mọi thứ khác (thống kê không đổi sau bước đo).
create temp table u2 (id uuid primary key default gen_random_uuid());
insert into u2 default values;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', 'do-gd-cs9@kiem-staging.invalid' from u2;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u2.id, 'Giả đo ghi danh', 'do-gd-cs9@kiem-staging.invalid', (select id from app.branch where code = 'CS9'), false from u2;
insert into app.user_role (user_id, role_code) select id, 'CSKH' from u2;
create temp table kq3 (dot text, vai text, trang int, sap text, ms numeric);
grant select on u2 to authenticated;
grant select, insert on kq3 to authenticated;
create function pg_temp.do_gd(p_dot text) returns void language plpgsql as $$
declare
  t0 timestamptz;
  v jsonb;
  r record;
begin
  for r in
    select x.vai, x.uid, t.trang, s.sap, l.lan
      from (select 'ADMIN' as vai, (select id from u) as uid union all select 'CSKH_CS9', (select id from u2)) x
      cross join unnest(array[25, 50]) as t (trang)
      cross join unnest(array['code_desc', 'remaining_asc']) as s (sap)
      cross join generate_series(1, 3) as l (lan)
     order by 1, 3, 4, 5
  loop
    perform pg_temp.claims(r.uid);
    set local role authenticated;
    t0 := clock_timestamp();
    v := app.enrollment_list('{}'::jsonb, r.sap, r.trang, 0);
    insert into kq3 values (p_dot, r.vai, r.trang, r.sap, round(extract(epoch from clock_timestamp() - t0)::numeric * 1000, 1));
    reset role;
  end loop;
end $$;
select pg_temp.do_gd('truoc');
analyze app.enrollment, app.enrollment_class, app.hour_ledger, app.class_session;
select pg_temp.do_gd('sau');
select vai, trang, sap,
       min(ms) filter (where dot = 'truoc') as ms_truoc,
       min(ms) filter (where dot = 'sau') as ms_sau
  from kq3 group by 1, 2, 3 order by 1, 2, 3;

rollback;
