-- Mig 902 (đợt 8, việc 8.12): file xuất xếp dòng theo cách sắp xếp đang chọn trên bảng (Ra soát 08:12, có từ mig 773).
-- Ba hàm xuất thêm tham số p_sort, cùng giá trị và cùng thứ tự với hàm danh sách của màn (list_leads, list_opportunities,
-- list_student_tests). Không gửi p_sort thì giữ thứ tự cũ (mới nhất trước). Thân hàm chép nguyên mig 901, CHỈ đổi thứ tự dòng.
-- File bị cắt ở export_max_rows thì giữ các dòng đầu theo đúng thứ tự đang chọn. Quyền, phạm vi dòng, nhật ký xuất không đổi.
-- Đổi chữ ký nên bỏ hàm cũ rồi tạo lại và cấp quyền lại. Ai gọi: người có quyền Xuất của màn đó.

drop function app.export_leads(jsonb);

CREATE OR REPLACE FUNCTION app.export_leads(p_filters jsonb DEFAULT '{}'::jsonb, p_sort text DEFAULT 'created_desc'::text)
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
  v_owner_ids uuid[] := array(select jsonb_array_elements_text(p_filters -> 'owner_ids')::uuid);
  v_supporter_ids uuid[] := array(select jsonb_array_elements_text(p_filters -> 'supporter_ids')::uuid);
  v_supporter_none boolean := coalesce((p_filters ->> 'supporter_none')::boolean, false);
  v_supporter uuid := nullif(p_filters ->> 'supporter_id', '')::uuid;
  v_record_status text[] := array(select jsonb_array_elements_text(p_filters -> 'record_status'));
  v_school text := nullif(btrim(coalesce(p_filters ->> 'school', '')), '');
  v_need text := nullif(btrim(coalesce(p_filters ->> 'need', '')), '');
  v_birth_year integer := nullif(p_filters ->> 'student_birth_year', '')::integer;
  v_empty text[] := array(select jsonb_array_elements_text(p_filters -> 'empty_fields'));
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
       -- Luật lọc theo Sale (mig 900): nhiều người là HOẶC; «Chưa giao» (hỗ trợ trống) cũng là một lựa chọn trong cùng ô.
       and (cardinality(v_owner_ids) = 0 or l.owner_id = any (v_owner_ids))
       and ((cardinality(v_supporter_ids) = 0 and not v_supporter_none) or l.supporter_id = any (v_supporter_ids)
            or (v_supporter_none and l.supporter_id is null))
       -- Bộ lọc Group By nhiều cấp (mig 891): người hỗ trợ, trạng thái bản ghi, trường học và năm sinh (của em đầu, như cột danh sách), nhu cầu, và giá trị trống.
       and (v_supporter is null or l.supporter_id = v_supporter)
       and (cardinality(v_record_status) = 0 or l.record_status = any (v_record_status))
       and (v_school is null or btrim((app.lead_first(l.id)).school) = v_school)
       and (v_need is null or btrim(l.need) = v_need)
       and (v_birth_year is null or (app.lead_first(l.id)).birth_year = v_birth_year)
       and ('substage' <> all (v_empty) or coalesce(l.substage_code, '') = '')
       and ('channel' <> all (v_empty) or coalesce(l.channel_code, '') = '')
       and ('study_mode' <> all (v_empty) or coalesce(l.study_mode_code, '') = '')
       and ('campaign' <> all (v_empty) or l.campaign_id is null)
       and ('supporter' <> all (v_empty) or l.supporter_id is null)
       and ('school' <> all (v_empty) or coalesce(btrim((app.lead_first(l.id)).school), '') = '')
       and ('need' <> all (v_empty) or coalesce(btrim(l.need), '') = '')
       and ('student_birth_year' <> all (v_empty) or (app.lead_first(l.id)).birth_year is null)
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
       -- Luật lọc theo Sale (mig 900): nhiều người là HOẶC; «Chưa giao» (hỗ trợ trống) cũng là một lựa chọn trong cùng ô.
       and (cardinality(v_owner_ids) = 0 or l.owner_id = any (v_owner_ids))
       and ((cardinality(v_supporter_ids) = 0 and not v_supporter_none) or l.supporter_id = any (v_supporter_ids)
            or (v_supporter_none and l.supporter_id is null))
       -- Bộ lọc Group By nhiều cấp (mig 891): người hỗ trợ, trạng thái bản ghi, trường học và năm sinh (của em đầu, như cột danh sách), nhu cầu, và giá trị trống.
       and (v_supporter is null or l.supporter_id = v_supporter)
       and (cardinality(v_record_status) = 0 or l.record_status = any (v_record_status))
       and (v_school is null or btrim((app.lead_first(l.id)).school) = v_school)
       and (v_need is null or btrim(l.need) = v_need)
       and (v_birth_year is null or (app.lead_first(l.id)).birth_year = v_birth_year)
       and ('substage' <> all (v_empty) or coalesce(l.substage_code, '') = '')
       and ('channel' <> all (v_empty) or coalesce(l.channel_code, '') = '')
       and ('study_mode' <> all (v_empty) or coalesce(l.study_mode_code, '') = '')
       and ('campaign' <> all (v_empty) or l.campaign_id is null)
       and ('supporter' <> all (v_empty) or l.supporter_id is null)
       and ('school' <> all (v_empty) or coalesce(btrim((app.lead_first(l.id)).school), '') = '')
       and ('need' <> all (v_empty) or coalesce(btrim(l.need), '') = '')
       and ('student_birth_year' <> all (v_empty) or (app.lead_first(l.id)).birth_year is null)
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
     order by case when p_sort = 'created_asc' then l.created_at end asc,
              case when p_sort = 'next_appointment_asc' then l.next_appointment_at end asc nulls last,
              case when p_sort = 'name_asc' then l.parent_name end asc,
              l.created_at desc, l.id
     limit v_max
  )
  select coalesce(jsonb_agg(jsonb_build_object(
           'code', f.code, 'parent_name', f.parent_name, 'parent_phone', f.parent_phone,
           'student_name', (app.lead_first(f.id)).full_name, 'student_birth_year', (app.lead_first(f.id)).birth_year, 'school', (app.lead_first(f.id)).school, 'need', f.need,
           'source_type', st.name, 'source', so.name, 'channel', ch.name, 'study_mode', sm.name, 'campaign', ca.name,
           'stage', sg.name, 'substage', ss.name, 'stage_code', f.stage_code, 'substage_code', f.substage_code,
           'owner', app.staff_display_name(f.owner_id), 'supporter', app.staff_display_name(f.supporter_id),
           'branch', b.code, 'next_appointment_at', f.next_appointment_at, 'created_at', f.created_at,
           'record_status', f.record_status, 'cancel_reason', f.cancel_reason) order by case when p_sort = 'created_asc' then f.created_at end asc,
              case when p_sort = 'next_appointment_asc' then f.next_appointment_at end asc nulls last,
              case when p_sort = 'name_asc' then f.parent_name end asc,
              f.created_at desc, f.id), '[]'::jsonb),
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

comment on function app.export_leads(jsonb, text) is 'Xuất Lead theo bộ lọc và cách sắp xếp đang chọn (p_sort). Cần quyền Xuất.';

drop function app.export_opportunities(jsonb);

CREATE OR REPLACE FUNCTION app.export_opportunities(p_filters jsonb DEFAULT '{}'::jsonb, p_sort text DEFAULT 'created_desc'::text)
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
  v_owner_ids uuid[] := array(select jsonb_array_elements_text(p_filters -> 'owner_ids')::uuid);
  v_supporter_ids uuid[] := array(select jsonb_array_elements_text(p_filters -> 'supporter_ids')::uuid);
  v_supporter_none boolean := coalesce((p_filters ->> 'supporter_none')::boolean, false);
  v_supporter uuid := nullif(p_filters ->> 'supporter_id', '')::uuid;
  v_record_status text[] := array(select jsonb_array_elements_text(p_filters -> 'record_status'));
  v_care text[] := array(select jsonb_array_elements_text(p_filters -> 'care_status')); -- mig 897
  v_kind text[] := array(select jsonb_array_elements_text(p_filters -> 'opportunity_kind'));
  v_stop_group text[] := array(select jsonb_array_elements_text(p_filters -> 'stop_reason_group'));
  v_stop_reason text[] := array(select jsonb_array_elements_text(p_filters -> 'stop_reason'));
  v_school text := nullif(btrim(coalesce(p_filters ->> 'school', '')), '');
  v_need text := nullif(btrim(coalesce(p_filters ->> 'need', '')), '');
  v_birth_year integer := nullif(p_filters ->> 'student_birth_year', '')::integer;
  v_extra boolean := coalesce(p_filters ?| array['assigned_from', 'assigned_to', 'updated_from', 'updated_to', 'stage_changed_from', 'stage_changed_to', 'last_activity_from', 'last_activity_to', 'order_closed_from', 'order_closed_to', 'test_from', 'test_to', 'test_status', 'test_level', 'birth_from', 'birth_to', 'birth_year_from', 'birth_year_to', 'school_q', 'need_q', 'goal_q', 'self_rating_q', 'self_rating', 'skip_reason', 'info_missing', 'origin'] or (p_filters -> 'empty_fields') ?| array['self_rating', 'skip_reason', 'goal', 'birth_date', 'order_closed', 'test_at', 'test_status', 'test_level'], false); -- bộ lọc mới mig 893
  v_empty text[] := array(select jsonb_array_elements_text(p_filters -> 'empty_fields'));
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
       -- Luật lọc theo Sale (mig 900): nhiều người là HOẶC; «Chưa giao» (hỗ trợ trống) cũng là một lựa chọn trong cùng ô.
       and (cardinality(v_owner_ids) = 0 or o.owner_id = any (v_owner_ids))
       and ((cardinality(v_supporter_ids) = 0 and not v_supporter_none) or o.supporter_id = any (v_supporter_ids)
            or (v_supporter_none and o.supporter_id is null))
       -- Bộ lọc Group By nhiều cấp (mig 891): người hỗ trợ, trạng thái bản ghi, trường học và năm sinh (của em đầu, như cột danh sách), nhu cầu, và giá trị trống.
       and (v_supporter is null or o.supporter_id = v_supporter)
       and (cardinality(v_record_status) = 0 or o.record_status = any (v_record_status))
       -- Bộ lọc mig 897: Chăm sóc (active, lost; không truyền = cả hai), loại cơ hội, nhóm lý do và lý do dừng chăm sóc.
       and (cardinality(v_care) = 0 or o.care_status = any (v_care))
       and (cardinality(v_kind) = 0 or o.opportunity_kind = any (v_kind))
       and (cardinality(v_stop_group) = 0 or o.stop_reason_group_code = any (v_stop_group))
       and (cardinality(v_stop_reason) = 0 or o.stop_reason_code = any (v_stop_reason))
       and ('stop_reason_group' <> all (v_empty) or o.stop_reason_group_code is null)
       and ('stop_reason' <> all (v_empty) or o.stop_reason_code is null)
       and (v_school is null or btrim((app.opp_first(o.id)).school) = v_school)
       and (v_need is null or btrim(o.need) = v_need)
       and (not v_extra or app.opp_extra_match(o, p_filters)) -- mig 893: mốc, phiếu test, chứa chữ, học lực, lý do bỏ test...
       and (v_birth_year is null or (app.opp_first(o.id)).birth_year = v_birth_year)
       and ('substage' <> all (v_empty) or coalesce(o.substage_code, '') = '')
       and ('channel' <> all (v_empty) or coalesce(o.channel_code, '') = '')
       and ('study_mode' <> all (v_empty) or coalesce(o.study_mode_code, '') = '')
       and ('campaign' <> all (v_empty) or o.campaign_id is null)
       and ('supporter' <> all (v_empty) or o.supporter_id is null)
       and ('school' <> all (v_empty) or coalesce(btrim((app.opp_first(o.id)).school), '') = '')
       and ('need' <> all (v_empty) or coalesce(btrim(o.need), '') = '')
       and ('student_birth_year' <> all (v_empty) or (app.opp_first(o.id)).birth_year is null)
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
       -- Luật lọc theo Sale (mig 900): nhiều người là HOẶC; «Chưa giao» (hỗ trợ trống) cũng là một lựa chọn trong cùng ô.
       and (cardinality(v_owner_ids) = 0 or o.owner_id = any (v_owner_ids))
       and ((cardinality(v_supporter_ids) = 0 and not v_supporter_none) or o.supporter_id = any (v_supporter_ids)
            or (v_supporter_none and o.supporter_id is null))
       -- Bộ lọc Group By nhiều cấp (mig 891): người hỗ trợ, trạng thái bản ghi, trường học và năm sinh (của em đầu, như cột danh sách), nhu cầu, và giá trị trống.
       and (v_supporter is null or o.supporter_id = v_supporter)
       and (cardinality(v_record_status) = 0 or o.record_status = any (v_record_status))
       -- Bộ lọc mig 897: Chăm sóc (active, lost; không truyền = cả hai), loại cơ hội, nhóm lý do và lý do dừng chăm sóc.
       and (cardinality(v_care) = 0 or o.care_status = any (v_care))
       and (cardinality(v_kind) = 0 or o.opportunity_kind = any (v_kind))
       and (cardinality(v_stop_group) = 0 or o.stop_reason_group_code = any (v_stop_group))
       and (cardinality(v_stop_reason) = 0 or o.stop_reason_code = any (v_stop_reason))
       and ('stop_reason_group' <> all (v_empty) or o.stop_reason_group_code is null)
       and ('stop_reason' <> all (v_empty) or o.stop_reason_code is null)
       and (v_school is null or btrim((app.opp_first(o.id)).school) = v_school)
       and (v_need is null or btrim(o.need) = v_need)
       and (not v_extra or app.opp_extra_match(o, p_filters)) -- mig 893: mốc, phiếu test, chứa chữ, học lực, lý do bỏ test...
       and (v_birth_year is null or (app.opp_first(o.id)).birth_year = v_birth_year)
       and ('substage' <> all (v_empty) or coalesce(o.substage_code, '') = '')
       and ('channel' <> all (v_empty) or coalesce(o.channel_code, '') = '')
       and ('study_mode' <> all (v_empty) or coalesce(o.study_mode_code, '') = '')
       and ('campaign' <> all (v_empty) or o.campaign_id is null)
       and ('supporter' <> all (v_empty) or o.supporter_id is null)
       and ('school' <> all (v_empty) or coalesce(btrim((app.opp_first(o.id)).school), '') = '')
       and ('need' <> all (v_empty) or coalesce(btrim(o.need), '') = '')
       and ('student_birth_year' <> all (v_empty) or (app.opp_first(o.id)).birth_year is null)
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
     order by case when p_sort = 'created_asc' then o.created_at end asc,
              case when p_sort = 'next_appointment_asc' then o.next_appointment_at end asc nulls last,
              case when p_sort = 'name_asc' then (app.opp_first(o.id)).full_name end asc nulls last,
              o.created_at desc, o.id
     limit v_max
  )
  select coalesce(jsonb_agg(jsonb_build_object(
           'code', f.code, 'lead', l.code, 'parent_name', par.full_name, 'parent_phone', par.phone,
           'student_name', (app.opp_first(f.id)).full_name, 'student_birth_year', (app.opp_first(f.id)).birth_year, 'school', (app.opp_first(f.id)).school, 'need', f.need,
           'source_type', st.name, 'source', so.name, 'channel', ch.name, 'study_mode', sm.name, 'campaign', ca.name,
           'stage', sg.name, 'substage', ss.name, 'stage_code', f.stage_code, 'substage_code', f.substage_code,
           'owner', app.staff_display_name(f.owner_id), 'supporter', app.staff_display_name(f.supporter_id),
           'branch', b.code, 'next_appointment_at', f.next_appointment_at, 'created_at', f.created_at,
           'assigned_at', f.assigned_at, 'stage_changed_at', f.stage_changed_at, 'last_activity_at', f.last_activity_at,
           'care_status', f.care_status, 'opportunity_kind', f.opportunity_kind, 'stop_reason_group', sgr.name, 'stop_reason', sr.name,
           'record_status', f.record_status) order by case when p_sort = 'created_asc' then f.created_at end asc,
              case when p_sort = 'next_appointment_asc' then f.next_appointment_at end asc nulls last,
              case when p_sort = 'name_asc' then (app.opp_first(f.id)).full_name end asc nulls last,
              f.created_at desc, f.id), '[]'::jsonb),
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
    left join app.catalog_item ss on ss.catalog_code = 'OPP_SUBSTAGE' and ss.code = f.substage_code
    left join app.catalog_item sgr on sgr.catalog_code = 'OPP_STOP_REASON_GROUP' and sgr.code = f.stop_reason_group_code
    left join app.catalog_item sr on sr.catalog_code = 'OPP_STOP_REASON' and sr.code = f.stop_reason_code;
  -- Ghi nhật ký xuất TRƯỚC khi trả dữ liệu (cùng giao dịch): lỗi ở đây thì không có file.
  perform app.log_export('OPPORTUNITY', p_filters, v_count);
  return jsonb_build_object('total', v_total, 'exported', v_count, 'truncated', v_total > v_count, 'rows', v_rows);
end;
$function$;

comment on function app.export_opportunities(jsonb, text) is 'Xuất Cơ hội theo bộ lọc và cách sắp xếp đang chọn (p_sort). Cần quyền Xuất.';

drop function app.export_student_tests(jsonb);

CREATE OR REPLACE FUNCTION app.export_student_tests(p_filters jsonb DEFAULT '{}'::jsonb, p_sort text DEFAULT 'time_desc'::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_scope text;
  v_max integer := app.get_setting_int('export_max_rows');
  v_total bigint;
  v_rows jsonb;
  v_count integer;
begin
  -- Phạm vi dòng lấy từ quyền Xuất (không phải Xem).
  v_scope := app.permission_scope('STUDENT_TEST', 'XUAT');
  if v_scope is null then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền xuất danh sách phiếu kiểm tra.');
  end if;
  with a as materialized (
    select * from app.student_test_filtered(p_filters, v_scope)
  ),
  f as (
    select a.* from a
     order by case when p_sort = 'time_desc' then a.scheduled_at end desc,
              case when p_sort = 'created_desc' then a.created_at end desc,
              a.scheduled_at asc, a.id
     limit v_max
  )
  select (select count(*) from a),
         coalesce(jsonb_agg(jsonb_build_object(
           'code', f.code, 'opportunity', o.code, 'student_name', s.full_name, 'student_birth_year', s.birth_year,
           'parent_name', pa.full_name, 'parent_phone', pa.phone,
           'subject', su.name, 'grade', gr.name, 'mode', mo.name, 'level', le.name, 'exam_name', f.exam_name,
           'scheduled_at', f.scheduled_at, 'status', st.name,
           'branch', b.code, 'test_branch', tb.code, 'created_branch', cb.code, 'room', r.name,
           'grader', app.staff_display_name(f.grader_id), 'owner', app.staff_display_name(f.owner_id),
           'created_by', app.staff_display_name(f.created_by),
           'score', f.score, 'suggested_level', sl.name, 'suggested_framework', sf.name,
           'cancel_reason', cr.name, 'created_at', f.created_at,
           'opp_stage', os.name, 'opp_substage', ob.name) order by case when p_sort = 'time_desc' then f.scheduled_at end desc,
              case when p_sort = 'created_desc' then f.created_at end desc,
              f.scheduled_at asc, f.id), '[]'::jsonb),
         count(*)::integer
    into v_total, v_rows, v_count
    from f
    join app.opportunity o on o.id = f.opportunity_id
    join app.student s on s.id = f.student_id
    join app.parent pa on pa.id = s.parent_id
    join app.branch b on b.id = f.branch_id
    join app.branch tb on tb.id = f.test_branch_id
    join app.branch cb on cb.id = f.created_branch_id
    left join app.room r on r.id = f.room_id
    left join app.catalog_item st on st.catalog_code = 'TEST_STATUS' and st.code = f.status_code
    left join app.catalog_item su on su.catalog_code = 'SUBJECT' and su.code = f.subject_code
    left join app.catalog_item gr on gr.catalog_code = 'GRADE' and gr.code = f.grade_code
    left join app.catalog_item mo on mo.catalog_code = 'TEST_MODE' and mo.code = f.mode_code
    left join app.catalog_item le on le.catalog_code = 'TEST_LEVEL' and le.code = f.level_code
    left join app.catalog_item sl on sl.catalog_code = 'LEVEL' and sl.code = f.suggested_level_code
    left join app.catalog_item sf on sf.catalog_code = 'FRAMEWORK_LEVEL' and sf.code = f.suggested_framework_code
    left join app.catalog_item cr on cr.catalog_code = 'TEST_CANCEL_REASON' and cr.code = f.cancel_reason_code
    left join app.catalog_item os on os.catalog_code = 'OPP_STAGE' and os.code = o.stage_code
    left join app.catalog_item ob on ob.catalog_code = 'OPP_SUBSTAGE' and ob.code = o.substage_code;
  -- Ghi nhật ký xuất TRƯỚC khi trả dữ liệu (cùng giao dịch): lỗi ở đây thì không có file.
  perform app.log_export('STUDENT_TEST', p_filters, v_count);
  return jsonb_build_object('total', v_total, 'exported', v_count, 'truncated', v_total > v_count, 'rows', v_rows);
end;
$function$;

comment on function app.export_student_tests(jsonb, text) is 'Xuất Phiếu kiểm tra theo bộ lọc và cách sắp xếp đang chọn (p_sort). Cần quyền Xuất.';

revoke execute on function app.export_leads(jsonb, text), app.export_opportunities(jsonb, text), app.export_student_tests(jsonb, text) from public, anon;
grant execute on function app.export_leads(jsonb, text), app.export_opportunities(jsonb, text), app.export_student_tests(jsonb, text) to authenticated;
