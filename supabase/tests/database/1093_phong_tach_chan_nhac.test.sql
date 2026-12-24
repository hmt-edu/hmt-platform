-- Mig 1093 (Chat 16:41 24/12): hàm kiểm phòng tách câu CHẶN (room_block) và câu NHẮC (room_note); lịch tuần tô trùng phòng theo luật mig 1082.
-- Dựng dữ liệu giả như bài 1082 (lớp, phòng giả CS1, buổi ngày xa hôm nay).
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
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@p1093.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@p1093.hoamatoan.invalid', (select id from app.branch where code = 'CS1'), false from u;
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
values ((select id from app.branch where code = 'CS1'), 'P1093A', 'Phòng giả A', 'CA_HAI', 2), -- allow-number: mức lớp riêng của phòng giả
       ((select id from app.branch where code = 'CS1'), 'P1093N', 'Phòng giả N', 'NHOM', null),
       ((select id from app.branch where code = 'CS1'), 'P1093R', 'Phòng giả R', 'RIENG', null);
select is(app.room_private_max((select id from app.room where code = 'P1093A')), 2, 'Dựng phòng giả A mức 2 lớp riêng');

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

-- Buổi giả: g1a (nhóm 18:00–19:30), r1a, r2a (hai lớp riêng chồng giờ, trong mức 2), g2old (nhóm trùng g1a, nạp cũ không bị chặn).
select is(pg_temp.try('g1a', 'g1', 'P1093A', '18:00', '19:30'), 'KHONG_LOI', 'Dựng buổi nhóm g1a');
select is(pg_temp.try('g2b', 'g2', 'P1093A', '19:30', '20:30'), 'KHONG_LOI', 'Dựng buổi nhóm g2b nối tiếp');
select is(pg_temp.try('r1a', 'r1', 'P1093A', '21:00', '22:00'), 'KHONG_LOI', 'Dựng buổi riêng r1a');
select is(pg_temp.try('r2a', 'r2', 'P1093A', '21:30', '22:30'), 'KHONG_LOI', 'Dựng buổi riêng r2a (trong mức)');
select set_config('hmt.import_run', gen_random_uuid()::text, true);
select is(pg_temp.try('g2old', 'g2', 'P1093A', '18:00', '19:30'), 'KHONG_LOI', 'Dựng buổi cũ sai g2old (đang nạp, không chặn)');
select set_config('hmt.import_run', '', true);

select pg_temp.claims(pg_temp.uid('admin'), 'aal2');
set local role authenticated;
-- ================= (1) session_move_check tách chặn, nhắc =================
select is(jsonb_array_length(app.session_move_check((select id from se where key = 'g2b'), app.vn_today() + 70, '18:30', '19:00', -- allow-number: ngày giả
                                                    (select id from app.room where code = 'P1093A')) -> 'room_block'), 1,
          'Dời vào giờ trùng lớp nhóm: room_block có một câu chặn');
select is(app.session_move_check((select id from se where key = 'g2b'), app.vn_today() + 70, '18:30', '19:00', -- allow-number: ngày giả
                                 (select id from app.room where code = 'P1093A')) -> 'room_note', '[]'::jsonb,
          'Phòng chưa khai số chỗ: room_note rỗng');
select is(app.session_move_check((select id from se where key = 'r2a'), app.vn_today() + 70, '21:30', '22:30', -- allow-number: ngày giả
                                 (select id from app.room where code = 'P1093A')) -> 'room_block', '[]'::jsonb,
          'Lớp riêng trong mức: room_block rỗng (không chặn)');
select is(jsonb_array_length(app.session_move_check((select id from se where key = 'g2b'), app.vn_today() + 70, '18:30', '19:00', -- allow-number: ngày giả
                                                    (select id from app.room where code = 'P1093A')) -> 'room_clash'), 1,
          'room_clash vẫn gộp câu chặn và câu nhắc như cũ');
select is(app.session_move_check((select id from se where key = 'g2b'), null, null, null, null) -> 'room_block', '[]'::jsonb,
          'Chưa đủ ngày giờ: room_block rỗng');

-- ================= (2) week_sessions tô trùng phòng theo luật mới =================
create temp table wk as
select x ->> 'session_id' as sid, (x ->> 'room_clash')::boolean as rc
  from jsonb_array_elements(app.week_sessions((select id from app.branch where code = 'CS1'), app.vn_today() + 70, app.vn_today() + 70)) x; -- allow-number: ngày giả
select is((select rc from wk where sid = (select id from se where key = 'r1a')::text), false,
          'Hai lớp riêng chung phòng trong mức: lịch tuần KHÔNG tô trùng phòng (trước đây tô nhầm)');
select is((select rc from wk where sid = (select id from se where key = 'g2old')::text), true,
          'Buổi nhóm trùng giờ lớp nhóm khác cùng phòng: lịch tuần tô trùng phòng');
select is((select rc from wk where sid = (select id from se where key = 'g2b')::text), false,
          'Buổi nối tiếp (chạm mép): không tô');
reset role;

select * from finish();
