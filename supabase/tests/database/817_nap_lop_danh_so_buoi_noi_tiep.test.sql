-- Code C (migration 817, KHO 3.3b): lớp nạp đánh số buổi nối tiếp sau số buổi đã học ở hệ thống cũ (anh chốt 08/12/2026). Dữ liệu giả.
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
create function pg_temp.line(p_res jsonb, p_row integer, p_key text) returns text language sql as
  $$ select r ->> p_key from jsonb_array_elements(p_res -> 'rows') r where (r ->> 'row')::integer = p_row $$;
grant execute on all functions in schema pg_temp to public;

create temp table u (key text primary key, id uuid not null default gen_random_uuid());
insert into u (key) values ('admin'), ('gv1');
grant select on u to authenticated;
create function pg_temp.uid(p_key text) returns uuid language sql stable as $$ select id from u where key = p_key $$;
grant execute on all functions in schema pg_temp to public;
insert into auth.users (id, aud, role, email, encrypted_password) select id, 'authenticated', 'authenticated', key || '@nap817.hoamatoan.invalid', 'băm-giả' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@nap817.hoamatoan.invalid', (select id from app.branch where code = 'CS1'), false from u where key in ('admin', 'gv1');
insert into app.user_role (user_id, role_code) select id, case key when 'admin' then 'ADMIN' else 'TEACHER' end from u where key in ('admin', 'gv1');
update app.user_role set is_active = false where role_code = 'ADMIN' and is_active and user_id not in (select id from u);
select pg_temp.sudo($$update app.user_account set legacy_staff_code = 'GVCU-817' where id = (select id from pg_temp.u where key = 'gv1')$$);
select pg_temp.sudo($$insert into app.feature_flag (module_code, branch_id, enabled) select 'VAN_HANH_LOP', id, true from app.branch where code = 'CS1'
  on conflict (module_code, branch_id) do update set enabled = true$$);

-- Mig 1012 (R-GV-13): người dùng không còn đọc thẳng cột mã cũ, chữ tìm của học sinh, lớp, ghi danh. Bài này soát kết quả nạp
-- bằng các cột đó nên cấp lại trong giao dịch của bài (rollback là mất). Quyền thật kiểm ở bài 1012.
grant select (legacy_ref, search_text) on app.student, app.class, app.enrollment to authenticated;
set local role authenticated;
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');
-- ================= Lớp =================
create function pg_temp.lop(p_n integer, p_ref text, p_over jsonb default '{}'::jsonb) returns jsonb language sql as $$
  select jsonb_build_object('row', p_n, 'ma_lop_cu', p_ref, 'loai_lop', 'Lớp chung', 'mon', 'Toán', 'khoi', '4', 'lich_hoc', 'Thứ 2 (18h00-19h30)',
    'ngay_khai_giang', '2026-07-18', 'tinh_trang', 'Đang chạy', 'co_so', 'CS1', 'phan_loai', 'CB', 'trinh_do', 'A', 'so_buoi', '4', 'nam_hoc', '2627') || p_over $$;
grant execute on function pg_temp.lop(integer, text, jsonb) to public;
-- Ngày chốt riêng cho CS1 (ghi đè theo cơ sở): thứ Hai 04/01/2027.
select pg_temp.sudo($$insert into app.setting_branch (setting_key, branch_id, value, is_active)
  select 'opening_balance_date', id, '2027-01-04', true from app.branch where code = 'CS1'
  on conflict (setting_key, branch_id) do update set value = excluded.value, is_active = true$$);
create temp table lr (j jsonb);
grant all on lr to public;
insert into lr select app.import_training_records('LOP', jsonb_build_array(
  pg_temp.lop(2, 'L817-TIEP', '{"so_buoi_da_hoc":"12","so_buoi":"3","tong_so_buoi":"15","ma_gv":"GVCU-817"}'),
  pg_temp.lop(3, 'L817-MOT', '{"so_buoi":"3"}'),
  pg_temp.lop(4, 'L817-LECH', '{"so_buoi_da_hoc":"12","so_buoi":"3","tong_so_buoi":"20"}'),
  pg_temp.lop(5, 'L817-AM', '{"so_buoi_da_hoc":"-1","so_buoi":"3"}')), true, 'lop.csv');

select is((select total_sessions || '/' || legacy_sessions_done from app.class where legacy_ref = 'L817-TIEP'), '15/12',
          'Lớp nạp: tổng số buổi là tổng khoá, ghi số buổi đã học ở hệ thống cũ');
select is((select count(*)::int from app.class_session s join app.class c on c.id = s.class_id where c.legacy_ref = 'L817-TIEP'), 3,
          'Chỉ sinh số buổi còn lại (tổng trừ đã học)');
select is((select string_agg(s.session_no::text, ',' order by s.session_date) from app.class_session s join app.class c on c.id = s.class_id
            where c.legacy_ref = 'L817-TIEP'), '13,14,15', 'Buổi đánh số nối tiếp sau số buổi đã học (anh chốt 08/12)');
select is((select string_agg(s.session_no::text, ',' order by s.session_date) from app.class_session s join app.class c on c.id = s.class_id
            where c.legacy_ref = 'L817-MOT'), '1,2,3', 'Thiếu cột số buổi đã học: đánh số từ 1');
select is((select legacy_sessions_done from app.class where legacy_ref = 'L817-MOT'), 0, 'Thiếu cột số buổi đã học: ghi 0');
select is(pg_temp.line((select j from lr), 4, 'error_code'), 'HMT_NAP_SO_SAI', 'Chặn: tổng số buổi khác đã học cộng còn lại');
select is(pg_temp.line((select j from lr), 5, 'error_code'), 'HMT_NAP_SO_SAI', 'Chặn: số buổi đã học âm');

-- Đánh lại số (ví dụ sau khi đổi lịch) vẫn giữ phần nối tiếp.
reset role;
select pg_temp.sudo($$select app.renumber_class_sessions((select id from app.class where legacy_ref = 'L817-TIEP'))$$);
select is((select min(s.session_no) from app.class_session s join app.class c on c.id = s.class_id where c.legacy_ref = 'L817-TIEP'), 13,
          'Đánh lại số buổi giữ số nối tiếp');

-- Cổng Giáo viên: số buổi đã học cộng phần đã học ở hệ thống cũ.
set local role authenticated;
select pg_temp.claims(pg_temp.uid('gv1'), 'aal1');
select is((select app.teacher_class_progress((select id from app.class where legacy_ref = 'L817-TIEP')) ->> 'done_sessions'), '12',
          'Tiến độ lớp: đã học gồm 12 buổi ở hệ thống cũ');
select is((select app.teacher_class_progress((select id from app.class where legacy_ref = 'L817-TIEP')) ->> 'planned_sessions'), '15',
          'Tiến độ lớp: tổng số buổi của khoá');

select * from finish();
rollback;
