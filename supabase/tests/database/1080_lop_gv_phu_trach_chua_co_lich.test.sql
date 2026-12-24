-- Migration 1080: lớp riêng nạp không lịch giữ giáo viên phụ trách (planned_teacher_id); danh sách, hồ sơ lớp trả planned_teacher_name khi lớp
-- chưa có khung giờ. Quyền giáo viên vẫn theo khung giờ. Dữ liệu giả. Dựng như bài 1022, 927.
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

create temp table u (key text primary key, id uuid not null default gen_random_uuid());
insert into u (key) values ('admin'), ('gv1'), ('gv3'), ('gv4');
grant select on u to authenticated;
create function pg_temp.uid(p_key text) returns uuid language sql stable as $$ select id from u where key = p_key $$;
grant execute on all functions in schema pg_temp to public;
insert into auth.users (id, aud, role, email, encrypted_password) select id, 'authenticated', 'authenticated', key || '@nap1080.hoamatoan.invalid', 'băm-giả' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@nap1080.hoamatoan.invalid', (select id from app.branch where code = 'CS1'), false from u;
insert into app.user_role (user_id, role_code) select id, case key when 'admin' then 'ADMIN' else 'TEACHER' end from u;
update app.user_role set is_active = false where role_code = 'ADMIN' and is_active and user_id not in (select id from u);
-- gv1 mang mã cũ riêng; gv3, gv4 cùng một mã cũ (không gắn ai, mig 1022).
select pg_temp.sudo($$update app.user_account set legacy_staff_code = 'GVCU-1080' where id = pg_temp.uid('gv1')$$);
select pg_temp.sudo($$update app.user_account set legacy_staff_code = 'GVCU-1080-TRUNG' where id in (pg_temp.uid('gv3'), pg_temp.uid('gv4'))$$);
select pg_temp.sudo($$insert into app.feature_flag (module_code, branch_id, enabled) select 'VAN_HANH_LOP', id, true from app.branch where code = 'CS1'
  on conflict (module_code, branch_id) do update set enabled = true$$);
grant select (legacy_ref, search_text) on app.student, app.class, app.enrollment to authenticated;
set local role authenticated;
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');

create function pg_temp.lop(p_n integer, p_ref text, p_over jsonb default '{}'::jsonb) returns jsonb language sql as $$
  select jsonb_build_object('row', p_n, 'ma_lop_cu', p_ref, 'loai_lop', 'Lớp riêng', 'mon', 'Toán', 'khoi', '6', 'lich_hoc', '',
    'ngay_khai_giang', '2026-07-18', 'tinh_trang', 'Đang chạy', 'co_so', 'CS1', 'phan_loai', 'CB', 'so_buoi', '10', 'nam_hoc', '2627') || p_over $$;
grant execute on function pg_temp.lop(integer, text, jsonb) to public;
create temp table lr (j jsonb);
grant all on lr to public;
insert into lr select app.import_training_records('LOP', jsonb_build_array(
  pg_temp.lop(2, 'L1080-KHONG-LICH', '{"ma_gv":"GVCU-1080"}'),
  pg_temp.lop(3, 'L1080-CO-LICH', '{"ma_gv":"GVCU-1080","lich_hoc":"Thứ 2 (18h00-19h30)"}'),
  pg_temp.lop(4, 'L1080-TRUNG', '{"ma_gv":"GVCU-1080-TRUNG"}'),
  pg_temp.lop(5, 'L1080-KHONG-GV')), true, 'lop.csv');
create function pg_temp.cid(p_ref text) returns uuid language sql stable as $$ select id from app.class where legacy_ref = p_ref $$;
create function pg_temp.ds(p_ref text) returns jsonb language sql as $$
  select r from jsonb_array_elements(app.list_classes('{}'::jsonb, 'code_asc', 100, 0) -> 'rows') r where r ->> 'id' = pg_temp.cid(p_ref)::text $$;
grant execute on all functions in schema pg_temp to public;

select is((select (j ->> 'imported') || '/' || (j ->> 'errors') from lr), '4/0', 'Dựng: cả bốn lớp nạp được');

-- Luật (1): lớp riêng không lịch giữ giáo viên ghép được.
select is((select planned_teacher_id from app.class where id = pg_temp.cid('L1080-KHONG-LICH')), pg_temp.uid('gv1'),
          'Đúng: lớp riêng không lịch, ma_gv ghép được thì lưu giáo viên phụ trách');
select is((select planned_teacher_id from app.class where id = pg_temp.cid('L1080-CO-LICH')), null::uuid,
          'Lớp có lịch: không ghi cột này, giáo viên ở khung giờ như cũ');
select is((select count(*)::int from app.class_slot where class_id = pg_temp.cid('L1080-CO-LICH') and teacher_id = pg_temp.uid('gv1')), 1,
          'Lớp có lịch: khung giờ vẫn mang giáo viên');
select is((select planned_teacher_id from app.class where id = pg_temp.cid('L1080-TRUNG')), null::uuid,
          'Chặn: hai tài khoản cùng mã giáo viên cũ thì không lưu ai (luật mig 1022)');
select ok(pg_temp.line((select j from lr), 4, 'warnings') like '%Có nhiều tài khoản cùng mã giáo viên cũ%', 'Hai người cùng mã vẫn cảnh báo');
select is((select planned_teacher_id from app.class where id = pg_temp.cid('L1080-KHONG-GV')), null::uuid,
          'Không có ma_gv: để trống');

-- Luật (2): danh sách, hồ sơ lớp trả tên khi chưa có khung giờ.
select is(pg_temp.ds('L1080-KHONG-LICH') ->> 'planned_teacher_name', 'Giả gv1', 'Đúng: danh sách Lớp trả tên giáo viên phụ trách khi chưa có lịch');
select is(pg_temp.ds('L1080-KHONG-LICH') ->> 'teacher_names', null, 'Danh sách: teacher_names theo khung giờ vẫn trống');
select is(app.get_class_record(pg_temp.cid('L1080-KHONG-LICH')) ->> 'planned_teacher_name', 'Giả gv1',
          'Đúng: hồ sơ lớp trả tên giáo viên phụ trách khi chưa có lịch');
select is(pg_temp.ds('L1080-CO-LICH') ->> 'planned_teacher_name', null, 'Lớp có lịch: không trả tên phụ trách');
select is(pg_temp.ds('L1080-KHONG-GV') ->> 'planned_teacher_name', null, 'Lớp không có giáo viên: không trả tên');

-- Quyền giáo viên giữ như cũ (theo khung giờ): giáo viên phụ trách khi chưa có lịch chưa được coi là phân công lớp.
select pg_temp.claims(pg_temp.uid('gv1'), 'aal2');
select is(app.is_assigned_to_class(pg_temp.cid('L1080-KHONG-LICH')), false,
          'Chặn: giáo viên phụ trách khi chưa có lịch không được coi là phân công lớp (quyền vẫn theo khung giờ)');
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');

-- Lớp được xếp lịch sau: khung giờ thắng, tên phụ trách không trả nữa (không tự điền giáo viên vào khung).
reset role;
insert into app.class_slot (class_id, branch_id, weekday, start_time, end_time, repeat_weeks, first_date)
select c.id, c.branch_id, 3, '18:00', '19:30', 1, '2026-12-30' from app.class c where c.id = pg_temp.cid('L1080-KHONG-LICH');
set local role authenticated;
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');
select is(pg_temp.ds('L1080-KHONG-LICH') ->> 'planned_teacher_name', null, 'Lớp đã có khung giờ: không trả tên phụ trách nữa');
select is((select teacher_id from app.class_slot where class_id = pg_temp.cid('L1080-KHONG-LICH')), null::uuid,
          'Khung giờ thêm sau không tự điền giáo viên phụ trách (bỏ (3))');


select * from finish();
rollback;
