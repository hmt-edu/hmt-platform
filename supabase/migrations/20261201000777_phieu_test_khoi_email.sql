-- 777 (A-30-144): Phiếu Test hiện được «Khối đang học» và «Email» phụ huynh (đọc từ cơ hội). Chỉ THÊM khoá JSON, không đổi khoá cũ, không đổi cấu trúc bảng, quyền.
-- Dữ liệu phụ huynh (R-GV-13): email đi cùng cửa quyền với số điện thoại đang trả, tức app.assert_can_wide('OPPORTUNITY', 'XEM') ở đầu app.get_opportunity.

-- app.prospect_students_json: chép bản 043, chỉ thêm khoá grade (khối ở hồ sơ học sinh; em chưa gắn hồ sơ thì null).
-- Hàm dùng chung: get_lead, get_opportunity và các hàm thêm, sửa, bỏ em đều có thêm khoá này.
create or replace function app.prospect_students_json(p_lead_id uuid, p_opportunity_id uuid)
returns jsonb
language sql
stable
set search_path = ''
as $$
  select coalesce(jsonb_agg(jsonb_build_object(
           'id', v.id, 'position', v.position, 'student_id', v.student_id, 'student_code', v.student_code,
           'full_name', v.full_name, 'birth_date', v.birth_date, 'birth_year', v.birth_year,
           'school', v.school, 'self_rating', v.self_rating, 'goal', v.goal,
           'grade', (select s.grade from app.student s where s.id = v.student_id)) order by v.position), '[]'::jsonb)
    from app.prospect_student_v v
   where (p_lead_id is not null and v.lead_id = p_lead_id)
      or (p_opportunity_id is not null and v.opportunity_id = p_opportunity_id);
$$;

-- app.get_opportunity: chép bản 422, chỉ thêm khoá parent_email. Ai gọi: người có Cơ hội · Xem ở cơ sở của cơ hội.
create or replace function app.get_opportunity(p_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v app.opportunity;
  v_tests jsonb := '[]'::jsonb;
  v_test_scope text := app.permission_scope('STUDENT_TEST', 'XEM');
begin
  select * into v from app.opportunity where id = p_id;
  if v.id is null then
    perform app.raise_error('HMT_KHONG_TIM_THAY', 'Không tìm thấy cơ hội.');
  end if;
  -- Luật: xem cơ hội cần quyền Cơ hội · Xem ở cơ sở của cơ hội.
  perform app.assert_can_wide('OPPORTUNITY', 'XEM', v.branch_id);
  -- Danh sách phiếu: chỉ khi có quyền xem phiếu ở cơ sở của cơ hội (người xem cơ hội mà không xem được phiếu thì tab rỗng).
  if v_test_scope = 'TOAN_HE_THONG' or (v_test_scope is not null and v.branch_id = app.current_branch_id()) then
    select coalesce(jsonb_agg(jsonb_build_object(
             'id', t.id, 'code', t.code, 'status_code', t.status_code, 'status', st.name,
             'scheduled_at', t.scheduled_at, 'subject', su.name, 'mode', mo.name, 'level', le.name,
             'test_branch_code', tb.code, 'score', t.score,
             'cancel_reason', cr.name) order by t.scheduled_at desc, t.id), '[]'::jsonb)
      into v_tests
      from app.student_test t
      join app.branch tb on tb.id = t.test_branch_id
      left join app.catalog_item st on st.catalog_code = 'TEST_STATUS' and st.code = t.status_code
      left join app.catalog_item su on su.catalog_code = 'SUBJECT' and su.code = t.subject_code
      left join app.catalog_item mo on mo.catalog_code = 'TEST_MODE' and mo.code = t.mode_code
      left join app.catalog_item le on le.catalog_code = 'TEST_LEVEL' and le.code = t.level_code
      left join app.catalog_item cr on cr.catalog_code = 'TEST_CANCEL_REASON' and cr.code = t.cancel_reason_code
     where t.opportunity_id = v.id;
  end if;
  return (to_jsonb(v) - 'search_text') || app.prospect_compat_json(app.opp_first(v.id)) || jsonb_build_object(
    'students', app.prospect_students_json(null, v.id),
    'owner_name', app.staff_display_name(v.owner_id),
    'supporter_name', app.staff_display_name(v.supporter_id),
    'created_by_name', app.staff_display_name(v.created_by),
    'updated_by_name', app.staff_display_name(v.updated_by),
    'branch_code', (select b.code from app.branch b where b.id = v.branch_id),
    'branch_name', (select b.name from app.branch b where b.id = v.branch_id),
    'campaign_name', (select c.name from app.campaign c where c.id = v.campaign_id),
    'lead_code', (select l.code from app.lead l where l.id = v.lead_id),
    'merged_into_code', (select m.code from app.opportunity m where m.id = v.merged_into_id),
    'parent_code', (select p.code from app.parent p where p.id = v.parent_id),
    'parent_name', (select p.full_name from app.parent p where p.id = v.parent_id),
    'parent_phone', (select p.phone from app.parent p where p.id = v.parent_id),
    'parent_email', (select p.email from app.parent p where p.id = v.parent_id),
    'parent_province_code', (select p.province_code from app.parent p where p.id = v.parent_id),
    'parent_ward_code', (select p.ward_code from app.parent p where p.id = v.parent_id),
    'parent_address', (select p.address from app.parent p where p.id = v.parent_id),
    'appointments_total', (select count(*) from app.appointment a where a.opportunity_id = v.id),
    'appointments_open', (select count(*) from app.appointment a where a.opportunity_id = v.id and a.status = 'CHUA_LAM'),
    'tests_total', (select count(*) from app.student_test t where t.opportunity_id = v.id),
    'sales_documents', to_jsonb(app.opportunity_sales_documents(v.id)),
    'test_state', (select to_jsonb(s) from app.opportunity_test_state(v.id) s),
    'tests', v_tests);
end;
$function$;
