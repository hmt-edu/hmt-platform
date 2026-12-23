-- Mig 971 (Chat 19:10 22/12): nhánh nạp lại gắn lớp (mig 961) không gắn ghi danh vào lớp Đã đóng (lớp riêng đã kết thúc, mig 966). Dữ liệu giả.
-- khi biết ngày ra lớp. Dữ liệu giả, mã lớp giả 9Z71.
begin;
create extension if not exists pgtap with schema extensions;
select no_plan();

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
create function pg_temp.n(p_sql text) returns numeric language plpgsql security definer as $$ declare v numeric; begin execute p_sql into v; return v; end $$;
create function pg_temp.t(p_sql text) returns text language plpgsql security definer as $$ declare v text; begin execute p_sql into v; return v; end $$;
grant execute on all functions in schema pg_temp to public;

create temp table u (key text primary key, id uuid not null default gen_random_uuid());
insert into u (key) values ('admin');
grant select on u to authenticated;
create function pg_temp.uid(p_key text) returns uuid language sql stable as $$ select id from u where key = p_key $$;
grant execute on all functions in schema pg_temp to public;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@nap971.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@nap971.hoamatoan.invalid', (select id from app.branch where code = 'CS5'), false from u;
insert into app.user_role (user_id, role_code) select id, 'ADMIN' from u;
update app.user_role set is_active = false where role_code = 'ADMIN' and is_active and user_id not in (select id from u);
select pg_temp.sudo($$insert into app.feature_flag (module_code, branch_id, enabled) select 'VAN_HANH_LOP', id, true from app.branch where code = 'CS5'
  on conflict (module_code, branch_id) do update set enabled = true$$);
select pg_temp.sudo($$insert into app.setting_branch (setting_key, branch_id, value, is_active)
  select 'opening_balance_date', id, '2027-01-04', true from app.branch where code = 'CS5'
  on conflict (setting_key, branch_id) do update set value = excluded.value, is_active = true$$);

-- Mig 1012 (R-GV-13): người dùng không còn đọc thẳng cột mã cũ, chữ tìm của học sinh, lớp, ghi danh. Bài này soát kết quả nạp
-- bằng các cột đó nên cấp lại trong giao dịch của bài (rollback là mất). Quyền thật kiểm ở bài 1012.
grant select (legacy_ref, search_text) on app.student, app.class, app.enrollment to authenticated;
set local role authenticated;
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');

select is((select app.import_records('PHU_HUYNH', '[{"row":2,"ma_cu":"PH971-1","ho_ten":"Phụ huynh giả","sdt":"0900971001","co_so":"CS5"}]'::jsonb, true, 'ph.csv')
          ->> 'imported'), '1', 'Phụ huynh nền nạp được');
select is((select app.import_records('HOC_SINH', '[
 {"row":2,"ma_cu":"HS971-1","ho_ten":"Em Giả Một","ngay_sinh":"2011-01-01","sdt_ph":"0900971001","khoi":"9","co_so":"CS5"},
 {"row":3,"ma_cu":"HS971-2","ho_ten":"Em Giả Hai","ngay_sinh":"2011-01-01","sdt_ph":"0900971001","khoi":"9","co_so":"CS5"}]'::jsonb, true, 'hs.csv')
          ->> 'imported'), '2', 'Học sinh nền nạp được');

create function pg_temp.lop(p_n integer, p_ref text, p_over jsonb default '{}'::jsonb) returns jsonb language sql as $$
  select jsonb_build_object('row', p_n, 'ma_lop_cu', p_ref, 'loai_lop', 'Lớp riêng', 'mon', 'Toán', 'khoi', '9', 'lich_hoc', 'Thứ 2 (18h00-19h30)',
    'ngay_khai_giang', '2026-03-02', 'tinh_trang', 'Kết thúc', 'co_so', 'CS5', 'so_buoi', '0', 'so_buoi_da_hoc', '20', 'nam_hoc', '2627') || p_over $$;
create function pg_temp.c(p_ref text) returns app.class language sql security definer as $$ select * from app.class where legacy_ref = p_ref $$;
create function pg_temp.e(p_ref text) returns app.enrollment language sql security definer as $$ select * from app.enrollment where legacy_ref = p_ref $$;
grant execute on all functions in schema pg_temp to public;


select pg_temp.sudo($$delete from app.deployment_env$$);
select pg_temp.sudo($$insert into app.deployment_env (env_code) values ('STAGING')$$);

-- Lượt 1: lớp riêng ghi «Huỷ» (không nạp, HMT_NAP_LOP_DONG); ghi danh Đang học của lớp đó về Chờ xếp lớp.
create temp table r1 (j jsonb);
grant all on r1 to public;
insert into r1 select app.import_training_records('LOP', jsonb_build_array(pg_temp.lop(2, '9Z71-A', '{"tinh_trang":"Huỷ"}')), true, 'lop1.csv');
select is(pg_temp.line((select j from r1), 2, 'error_code'), 'HMT_NAP_LOP_DONG', 'Lượt 1: lớp không nạp');
create function pg_temp.gd(p_n integer, p_over jsonb default '{}'::jsonb) returns jsonb language sql as $$
  select jsonb_build_object('row', p_n, 'hoc_sinh_ma_cu', 'HS971-1', 'ma_lop_cu', '9Z71-A', 'tinh_trang_moi', 'Đang học', 'ma_ghi_danh_cu', 'GD971-1',
    'ngay_vao_lop', '2026-03-02', 'thoi_luong_buoi', '1.5', 'gio_du_kien', '30', 'gio_da_hoc', '20', 'gio_con_lai', '10',
    'hoc_phi_con_du_dong', '0') || p_over $$;
grant execute on all functions in schema pg_temp to public;
create temp table g1 (j jsonb);
grant all on g1 to public;
insert into g1 select app.import_training_records('GHI_DANH', jsonb_build_array(pg_temp.gd(2)), true, 'gd1.csv');
select is((pg_temp.e('GD971-1')).status_code, 'CHO_XEP_LOP', 'Lượt 1: ghi danh về Chờ xếp lớp');

-- Lượt 2: lớp nay ghi «Kết thúc» → nạp ở Đã đóng (mig 966).
create temp table r2 (j jsonb);
grant all on r2 to public;
insert into r2 select app.import_training_records('LOP', jsonb_build_array(pg_temp.lop(2, '9Z71-A')), true, 'lop2.csv');
select is((pg_temp.c('9Z71-A')).status_code, 'DA_DONG', 'Lượt 2: lớp riêng đã kết thúc nạp ở Đã đóng');

-- Nạp lại ghi danh (dòng trùng, file Đang học): KHÔNG gắn vào lớp Đã đóng, «Cần xem».
create temp table g2 (j jsonb);
grant all on g2 to public;
insert into g2 select app.import_training_records('GHI_DANH', jsonb_build_array(pg_temp.gd(2)), true, 'gd2.csv');
select is(pg_temp.line((select j from g2), 2, 'status'), 'TRUNG', 'Nạp lại: dòng trùng');
select is((pg_temp.e('GD971-1')).status_code, 'CHO_XEP_LOP', 'Ghi danh giữ Chờ xếp lớp');
select is(pg_temp.n(format('select count(*) from app.enrollment_class where enrollment_id = %L', (pg_temp.e('GD971-1')).id)), 0::numeric,
          'Không mở dòng xếp lớp vào lớp Đã đóng');
select ok(pg_temp.line((select j from g2), 2, 'warnings') like '%Cần xem%lớp đã kết thúc%', 'Cảnh báo Cần xem nêu lớp đã kết thúc');
select is(pg_temp.t(format('select app.import_enrollment_reattach_block(%L, %L)', (pg_temp.e('GD971-1')).id, (pg_temp.c('9Z71-A')).id)),
          'lớp đã kết thúc (Đã đóng)', 'Hàm chặn trả lý do lớp đã kết thúc');

select * from finish();
rollback;
