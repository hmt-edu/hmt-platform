-- Mig 930: Bảng lớp cùng tập với «Lớp đang chạy»; thác nước học sinh không tính ghi danh nạp là «vào» trong kỳ. Dữ liệu giả.
-- Cơ sở giả CS9301 (X). Dựng thẳng bằng quyền chủ, tắt trigger lúc dựng (như bài 918).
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

create temp table k (key text primary key, id uuid not null default gen_random_uuid());
insert into k (key) values ('X'), ('p'), ('LA'), ('LB'), ('LC'), ('s1'), ('s2'), ('s3'), ('s4'), ('s5'), ('s6'),
  ('e1'), ('e2'), ('e3'), ('e4'), ('e5a'), ('e5b'), ('e6'), ('bm');
create function pg_temp.id(p_key text) returns uuid language sql stable as $$ select id from pg_temp.k where key = p_key $$;
create function pg_temp.t() returns date language sql stable as $$ select (now() at time zone 'Asia/Ho_Chi_Minh')::date $$;

set local session_replication_role = replica;
insert into app.branch (id, code, name, sort_order, is_office) values (pg_temp.id('X'), 'CS9301', 'Cơ sở X930', 93, false);
insert into app.parent (id, code, full_name, phone, branch_id) values (pg_temp.id('p'), 'PH930', 'Phụ huynh giả', '0900000930', pg_temp.id('X'));
-- LA: có em đang học. LB: em duy nhất đã rời trước hôm nay. LC: chưa có em nào. Cả ba Đã duyệt.
insert into app.class (id, code, branch_id, year_code, subject_code, grade_code, class_type_code, level_code, status_code,
                       max_students, start_date, total_sessions, is_demo)
values
  (pg_temp.id('LA'), 'L930-A', pg_temp.id('X'), '2627', 'TOAN', 'K06', 'CB', 'S', 'DA_DUYET', 10, pg_temp.t() - 200, 40, false),
  (pg_temp.id('LB'), 'L930-B', pg_temp.id('X'), '2627', 'TOAN', 'K06', 'CB', 'S', 'DA_DUYET', 10, pg_temp.t() - 200, 40, false),
  (pg_temp.id('LC'), 'L930-C', pg_temp.id('X'), '2627', 'TOAN', 'K06', 'CB', 'S', 'DA_DUYET', 10, pg_temp.t() - 200, 40, false);
insert into app.student (id, code, parent_id, full_name, birth_year, branch_id)
select id, 'HS930' || substr(key, 2), pg_temp.id('p'), 'Em ' || key, 2014, pg_temp.id('X') from k where key ~ '^s[0-9]$';
-- s6 (ca Tester 05:34): ghi danh NẠP đã có trên máy từ 60 ngày trước, bảo lưu qua ngày đầu kỳ, đi học lại trong kỳ.
-- e1 học LA từ lâu. e2 mới thật vào LA hôm qua. e3 NẠP (legacy_ref), ngày vào lớp lúc nạp rơi trong kỳ. e4 học LB, rời trước kỳ.
-- s5: e5a nạp và e5b mới thật, cả hai vào trong kỳ (có ghi danh mới thật thì vẫn tính vào).
insert into app.enrollment (id, code, student_id, parent_id, branch_id, status_code, delivery_mode_code, is_demo, legacy_ref)
values
  (pg_temp.id('e1'), 'GD930-1', pg_temp.id('s1'), pg_temp.id('p'), pg_temp.id('X'), 'DANG_HOC', 'OFF', false, null),
  (pg_temp.id('e2'), 'GD930-2', pg_temp.id('s2'), pg_temp.id('p'), pg_temp.id('X'), 'DANG_HOC', 'OFF', false, null),
  (pg_temp.id('e3'), 'GD930-3', pg_temp.id('s3'), pg_temp.id('p'), pg_temp.id('X'), 'DANG_HOC', 'OFF', false, 'GD930-CU-3'),
  (pg_temp.id('e4'), 'GD930-4', pg_temp.id('s4'), pg_temp.id('p'), pg_temp.id('X'), 'DUNG', 'OFF', false, null),
  (pg_temp.id('e5a'), 'GD930-5A', pg_temp.id('s5'), pg_temp.id('p'), pg_temp.id('X'), 'DANG_HOC', 'OFF', false, 'GD930-CU-5'),
  (pg_temp.id('e5b'), 'GD930-5B', pg_temp.id('s5'), pg_temp.id('p'), pg_temp.id('X'), 'DANG_HOC', 'OFF', false, null),
  (pg_temp.id('e6'), 'GD930-6', pg_temp.id('s6'), pg_temp.id('p'), pg_temp.id('X'), 'DANG_HOC', 'OFF', false, 'GD930-CU-6');
update app.enrollment set created_at = now() - interval '60 days' where id = pg_temp.id('e6');
insert into app.enrollment_class (enrollment_id, class_id, branch_id, start_date, end_date, end_reason)
values
  (pg_temp.id('e1'), pg_temp.id('LA'), pg_temp.id('X'), pg_temp.t() - 120, null, null),
  (pg_temp.id('e2'), pg_temp.id('LA'), pg_temp.id('X'), pg_temp.t() - 1, null, null),
  (pg_temp.id('e3'), pg_temp.id('LA'), pg_temp.id('X'), pg_temp.t() - 5, null, null),
  (pg_temp.id('e4'), pg_temp.id('LB'), pg_temp.id('X'), pg_temp.t() - 120, pg_temp.t() - 60, 'DUNG'),
  (pg_temp.id('e5a'), pg_temp.id('LA'), pg_temp.id('X'), pg_temp.t() - 5, null, null),
  (pg_temp.id('e5b'), pg_temp.id('LA'), pg_temp.id('X'), pg_temp.t() - 2, null, null),
  (pg_temp.id('e6'), pg_temp.id('LA'), pg_temp.id('X'), pg_temp.t() - 120, null, null);
-- Bảo lưu của s6: từ trước kỳ đến giữa kỳ (đã kết thúc), nên ngày đầu kỳ em không đang học.
insert into app.enrollment_hold (enrollment_id, student_id, branch_id, kind_code, months, reason_code, start_date, end_date, status_code, end_kind)
values (pg_temp.id('e6'), pg_temp.id('s6'), pg_temp.id('X'), 'MOI', 1, 'KHAC', pg_temp.t() - 30, pg_temp.t() - 10, 'KET_THUC', 'HET_HAN');
set local session_replication_role = origin;

-- ================= Luật (6): thác nước =================
create temp table fl as select * from app.bckd_e_flow(array[pg_temp.id('X')], pg_temp.t() - 20, pg_temp.t());
select is((select in_kind from fl where student_id = pg_temp.id('s2')), 'MOI', 'Đúng: ghi danh mới thật vào trong kỳ vẫn tính «vào» (MOI)');
select is((select in_kind from fl where student_id = pg_temp.id('s3')), null, 'Mig 930: em chỉ có ghi danh nạp không tính «vào» trong kỳ');
select ok((select at_start from fl where student_id = pg_temp.id('s3')), 'Mig 930: em chỉ có ghi danh nạp tính là đã học từ đầu kỳ (thác nước cân)');
select is((select in_kind from fl where student_id = pg_temp.id('s5')), 'MOI', 'Mig 930 chặn: em có cả ghi danh nạp và ghi danh mới thật vẫn tính «vào»');
select is((select in_kind from fl where student_id = pg_temp.id('s6')), 'BAO_LUU_VE',
          'Mig 930 chặn (ca Tester): ghi danh nạp có trên máy từ trước kỳ, bảo lưu về trong kỳ vẫn tính «vào: Bảo lưu về»');
select ok(not (select at_start from fl where student_id = pg_temp.id('s6')), 'Mig 930 chặn (ca Tester): em đó không tính đầu kỳ (đang bảo lưu ngày đầu kỳ)');
select is((select count(*) filter (where at_start) + count(in_kind) - count(out_kind) from fl), (select count(*) filter (where at_end) from fl),
          'Thác nước cân: đầu kỳ + vào − rời = cuối kỳ');

-- ================= Luật (5): bảng lớp cùng tập «Lớp đang chạy» =================
create function pg_temp.claims(p_user uuid) returns void language plpgsql security definer as $$
declare v_result jsonb;
begin
  v_result := app.custom_access_token_hook(jsonb_build_object('user_id', p_user,
                'claims', jsonb_build_object('sub', p_user, 'role', 'authenticated', 'aal', 'aal1')));
  perform set_config('request.jwt.claims', (v_result -> 'claims')::text, true);
end $$;
insert into auth.users (id, aud, role, email) values (pg_temp.id('bm'), 'authenticated', 'authenticated', 'bm@d930.hoamatoan.invalid');
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
values (pg_temp.id('bm'), 'Giả bm', 'bm@d930.hoamatoan.invalid', pg_temp.id('X'), false);
insert into app.user_role (user_id, role_code) values (pg_temp.id('bm'), 'BRANCH_MANAGER');
create temp table ct (j jsonb);
create temp table hd (j jsonb);
grant all on ct, hd to authenticated;
grant select on k to authenticated;
grant execute on all functions in schema pg_temp to public;
set local role authenticated;
select pg_temp.claims(pg_temp.id('bm'));
insert into ct select app.report_class_table(pg_temp.id('X'));
reset role;
insert into hd select app.bckd_t2_head(array[pg_temp.id('X')]);
select is((select (j ->> 'total')::int from ct), 1, 'Mig 930: bảng lớp chỉ có lớp có em đang học (LA)');
select is((select (j ->> 'total')::int from ct), (select (j ->> 'classes')::int from hd), 'Mig 930: số lớp trong bảng bằng thẻ «Lớp đang chạy»');
select ok(not exists (select from ct, jsonb_array_elements(ct.j -> 'rows') r where r ->> 'code' in ('L930-B', 'L930-C')),
          'Mig 930 chặn: lớp em đã rời hết (L930-B) và lớp chưa có em (L930-C) không vào bảng');
select is((select (r ->> 'students')::int from ct, jsonb_array_elements(ct.j -> 'rows') r where r ->> 'code' = 'L930-A'), 5,
          'Sĩ số lớp L930-A: 5 em đang học hôm nay');

select * from finish();
rollback;
