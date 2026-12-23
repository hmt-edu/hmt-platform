-- Migration 972 (Q-135): Việc của tôi báo CSKH «Sắp hết bảo lưu» (còn ≤ hold_return_notice_days ngày tới ngày học lại) và
-- «Bảo lưu tới hạn, cần xác nhận» (bản nạp dữ liệu cũ đã qua ngày hết hạn). Dữ liệu giả; phần dựng chép từ bài 968.
begin;
create extension if not exists pgtap with schema extensions;
select no_plan();

create function pg_temp.err(p_sql text) returns text language plpgsql as $$
declare v_hint text; v_state text;
begin
  execute p_sql;
  return null;
exception when others then
  get stacked diagnostics v_hint = pg_exception_hint, v_state = returned_sqlstate;
  return case when v_hint like 'HMT\_%' then v_hint else v_state end;
end $$;
create function pg_temp.claims(p_user uuid, p_aal text) returns void language plpgsql security definer as $$
declare v_result jsonb;
begin
  v_result := app.custom_access_token_hook(jsonb_build_object('user_id', p_user,
                'claims', jsonb_build_object('sub', p_user, 'role', 'authenticated', 'aal', p_aal)));
  perform set_config('request.jwt.claims', (v_result -> 'claims')::text, true);
end $$;
create function pg_temp.sudo(p_sql text) returns void language plpgsql security definer as $$
begin execute p_sql; end $$;
grant execute on all functions in schema pg_temp to public;

create temp table u (key text primary key, id uuid not null default gen_random_uuid());
insert into u (key) values ('admin'), ('bm1'), ('bm5'), ('cskh1'), ('sales1'), ('gv1'), ('gv2'), ('gv5');  -- gv5: giáo viên CS5 (808: tránh trùng giờ giáo viên)
grant select on u to authenticated;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@d972.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@d972.hoamatoan.invalid', (select id from app.branch where code = v.cs), false
  from u join (values ('admin', 'CS1'), ('bm1', 'CS1'), ('bm5', 'CS5'), ('cskh1', 'CS1'), ('sales1', 'CS1'), ('gv1', 'CS1'), ('gv2', 'CS1'), ('gv5', 'CS5')) as v (key, cs) on v.key = u.key;
insert into app.user_role (user_id, role_code)
select u.id, v.role from u join (values ('admin', 'ADMIN'), ('bm1', 'BRANCH_MANAGER'), ('bm5', 'BRANCH_MANAGER'), ('cskh1', 'CSKH'),
  ('sales1', 'SALES'), ('gv1', 'TEACHER'), ('gv2', 'TEACHER'), ('gv5', 'TEACHER')) as v (key, role) on v.key = u.key;
update app.user_role set is_active = false where role_code = 'ADMIN' and is_active and user_id not in (select id from u);
select pg_temp.sudo($$insert into app.feature_flag (module_code, branch_id, enabled) select m, id, true from app.branch, (values ('VAN_HANH_LOP'), ('CHUYEN_LOP')) v (m) where code in ('CS1', 'CS5')
  on conflict (module_code, branch_id) do update set enabled = true$$);
create function pg_temp.uid(p_key text) returns uuid language sql stable as $$ select id from u where key = p_key $$;
create function pg_temp.cs(p_code text) returns uuid language sql stable security definer as $$ select id from app.branch where code = p_code $$;
create function pg_temp.mon() returns date language sql stable as $$ select (date_trunc('week', (now() at time zone 'Asia/Ho_Chi_Minh')::date) + interval '14 days')::date $$;
create temp table cl (key text primary key, id uuid);
grant all on cl to public;
create function pg_temp.c(p_key text) returns uuid language sql stable as $$ select id from cl where key = p_key $$;
-- Lớp: p_wd thứ trong tuần (1 = Hai), p_first ngày buổi đầu, p_rep lặp mỗi N tuần, sĩ số tối đa.
create function pg_temp.mkclass(p_key text, p_branch text, p_wd integer, p_first date, p_rep integer, p_max integer, p_subject text default 'TOAN', p_teacher text default 'gv1') returns void language plpgsql as $$
declare v jsonb;
begin
  v := app.create_class(jsonb_build_object('branch_id', pg_temp.cs(p_branch), 'year_code', '2627', 'subject_code', p_subject, 'grade_code', 'K08',
    'class_type_code', 'CB', 'level_code', 'A', 'max_students', p_max, 'start_date', pg_temp.mon(), 'total_sessions', 4,
    'slots', jsonb_build_array(jsonb_build_object('weekday', p_wd, 'start_time', '18:00', 'end_time', '19:30', 'repeat_weeks', p_rep,
                                                  'first_date', p_first, 'teacher_id', pg_temp.uid(p_teacher)))));
  insert into cl values (p_key, (v ->> 'id')::uuid);
end $$;
create function pg_temp.approve(p_key text) returns void language plpgsql as $$
begin
  perform app.transition_class(pg_temp.c(p_key), 'DA_TRINH');
  perform app.transition_class(pg_temp.c(p_key), 'DA_XAC_NHAN');
  perform app.transition_class(pg_temp.c(p_key), 'DA_DUYET');
end $$;
grant execute on all functions in schema pg_temp to public;

-- Hồ sơ giả: một phụ huynh, năm học sinh.
select pg_temp.sudo($$insert into app.parent (code, full_name, phone, branch_id) values ('PHD972', 'Phụ huynh giả D972', '0900210001', pg_temp.cs('CS1'))$$);
select pg_temp.sudo($$insert into app.student (code, parent_id, full_name, birth_year, branch_id)
  select 'HSD972' || n, (select id from app.parent where code = 'PHD972'), 'Em giả D972 ' || n, 2012, pg_temp.cs('CS1') from generate_series(1, 5) n$$);
create function pg_temp.st(p_n integer) returns uuid language sql stable security definer as $$ select id from app.student where code = 'HSD972' || p_n $$;
create temp table en (key text primary key, id uuid);
grant all on en to public;
create function pg_temp.e(p_key text) returns uuid language sql stable as $$ select id from en where key = p_key $$;
-- Ghi danh giả (không qua đơn): p_key, học sinh số n.
create function pg_temp.mke(p_key text, p_n integer) returns void language plpgsql security definer as $$
declare v_id uuid;
begin
  insert into app.enrollment (code, student_id, parent_id, branch_id, subject_code)
  values ('GDT' || p_key, pg_temp.st(p_n), (select parent_id from app.student where id = pg_temp.st(p_n)), pg_temp.cs('CS1'), 'TOAN')
  returning id into v_id;
  insert into en values (p_key, v_id);
end $$;
grant execute on all functions in schema pg_temp to public;

-- Từ đây chạy với vai trò đăng nhập thật (RLS và quyền gọi hàm có hiệu lực).
set local role authenticated;
-- Hai gói giả: Toán khối 8 và Lý khối 8 (seed chỉ có gói khối 9).
select pg_temp.sudo($$insert into app.sales_package (code, name, package_type_code, subject_code, grade_from_code, grade_to_code)
  values ('LC-TOAN-K08', 'Toán lớp 8 giả', 'LC', 'TOAN', 'K08', null), ('LC-LY-K08', 'Lý lớp 8 giả', 'LC', 'LY', 'K08', null)$$);
select pg_temp.sudo($$create function pg_temp.withhours(p_class uuid) returns text[] language sql security definer as 'select app.class_students_with_hours(p_class)'$$);
select pg_temp.sudo($$grant execute on function pg_temp.withhours(uuid) to public$$);
-- ---------- Lớp mẫu ----------
select pg_temp.claims(pg_temp.uid('bm1'), 'aal1');
select pg_temp.mkclass('a', 'CS1', 1, pg_temp.mon(), 1, 2);          -- thứ Hai, hàng tuần, tối đa 2
select pg_temp.mkclass('b', 'CS1', 1, pg_temp.mon(), 1, 0, 'TOAN', 'gv2');  -- cùng giờ với A: trùng (808: giáo viên khác để tránh trùng giờ giáo viên)
select pg_temp.mkclass('c', 'CS1', 2, pg_temp.mon() + 1, 1, 0);      -- thứ Ba
select pg_temp.mkclass('d', 'CS1', 3, pg_temp.mon() + 2, 2, 0, 'DAI');  -- luân phiên: thứ Tư, 2 tuần, bắt đầu tuần 1
select pg_temp.mkclass('e', 'CS1', 3, pg_temp.mon() + 9, 2, 0, 'HINH'); -- luân phiên: thứ Tư, 2 tuần, bắt đầu tuần 2
select pg_temp.mkclass('n', 'CS1', 4, pg_temp.mon() + 3, 1, 0);      -- lớp Nháp (chưa duyệt)
select pg_temp.approve('a');
select pg_temp.approve('b');
select pg_temp.approve('c');
select pg_temp.approve('d');
select pg_temp.approve('e');
select pg_temp.claims(pg_temp.uid('bm5'), 'aal1');
select pg_temp.mkclass('x5', 'CS5', 1, pg_temp.mon(), 1, 0, 'TOAN', 'gv5');  -- (808: tránh trùng giờ giáo viên)
select pg_temp.approve('x5');

select pg_temp.claims(pg_temp.uid('bm1'), 'aal1');
select pg_temp.sudo($$create function pg_temp.today() returns date language sql stable as 'select (now() at time zone ''Asia/Ho_Chi_Minh'')::date'$$);
-- Bảo lưu giả: em n, xếp lớp a (CSKH cskh1), bảo lưu Đang bảo lưu tới p_end; p_legacy là bản nạp cũ.
select pg_temp.sudo($$create function pg_temp.mkhold(p_key text, p_n integer, p_end date, p_legacy boolean) returns void language plpgsql security definer as '
begin
  perform pg_temp.mke(p_key, p_n);
  insert into app.enrollment_class (enrollment_id, class_id, branch_id, start_date)
    values (pg_temp.e(p_key), pg_temp.c(''a''), pg_temp.cs(''CS1''), pg_temp.today() - 30);
  update app.enrollment set status_code = ''BAO_LUU'' where id = pg_temp.e(p_key);
  insert into app.enrollment_hold (enrollment_id, student_id, branch_id, kind_code, months, start_date, end_date,
    return_status_code, reason_code, note, status_code, approved_at, is_legacy_import)
  select id, student_id, branch_id, ''MOI'', 1, pg_temp.today() - 20, p_end, ''DANG_HOC'', ''KHAC'', null, ''DANG_BAO_LUU'', now(), p_legacy
    from app.enrollment where id = pg_temp.e(p_key);
end'$$);
select pg_temp.sudo($$update app.class set cskh_id = pg_temp.uid('cskh1') where id = pg_temp.c('a')$$);
select pg_temp.sudo($$grant execute on all functions in schema pg_temp to public$$);
select pg_temp.sudo($$select pg_temp.mkhold('s2', 1, pg_temp.today() + 2, false)$$);   -- còn 2 ngày: báo
select pg_temp.sudo($$select pg_temp.mkhold('s5', 2, pg_temp.today() + 5, false)$$);   -- còn 5 ngày: chưa báo (mặc định 3)
select pg_temp.sudo($$select pg_temp.mkhold('L1', 3, pg_temp.today() - 1, true)$$);    -- bản nạp cũ quá hạn: báo cần xác nhận
select pg_temp.sudo($$select pg_temp.mkhold('L9', 4, pg_temp.today() + 9, true)$$);    -- bản nạp cũ chưa hạn: chưa báo
create function pg_temp.items(p_filters jsonb) returns setof jsonb language sql as $$
  select i from jsonb_array_elements(app.list_my_work(p_filters, 100, 0) -> 'cards') c, jsonb_array_elements(c -> 'items') i
   where i ->> 'signal' = 'HOLD_DUE' $$;
grant execute on all functions in schema pg_temp to public;

select pg_temp.claims(pg_temp.uid('cskh1'), 'aal1');
select ok(exists (select from pg_temp.items('{}') i where (i ->> 'entity_id')::uuid = pg_temp.e('s2') and i ->> 'title' like 'Sắp hết bảo lưu%' and i ->> 'urgency' = 'SOON'),
  '972: CSKH của lớp thấy «Sắp hết bảo lưu» khi còn 2 ngày (mặc định báo trước 3 ngày)');
select ok(not exists (select from pg_temp.items('{}') i where (i ->> 'entity_id')::uuid = pg_temp.e('s5')), '972: còn 5 ngày thì chưa báo');
select ok(exists (select from pg_temp.items('{}') i where (i ->> 'entity_id')::uuid = pg_temp.e('L1') and i ->> 'title' like 'Bảo lưu tới hạn, cần xác nhận%' and i ->> 'urgency' = 'NOW'),
  '972: bản nạp cũ quá hạn hiện «Bảo lưu tới hạn, cần xác nhận», gấp');
select ok(not exists (select from pg_temp.items('{}') i where (i ->> 'entity_id')::uuid = pg_temp.e('L9')), '972: bản nạp cũ chưa tới hạn thì chưa báo');
select is((select i ->> 'action' from pg_temp.items('{}') i where (i ->> 'entity_id')::uuid = pg_temp.e('s2')), 'OPEN_ENROLLMENT', '972: việc mở trang ghi danh');

-- Tham số ghi đè theo cơ sở: CS1 báo trước 7 ngày thì em còn 5 ngày cũng hiện.
select pg_temp.sudo($$insert into app.setting_branch (setting_key, branch_id, value) values ('hold_return_notice_days', pg_temp.cs('CS1'), '7')
  on conflict (setting_key, branch_id) do update set value = '7'$$);
select ok(exists (select from pg_temp.items('{}') i where (i ->> 'entity_id')::uuid = pg_temp.e('s5')), '972: cơ sở đặt báo trước 7 ngày thì còn 5 ngày cũng báo');

-- Ra khỏi Đang bảo lưu (kết thúc) thì việc tự mất.
select pg_temp.sudo($$update app.enrollment_hold set status_code = 'KET_THUC', end_kind = 'QUAY_LAI_SOM', ended_at = now() where enrollment_id = pg_temp.e('s2')$$);
select ok(not exists (select from pg_temp.items('{}') i where (i ->> 'entity_id')::uuid = pg_temp.e('s2')), '972: bảo lưu đã kết thúc thì không còn việc');

-- Chặn: người không phải CSKH của lớp, ở chế độ «của tôi», không thấy; người cơ sở khác ở chế độ cả đội cũng không thấy.
select pg_temp.claims(pg_temp.uid('sales1'), 'aal1');
select ok(not exists (select from pg_temp.items('{}') i where (i ->> 'entity_id')::uuid = pg_temp.e('L1')), '972 chặn: người không phụ trách lớp không thấy ở «việc của tôi»');
select pg_temp.claims(pg_temp.uid('bm5'), 'aal1');
select ok(not exists (select from pg_temp.items('{"mine": false}') i where (i ->> 'entity_id')::uuid = pg_temp.e('L1')), '972 chặn: Trưởng cơ sở khác không thấy việc của CS1');
select pg_temp.claims(pg_temp.uid('bm1'), 'aal1');
select ok(exists (select from pg_temp.items('{"mine": false}') i where (i ->> 'entity_id')::uuid = pg_temp.e('L1')), '972: Trưởng cơ sở CS1 xem cả đội thấy việc');
select is(pg_temp.err($$select app.work_holds_due(true, null)$$), '42501', '972 chặn: không gọi thẳng hàm con');

select * from finish();
rollback;
