-- Migration 1005 (Soi UX Đào tạo dòng 85, CH-05): ô tìm của app.list_curriculum_frames và Group By ở máy chủ (app.curriculum_frame_group_counts).
-- Luật: quyền như danh sách (Cấu hình đào tạo · Xem); bộ lọc cũ giữ nguyên; số nhóm khớp danh sách; trường nhóm cho phép. Dữ liệu giả.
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
insert into u (key) values ('admin'), ('qlcs5'), ('sales5');
grant select on u to authenticated;
create function pg_temp.uid(p_key text) returns uuid language sql stable as $$ select id from u where key = p_key $$;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@kc1005.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@kc1005.hoamatoan.invalid', (select id from app.branch where code = 'CS5'), false from u;
insert into app.user_role (user_id, role_code)
select id, case key when 'admin' then 'ADMIN' when 'qlcs5' then 'BRANCH_MANAGER' else 'SALES' end from u;
update app.user_role set is_active = false where role_code = 'ADMIN' and is_active and user_id not in (select id from u);
grant execute on all functions in schema pg_temp to public;

set local role authenticated;
-- Ba khung giả: Toán K03 CB, Toán K04 CB, Toán K03 NC (2627); ngừng một khung.
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');
select app.create_curriculum_frame('TOAN', 'K03', 'CB', '2627');
select app.create_curriculum_frame('TOAN', 'K04', 'CB', '2627');
select app.create_curriculum_frame('TOAN', 'K03', 'NC', '2627');
select app.set_curriculum_frame_active((select id from app.curriculum_frame where code = 'TOAN-K03-NC-2627'), false);

select pg_temp.claims(pg_temp.uid('qlcs5'), 'aal1');
create temp table base as select (app.list_curriculum_frames() ->> 'total')::int as n;
select is((app.list_curriculum_frames('{"search":"k03-cb"}'::jsonb) -> 'rows' -> 0 ->> 'code'), 'TOAN-K03-CB-2627', '1005: tìm theo mã khung, không phân biệt hoa thường');
select is((app.list_curriculum_frames('{"search":"K04","status":["DANG_DUNG"]}'::jsonb) ->> 'total')::int, 1, '1005: tìm kết hợp bộ lọc trạng thái');
select is((app.list_curriculum_frames(jsonb_build_object('search', 'toan-k03-cb',
             'subject', 'TOAN')) ->> 'total')::int, 1, '1005: tìm không phân biệt hoa thường');
select is((app.list_curriculum_frames(jsonb_build_object('search', app.fold_text((select name from app.catalog_item where catalog_code = 'GRADE' and code = 'K04')),
             'year', '2627')) ->> 'total')::int >= 1, true, '1005: tìm bỏ dấu: tên khối gõ không dấu vẫn khớp');
select is((app.list_curriculum_frames(jsonb_build_object('search', (select name from app.catalog_item where catalog_code = 'GRADE' and code = 'K04'))) ->> 'total')::int >= 1,
          true, '1005: tìm theo tên khối');
select is((app.list_curriculum_frames('{"grade":"K03","level":"CB","year":"2627"}'::jsonb) ->> 'total')::int, 1, '1005: bộ lọc cũ (khối, cấp độ, năm) giữ nguyên');

create temp table g as select app.curriculum_frame_group_counts('{}'::jsonb, array['status']) as r;
select is((select (r ->> 'total')::int from g), (select n from base), '1005: tổng đếm nhóm bằng tổng danh sách');
select is((select (x ->> 'count')::int from g, jsonb_array_elements(r -> 'groups') x where x ->> 'k1' = 'NGUNG'),
          (app.list_curriculum_frames('{"status":["NGUNG"]}'::jsonb) ->> 'total')::int, '1005: nhóm Ngừng khớp danh sách lọc Ngừng');
select is((select x ->> 'l1' from g, jsonb_array_elements(r -> 'groups') x where x ->> 'k1' = 'DANG_DUNG'), 'Đang dùng', '1005: nhãn trạng thái');
select is((select x ->> 'l1' from jsonb_array_elements((app.curriculum_frame_group_counts('{"search":"TOAN-K0"}'::jsonb, array['year'])) -> 'groups') x where x ->> 'k1' = '2627'),
          '2026–2027', '1005: nhãn năm học «2026–2027»');
select is((select count(*)::int from jsonb_array_elements((app.curriculum_frame_group_counts('{"search":"TOAN-K0","year":"2627"}'::jsonb, array['grade', 'level'])) -> 'groups')),
          3, '1005: hai cấp khối › cấp độ: K03 CB, K03 NC, K04 CB');
select is(pg_temp.err($$select app.curriculum_frame_group_counts('{}'::jsonb, array['code'])$$), 'HMT_NHOM_SAI', '1005: chặn: trường nhóm lạ');
select is(pg_temp.err($$select app.curriculum_frame_group_counts('{}'::jsonb, array['grade', 'grade'])$$), 'HMT_NHOM_SAI', '1005: chặn: hai cấp trùng nhau');
select is(pg_temp.err($$select app.curriculum_frame_filtered('{}'::jsonb)$$), '42501', '1005: chặn: hàm lọc nội bộ không gọi thẳng được');

select pg_temp.claims(pg_temp.uid('sales5'), 'aal1');
select is(pg_temp.err($$select app.curriculum_frame_group_counts('{}'::jsonb, array['status'])$$),
          case when app.permission_scope('CONFIG_TRAINING', 'XEM') is null then 'HMT_KHONG_CO_QUYEN' end,
          '1005: quyền đếm nhóm giống quyền xem danh sách');

select * from finish();
rollback;
