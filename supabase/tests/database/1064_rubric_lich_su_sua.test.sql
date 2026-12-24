-- Lịch sử sửa rubric nhận xét (migration 1064, Soi UX Đào tạo dòng 96): «Sửa lần cuối» và hộp Lịch sử thay đổi đọc từ nhật ký.
-- Dữ liệu giả, chạy trong giao dịch rồi rollback.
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
create function pg_temp.uid(p_key text) returns uuid language plpgsql stable as $$ begin return (select id from pg_temp.u where key = p_key); end $$;
grant execute on all functions in schema pg_temp to public;

create temp table u (key text primary key, id uuid not null default gen_random_uuid());
insert into u (key) values ('admin'), ('hs');
grant select on u to authenticated;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@p1064.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@p1064.hoamatoan.invalid', (select id from app.branch where code = 'CS1'), false from u;
insert into app.user_role (user_id, role_code) values (pg_temp.uid('admin'), 'ADMIN');

create temp table v (id uuid, criterion uuid);
grant all on v to public;

set local role authenticated;
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');
-- Tạo phiên bản mới (chép mô tả từ bản đang dùng), rồi sửa một mô tả mức 3.
insert into v (id) values ((app.create_rubric_version('CHUNG', 'Bản thử lịch sử 1064'))::uuid);
update v set criterion = (select d.criterion_id from app.review_level_desc d where d.version_id = v.id and d.level = 3 limit 1);
select app.update_review_level_descs((select id from v),
  jsonb_build_array(jsonb_build_object('criterion_id', (select criterion from v), 'level', 3, 'description', 'Mô tả thử 1064 đã sửa')));

-- ---- Nội dung lịch sử ----
select is((app.list_rubric_history((select id from v)) ->> 'total')::int, 2, 'Lịch sử gồm lần tạo phiên bản và một lần sửa mô tả (không gồm dòng chép)');
select is(app.list_rubric_history((select id from v)) -> 'rows' -> 0 ->> 'kind', 'SUA', 'Mới nhất trước: lần sửa mô tả đứng đầu');
select is(app.list_rubric_history((select id from v)) -> 'rows' -> 0 ->> 'new', 'Mô tả thử 1064 đã sửa', 'Lần sửa ghi mô tả mới');
select ok(app.list_rubric_history((select id from v)) -> 'rows' -> 0 ->> 'old' is not null, 'Lần sửa ghi mô tả cũ');
select is((app.list_rubric_history((select id from v)) -> 'rows' -> 0 ->> 'level')::int, 3, 'Lần sửa ghi mức');
select is(app.list_rubric_history((select id from v)) -> 'rows' -> 1 ->> 'kind', 'TAO', 'Dòng cuối là lần tạo phiên bản');
select is(app.list_rubric_history((select id from v)) -> 'last' ->> 'actor_name', 'Giả admin', 'Sửa lần cuối ghi người sửa');
select is((select count(*)::int from jsonb_array_elements(app.list_rubric_history((select id from v), 1, 0) -> 'rows')), 1, 'Phân trang: một dòng mỗi trang');
select is(app.list_rubric_history((select id from v), 1, 1) -> 'rows' -> 0 ->> 'kind', 'TAO', 'Phân trang: trang sau là lần tạo');

-- ---- Bị chặn ----
select is(pg_temp.err(format('select app.list_rubric_history(%L)', gen_random_uuid())), 'HMT_KHONG_TIM_THAY', 'Phiên bản không có thật thì báo không tìm thấy');
select pg_temp.claims(pg_temp.uid('hs'), 'aal1');
select is(pg_temp.err(format('select app.list_rubric_history(%L)', (select id from v))), 'HMT_KHONG_CO_QUYEN', 'Không phải quản trị viên thì chặn');

select * from finish();
rollback;
