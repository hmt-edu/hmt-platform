-- Mig 1082 (Q-176 anh chốt CHẶN 10:02 24/12; Chat duyệt 10:39): chặn xếp phòng sai ở trigger buổi học.
-- Cần mig 1078 (Code E): app.room.usage_code, app.room.private_max, app.room_private_max().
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
create function pg_temp.sudo(p_sql text) returns void language plpgsql security definer as $$ begin execute p_sql; end $$;
create function pg_temp.err(p_sql text) returns text language plpgsql security definer as $$
declare v_hint text; v_state text;
begin
  execute p_sql;
  return 'KHONG_LOI';
exception when others then
  get stacked diagnostics v_hint = pg_exception_hint, v_state = returned_sqlstate;
  return case when v_hint like 'HMT\_%' then v_hint else v_state end;
end $$;
grant execute on all functions in schema pg_temp to public;

create temp table u (key text primary key, id uuid not null default gen_random_uuid());
insert into u (key) values ('admin'), ('gv1');
grant select on u to authenticated;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@p1082.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@p1082.hoamatoan.invalid', (select id from app.branch where code = 'CS1'), false from u;
insert into app.user_role (user_id, role_code) select u.id, case when u.key = 'admin' then 'ADMIN' else 'TEACHER' end from u;
update app.user_role set is_active = false where role_code = 'ADMIN' and is_active and user_id not in (select id from u);
select pg_temp.sudo($$insert into app.feature_flag (module_code, branch_id, enabled) select 'VAN_HANH_LOP', id, true from app.branch where code = 'CS1'
  on conflict (module_code, branch_id) do update set enabled = true$$);
create function pg_temp.uid(p_key text) returns uuid language sql stable as $$ select id from u where key = p_key $$;
grant execute on all functions in schema pg_temp to public;

-- Năm lớp giả CS1 (tạo như lớp nhóm), rồi chuyển ba lớp thành lớp riêng (LR, không cấp độ).
create temp table cl (key text primary key, id uuid);
grant all on cl to public;
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');
set local role authenticated;
insert into cl
select k, (app.create_class(jsonb_build_object('branch_id', (select id from app.branch where code = 'CS1'), 'year_code', '2627',
  'subject_code', 'TOAN', 'grade_code', 'K08', 'class_type_code', 'CB', 'level_code', 'A', 'max_students', 0,
  'start_date', (app.vn_today() + 60), 'total_sessions', 1, -- allow-number: ngày giả xa hôm nay, một buổi
  'slots', jsonb_build_array(jsonb_build_object('weekday', extract(isodow from app.vn_today() + 60)::int, 'start_time', '06:00', 'end_time', '06:30', 'repeat_weeks', 1,
     'first_date', (app.vn_today() + 60))))) ->> 'id')::uuid -- allow-number: ngày giả xa hôm nay (không gắn giáo viên: tránh trùng giờ người dạy)
  from unnest(array['g1', 'g2', 'r1', 'r2', 'r3']) k;
reset role;
update app.class set class_type_code = 'LR', level_code = null where id in (select id from cl where key like 'r%');
select is((select count(*)::int from app.class where id in (select id from cl) and class_type_code = 'LR'), 3, 'Có ba lớp riêng, hai lớp nhóm giả');

-- Phòng giả CS1: PA dùng cả hai, tối đa 2 lớp riêng cùng lúc; PN chỉ lớp nhóm; PR chỉ lớp riêng.
insert into app.room (branch_id, code, name, usage_code, private_max)
values ((select id from app.branch where code = 'CS1'), 'P1082A', 'Phòng giả A', 'CA_HAI', 2), -- allow-number: mức lớp riêng của phòng giả
       ((select id from app.branch where code = 'CS1'), 'P1082N', 'Phòng giả N', 'NHOM', null),
       ((select id from app.branch where code = 'CS1'), 'P1082R', 'Phòng giả R', 'RIENG', null);
select is(app.room_private_max((select id from app.room where code = 'P1082A')), 2, 'Mức lớp riêng của phòng A là 2 (mig 1078)');

create temp table se (key text primary key, id uuid);
grant all on se to public;
-- Thêm buổi (như sinh buổi, đổi buổi đi qua cùng bảng): lớp, phòng, giờ; ngày cố định xa hôm nay.
create function pg_temp.mk(p_key text, p_class text, p_room text, p_start time, p_end time) returns text language plpgsql security definer as $$
declare v_id uuid;
begin
  insert into app.class_session (class_id, branch_id, session_date, start_time, end_time, status_code, room_id)
  values ((select id from cl where key = p_class), (select id from app.branch where code = 'CS1'), app.vn_today() + 70, p_start, p_end, 'NHAP', -- allow-number: ngày giả
          (select id from app.room where code = p_room))
  returning id into v_id;
  insert into se values (p_key, v_id);
  return 'KHONG_LOI';
end $$;
create function pg_temp.try(p_key text, p_class text, p_room text, p_start text, p_end text) returns text language sql as $$
  select pg_temp.err(format('select pg_temp.mk(%L, %L, %L, %L, %L)', p_key, p_class, p_room, p_start, p_end)) $$;
grant execute on all functions in schema pg_temp to public;

-- ================= (c) hai lớp nhóm =================
select is(pg_temp.try('g1a', 'g1', 'P1082A', '18:00', '19:30'), 'KHONG_LOI', 'Lớp nhóm vào phòng trống: được');
select is(pg_temp.try('g2a', 'g2', 'P1082A', '19:00', '20:00'), 'HMT_PHONG_TRUNG_LOP_NHOM', 'Chặn (c): hai lớp nhóm cùng phòng chồng giờ');
select is(pg_temp.try('g2b', 'g2', 'P1082A', '19:30', '20:30'), 'KHONG_LOI', 'Hai lớp nhóm nối tiếp (chạm mép) không tính trùng');

-- ================= (b) lớp nhóm chung giờ lớp riêng =================
select is(pg_temp.try('r1x', 'r1', 'P1082A', '18:30', '19:00'), 'HMT_PHONG_NHOM_CHUNG_RIENG', 'Chặn (b): lớp riêng vào giờ phòng đang có lớp nhóm');

-- ================= (a) đỉnh số lớp riêng cùng lúc =================
select is(pg_temp.try('r1a', 'r1', 'P1082A', '21:00', '22:00'), 'KHONG_LOI', 'Lớp riêng thứ nhất: được');
select is(pg_temp.try('r2a', 'r2', 'P1082A', '21:30', '22:30'), 'KHONG_LOI', 'Lớp riêng thứ hai chồng giờ (đủ mức 2): được');
select is(pg_temp.try('r3x', 'r3', 'P1082A', '21:45', '22:15'), 'HMT_PHONG_DU_LOP_RIENG', 'Chặn (a): lớp riêng thứ ba cùng lúc vượt mức của phòng');
select is(pg_temp.try('r3a', 'r3', 'P1082A', '22:00', '23:00'), 'KHONG_LOI',
          'Đỉnh tính theo lúc chồng giờ: lúc 22:00 lớp thứ nhất đã tan, còn hai lớp cùng lúc, được (không đếm cả buổi)');
select is(pg_temp.try('g1x', 'g1', 'P1082A', '21:15', '21:20'), 'HMT_PHONG_NHOM_CHUNG_RIENG', 'Chặn (b) chiều ngược: lớp nhóm vào giờ phòng đang có lớp riêng');

-- ================= Phòng sai loại lớp cơ sở đã khai (Chat 10:39) =================
select is(pg_temp.try('r1n', 'r1', 'P1082N', '08:00', '09:00'), 'HMT_PHONG_SAI_LOAI_LOP', 'Chặn: lớp riêng vào phòng chỉ lớp nhóm');
select is(pg_temp.try('g1r', 'g1', 'P1082R', '08:00', '09:00'), 'HMT_PHONG_SAI_LOAI_LOP', 'Chặn: lớp nhóm vào phòng chỉ lớp riêng');
select is(pg_temp.try('g1n', 'g1', 'P1082N', '08:00', '09:00'), 'KHONG_LOI', 'Lớp nhóm vào phòng chỉ lớp nhóm: được');

-- ================= Đổi buổi (UPDATE) đi qua cùng luật =================
select is(pg_temp.err(format('update app.class_session set start_time = %L, end_time = %L where id = %L', '18:30', '19:00',
                             (select id from se where key = 'g2b'))), 'HMT_PHONG_TRUNG_LOP_NHOM', 'Chặn: dời giờ buổi vào giờ trùng lớp nhóm khác');
select is(pg_temp.err(format('update app.class_session set room_id = %L where id = %L', (select id from app.room where code = 'P1082N'),
                             (select id from se where key = 'r1a'))), 'HMT_PHONG_SAI_LOAI_LOP', 'Chặn: đổi phòng buổi lớp riêng sang phòng chỉ lớp nhóm');

-- ================= Dữ liệu cũ sai không khoá; bộ nạp không chặn =================
select set_config('hmt.import_run', gen_random_uuid()::text, true);
select is(pg_temp.try('g2old', 'g2', 'P1082A', '18:00', '19:30'), 'KHONG_LOI', 'Đang nạp (hmt.import_run): không chặn');
select set_config('hmt.import_run', '', true);

-- Nạp lẻ một tab qua hàm cổng (Chat 14:29, cách (a)). Bộ nạp thật chưa ghi phòng (không có cột phòng, Code A 14:15), nên thay tạm
-- bản *_core bằng hàm tạo một buổi sai phòng (lùi lại cuối bài): kiểm đúng phần cờ của hàm cổng.
create or replace function app.import_training_records_core(p_kind text, p_rows jsonb, p_commit boolean default false, p_file_name text default null)
returns jsonb language plpgsql security definer set search_path = '' as $f$
begin
  perform pg_temp.mk(p_rows ->> 'key', p_rows ->> 'cls', p_rows ->> 'room', (p_rows ->> 'st')::time, (p_rows ->> 'en')::time);
  return jsonb_build_object('gate', current_setting('hmt.import_gate', true));
end $f$;
create or replace function app.import_records_core(p_kind text, p_rows jsonb, p_commit boolean default false, p_file_name text default null)
returns jsonb language plpgsql security definer set search_path = '' as $f$
begin
  perform pg_temp.mk(p_rows ->> 'key', p_rows ->> 'cls', p_rows ->> 'room', (p_rows ->> 'st')::time, (p_rows ->> 'en')::time);
  return jsonb_build_object('gate', current_setting('hmt.import_gate', true));
end $f$;
select is(pg_temp.err($$select app.import_training_records('BUOI', '{"key":"g2gate","cls":"g2","room":"P1082A","st":"18:00","en":"19:30"}'::jsonb, true)$$),
          'KHONG_LOI', 'Nạp lẻ tab Buổi qua hàm cổng: phòng sai không chặn');
select is(pg_temp.err($$select app.import_records('LOP', '{"key":"g2gate2","cls":"g2","room":"P1082A","st":"18:10","en":"19:20"}'::jsonb, true)$$),
          'KHONG_LOI', 'Nạp lẻ qua import_records: phòng sai không chặn');
select is((app.import_training_records('BUOI', '{"key":"g2gate3","cls":"g2","room":"P1082A","st":"18:20","en":"19:10"}'::jsonb, true)) ->> 'gate',
          'on', 'Trong lúc nạp, cờ hmt.import_gate bật');
select is(coalesce(current_setting('hmt.import_gate', true), ''), '', 'Hàm cổng xong thì trả cờ về giá trị cũ');
select is(pg_temp.try('g2hand', 'g2', 'P1082A', '18:00', '19:30'), 'HMT_PHONG_TRUNG_LOP_NHOM', 'Chặn: lưu tay ngay sau lần nạp lẻ (cùng giao dịch) vẫn bị chặn');
select is(pg_temp.err(format('update app.class_session set status_code = %L where id = %L', 'DA_CHOT', (select id from se where key = 'g2old'))),
          'KHONG_LOI', 'Buổi cũ đã sai: đổi trạng thái giữa các trạng thái sống không bị khoá');
select ok((select jsonb_array_length(app.class_clash_warnings((select id from cl where key = 'g2'))) >= 1),
          'Buổi cũ sai vẫn được báo ở cảnh báo của lớp');

-- ================= Cảnh báo lớp không còn báo nhầm hai lớp riêng chung phòng =================
select is(app.class_clash_warnings((select id from cl where key = 'r1')), '[]'::jsonb,
          'Hai lớp riêng chung phòng trong mức: không cảnh báo trùng phòng (trước đây báo nhầm)');

-- ================= Hàm xem trước khi dời (session_move_check) =================
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');
set local role authenticated;
select is(jsonb_array_length(app.session_move_check((select id from se where key = 'g2b'), app.vn_today() + 70, '18:30', '19:00', -- allow-number: ngày giả
                                                    (select id from app.room where code = 'P1082A')) -> 'room_clash'), 1,
          'Xem trước khi dời: báo câu chặn trùng lớp nhóm');
select is(app.session_move_check((select id from se where key = 'r3a'), app.vn_today() + 70, '22:00', '23:00', -- allow-number: ngày giả
                                 (select id from app.room where code = 'P1082A')) -> 'room_clash', '[]'::jsonb,
          'Xem trước khi dời: lớp riêng trong mức không bị báo trùng phòng');
reset role;

-- ================= Nhắc sĩ số quá số chỗ (d) =================
select is(app.room_capacity_note((select id from app.room where code = 'P1082A'), (select id from cl where key = 'g1')), null,
          'Phòng chưa khai số chỗ: không nhắc');
update app.room set capacity = 1 where code = 'P1082A';
select is(app.room_capacity_note((select id from app.room where code = 'P1082A'), (select id from cl where key = 'g1')), null,
          'Lớp chưa có học sinh (không đông hơn số chỗ): không nhắc');

-- ================= Quyền =================
select ok(not has_function_privilege('authenticated', 'app.room_rule_violation(uuid, date, time, time, uuid, uuid)', 'execute'),
          'Chặn: hàm luật phòng không cấp cho người dùng');
select ok(not has_function_privilege('authenticated', 'app.room_capacity_note(uuid, uuid)', 'execute'), 'Chặn: hàm nhắc sĩ số không cấp cho người dùng');

select ok(has_function_privilege('authenticated', 'app.import_records(text, jsonb, boolean, text)', 'execute')
           and has_function_privilege('authenticated', 'app.import_training_records(text, jsonb, boolean, text)', 'execute'),
          'Hàm cổng nạp vẫn cấp cho người đăng nhập');
select ok(not has_function_privilege('anon', 'app.import_records(text, jsonb, boolean, text)', 'execute'), 'Chặn: khách không gọi được hàm cổng nạp');

select * from finish();
rollback;
