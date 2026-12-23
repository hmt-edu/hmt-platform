-- Mig 895: Dừng chăm sóc / Chăm sóc lại cơ hội (đợt 7 việc 4; Q-46, Q-47; Chat duyệt C1, C7 lúc 22:52 18/12). Dữ liệu giả.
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
create function pg_temp.claims(p_user uuid) returns void language plpgsql security definer as $$
declare v_result jsonb;
begin
  v_result := app.custom_access_token_hook(jsonb_build_object('user_id', p_user,
                'claims', jsonb_build_object('sub', p_user, 'role', 'authenticated', 'aal', 'aal1')));
  perform set_config('request.jwt.claims', (v_result -> 'claims')::text, true);
end $$;
create function pg_temp.sudo(p_sql text) returns void language plpgsql security definer as $$
begin execute p_sql; end $$;
create function pg_temp.uid(p_key text) returns uuid language plpgsql stable as $$ begin return (select id from pg_temp.u where key = p_key); end $$;
-- Tạo lead ở C4C rồi cơ hội; trả id cơ hội. Gọi dưới vai người đang đăng nhập.
create function pg_temp.opp(p_phone text, p_student text, p_year integer) returns uuid language plpgsql as $$
declare v_lead uuid;
begin
  v_lead := (app.create_lead(jsonb_build_object('parent_name', 'Chị Thử 895 ' || p_phone, 'parent_phone', p_phone,
    'student_name', p_student, 'student_birth_year', p_year,
    'source_type_code', 'MARKETING', 'source_code', 'FACEBOOK_ADS', 'channel_code', 'FACEBOOK_ADS_LEAD_FORM')) ->> 'id')::uuid;
  perform app.change_lead_stage(v_lead, 'C4', 'C4C');
  return (app.create_opportunity(v_lead) ->> 'id')::uuid;
end $$;
create function pg_temp.o(p_id uuid) returns app.opportunity language sql security definer as $$ select * from app.opportunity where id = p_id $$;
grant execute on all functions in schema pg_temp to public;

create temp table u (key text primary key, id uuid not null default gen_random_uuid());
insert into u (key) values ('sales1'), ('sales5'), ('teacher1');
grant select on u to authenticated;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@m895.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@m895.hoamatoan.invalid', (select id from app.branch where code = v.cs), false
  from u join (values ('sales1', 'CS1'), ('sales5', 'CS5'), ('teacher1', 'CS1')) as v (key, cs) on v.key = u.key;
insert into app.user_role (user_id, role_code)
select u.id, v.role from u join (values ('sales1', 'SALES'), ('sales5', 'SALES'), ('teacher1', 'TEACHER')) as v (key, role) on v.key = u.key;
select pg_temp.sudo($$insert into app.feature_flag (module_code, branch_id, enabled) select 'BAN_HANG', id, true from app.branch where code = 'CS1'
  on conflict (module_code, branch_id) do update set enabled = true$$);

create temp table k (key text primary key, id uuid);
grant select, insert, update on k to authenticated;

-- ===== Danh mục (Q-47) =====
select is((select count(*)::int from app.catalog_item where catalog_code = 'OPP_STOP_REASON_GROUP'), 8, 'Q-47: đủ 8 nhóm lý do dừng chăm sóc');
select is((select count(*)::int from app.catalog_item r join app.catalog_item g on g.id = r.parent_id
            where r.catalog_code = 'OPP_STOP_REASON' and g.catalog_code = 'OPP_STOP_REASON_GROUP'), 19,
          'Q-47: 19 lý do, mỗi lý do thuộc một nhóm');
select is((select requires_note from app.catalog_item where catalog_code = 'OPP_STOP_REASON' and code = 'KHAC'), true, 'Lý do «Khác» bắt ghi chú');
select is((select (extra ->> 'system')::boolean from app.catalog_item where catalog_code = 'OPP_STOP_REASON' and code = 'CHUYEN_TAI_KHAI_THAC'), true,
          '«Chuyển tái khai thác» là lý do hệ thống');

-- ===== Dựng dữ liệu: cơ hội A (CS1) có lịch hẹn, phiếu test Nháp, báo giá Nháp, đơn Nháp =====
set local role authenticated;
select pg_temp.claims(pg_temp.uid('sales1'));
insert into k values ('a', pg_temp.opp('0900895001', 'Em Một', 2014));
select app.create_appointment(null, 'GOI_DIEN', now() + interval '2 days', 'Gọi lại', null, null, (select id from k where key = 'a'));
select app.change_opportunity_stage((select id from k where key = 'a'), 'L5');
select app.create_student_test((select id from k where key = 'a'), jsonb_build_object('subject_code', 'TOAN',
  'grade_code', (select code from app.catalog_item where catalog_code = 'GRADE' order by sort_order limit 1),
  'mode_code', 'OFFLINE', 'level_code', 'CO_BAN', 'exam_name', 'Toán cơ bản', 'scheduled_at', now() + interval '3 days',
  'grader_id', pg_temp.uid('teacher1')));
reset role;
select pg_temp.sudo($$insert into app.quotation (code, branch_id, opportunity_id, parent_id, priced_on, created_by)
  select 'BG895A', o.branch_id, o.id, o.parent_id, current_date, (select id from pg_temp.u where key = 'sales1')
    from app.opportunity o where o.id = (select id from k where key = 'a')$$);
select pg_temp.sudo($$insert into app.sales_order (code, branch_id, opportunity_id, parent_id, priced_on, created_by)
  select 'DH895A', o.branch_id, o.id, o.parent_id, current_date, (select id from pg_temp.u where key = 'sales1')
    from app.opportunity o where o.id = (select id from k where key = 'a')$$);

set local role authenticated;
select pg_temp.claims(pg_temp.uid('sales1'));
select is((pg_temp.o((select id from k where key = 'a'))).substage_code, 'L5B', 'Chuẩn bị: cơ hội A ở L5B (còn phiếu Nháp)');
select is((app.opportunity_care_info((select id from k where key = 'a')) -> 'will_cancel'),
          '{"tests": 1, "orders": 1, "quotations": 1, "appointments": 1}'::jsonb,
          'Xem trước: liệt kê đủ những gì sẽ huỷ kèm (lịch nhắc của phiếu test đi theo phiếu, không đếm riêng)');
select is(app.opportunity_care_info((select id from k where key = 'a')) ->> 'blocker', null, 'Xem trước: không có chỗ chặn');

-- ===== Luật lý do (Q-47, R-HT-04) =====
select is(pg_temp.err($$select app.stop_opportunity_care((select id from k where key = 'a'), null)$$), 'HMT_THIEU_LY_DO',
          'Dừng chăm sóc: thiếu lý do thì bị chặn');
select is(pg_temp.err($$select app.stop_opportunity_care((select id from k where key = 'a'), 'KHONG_CO')$$), 'HMT_LY_DO_SAI',
          'Dừng chăm sóc: lý do không có trong danh mục thì bị chặn');
select is(pg_temp.err($$select app.stop_opportunity_care((select id from k where key = 'a'), 'CHUYEN_TAI_KHAI_THAC')$$), 'HMT_LY_DO_HE_THONG',
          'Dừng chăm sóc: lý do hệ thống «Chuyển tái khai thác» không chọn tay được');
select is(pg_temp.err($$select app.stop_opportunity_care((select id from k where key = 'a'), 'KHAC', '  ')$$), 'HMT_THIEU_GHI_CHU',
          'Dừng chăm sóc: lý do «Khác» mà không ghi chú thì bị chặn');

-- ===== Quyền: Sale cơ sở khác không dừng được =====
select pg_temp.claims(pg_temp.uid('sales5'));
select is(pg_temp.err($$select app.stop_opportunity_care((select id from k where key = 'a'), 'KHONG_CO_NHU_CAU')$$), 'HMT_KHONG_CO_QUYEN',
          'Dừng chăm sóc: Sale cơ sở khác bị chặn');

-- ===== Dừng chăm sóc đúng: huỷ kèm, giữ giai đoạn =====
select pg_temp.claims(pg_temp.uid('sales1'));
select is((app.stop_opportunity_care((select id from k where key = 'a'), 'KHONG_CO_NHU_CAU') -> 'cancelled'),
          '{"tests": 1, "orders": 1, "quotations": 1, "appointments": 1}'::jsonb, 'Dừng chăm sóc: trả đúng số đã huỷ kèm');
select is((pg_temp.o((select id from k where key = 'a'))).care_status, 'lost', 'Dừng chăm sóc: cơ hội chuyển Dừng chăm sóc');
select is((pg_temp.o((select id from k where key = 'a'))).stage_code || '/' || (pg_temp.o((select id from k where key = 'a'))).substage_code, 'L5/L5B',
          'Dừng chăm sóc: giai đoạn và nhóm con giữ nguyên (huỷ phiếu kèm không đổi nhóm con L5)');
select is((pg_temp.o((select id from k where key = 'a'))).stop_reason_group_code, 'NHU_CAU', 'Dừng chăm sóc: lưu nhóm lý do theo lý do đã chọn');
reset role;
select is((select status_code from app.sales_order where code = 'DH895A'), 'HUY', 'Huỷ kèm: đơn Nháp đã huỷ');
select is((select status_code from app.quotation where code = 'BG895A'), 'HUY', 'Huỷ kèm: báo giá Nháp đã huỷ');
select is((select status_code from app.student_test where opportunity_id = (select id from k where key = 'a')), 'CANCELLED', 'Huỷ kèm: phiếu test Nháp đã huỷ');
select is((select count(*)::int from app.appointment where opportunity_id = (select id from k where key = 'a') and status = 'CHUA_LAM'), 0,
          'Huỷ kèm: không còn lịch hẹn Chưa làm');
select is((select count(*)::int from app.appointment a join app.student_test t on t.id = a.student_test_id
            where t.opportunity_id = (select id from k where key = 'a') and a.status = 'CHUA_LAM'), 0,
          'Huỷ kèm: lịch nhắc của phiếu test cũng huỷ');
select is((select next_appointment_at from app.opportunity where id = (select id from k where key = 'a')), null, 'Huỷ kèm: «Lịch hẹn kế tiếp» về trống');
select ok(exists (select from app.note where entity_type = 'OPPORTUNITY' and entity_id = (select id from k where key = 'a')
                   and body like 'Dừng chăm sóc. Lý do: Nhu cầu › Không có nhu cầu.%'), 'Dừng chăm sóc: có ghi chú hệ thống kèm lý do');

-- ===== Chặn thao tác trên cơ hội đang dừng =====
set local role authenticated;
select pg_temp.claims(pg_temp.uid('sales1'));
select is(pg_temp.err($$select app.stop_opportunity_care((select id from k where key = 'a'), 'KHONG_CO_NHU_CAU')$$), 'HMT_CO_HOI_DUNG_CHAM_SOC',
          'Dừng chăm sóc lần hai bị chặn');
select is(pg_temp.err($$select pg_temp.sudo('update app.opportunity set substage_code = ''L5C'' where id = (select id from k where key = ''a'')')$$),
          'HMT_CO_HOI_DUNG_CHAM_SOC', 'Cơ hội đang dừng: không đổi giai đoạn, nhóm con được (chặn ở bảng, mọi hàm đều bị chặn)');
select is(pg_temp.err($$select pg_temp.sudo('update app.opportunity set branch_id = (select id from app.branch where code = ''CS5'') where id = (select id from k where key = ''a'')')$$),
          'HMT_CO_HOI_DUNG_CHAM_SOC', 'Cơ hội đang dừng: không đổi cơ sở được (giao người thì được, mig 898)');
select is(pg_temp.err($$select app.create_appointment(null, 'GOI_DIEN', now() + interval '1 day', 'Gọi', null, null, (select id from k where key = 'a'))$$),
          'HMT_CO_HOI_DUNG_CHAM_SOC', 'Cơ hội đang dừng: không tạo lịch hẹn được');
select is(pg_temp.err($$select app.create_student_test((select id from k where key = 'a'), jsonb_build_object('subject_code', 'TOAN',
  'grade_code', (select code from app.catalog_item where catalog_code = 'GRADE' order by sort_order limit 1),
  'mode_code', 'OFFLINE', 'level_code', 'CO_BAN', 'exam_name', 'Toán', 'scheduled_at', now() + interval '3 days',
  'grader_id', pg_temp.uid('teacher1')))$$), 'HMT_CO_HOI_DUNG_CHAM_SOC', 'Cơ hội đang dừng: không tạo phiếu test được');
reset role;
select is(pg_temp.err($$insert into app.quotation (code, branch_id, opportunity_id, parent_id, priced_on)
  select 'BG895B', o.branch_id, o.id, o.parent_id, current_date from app.opportunity o where o.id = (select id from k where key = 'a')$$),
  'HMT_CO_HOI_DUNG_CHAM_SOC', 'Cơ hội đang dừng: không tạo báo giá được (chặn ở bảng)');

-- ===== Chăm sóc lại =====
set local role authenticated;
select pg_temp.claims(pg_temp.uid('sales1'));
select is((app.resume_opportunity_care((select id from k where key = 'a')) ->> 'id')::uuid, (select id from k where key = 'a'), 'Chăm sóc lại: được');
select is((pg_temp.o((select id from k where key = 'a'))).care_status, 'active', 'Chăm sóc lại: về Đang chăm sóc');
select is((pg_temp.o((select id from k where key = 'a'))).stop_reason_code, null, 'Chăm sóc lại: xoá lý do dừng');
select is((pg_temp.o((select id from k where key = 'a'))).stage_code, 'L5', 'Chăm sóc lại: giữ giai đoạn');
select is(pg_temp.err($$select app.resume_opportunity_care((select id from k where key = 'a'))$$), 'HMT_CO_HOI_DANG_CHAM_SOC',
          'Chăm sóc lại cơ hội đang chăm sóc bị chặn');

-- ===== C7: cùng phụ huynh + học sinh đã có cơ hội đang chăm sóc =====
insert into k values ('b', pg_temp.opp('0900895002', 'Nguyễn Văn Bé', 2015));
select app.stop_opportunity_care((select id from k where key = 'b'), 'DATA_TRUNG');
-- Cơ hội thứ hai từ cùng lead (xác nhận tạo thêm, R-CRM-01): cùng phụ huynh, cùng em, đang chăm sóc.
select lives_ok($$select app.create_opportunity((select lead_id from app.opportunity where id = (select id from k where key = 'b')), '{}'::jsonb, true)$$,
                'Chuẩn bị C7: tạo cơ hội thứ hai từ cùng lead');
reset role;
select pg_temp.sudo($$update app.prospect_student set full_name = 'nguyen van be'
  where opportunity_id in (select id from app.opportunity where parent_id = (select parent_id from app.opportunity where id = (select id from k where key = 'b'))
                             and id <> (select id from k where key = 'b'))$$);
set local role authenticated;
select pg_temp.claims(pg_temp.uid('sales1'));
select is(pg_temp.err($$select app.resume_opportunity_care((select id from k where key = 'b'))$$), 'HMT_TRUNG_CO_HOI_DANG_CHAM_SOC',
          'C7: chăm sóc lại bị chặn khi cùng phụ huynh, cùng em (so tên bỏ dấu, cùng năm sinh) đã có cơ hội đang chăm sóc');
reset role;
select pg_temp.sudo($$update app.prospect_student set birth_year = 2010
  where opportunity_id in (select id from app.opportunity where parent_id = (select parent_id from app.opportunity where id = (select id from k where key = 'b'))
                             and id <> (select id from k where key = 'b'))$$);
set local role authenticated;
select pg_temp.claims(pg_temp.uid('sales1'));
select lives_ok($$select app.resume_opportunity_care((select id from k where key = 'b'))$$,
                'C7: cùng phụ huynh nhưng khác năm sinh em (em khác) thì chăm sóc lại được');

-- ===== C1: có đơn Đã duyệt thì chặn; L8D được dừng kèm cảnh báo =====
insert into k values ('c', pg_temp.opp('0900895003', 'Em Ba', 2013));
reset role;
select pg_temp.sudo($$insert into app.sales_order (code, branch_id, opportunity_id, parent_id, priced_on, status_code)
  select 'DH895C', o.branch_id, o.id, o.parent_id, current_date, 'DA_DUYET' from app.opportunity o where o.id = (select id from k where key = 'c')$$);
set local role authenticated;
select pg_temp.claims(pg_temp.uid('sales1'));
select is(app.opportunity_care_info((select id from k where key = 'c')) -> 'blocker' ->> 'code', 'HMT_CO_HOI_CO_DON_DA_DUYET',
          'C1: xem trước báo chặn khi có đơn Đã duyệt');
select is(pg_temp.err($$select app.stop_opportunity_care((select id from k where key = 'c'), 'KHONG_CO_NHU_CAU')$$), 'HMT_CO_HOI_CO_DON_DA_DUYET',
          'C1: có đơn Đã duyệt thì không dừng chăm sóc được');

insert into k values ('d', pg_temp.opp('0900895004', 'Em Bốn', 2013));
reset role;
select pg_temp.sudo($$update app.opportunity set external_order_closed_on = current_date where id = (select id from k where key = 'd')$$);
set local role authenticated;
select pg_temp.claims(pg_temp.uid('sales1'));
select is((app.opportunity_care_info((select id from k where key = 'd')) ->> 'sheet_order_warning')::boolean, true,
          'C1: cơ hội đã chốt đơn trên Sheet cũ thì xem trước có cảnh báo');
select lives_ok($$select app.stop_opportunity_care((select id from k where key = 'd'), 'KHAC', 'Khách đổi ý')$$,
                'C1: cơ hội chốt đơn trên Sheet cũ vẫn dừng chăm sóc được');

-- ===== Gợi ý lý do theo nhóm con =====
insert into k values ('e', pg_temp.opp('0900895005', 'Em Năm', 2013));
select app.change_opportunity_stage((select id from k where key = 'e'), 'L3', 'L3E');
select is(app.opportunity_care_info((select id from k where key = 'e')) -> 'suggestion',
          '{"group_code": "HOC_PHI", "reason_code": "KHONG_PHU_HOP_HOC_PHI"}'::jsonb, 'Gợi ý: nhóm con L3E điền sẵn «Học phí › Không phù hợp học phí»');

select * from finish();
rollback;
