-- Migration 1038: nạp Lớp gắn giáo viên theo từng thứ (gv_theo_thu); thứ không ghi dùng ma_gv; ghép như 1022, không đoán.
-- Dữ liệu giả. Dựng như bài 1022.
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

create temp table u (key text primary key, id uuid not null default gen_random_uuid());
insert into u (key) values ('admin'), ('gv1'), ('gv2'), ('gv3'), ('gv4');
grant select on u to authenticated;
create function pg_temp.uid(p_key text) returns uuid language sql stable as $$ select id from u where key = p_key $$;
grant execute on all functions in schema pg_temp to public;
insert into auth.users (id, aud, role, email, encrypted_password) select id, 'authenticated', 'authenticated', key || '@nap1038.hoamatoan.invalid', 'băm-giả' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@nap1038.hoamatoan.invalid', (select id from app.branch where code = 'CS1'), false from u;
insert into app.user_role (user_id, role_code) select id, case key when 'admin' then 'ADMIN' else 'TEACHER' end from u;
update app.user_role set is_active = false where role_code = 'ADMIN' and is_active and user_id not in (select id from u);
-- gv1 mang mã cũ GVA-1038, gv2 mang GVB-1038; gv3, gv4 cùng mã GVTRUNG-1038.
select pg_temp.sudo($$update app.user_account set legacy_staff_code = 'GVA-1038' where id = pg_temp.uid('gv1')$$);
select pg_temp.sudo($$update app.user_account set legacy_staff_code = 'GVB-1038' where id = pg_temp.uid('gv2')$$);
select pg_temp.sudo($$update app.user_account set legacy_staff_code = 'GVTRUNG-1038' where id in (pg_temp.uid('gv3'), pg_temp.uid('gv4'))$$);
select pg_temp.sudo($$insert into app.feature_flag (module_code, branch_id, enabled) select 'VAN_HANH_LOP', id, true from app.branch where code = 'CS1'
  on conflict (module_code, branch_id) do update set enabled = true$$);
grant select (legacy_ref, search_text) on app.student, app.class, app.enrollment to authenticated;
set local role authenticated;
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');

create function pg_temp.lop(p_n integer, p_ref text, p_over jsonb default '{}'::jsonb) returns jsonb language sql as $$
  select jsonb_build_object('row', p_n, 'ma_lop_cu', p_ref, 'loai_lop', 'Lớp chung', 'mon', 'Toán', 'khoi', '4',
    -- Mỗi lớp một giờ riêng (theo số dòng) để luật trùng giờ người dạy R-LOP-08 không chặn các lớp thử cùng giáo viên.
    'lich_hoc', format('Thứ 3 (%1$sh00-%1$sh50); Thứ 6 (%1$sh00-%1$sh50)', lpad((7 + p_n)::text, 2, '0')), 'ma_gv', 'GVA-1038',
    'ngay_khai_giang', '2026-07-18', 'tinh_trang', 'Đang chạy', 'co_so', 'CS1', 'phan_loai', 'CB', 'trinh_do', 'A', 'so_buoi', '4', 'nam_hoc', '2627') || p_over $$;
grant execute on function pg_temp.lop(integer, text, jsonb) to public;
create temp table lr (j jsonb);
grant all on lr to public;
insert into lr select app.import_training_records('LOP', jsonb_build_array(
  pg_temp.lop(2, 'L1038-HAI', '{"gv_theo_thu":"T6=GVB-1038"}'),
  pg_temp.lop(3, 'L1038-THIEU', '{"gv_theo_thu":"t3 = GVB-1038"}'),
  pg_temp.lop(4, 'L1038-KHONG', '{"gv_theo_thu":"T6=KHONGAI-1038"}'),
  pg_temp.lop(5, 'L1038-TRUNG', '{"gv_theo_thu":"T6=GVTRUNG-1038"}'),
  pg_temp.lop(6, 'L1038-SAI', '{"gv_theo_thu":"Thứ 6=GVB-1038"}'),
  pg_temp.lop(7, 'L1038-HAILAN', '{"gv_theo_thu":"T6=GVA-1038; T6=GVB-1038"}'),
  pg_temp.lop(8, 'L1038-KHONGTHU', '{"gv_theo_thu":"T4=GVB-1038"}'),
  pg_temp.lop(9, 'L1038-HAIKHUNG', '{"lich_hoc":"Thứ 3 (08h00-09h00); Thứ 3 (17h00-19h00)","gv_theo_thu":"T3=GVB-1038"}'),
  pg_temp.lop(10, 'L1038-TRONG'),
  pg_temp.lop(11, 'L1038-CN', '{"lich_hoc":"CN (08h00-10h00)","ma_gv":null,"gv_theo_thu":"CN=GVB-1038"}'),
  pg_temp.lop(12, 'L1038-RIENG', '{"loai_lop":"Lớp riêng","phan_loai":"CB","lich_hoc":null,"gv_theo_thu":"T6=GVB-1038"}')), true, 'lop.csv');
-- Giáo viên của khung giờ theo thứ (ISO: Thứ 3 = 2, Thứ 6 = 5, Chủ nhật = 7).
create function pg_temp.kgv(p_ref text, p_day integer) returns uuid language sql security definer as $$
  select s.teacher_id from app.class_slot s join app.class c on c.id = s.class_id where c.legacy_ref = p_ref and s.weekday = p_day and s.is_active $$;
create function pg_temp.has_class(p_ref text) returns boolean language sql security definer as $$ select exists (select from app.class where legacy_ref = p_ref) $$;
grant execute on all functions in schema pg_temp to public;

select is((select (j ->> 'imported') || '/' || (j ->> 'errors') from lr), '7/4', 'Dựng: bảy lớp nạp, bốn dòng sai bị chặn');

select is(pg_temp.kgv('L1038-HAI', 2), pg_temp.uid('gv1'), 'Đúng: thứ không ghi trong gv_theo_thu dùng ma_gv');
select is(pg_temp.kgv('L1038-HAI', 5), pg_temp.uid('gv2'), 'Đúng: thứ ghi trong gv_theo_thu lấy giáo viên của thứ đó');
select is((select count(*)::int from app.class_session b join app.class c on c.id = b.class_id
            where c.legacy_ref = 'L1038-HAI' and extract(isodow from b.session_date) = 5 and b.teacher_id is distinct from pg_temp.uid('gv2')), 0,
          'Đúng: mọi buổi Thứ 6 sinh ra mang giáo viên của Thứ 6');
select ok((select count(*) from app.class_session b join app.class c on c.id = b.class_id
            where c.legacy_ref = 'L1038-HAI' and extract(isodow from b.session_date) = 5) > 0, 'Dựng: lớp có buổi Thứ 6');
select is(pg_temp.kgv('L1038-THIEU', 2), pg_temp.uid('gv2'), 'Đúng: chữ thường, có dấu cách quanh dấu bằng vẫn nhận');
select is(pg_temp.kgv('L1038-THIEU', 5), pg_temp.uid('gv1'), 'Đúng: thứ còn lại dùng ma_gv');

select is(pg_temp.kgv('L1038-KHONG', 5), null, 'Chặn: mã của thứ không ai mang thì khung đó để trống, không lấy ma_gv thay');
select is(pg_temp.kgv('L1038-KHONG', 2), pg_temp.uid('gv1'), 'Khung khác vẫn theo ma_gv');
select ok(pg_temp.line((select j from lr), 4, 'warnings') like '%Thứ 6: chưa ghép được giáo viên%', 'Không ghép được thì cảnh báo nêu thứ');
select ok((select j -> 'summary' -> 'classes_without_teacher' from lr) ? 'L1038-KHONG', 'Có khung trống giáo viên thì lớp vào danh sách thiếu giáo viên');
select is(pg_temp.kgv('L1038-TRUNG', 5), null, 'Chặn: hai tài khoản cùng mã thì không gắn ai');
select ok(pg_temp.line((select j from lr), 5, 'warnings') like '%Thứ 6: có nhiều tài khoản cùng mã giáo viên cũ%', 'Hai người cùng mã thì cảnh báo riêng');

select is(pg_temp.line((select j from lr), 6, 'error_code'), 'HMT_NAP_GV_THEO_THU_SAI', 'Chặn: gv_theo_thu sai dạng');
select ok(not pg_temp.has_class('L1038-SAI'), 'Sai dạng thì không tạo lớp');
select is(pg_temp.line((select j from lr), 7, 'error_code'), 'HMT_NAP_GV_THEO_THU_SAI', 'Chặn: một thứ ghi hai lần');
select is(pg_temp.line((select j from lr), 8, 'error_code'), 'HMT_NAP_GV_THEO_THU_SAI', 'Chặn: thứ không có trong lịch học');
select is(pg_temp.line((select j from lr), 9, 'error_code'), 'HMT_NAP_GV_THEO_THU_SAI', 'Chặn: lớp có hai khung cùng thứ thì báo lỗi rõ');
select ok(pg_temp.line((select j from lr), 9, 'message') like '%hai khung giờ cùng Thứ 3%', 'Câu lỗi nêu thứ có hai khung');

select is(pg_temp.kgv('L1038-TRONG', 2), pg_temp.uid('gv1'), 'Cột trống: như cũ, mọi khung theo ma_gv (Thứ 3)');
select is(pg_temp.kgv('L1038-TRONG', 5), pg_temp.uid('gv1'), 'Cột trống: như cũ, mọi khung theo ma_gv (Thứ 6)');

select is(pg_temp.kgv('L1038-CN', 7), pg_temp.uid('gv2'), 'Đúng: Chủ nhật (CN) nhận giáo viên theo cột');
select ok(coalesce(pg_temp.line((select j from lr), 11, 'warnings'), '') not like '%Chưa ghép được giáo viên (ma_gv)%',
          'Không có ma_gv mà cột phủ đủ mọi thứ thì không cảnh báo thiếu ma_gv');
select ok(not (select j -> 'summary' -> 'classes_without_teacher' from lr) ? 'L1038-CN', 'Cột phủ đủ mọi khung thì không vào danh sách thiếu giáo viên');
select ok(not (select j -> 'summary' -> 'classes_without_teacher' from lr) ? 'L1038-HAI', 'Mọi khung có giáo viên thì không vào danh sách thiếu giáo viên');

select ok(pg_temp.has_class('L1038-RIENG'), 'Lớp riêng chưa có lịch vẫn nạp');
select ok(pg_temp.line((select j from lr), 12, 'warnings') like '%bỏ qua gv_theo_thu%', 'Lớp không có khung giờ thì bỏ qua cột, có cảnh báo');

-- Chặn: người dùng không gọi thẳng hàm phụ.
select is(pg_temp.err($$select app.import_slot_teachers('[]'::jsonb, 'T3=GVA-1038', null)$$), '42501', 'Người dùng không gọi thẳng app.import_slot_teachers');

select * from finish();
rollback;
