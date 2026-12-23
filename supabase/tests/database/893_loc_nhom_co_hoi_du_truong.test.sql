-- Mig 893 (Code A, việc 7.2b, Chat duyệt 22:40 18/12): Filter + Group By đủ trường cho Cơ hội. Dữ liệu giả.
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
  select jsonb_build_object('parent_name', 'Chị Mốc Thử', 'parent_phone', p_phone, 'student_name', 'Em Thử', 'student_birth_year', 2012,
                            'source_type_code', 'MARKETING', 'source_code', 'FACEBOOK_ADS',
                            'channel_code', 'FACEBOOK_ADS_LEAD_FORM') || p_extra $$;
grant execute on all functions in schema pg_temp to public;

create temp table u (key text primary key, id uuid not null default gen_random_uuid());
insert into u (key) values ('admin'), ('sale5'), ('hs');
grant select on u to authenticated;
create function pg_temp.uid(p_key text) returns uuid language sql stable as $$ select id from u where key = p_key $$;
grant execute on function pg_temp.uid(text) to public;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@p893.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@p893.hoamatoan.invalid', (select id from app.branch where code = 'CS5'), false from u;
insert into app.user_role (user_id, role_code) select id, case key when 'admin' then 'ADMIN' when 'sale5' then 'SALES' else 'STUDENT' end from u;
update app.user_role set is_active = false where role_code = 'ADMIN' and is_active and user_id not in (select id from u);
create function pg_temp.lid(p_phone text) returns uuid language sql stable security definer as
  $$ select id from app.lead where parent_phone = p_phone order by code limit 1 $$;
create function pg_temp.oid(p_phone text) returns uuid language sql stable security definer as
  $$ select id from app.opportunity where lead_id = pg_temp.lid(p_phone) $$;
grant execute on all functions in schema pg_temp to public;

set local role authenticated;
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');

-- Dữ liệu giả: cơ hội 1 có trường, nhu cầu, năm sinh 2011; cơ hội 2 năm sinh 2012, không trường, nhu cầu.
select app.create_lead(pg_temp.lead_data('0900893001', '{"school": "Trường giả A", "student_birth_year": 2011, "need": "Cần học Toán"}'));
select app.create_lead(pg_temp.lead_data('0900893002'));
select pg_temp.sudo($$update app.lead set stage_code = 'C4', substage_code = 'C4C' where parent_phone like '09008930%'$$);
select app.create_opportunity(pg_temp.lid('0900893001'));
select app.create_opportunity(pg_temp.lid('0900893002'));
select pg_temp.sudo(format($$update app.opportunity set supporter_id = %L where id = %L$$, pg_temp.uid('sale5'), pg_temp.oid('0900893001')));

-- ================= Cột mốc mới: ngày chuyển giai đoạn =================
select is((select count(*)::int from app.opportunity where lead_id in (pg_temp.lid('0900893001'), pg_temp.lid('0900893002')) and stage_changed_at = created_at),
          2, 'Mốc chuyển giai đoạn: cơ hội mới tạo = ngày tạo');
select pg_temp.sudo($$update app.opportunity set stage_changed_at = '2000-01-01', last_activity_at = '2000-01-01' where lead_id in (pg_temp.lid('0900893001'), pg_temp.lid('0900893002'))$$);
select is((app.list_opportunities('{"q": "09008930", "stage_changed_to": "2001-01-01T00:00:00+07:00"}'::jsonb) ->> 'total')::int, 2, 'Mốc chuyển giai đoạn: lọc đến 2001 có cả hai');
select pg_temp.sudo(format($$update app.opportunity set stage_code = 'L2', substage_code = null where id = %L$$, pg_temp.oid('0900893001')));
select is((app.list_opportunities('{"q": "09008930", "stage_changed_to": "2001-01-01T00:00:00+07:00"}'::jsonb) ->> 'total')::int, 1, 'Luật: đổi giai đoạn thì ghi lại lúc đổi (cơ hội 1 ra khỏi mốc 2000)');
select is((app.list_opportunities('{"q": "09008930", "stage_changed_from": "2020-01-01T00:00:00+07:00"}'::jsonb) ->> 'total')::int, 1, 'Mốc chuyển giai đoạn: lọc từ 2020 chỉ cơ hội vừa đổi');
select is((select count(*)::int from app.opportunity where id = pg_temp.oid('0900893002') and stage_changed_at = '2000-01-01'), 1, 'Luật: không đổi giai đoạn thì mốc giữ nguyên');

-- ================= Cột mốc mới: hoạt động gần nhất (lịch hẹn Hoàn thành, ghi chú đang dùng) =================
create temp table ap as select app.create_appointment(null, 'GOI_DIEN', now() + interval '1 day', 'Hẹn thử 893', null, null, pg_temp.oid('0900893002')) as id;
grant select on ap to authenticated;
select is((select last_activity_at >= created_at from app.opportunity where id = pg_temp.oid('0900893002')), true, 'Hoạt động gần nhất: lịch hẹn Chưa làm không đẩy mốc quá ngày tạo');
select app.complete_appointment((select id from ap));
select pg_temp.sudo(format($$update app.appointment set completed_at = '2030-01-01' where id = %L$$, (select id from ap)));
select is((select last_activity_at from app.opportunity where id = pg_temp.oid('0900893002')), '2030-01-01'::timestamptz, 'Hoạt động gần nhất: lịch hẹn Hoàn thành tính theo lúc hoàn thành');
select pg_temp.sudo(format($$insert into app.note (entity_type, entity_id, body) values ('OPPORTUNITY', %L, 'Ghi chú thử 893')$$, pg_temp.oid('0900893002')));
-- Trigger chuẩn giữ created_at; tạm tắt nó (trong giao dịch thử) để đặt ngày tạo ghi chú ở tương lai.
select pg_temp.sudo('alter table app.note disable trigger note_fill_standard');
select pg_temp.sudo(format($$update app.note set created_at = '2031-01-01', is_cancelled = false where entity_id = %L$$, pg_temp.oid('0900893002')));
select pg_temp.sudo('alter table app.note enable trigger note_fill_standard');
select is((select last_activity_at from app.opportunity where id = pg_temp.oid('0900893002')), '2031-01-01'::timestamptz, 'Hoạt động gần nhất: ghi chú đang dùng tính theo lúc tạo');
select pg_temp.sudo(format($$update app.note set is_cancelled = true, cancel_reason = 'thử' where entity_id = %L$$, pg_temp.oid('0900893002')));
select is((select last_activity_at from app.opportunity where id = pg_temp.oid('0900893002')), '2030-01-01'::timestamptz, 'Hoạt động gần nhất: ghi chú đã huỷ không tính, còn lịch hẹn Hoàn thành');
select is((app.list_opportunities('{"q": "09008930", "last_activity_from": "2029-01-01T00:00:00+07:00"}'::jsonb) ->> 'total')::int, 1, 'Lọc hoạt động gần nhất từ 2029');
select is((app.opportunity_group_counts('{"q": "09008930", "last_activity_from": "2029-01-01T00:00:00+07:00"}'::jsonb, array['stage']) ->> 'total')::int, 1, 'Đếm nhóm áp cùng bộ lọc hoạt động gần nhất');

-- ================= Mốc ngày giao, cập nhật, chốt đơn Sheet =================
select is((app.list_opportunities('{"q": "09008930", "assigned_from": "2000-01-01T00:00:00+07:00"}'::jsonb) ->> 'total')::int, 2, 'Lọc ngày giao từ 2000: cả hai');
select is((app.list_opportunities('{"q": "09008930", "assigned_from": "2100-01-01T00:00:00+07:00"}'::jsonb) ->> 'total')::int, 0, 'Lọc ngày giao từ 2100: không có');
select is((app.list_opportunities('{"q": "09008930", "assigned_to": "2000-01-01T00:00:00+07:00"}'::jsonb) ->> 'total')::int, 0, 'Lọc ngày giao đến 2000: không có');
select is((app.list_opportunities('{"q": "09008930", "updated_from": "2000-01-01T00:00:00+07:00", "updated_to": "2100-01-01T00:00:00+07:00"}'::jsonb) ->> 'total')::int, 2, 'Lọc cập nhật lần cuối trong khoảng rộng: cả hai');
select pg_temp.sudo(format($$update app.opportunity set external_order_closed_on = '2026-12-10' where id = %L$$, pg_temp.oid('0900893001')));
select is((app.list_opportunities('{"q": "09008930", "order_closed_from": "2026-12-10T00:00:00+07:00", "order_closed_to": "2026-12-11T00:00:00+07:00"}'::jsonb) ->> 'total')::int, 1, 'Lọc ngày chốt đơn Sheet đúng ngày');
select is((app.list_opportunities('{"q": "09008930", "order_closed_from": "2026-12-11T00:00:00+07:00"}'::jsonb) ->> 'total')::int, 0, 'Lọc ngày chốt đơn Sheet sau ngày đó: không có');
select is((app.list_opportunities('{"q": "09008930", "empty_fields": ["order_closed"]}'::jsonb) ->> 'total')::int, 1, '«Chưa có» ngày chốt đơn: cơ hội chưa có ngày');

-- ================= Chứa chữ, năm sinh, học lực, lý do bỏ test, thiếu thông tin, nguồn tạo =================
select is((app.list_opportunities('{"q": "09008930", "school_q": "truong gia"}'::jsonb) ->> 'total')::int, 1, 'Chứa chữ ở trường: không phân biệt dấu');
select is((app.list_opportunities('{"q": "09008930", "need_q": "toan"}'::jsonb) ->> 'total')::int, 1, 'Chứa chữ ở nhu cầu: không phân biệt dấu');
select is((app.list_opportunities('{"q": "09008930", "goal_q": "khong co muc tieu nao"}'::jsonb) ->> 'total')::int, 0, 'Chứa chữ ở mục tiêu: không khớp thì không có dòng');
select is((app.list_opportunities('{"q": "09008930", "self_rating_q": "gioi"}'::jsonb) ->> 'total')::int, 0, 'Chứa chữ ở học lực: không khớp thì không có dòng');
select is((app.list_opportunities('{"q": "09008930", "empty_fields": ["self_rating"]}'::jsonb) ->> 'total')::int, 2, '«Chưa có» học lực: cả hai chưa nhập');
select is((app.list_opportunities('{"q": "09008930", "birth_year_from": 2011, "birth_year_to": 2011}'::jsonb) ->> 'total')::int, 1, 'Khoảng năm sinh một năm');
select is((app.list_opportunities('{"q": "09008930", "birth_year_from": 2011, "birth_year_to": 2012}'::jsonb) ->> 'total')::int, 2, 'Khoảng năm sinh hai năm');
select is((app.list_opportunities('{"q": "09008930", "birth_year_from": 2013}'::jsonb) ->> 'total')::int, 0, 'Khoảng năm sinh từ 2013: không có');
select is((app.list_opportunities('{"q": "09008930", "skip_reason": ["KHONG_CO_MA_NAY"]}'::jsonb) ->> 'total')::int, 0, 'Lọc lý do bỏ test không khớp: không có');
select is((app.list_opportunities('{"q": "09008930", "empty_fields": ["skip_reason"]}'::jsonb) ->> 'total')::int, 2, '«Chưa có» lý do bỏ test: cả hai chưa bỏ test');
select pg_temp.sudo(format($$update app.opportunity set student_info_missing = true where id = %L$$, pg_temp.oid('0900893001')));
select is((app.list_opportunities('{"q": "09008930", "info_missing": true}'::jsonb) ->> 'total')::int, 1, 'Lọc thiếu thông tin học sinh: có');
select is((app.list_opportunities('{"q": "09008930", "info_missing": false}'::jsonb) ->> 'total')::int, 1, 'Lọc thiếu thông tin học sinh: không');
select is((app.list_opportunities('{"q": "09008930", "origin": ["LEAD"]}'::jsonb) ->> 'total')::int, 2, 'Nguồn tạo: từ lead');
select is((app.list_opportunities('{"q": "09008930", "origin": ["DIRECT"]}'::jsonb) ->> 'total')::int, 0, 'Nguồn tạo: tạo trực tiếp không có');

-- ================= Phiếu test (chưa có phiếu nào) =================
select is((app.list_opportunities('{"q": "09008930", "test_status": ["DRAFT"]}'::jsonb) ->> 'total')::int, 0, 'Lọc trạng thái phiếu test: chưa có phiếu');
select is((app.list_opportunities('{"q": "09008930", "test_from": "2000-01-01T00:00:00+07:00"}'::jsonb) ->> 'total')::int, 0, 'Lọc ngày test: chưa có phiếu');
select is((app.list_opportunities('{"q": "09008930", "empty_fields": ["test_at", "test_status", "test_level"]}'::jsonb) ->> 'total')::int, 2, '«Chưa có» ngày test, trạng thái, trình độ: cả hai chưa có phiếu');

-- ================= Xuất, Kanban, đếm nhóm dùng cùng bộ lọc =================
select is((app.export_opportunities('{"q": "09008930", "school_q": "truong gia"}'::jsonb) ->> 'total')::int, 1, 'Xuất: chứa chữ ở trường');
select is((app.export_opportunities('{"q": "09008930", "assigned_from": "2100-01-01T00:00:00+07:00"}'::jsonb) ->> 'total')::int, 0, 'Xuất: ngày giao từ 2100 không có');
select is((select coalesce(sum((c ->> 'total')::int), 0) from jsonb_array_elements(app.opportunity_board('{"q": "09008930", "need_q": "toan"}'::jsonb)) c)::int, 1, 'Kanban: chứa chữ ở nhu cầu');
select is((app.opportunity_group_counts('{"q": "09008930", "school_q": "truong gia"}'::jsonb, array['stage']) ->> 'total')::int, 1, 'Đếm nhóm: áp chứa chữ ở trường');
select is((app.opportunity_group_counts(format('{"q": "09008930", "supporter_id": "%s"}', pg_temp.uid('sale5'))::jsonb, array['stage']) ->> 'total')::int, 1, 'Đếm nhóm: áp bộ lọc người hỗ trợ của mig 891');
select is((app.opportunity_group_counts('{"q": "09008930", "school": "Trường giả A"}'::jsonb, array['stage']) ->> 'total')::int, 1, 'Đếm nhóm: áp bộ lọc trường học của mig 891');

-- ================= Group By: trường mới, mức gom quý, năm =================
select is((select count(*)::int from unnest(array['self_rating', 'skip_reason', 'origin', 'info_missing', 'assigned_at', 'updated_at', 'stage_changed_at',
                                                   'last_activity_at', 'external_order_closed_on', 'test_at', 'test_status', 'test_level']) f
            where (app.opportunity_group_counts('{"q": "09008930"}'::jsonb, array[f]) ->> 'total')::int <> 2), 0,
          'Group By: 12 trường mới đều nhóm được, tổng đủ 2 cơ hội');
select is(app.opportunity_group_counts('{"q": "09008930"}'::jsonb, array['assigned_at'], '{"assigned_at": "quy"}'::jsonb) -> 'groups' -> 0 ->> 'l1' like 'Quý _/____', true, 'Mức gom quý: nhãn «Quý n/năm»');
select is(app.opportunity_group_counts('{"q": "09008930"}'::jsonb, array['assigned_at'], '{"assigned_at": "nam"}'::jsonb) -> 'groups' -> 0 ->> 'l1' like 'Năm ____', true, 'Mức gom năm: nhãn «Năm yyyy»');
select is((app.opportunity_group_counts('{"q": "09008930"}'::jsonb, array['origin']) -> 'groups' -> 0 ->> 'l1'), 'Từ lead', 'Nhãn nhóm nguồn tạo: Từ lead');
select is((app.opportunity_group_counts('{"q": "09008930"}'::jsonb, array['test_status']) -> 'groups' -> 0 ->> 'l1'), 'Chưa có', 'Nhóm trạng thái phiếu test: chưa có phiếu thì «Chưa có»');
select is(pg_temp.err($$select app.opportunity_group_counts('{}'::jsonb, array['assigned_at'], '{"assigned_at": "nua_nam"}'::jsonb)$$), 'HMT_NHOM_SAI', 'Mức gom ngoài ngày, tuần, tháng, quý, năm: bị chặn');
select is(pg_temp.err($$select app.opportunity_group_counts('{}'::jsonb, array['student_name'])$$), 'HMT_GROUP_BY_TRUONG_CAM', 'Vẫn cấm nhóm theo tên học sinh');
select is(pg_temp.err($$select app.opportunity_group_counts('{}'::jsonb, array['parent_phone'])$$), 'HMT_GROUP_BY_TRUONG_CAM', 'Vẫn cấm nhóm theo SĐT phụ huynh');

-- ================= Không có quyền xem =================
select pg_temp.claims(pg_temp.uid('hs'), 'aal2');
select is(pg_temp.err($$select app.opportunity_group_counts('{}'::jsonb, array['stage'])$$), 'HMT_KHONG_CO_QUYEN', 'Học sinh không nhóm được cơ hội');
select is(pg_temp.err($$select app.list_opportunities('{"assigned_from": "2000-01-01T00:00:00+07:00"}'::jsonb)$$), 'HMT_KHONG_CO_QUYEN', 'Học sinh không lọc được danh sách cơ hội');

select * from finish();
rollback;
