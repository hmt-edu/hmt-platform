-- Migration 992: khung chương trình Ngừng chỉ xem ở máy chủ (app.save_curriculum_lesson, app.reorder_curriculum_lessons; Soi UX Đào tạo dòng 87). Dữ liệu giả.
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
create temp table u (key text primary key, id uuid not null default gen_random_uuid());
insert into u (key) values ('admin'), ('cskh5'), ('qlcs5');
grant select on u to authenticated;
create function pg_temp.uid(p_key text) returns uuid language sql stable as $$ select id from u where key = p_key $$;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@kc992.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@kc992.hoamatoan.invalid', (select id from app.branch where code = 'CS5'), false from u;
insert into app.user_role (user_id, role_code)
select id, case when key = 'admin' then 'ADMIN' when key like 'cskh%' then 'CSKH' else 'BRANCH_MANAGER' end from u;
update app.user_role set is_active = false where role_code = 'ADMIN' and is_active and user_id not in (select id from u);
grant execute on all functions in schema pg_temp to public;

set local role authenticated;
create temp table f1 (j jsonb);
create temp table f2 (j jsonb);
grant all on f1, f2 to public;

create function pg_temp.fid() returns uuid language sql stable as $$ select (j ->> 'id')::uuid from f1 $$;
create function pg_temp.lid(p_code text) returns uuid language sql stable security definer as $$ select id from app.curriculum_lesson where code = p_code $$;
grant execute on all functions in schema pg_temp to public;

select pg_temp.claims(pg_temp.uid('admin'), 'aal2');
insert into f1 select app.create_curriculum_frame('VAN', 'K04', 'CB', '2627');
select app.save_curriculum_lesson(pg_temp.fid(), null, 'Bài một giả 992', null);
select app.save_curriculum_lesson(pg_temp.fid(), null, 'Bài hai giả 992', null);

-- Khung Đang dùng: sửa, đổi thứ tự được.
select is(pg_temp.err($$select app.save_curriculum_lesson(pg_temp.fid(), pg_temp.lid('VAN-K04-CB-2627-B01'), 'Bài một sửa', null)$$), null, '992: khung Đang dùng sửa bài được');
select is(pg_temp.err($$select app.reorder_curriculum_lessons(pg_temp.fid(), array[pg_temp.lid('VAN-K04-CB-2627-B02'), pg_temp.lid('VAN-K04-CB-2627-B01')])$$), null, '992: khung Đang dùng đổi thứ tự được');

-- Ngừng khung: chặn thêm, sửa, đổi thứ tự.
select app.set_curriculum_frame_active(pg_temp.fid(), false);
select is(pg_temp.err($$select app.save_curriculum_lesson(pg_temp.fid(), null, 'Bài ba giả 992', null)$$), 'HMT_KHUNG_NGUNG', '992: chặn: khung Ngừng không thêm bài');
select is(pg_temp.err($$select app.save_curriculum_lesson(pg_temp.fid(), pg_temp.lid('VAN-K04-CB-2627-B01'), 'Sửa khi ngừng', null)$$), 'HMT_KHUNG_NGUNG', '992: chặn: khung Ngừng không sửa bài');
select is(pg_temp.err($$select app.reorder_curriculum_lessons(pg_temp.fid(), array[pg_temp.lid('VAN-K04-CB-2627-B01'), pg_temp.lid('VAN-K04-CB-2627-B02')])$$), 'HMT_KHUNG_NGUNG', '992: chặn: khung Ngừng không đổi thứ tự');
select is((select count(*)::int from app.curriculum_lesson where frame_id = pg_temp.fid()), 2, '992: bị chặn thì không thêm bài nào');
select is((select title from app.curriculum_lesson where id = pg_temp.lid('VAN-K04-CB-2627-B01')), 'Bài một sửa', '992: bị chặn thì tên bài giữ nguyên');

-- Dùng lại khung thì sửa tiếp được.
select app.set_curriculum_frame_active(pg_temp.fid(), true);
select is(pg_temp.err($$select app.save_curriculum_lesson(pg_temp.fid(), null, 'Bài ba giả 992', null)$$), null, '992: Dùng lại khung thì thêm bài được');

-- Quyền giữ như cũ: người chỉ xem vẫn bị chặn quyền trước.
select pg_temp.claims(pg_temp.uid('qlcs5'), 'aal1');
select is(pg_temp.err($$select app.save_curriculum_lesson(pg_temp.fid(), null, 'Trái quyền', null)$$), 'HMT_KHONG_CO_QUYEN', '992: chặn: Trưởng cơ sở chỉ xem, không thêm bài');

select * from finish();
rollback;
