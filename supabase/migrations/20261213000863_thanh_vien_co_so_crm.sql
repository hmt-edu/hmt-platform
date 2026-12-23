-- Mig 863 (Code C, anh duyệt 13/12/2026): «Thành viên cơ sở» PR 3/5, nhóm CRM (lead, cơ hội, lịch hẹn, phiếu test, upsale, trộn trùng, nhật ký xuất).
-- Phạm vi CO_SO của các hàm danh sách, bảng, đếm nhóm, xuất, chi tiết = cơ sở chính + thành viên (app.my_branch_ids, mig 861).
-- Cách vá (thân hàm lấy từ bản đang chạy trong DB bằng pg_get_functiondef, KHÔNG từ file migration cũ):
--  * «branch_id = v_my_branch» thành điều kiện trên mảng v_my_branches: một cơ sở thì giữ phép so bằng (giữ quét chỉ mục), từ hai cơ sở dùng any.
--  * «is (not) distinct from cơ sở mình» thành app.in_my_branches(...).
--  * Mặc định khi tạo mới, tham số cơ sở của cài đặt, công tắc tính năng, nhật ký xuất: vẫn là cơ sở chính (app.current_branch_id()).
--  * Danh sách người giao việc, giáo viên chấm, kiểm tra người phụ trách: người thuộc cơ sở = cơ sở chính hoặc thành viên (app.user_in_branch).
-- Số lượng hàm được kiểm trước và sau; lệch thì migration dừng (HMT_VA_LECH_SO_LUONG).

-- Kiểm trước: các hàm sắp vá chưa dùng cơ sở thành viên (đúng 26 hàm), lệch thì dừng.
do $$
declare v_n integer;
begin
  select count(*) into v_n from pg_proc p join pg_namespace n on n.oid = p.pronamespace
   where n.nspname = 'app' and p.proname = any (array['appointment_group_counts','assign_appointments','export_appointments','export_leads','export_opportunities','get_opportunity','lead_board','lead_group_counts','list_appointments','list_assignable_staff','list_leads','list_opportunities','list_record_appointments','list_test_graders','merge_candidates','merge_candidates_people','merge_common','opportunity_board','opportunity_group_counts','student_test_filtered','can_see_note_target','record_upsale','list_record_upsale','upsale_live','upsale_reconcile_base','assert_staff_in_branch'])
     and p.prosrc !~ 'my_branch_ids|in_my_branches|user_in_branch|v_my_branches';
  if v_n <> 26 then -- allow-number: số hàm đã đếm khi dò, để kiểm vá đủ (không phải số nghiệp vụ)
    raise exception 'HMT_VA_LECH_SO_LUONG: % hàm chưa vá, cần 26', v_n;
  end if;
end $$;

-- app.appointment_group_counts(p_filters jsonb, p_fields text[])
CREATE OR REPLACE FUNCTION app.appointment_group_counts(p_filters jsonb DEFAULT '{}'::jsonb, p_fields text[] DEFAULT ARRAY[]::text[])
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_scope text := app.permission_scope('APPOINTMENT', 'XEM');
  v_my_branch uuid := app.current_branch_id();
  v_my_branches uuid[] := (select app.my_branch_ids());
  v_status text[] := array(select jsonb_array_elements_text(p_filters -> 'status'));
  v_activity text[] := array(select jsonb_array_elements_text(p_filters -> 'activity'));
  v_from timestamptz := nullif(p_filters ->> 'from', '')::timestamptz;
  v_to timestamptz := nullif(p_filters ->> 'to', '')::timestamptz;
  v_mine boolean := coalesce((p_filters ->> 'mine')::boolean, false);
  v_lead uuid := nullif(p_filters ->> 'lead_id', '')::uuid;
  v_opp uuid := nullif(p_filters ->> 'opportunity_id', '')::uuid;
  v_test uuid := nullif(p_filters ->> 'student_test_id', '')::uuid;
  v_parent uuid := nullif(p_filters ->> 'parent_id', '')::uuid;
  v_student uuid := nullif(p_filters ->> 'student_id', '')::uuid;
  v_branch uuid := nullif(p_filters ->> 'branch_id', '')::uuid;
  v_owner uuid := nullif(p_filters ->> 'owner_id', '')::uuid;
  v_q text := nullif(app.fold_text(btrim(coalesce(p_filters ->> 'q', ''))), '');
  v_kind text[] := array(select jsonb_array_elements_text(p_filters -> 'kind'));
  v_f1 text := p_fields[1];
  v_f2 text := p_fields[2]; -- allow-number: luật Group By tối đa hai cấp (K1_nhom), không phải số nghiệp vụ cấu hình
  v_result jsonb;
begin
  -- Luật: quyền xem lịch hẹn.
  if v_scope is null then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền xem lịch hẹn.');
  end if;
  -- Luật Đ35: chỉ nhóm theo các trường cho phép, tối đa hai cấp, hai cấp khác nhau.
  if coalesce(cardinality(p_fields), 0) not between 1 and 2 -- allow-number: luật Group By tối đa hai cấp (K1_nhom), không phải số nghiệp vụ cấu hình
     or exists (select from unnest(p_fields) x where x not in ('status', 'activity', 'owner', 'branch', 'kind'))
     or (v_f2 is not null and v_f1 = v_f2) then
    perform app.raise_error('HMT_NHOM_SAI', 'Chọn một hoặc hai trường nhóm khác nhau (trạng thái, loại hoạt động, người phụ trách, cơ sở, loại hồ sơ).');
  end if;
  with f as not materialized (
    select a.*
      from app.appointment a
     where (v_scope = 'TOAN_HE_THONG' or (cardinality(v_my_branches) = 1 and a.branch_id = v_my_branches[1] or cardinality(v_my_branches) > 1 and a.branch_id = any (v_my_branches)))
       and (cardinality(v_status) = 0 or a.status = any (v_status))
       and (cardinality(v_activity) = 0 or a.activity_code = any (v_activity))
       and (v_from is null or a.scheduled_at >= v_from)
       and (v_to is null or a.scheduled_at < v_to)
       and (not v_mine or a.owner_id = auth.uid())
       and (v_lead is null or a.lead_id = v_lead)
       and (v_opp is null or a.opportunity_id = v_opp)
       and (v_test is null or a.student_test_id = v_test)
       and (v_parent is null or a.parent_id = v_parent)
       and (v_student is null or a.student_id = v_student)
       and (v_branch is null or a.branch_id = v_branch)
       and (v_owner is null or a.owner_id = v_owner)
       and (cardinality(v_kind) = 0
            or app.appointment_kind(a.lead_id, a.opportunity_id, a.student_test_id, a.parent_id) = any (v_kind))
       and (v_q is null
            or a.lead_id in (select l.id from app.lead l where l.search_text like '%' || v_q || '%')
            or a.opportunity_id in (select o.id from app.opportunity o where o.search_text like '%' || v_q || '%')
            or a.parent_id in (select pa.id from app.parent pa where pa.search_text like '%' || v_q || '%')
            or a.student_id in (select sa.id from app.student sa where sa.search_text like '%' || v_q || '%'))
  ),
  keyed as (
    select case v_f1 when 'status' then f.status when 'activity' then f.activity_code when 'owner' then f.owner_id::text
                     when 'branch' then f.branch_id::text
                     when 'kind' then app.appointment_kind(f.lead_id, f.opportunity_id, f.student_test_id, f.parent_id) end as k1,
           case v_f2 when 'status' then f.status when 'activity' then f.activity_code when 'owner' then f.owner_id::text
                     when 'branch' then f.branch_id::text
                     when 'kind' then app.appointment_kind(f.lead_id, f.opportunity_id, f.student_test_id, f.parent_id) end as k2
      from f
  ),
  grouped as (select k1, k2, count(*) as n from keyed group by k1, k2)
  select jsonb_build_object(
           'total', (select coalesce(sum(n), 0) from grouped),
           'groups', coalesce(jsonb_agg(jsonb_build_object(
             'k1', coalesce(g.k1, ''), 'l1', app.appointment_group_label(v_f1, g.k1),
             'k2', case when v_f2 is null then null else coalesce(g.k2, '') end,
             'l2', case when v_f2 is null then null else app.appointment_group_label(v_f2, g.k2) end,
             'count', g.n) order by g.k1 nulls first, g.k2 nulls first), '[]'::jsonb))
    into v_result
    from grouped g;
  return v_result;
end;
$function$;

-- app.assign_appointments(p_ids uuid[], p_owner_id uuid)
CREATE OR REPLACE FUNCTION app.assign_appointments(p_ids uuid[], p_owner_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_scope text := app.permission_scope('APPOINTMENT', 'GIAO_VIEC');
  v_my_branch uuid := app.current_branch_id();
  v_my_branches uuid[] := (select app.my_branch_ids());
  v_max integer := app.get_setting_int('list_page_size_max');
  v_id uuid;
  v_appt app.appointment;
  v_code text;
  v_skipped jsonb := '{}'::jsonb;
  v_reasons jsonb := '[]'::jsonb;
  v_requested integer := 0;
  v_assigned integer := 0;
  v_entity_type text;
  v_entity_id uuid;
  v_old_name text;
  v_new_name text := app.staff_display_name(p_owner_id);
  k text;
begin
  -- Luật: quyền Giao việc trên lịch hẹn.
  if v_scope is null then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền giao việc cho lịch hẹn.');
  end if;
  if coalesce(cardinality(p_ids), 0) = 0 or p_owner_id is null then
    perform app.raise_error('HMT_THIEU_THONG_TIN', 'Chọn ít nhất một lịch hẹn và người phụ trách mới.');
  end if;
  if cardinality(p_ids) > v_max then
    perform app.raise_error('HMT_QUA_NHIEU_BAN_GHI', 'Giao quá nhiều lịch hẹn một lần, hãy chia nhỏ.');
  end if;

  -- Từng lịch hẹn (khoá theo thứ tự id): xác định lý do bỏ (nếu có) theo thứ tự luật, không có lý do thì giao.
  for v_id in select distinct x from unnest(p_ids) x order by x loop
    v_requested := v_requested + 1;
    select * into v_appt from app.appointment where id = v_id for update;
    v_code := case
      -- Không có, hoặc ngoài cơ sở của người gọi: không lộ sự tồn tại.
      when v_appt.id is null or (v_scope <> 'TOAN_HE_THONG' and not app.in_my_branches(v_appt.branch_id))
        then 'HMT_KHONG_TIM_THAY'
      -- Luật Đ33, R-CRM-38: chỉ lịch hẹn Chưa làm.
      when v_appt.status <> 'CHUA_LAM' then 'HMT_LICH_HEN_TRANG_THAI_SAI'
      -- Luật Đ36: lịch nhắc tự sinh của phiếu đi theo người phụ trách phiếu.
      when v_appt.is_auto_reminder then 'HMT_LICH_NHAC_THEO_PHIEU'
      when v_appt.owner_id = p_owner_id then 'HMT_GIAO_CUNG_NGUOI'
      -- Luật R-CRM-38 (b): người nhận thuộc đúng cơ sở của lịch hẹn.
      when not exists (select from app.user_account u
                        where u.id = p_owner_id and not u.is_locked and u.student_code is null and u.parent_code is null and u.branch_id = v_appt.branch_id)
        then 'HMT_NGUOI_PHU_TRACH_SAI'
      else null end;
    if v_code is not null then
      v_skipped := jsonb_set(v_skipped, array[v_code], coalesce(v_skipped -> v_code, '[]'::jsonb) || to_jsonb(v_id), true);
      continue;
    end if;
    v_old_name := app.staff_display_name(v_appt.owner_id);
    update app.appointment set owner_id = p_owner_id where id = v_id;
    v_assigned := v_assigned + 1;
    -- Ghi chú hệ thống trên hồ sơ gắn (không đổi người phụ trách của hồ sơ đó).
    select app.appointment_kind(v_appt.lead_id, v_appt.opportunity_id, v_appt.student_test_id, v_appt.parent_id),
         coalesce(v_appt.lead_id, v_appt.opportunity_id, v_appt.student_test_id, v_appt.parent_id, v_appt.student_id)
      into v_entity_type, v_entity_id;
    perform app.add_system_note(v_entity_type, v_entity_id,
      format('Giao lịch hẹn "%s" (%s) từ %s sang %s.', v_appt.title,
             to_char(v_appt.scheduled_at at time zone 'Asia/Ho_Chi_Minh', 'DD/MM/YYYY HH24:MI'), v_old_name, v_new_name));
  end loop;

  -- Nhóm bị bỏ, theo thứ tự cố định của luật; mỗi nhóm có câu tiếng Việt để giao diện hiện thẳng.
  foreach k in array array['HMT_KHONG_TIM_THAY', 'HMT_LICH_HEN_TRANG_THAI_SAI', 'HMT_LICH_NHAC_THEO_PHIEU',
                           'HMT_GIAO_CUNG_NGUOI', 'HMT_NGUOI_PHU_TRACH_SAI'] loop
    if v_skipped ? k then
      v_reasons := v_reasons || jsonb_build_object(
        'code', k,
        'message', case k
          when 'HMT_KHONG_TIM_THAY' then 'Không tìm thấy lịch hẹn (hoặc lịch hẹn ở cơ sở khác).'
          when 'HMT_LICH_HEN_TRANG_THAI_SAI' then 'Chỉ giao được lịch hẹn chưa làm; lịch đã hoàn thành hoặc huỷ là lịch sử.'
          when 'HMT_LICH_NHAC_THEO_PHIEU' then 'Lịch nhắc tự sinh của phiếu kiểm tra đi theo người phụ trách phiếu; đổi người phụ trách ở phiếu.'
          when 'HMT_GIAO_CUNG_NGUOI' then 'Lịch hẹn đã do người này phụ trách.'
          else 'Người phụ trách phải là nhân sự đang hoạt động của đúng cơ sở của lịch hẹn.' end,
        'count', jsonb_array_length(v_skipped -> k),
        'ids', v_skipped -> k);
    end if;
  end loop;
  return jsonb_build_object('requested', v_requested, 'assigned', v_assigned, 'skipped', v_requested - v_assigned,
                            'reasons', v_reasons);
end;
$function$;

-- app.export_appointments(p_filters jsonb)
CREATE OR REPLACE FUNCTION app.export_appointments(p_filters jsonb DEFAULT '{}'::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_scope text := app.permission_scope('APPOINTMENT', 'XUAT');
  v_my_branch uuid := app.current_branch_id();
  v_my_branches uuid[] := (select app.my_branch_ids());
  v_status text[] := array(select jsonb_array_elements_text(p_filters -> 'status'));
  v_activity text[] := array(select jsonb_array_elements_text(p_filters -> 'activity'));
  v_from timestamptz := nullif(p_filters ->> 'from', '')::timestamptz;
  v_to timestamptz := nullif(p_filters ->> 'to', '')::timestamptz;
  v_mine boolean := coalesce((p_filters ->> 'mine')::boolean, false);
  v_lead uuid := nullif(p_filters ->> 'lead_id', '')::uuid;
  v_opp uuid := nullif(p_filters ->> 'opportunity_id', '')::uuid;
  v_test uuid := nullif(p_filters ->> 'student_test_id', '')::uuid;
  v_parent uuid := nullif(p_filters ->> 'parent_id', '')::uuid;
  v_student uuid := nullif(p_filters ->> 'student_id', '')::uuid;
  v_branch uuid := nullif(p_filters ->> 'branch_id', '')::uuid;
  v_owner uuid := nullif(p_filters ->> 'owner_id', '')::uuid;
  v_q text := nullif(app.fold_text(btrim(coalesce(p_filters ->> 'q', ''))), '');
  v_kind text[] := array(select jsonb_array_elements_text(p_filters -> 'kind'));
  v_max integer := app.get_setting_int('export_max_rows');
  v_total bigint;
  v_rows jsonb;
  v_count integer;
begin
  -- Luật: quyền Xuất (phạm vi dòng lấy từ quyền Xuất, không phải Xem).
  if v_scope is null then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền xuất danh sách lịch hẹn.');
  end if;
  select count(*) into v_total
    from app.appointment a
   where (v_scope = 'TOAN_HE_THONG' or (cardinality(v_my_branches) = 1 and a.branch_id = v_my_branches[1] or cardinality(v_my_branches) > 1 and a.branch_id = any (v_my_branches)))
     and (cardinality(v_status) = 0 or a.status = any (v_status))
     and (cardinality(v_activity) = 0 or a.activity_code = any (v_activity))
     and (v_from is null or a.scheduled_at >= v_from)
     and (v_to is null or a.scheduled_at < v_to)
     and (not v_mine or a.owner_id = auth.uid())
     and (v_lead is null or a.lead_id = v_lead)
     and (v_opp is null or a.opportunity_id = v_opp)
     and (v_test is null or a.student_test_id = v_test)
     and (v_parent is null or a.parent_id = v_parent)
     and (v_student is null or a.student_id = v_student)
     and (v_branch is null or a.branch_id = v_branch)
     and (v_owner is null or a.owner_id = v_owner)
     and (cardinality(v_kind) = 0
          or app.appointment_kind(a.lead_id, a.opportunity_id, a.student_test_id, a.parent_id) = any (v_kind))
     and (v_q is null
          or a.lead_id in (select l.id from app.lead l where l.search_text like '%' || v_q || '%')
          or a.opportunity_id in (select o.id from app.opportunity o where o.search_text like '%' || v_q || '%')
          or a.parent_id in (select pa.id from app.parent pa where pa.search_text like '%' || v_q || '%')
          or a.student_id in (select sa.id from app.student sa where sa.search_text like '%' || v_q || '%'));
  with f as (
    select a.*
      from app.appointment a
     where (v_scope = 'TOAN_HE_THONG' or (cardinality(v_my_branches) = 1 and a.branch_id = v_my_branches[1] or cardinality(v_my_branches) > 1 and a.branch_id = any (v_my_branches)))
       and (cardinality(v_status) = 0 or a.status = any (v_status))
       and (cardinality(v_activity) = 0 or a.activity_code = any (v_activity))
       and (v_from is null or a.scheduled_at >= v_from)
       and (v_to is null or a.scheduled_at < v_to)
       and (not v_mine or a.owner_id = auth.uid())
       and (v_lead is null or a.lead_id = v_lead)
       and (v_opp is null or a.opportunity_id = v_opp)
       and (v_test is null or a.student_test_id = v_test)
       and (v_parent is null or a.parent_id = v_parent)
       and (v_student is null or a.student_id = v_student)
       and (v_branch is null or a.branch_id = v_branch)
       and (v_owner is null or a.owner_id = v_owner)
       and (cardinality(v_kind) = 0
            or app.appointment_kind(a.lead_id, a.opportunity_id, a.student_test_id, a.parent_id) = any (v_kind))
       and (v_q is null
            or a.lead_id in (select l.id from app.lead l where l.search_text like '%' || v_q || '%')
            or a.opportunity_id in (select o.id from app.opportunity o where o.search_text like '%' || v_q || '%')
            or a.parent_id in (select pa.id from app.parent pa where pa.search_text like '%' || v_q || '%')
            or a.student_id in (select sa.id from app.student sa where sa.search_text like '%' || v_q || '%'))
     order by a.scheduled_at desc, a.id
     limit v_max
  )
  select coalesce(jsonb_agg(jsonb_build_object(
           'kind', app.appointment_group_label('kind', app.appointment_kind(f.lead_id, f.opportunity_id, f.student_test_id, f.parent_id)),
           'record_code', coalesce(l.code, o.code, t.code, ap.code, ast.code),
           'record_label', coalesce(l.parent_name || coalesce(' · ' || nullif((app.lead_first(l.id)).full_name, ''), ''),
                                    po.full_name || coalesce(' · ' || nullif((app.opp_first(o.id)).full_name, ''), ''),
                                    ts.full_name || ' · Phiếu kiểm tra',
                                      ap.full_name, ast.full_name),
           'activity', ac.name, 'title', f.title, 'scheduled_at', f.scheduled_at,
           'status', app.appointment_group_label('status', f.status),
           'owner', app.staff_display_name(f.owner_id), 'branch', b.code,
           'auto_reminder', f.is_auto_reminder,
           'cancel_reason', cr.name, 'cancel_note', f.cancel_note, 'created_at', f.created_at)
           order by f.scheduled_at desc, f.id), '[]'::jsonb),
         count(*)::integer
    into v_rows, v_count
    from f
    join app.branch b on b.id = f.branch_id
    left join app.catalog_item ac on ac.catalog_code = 'ACTIVITY_TYPE' and ac.code = f.activity_code
    left join app.catalog_item cr on cr.catalog_code = 'APPOINTMENT_CANCEL_REASON' and cr.code = f.cancel_reason_code
    left join app.lead l on l.id = f.lead_id
    left join app.opportunity o on o.id = f.opportunity_id
    left join app.parent po on po.id = o.parent_id
    left join app.student_test t on t.id = f.student_test_id
    left join app.student ts on ts.id = t.student_id
    left join app.parent ap on ap.id = f.parent_id
    left join app.student ast on ast.id = f.student_id;
  -- Luật: ghi nhật ký xuất (ai, module, bộ lọc, số dòng).
  perform app.log_export('APPOINTMENT', p_filters, v_count);
  return jsonb_build_object('total', v_total, 'exported', v_count, 'truncated', v_total > v_count, 'rows', v_rows);
end;
$function$;

-- app.export_leads(p_filters jsonb)
CREATE OR REPLACE FUNCTION app.export_leads(p_filters jsonb DEFAULT '{}'::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_scope text := app.permission_scope('LEAD', 'XEM');
  v_my_branch uuid := app.current_branch_id();
  v_my_branches uuid[] := (select app.my_branch_ids());
  v_q text := app.fold_text(nullif(btrim(coalesce(p_filters ->> 'q', '')), ''));
  v_stage text[] := array(select jsonb_array_elements_text(p_filters -> 'stage'));
  v_substage text[] := array(select jsonb_array_elements_text(p_filters -> 'substage'));
  v_type text[] := array(select jsonb_array_elements_text(p_filters -> 'source_type'));
  v_source text[] := array(select jsonb_array_elements_text(p_filters -> 'source'));
  v_channel text[] := array(select jsonb_array_elements_text(p_filters -> 'channel'));
  v_study_mode text[] := array(select jsonb_array_elements_text(p_filters -> 'study_mode'));
  v_campaign uuid := nullif(p_filters ->> 'campaign_id', '')::uuid;
  v_batch uuid := nullif(p_filters ->> 'import_batch_id', '')::uuid;
  v_branch uuid := nullif(p_filters ->> 'branch_id', '')::uuid;
  v_owner uuid := nullif(p_filters ->> 'owner_id', '')::uuid;
  v_mine boolean := coalesce((p_filters ->> 'mine')::boolean, false);
  v_support_mine boolean := coalesce((p_filters ->> 'supporter_mine')::boolean, false);
  v_from timestamptz := nullif(p_filters ->> 'created_from', '')::timestamptz;
  v_to timestamptz := nullif(p_filters ->> 'created_to', '')::timestamptz;
  v_next_from timestamptz := nullif(p_filters ->> 'next_from', '')::timestamptz;
  v_next_to timestamptz := nullif(p_filters ->> 'next_to', '')::timestamptz;
  v_next_before timestamptz := nullif(p_filters ->> 'next_before', '')::timestamptz;
  v_no_appt boolean := coalesce((p_filters ->> 'no_appointment')::boolean, false);
  v_only_merged boolean := coalesce((p_filters ->> 'only_merged')::boolean, false);
  v_trash boolean := coalesce((p_filters ->> 'trash')::boolean, false);
  v_merged boolean := coalesce((p_filters ->> 'include_merged')::boolean, false) or coalesce((p_filters ->> 'only_merged')::boolean, false);
  v_appt text[] := array(select jsonb_array_elements_text(p_filters -> 'appointment'));
  v_mine_roles text[] := array(select jsonb_array_elements_text(p_filters -> 'mine_roles'));
  v_day_start timestamptz := date_trunc('day', now() at time zone 'Asia/Ho_Chi_Minh') at time zone 'Asia/Ho_Chi_Minh';
  v_day_end timestamptz := (date_trunc('day', now() at time zone 'Asia/Ho_Chi_Minh') + interval '1 day') at time zone 'Asia/Ho_Chi_Minh';
  v_max integer := app.get_setting_int('export_max_rows');
  v_total bigint;
  v_rows jsonb;
  v_count integer;
begin
  -- Phạm vi dòng lấy từ quyền Xuất (không phải Xem): vai trò Xem toàn hệ thống nhưng Xuất trong cơ sở chỉ xuất được cơ sở mình.
  v_scope := app.permission_scope('LEAD', 'XUAT');
  if v_scope is null then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền xuất danh sách lead.');
  end if;
  select count(*) into v_total
    from app.lead l
     where (v_scope = 'TOAN_HE_THONG' or (cardinality(v_my_branches) = 1 and l.branch_id = v_my_branches[1] or cardinality(v_my_branches) > 1 and l.branch_id = any (v_my_branches)))
       -- Bản "Đã gộp" ẩn khỏi danh sách mặc định nhưng vẫn tìm được bằng mã (R-CRM-22); "chỉ bản đã gộp" là bộ lọc riêng.
       and (case when v_trash then l.record_status in ('DA_GOP', 'DA_HUY')
                 when v_only_merged then l.record_status = 'DA_GOP'
                 else (l.record_status = 'DANG_DUNG' or (v_merged and l.record_status = 'DA_GOP')
                       or (v_q is not null and l.code = upper(btrim(p_filters ->> 'q')))) end)
       and (v_q is null or l.search_text like '%' || v_q || '%')
       and (cardinality(v_stage) = 0 or l.stage_code = any (v_stage))
       and (cardinality(v_substage) = 0 or l.substage_code = any (v_substage))
       and (cardinality(v_type) = 0 or l.source_type_code = any (v_type))
       and (cardinality(v_source) = 0 or l.source_code = any (v_source))
       and (cardinality(v_channel) = 0 or l.channel_code = any (v_channel))
       and (cardinality(v_study_mode) = 0 or l.study_mode_code = any (v_study_mode))
       and (v_campaign is null or l.campaign_id = v_campaign)
       and (v_batch is null or l.import_batch_id = v_batch)
       and (v_branch is null or l.branch_id = v_branch)
       and (v_owner is null or l.owner_id = v_owner)
       and (not v_mine or l.owner_id = auth.uid())
       and (not v_support_mine or l.supporter_id = auth.uid())
       and (cardinality(v_mine_roles) = 0
            or ('OWNER' = any (v_mine_roles) and l.owner_id = auth.uid())
            or ('SUPPORT' = any (v_mine_roles) and l.supporter_id = auth.uid()))
       and (v_from is null or l.created_at >= v_from)
       and (v_to is null or l.created_at < v_to)
       and (v_next_from is null or l.next_appointment_at >= v_next_from)
       and (v_next_to is null or l.next_appointment_at < v_next_to)
       and (v_next_before is null or l.next_appointment_at < v_next_before)
       and (not v_no_appt or l.next_appointment_at is null)
       and (cardinality(v_appt) = 0
            or ('OVERDUE' = any (v_appt) and l.next_appointment_at < v_day_start)
            or ('TODAY' = any (v_appt) and l.next_appointment_at >= v_day_start and l.next_appointment_at < v_day_end)
            or ('UPCOMING' = any (v_appt) and l.next_appointment_at >= v_day_end)
            or ('NONE' = any (v_appt) and l.next_appointment_at is null))
;
  with f as (
    select l.*
      from app.lead l
     where (v_scope = 'TOAN_HE_THONG' or (cardinality(v_my_branches) = 1 and l.branch_id = v_my_branches[1] or cardinality(v_my_branches) > 1 and l.branch_id = any (v_my_branches)))
       -- Bản "Đã gộp" ẩn khỏi danh sách mặc định nhưng vẫn tìm được bằng mã (R-CRM-22); "chỉ bản đã gộp" là bộ lọc riêng.
       and (case when v_trash then l.record_status in ('DA_GOP', 'DA_HUY')
                 when v_only_merged then l.record_status = 'DA_GOP'
                 else (l.record_status = 'DANG_DUNG' or (v_merged and l.record_status = 'DA_GOP')
                       or (v_q is not null and l.code = upper(btrim(p_filters ->> 'q')))) end)
       and (v_q is null or l.search_text like '%' || v_q || '%')
       and (cardinality(v_stage) = 0 or l.stage_code = any (v_stage))
       and (cardinality(v_substage) = 0 or l.substage_code = any (v_substage))
       and (cardinality(v_type) = 0 or l.source_type_code = any (v_type))
       and (cardinality(v_source) = 0 or l.source_code = any (v_source))
       and (cardinality(v_channel) = 0 or l.channel_code = any (v_channel))
       and (cardinality(v_study_mode) = 0 or l.study_mode_code = any (v_study_mode))
       and (v_campaign is null or l.campaign_id = v_campaign)
       and (v_batch is null or l.import_batch_id = v_batch)
       and (v_branch is null or l.branch_id = v_branch)
       and (v_owner is null or l.owner_id = v_owner)
       and (not v_mine or l.owner_id = auth.uid())
       and (not v_support_mine or l.supporter_id = auth.uid())
       and (cardinality(v_mine_roles) = 0
            or ('OWNER' = any (v_mine_roles) and l.owner_id = auth.uid())
            or ('SUPPORT' = any (v_mine_roles) and l.supporter_id = auth.uid()))
       and (v_from is null or l.created_at >= v_from)
       and (v_to is null or l.created_at < v_to)
       and (v_next_from is null or l.next_appointment_at >= v_next_from)
       and (v_next_to is null or l.next_appointment_at < v_next_to)
       and (v_next_before is null or l.next_appointment_at < v_next_before)
       and (not v_no_appt or l.next_appointment_at is null)
       and (cardinality(v_appt) = 0
            or ('OVERDUE' = any (v_appt) and l.next_appointment_at < v_day_start)
            or ('TODAY' = any (v_appt) and l.next_appointment_at >= v_day_start and l.next_appointment_at < v_day_end)
            or ('UPCOMING' = any (v_appt) and l.next_appointment_at >= v_day_end)
            or ('NONE' = any (v_appt) and l.next_appointment_at is null))
     order by l.created_at desc, l.id
     limit v_max
  )
  select coalesce(jsonb_agg(jsonb_build_object(
           'code', f.code, 'parent_name', f.parent_name, 'parent_phone', f.parent_phone,
           'student_name', (app.lead_first(f.id)).full_name, 'student_birth_year', (app.lead_first(f.id)).birth_year, 'school', (app.lead_first(f.id)).school, 'need', f.need,
           'source_type', st.name, 'source', so.name, 'channel', ch.name, 'study_mode', sm.name, 'campaign', ca.name,
           'stage', sg.name, 'substage', ss.name,
           'owner', app.staff_display_name(f.owner_id), 'supporter', app.staff_display_name(f.supporter_id),
           'branch', b.code, 'next_appointment_at', f.next_appointment_at, 'created_at', f.created_at,
           'record_status', f.record_status, 'cancel_reason', f.cancel_reason) order by f.created_at desc, f.id), '[]'::jsonb),
         count(*)::integer
    into v_rows, v_count
    from f
    join app.branch b on b.id = f.branch_id
    left join app.catalog_item st on st.catalog_code = 'SOURCE_TYPE' and st.code = f.source_type_code
    left join app.catalog_item so on so.catalog_code = 'SOURCE' and so.code = f.source_code
    left join app.catalog_item ch on ch.catalog_code = 'SOURCE_CHANNEL' and ch.code = f.channel_code
    left join app.catalog_item sm on sm.catalog_code = 'STUDY_MODE' and sm.code = f.study_mode_code
    left join app.campaign ca on ca.id = f.campaign_id
    left join app.catalog_item sg on sg.catalog_code = 'LEAD_STAGE' and sg.code = f.stage_code
    left join app.catalog_item ss on ss.catalog_code = 'LEAD_SUBSTAGE' and ss.code = f.substage_code;
  -- Ghi nhật ký xuất TRƯỚC khi trả dữ liệu (cùng giao dịch): lỗi ở đây thì không có file.
  perform app.log_export('LEAD', p_filters, v_count);
  return jsonb_build_object('total', v_total, 'exported', v_count, 'truncated', v_total > v_count, 'rows', v_rows);
end;
$function$;

-- app.export_opportunities(p_filters jsonb)
CREATE OR REPLACE FUNCTION app.export_opportunities(p_filters jsonb DEFAULT '{}'::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_scope text;
  v_my_branch uuid := app.current_branch_id();
  v_my_branches uuid[] := (select app.my_branch_ids());
  v_q text := app.fold_text(nullif(btrim(coalesce(p_filters ->> 'q', '')), ''));
  v_stage text[] := array(select jsonb_array_elements_text(p_filters -> 'stage'));
  v_substage text[] := array(select jsonb_array_elements_text(p_filters -> 'substage'));
  v_type text[] := array(select jsonb_array_elements_text(p_filters -> 'source_type'));
  v_source text[] := array(select jsonb_array_elements_text(p_filters -> 'source'));
  v_channel text[] := array(select jsonb_array_elements_text(p_filters -> 'channel'));
  v_study_mode text[] := array(select jsonb_array_elements_text(p_filters -> 'study_mode'));
  v_campaign uuid := nullif(p_filters ->> 'campaign_id', '')::uuid;
  v_branch uuid := nullif(p_filters ->> 'branch_id', '')::uuid;
  v_owner uuid := nullif(p_filters ->> 'owner_id', '')::uuid;
  v_mine boolean := coalesce((p_filters ->> 'mine')::boolean, false);
  v_support_mine boolean := coalesce((p_filters ->> 'supporter_mine')::boolean, false);
  v_parent uuid := nullif(p_filters ->> 'parent_id', '')::uuid;
  v_lead uuid := nullif(p_filters ->> 'lead_id', '')::uuid;
  v_from timestamptz := nullif(p_filters ->> 'created_from', '')::timestamptz;
  v_to timestamptz := nullif(p_filters ->> 'created_to', '')::timestamptz;
  v_next_from timestamptz := nullif(p_filters ->> 'next_from', '')::timestamptz;
  v_next_to timestamptz := nullif(p_filters ->> 'next_to', '')::timestamptz;
  v_next_before timestamptz := nullif(p_filters ->> 'next_before', '')::timestamptz;
  v_no_appt boolean := coalesce((p_filters ->> 'no_appointment')::boolean, false);
  v_only_merged boolean := coalesce((p_filters ->> 'only_merged')::boolean, false);
  v_merged boolean := coalesce((p_filters ->> 'include_merged')::boolean, false) or coalesce((p_filters ->> 'only_merged')::boolean, false);
  v_appt text[] := array(select jsonb_array_elements_text(p_filters -> 'appointment'));
  v_mine_roles text[] := array(select jsonb_array_elements_text(p_filters -> 'mine_roles'));
  v_day_start timestamptz := date_trunc('day', now() at time zone 'Asia/Ho_Chi_Minh') at time zone 'Asia/Ho_Chi_Minh';
  v_day_end timestamptz := (date_trunc('day', now() at time zone 'Asia/Ho_Chi_Minh') + interval '1 day') at time zone 'Asia/Ho_Chi_Minh';
  v_max integer := app.get_setting_int('export_max_rows');
  v_total bigint;
  v_rows jsonb;
  v_count integer;
begin
  -- Phạm vi dòng lấy từ quyền Xuất (không phải Xem): vai trò Xem toàn hệ thống nhưng Xuất trong cơ sở chỉ xuất được cơ sở mình.
  v_scope := app.permission_scope('OPPORTUNITY', 'XUAT');
  if v_scope is null then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền xuất danh sách cơ hội.');
  end if;
  select count(*) into v_total
    from app.opportunity o
     where (v_scope = 'TOAN_HE_THONG' or (cardinality(v_my_branches) = 1 and o.branch_id = v_my_branches[1] or cardinality(v_my_branches) > 1 and o.branch_id = any (v_my_branches)))
       and (case when v_only_merged then o.record_status = 'DA_GOP'
             else (v_merged or o.record_status = 'DANG_DUNG'
                   or (v_q is not null and o.code = upper(btrim(p_filters ->> 'q')))) end)
       and (v_q is null or o.search_text like '%' || v_q || '%')
       and (cardinality(v_stage) = 0 or o.stage_code = any (v_stage))
       and (cardinality(v_substage) = 0 or o.substage_code = any (v_substage))
       and (cardinality(v_type) = 0 or o.source_type_code = any (v_type))
       and (cardinality(v_source) = 0 or o.source_code = any (v_source))
       and (cardinality(v_channel) = 0 or o.channel_code = any (v_channel))
       and (cardinality(v_study_mode) = 0 or o.study_mode_code = any (v_study_mode))
       and (v_campaign is null or o.campaign_id = v_campaign)
       and (v_branch is null or o.branch_id = v_branch)
       and (v_owner is null or o.owner_id = v_owner)
       and (not v_mine or o.owner_id = auth.uid())
       and (not v_support_mine or o.supporter_id = auth.uid())
       and (cardinality(v_mine_roles) = 0
        or ('OWNER' = any (v_mine_roles) and o.owner_id = auth.uid())
        or ('SUPPORT' = any (v_mine_roles) and o.supporter_id = auth.uid()))
       and (v_parent is null or o.parent_id = v_parent)
       and (v_lead is null or o.lead_id = v_lead)
       and (not coalesce((p_filters ->> 'direct_only')::boolean, false) or o.lead_id is null)
       and (v_from is null or o.created_at >= v_from)
       and (v_to is null or o.created_at < v_to)
       and (v_next_from is null or o.next_appointment_at >= v_next_from)
       and (v_next_to is null or o.next_appointment_at < v_next_to)
       and (v_next_before is null or o.next_appointment_at < v_next_before)
       and (not v_no_appt or o.next_appointment_at is null)
       and (cardinality(v_appt) = 0
        or ('OVERDUE' = any (v_appt) and o.next_appointment_at < v_day_start)
        or ('TODAY' = any (v_appt) and o.next_appointment_at >= v_day_start and o.next_appointment_at < v_day_end)
        or ('UPCOMING' = any (v_appt) and o.next_appointment_at >= v_day_end)
        or ('NONE' = any (v_appt) and o.next_appointment_at is null));
  with f as (
    select o.*
      from app.opportunity o
     where (v_scope = 'TOAN_HE_THONG' or (cardinality(v_my_branches) = 1 and o.branch_id = v_my_branches[1] or cardinality(v_my_branches) > 1 and o.branch_id = any (v_my_branches)))
       and (case when v_only_merged then o.record_status = 'DA_GOP'
             else (v_merged or o.record_status = 'DANG_DUNG'
                   or (v_q is not null and o.code = upper(btrim(p_filters ->> 'q')))) end)
       and (v_q is null or o.search_text like '%' || v_q || '%')
       and (cardinality(v_stage) = 0 or o.stage_code = any (v_stage))
       and (cardinality(v_substage) = 0 or o.substage_code = any (v_substage))
       and (cardinality(v_type) = 0 or o.source_type_code = any (v_type))
       and (cardinality(v_source) = 0 or o.source_code = any (v_source))
       and (cardinality(v_channel) = 0 or o.channel_code = any (v_channel))
       and (cardinality(v_study_mode) = 0 or o.study_mode_code = any (v_study_mode))
       and (v_campaign is null or o.campaign_id = v_campaign)
       and (v_branch is null or o.branch_id = v_branch)
       and (v_owner is null or o.owner_id = v_owner)
       and (not v_mine or o.owner_id = auth.uid())
       and (not v_support_mine or o.supporter_id = auth.uid())
       and (cardinality(v_mine_roles) = 0
        or ('OWNER' = any (v_mine_roles) and o.owner_id = auth.uid())
        or ('SUPPORT' = any (v_mine_roles) and o.supporter_id = auth.uid()))
       and (v_parent is null or o.parent_id = v_parent)
       and (v_lead is null or o.lead_id = v_lead)
       and (not coalesce((p_filters ->> 'direct_only')::boolean, false) or o.lead_id is null)
       and (v_from is null or o.created_at >= v_from)
       and (v_to is null or o.created_at < v_to)
       and (v_next_from is null or o.next_appointment_at >= v_next_from)
       and (v_next_to is null or o.next_appointment_at < v_next_to)
       and (v_next_before is null or o.next_appointment_at < v_next_before)
       and (not v_no_appt or o.next_appointment_at is null)
       and (cardinality(v_appt) = 0
        or ('OVERDUE' = any (v_appt) and o.next_appointment_at < v_day_start)
        or ('TODAY' = any (v_appt) and o.next_appointment_at >= v_day_start and o.next_appointment_at < v_day_end)
        or ('UPCOMING' = any (v_appt) and o.next_appointment_at >= v_day_end)
        or ('NONE' = any (v_appt) and o.next_appointment_at is null))
     order by o.created_at desc, o.id
     limit v_max
  )
  select coalesce(jsonb_agg(jsonb_build_object(
           'code', f.code, 'lead', l.code, 'parent_name', par.full_name, 'parent_phone', par.phone,
           'student_name', (app.opp_first(f.id)).full_name, 'student_birth_year', (app.opp_first(f.id)).birth_year, 'school', (app.opp_first(f.id)).school, 'need', f.need,
           'source_type', st.name, 'source', so.name, 'channel', ch.name, 'study_mode', sm.name, 'campaign', ca.name,
           'stage', sg.name, 'substage', ss.name,
           'owner', app.staff_display_name(f.owner_id), 'supporter', app.staff_display_name(f.supporter_id),
           'branch', b.code, 'next_appointment_at', f.next_appointment_at, 'created_at', f.created_at,
           'record_status', f.record_status) order by f.created_at desc, f.id), '[]'::jsonb),
         count(*)::integer
    into v_rows, v_count
    from f
    join app.branch b on b.id = f.branch_id
    join app.parent par on par.id = f.parent_id
    left join app.lead l on l.id = f.lead_id
    left join app.catalog_item st on st.catalog_code = 'SOURCE_TYPE' and st.code = f.source_type_code
    left join app.catalog_item so on so.catalog_code = 'SOURCE' and so.code = f.source_code
    left join app.catalog_item ch on ch.catalog_code = 'SOURCE_CHANNEL' and ch.code = f.channel_code
    left join app.catalog_item sm on sm.catalog_code = 'STUDY_MODE' and sm.code = f.study_mode_code
    left join app.campaign ca on ca.id = f.campaign_id
    left join app.catalog_item sg on sg.catalog_code = 'OPP_STAGE' and sg.code = f.stage_code
    left join app.catalog_item ss on ss.catalog_code = 'OPP_SUBSTAGE' and ss.code = f.substage_code;
  -- Ghi nhật ký xuất TRƯỚC khi trả dữ liệu (cùng giao dịch): lỗi ở đây thì không có file.
  perform app.log_export('OPPORTUNITY', p_filters, v_count);
  return jsonb_build_object('total', v_total, 'exported', v_count, 'truncated', v_total > v_count, 'rows', v_rows);
end;
$function$;

-- app.get_opportunity(p_id uuid)
CREATE OR REPLACE FUNCTION app.get_opportunity(p_id uuid)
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
  if v_test_scope = 'TOAN_HE_THONG' or (v_test_scope is not null and app.in_my_branches(v.branch_id)) then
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

-- app.lead_board(p_filters jsonb, p_per_column integer)
CREATE OR REPLACE FUNCTION app.lead_board(p_filters jsonb DEFAULT '{}'::jsonb, p_per_column integer DEFAULT NULL::integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_scope text := app.permission_scope('LEAD', 'XEM');
  v_my_branch uuid := app.current_branch_id();
  v_my_branches uuid[] := (select app.my_branch_ids());
  v_q text := app.fold_text(nullif(btrim(coalesce(p_filters ->> 'q', '')), ''));
  v_stage text[] := array(select jsonb_array_elements_text(p_filters -> 'stage'));
  v_substage text[] := array(select jsonb_array_elements_text(p_filters -> 'substage'));
  v_type text[] := array(select jsonb_array_elements_text(p_filters -> 'source_type'));
  v_source text[] := array(select jsonb_array_elements_text(p_filters -> 'source'));
  v_channel text[] := array(select jsonb_array_elements_text(p_filters -> 'channel'));
  v_study_mode text[] := array(select jsonb_array_elements_text(p_filters -> 'study_mode'));
  v_campaign uuid := nullif(p_filters ->> 'campaign_id', '')::uuid;
  v_batch uuid := nullif(p_filters ->> 'import_batch_id', '')::uuid;
  v_branch uuid := nullif(p_filters ->> 'branch_id', '')::uuid;
  v_owner uuid := nullif(p_filters ->> 'owner_id', '')::uuid;
  v_mine boolean := coalesce((p_filters ->> 'mine')::boolean, false);
  v_support_mine boolean := coalesce((p_filters ->> 'supporter_mine')::boolean, false);
  v_from timestamptz := nullif(p_filters ->> 'created_from', '')::timestamptz;
  v_to timestamptz := nullif(p_filters ->> 'created_to', '')::timestamptz;
  v_next_from timestamptz := nullif(p_filters ->> 'next_from', '')::timestamptz;
  v_next_to timestamptz := nullif(p_filters ->> 'next_to', '')::timestamptz;
  v_next_before timestamptz := nullif(p_filters ->> 'next_before', '')::timestamptz;
  v_no_appt boolean := coalesce((p_filters ->> 'no_appointment')::boolean, false);
  v_only_merged boolean := coalesce((p_filters ->> 'only_merged')::boolean, false);
  v_merged boolean := coalesce((p_filters ->> 'include_merged')::boolean, false) or coalesce((p_filters ->> 'only_merged')::boolean, false);
  v_appt text[] := array(select jsonb_array_elements_text(p_filters -> 'appointment'));
  v_mine_roles text[] := array(select jsonb_array_elements_text(p_filters -> 'mine_roles'));
  v_day_start timestamptz := date_trunc('day', now() at time zone 'Asia/Ho_Chi_Minh') at time zone 'Asia/Ho_Chi_Minh';
  v_day_end timestamptz := (date_trunc('day', now() at time zone 'Asia/Ho_Chi_Minh') + interval '1 day') at time zone 'Asia/Ho_Chi_Minh';
  v_per integer := least(greatest(coalesce(p_per_column, app.get_setting_int('kanban_cards_per_column')), 1),
                         app.get_setting_int('list_page_size_max'));
  v_result jsonb;
begin
  if v_scope is null then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền xem lead.');
  end if;
  with base as not materialized (
    select l.*
      from app.lead l
     where (v_scope = 'TOAN_HE_THONG' or (v_scope = 'CO_SO' and (cardinality(v_my_branches) = 1 and l.branch_id = v_my_branches[1] or cardinality(v_my_branches) > 1 and l.branch_id = any (v_my_branches))))
       and l.record_status = 'DANG_DUNG'
       and (v_q is null or l.search_text like '%' || v_q || '%')
       and (cardinality(v_type) = 0 or l.source_type_code = any (v_type))
       and (cardinality(v_source) = 0 or l.source_code = any (v_source))
       and (cardinality(v_channel) = 0 or l.channel_code = any (v_channel))
       and (cardinality(v_study_mode) = 0 or l.study_mode_code = any (v_study_mode))
       and (v_campaign is null or l.campaign_id = v_campaign)
       and (v_batch is null or l.import_batch_id = v_batch)
       and (v_branch is null or l.branch_id = v_branch)
       and (v_owner is null or l.owner_id = v_owner)
       and (not v_mine or l.owner_id = auth.uid())
       and (not v_support_mine or l.supporter_id = auth.uid())
       and (cardinality(v_mine_roles) = 0
            or ('OWNER' = any (v_mine_roles) and l.owner_id = auth.uid())
            or ('SUPPORT' = any (v_mine_roles) and l.supporter_id = auth.uid()))
       and (v_from is null or l.created_at >= v_from)
       and (v_to is null or l.created_at < v_to)
  ),
  stats as (
    select b.stage_code,
           count(*) filter (where (v_next_from is null or b.next_appointment_at >= v_next_from)
               and (v_next_to is null or b.next_appointment_at < v_next_to)
               and (v_next_before is null or b.next_appointment_at < v_next_before)
               and (not v_no_appt or b.next_appointment_at is null)
               and (cardinality(v_appt) = 0
                    or ('OVERDUE' = any (v_appt) and b.next_appointment_at < v_day_start)
                    or ('TODAY' = any (v_appt) and b.next_appointment_at >= v_day_start and b.next_appointment_at < v_day_end)
                    or ('UPCOMING' = any (v_appt) and b.next_appointment_at >= v_day_end)
                    or ('NONE' = any (v_appt) and b.next_appointment_at is null))) as total,
           count(*) filter (where b.next_appointment_at is null) as n_none,
           count(*) filter (where b.next_appointment_at < v_day_start) as n_overdue,
           count(*) filter (where b.next_appointment_at >= v_day_start and b.next_appointment_at < v_day_end) as n_today,
           count(*) filter (where b.next_appointment_at >= v_day_end) as n_ok
      from base b group by b.stage_code
  )
  select coalesce(jsonb_agg(jsonb_build_object(
           'stage_code', s.code, 'name', s.name, 'total', coalesce(st.total, 0),
           'bar', jsonb_build_object('ok', coalesce(st.n_ok, 0), 'today', coalesce(st.n_today, 0),
                                     'overdue', coalesce(st.n_overdue, 0), 'none', coalesce(st.n_none, 0)),
           'rows', cards.rows) order by s.sort_order), '[]'::jsonb)
    into v_result
    from app.catalog_item s
    left join stats st on st.stage_code = s.code
    cross join lateral (
      select coalesce(jsonb_agg(jsonb_build_object(
               'id', t.id, 'code', t.code, 'parent_name', t.parent_name, 'parent_phone', t.parent_phone,
               'student_name', (app.lead_first(t.id)).full_name, 'source_type_code', t.source_type_code, 'source_code', t.source_code,
               'channel_code', t.channel_code, 'study_mode_code', t.study_mode_code, 'substage_code', t.substage_code, 'owner_id', t.owner_id,
               'owner_name', app.staff_display_name(t.owner_id), 'branch_code', br.code,
               'next_appointment_at', t.next_appointment_at, 'created_at', t.created_at)
               order by t.created_at desc, t.id), '[]'::jsonb) as rows
        from (select * from base bb where bb.stage_code = s.code
                 and (v_next_from is null or bb.next_appointment_at >= v_next_from)
               and (v_next_to is null or bb.next_appointment_at < v_next_to)
               and (v_next_before is null or bb.next_appointment_at < v_next_before)
               and (not v_no_appt or bb.next_appointment_at is null)
       and (cardinality(v_appt) = 0
            or ('OVERDUE' = any (v_appt) and bb.next_appointment_at < v_day_start)
            or ('TODAY' = any (v_appt) and bb.next_appointment_at >= v_day_start and bb.next_appointment_at < v_day_end)
            or ('UPCOMING' = any (v_appt) and bb.next_appointment_at >= v_day_end)
            or ('NONE' = any (v_appt) and bb.next_appointment_at is null))
               order by bb.created_at desc, bb.id limit v_per) t
        join app.branch br on br.id = t.branch_id
    ) cards
   where s.catalog_code = 'LEAD_STAGE' and s.is_active;
  return v_result;
end;
$function$;

-- app.lead_group_counts(p_filters jsonb, p_fields text[])
CREATE OR REPLACE FUNCTION app.lead_group_counts(p_filters jsonb DEFAULT '{}'::jsonb, p_fields text[] DEFAULT ARRAY[]::text[])
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_scope text := app.permission_scope('LEAD', 'XEM');
  v_my_branch uuid := app.current_branch_id();
  v_my_branches uuid[] := (select app.my_branch_ids());
  v_q text := app.fold_text(nullif(btrim(coalesce(p_filters ->> 'q', '')), ''));
  v_stage text[] := array(select jsonb_array_elements_text(p_filters -> 'stage'));
  v_substage text[] := array(select jsonb_array_elements_text(p_filters -> 'substage'));
  v_type text[] := array(select jsonb_array_elements_text(p_filters -> 'source_type'));
  v_source text[] := array(select jsonb_array_elements_text(p_filters -> 'source'));
  v_channel text[] := array(select jsonb_array_elements_text(p_filters -> 'channel'));
  v_study_mode text[] := array(select jsonb_array_elements_text(p_filters -> 'study_mode'));
  v_campaign uuid := nullif(p_filters ->> 'campaign_id', '')::uuid;
  v_batch uuid := nullif(p_filters ->> 'import_batch_id', '')::uuid;
  v_branch uuid := nullif(p_filters ->> 'branch_id', '')::uuid;
  v_owner uuid := nullif(p_filters ->> 'owner_id', '')::uuid;
  v_mine boolean := coalesce((p_filters ->> 'mine')::boolean, false);
  v_support_mine boolean := coalesce((p_filters ->> 'supporter_mine')::boolean, false);
  v_from timestamptz := nullif(p_filters ->> 'created_from', '')::timestamptz;
  v_to timestamptz := nullif(p_filters ->> 'created_to', '')::timestamptz;
  v_next_from timestamptz := nullif(p_filters ->> 'next_from', '')::timestamptz;
  v_next_to timestamptz := nullif(p_filters ->> 'next_to', '')::timestamptz;
  v_next_before timestamptz := nullif(p_filters ->> 'next_before', '')::timestamptz;
  v_no_appt boolean := coalesce((p_filters ->> 'no_appointment')::boolean, false);
  v_only_merged boolean := coalesce((p_filters ->> 'only_merged')::boolean, false);
  v_trash boolean := coalesce((p_filters ->> 'trash')::boolean, false);
  v_merged boolean := coalesce((p_filters ->> 'include_merged')::boolean, false) or coalesce((p_filters ->> 'only_merged')::boolean, false);
  v_appt text[] := array(select jsonb_array_elements_text(p_filters -> 'appointment'));
  v_mine_roles text[] := array(select jsonb_array_elements_text(p_filters -> 'mine_roles'));
  v_day_start timestamptz := date_trunc('day', now() at time zone 'Asia/Ho_Chi_Minh') at time zone 'Asia/Ho_Chi_Minh';
  v_day_end timestamptz := (date_trunc('day', now() at time zone 'Asia/Ho_Chi_Minh') + interval '1 day') at time zone 'Asia/Ho_Chi_Minh';
  v_f1 text := p_fields[1];
  v_f2 text := p_fields[2]; -- allow-number: luật Group By tối đa hai cấp (K1_nhom), không phải số nghiệp vụ cấu hình
  v_result jsonb;
begin
  if v_scope is null then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền xem danh sách lead.');
  end if;
  -- Luật: chỉ nhóm theo các trường cho phép, tối đa hai cấp, hai cấp khác nhau (Group By K1_nhom).
  if coalesce(cardinality(p_fields), 0) not between 1 and 2 -- allow-number: luật Group By tối đa hai cấp (K1_nhom), không phải số nghiệp vụ cấu hình
     or exists (select from unnest(p_fields) x where x not in ('stage', 'substage', 'source_type', 'source', 'owner', 'branch', 'study_mode'))
     or (v_f2 is not null and v_f1 = v_f2) then
    perform app.raise_error('HMT_NHOM_SAI', 'Chọn một hoặc hai trường nhóm khác nhau (giai đoạn, nhóm con, loại nguồn, nguồn, người phụ trách, cơ sở, hình thức học).');
  end if;
  with f as not materialized (
    select l.*
      from app.lead l
     where (v_scope = 'TOAN_HE_THONG' or (cardinality(v_my_branches) = 1 and l.branch_id = v_my_branches[1] or cardinality(v_my_branches) > 1 and l.branch_id = any (v_my_branches)))
       -- Bản "Đã gộp" ẩn khỏi danh sách mặc định nhưng vẫn tìm được bằng mã (R-CRM-22); "chỉ bản đã gộp" là bộ lọc riêng.
       and (case when v_trash then l.record_status in ('DA_GOP', 'DA_HUY')
                 when v_only_merged then l.record_status = 'DA_GOP'
                 else (l.record_status = 'DANG_DUNG' or (v_merged and l.record_status = 'DA_GOP')
                       or (v_q is not null and l.code = upper(btrim(p_filters ->> 'q')))) end)
       and (v_q is null or l.search_text like '%' || v_q || '%')
       and (cardinality(v_stage) = 0 or l.stage_code = any (v_stage))
       and (cardinality(v_substage) = 0 or l.substage_code = any (v_substage))
       and (cardinality(v_type) = 0 or l.source_type_code = any (v_type))
       and (cardinality(v_source) = 0 or l.source_code = any (v_source))
       and (cardinality(v_channel) = 0 or l.channel_code = any (v_channel))
       and (cardinality(v_study_mode) = 0 or l.study_mode_code = any (v_study_mode))
       and (v_campaign is null or l.campaign_id = v_campaign)
       and (v_batch is null or l.import_batch_id = v_batch)
       and (v_branch is null or l.branch_id = v_branch)
       and (v_owner is null or l.owner_id = v_owner)
       and (not v_mine or l.owner_id = auth.uid())
       and (not v_support_mine or l.supporter_id = auth.uid())
       and (cardinality(v_mine_roles) = 0
            or ('OWNER' = any (v_mine_roles) and l.owner_id = auth.uid())
            or ('SUPPORT' = any (v_mine_roles) and l.supporter_id = auth.uid()))
       and (v_from is null or l.created_at >= v_from)
       and (v_to is null or l.created_at < v_to)
       and (v_next_from is null or l.next_appointment_at >= v_next_from)
       and (v_next_to is null or l.next_appointment_at < v_next_to)
       and (v_next_before is null or l.next_appointment_at < v_next_before)
       and (not v_no_appt or l.next_appointment_at is null)
       and (cardinality(v_appt) = 0
            or ('OVERDUE' = any (v_appt) and l.next_appointment_at < v_day_start)
            or ('TODAY' = any (v_appt) and l.next_appointment_at >= v_day_start and l.next_appointment_at < v_day_end)
            or ('UPCOMING' = any (v_appt) and l.next_appointment_at >= v_day_end)
            or ('NONE' = any (v_appt) and l.next_appointment_at is null))
  ),
  keyed as (
    select case v_f1 when 'stage' then f.stage_code when 'substage' then f.substage_code when 'source_type' then f.source_type_code
                     when 'source' then f.source_code when 'owner' then f.owner_id::text when 'branch' then f.branch_id::text when 'study_mode' then f.study_mode_code end as k1,
           case v_f2 when 'stage' then f.stage_code when 'substage' then f.substage_code when 'source_type' then f.source_type_code
                     when 'source' then f.source_code when 'owner' then f.owner_id::text when 'branch' then f.branch_id::text when 'study_mode' then f.study_mode_code end as k2
      from f
  ),
  grouped as (select k1, k2, count(*) as n from keyed group by k1, k2)
  select jsonb_build_object(
           'total', (select coalesce(sum(n), 0) from grouped),
           'groups', coalesce(jsonb_agg(jsonb_build_object(
             'k1', coalesce(g.k1, ''), 'l1', app.lead_group_label(v_f1, g.k1),
             'k2', case when v_f2 is null then null else coalesce(g.k2, '') end,
             'l2', case when v_f2 is null then null else app.lead_group_label(v_f2, g.k2) end,
             'count', g.n) order by g.k1 nulls first, g.k2 nulls first), '[]'::jsonb))
    into v_result
    from grouped g;
  return v_result;
end;
$function$;

-- app.list_appointments(p_filters jsonb, p_sort text, p_limit integer, p_offset integer)
CREATE OR REPLACE FUNCTION app.list_appointments(p_filters jsonb DEFAULT '{}'::jsonb, p_sort text DEFAULT 'time_asc'::text, p_limit integer DEFAULT NULL::integer, p_offset integer DEFAULT 0)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_scope text := app.permission_scope('APPOINTMENT', 'XEM');
  v_my_branch uuid := app.current_branch_id();
  v_my_branches uuid[] := (select app.my_branch_ids());
  v_limit integer := least(greatest(coalesce(p_limit, app.get_setting_int('list_page_size_default')), 1),
                           app.get_setting_int('list_page_size_max'));
  v_offset integer := greatest(coalesce(p_offset, 0), 0);
  v_status text[] := array(select jsonb_array_elements_text(p_filters -> 'status'));
  v_activity text[] := array(select jsonb_array_elements_text(p_filters -> 'activity'));
  v_from timestamptz := nullif(p_filters ->> 'from', '')::timestamptz;
  v_to timestamptz := nullif(p_filters ->> 'to', '')::timestamptz;
  v_mine boolean := coalesce((p_filters ->> 'mine')::boolean, false);
  v_lead uuid := nullif(p_filters ->> 'lead_id', '')::uuid;
  v_opp uuid := nullif(p_filters ->> 'opportunity_id', '')::uuid;
  v_test uuid := nullif(p_filters ->> 'student_test_id', '')::uuid;
  v_parent uuid := nullif(p_filters ->> 'parent_id', '')::uuid;
  v_student uuid := nullif(p_filters ->> 'student_id', '')::uuid;
  v_branch uuid := nullif(p_filters ->> 'branch_id', '')::uuid;
  v_owner uuid := nullif(p_filters ->> 'owner_id', '')::uuid;
  v_q text := nullif(app.fold_text(btrim(coalesce(p_filters ->> 'q', ''))), '');
  v_kind text[] := array(select jsonb_array_elements_text(p_filters -> 'kind'));
  v_result jsonb;
begin
  if v_scope is null then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền xem lịch hẹn.');
  end if;
  with f as not materialized (
    select a.*
      from app.appointment a
     where (v_scope = 'TOAN_HE_THONG' or (v_scope = 'CO_SO' and (cardinality(v_my_branches) = 1 and a.branch_id = v_my_branches[1] or cardinality(v_my_branches) > 1 and a.branch_id = any (v_my_branches))))
       and (cardinality(v_status) = 0 or a.status = any (v_status))
       and (cardinality(v_activity) = 0 or a.activity_code = any (v_activity))
       and (v_from is null or a.scheduled_at >= v_from)
       and (v_to is null or a.scheduled_at < v_to)
       and (not v_mine or a.owner_id = auth.uid())
       and (v_lead is null or a.lead_id = v_lead)
       and (v_opp is null or a.opportunity_id = v_opp)
       and (v_test is null or a.student_test_id = v_test)
       and (v_parent is null or a.parent_id = v_parent)
       and (v_student is null or a.student_id = v_student)
       and (v_branch is null or a.branch_id = v_branch)
       and (v_owner is null or a.owner_id = v_owner)
       -- Loại hồ sơ gắn (Đ35, dùng khi mở một nhóm của Group By): LEAD, OPPORTUNITY hoặc STUDENT_TEST.
       and (cardinality(v_kind) = 0
            or app.appointment_kind(a.lead_id, a.opportunity_id, a.student_test_id, a.parent_id) = any (v_kind))
       -- Tìm theo tên, SĐT, mã của hồ sơ gắn (lead hoặc cơ hội): dò hồ sơ bằng chỉ mục trigram trước, rồi nối về lịch hẹn.
       and (v_q is null
            or a.lead_id in (select l.id from app.lead l where l.search_text like '%' || v_q || '%')
            or a.opportunity_id in (select o.id from app.opportunity o where o.search_text like '%' || v_q || '%')
            or a.parent_id in (select pa.id from app.parent pa where pa.search_text like '%' || v_q || '%')
            or a.student_id in (select sa.id from app.student sa where sa.search_text like '%' || v_q || '%'))
  ),
  page as (
    select * from f
     order by case when p_sort = 'time_desc' then f.scheduled_at end desc,
              f.scheduled_at asc, f.id
     limit v_limit offset v_offset
  )
  select jsonb_build_object(
           'total', (select count(*) from f),
           'rows', coalesce(jsonb_agg(jsonb_build_object(
             'id', p.id, 'activity_code', p.activity_code, 'scheduled_at', p.scheduled_at, 'title', p.title,
             'status', p.status, 'owner_id', p.owner_id, 'owner_name', app.staff_display_name(p.owner_id),
             'lead_id', p.lead_id, 'lead_code', l.code,
             'lead_label', l.parent_name || coalesce(' · ' || nullif((app.lead_first(l.id)).full_name, ''), ''),
             'opportunity_id', p.opportunity_id, 'opportunity_code', o.code,
             'student_test_id', p.student_test_id, 'student_test_code', t.code,
             'parent_id', p.parent_id, 'parent_code', ap.code, 'student_id', p.student_id, 'student_code', ast.code, 'is_auto_reminder', p.is_auto_reminder,
             'record_code', coalesce(l.code, o.code, t.code, ap.code, ast.code),
             'record_label', coalesce(l.parent_name || coalesce(' · ' || nullif((app.lead_first(l.id)).full_name, ''), ''),
                                      po.full_name || coalesce(' · ' || nullif((app.opp_first(o.id)).full_name, ''), ''),
                                      ts.full_name || ' · Phiếu kiểm tra',
                                      ap.full_name, ast.full_name),
             'cancel_reason_code', p.cancel_reason_code, 'branch_code', b.code)
             order by case when p_sort = 'time_desc' then p.scheduled_at end desc, p.scheduled_at asc, p.id), '[]'::jsonb))
    into v_result
    from page p
    join app.branch b on b.id = p.branch_id
    left join app.lead l on l.id = p.lead_id
    left join app.opportunity o on o.id = p.opportunity_id
    left join app.parent po on po.id = o.parent_id
    left join app.student_test t on t.id = p.student_test_id
    left join app.student ts on ts.id = t.student_id
    left join app.parent ap on ap.id = p.parent_id
    left join app.student ast on ast.id = p.student_id;
  return v_result;
end;
$function$;

-- app.list_assignable_staff(p_entity_type text, p_branch_id uuid)
CREATE OR REPLACE FUNCTION app.list_assignable_staff(p_entity_type text, p_branch_id uuid DEFAULT NULL::uuid)
 RETURNS TABLE(id uuid, display_name text, branch_code text, role_names text[])
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_scope text;
  v_branch uuid := coalesce(p_branch_id, app.current_branch_id());
begin
  if p_entity_type not in ('LEAD', 'OPPORTUNITY', 'STUDENT_TEST', 'APPOINTMENT') then
    perform app.raise_error('HMT_LOAI_BAN_GHI_SAI', 'Chưa giao việc được cho loại bản ghi này.');
  end if;
  v_scope := app.permission_scope(p_entity_type, 'GIAO_VIEC');
  if v_scope is null then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền giao việc.');
  end if;
  if v_scope <> 'TOAN_HE_THONG' and not app.in_my_branches(v_branch) then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn chỉ giao việc được trong cơ sở của mình.');
  end if;
  return query
    select u.id, u.display_name, b.code,
           array(select r.name from app.user_role ur join app.role r on r.code = ur.role_code
                  where ur.user_id = u.id and ur.is_active and 'crm' = any (r.portals) order by r.sort_order)
      from app.user_account u
      join app.branch b on b.id = u.branch_id
     where app.user_in_branch(u.id, v_branch) and not u.is_locked and u.student_code is null and u.parent_code is null
       and exists (select from app.user_role ur join app.role r on r.code = ur.role_code
                    where ur.user_id = u.id and ur.is_active and 'crm' = any (r.portals))
     order by u.display_name, u.id
     limit app.get_setting_int('list_page_size_max');
end;
$function$;

-- app.list_leads(p_filters jsonb, p_sort text, p_limit integer, p_offset integer)
CREATE OR REPLACE FUNCTION app.list_leads(p_filters jsonb DEFAULT '{}'::jsonb, p_sort text DEFAULT 'created_desc'::text, p_limit integer DEFAULT NULL::integer, p_offset integer DEFAULT 0)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_scope text := app.permission_scope('LEAD', 'XEM');
  v_my_branch uuid := app.current_branch_id();
  v_my_branches uuid[] := (select app.my_branch_ids());
  v_q text := app.fold_text(nullif(btrim(coalesce(p_filters ->> 'q', '')), ''));
  v_stage text[] := array(select jsonb_array_elements_text(p_filters -> 'stage'));
  v_substage text[] := array(select jsonb_array_elements_text(p_filters -> 'substage'));
  v_type text[] := array(select jsonb_array_elements_text(p_filters -> 'source_type'));
  v_source text[] := array(select jsonb_array_elements_text(p_filters -> 'source'));
  v_channel text[] := array(select jsonb_array_elements_text(p_filters -> 'channel'));
  v_study_mode text[] := array(select jsonb_array_elements_text(p_filters -> 'study_mode'));
  v_campaign uuid := nullif(p_filters ->> 'campaign_id', '')::uuid;
  v_batch uuid := nullif(p_filters ->> 'import_batch_id', '')::uuid;
  v_branch uuid := nullif(p_filters ->> 'branch_id', '')::uuid;
  v_owner uuid := nullif(p_filters ->> 'owner_id', '')::uuid;
  v_mine boolean := coalesce((p_filters ->> 'mine')::boolean, false);
  v_support_mine boolean := coalesce((p_filters ->> 'supporter_mine')::boolean, false);
  v_from timestamptz := nullif(p_filters ->> 'created_from', '')::timestamptz;
  v_to timestamptz := nullif(p_filters ->> 'created_to', '')::timestamptz;
  v_next_from timestamptz := nullif(p_filters ->> 'next_from', '')::timestamptz;
  v_next_to timestamptz := nullif(p_filters ->> 'next_to', '')::timestamptz;
  v_next_before timestamptz := nullif(p_filters ->> 'next_before', '')::timestamptz;
  v_no_appt boolean := coalesce((p_filters ->> 'no_appointment')::boolean, false);
  v_only_merged boolean := coalesce((p_filters ->> 'only_merged')::boolean, false);
  v_trash boolean := coalesce((p_filters ->> 'trash')::boolean, false);
  v_merged boolean := coalesce((p_filters ->> 'include_merged')::boolean, false) or coalesce((p_filters ->> 'only_merged')::boolean, false);
  v_appt text[] := array(select jsonb_array_elements_text(p_filters -> 'appointment'));
  v_mine_roles text[] := array(select jsonb_array_elements_text(p_filters -> 'mine_roles'));
  v_day_start timestamptz := date_trunc('day', now() at time zone 'Asia/Ho_Chi_Minh') at time zone 'Asia/Ho_Chi_Minh';
  v_day_end timestamptz := (date_trunc('day', now() at time zone 'Asia/Ho_Chi_Minh') + interval '1 day') at time zone 'Asia/Ho_Chi_Minh';
  v_limit integer := least(greatest(coalesce(p_limit, app.get_setting_int('list_page_size_default')), 1),
                           app.get_setting_int('list_page_size_max'));
  v_offset integer := greatest(coalesce(p_offset, 0), 0);
  v_result jsonb;
begin
  if v_scope is null then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền xem danh sách lead.');
  end if;
  -- not materialized: f dùng hai lần (đếm và lấy trang); mặc định Postgres quét cả bảng rồi sắp xếp.
  with f as not materialized (
    select l.*
      from app.lead l
     where (v_scope = 'TOAN_HE_THONG' or (v_scope = 'CO_SO' and (cardinality(v_my_branches) = 1 and l.branch_id = v_my_branches[1] or cardinality(v_my_branches) > 1 and l.branch_id = any (v_my_branches))))
       -- Bản "Đã gộp" ẩn khỏi danh sách mặc định nhưng vẫn tìm được bằng mã (R-CRM-22); "chỉ bản đã gộp" là bộ lọc riêng.
       and (case when v_trash then l.record_status in ('DA_GOP', 'DA_HUY')
                 when v_only_merged then l.record_status = 'DA_GOP'
                 else (l.record_status = 'DANG_DUNG' or (v_merged and l.record_status = 'DA_GOP')
                       or (v_q is not null and l.code = upper(btrim(p_filters ->> 'q')))) end)
       and (v_q is null or l.search_text like '%' || v_q || '%')
       and (cardinality(v_stage) = 0 or l.stage_code = any (v_stage))
       and (cardinality(v_substage) = 0 or l.substage_code = any (v_substage))
       and (cardinality(v_type) = 0 or l.source_type_code = any (v_type))
       and (cardinality(v_source) = 0 or l.source_code = any (v_source))
       and (cardinality(v_channel) = 0 or l.channel_code = any (v_channel))
       and (cardinality(v_study_mode) = 0 or l.study_mode_code = any (v_study_mode))
       and (v_campaign is null or l.campaign_id = v_campaign)
       and (v_batch is null or l.import_batch_id = v_batch)
       and (v_branch is null or l.branch_id = v_branch)
       and (v_owner is null or l.owner_id = v_owner)
       and (not v_mine or l.owner_id = auth.uid())
       and (not v_support_mine or l.supporter_id = auth.uid())
       and (cardinality(v_mine_roles) = 0
            or ('OWNER' = any (v_mine_roles) and l.owner_id = auth.uid())
            or ('SUPPORT' = any (v_mine_roles) and l.supporter_id = auth.uid()))
       and (v_from is null or l.created_at >= v_from)
       and (v_to is null or l.created_at < v_to)
       and (v_next_from is null or l.next_appointment_at >= v_next_from)
       and (v_next_to is null or l.next_appointment_at < v_next_to)
       and (v_next_before is null or l.next_appointment_at < v_next_before)
       and (not v_no_appt or l.next_appointment_at is null)
       and (cardinality(v_appt) = 0
            or ('OVERDUE' = any (v_appt) and l.next_appointment_at < v_day_start)
            or ('TODAY' = any (v_appt) and l.next_appointment_at >= v_day_start and l.next_appointment_at < v_day_end)
            or ('UPCOMING' = any (v_appt) and l.next_appointment_at >= v_day_end)
            or ('NONE' = any (v_appt) and l.next_appointment_at is null))
  ),
  page as (
    select * from f
     order by case when p_sort = 'created_asc' then f.created_at end asc,
              case when p_sort = 'next_appointment_asc' then f.next_appointment_at end asc nulls last,
              case when p_sort = 'name_asc' then f.parent_name end asc,
              f.created_at desc, f.id
     limit v_limit offset v_offset
  )
  select jsonb_build_object(
           'total', (select count(*) from f),
           'rows', coalesce(jsonb_agg(jsonb_build_object(
             'id', p.id, 'code', p.code, 'parent_name', p.parent_name, 'parent_phone', p.parent_phone,
             'student_name', (app.lead_first(p.id)).full_name, 'student_birth_year', (app.lead_first(p.id)).birth_year,
             'stage_code', p.stage_code, 'substage_code', p.substage_code,
             'source_type_code', p.source_type_code, 'source_code', p.source_code, 'channel_code', p.channel_code, 'study_mode_code', p.study_mode_code,
             'campaign_id', p.campaign_id, 'campaign_name', c.name,
             'owner_id', p.owner_id, 'owner_name', app.staff_display_name(p.owner_id),
             'supporter_id', p.supporter_id, 'supporter_name', app.staff_display_name(p.supporter_id),
             'branch_code', b.code, 'assigned_at', p.assigned_at,
             'next_appointment_at', p.next_appointment_at, 'created_at', p.created_at,
             'record_status', p.record_status, 'merged_into_code', m.code, 'cancel_reason', p.cancel_reason)
             order by case when p_sort = 'created_asc' then p.created_at end asc,
                      case when p_sort = 'next_appointment_asc' then p.next_appointment_at end asc nulls last,
                      case when p_sort = 'name_asc' then p.parent_name end asc,
                      p.created_at desc, p.id), '[]'::jsonb))
    into v_result
    from page p
    join app.branch b on b.id = p.branch_id
    left join app.lead m on m.id = p.merged_into_id
    left join app.campaign c on c.id = p.campaign_id;
  return v_result;
end;
$function$;

-- app.list_opportunities(p_filters jsonb, p_sort text, p_limit integer, p_offset integer)
CREATE OR REPLACE FUNCTION app.list_opportunities(p_filters jsonb DEFAULT '{}'::jsonb, p_sort text DEFAULT 'created_desc'::text, p_limit integer DEFAULT NULL::integer, p_offset integer DEFAULT 0)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_scope text := app.permission_scope('OPPORTUNITY', 'XEM');
  v_my_branch uuid := app.current_branch_id();
  v_my_branches uuid[] := (select app.my_branch_ids());
  v_q text := app.fold_text(nullif(btrim(coalesce(p_filters ->> 'q', '')), ''));
  v_stage text[] := array(select jsonb_array_elements_text(p_filters -> 'stage'));
  v_substage text[] := array(select jsonb_array_elements_text(p_filters -> 'substage'));
  v_type text[] := array(select jsonb_array_elements_text(p_filters -> 'source_type'));
  v_source text[] := array(select jsonb_array_elements_text(p_filters -> 'source'));
  v_channel text[] := array(select jsonb_array_elements_text(p_filters -> 'channel'));
  v_study_mode text[] := array(select jsonb_array_elements_text(p_filters -> 'study_mode'));
  v_campaign uuid := nullif(p_filters ->> 'campaign_id', '')::uuid;
  v_branch uuid := nullif(p_filters ->> 'branch_id', '')::uuid;
  v_owner uuid := nullif(p_filters ->> 'owner_id', '')::uuid;
  v_mine boolean := coalesce((p_filters ->> 'mine')::boolean, false);
  v_support_mine boolean := coalesce((p_filters ->> 'supporter_mine')::boolean, false);
  v_parent uuid := nullif(p_filters ->> 'parent_id', '')::uuid;
  v_lead uuid := nullif(p_filters ->> 'lead_id', '')::uuid;
  v_from timestamptz := nullif(p_filters ->> 'created_from', '')::timestamptz;
  v_to timestamptz := nullif(p_filters ->> 'created_to', '')::timestamptz;
  v_next_from timestamptz := nullif(p_filters ->> 'next_from', '')::timestamptz;
  v_next_to timestamptz := nullif(p_filters ->> 'next_to', '')::timestamptz;
  v_next_before timestamptz := nullif(p_filters ->> 'next_before', '')::timestamptz;
  v_no_appt boolean := coalesce((p_filters ->> 'no_appointment')::boolean, false);
  v_only_merged boolean := coalesce((p_filters ->> 'only_merged')::boolean, false);
  v_merged boolean := coalesce((p_filters ->> 'include_merged')::boolean, false) or coalesce((p_filters ->> 'only_merged')::boolean, false);
  v_appt text[] := array(select jsonb_array_elements_text(p_filters -> 'appointment'));
  v_mine_roles text[] := array(select jsonb_array_elements_text(p_filters -> 'mine_roles'));
  v_day_start timestamptz := date_trunc('day', now() at time zone 'Asia/Ho_Chi_Minh') at time zone 'Asia/Ho_Chi_Minh';
  v_day_end timestamptz := (date_trunc('day', now() at time zone 'Asia/Ho_Chi_Minh') + interval '1 day') at time zone 'Asia/Ho_Chi_Minh';
  v_limit integer := least(greatest(coalesce(p_limit, app.get_setting_int('list_page_size_default')), 1),
                           app.get_setting_int('list_page_size_max'));
  v_offset integer := greatest(coalesce(p_offset, 0), 0);
  v_result jsonb;
begin
  if v_scope is null then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền xem danh sách cơ hội.');
  end if;
  -- not materialized: f dùng hai lần (đếm và lấy trang); mặc định Postgres quét cả bảng rồi sắp xếp.
  with f as not materialized (
    select o.*
      from app.opportunity o
     where (v_scope = 'TOAN_HE_THONG' or (v_scope = 'CO_SO' and (cardinality(v_my_branches) = 1 and o.branch_id = v_my_branches[1] or cardinality(v_my_branches) > 1 and o.branch_id = any (v_my_branches))))
       and (case when v_only_merged then o.record_status = 'DA_GOP'
             else (v_merged or o.record_status = 'DANG_DUNG'
                   or (v_q is not null and o.code = upper(btrim(p_filters ->> 'q')))) end)
       and (v_q is null or o.search_text like '%' || v_q || '%')
       and (cardinality(v_stage) = 0 or o.stage_code = any (v_stage))
       and (cardinality(v_substage) = 0 or o.substage_code = any (v_substage))
       and (cardinality(v_type) = 0 or o.source_type_code = any (v_type))
       and (cardinality(v_source) = 0 or o.source_code = any (v_source))
       and (cardinality(v_channel) = 0 or o.channel_code = any (v_channel))
       and (cardinality(v_study_mode) = 0 or o.study_mode_code = any (v_study_mode))
       and (v_campaign is null or o.campaign_id = v_campaign)
       and (v_branch is null or o.branch_id = v_branch)
       and (v_owner is null or o.owner_id = v_owner)
       and (not v_mine or o.owner_id = auth.uid())
       and (not v_support_mine or o.supporter_id = auth.uid())
       and (cardinality(v_mine_roles) = 0
        or ('OWNER' = any (v_mine_roles) and o.owner_id = auth.uid())
        or ('SUPPORT' = any (v_mine_roles) and o.supporter_id = auth.uid()))
       and (v_parent is null or o.parent_id = v_parent)
       and (v_lead is null or o.lead_id = v_lead)
       and (not coalesce((p_filters ->> 'direct_only')::boolean, false) or o.lead_id is null)
       and (v_from is null or o.created_at >= v_from)
       and (v_to is null or o.created_at < v_to)
       and (v_next_from is null or o.next_appointment_at >= v_next_from)
       and (v_next_to is null or o.next_appointment_at < v_next_to)
       and (v_next_before is null or o.next_appointment_at < v_next_before)
       and (not v_no_appt or o.next_appointment_at is null)
       and (cardinality(v_appt) = 0
        or ('OVERDUE' = any (v_appt) and o.next_appointment_at < v_day_start)
        or ('TODAY' = any (v_appt) and o.next_appointment_at >= v_day_start and o.next_appointment_at < v_day_end)
        or ('UPCOMING' = any (v_appt) and o.next_appointment_at >= v_day_end)
        or ('NONE' = any (v_appt) and o.next_appointment_at is null))
  ),
  page as (
    select * from f
     order by case when p_sort = 'created_asc' then f.created_at end asc,
              case when p_sort = 'next_appointment_asc' then f.next_appointment_at end asc nulls last,
              case when p_sort = 'name_asc' then (app.opp_first(f.id)).full_name end asc nulls last,
              f.created_at desc, f.id
     limit v_limit offset v_offset
  )
  select jsonb_build_object(
           'total', (select count(*) from f),
           'rows', coalesce(jsonb_agg(jsonb_build_object(
             'id', p.id, 'code', p.code, 'lead_id', p.lead_id, 'lead_code', l.code,
             'parent_id', p.parent_id, 'parent_code', par.code, 'parent_name', par.full_name, 'parent_phone', par.phone,
             'student_name', (app.opp_first(p.id)).full_name, 'student_birth_year', (app.opp_first(p.id)).birth_year,
             'stage_code', p.stage_code, 'substage_code', p.substage_code,
             'source_type_code', p.source_type_code, 'source_code', p.source_code, 'channel_code', p.channel_code, 'study_mode_code', p.study_mode_code,
             'campaign_id', p.campaign_id, 'campaign_name', c.name,
             'owner_id', p.owner_id, 'owner_name', app.staff_display_name(p.owner_id),
             'supporter_id', p.supporter_id, 'supporter_name', app.staff_display_name(p.supporter_id),
             'branch_code', b.code, 'assigned_at', p.assigned_at,
             'next_appointment_at', p.next_appointment_at, 'created_at', p.created_at,
             'record_status', p.record_status, 'merged_into_code', m.code)
             order by case when p_sort = 'created_asc' then p.created_at end asc,
                      case when p_sort = 'next_appointment_asc' then p.next_appointment_at end asc nulls last,
                      case when p_sort = 'name_asc' then (app.opp_first(p.id)).full_name end asc nulls last,
                      p.created_at desc, p.id), '[]'::jsonb))
    into v_result
    from page p
    join app.branch b on b.id = p.branch_id
    join app.parent par on par.id = p.parent_id
    left join app.lead l on l.id = p.lead_id
    left join app.opportunity m on m.id = p.merged_into_id
    left join app.campaign c on c.id = p.campaign_id;
  return v_result;
end;
$function$;

-- app.list_record_appointments(p_filters jsonb, p_sort text, p_limit integer, p_offset integer)
CREATE OR REPLACE FUNCTION app.list_record_appointments(p_filters jsonb, p_sort text DEFAULT 'time_desc'::text, p_limit integer DEFAULT NULL::integer, p_offset integer DEFAULT 0)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_scope text := app.permission_scope('APPOINTMENT', 'XEM');
  v_my_branch uuid := app.current_branch_id();
  v_my_branches uuid[] := (select app.my_branch_ids());
  v_limit integer := least(greatest(coalesce(p_limit, app.get_setting_int('list_page_size_default')), 1), app.get_setting_int('list_page_size_max'));
  v_offset integer := greatest(coalesce(p_offset, 0), 0);
  v_status text[] := array(select jsonb_array_elements_text(p_filters -> 'status'));
  v_result jsonb;
begin
  if coalesce(v_scope, '') not in ('TOAN_HE_THONG', 'CO_SO') then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền xem lịch hẹn.');
  end if;
  with f as (
    select a.*
      from app.appointment a
      join app.record_appointment_ids((p_filters ->> 'parent_id')::uuid, (p_filters ->> 'student_id')::uuid) r on r.id = a.id
     where (v_scope = 'TOAN_HE_THONG' or (cardinality(v_my_branches) = 1 and a.branch_id = v_my_branches[1] or cardinality(v_my_branches) > 1 and a.branch_id = any (v_my_branches)))
       and (cardinality(v_status) = 0 or a.status = any (v_status))
  ), page as (
    select * from f
     order by case when p_sort = 'time_desc' then f.scheduled_at end desc, f.scheduled_at, f.id
     limit v_limit offset v_offset
  )
  select jsonb_build_object(
           'total', (select count(*) from f),
           'rows', coalesce(jsonb_agg(jsonb_build_object(
             'id', p.id, 'activity_code', p.activity_code, 'scheduled_at', p.scheduled_at, 'title', p.title, 'status', p.status,
             'owner_id', p.owner_id, 'owner_name', app.staff_display_name(p.owner_id), 'is_auto_reminder', p.is_auto_reminder,
             'branch_id', p.branch_id,
             'lead_id', p.lead_id, 'opportunity_id', p.opportunity_id, 'student_test_id', p.student_test_id,
             'parent_id', p.parent_id, 'student_id', p.student_id,
             'record_code', coalesce(l.code, o.code, t.code, ap.code, ast.code),
             -- Học sinh liên quan (cột «Học sinh» của tab phụ huynh): lịch gắn em, hoặc phiếu kiểm tra của em.
             'student_name', coalesce(ast.full_name, (select s.full_name from app.student s where s.id = t.student_id)))
             order by case when p_sort = 'time_desc' then p.scheduled_at end desc, p.scheduled_at, p.id), '[]'::jsonb))
    into v_result
    from page p
    left join app.lead l on l.id = p.lead_id
    left join app.opportunity o on o.id = p.opportunity_id
    left join app.student_test t on t.id = p.student_test_id
    left join app.parent ap on ap.id = p.parent_id
    left join app.student ast on ast.id = p.student_id;
  return v_result;
end;
$function$;

-- app.list_test_graders(p_branch_id uuid)
CREATE OR REPLACE FUNCTION app.list_test_graders(p_branch_id uuid DEFAULT NULL::uuid)
 RETURNS TABLE(id uuid, display_name text, branch_code text)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_branch uuid := coalesce(p_branch_id, app.current_branch_id());
begin
  if not (app.has_permission('STUDENT_TEST', 'TAO') or app.has_permission('STUDENT_TEST', 'SUA')) then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền chọn giáo viên chấm.');
  end if;
  return query
    select u.id, u.display_name, b.code
      from app.user_account u
      join app.branch b on b.id = u.branch_id
     where app.user_in_branch(u.id, v_branch) and not u.is_locked and u.student_code is null and u.parent_code is null
       and exists (select from app.user_role r where r.user_id = u.id and r.is_active and r.role_code = 'TEACHER')
     order by u.display_name, u.id;
end;
$function$;

-- app.merge_candidates(p_entity text, p_id uuid)
CREATE OR REPLACE FUNCTION app.merge_candidates(p_entity text, p_id uuid)
 RETURNS TABLE(id uuid, code text, label text, branch_code text, stage_code text, created_at timestamp with time zone, can_merge boolean, blocker_code text, blocker_message text)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_scope text;
  v_cur uuid := app.current_branch_id();
  v_my_branches uuid[] := (select app.my_branch_ids());
  v_max integer := app.get_setting_int('merge_preview_max_items');
  v_phone text;
  v_parent uuid;
  v_student uuid;
  v_student_name text;
  v_student_year integer;
  v_branch uuid;
  v_status text;
begin
  if p_entity not in ('LEAD', 'OPPORTUNITY') then
    perform app.raise_error('HMT_LOAI_BAN_GHI_SAI', 'Chỉ gợi ý bản trùng cho lead và cơ hội.');
  end if;
  -- Luật R-CRM-22: quyền Duyệt (gộp).
  v_scope := app.permission_scope(p_entity, 'DUYET');
  if v_scope is null then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền gộp loại hồ sơ này.');
  end if;

  if p_entity = 'LEAD' then
    select l.parent_phone, l.branch_id, l.record_status into v_phone, v_branch, v_status from app.lead l where l.id = p_id;
  else
    select o.parent_id, (app.opp_first(o.id)).student_id, (app.opp_first(o.id)).full_name, (app.opp_first(o.id)).birth_year, o.branch_id, o.record_status
      into v_parent, v_student, v_student_name, v_student_year, v_branch, v_status from app.opportunity o where o.id = p_id;
  end if;
  -- Hồ sơ gốc ngoài phạm vi xem được coi như không có (không lộ sự tồn tại).
  if v_branch is null or not app.can_see_branch(p_entity, 'XEM', v_branch) then
    perform app.raise_error('HMT_KHONG_TIM_THAY', 'Không tìm thấy hồ sơ.');
  end if;
  if v_status <> 'DANG_DUNG' then
    perform app.raise_error('HMT_BAN_GHI_DA_GOP', 'Hồ sơ này đã gộp vào bản khác, không gộp tiếp được.');
  end if;

  if p_entity = 'LEAD' then
    return query
      select l.id, l.code, l.parent_name || coalesce(' · ' || nullif((app.lead_first(l.id)).full_name, ''), ''), b.code, l.stage_code, l.created_at,
             x.blocker is null, x.blocker, x.msg
        from app.lead l
        join app.branch b on b.id = l.branch_id
        cross join lateral (
          -- Luật R-CRM-22: khác cơ sở thì chỉ phạm vi toàn hệ thống gộp được.
          select case when v_scope <> 'TOAN_HE_THONG' and (not app.in_my_branches(v_branch) or not app.in_my_branches(l.branch_id) or v_branch is distinct from l.branch_id)
                      then case when v_branch is distinct from l.branch_id then 'HMT_GOP_KHAC_CO_SO' else 'HMT_KHONG_CO_QUYEN' end end as blocker,
                 case when v_scope <> 'TOAN_HE_THONG' and (not app.in_my_branches(v_branch) or not app.in_my_branches(l.branch_id) or v_branch is distinct from l.branch_id)
                      then case when v_branch is distinct from l.branch_id
                                then 'Hai hồ sơ thuộc hai cơ sở khác nhau: chỉ Admin gộp được.'
                                else 'Bạn không có quyền gộp hồ sơ của cơ sở khác.' end end as msg) x
       where l.parent_phone = v_phone and l.id <> p_id and l.record_status = 'DANG_DUNG'
         and app.can_see_branch('LEAD', 'XEM', l.branch_id)
       order by l.created_at desc, l.id
       limit v_max;
  else
    return query
      select o.id, o.code, p.full_name || coalesce(' · ' || nullif((app.opp_first(o.id)).full_name, ''), ''), b.code, o.stage_code, o.created_at,
             x.blocker is null, x.blocker, x.msg
        from app.opportunity o
        join app.parent p on p.id = o.parent_id
        join app.branch b on b.id = o.branch_id
        cross join lateral (
          -- Luật R-CRM-22 (cơ sở) rồi R-CRM-37a (khác học sinh thì gộp học sinh trước).
          select case
                   when v_scope <> 'TOAN_HE_THONG' and (not app.in_my_branches(v_branch) or not app.in_my_branches(o.branch_id) or v_branch is distinct from o.branch_id)
                     then case when v_branch is distinct from o.branch_id then 'HMT_GOP_KHAC_CO_SO' else 'HMT_KHONG_CO_QUYEN' end
                   when (v_student is not null and (app.opp_first(o.id)).student_id is not null and v_student <> (app.opp_first(o.id)).student_id)
                        or (v_student_name is not null and v_student_year is not null and (app.opp_first(o.id)).full_name is not null
                            and (app.opp_first(o.id)).birth_year is not null
                            and (app.normalize_person_name(v_student_name) <> app.normalize_person_name((app.opp_first(o.id)).full_name)
                                 or v_student_year <> (app.opp_first(o.id)).birth_year))
                     then 'HMT_GOP_KHAC_HOC_SINH' end as blocker,
                 case
                   when v_scope <> 'TOAN_HE_THONG' and (not app.in_my_branches(v_branch) or not app.in_my_branches(o.branch_id) or v_branch is distinct from o.branch_id)
                     then case when v_branch is distinct from o.branch_id then 'Hai hồ sơ thuộc hai cơ sở khác nhau: chỉ Admin gộp được.'
                               else 'Bạn không có quyền gộp hồ sơ của cơ sở khác.' end
                   when (v_student is not null and (app.opp_first(o.id)).student_id is not null and v_student <> (app.opp_first(o.id)).student_id)
                        or (v_student_name is not null and v_student_year is not null and (app.opp_first(o.id)).full_name is not null
                            and (app.opp_first(o.id)).birth_year is not null
                            and (app.normalize_person_name(v_student_name) <> app.normalize_person_name((app.opp_first(o.id)).full_name)
                                 or v_student_year <> (app.opp_first(o.id)).birth_year))
                     then 'Hai cơ hội khác học sinh: gộp học sinh trước.' end as msg) x
       where o.parent_id = v_parent and o.id <> p_id and o.record_status = 'DANG_DUNG'
         and app.can_see_branch('OPPORTUNITY', 'XEM', o.branch_id)
       order by o.created_at desc, o.id
       limit v_max;
  end if;
end;
$function$;

-- app.merge_candidates_people(p_entity text, p_id uuid)
CREATE OR REPLACE FUNCTION app.merge_candidates_people(p_entity text, p_id uuid)
 RETURNS TABLE(id uuid, code text, label text, branch_code text, stage_code text, created_at timestamp with time zone, can_merge boolean, blocker_code text, blocker_message text)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_scope text;
  v_cur uuid := app.current_branch_id();
  v_my_branches uuid[] := (select app.my_branch_ids());
  v_max integer := app.get_setting_int('merge_preview_max_items');
  v_branch uuid;
  v_status text;
  v_phone text;
  v_phone2 text;
  v_parent uuid;
  v_name text;
  v_year integer;
begin
  if p_entity not in ('PARENT', 'STUDENT') then
    perform app.raise_error('HMT_LOAI_BAN_GHI_SAI', 'Chỉ gợi ý bản trùng cho phụ huynh và học sinh.');
  end if;
  -- Luật R-CRM-25: quyền Duyệt (gộp).
  v_scope := app.permission_scope(p_entity, 'DUYET');
  if v_scope is null then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền gộp loại hồ sơ này.');
  end if;
  if p_entity = 'PARENT' then
    select p.branch_id, p.record_status, p.phone, p.phone_2 into v_branch, v_status, v_phone, v_phone2 from app.parent p where p.id = p_id;
  else
    select s.branch_id, s.record_status, s.parent_id, s.full_name, s.birth_year into v_branch, v_status, v_parent, v_name, v_year
      from app.student s where s.id = p_id;
  end if;
  -- Hồ sơ gốc ngoài phạm vi xem được coi như không có (không lộ sự tồn tại).
  if v_branch is null or not app.can_see_branch(p_entity, 'XEM', v_branch) then
    perform app.raise_error('HMT_KHONG_TIM_THAY', 'Không tìm thấy hồ sơ.');
  end if;
  if v_status <> 'DANG_DUNG' then
    perform app.raise_error('HMT_BAN_GHI_DA_GOP', 'Hồ sơ này đã gộp vào bản khác, không gộp tiếp được.');
  end if;

  if p_entity = 'PARENT' then
    return query
      select p.id, p.code, p.full_name, b.code, ''::text, p.created_at, x.blocker is null, x.blocker, x.msg
        from app.parent p
        join app.branch b on b.id = p.branch_id
        cross join lateral (
          -- Luật R-CRM-25: khác cơ sở thì chỉ phạm vi toàn hệ thống gộp được.
          select case when v_scope <> 'TOAN_HE_THONG' and (not app.in_my_branches(v_branch) or not app.in_my_branches(p.branch_id) or v_branch is distinct from p.branch_id)
                      then case when v_branch is distinct from p.branch_id then 'HMT_GOP_KHAC_CO_SO' else 'HMT_KHONG_CO_QUYEN' end end as blocker,
                 case when v_scope <> 'TOAN_HE_THONG' and (not app.in_my_branches(v_branch) or not app.in_my_branches(p.branch_id) or v_branch is distinct from p.branch_id)
                      then case when v_branch is distinct from p.branch_id then 'Hai hồ sơ thuộc hai cơ sở khác nhau: chỉ Admin gộp được.'
                                else 'Bạn không có quyền gộp hồ sơ của cơ sở khác.' end end as msg) x
       where p.id <> p_id and p.record_status = 'DANG_DUNG'
         and ((v_phone is not null and (p.phone = v_phone or p.phone_2 = v_phone))
              or (v_phone2 is not null and (p.phone = v_phone2 or p.phone_2 = v_phone2)))
         and app.can_see_branch('PARENT', 'XEM', p.branch_id)
       order by p.created_at desc, p.id
       limit v_max;
  else
    return query
      select s.id, s.code, s.full_name || coalesce(' · ' || s.birth_year::text, ''), b.code, ''::text, s.created_at,
             x.blocker is null, x.blocker, x.msg
        from app.student s
        join app.branch b on b.id = s.branch_id
        cross join lateral (
          select case when v_scope <> 'TOAN_HE_THONG' and (not app.in_my_branches(v_branch) or not app.in_my_branches(s.branch_id) or v_branch is distinct from s.branch_id)
                      then case when v_branch is distinct from s.branch_id then 'HMT_GOP_KHAC_CO_SO' else 'HMT_KHONG_CO_QUYEN' end
                      else c.first_code end as blocker,
                 case when v_scope <> 'TOAN_HE_THONG' and (not app.in_my_branches(v_branch) or not app.in_my_branches(s.branch_id) or v_branch is distinct from s.branch_id)
                      then case when v_branch is distinct from s.branch_id then 'Hai hồ sơ thuộc hai cơ sở khác nhau: chỉ Admin gộp được.'
                                else 'Bạn không có quyền gộp hồ sơ của cơ sở khác.' end
                      else c.first_msg end as msg
            from (select (app.merge_check_students(p_id, s.id) -> 'blockers' -> 0 ->> 'code') as first_code,
                         (app.merge_check_students(p_id, s.id) -> 'blockers' -> 0 ->> 'message') as first_msg) c) x
       where s.parent_id = v_parent and s.id <> p_id and s.record_status = 'DANG_DUNG'
         and app.can_see_branch('STUDENT', 'XEM', s.branch_id)
       -- Em cùng tên (chuẩn hoá) và năm sinh xếp trước: thường là hồ sơ nhập trùng.
       order by (app.normalize_person_name(s.full_name) = app.normalize_person_name(v_name) and s.birth_year is not distinct from v_year) desc,
                s.created_at desc, s.id
       limit v_max;
  end if;
end;
$function$;

-- app.merge_common(p_entity text, p_keep uuid, p_merge uuid, p_lock boolean)
CREATE OR REPLACE FUNCTION app.merge_common(p_entity text, p_keep uuid, p_merge uuid, p_lock boolean DEFAULT false)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_scope text;
  v_cur uuid := app.current_branch_id();
  v_my_branches uuid[] := (select app.my_branch_ids());
  v_keep_code text;
  v_merge_code text;
  v_keep_branch uuid;
  v_merge_branch uuid;
  v_keep_status text;
  v_merge_status text;
begin
  if p_keep is null or p_merge is null then
    perform app.raise_error('HMT_THIEU_THONG_TIN', 'Chọn bản giữ lại và bản gộp vào.');
  end if;
  if p_keep = p_merge then
    perform app.raise_error('HMT_GOP_CUNG_BAN_GHI', 'Phải chọn hai hồ sơ khác nhau để gộp.');
  end if;
  if p_entity not in ('LEAD', 'OPPORTUNITY', 'PARENT', 'STUDENT') then
    perform app.raise_error('HMT_LOAI_BAN_GHI_SAI', 'Chưa gộp được loại bản ghi này.');
  end if;

  -- Đọc (và khoá nếu gộp thật) hai hồ sơ theo thứ tự id để hai người gộp chéo không kẹt nhau.
  if p_entity = 'LEAD' then
    if p_lock then perform 1 from app.lead where id in (p_keep, p_merge) order by id for update; end if;
    select code, branch_id, record_status into v_keep_code, v_keep_branch, v_keep_status from app.lead where id = p_keep;
    select code, branch_id, record_status into v_merge_code, v_merge_branch, v_merge_status from app.lead where id = p_merge;
  elsif p_entity = 'OPPORTUNITY' then
    if p_lock then perform 1 from app.opportunity where id in (p_keep, p_merge) order by id for update; end if;
    select code, branch_id, record_status into v_keep_code, v_keep_branch, v_keep_status from app.opportunity where id = p_keep;
    select code, branch_id, record_status into v_merge_code, v_merge_branch, v_merge_status from app.opportunity where id = p_merge;
  elsif p_entity = 'PARENT' then
    if p_lock then perform 1 from app.parent where id in (p_keep, p_merge) order by id for update; end if;
    select code, branch_id, record_status into v_keep_code, v_keep_branch, v_keep_status from app.parent where id = p_keep;
    select code, branch_id, record_status into v_merge_code, v_merge_branch, v_merge_status from app.parent where id = p_merge;
  else
    if p_lock then perform 1 from app.student where id in (p_keep, p_merge) order by id for update; end if;
    select code, branch_id, record_status into v_keep_code, v_keep_branch, v_keep_status from app.student where id = p_keep;
    select code, branch_id, record_status into v_merge_code, v_merge_branch, v_merge_status from app.student where id = p_merge;
  end if;
  if v_keep_code is null or v_merge_code is null then
    perform app.raise_error('HMT_KHONG_TIM_THAY', 'Không tìm thấy hồ sơ cần gộp.');
  end if;

  -- Luật R-CRM-22, 25: quyền Duyệt với cả hai hồ sơ; khác cơ sở chỉ Admin.
  v_scope := app.permission_scope(p_entity, 'DUYET');
  if v_scope is null then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền gộp loại hồ sơ này.');
  end if;
  if v_scope <> 'TOAN_HE_THONG' and (not app.in_my_branches(v_keep_branch) or not app.in_my_branches(v_merge_branch) or v_keep_branch is distinct from v_merge_branch) then
    if v_keep_branch is distinct from v_merge_branch then
      perform app.raise_error('HMT_GOP_KHAC_CO_SO', 'Hai hồ sơ thuộc hai cơ sở khác nhau: chỉ Admin gộp được.');
    end if;
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền gộp hồ sơ của cơ sở khác.');
  end if;
  if v_keep_status <> 'DANG_DUNG' or v_merge_status <> 'DANG_DUNG' then
    perform app.raise_error('HMT_BAN_GHI_DA_GOP',
      format('Hồ sơ %s đã gộp vào bản khác, không gộp được.', case when v_keep_status <> 'DANG_DUNG' then v_keep_code else v_merge_code end));
  end if;
  return jsonb_build_object('keep_code', v_keep_code, 'merge_code', v_merge_code);
end;
$function$;

-- app.opportunity_board(p_filters jsonb, p_per_column integer)
CREATE OR REPLACE FUNCTION app.opportunity_board(p_filters jsonb DEFAULT '{}'::jsonb, p_per_column integer DEFAULT NULL::integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_scope text := app.permission_scope('OPPORTUNITY', 'XEM');
  v_my_branch uuid := app.current_branch_id();
  v_my_branches uuid[] := (select app.my_branch_ids());
  v_q text := app.fold_text(nullif(btrim(coalesce(p_filters ->> 'q', '')), ''));
  v_stage text[] := array(select jsonb_array_elements_text(p_filters -> 'stage'));
  v_substage text[] := array(select jsonb_array_elements_text(p_filters -> 'substage'));
  v_type text[] := array(select jsonb_array_elements_text(p_filters -> 'source_type'));
  v_source text[] := array(select jsonb_array_elements_text(p_filters -> 'source'));
  v_channel text[] := array(select jsonb_array_elements_text(p_filters -> 'channel'));
  v_study_mode text[] := array(select jsonb_array_elements_text(p_filters -> 'study_mode'));
  v_campaign uuid := nullif(p_filters ->> 'campaign_id', '')::uuid;
  v_branch uuid := nullif(p_filters ->> 'branch_id', '')::uuid;
  v_owner uuid := nullif(p_filters ->> 'owner_id', '')::uuid;
  v_mine boolean := coalesce((p_filters ->> 'mine')::boolean, false);
  v_support_mine boolean := coalesce((p_filters ->> 'supporter_mine')::boolean, false);
  v_parent uuid := nullif(p_filters ->> 'parent_id', '')::uuid;
  v_lead uuid := nullif(p_filters ->> 'lead_id', '')::uuid;
  v_from timestamptz := nullif(p_filters ->> 'created_from', '')::timestamptz;
  v_to timestamptz := nullif(p_filters ->> 'created_to', '')::timestamptz;
  v_next_from timestamptz := nullif(p_filters ->> 'next_from', '')::timestamptz;
  v_next_to timestamptz := nullif(p_filters ->> 'next_to', '')::timestamptz;
  v_next_before timestamptz := nullif(p_filters ->> 'next_before', '')::timestamptz;
  v_no_appt boolean := coalesce((p_filters ->> 'no_appointment')::boolean, false);
  v_only_merged boolean := coalesce((p_filters ->> 'only_merged')::boolean, false);
  v_merged boolean := coalesce((p_filters ->> 'include_merged')::boolean, false) or coalesce((p_filters ->> 'only_merged')::boolean, false);
  v_appt text[] := array(select jsonb_array_elements_text(p_filters -> 'appointment'));
  v_mine_roles text[] := array(select jsonb_array_elements_text(p_filters -> 'mine_roles'));
  v_day_start timestamptz := date_trunc('day', now() at time zone 'Asia/Ho_Chi_Minh') at time zone 'Asia/Ho_Chi_Minh';
  v_day_end timestamptz := (date_trunc('day', now() at time zone 'Asia/Ho_Chi_Minh') + interval '1 day') at time zone 'Asia/Ho_Chi_Minh';
  v_per integer := least(greatest(coalesce(p_per_column, app.get_setting_int('kanban_cards_per_column')), 1),
                         app.get_setting_int('list_page_size_max'));
  v_result jsonb;
begin
  if v_scope is null then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền xem cơ hội.');
  end if;
  with base as not materialized (
    select o.*
      from app.opportunity o
     where (v_scope = 'TOAN_HE_THONG' or (v_scope = 'CO_SO' and (cardinality(v_my_branches) = 1 and o.branch_id = v_my_branches[1] or cardinality(v_my_branches) > 1 and o.branch_id = any (v_my_branches))))
       and o.record_status = 'DANG_DUNG'
       and (v_q is null or o.search_text like '%' || v_q || '%')
       and (cardinality(v_type) = 0 or o.source_type_code = any (v_type))
       and (cardinality(v_source) = 0 or o.source_code = any (v_source))
       and (cardinality(v_channel) = 0 or o.channel_code = any (v_channel))
       and (cardinality(v_study_mode) = 0 or o.study_mode_code = any (v_study_mode))
       and (v_campaign is null or o.campaign_id = v_campaign)
       and (v_branch is null or o.branch_id = v_branch)
       and (v_owner is null or o.owner_id = v_owner)
       and (not v_mine or o.owner_id = auth.uid())
       and (not v_support_mine or o.supporter_id = auth.uid())
       and (cardinality(v_mine_roles) = 0
        or ('OWNER' = any (v_mine_roles) and o.owner_id = auth.uid())
        or ('SUPPORT' = any (v_mine_roles) and o.supporter_id = auth.uid()))
       and (v_parent is null or o.parent_id = v_parent)
       and (v_lead is null or o.lead_id = v_lead)
       and (not coalesce((p_filters ->> 'direct_only')::boolean, false) or o.lead_id is null)
       and (v_from is null or o.created_at >= v_from)
       and (v_to is null or o.created_at < v_to)
  ),
  stats as (
    select b.stage_code,
           count(*) filter (where (v_next_from is null or b.next_appointment_at >= v_next_from)

               and (v_next_to is null or b.next_appointment_at < v_next_to)

               and (v_next_before is null or b.next_appointment_at < v_next_before)

               and (not v_no_appt or b.next_appointment_at is null)

               and (cardinality(v_appt) = 0
                    or ('OVERDUE' = any (v_appt) and b.next_appointment_at < v_day_start)
                    or ('TODAY' = any (v_appt) and b.next_appointment_at >= v_day_start and b.next_appointment_at < v_day_end)
                    or ('UPCOMING' = any (v_appt) and b.next_appointment_at >= v_day_end)
                    or ('NONE' = any (v_appt) and b.next_appointment_at is null))) as total,
           count(*) filter (where b.next_appointment_at is null) as n_none,
           count(*) filter (where b.next_appointment_at < v_day_start) as n_overdue,
           count(*) filter (where b.next_appointment_at >= v_day_start and b.next_appointment_at < v_day_end) as n_today,
           count(*) filter (where b.next_appointment_at >= v_day_end) as n_ok
      from base b group by b.stage_code
  )
  select coalesce(jsonb_agg(jsonb_build_object(
           'stage_code', s.code, 'name', s.name, 'total', coalesce(st.total, 0),
           'bar', jsonb_build_object('ok', coalesce(st.n_ok, 0), 'today', coalesce(st.n_today, 0),
                                     'overdue', coalesce(st.n_overdue, 0), 'none', coalesce(st.n_none, 0)),
           'rows', cards.rows) order by s.sort_order), '[]'::jsonb)
    into v_result
    from app.catalog_item s
    left join stats st on st.stage_code = s.code
    cross join lateral (
      select coalesce(jsonb_agg(jsonb_build_object(
               'id', t.id, 'code', t.code, 'parent_name', par.full_name, 'parent_phone', par.phone,
               'student_name', (app.opp_first(t.id)).full_name, 'source_type_code', t.source_type_code, 'source_code', t.source_code,
               'channel_code', t.channel_code, 'study_mode_code', t.study_mode_code, 'substage_code', t.substage_code, 'owner_id', t.owner_id,
               'owner_name', app.staff_display_name(t.owner_id), 'branch_code', b.code,
               'next_appointment_at', t.next_appointment_at, 'created_at', t.created_at)
               order by t.created_at desc, t.id), '[]'::jsonb) as rows
        from (select * from base bb where bb.stage_code = s.code
               and (v_next_from is null or bb.next_appointment_at >= v_next_from)
               and (v_next_to is null or bb.next_appointment_at < v_next_to)
               and (v_next_before is null or bb.next_appointment_at < v_next_before)
               and (not v_no_appt or bb.next_appointment_at is null)
               and (cardinality(v_appt) = 0
                    or ('OVERDUE' = any (v_appt) and bb.next_appointment_at < v_day_start)
                    or ('TODAY' = any (v_appt) and bb.next_appointment_at >= v_day_start and bb.next_appointment_at < v_day_end)
                    or ('UPCOMING' = any (v_appt) and bb.next_appointment_at >= v_day_end)
                    or ('NONE' = any (v_appt) and bb.next_appointment_at is null))
               order by bb.created_at desc, bb.id limit v_per) t
        join app.parent par on par.id = t.parent_id
        join app.branch b on b.id = t.branch_id
    ) cards
   where s.catalog_code = 'OPP_STAGE' and s.is_active;
  return v_result;
end;
$function$;

-- app.opportunity_group_counts(p_filters jsonb, p_fields text[])
CREATE OR REPLACE FUNCTION app.opportunity_group_counts(p_filters jsonb DEFAULT '{}'::jsonb, p_fields text[] DEFAULT ARRAY[]::text[])
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_scope text := app.permission_scope('OPPORTUNITY', 'XEM');
  v_my_branch uuid := app.current_branch_id();
  v_my_branches uuid[] := (select app.my_branch_ids());
  v_q text := app.fold_text(nullif(btrim(coalesce(p_filters ->> 'q', '')), ''));
  v_stage text[] := array(select jsonb_array_elements_text(p_filters -> 'stage'));
  v_substage text[] := array(select jsonb_array_elements_text(p_filters -> 'substage'));
  v_type text[] := array(select jsonb_array_elements_text(p_filters -> 'source_type'));
  v_source text[] := array(select jsonb_array_elements_text(p_filters -> 'source'));
  v_channel text[] := array(select jsonb_array_elements_text(p_filters -> 'channel'));
  v_study_mode text[] := array(select jsonb_array_elements_text(p_filters -> 'study_mode'));
  v_campaign uuid := nullif(p_filters ->> 'campaign_id', '')::uuid;
  v_branch uuid := nullif(p_filters ->> 'branch_id', '')::uuid;
  v_owner uuid := nullif(p_filters ->> 'owner_id', '')::uuid;
  v_mine boolean := coalesce((p_filters ->> 'mine')::boolean, false);
  v_support_mine boolean := coalesce((p_filters ->> 'supporter_mine')::boolean, false);
  v_parent uuid := nullif(p_filters ->> 'parent_id', '')::uuid;
  v_lead uuid := nullif(p_filters ->> 'lead_id', '')::uuid;
  v_from timestamptz := nullif(p_filters ->> 'created_from', '')::timestamptz;
  v_to timestamptz := nullif(p_filters ->> 'created_to', '')::timestamptz;
  v_next_from timestamptz := nullif(p_filters ->> 'next_from', '')::timestamptz;
  v_next_to timestamptz := nullif(p_filters ->> 'next_to', '')::timestamptz;
  v_next_before timestamptz := nullif(p_filters ->> 'next_before', '')::timestamptz;
  v_no_appt boolean := coalesce((p_filters ->> 'no_appointment')::boolean, false);
  v_only_merged boolean := coalesce((p_filters ->> 'only_merged')::boolean, false);
  v_merged boolean := coalesce((p_filters ->> 'include_merged')::boolean, false) or coalesce((p_filters ->> 'only_merged')::boolean, false);
  v_appt text[] := array(select jsonb_array_elements_text(p_filters -> 'appointment'));
  v_mine_roles text[] := array(select jsonb_array_elements_text(p_filters -> 'mine_roles'));
  v_day_start timestamptz := date_trunc('day', now() at time zone 'Asia/Ho_Chi_Minh') at time zone 'Asia/Ho_Chi_Minh';
  v_day_end timestamptz := (date_trunc('day', now() at time zone 'Asia/Ho_Chi_Minh') + interval '1 day') at time zone 'Asia/Ho_Chi_Minh';
  v_f1 text := p_fields[1];
  v_f2 text := p_fields[2]; -- allow-number: luật Group By tối đa hai cấp (K1_nhom), không phải số nghiệp vụ cấu hình
  v_result jsonb;
begin
  if v_scope is null then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền xem danh sách cơ hội.');
  end if;
  -- Luật: chỉ nhóm theo các trường cho phép, tối đa hai cấp, hai cấp khác nhau (Group By K1_nhom).
  if coalesce(cardinality(p_fields), 0) not between 1 and 2 -- allow-number: luật Group By tối đa hai cấp (K1_nhom), không phải số nghiệp vụ cấu hình
     or exists (select from unnest(p_fields) x where x not in ('stage', 'substage', 'source_type', 'source', 'owner', 'branch', 'study_mode'))
     or (v_f2 is not null and v_f1 = v_f2) then
    perform app.raise_error('HMT_NHOM_SAI', 'Chọn một hoặc hai trường nhóm khác nhau (giai đoạn, nhóm con, loại nguồn, nguồn, người phụ trách, cơ sở, hình thức học).');
  end if;
  with f as not materialized (
    select o.*
      from app.opportunity o
     where (v_scope = 'TOAN_HE_THONG' or (cardinality(v_my_branches) = 1 and o.branch_id = v_my_branches[1] or cardinality(v_my_branches) > 1 and o.branch_id = any (v_my_branches)))
       and (case when v_only_merged then o.record_status = 'DA_GOP'
             else (v_merged or o.record_status = 'DANG_DUNG'
                   or (v_q is not null and o.code = upper(btrim(p_filters ->> 'q')))) end)
       and (v_q is null or o.search_text like '%' || v_q || '%')
       and (cardinality(v_stage) = 0 or o.stage_code = any (v_stage))
       and (cardinality(v_substage) = 0 or o.substage_code = any (v_substage))
       and (cardinality(v_type) = 0 or o.source_type_code = any (v_type))
       and (cardinality(v_source) = 0 or o.source_code = any (v_source))
       and (cardinality(v_channel) = 0 or o.channel_code = any (v_channel))
       and (cardinality(v_study_mode) = 0 or o.study_mode_code = any (v_study_mode))
       and (v_campaign is null or o.campaign_id = v_campaign)
       and (v_branch is null or o.branch_id = v_branch)
       and (v_owner is null or o.owner_id = v_owner)
       and (not v_mine or o.owner_id = auth.uid())
       and (not v_support_mine or o.supporter_id = auth.uid())
       and (cardinality(v_mine_roles) = 0
        or ('OWNER' = any (v_mine_roles) and o.owner_id = auth.uid())
        or ('SUPPORT' = any (v_mine_roles) and o.supporter_id = auth.uid()))
       and (v_parent is null or o.parent_id = v_parent)
       and (v_lead is null or o.lead_id = v_lead)
       and (not coalesce((p_filters ->> 'direct_only')::boolean, false) or o.lead_id is null)
       and (v_from is null or o.created_at >= v_from)
       and (v_to is null or o.created_at < v_to)
       and (v_next_from is null or o.next_appointment_at >= v_next_from)
       and (v_next_to is null or o.next_appointment_at < v_next_to)
       and (v_next_before is null or o.next_appointment_at < v_next_before)
       and (not v_no_appt or o.next_appointment_at is null)
       and (cardinality(v_appt) = 0
        or ('OVERDUE' = any (v_appt) and o.next_appointment_at < v_day_start)
        or ('TODAY' = any (v_appt) and o.next_appointment_at >= v_day_start and o.next_appointment_at < v_day_end)
        or ('UPCOMING' = any (v_appt) and o.next_appointment_at >= v_day_end)
        or ('NONE' = any (v_appt) and o.next_appointment_at is null))
  ),
  keyed as (
    select case v_f1 when 'stage' then f.stage_code when 'substage' then f.substage_code when 'source_type' then f.source_type_code
                     when 'source' then f.source_code when 'owner' then f.owner_id::text when 'branch' then f.branch_id::text when 'study_mode' then f.study_mode_code end as k1,
           case v_f2 when 'stage' then f.stage_code when 'substage' then f.substage_code when 'source_type' then f.source_type_code
                     when 'source' then f.source_code when 'owner' then f.owner_id::text when 'branch' then f.branch_id::text when 'study_mode' then f.study_mode_code end as k2
      from f
  ),
  grouped as (select k1, k2, count(*) as n from keyed group by k1, k2)
  select jsonb_build_object(
           'total', (select coalesce(sum(n), 0) from grouped),
           'groups', coalesce(jsonb_agg(jsonb_build_object(
             'k1', coalesce(g.k1, ''), 'l1', app.opportunity_group_label(v_f1, g.k1),
             'k2', case when v_f2 is null then null else coalesce(g.k2, '') end,
             'l2', case when v_f2 is null then null else app.opportunity_group_label(v_f2, g.k2) end,
             'count', g.n) order by g.k1 nulls first, g.k2 nulls first), '[]'::jsonb))
    into v_result
    from grouped g;
  return v_result;
end;
$function$;

-- app.student_test_filtered(p_filters jsonb, p_scope text, p_with_status boolean)
CREATE OR REPLACE FUNCTION app.student_test_filtered(p_filters jsonb, p_scope text, p_with_status boolean DEFAULT true)
 RETURNS SETOF app.student_test
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_my_branch uuid := app.current_branch_id();
  v_my_branches uuid[] := (select app.my_branch_ids());
  v_me uuid := auth.uid();
  v_q text := app.fold_text(nullif(btrim(coalesce(p_filters ->> 'q', '')), ''));
  v_status text[] := array(select jsonb_array_elements_text(p_filters -> 'status'));
  v_subject text[] := array(select jsonb_array_elements_text(p_filters -> 'subject'));
  v_mode text[] := array(select jsonb_array_elements_text(p_filters -> 'mode'));
  v_level text[] := array(select jsonb_array_elements_text(p_filters -> 'level'));
  v_branch uuid := nullif(p_filters ->> 'branch_id', '')::uuid;
  v_test_branch uuid := nullif(p_filters ->> 'test_branch_id', '')::uuid;
  v_room uuid := nullif(p_filters ->> 'room_id', '')::uuid;
  v_owner uuid := nullif(p_filters ->> 'owner_id', '')::uuid;
  v_grader uuid := nullif(p_filters ->> 'grader_id', '')::uuid;
  v_mine boolean := coalesce((p_filters ->> 'mine')::boolean, false);
  v_created_by_me boolean := coalesce((p_filters ->> 'created_by_me')::boolean, false);
  v_grader_mine boolean := coalesce((p_filters ->> 'grader_mine')::boolean, false);
  v_mine_roles text[] := array(select jsonb_array_elements_text(p_filters -> 'mine_roles'));
  v_when text[] := array(select jsonb_array_elements_text(p_filters -> 'when'));
  v_opp uuid := nullif(p_filters ->> 'opportunity_id', '')::uuid;
  v_student uuid := nullif(p_filters ->> 'student_id', '')::uuid;
  v_from timestamptz := nullif(p_filters ->> 'from', '')::timestamptz;
  v_to timestamptz := nullif(p_filters ->> 'to', '')::timestamptz;
  v_late timestamptz := nullif(p_filters ->> 'late_before', '')::timestamptz;
  -- Khoá mới (mig 773).
  v_grade text[] := array(select jsonb_array_elements_text(p_filters -> 'grade'));
  v_created_branch uuid := nullif(p_filters ->> 'created_branch_id', '')::uuid;
  v_created_by uuid := nullif(p_filters ->> 'created_by_id', '')::uuid;
  v_exam_name text := nullif(p_filters ->> 'exam_name', '');
  v_exam_q text := app.fold_text(nullif(btrim(coalesce(p_filters ->> 'exam_q', '')), ''));
  v_suggested_level text[] := array(select jsonb_array_elements_text(p_filters -> 'suggested_level'));
  v_suggested_framework text[] := array(select jsonb_array_elements_text(p_filters -> 'suggested_framework'));
  v_cancel_reason text[] := array(select jsonb_array_elements_text(p_filters -> 'cancel_reason'));
  v_opp_stage text[] := array(select jsonb_array_elements_text(p_filters -> 'opp_stage'));
  v_opp_substage text[] := array(select jsonb_array_elements_text(p_filters -> 'opp_substage'));
  v_created_from timestamptz := nullif(p_filters ->> 'created_from', '')::timestamptz;
  v_created_to timestamptz := nullif(p_filters ->> 'created_to', '')::timestamptz;
  -- Khoá «để trống» (mig 774): mở nhóm «Chưa có». Mỗi trường một khoá riêng để nhóm hai cấp ghép được.
  v_grader_empty boolean := coalesce((p_filters ->> 'grader_empty')::boolean, false);
  v_room_empty boolean := coalesce((p_filters ->> 'room_empty')::boolean, false);
  v_creator_empty boolean := coalesce((p_filters ->> 'creator_empty')::boolean, false);
  v_exam_empty boolean := coalesce((p_filters ->> 'exam_empty')::boolean, false);
  v_suggested_level_empty boolean := coalesce((p_filters ->> 'suggested_level_empty')::boolean, false);
  v_suggested_framework_empty boolean := coalesce((p_filters ->> 'suggested_framework_empty')::boolean, false);
  v_cancel_reason_empty boolean := coalesce((p_filters ->> 'cancel_reason_empty')::boolean, false);
  v_opp_substage_empty boolean := coalesce((p_filters ->> 'opp_substage_empty')::boolean, false);
  v_day_start timestamptz := date_trunc('day', now() at time zone 'Asia/Ho_Chi_Minh') at time zone 'Asia/Ho_Chi_Minh';
  v_day_end timestamptz := (date_trunc('day', now() at time zone 'Asia/Ho_Chi_Minh') + interval '1 day') at time zone 'Asia/Ho_Chi_Minh';
begin
  if p_scope is null then
    return;
  end if;
  return query
    select t.*
      from app.student_test t
     where (p_scope = 'TOAN_HE_THONG'
            or (p_scope = 'CO_SO' and (cardinality(v_my_branches) = 1 and t.branch_id = v_my_branches[1] or cardinality(v_my_branches) > 1 and t.branch_id = any (v_my_branches)))
            or (p_scope = 'DUOC_PHAN_CONG' and (t.grader_id = v_me or t.owner_id = v_me)))
       and (v_q is null or t.search_text like '%' || v_q || '%')
       and (not p_with_status or cardinality(v_status) = 0 or t.status_code = any (v_status))
       and (cardinality(v_subject) = 0 or t.subject_code = any (v_subject))
       and (cardinality(v_mode) = 0 or t.mode_code = any (v_mode))
       and (cardinality(v_level) = 0 or t.level_code = any (v_level))
       and (v_branch is null or t.branch_id = v_branch)
       and (v_test_branch is null or t.test_branch_id = v_test_branch)
       and (v_room is null or t.room_id = v_room)
       and (v_owner is null or t.owner_id = v_owner)
       and (v_grader is null or t.grader_id = v_grader)
       and (not v_mine or t.owner_id = v_me)
       and (not v_created_by_me or t.created_by = v_me)
       and (not v_grader_mine or t.grader_id = v_me)
       and (cardinality(v_mine_roles) = 0
        or ('OWNER' = any (v_mine_roles) and t.owner_id = v_me)
        or ('CREATOR' = any (v_mine_roles) and t.created_by = v_me)
        or ('GRADER' = any (v_mine_roles) and t.grader_id = v_me))
       and (cardinality(v_when) = 0
        or ('OVERDUE' = any (v_when) and t.status_code = 'DRAFT' and t.scheduled_at < v_day_start)
        or ('TODAY' = any (v_when) and t.scheduled_at >= v_day_start and t.scheduled_at < v_day_end)
        or ('UPCOMING' = any (v_when) and t.scheduled_at >= v_day_end))
       and (v_opp is null or t.opportunity_id = v_opp)
       and (v_student is null or t.student_id = v_student)
       and (v_from is null or t.scheduled_at >= v_from)
       and (v_to is null or t.scheduled_at < v_to)
       and (v_late is null or (t.status_code = 'DRAFT' and t.scheduled_at < v_late))
       and (cardinality(v_grade) = 0 or t.grade_code = any (v_grade))
       and (v_created_branch is null or t.created_branch_id = v_created_branch)
       and (v_created_by is null or t.created_by = v_created_by)
       and (v_exam_name is null or t.exam_name = v_exam_name)
       and (v_exam_q is null or app.fold_text(coalesce(t.exam_name, '')) like '%' || v_exam_q || '%')
       and (cardinality(v_suggested_level) = 0 or t.suggested_level_code = any (v_suggested_level))
       and (cardinality(v_suggested_framework) = 0 or t.suggested_framework_code = any (v_suggested_framework))
       and (cardinality(v_cancel_reason) = 0 or t.cancel_reason_code = any (v_cancel_reason))
       and ((cardinality(v_opp_stage) = 0 and cardinality(v_opp_substage) = 0)
        or exists (select from app.opportunity o
                    where o.id = t.opportunity_id
                      and (cardinality(v_opp_stage) = 0 or o.stage_code = any (v_opp_stage))
                      and (cardinality(v_opp_substage) = 0 or o.substage_code = any (v_opp_substage))))
       and (v_created_from is null or t.created_at >= v_created_from)
       and (v_created_to is null or t.created_at < v_created_to)
       and (not v_grader_empty or t.grader_id is null)
       and (not v_room_empty or t.room_id is null)
       and (not v_creator_empty or t.created_by is null)
       and (not v_exam_empty or coalesce(t.exam_name, '') = '')
       and (not v_suggested_level_empty or t.suggested_level_code is null)
       and (not v_suggested_framework_empty or t.suggested_framework_code is null)
       and (not v_cancel_reason_empty or t.cancel_reason_code is null)
       and (not v_opp_substage_empty
        or exists (select from app.opportunity o where o.id = t.opportunity_id and o.substage_code is null));
end;
$function$;

-- app.can_see_note_target(p_entity_type text, p_entity_id uuid)
CREATE OR REPLACE FUNCTION app.can_see_note_target(p_entity_type text, p_entity_id uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_branch_id uuid;
  v_test app.student_test;
begin
  if not app.current_user_ready() then
    return false;
  end if;
  if not app.mfa_satisfied() then
    return false;
  end if;
  if app.has_permission('ADMIN', 'XEM') then
    return true;
  end if;
  if p_entity_type = 'USER_ACCOUNT' then
    select branch_id into v_branch_id from app.user_account where id = p_entity_id;
    return v_branch_id is not null and app.can_see_branch('ACCOUNT', 'XEM', v_branch_id);
  end if;
  if p_entity_type = 'LEAD' then
    select branch_id into v_branch_id from app.lead where id = p_entity_id;
    return v_branch_id is not null and app.can_see_branch('LEAD', 'XEM', v_branch_id);
  end if;
  if p_entity_type = 'OPPORTUNITY' then
    select branch_id into v_branch_id from app.opportunity where id = p_entity_id;
    return v_branch_id is not null and app.can_see_branch('OPPORTUNITY', 'XEM', v_branch_id);
  end if;
  -- Luật: phiếu theo quyền Kiểm tra đầu vào · Xem và phạm vi của phiếu (cơ sở, hoặc được phân công).
  if p_entity_type = 'STUDENT_TEST' then
    select * into v_test from app.student_test where id = p_entity_id;
    return v_test.id is not null and app.test_scope_ok('XEM', v_test);
  end if;
  -- Luật: phụ huynh, học sinh theo quyền Xem của phân hệ: toàn hệ thống, hoặc đúng cơ sở tiếp nhận.
  -- Luật (27/10): báo giá theo quyền Báo giá · Xem ở cơ sở của báo giá (BH-02, Ghi chú và hoạt động).
  if p_entity_type = 'QUOTATION' then
    select branch_id into v_branch_id from app.quotation where id = p_entity_id;
    return v_branch_id is not null and app.can_see_branch('QUOTATION', 'XEM', v_branch_id);
  end if;
  -- Luật (28/10): đơn hàng theo quyền Đơn hàng · Xem ở cơ sở của đơn, giống hệt báo giá (BH-05, Ghi chú và hoạt động).
  if p_entity_type = 'SALES_ORDER' then
    select branch_id into v_branch_id from app.sales_order where id = p_entity_id;
    return v_branch_id is not null and app.can_see_branch('SALES_ORDER', 'XEM', v_branch_id);
  end if;
  -- Luật (07/11, Q-52): phiếu thu theo quyền Phiếu thu · Xem ở cơ sở của phiếu (cơ sở của đơn), giống hệt đơn hàng; Kế toán (toàn hệ thống) thấy mọi cơ sở.
  if p_entity_type = 'RECEIPT' then
    select branch_id into v_branch_id from app.receipt where id = p_entity_id;
    return v_branch_id is not null and app.can_see_branch('RECEIPT', 'XEM', v_branch_id);
  end if;
  if p_entity_type = 'PARENT' then
    select branch_id into v_branch_id from app.parent where id = p_entity_id;
    return v_branch_id is not null and app.can_see_branch('PARENT', 'XEM', v_branch_id);
  end if;
  if p_entity_type = 'STUDENT' then
    select branch_id into v_branch_id from app.student where id = p_entity_id;
    -- Luật R-GV-13 (E10, Soát G1): phạm vi DUOC_PHAN_CONG (giáo viên, trợ giảng) chỉ thấy ghi chú của em trong lớp mình, không phải cả cơ sở.
    if (select app.permission_scope('STUDENT', 'XEM')) = 'DUOC_PHAN_CONG' then
      return app.student_assigned_to_me(p_entity_id);
    end if;
    return v_branch_id is not null and app.can_see_branch('STUDENT', 'XEM', v_branch_id);
  end if;
  -- Luật (E61, 19/11): ghi danh theo quyền Ghi danh · Xem ở cơ sở của ghi danh (GD-02, Ghi chú và hoạt động).
  -- Giáo viên, trợ giảng (phạm vi «được phân công») không đọc ghi danh (R-GV-13).
  if p_entity_type = 'ENROLLMENT' then
    if (select app.permission_scope('ENROLLMENT', 'XEM')) = 'DUOC_PHAN_CONG' then
      return false;
    end if;
    select branch_id into v_branch_id from app.enrollment where id = p_entity_id;
    return v_branch_id is not null and app.can_see_branch('ENROLLMENT', 'XEM', v_branch_id);
  end if;
  -- Luật (E61, 19/11): buổi học theo quyền Buổi học · Xem ở cơ sở của buổi (BUOI-02). Phạm vi «được phân công» (giáo viên,
  -- trợ giảng) không đọc ghi chú vận hành của buổi: cổng Giáo viên không có cột ghi chú này.
  if p_entity_type = 'CLASS_SESSION' then
    if (select app.permission_scope('SESSION', 'XEM')) = 'DUOC_PHAN_CONG' then
      return false;
    end if;
    select branch_id into v_branch_id from app.class_session where id = p_entity_id;
    return v_branch_id is not null and app.can_see_branch('SESSION', 'XEM', v_branch_id);
  end if;
  -- Luật (E64, 20/11): lớp theo quyền Lớp · Xem ở cơ sở của lớp (LOP-02, Ghi chú và hoạt động). Giáo viên, trợ giảng
  -- (phạm vi «được phân công») không đọc ghi chú vận hành của lớp trong cột này.
  if p_entity_type = 'CLASS' then
    if (select app.permission_scope('CLASS', 'XEM')) = 'DUOC_PHAN_CONG' then
      return false;
    end if;
    select branch_id into v_branch_id from app.class where id = p_entity_id;
    return v_branch_id is not null and app.can_see_branch('CLASS', 'XEM', v_branch_id);
  end if;
  if p_entity_type = 'BRANCH' then
    v_branch_id := p_entity_id;
  elsif p_entity_type = 'ROOM' then
    select branch_id into v_branch_id from app.room where id = p_entity_id;
  else
    return false;
  end if;
  -- R3 (Soát S16): ghi chú gắn Phòng, Cơ sở chỉ dành cho nhân viên (Học sinh, Phụ huynh không đọc).
  return app.is_staff()
    and (app.in_my_branches(v_branch_id)
         or exists (select from app.role r where r.code = any (app.current_roles()) and r.default_scope = 'TOAN_HE_THONG'));
end;
$function$;

-- app.record_upsale(p_student_ids uuid[])
CREATE OR REPLACE FUNCTION app.record_upsale(p_student_ids uuid[])
 RETURNS uuid
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select u.id from app.upsale_ticket u
   where u.student_id = any (p_student_ids) and u.closed_at is null
     and (app.permission_scope('UPSALE', 'XEM') = 'TOAN_HE_THONG'
          or (app.permission_scope('UPSALE', 'XEM') is not null and app.in_my_branches(u.branch_id)))
   order by u.created_at desc limit 1;
$function$;

-- app.list_record_upsale(p_filters jsonb, p_sort text, p_limit integer, p_offset integer)
CREATE OR REPLACE FUNCTION app.list_record_upsale(p_filters jsonb, p_sort text DEFAULT 'open_first'::text, p_limit integer DEFAULT NULL::integer, p_offset integer DEFAULT 0)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_scope text := app.permission_scope('UPSALE', 'XEM');
  v_my_branch uuid := app.current_branch_id();
  v_my_branches uuid[] := (select app.my_branch_ids());
  v_limit integer := least(greatest(coalesce(p_limit, app.get_setting_int('list_page_size_default')), 1), app.get_setting_int('list_page_size_max'));
  v_offset integer := greatest(coalesce(p_offset, 0), 0);
  v_parent uuid := (p_filters ->> 'parent_id')::uuid;
  v_student uuid := (p_filters ->> 'student_id')::uuid;
  v_today date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
  v_result jsonb;
begin
  if v_scope is null then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền xem phiếu tái tục.');
  end if;
  with f as (
    select u.* from app.upsale_ticket u
     where (u.parent_id = v_parent or u.student_id = v_student)
       and (v_scope = 'TOAN_HE_THONG' or (cardinality(v_my_branches) = 1 and u.branch_id = v_my_branches[1] or cardinality(v_my_branches) > 1 and u.branch_id = any (v_my_branches)))
  ), page as (
    select * from f order by (f.closed_at is not null), f.created_at desc, f.id limit v_limit offset v_offset
  )
  select jsonb_build_object(
           'total', (select count(*) from f),
           'rows', coalesce(jsonb_agg(jsonb_build_object(
             'id', p.id, 'code', p.code, 'student_name', s.full_name,
             'subject_name', (select ci.name from app.catalog_item ci where ci.catalog_code = c.subject_catalog and ci.code = c.subject_code),
             'class_code', c.code, 'hours_left', (select v.hours_left from app.upsale_ticket_live(p.id) v),
             'expected_end_date', (select v.expected_end_date from app.upsale_ticket_live(p.id) v),
             'stage_code', p.stage_code,
             'stage_name', (select ci.name from app.catalog_item ci where ci.catalog_code = 'UPSALE_STAGE' and ci.code = p.stage_code),
             'owner_name', app.staff_display_name(p.owner_id), 'risk', p.risk_flag,
             'absences', (select count(*) from app.session_attendance sa join app.class_session cs on cs.id = sa.session_id
                           where sa.student_id = p.student_id and cs.class_id = p.class_id and sa.is_active
                             and sa.teacher_status_code in ('VANG_CO_PHEP', 'VANG_KHONG_PHEP')
                             and cs.session_date > v_today - app.get_setting_int('absence_risk_window_days', p.branch_id)::integer))
             order by (p.closed_at is not null), p.created_at desc, p.id), '[]'::jsonb))
    into v_result
    from page p
    join app.student s on s.id = p.student_id
    join app.class c on c.id = p.class_id;
  return v_result;
end;
$function$;

-- app.upsale_live(p_ticket_ids uuid[])
CREATE OR REPLACE FUNCTION app.upsale_live(p_ticket_ids uuid[])
 RETURNS TABLE(ticket_id uuid, hours_left numeric, expected_end_date date)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER ROWS 20000
 SET search_path TO ''
 SET plan_cache_mode TO 'force_custom_plan'
AS $function$
#variable_conflict use_column
begin
  return query
  with t as (
    select u.id, u.student_id, u.class_id from app.upsale_ticket u
     where (p_ticket_ids is null or u.id = any (p_ticket_ids))
       and ((select app.permission_scope('UPSALE', 'XEM')) = 'TOAN_HE_THONG'
            or ((select app.permission_scope('UPSALE', 'XEM')) is not null and app.in_my_branches(u.branch_id)))
  ), h as (
    select t.id, sum(coalesce(l.hours, 0)) as left_hours
      from t
      join app.enrollment e on e.student_id = t.student_id and e.status_code in ('DA_XEP_LOP', 'DANG_HOC')
      join app.enrollment_class ec on ec.enrollment_id = e.id and ec.class_id = t.class_id and ec.end_date is null
      left join lateral (select sum(x.hours) as hours from app.hour_ledger x where x.enrollment_id = e.id) l on true
     group by t.id
  ), plan as (
    select * from app.class_schedule(array(select distinct x.class_id from t x))
  ), done as (
    -- Buổi đầu tiên mà giờ cộng dồn của lịch đạt số giờ còn.
    select h.id, min(p.session_date) as end_date
      from h
      join t on t.id = h.id
      join plan p on p.class_id = t.class_id and p.hours_through >= h.left_hours
     where h.left_hours > 0
     group by h.id
  )
  select t.id, h.left_hours, done.end_date
    from t
    left join h on h.id = t.id
    left join done on done.id = t.id;
end;
$function$;

-- app.upsale_reconcile_base(p_month date, p_branch_id uuid)
CREATE OR REPLACE FUNCTION app.upsale_reconcile_base(p_month date, p_branch_id uuid DEFAULT NULL::uuid)
 RETURNS TABLE(student_id uuid, class_id uuid, branch_id uuid, hours_left numeric, expected_end_date date, ticket_id uuid, ticket_code text, ticket_origin text, missing_reason text, enrollment_codes text)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_scope text := app.permission_scope('UPSALE', 'XEM');
  v_first date := date_trunc('month', p_month)::date;
  v_today date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
  v_my_branch uuid := (select app.current_branch_id());
  v_my_branches uuid[] := (select app.my_branch_ids());
begin
  -- Luật quyền: phải có quyền Xem phiếu tái tục; phạm vi toàn hệ thống hoặc cơ sở của mình.
  if v_scope is null then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền thực hiện thao tác này ở cơ sở này.');
  end if;
  return query
  with cand as (
    select c.student_id, c.class_id, c.branch_id, c.hours_left as cand_hours,
           coalesce(c.expected_end_date, case when c.hours_left <= 0 then v_today end) as cand_end -- đã hết giờ: tính hôm nay
      from app.upsale_candidates() c
     where (v_scope = 'TOAN_HE_THONG' or (cardinality(v_my_branches) = 1 and c.branch_id = v_my_branches[1] or cardinality(v_my_branches) > 1 and c.branch_id = any (v_my_branches)))
       and (p_branch_id is null or c.branch_id = p_branch_id)
  ), joined as (
    select c.student_id, c.class_id, c.branch_id,
           coalesce(t.hours_left, c.cand_hours) as hours_left,
           coalesce(t.expected_end_date, c.cand_end) as expected_end_date,
           t.id as ticket_id, t.code as ticket_code, t.origin_code as ticket_origin
      from cand c
      left join app.upsale_ticket t on t.student_id = c.student_id and t.class_id = c.class_id and t.closed_at is null
  ), inm as (
    -- Lọc tháng TRƯỚC khi tính lý do và mã ghi danh (chỉ làm cho dòng trong tháng).
    select j.* from joined j where j.expected_end_date >= v_first and j.expected_end_date < (v_first + interval '1 month')::date
  )
  select j.student_id, j.class_id, j.branch_id, j.hours_left, j.expected_end_date, j.ticket_id, j.ticket_code, j.ticket_origin,
         case when j.ticket_id is not null then null
              when l5.student_id is not null then 'CO_PHIEU_L5'
              when sl.class_id is null then 'LOP_CHUA_CO_LICH'
              else 'CHO_QUET_DEM' end,
         codes.codes
    from inm j
    left join (select distinct l.student_id, l.class_id from app.upsale_ticket l where l.stage_code = 'L5') l5 on l5.student_id = j.student_id and l5.class_id = j.class_id
    left join (select distinct s.class_id from app.class_slot s where s.is_active) sl on sl.class_id = j.class_id
    left join lateral (select string_agg(e.code, ', ' order by e.code) as codes
                         from app.enrollment e join app.enrollment_class ec on ec.enrollment_id = e.id and ec.end_date is null
                        where e.student_id = j.student_id and ec.class_id = j.class_id and e.status_code in ('DA_XEP_LOP', 'DANG_HOC')) codes on true;
end;
$function$;

-- app.assert_staff_in_branch(uuid,uuid)
CREATE OR REPLACE FUNCTION app.assert_staff_in_branch(p_user_id uuid, p_branch_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  if not exists (select from app.user_account
                  where id = p_user_id and not is_locked and student_code is null and parent_code is null and app.user_in_branch(id, p_branch_id)) then
    perform app.raise_error('HMT_NGUOI_PHU_TRACH_SAI', 'Người phụ trách phải là nhân sự đang hoạt động của đúng cơ sở này.');
  end if;
end;
$function$;

-- Kiểm sau: cả 26 hàm đã dùng cơ sở thành viên.
do $$
declare v_n integer;
begin
  select count(*) into v_n from pg_proc p join pg_namespace n on n.oid = p.pronamespace
   where n.nspname = 'app' and p.proname = any (array['appointment_group_counts','assign_appointments','export_appointments','export_leads','export_opportunities','get_opportunity','lead_board','lead_group_counts','list_appointments','list_assignable_staff','list_leads','list_opportunities','list_record_appointments','list_test_graders','merge_candidates','merge_candidates_people','merge_common','opportunity_board','opportunity_group_counts','student_test_filtered','can_see_note_target','record_upsale','list_record_upsale','upsale_live','upsale_reconcile_base','assert_staff_in_branch'])
     and p.prosrc ~ 'my_branch_ids|in_my_branches|user_in_branch|v_my_branches';
  if v_n <> 26 then -- allow-number: số hàm đã đếm khi dò, để kiểm vá đủ (không phải số nghiệp vụ)
    raise exception 'HMT_VA_LECH_SO_LUONG: % hàm đã vá, cần 26', v_n;
  end if;
end $$;

-- Chốt «hình thức học» (mig 851): các hàm danh sách, bảng, đếm nhóm, xuất, tạo của lead và cơ hội phải còn xử lý study_mode sau khi vá; lệch thì dừng.
do $$
declare v_n integer;
begin
  select count(*) into v_n from pg_proc p join pg_namespace n on n.oid = p.pronamespace
   where n.nspname = 'app' and p.proname = any (array['create_lead','create_opportunity_direct','export_leads','export_opportunities','lead_board','lead_group_counts','list_leads','list_opportunities','opportunity_board','opportunity_group_counts']) and p.prosrc like '%study_mode%';
  if v_n < 10 then -- allow-number: số hàm đã đếm khi dò, để kiểm vá đủ (không phải số nghiệp vụ)
    raise exception 'HMT_VA_LECH_SO_LUONG: % hàm còn study_mode, cần ít nhất 10', v_n;
  end if;
end $$;
