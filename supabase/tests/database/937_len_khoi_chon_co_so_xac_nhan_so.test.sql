-- Migration 937 (lỗi CHẶN Soi UX 22/12): chạy đợt Lên khối phải chọn một cơ sở, đúng phạm vi, gõ lại đúng số em. Dữ liệu giả.
begin;
create extension if not exists pgtap with schema extensions;
select no_plan();

create function pg_temp.err(p_sql text) returns text language plpgsql as $$
declare v_hint text; v_state text;
begin
  execute p_sql;
  return 'KHONG_LOI';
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
insert into u (key) values ('admin'), ('qtcs2');
grant select on u to authenticated;
create function pg_temp.uid(p_key text) returns uuid language sql stable as $$ select id from u where key = p_key $$;
create function pg_temp.cs(p_code text) returns uuid language sql stable as $$ select id from app.branch where code = p_code $$;
-- Số em sẽ đổi của một cơ sở (để gõ lại đúng).
create function pg_temp.so_em(p_code text) returns integer language sql as $$
  select (app.preview_grade_promotion(jsonb_build_object('branch_id', pg_temp.cs(p_code))) ->> 'eligible')::int $$;
grant execute on all functions in schema pg_temp to public;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@lk937.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@lk937.hoamatoan.invalid', pg_temp.cs(case u.key when 'admin' then 'CS1' else 'CS2' end), false from u;
insert into app.user_role (user_id, role_code) select id, 'ADMIN' from u;
update app.user_role set is_active = false where role_code = 'ADMIN' and is_active and user_id not in (select id from u);

-- Học sinh giả: một em CS1, một em CS2, cùng đang học.
insert into app.parent (code, full_name, phone, branch_id) values ('PHLK937', 'Phụ huynh giả 937', '0991809370', pg_temp.cs('CS1'));
insert into app.student (code, parent_id, full_name, birth_year, branch_id, grade)
select c.code, (select id from app.parent where code = 'PHLK937'), c.name, 2012, pg_temp.cs(c.branch), 8
  from (values ('HS937001', 'Em Giả A', 'CS1'), ('HS937002', 'Em Giả B', 'CS2')) as c (code, name, branch);
insert into app.enrollment (code, student_id, parent_id, branch_id, subject_code, status_code)
select 'GDLK937' || right(s.code, 1), s.id, s.parent_id, s.branch_id, 'TOAN', 'DANG_HOC' from app.student s where s.code in ('HS937001', 'HS937002');

select pg_temp.claims(pg_temp.uid('admin'), 'aal2');
set local role authenticated;

-- ===== Luật (a): bắt buộc chọn một cơ sở =====
select is(pg_temp.err($$select app.run_grade_promotion('{}'::jsonb, '{}', 1)$$), 'HMT_LEN_KHOI_CHON_CO_SO',
          'Chặn: không chọn cơ sở thì không chạy «Mọi cơ sở»');
select is(pg_temp.err(format($$select app.run_grade_promotion('{"branch_id":"%s"}'::jsonb, '{}', 1)$$, gen_random_uuid())), 'HMT_LEN_KHOI_CHON_CO_SO',
          'Chặn: cơ sở không có thật');

-- ===== Luật (c): gõ lại đúng số em =====
select is(pg_temp.err(format($$select app.run_grade_promotion('{"branch_id":"%s"}'::jsonb, '{}', null)$$, pg_temp.cs('CS1'))), 'HMT_LEN_KHOI_SO_LECH',
          'Chặn: thiếu số xác nhận');
select is(pg_temp.err(format($$select app.run_grade_promotion('{"branch_id":"%s"}'::jsonb, '{}', %s)$$, pg_temp.cs('CS1'), pg_temp.so_em('CS1') + 1)),
          'HMT_LEN_KHOI_SO_LECH', 'Chặn: số xác nhận khác số em sẽ đổi');
reset role;
select is((select grade::int from app.student where code = 'HS937001'), 8, 'Bị chặn thì không em nào đổi khối');

-- ===== Luật (b): phạm vi cơ sở =====
-- Giả lập Admin phạm vi Cơ sở mình (dữ liệu thật không có: trigger giữ ADMIN·Quản trị toàn hệ thống). Tắt trigger CHỈ trong giao dịch thử.
select pg_temp.sudo($$alter table app.permission disable trigger permission_admin_keeps_admin$$);
select pg_temp.sudo($$update app.permission set scope_code = 'CO_SO' where role_code = 'ADMIN' and module_code = 'ADMIN' and action_code = 'SUA'$$);
select pg_temp.claims(pg_temp.uid('qtcs2'), 'aal2');
set local role authenticated;
select is(pg_temp.err(format($$select app.run_grade_promotion('{"branch_id":"%s"}'::jsonb, '{}', %s)$$, pg_temp.cs('CS1'), pg_temp.so_em('CS1'))),
          'HMT_KHONG_CO_QUYEN', 'Chặn: Admin phạm vi cơ sở không chạy đợt cho cơ sở khác');
reset role;
select pg_temp.sudo($$update app.permission set scope_code = 'TOAN_HE_THONG' where role_code = 'ADMIN' and module_code = 'ADMIN' and action_code = 'SUA'$$);
select pg_temp.sudo($$alter table app.permission enable trigger permission_admin_keeps_admin$$);

-- ===== Đúng: chọn CS1, gõ đúng số: chỉ CS1 đổi =====
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');
set local role authenticated;
select is(pg_temp.err(format($$select app.run_grade_promotion('{"branch_id":"%s"}'::jsonb, '{}', %s)$$, pg_temp.cs('CS1'), pg_temp.so_em('CS1'))),
          'KHONG_LOI', 'Đúng: chọn một cơ sở, gõ đúng số em thì chạy được');
reset role;
select is((select grade::int from app.student where code = 'HS937001'), 9, 'Em ở cơ sở đã chọn lên khối');
select is((select grade::int from app.student where code = 'HS937002'), 8, 'Em ở cơ sở khác không đổi khối');
select is((select b.code from app.grade_promotion_batch g join app.branch b on b.id = g.branch_id order by g.created_at desc limit 1), 'CS1',
          'Đợt ghi đúng cơ sở đã chọn');

-- ===== Hoàn tác đợt vẫn dùng được =====
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');
set local role authenticated;
select ok((app.undo_grade_promotion((select id from app.grade_promotion_batch order by created_at desc limit 1)) ->> 'restored')::int >= 1,
          'Hoàn tác đợt vẫn chạy');
reset role;
select is((select grade::int from app.student where code = 'HS937001'), 8, 'Hoàn tác trả khối cũ');

select * from finish();
rollback;
