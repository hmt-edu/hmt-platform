-- Mig 775 (Gói 2): màn ĐỌC lớp theo «lớp riêng cũng chia Cơ bản/Nâng cao» (mig 771). list_classes và class_group_counts lọc «Phân loại»
-- theo cấp thật, giữ giá trị cũ LR, thêm lọc «Hình thức tổ chức»; teacher_class_overview trả tên cấp của lớp riêng. Dữ liệu giả.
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
grant execute on all functions in schema pg_temp to public;

create temp table u (key text primary key, id uuid not null default gen_random_uuid());
insert into u (key) values ('admin'), ('bm1'), ('gv1');
grant select on u to authenticated;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@d775.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@d775.hoamatoan.invalid', (select id from app.branch where code = 'CS1'), false from u;
insert into app.user_role (user_id, role_code)
select u.id, v.role from u join (values ('admin', 'ADMIN'), ('bm1', 'BRANCH_MANAGER'), ('gv1', 'TEACHER')) as v (key, role) on v.key = u.key;
update app.user_role set is_active = false where role_code = 'ADMIN' and is_active and user_id not in (select id from u);
select pg_temp.sudo($$insert into app.feature_flag (module_code, branch_id, enabled) select 'VAN_HANH_LOP', id, true from app.branch where code in ('CS1', 'CS5')
  on conflict (module_code, branch_id) do update set enabled = true$$);
create function pg_temp.uid(p_key text) returns uuid language sql stable as $$ select id from u where key = p_key $$;
create function pg_temp.cs(p_code text) returns uuid language sql stable security definer as $$ select id from app.branch where code = p_code $$;
create function pg_temp.first() returns date language sql stable as $$ select (date_trunc('week', current_date) + interval '14 days')::date $$;
create temp table cl (key text primary key, id uuid);
grant all on cl to public;
create function pg_temp.c(p_key text) returns uuid language sql stable as $$ select id from cl where key = p_key $$;
-- Lớp Toán K08 ở CS1 do gv1 dạy; p_type CB/NC là lớp chung, LR là lớp riêng (cấp ở p_private).
create function pg_temp.mk(p_key text, p_type text, p_private text) returns void language plpgsql as $$
declare v jsonb;
begin
  v := app.create_class(jsonb_build_object('branch_id', pg_temp.cs('CS1'), 'year_code', '2627', 'subject_code', 'TOAN', 'grade_code', 'K08',
    'class_type_code', p_type, 'level_code', case when p_type = 'LR' then null else 'A' end, 'private_type_code', p_private,
    'max_students', 0, 'start_date', pg_temp.first(), 'total_sessions', 4, 'legacy_ref', 'd775moc',
    'slots', jsonb_build_array(jsonb_build_object('weekday', 1, 'start_time', '18:00', 'end_time', '19:30', 'repeat_weeks', 1,
                                                  'first_date', pg_temp.first(), 'teacher_id', pg_temp.uid('gv1')))));
  insert into cl values (p_key, (v ->> 'id')::uuid);
end $$;
-- Các lớp giả của bài khớp bộ lọc (tìm theo mã cũ riêng của bài «d775moc», cộng bộ lọc thêm), xếp theo khoá.
create function pg_temp.hit(p jsonb) returns text language sql as $$
  select coalesce(string_agg(cl.key, ',' order by cl.key), '') from cl
   where cl.id in (select (r ->> 'id')::uuid from jsonb_array_elements(app.list_classes(
           p || jsonb_build_object('search', 'd775moc'), 'code_asc', 100, 0) -> 'rows') r) $$;
create function pg_temp.line(p_key text) returns jsonb language sql as $$
  select r from jsonb_array_elements(app.list_classes('{"search": "d775moc"}'::jsonb, 'code_asc', 100, 0) -> 'rows') r
   where (r ->> 'id')::uuid = pg_temp.c(p_key) $$;
create function pg_temp.total(p jsonb) returns integer language sql as $$
  select (app.list_classes(p || jsonb_build_object('branch_id', pg_temp.cs('CS1')), 'code_asc', 1, 0) ->> 'total')::int $$;
create function pg_temp.grp(p_key text) returns integer language sql as $$
  select coalesce((select (g ->> 'count')::int from jsonb_array_elements(app.class_group_counts(jsonb_build_object('branch_id', pg_temp.cs('CS1')),
                                                                                                array['type']) -> 'groups') g
                    where g ->> 'k1' = p_key), 0) $$;
-- Số nhóm «Phân loại» có số đếm khác số lớp khi mở nhóm (lọc thêm class_type_code = khoá nhóm), Ra soát 20:16.
create function pg_temp.lech(p jsonb) returns integer language sql as $$
  select count(*)::int from jsonb_array_elements(app.class_group_counts(p, array['type']) -> 'groups') g
   where (g ->> 'count')::int <> (app.list_classes(p || jsonb_build_object('class_type_code', g ->> 'k1'), 'code_asc', 1, 0) ->> 'total')::int $$;
grant execute on all functions in schema pg_temp to public;

set local role authenticated;
select pg_temp.claims(pg_temp.uid('bm1'), 'aal1');
select pg_temp.mk('cb', 'CB', null);
select pg_temp.mk('nc', 'NC', null);
select pg_temp.mk('rcb', 'LR', 'CB');
select pg_temp.mk('rnc', 'LR', 'NC');
select pg_temp.mk('rtrong', 'LR', null);
-- Mig 1115 C4: Trưởng cơ sở tạo lớp thì mã cũ để trống; ghi thẳng mã riêng của bài để tìm (mã thật do Quản trị, hàm nạp ghi).
select pg_temp.sudo($$update app.class set legacy_ref = 'd775moc' where id in (select id from cl)$$);

-- ================= list_classes =================
select is(pg_temp.hit('{}'), 'cb,nc,rcb,rnc,rtrong', 'Không lọc thêm: thấy đủ 5 lớp giả (tìm theo mã cũ)');
select is(pg_temp.hit('{"class_type_code": "CB"}'), 'cb,rcb', 'Phân loại Cơ bản: lớp chung Cơ bản và lớp riêng Cơ bản');
select is(pg_temp.hit('{"class_type_code": "NC"}'), 'nc,rnc', 'Phân loại Nâng cao: lớp chung Nâng cao và lớp riêng Nâng cao');
select is(pg_temp.hit('{"class_type_code": "LR"}'), 'rcb,rnc,rtrong', 'Giá trị cũ Lớp riêng (Favorites đã lưu) vẫn lọc mọi lớp riêng');
select is(pg_temp.hit('{"org_code": "RIENG"}'), 'rcb,rnc,rtrong', 'Hình thức tổ chức Lớp riêng');
select is(pg_temp.hit('{"org_code": "CHUNG"}'), 'cb,nc', 'Hình thức tổ chức Lớp chung');
select is(pg_temp.hit('{"org_code": "RIENG", "class_type_code": "NC"}'), 'rnc', 'Lớp riêng và Nâng cao');
select is(pg_temp.err($$select app.list_classes('{"org_code": "XX"}'::jsonb)$$), 'HMT_THAM_SO_SAI', 'Chặn: hình thức tổ chức lạ');
select is(pg_temp.line('rnc') ->> 'private_type_code', 'NC', 'Dòng lớp riêng trả mã cấp');
select is(pg_temp.line('rnc') ->> 'private_type_name', 'Nâng cao', 'Dòng lớp riêng trả tên cấp');
select is(pg_temp.line('rnc') ->> 'class_type_code', 'LR', 'Dòng lớp riêng giữ class_type_code LR như cũ');
select is(pg_temp.line('nc') ->> 'private_type_code', null, 'Lớp chung không có mã cấp lớp riêng');

-- ================= class_group_counts: cùng bộ lọc, nhóm theo cấp thật =================
select is(pg_temp.grp('NC'), pg_temp.total('{"class_type_code": "NC"}'), 'Nhóm Nâng cao đếm đúng bằng số lớp khi lọc Nâng cao (mở nhóm ra đủ lớp)');
select is(pg_temp.grp('CB'), pg_temp.total('{"class_type_code": "CB"}'), 'Nhóm Cơ bản đếm đúng bằng số lớp khi lọc Cơ bản');
select is(pg_temp.hit('{"class_type_code": "LR_CHUA_CAP"}'), 'rtrong', 'Lọc nhóm lá lớp riêng chưa có cấp: chỉ lớp riêng chưa có cấp');
-- Mọi nhóm «Phân loại» (cả lớp riêng chưa có cấp): số đếm bằng số lớp khi mở nhóm, kể cả khi đang lọc thêm.
select is((select string_agg((g ->> 'k1') || '=' || (g ->> 'count'), ',' order by g ->> 'k1')
             from jsonb_array_elements(app.class_group_counts('{"search": "d775moc"}'::jsonb, array['type']) -> 'groups') g),
          'CB=2,LR_CHUA_CAP=1,NC=2', 'Nhóm Phân loại của 5 lớp giả: Cơ bản 2, Nâng cao 2, lớp riêng chưa có cấp 1');
select is((select g ->> 'l1' from jsonb_array_elements(app.class_group_counts('{"search": "d775moc"}'::jsonb, array['type']) -> 'groups') g
            where g ->> 'k1' = 'LR_CHUA_CAP'), 'Lớp riêng chưa chọn Cơ bản/Nâng cao', 'Nhóm lớp riêng chưa có cấp có nhãn');
select is(pg_temp.lech('{"search": "d775moc"}'), 0, 'Mọi nhóm: số đếm bằng số lớp khi mở nhóm');
select is(pg_temp.lech('{"search": "d775moc", "org_code": "RIENG"}'), 0, 'Mọi nhóm khi lọc Lớp riêng: số đếm bằng số lớp khi mở nhóm');
select is(pg_temp.lech(jsonb_build_object('branch_id', pg_temp.cs('CS1'))), 0, 'Mọi nhóm cả cơ sở: số đếm bằng số lớp khi mở nhóm');
select is((app.class_group_counts(jsonb_build_object('branch_id', pg_temp.cs('CS1'), 'org_code', 'RIENG', 'subject_code', 'TOAN', 'grade_code', 'K08'),
                                  array['type']) ->> 'total')::int,
          pg_temp.total('{"org_code": "RIENG", "subject_code": "TOAN", "grade_code": "K08"}'), 'Đếm nhóm nhận lọc hình thức tổ chức như danh sách');
select is(pg_temp.err($$select app.class_group_counts('{"org_code": "XX"}'::jsonb, array['type'])$$), 'HMT_THAM_SO_SAI',
          'Chặn: hình thức tổ chức lạ khi đếm nhóm');

-- ================= teacher_class_overview: tên cấp của lớp riêng =================
select pg_temp.claims(pg_temp.uid('gv1'), 'aal1');
select is(app.teacher_class_overview(pg_temp.c('rnc')) #>> '{class,private_type_name}', 'Nâng cao', 'GV: lớp riêng Nâng cao trả tên cấp');
select is(app.teacher_class_overview(pg_temp.c('rnc')) #>> '{class,class_type_name}', 'Lớp riêng', 'GV: vẫn trả Lớp riêng như cũ');
select is(app.teacher_class_overview(pg_temp.c('cb')) #>> '{class,private_type_name}', null, 'GV: lớp chung không có tên cấp lớp riêng');
select ok((app.teacher_class_overview(pg_temp.c('rnc')) -> 'class') ?& array['start_date', 'state'],
          'GV: vẫn giữ ngày khai giảng và trạng thái lớp (bản 766, Tester 20:17)');
select ok(regexp_replace(app.teacher_class_overview(pg_temp.c('rnc'))::text, '[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}', '', 'gi')
          !~* 'phone|parent|phu_huynh|tuition|hoc_phi|price', 'R-GV-13: hồ sơ lớp của GV không có SĐT, phụ huynh, học phí');

select * from finish();
rollback;
