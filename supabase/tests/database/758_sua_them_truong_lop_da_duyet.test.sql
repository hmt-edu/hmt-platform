-- A-30-24 (migration 758): sửa thêm trường ở lớp Đã duyệt, đổi nhóm lớp. Dữ liệu giả.
-- Luật: R-LOP-02 (trường được mở, trường vẫn khoá), R-LOP-07 (không xoá trống khung ở lớp chung), R-LOP-14 (điều kiện nhóm). Mỗi luật có ca đúng và ca chặn.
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

-- ---------- Người dùng giả ----------
create temp table u (key text primary key, id uuid not null default gen_random_uuid());
insert into u (key) values ('admin'), ('bm1'), ('bm5'), ('sales1');
grant select on u to authenticated;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@l758.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@l758.hoamatoan.invalid', (select id from app.branch where code = v.cs), false
  from u join (values ('admin', 'CS1'), ('bm1', 'CS1'), ('bm5', 'CS5'), ('sales1', 'CS1')) as v (key, cs) on v.key = u.key;
insert into app.user_role (user_id, role_code)
select u.id, v.role from u join (values ('admin', 'ADMIN'), ('bm1', 'BRANCH_MANAGER'), ('bm5', 'BRANCH_MANAGER'), ('sales1', 'SALES')) as v (key, role) on v.key = u.key;
update app.user_role set is_active = false where role_code = 'ADMIN' and is_active and user_id not in (select id from u);
select pg_temp.sudo($$insert into app.feature_flag (module_code, branch_id, enabled) select 'VAN_HANH_LOP', id, true from app.branch where code in ('CS1', 'CS5')
  on conflict (module_code, branch_id) do update set enabled = true$$);
create function pg_temp.uid(p_key text) returns uuid language sql stable as $$ select id from u where key = p_key $$;
create function pg_temp.cs(p_code text) returns uuid language sql stable security definer as $$ select id from app.branch where code = p_code $$;
create function pg_temp.slot(p_wd int, p_first date) returns jsonb language sql stable as $$
  select jsonb_build_object('weekday', p_wd, 'start_time', '18:00', 'end_time', '19:30', 'repeat_weeks', 1, 'first_date', p_first) $$;
-- Dữ liệu một lớp: CS1, TOAN K08 CB A, bắt đầu thứ Hai 2027-03-01, 4 buổi, một khung thứ Hai.
create function pg_temp.data(p_extra jsonb default '{}'::jsonb) returns jsonb language sql stable as $$
  select jsonb_build_object('branch_id', pg_temp.cs('CS1'), 'year_code', '2627', 'subject_code', 'TOAN', 'grade_code', 'K08',
    'class_type_code', 'CB', 'level_code', 'A', 'max_students', 15, 'start_date', '2027-03-01', 'total_sessions', 4,
    'slots', jsonb_build_array(pg_temp.slot(1, date '2027-03-01'))) || p_extra $$;
create temp table cl (key text primary key, id uuid);
grant all on cl to public;
create function pg_temp.mk(p_key text, p_data jsonb) returns jsonb language plpgsql as $$
declare v jsonb;
begin
  v := app.create_class(p_data);
  insert into cl values (p_key, (v ->> 'id')::uuid);
  return v;
end $$;
create function pg_temp.c(p_key text) returns uuid language sql stable as $$ select id from cl where key = p_key $$;
grant execute on all functions in schema pg_temp to public;

-- Mig 1012 (R-GV-13): người dùng không còn đọc thẳng cột mã cũ, chữ tìm của học sinh, lớp, ghi danh. Bài này soát kết quả nạp
-- bằng các cột đó nên cấp lại trong giao dịch của bài (rollback là mất). Quyền thật kiểm ở bài 1012.
grant select (legacy_ref, search_text) on app.student, app.class, app.enrollment to authenticated;
set local role authenticated;
select pg_temp.claims(pg_temp.uid('bm1'), 'aal1');
create function pg_temp.dai(p_extra jsonb default '{}'::jsonb) returns jsonb language sql stable as $$
  select pg_temp.data('{"subject_code": "DAI", "curriculum_ref": "KHUNG-GIA-1"}'::jsonb || p_extra) $$;
select pg_temp.mk('a', pg_temp.dai());
select pg_temp.mk('hinh', pg_temp.dai('{"subject_code": "HINH"}'));
select pg_temp.mk('dai2', pg_temp.dai('{"level_code": "B"}'));
select pg_temp.mk('toan', pg_temp.data('{"curriculum_ref": "KHUNG-GIA-1"}'));
select pg_temp.mk('cs_khac_khoi', pg_temp.dai('{"grade_code": "K09"}'));
create temp table g (key text primary key, id uuid);
grant all on g to public;
insert into g values ('g1', app.create_class_group(pg_temp.cs('CS1'), 'K08', 'Nhóm giả 1')),
                     ('g9', app.create_class_group(pg_temp.cs('CS1'), 'K09', 'Nhóm giả khối 9'));
create function pg_temp.gid(p_key text) returns uuid language sql stable as $$ select id from g where key = p_key $$;
create function pg_temp.save(p_key text, p_data jsonb) returns text language sql as $$
  select pg_temp.err(format('select app.save_class_info(%L::uuid, %L::jsonb)', pg_temp.c(p_key), p_data)) $$;
create function pg_temp.col(p_key text, p_col text) returns text language sql security definer as $$
  select to_jsonb(k) ->> p_col from app.class k where k.id = pg_temp.c(p_key) $$;
grant execute on all functions in schema pg_temp to public;

-- ================= Đổi nhóm ở Nháp =================
select is(pg_temp.save('a', jsonb_build_object('group_id', pg_temp.gid('g1'))), null, 'Nháp: gắn lớp đã tạo vào nhóm (R-LOP-14)');
select is(pg_temp.col('a', 'group_id'), pg_temp.gid('g1')::text, 'Nhóm đã lưu');

select pg_temp.sudo($$update app.class set status_code = 'DA_DUYET' where id in (select id from cl)$$);

-- ================= Đã duyệt: từng trường được mở =================
-- Mig 1115 C4 (Chat 19:25): chỉ Quản trị ghi mã cũ của lớp; Trưởng cơ sở gửi thì bỏ qua.
select is(pg_temp.save('a', '{"legacy_ref": "MA-CU-BM"}'), null, 'Mig 1115: Trưởng cơ sở gửi mã cũ, lưu được phần còn lại');
select ok(pg_temp.col('a', 'legacy_ref') is distinct from 'MA-CU-BM', 'Mig 1115: Trưởng cơ sở không ghi được mã cũ của lớp');
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');
select is(pg_temp.save('a', '{"legacy_ref": "MA-CU-GIA"}'), null, 'Đã duyệt: Quản trị sửa được mã lớp cũ');
select is(pg_temp.col('a', 'legacy_ref'), 'MA-CU-GIA', 'Mã lớp cũ đã lưu');
select pg_temp.claims(pg_temp.uid('bm1'), 'aal1');
select is(pg_temp.save('a', '{"curriculum_ref": "KHUNG-GIA-2"}'), null, 'Đã duyệt: đổi được khung chương trình');
select is(pg_temp.col('a', 'curriculum_ref'), 'KHUNG-GIA-2', 'Khung đã lưu');
select is(pg_temp.save('a', '{"start_lesson": "Bài giả 3"}'), null, 'Đã duyệt: sửa được bài bắt đầu');
select is(pg_temp.col('a', 'start_lesson'), 'Bài giả 3', 'Bài bắt đầu đã lưu');
select is(pg_temp.save('a', '{"delivery_mode_code": "ONL"}'), null, 'Đã duyệt: đổi được hình thức học');
select is(pg_temp.col('a', 'delivery_mode_code'), 'ONL', 'Hình thức học đã lưu');
select is(pg_temp.save('hinh', jsonb_build_object('group_id', pg_temp.gid('g1'))), null, 'Đã duyệt: lớp Hình vào cùng nhóm với lớp Đại');
select is(pg_temp.save('hinh', '{"group_id": null}'), null, 'Đã duyệt: bỏ lớp khỏi nhóm');
select is(pg_temp.col('hinh', 'group_id'), null, 'Đã bỏ nhóm');
select is(pg_temp.col('a', 'group_id'), pg_temp.gid('g1')::text, 'Không gửi group_id thì nhóm giữ nguyên');
select is(pg_temp.save('a', jsonb_build_object('group_id', pg_temp.gid('g1'))), null, 'Gửi lại đúng nhóm đang ở thì không báo trùng môn');
select is(pg_temp.col('a', 'status_code'), 'DA_DUYET', 'Sửa trường không đổi trạng thái lớp');
select is((select count(*)::int from app.class_session where class_id = pg_temp.c('a')), 0, 'Sửa trường không sinh hay đổi buổi');

-- Nhật ký: ghi đúng trường đã đổi. Hàm đọc tạo bằng quyền chủ (vai người dùng không đọc thẳng audit_log).
reset role;
create function pg_temp.logged(p_key text, p_field text) returns boolean language sql security definer as $$
  select exists (select from app.audit_log l where l.record_id::text = pg_temp.c(p_key)::text and l.changes ? p_field and l.action ilike 'u%') $$;
grant execute on all functions in schema pg_temp to public;
set local role authenticated;
select ok(pg_temp.logged('a', 'legacy_ref') and pg_temp.logged('a', 'curriculum_ref') and pg_temp.logged('a', 'delivery_mode_code'),
          'Nhật ký ghi các trường đã đổi ở lớp Đã duyệt');
select ok(pg_temp.logged('hinh', 'group_id') and not pg_temp.logged('hinh', 'legacy_ref'), 'Nhật ký chỉ ghi trường đã đổi');

-- ================= Đã duyệt: nhóm sai điều kiện =================
select is(pg_temp.save('dai2', jsonb_build_object('group_id', pg_temp.gid('g1'))), 'HMT_LOP_NHOM_TRUNG_MON', 'Chặn: nhóm đã có lớp cùng môn (R-LOP-14)');
select is(pg_temp.save('toan', jsonb_build_object('group_id', pg_temp.gid('g1'))), 'HMT_LOP_NHOM_SAI', 'Chặn: môn khác Đại, Hình (R-LOP-14)');
select is(pg_temp.save('hinh', jsonb_build_object('group_id', pg_temp.gid('g9'))), 'HMT_LOP_NHOM_SAI', 'Chặn: nhóm khác khối (R-LOP-14)');
select is(pg_temp.save('hinh', jsonb_build_object('group_id', gen_random_uuid())), 'HMT_LOP_NHOM_SAI', 'Chặn: nhóm không tồn tại');

-- ================= Đã duyệt: giá trị sai và từng trường vẫn khoá =================
-- Mig 1061 (Q-158): chặn xoá trống khung chỉ khi tham số class_curriculum_required_enabled bật.
select pg_temp.sudo($$update app.setting_def set value = 'true' where key = 'class_curriculum_required_enabled'$$);
select is(pg_temp.save('a', '{"curriculum_ref": ""}'), 'HMT_LOP_THIEU_KHUNG_CHUONG_TRINH', 'Chặn: lớp chung không xoá trống khung (R-LOP-07)');
select is(pg_temp.save('a', '{"curriculum_ref": null}'), 'HMT_LOP_THIEU_KHUNG_CHUONG_TRINH', 'Chặn: gửi khung trống kiểu null cũng bị chặn');
select pg_temp.sudo($$update app.setting_def set value = 'false' where key = 'class_curriculum_required_enabled'$$);
select is(pg_temp.save('a', '{"curriculum_ref": ""}'), null, 'Q-158: tham số tắt thì lớp chung xoá trống khung được');
select is(pg_temp.col('a', 'curriculum_ref'), null, 'Q-158: khung đã để trống');
select is(pg_temp.save('a', '{"delivery_mode_code": "XYZ"}'), 'HMT_DANH_MUC_KHONG_CO', 'Chặn: hình thức ngoài danh mục');
select is(pg_temp.save('a', jsonb_build_object(x.k, x.val)), 'HMT_LOP_DA_KHOA', 'Chặn: lớp Đã duyệt không sửa ' || x.k)
  from (values ('branch_id', to_jsonb(pg_temp.cs('CS5'))), ('year_code', to_jsonb('2728'::text)), ('subject_code', to_jsonb('HINH'::text)),
               ('grade_code', to_jsonb('K09'::text)), ('class_type_code', to_jsonb('NC'::text)), ('level_code', to_jsonb('B'::text)),
               ('total_sessions', to_jsonb(9)), ('start_date', to_jsonb('2027-04-05'::text))) as x (k, val);
select is(pg_temp.save('a', '{"legacy_ref": "KHONG-LUU", "total_sessions": 9}'), 'HMT_LOP_DA_KHOA', 'Chặn cả gói khi kèm một trường khoá');
select is(pg_temp.col('a', 'legacy_ref'), 'MA-CU-GIA', 'Gói bị chặn không lưu trường nào');

-- ================= Quyền và trạng thái khác =================
select pg_temp.claims(pg_temp.uid('sales1'), 'aal1');
select is(pg_temp.save('a', '{"legacy_ref": "SALE"}'), 'HMT_KHONG_CO_QUYEN', 'Chặn: không có quyền Lớp · Sửa');
select pg_temp.claims(pg_temp.uid('bm5'), 'aal1');
select is(pg_temp.save('a', '{"legacy_ref": "CS-KHAC"}'), 'HMT_KHONG_CO_QUYEN', 'Chặn: quản lý cơ sở khác');
select pg_temp.claims(pg_temp.uid('bm1'), 'aal1');
select pg_temp.sudo($$update app.class set status_code = 'DA_TRINH' where id = pg_temp.c('a')$$);
select is(pg_temp.save('a', '{"legacy_ref": "X"}'), 'HMT_LOP_DA_KHOA', 'Chặn: Đã trình vẫn khoá thông tin');
select pg_temp.sudo($$update app.class set status_code = 'DA_XAC_NHAN' where id = pg_temp.c('a')$$);
select is(pg_temp.save('a', '{"legacy_ref": "X"}'), 'HMT_LOP_DA_KHOA', 'Chặn: Đã xác nhận vẫn khoá thông tin');
select ok(not has_function_privilege('authenticated', 'app.assert_class_group_join(uuid, uuid)', 'execute'), 'Hàm kiểm nhóm là hàm nội bộ');

select * from finish();
rollback;
