-- Mig 890 (Code A, việc 6.1, anh chốt Q-13 17/12): Group By nhiều cấp, nhiều trường cho Lead, Cơ hội, Phiếu Test. Dữ liệu giả.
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
create function pg_temp.lead_data(p_phone text, p_extra jsonb default '{}'::jsonb) returns jsonb language sql as $$
  select jsonb_build_object('parent_name', 'Chị Hình Thức', 'parent_phone', p_phone, 'student_name', 'Em Thử', 'student_birth_year', 2012,
                            'source_type_code', 'MARKETING', 'source_code', 'FACEBOOK_ADS',
                            'channel_code', 'FACEBOOK_ADS_LEAD_FORM') || p_extra $$;
grant execute on all functions in schema pg_temp to public;

create temp table u (key text primary key, id uuid not null default gen_random_uuid());
insert into u (key) values ('admin'), ('sale5'), ('hs');
grant select on u to authenticated;
create function pg_temp.uid(p_key text) returns uuid language sql stable as $$ select id from u where key = p_key $$;
grant execute on function pg_temp.uid(text) to public;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@p890.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@p890.hoamatoan.invalid', (select id from app.branch where code = 'CS5'), false from u;
insert into app.user_role (user_id, role_code) select id, case key when 'admin' then 'ADMIN' when 'sale5' then 'SALES' else 'STUDENT' end from u;
update app.user_role set is_active = false where role_code = 'ADMIN' and is_active and user_id not in (select id from u);
create function pg_temp.lid(p_phone text) returns uuid language sql stable security definer as
  $$ select id from app.lead where parent_phone = p_phone order by code limit 1 $$;
-- Số lá của kết quả theo mọi trường nhóm cùng một lúc (phục vụ kiểm tổng).
create function pg_temp.sum_leaf(p_res jsonb) returns bigint language sql as
  $$ select coalesce(sum((g ->> 'count')::bigint), 0) from jsonb_array_elements(p_res -> 'groups') g $$;
create function pg_temp.sum_top(p_res jsonb) returns bigint language sql as
  $$ select coalesce(sum((n ->> 'count')::bigint), 0) from jsonb_array_elements(p_res -> 'tree') n $$;
grant execute on all functions in schema pg_temp to public;

set local role authenticated;
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');

-- Dữ liệu giả: bốn lead khác nguồn; hai lead thành cơ hội.
select app.create_lead(pg_temp.lead_data('0900890001', '{"study_mode_code": "ONL", "school": "Trường giả A"}'));
select app.create_lead(pg_temp.lead_data('0900890002', '{"study_mode_code": "OFF", "school": "Trường giả B"}'));
select app.create_lead(pg_temp.lead_data('0900890003', '{"source_type_code": "MARKETING", "source_code": "FACEBOOK_ADS", "channel_code": "FACEBOOK_ADS_LEAD_FORM"}'));
select app.create_lead(pg_temp.lead_data('0900890004'));
select pg_temp.sudo($$update app.lead set stage_code = 'C4', substage_code = 'C4C' where stage_code = 'C1' and parent_phone like '09008900%'$$);
select app.create_opportunity(pg_temp.lid('0900890001'));
select app.create_opportunity(pg_temp.lid('0900890002'));

-- ================= Tham số =================
select is(app.get_setting_int('list_group_by_max_levels'), 3::bigint, 'Tham số số cấp tối đa: mặc định 3');

-- ================= Cơ hội: nhiều cấp =================
select is((app.opportunity_group_counts('{"q": "09008900"}'::jsonb, array['stage', 'source_type', 'branch']) ->> 'total')::int, 2, 'Cơ hội 3 cấp: tổng 2');
select is(jsonb_array_length((app.opportunity_group_counts('{"q": "09008900"}'::jsonb, array['stage', 'source_type', 'branch']) -> 'groups' -> 0 -> 'keys')), 3, 'Dòng lá có đủ 3 khoá theo thứ tự truyền vào');
select is(pg_temp.sum_leaf(app.opportunity_group_counts('{"q": "09008900"}'::jsonb, array['stage', 'source_type', 'branch'])), 2::bigint, 'Tổng các lá khớp tổng');
select is(pg_temp.sum_top(app.opportunity_group_counts('{"q": "09008900"}'::jsonb, array['stage', 'source_type', 'branch'])), 2::bigint, 'Tổng nút cấp 1 của cây khớp tổng (đếm ở máy chủ)');
select is(app.opportunity_group_counts('{"q": "09008900"}'::jsonb, array['stage', 'source_type', 'branch']) -> 'tree' -> 0 -> 'children' -> 0 -> 'children' -> 0 -> 'children', '[]'::jsonb, 'Cây: nút cấp 3 là lá, không có con');
select is((select sum((c ->> 'count')::int) from jsonb_array_elements(app.opportunity_group_counts('{"q": "09008900"}'::jsonb, array['stage', 'source_type', 'branch']) -> 'tree' -> 0 -> 'children') c),
          (app.opportunity_group_counts('{"q": "09008900"}'::jsonb, array['stage', 'source_type', 'branch']) -> 'tree' -> 0 ->> 'count')::bigint, 'Cây: số đếm nút cha bằng tổng nút con');
select is(app.opportunity_group_counts('{"q": "09008900"}'::jsonb, array['stage']) -> 'groups' -> 0 ->> 'k2', null, 'Một cấp: k2 trống như cũ');
select is(app.opportunity_group_counts('{"q": "09008900"}'::jsonb, array['stage', 'source_type']) -> 'groups' -> 0 ->> 'l2', (select name from app.catalog_item where catalog_code = 'SOURCE_TYPE' and code = 'MARKETING'), 'Hai cấp: nhãn k2 giữ như cũ');
select is(pg_temp.err($$select app.opportunity_group_counts('{}'::jsonb, array['stage', 'source_type', 'branch', 'owner'])$$), 'HMT_GROUP_BY_QUA_NHIEU_CAP', 'Cơ hội: 4 cấp vượt trần 3: bị chặn');
select is(pg_temp.err($$select app.opportunity_group_counts('{}'::jsonb, array['stage', 'stage'])$$), 'HMT_NHOM_SAI', 'Cơ hội: hai cấp giống nhau: bị chặn');
select is(pg_temp.err($$select app.opportunity_group_counts('{}'::jsonb, array['password'])$$), 'HMT_NHOM_SAI', 'Cơ hội: trường lạ: bị chặn');
select is(pg_temp.err($$select app.opportunity_group_counts('{}'::jsonb, array[]::text[])$$), 'HMT_NHOM_SAI', 'Cơ hội: không chọn trường: bị chặn');

-- Đổi trần sang 4 (tham số): 4 cấp qua được, không viết cứng 3 trong hàm.
select pg_temp.sudo($$update app.setting_def set value = '4' where key = 'list_group_by_max_levels'$$);
select is(pg_temp.err($$select app.opportunity_group_counts('{}'::jsonb, array['stage', 'source_type', 'branch', 'owner'])$$), null, 'Trần đổi sang 4: 4 cấp qua');
select pg_temp.sudo($$update app.setting_def set value = '3' where key = 'list_group_by_max_levels'$$);

-- Cả 14 trường nhóm thẳng + 2 trường ngày đều nhận, cho cơ hội và lead.
select is((select count(*)::int from unnest(array['stage', 'substage', 'source_type', 'source', 'channel', 'study_mode', 'campaign', 'owner', 'supporter', 'branch', 'record_status', 'school', 'student_birth_year', 'need', 'created_at', 'next_appointment_at']) f
            where pg_temp.err(format('select app.opportunity_group_counts(%L::jsonb, array[%L])', '{}', f)) is not null), 0, 'Cơ hội: đủ 14 trường + 2 trường ngày đều nhóm được');
select is((select count(*)::int from unnest(array['stage', 'substage', 'source_type', 'source', 'channel', 'study_mode', 'campaign', 'owner', 'supporter', 'branch', 'record_status', 'school', 'student_birth_year', 'need', 'created_at', 'next_appointment_at']) f
            where pg_temp.err(format('select app.lead_group_counts(%L::jsonb, array[%L])', '{}', f)) is not null), 0, 'Lead: đủ trường nhóm tương đương đều nhóm được');
select is(app.opportunity_group_counts('{"q": "09008900"}'::jsonb, array['record_status']) -> 'groups' -> 0 ->> 'l1', 'Đang dùng', 'Nhãn trạng thái bản ghi');
select is(app.opportunity_group_counts('{"q": "09008900"}'::jsonb, array['school']) -> 'groups' -> 0 ->> 'l1', 'Trường giả A', 'Nhãn trường học là chính giá trị');

-- ================= Cấm nhóm theo tên, SĐT =================
select is((select count(*)::int from unnest(array['parent_name', 'parent_phone', 'student_name']) f
            where pg_temp.err(format('select app.opportunity_group_counts(%L::jsonb, array[%L])', '{}', f)) = 'HMT_GROUP_BY_TRUONG_CAM'), 3, 'Cơ hội: cấm nhóm theo tên phụ huynh, SĐT, tên học sinh');
select is((select count(*)::int from unnest(array['parent_name', 'parent_phone', 'student_name']) f
            where pg_temp.err(format('select app.lead_group_counts(%L::jsonb, array[%L])', '{}', f)) = 'HMT_GROUP_BY_TRUONG_CAM'), 3, 'Lead: cấm nhóm theo tên, SĐT');
select is((select count(*)::int from unnest(array['parent_name', 'parent_phone', 'student_name']) f
            where pg_temp.err(format('select app.student_test_group_counts(%L::jsonb, array[%L])', '{}', f)) = 'HMT_GROUP_BY_TRUONG_CAM'), 3, 'Phiếu Test: cấm nhóm theo tên, SĐT');
select is(pg_temp.err($$select app.opportunity_group_counts('{}'::jsonb, array['stage', 'parent_phone'])$$), 'HMT_GROUP_BY_TRUONG_CAM', 'Trường cấm ở cấp 2 vẫn bị chặn');

-- ================= Trường ngày: mức gom =================
select is(app.opportunity_group_counts('{"q": "09008900"}'::jsonb, array['created_at']) -> 'groups' -> 0 ->> 'k1', to_char(now() at time zone 'Asia/Ho_Chi_Minh', 'YYYY-MM'), 'Trường ngày thiếu mức: gom theo tháng');
select is(app.opportunity_group_counts('{"q": "09008900"}'::jsonb, array['created_at'], '{"created_at": "ngay"}'::jsonb) -> 'groups' -> 0 ->> 'k1', to_char((now() at time zone 'Asia/Ho_Chi_Minh')::date, 'YYYY-MM-DD'), 'Mức ngày: khoá YYYY-MM-DD');
select is(app.opportunity_group_counts('{"q": "09008900"}'::jsonb, array['created_at'], '{"created_at": "tuan"}'::jsonb) -> 'groups' -> 0 ->> 'k1', to_char(date_trunc('week', now() at time zone 'Asia/Ho_Chi_Minh')::date, 'YYYY-MM-DD'), 'Mức tuần: khoá là thứ Hai đầu tuần');
select is(app.opportunity_group_counts('{"q": "09008900"}'::jsonb, array['created_at'], '{"created_at": "thang"}'::jsonb) -> 'groups' -> 0 ->> 'l1', 'Tháng ' || to_char(now() at time zone 'Asia/Ho_Chi_Minh', 'MM/YYYY'), 'Nhãn mức tháng');
select is(pg_temp.err($$select app.opportunity_group_counts('{}'::jsonb, array['created_at'], '{"created_at": "nua_nam"}'::jsonb)$$), 'HMT_NHOM_SAI', 'Mức gom lạ: bị chặn');
select is(app.opportunity_group_counts('{"q": "09008900"}'::jsonb, array['next_appointment_at']) -> 'groups' -> 0 ->> 'l1', 'Chưa có', 'Chưa có lịch hẹn: nhãn «Chưa có»');
select is(app.lead_group_counts('{"q": "09008900"}'::jsonb, array['created_at'], '{"created_at": "ngay"}'::jsonb) -> 'groups' -> 0 ->> 'k1', to_char((now() at time zone 'Asia/Ho_Chi_Minh')::date, 'YYYY-MM-DD'), 'Lead: mức ngày');
select is(pg_temp.sum_top(app.lead_group_counts('{"q": "09008900"}'::jsonb, array['stage', 'created_at', 'branch'])), (app.lead_group_counts('{"q": "09008900"}'::jsonb, array['stage']) ->> 'total')::bigint, 'Lead 3 cấp (có trường ngày): tổng khớp');

-- ================= Phiếu Test =================
select is(app.student_test_group_counts('{}'::jsonb, array['status', 'subject', 'mode']) ->> 'total', (app.student_test_group_counts('{}'::jsonb, array['status']) ->> 'total'), 'Phiếu Test 3 cấp: tổng khớp một cấp');
select is(pg_temp.err($$select app.student_test_group_counts('{}'::jsonb, array['status', 'subject', 'mode', 'level'])$$), 'HMT_GROUP_BY_QUA_NHIEU_CAP', 'Phiếu Test: 4 cấp vượt trần');

-- ================= Quyền và phạm vi không bị nới =================
select pg_temp.claims(pg_temp.uid('hs'), 'aal1');
select is(pg_temp.err($$select app.opportunity_group_counts('{}'::jsonb, array['stage'])$$), 'HMT_KHONG_CO_QUYEN', 'Học sinh không đếm nhóm cơ hội');
select is(pg_temp.err($$select app.lead_group_counts('{}'::jsonb, array['stage'])$$), 'HMT_KHONG_CO_QUYEN', 'Học sinh không đếm nhóm lead');
select pg_temp.claims(pg_temp.uid('sale5'), 'aal2');
select is((app.opportunity_group_counts('{}'::jsonb, array['branch', 'stage', 'source']) ->> 'total')::bigint,
          (select coalesce(sum((g ->> 'count')::bigint), 0)::bigint from jsonb_array_elements(app.opportunity_group_counts('{}'::jsonb, array['branch']) -> 'groups') g where g ->> 'k1' = (select id::text from app.branch where code = 'CS5')),
          'Sale CS5: 3 cấp chỉ đếm cơ sở của mình, phạm vi không bị nới');
select is(pg_temp.err($$select app.opportunity_group_counts('{}'::jsonb, array['stage', 'source_type', 'branch', 'owner'])$$), 'HMT_GROUP_BY_QUA_NHIEU_CAP', 'Sale CS5: vượt trần vẫn bị chặn');

select * from finish();
rollback;
