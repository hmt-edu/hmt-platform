-- A-1205-03 (migration 790): app.preview_task_route, đường duyệt thật của phiếu nghiệp vụ trước khi tạo (cấp, vai, tên người duyệt dự kiến); chỉ đọc. Dữ liệu giả.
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

create temp table u (key text primary key, id uuid not null default gen_random_uuid());
insert into u (key) values ('admin'), ('cskh5'), ('cskh1'), ('gv5'), ('qlcs5'), ('ke');
grant select on u to authenticated;
create function pg_temp.uid(p_key text) returns uuid language sql stable as $$ select id from u where key = p_key $$;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@as.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@as.hoamatoan.invalid',
       (select id from app.branch where code = case when u.key in ('cskh1', 'ke') then 'CS1' else 'CS5' end), false from u;
insert into app.user_role (user_id, role_code)
select id, case when key = 'admin' then 'ADMIN' when key like 'cskh%' then 'CSKH' when key = 'ke' then 'ACCOUNTANT' when key like 'gv%' then 'TEACHER' else 'BRANCH_MANAGER' end from u;
update app.user_role set is_active = false where role_code = 'ADMIN' and is_active and user_id not in (select id from u);
select pg_temp.sudo($$insert into app.parent (code, full_name, phone, branch_id) values ('PHAS501', 'Phụ huynh giả ticket', '0900002001', (select id from app.branch where code = 'CS5'))$$);
select pg_temp.sudo($$insert into app.student (code, parent_id, full_name, birth_year, branch_id)
  values ('HSAS501', (select id from app.parent where code = 'PHAS501'), 'Học sinh giả ticket', 2013, (select id from app.branch where code = 'CS5'))$$);
grant execute on all functions in schema pg_temp to public;

create function pg_temp.mk(p_type text, p_cat text, p_extra jsonb default '{}'::jsonb) returns jsonb language sql as $$
  select jsonb_build_object('ticket_type', p_type, 'branch_id', (select id from app.branch where code = 'CS5'), 'title', 'Tiêu đề giả', 'description', 'Mô tả giả',
    'channel_code', 'GOI_DIEN', 'category_code', p_cat, 'parent_id', (select id from app.parent where code = 'PHAS501')) || p_extra $$;
grant execute on function pg_temp.mk(text, text, jsonb) to public;

select pg_temp.sudo($$insert into app.feature_flag (module_code, branch_id, enabled) select 'AFTERSALE', id, true from app.branch where code in ('CS5', 'CS1')
  on conflict (module_code, branch_id) do update set enabled = true$$);
-- Mỗi ticket dựng ở cơ sở CS5 bằng CSKH của CS5; mỗi nhóm con quyết định loại phiếu (R-V2-24).
set local role authenticated;
select pg_temp.claims(pg_temp.uid('cskh5'), 'aal1');
create temp table tk (key text primary key, id uuid);
grant all on tk to public;
create function pg_temp.mkt(p_key text, p_cat text) returns void language plpgsql as $$
begin
  insert into tk values (p_key, ((app.create_ticket(pg_temp.mk(case when p_cat like 'KN%' then 'KN' else 'DN' end, p_cat,
    jsonb_build_object('student_id', (select id from app.student where code = 'HSAS501'))))) ->> 'id')::uuid);
end $$;
grant execute on function pg_temp.mkt(text, text) to public;
create function pg_temp.tk(p_key text) returns uuid language sql stable as $$ select id from tk where key = p_key $$;
grant execute on function pg_temp.tk(text) to public;
select pg_temp.mkt('hoso', 'DN_04_01');
select pg_temp.mkt('dung', 'DN_01_06');
select pg_temp.mkt('lop', 'DN_01_03');
select pg_temp.mkt('khieunai', 'KN_02_02');
create function pg_temp.steps(p_key text, p_dest uuid default null) returns text language sql stable as $$
  select string_agg(s ->> 'role', '>' order by (s ->> 'level')::int) from jsonb_array_elements(app.preview_task_route(pg_temp.tk(p_key), p_dest) -> 'steps') s $$;
create function pg_temp.step(p_key text, p_n int, p_field text, p_dest uuid default null) returns text language sql stable as $$
  select app.preview_task_route(pg_temp.tk(p_key), p_dest) -> 'steps' -> (p_n - 1) ->> p_field $$;
grant execute on function pg_temp.steps(text, uuid), pg_temp.step(text, int, text, uuid) to public;

-- ---------- Đường duyệt đọc từ cấu hình thật ----------
select is(pg_temp.steps('hoso'), 'QUAN_LY_CO_SO', 'Đường duyệt: Cập nhật hồ sơ chỉ một cấp Quản lý cơ sở (cấu hình gốc)');
select is(app.preview_task_route(pg_temp.tk('hoso')) ->> 'task_type', 'CAP_NHAT_HO_SO', 'Đường duyệt: loại phiếu theo nhóm con của ticket');
select is(pg_temp.steps('dung'), 'QUAN_LY_CO_SO>KE_TOAN', 'Đường duyệt: Dừng học hai cấp Quản lý cơ sở rồi Kế toán');
select is(pg_temp.step('dung', 1, 'branch_name'), (select name from app.branch where code = 'CS5'), 'Đường duyệt: cấp Quản lý cơ sở ghi tên cơ sở của ticket');
select ok(pg_temp.step('dung', 1, 'approver') like '%qlcs5%', 'Đường duyệt: tên Quản lý cơ sở của đúng cơ sở ticket');
select ok(pg_temp.step('dung', 2, 'approver') like '%Giả ke%', 'Đường duyệt: tên Kế toán dự kiến');
select is(pg_temp.step('dung', 2, 'branch_name'), null, 'Đường duyệt: Kế toán không gắn cơ sở');
select is(app.preview_task_route(pg_temp.tk('khieunai')), null, 'Đường duyệt: nhóm con không dùng phiếu thì không có đường duyệt');
select is(pg_temp.steps('lop'), 'QUAN_LY_CO_SO', 'Đường duyệt: Chuyển lớp cùng cơ sở một cấp');
select is(pg_temp.steps('lop', (select id from app.branch where code = 'CS1')), 'QUAN_LY_CO_SO>QUAN_LY_CO_SO_DICH', 'Đường duyệt: Chuyển cơ sở hai cấp, cơ sở đi rồi cơ sở đến');
select is(pg_temp.step('lop', 2, 'branch_name', (select id from app.branch where code = 'CS1')), (select name from app.branch where code = 'CS1'), 'Đường duyệt: cấp thứ hai ghi tên cơ sở đến');
select is(pg_temp.steps('lop', (select id from app.branch where code = 'CS5')), 'QUAN_LY_CO_SO', 'Đường duyệt: cơ sở đích trùng cơ sở ticket thì vẫn là Chuyển lớp cùng cơ sở');
select is(pg_temp.step('hoso', 1, 'approver') is not null, true, 'Đường duyệt: có người duyệt thì ghi tên');

-- Admin đổi cấp duyệt (QT-15) thì đường duyệt đổi theo, không còn câu cứng trong giao diện.
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');
select app.save_ticket_task_rule('DUNG_HOC', array['KE_TOAN'], (now() at time zone 'Asia/Ho_Chi_Minh')::date);
select pg_temp.claims(pg_temp.uid('cskh5'), 'aal1');
select is(pg_temp.steps('dung'), 'KE_TOAN', 'Đường duyệt: Admin đổi cấu hình hôm nay thì xem trước theo cấu hình mới');

-- ---------- Chặn ----------
select is(pg_temp.err($$select app.preview_task_route(gen_random_uuid())$$), 'HMT_KHONG_TIM_THAY', 'Đường duyệt chặn: ticket không có');
select pg_temp.claims(pg_temp.uid('cskh1'), 'aal1');
select is(pg_temp.err(format($$select app.preview_task_route(%L)$$, pg_temp.tk('hoso'))), 'HMT_KHONG_CO_QUYEN', 'Đường duyệt chặn: CSKH cơ sở khác không xem đường duyệt của ticket');
select pg_temp.claims(pg_temp.uid('gv5'), 'aal1');
select is(pg_temp.err(format($$select app.preview_task_route(%L)$$, pg_temp.tk('hoso'))), 'HMT_KHONG_CO_QUYEN', 'Đường duyệt chặn: giáo viên không có quyền Sửa ticket');
select is(has_function_privilege('anon', 'app.preview_task_route(uuid, uuid)', 'execute'), false, 'Đường duyệt chặn: người chưa đăng nhập không gọi được');
select is(has_function_privilege('authenticated', 'app.preview_task_route(uuid, uuid)', 'execute'), true, 'Đường duyệt: người đăng nhập gọi được, quyền kiểm bên trong');

select * from finish();
rollback;
