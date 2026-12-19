-- Mig 900 (Code A, đợt 7; anh Trường chốt 19:34 19/12/2026, Chat cấp số 19:36): lọc nâng cao theo Sale phụ trách và Sale hỗ trợ ở màn
-- Cơ hội (TS-07) và Lead (TS-01), chọn NHIỀU người, kèm «Chưa giao» cho Sale hỗ trợ.
--  1. Tám hàm danh sách, xuất, bảng, đếm nhóm của Lead và Cơ hội nhận thêm ba khoá lọc, khoá cũ giữ nguyên nghĩa:
--       owner_ids       mảng mã người phụ trách (hoặc trong nhóm, R-CRM-07);
--       supporter_ids   mảng mã người hỗ trợ;
--       supporter_none  true: gồm cả bản ghi chưa có người hỗ trợ (HOẶC với supporter_ids).
--     Không có khoá «chưa có người phụ trách» vì cột owner_id bắt buộc ở cả hai bảng.
--  2. app.list_record_staff: danh sách người để chọn trong hộp lọc.
-- Thân tám hàm chép nguyên bản mới nhất (nguồn ghi ở đầu từng hàm), CHỈ thêm khai báo biến và hai điều kiện lọc. Phạm vi quyền không đổi.
-- Không thêm chỉ mục: lọc theo người dùng lead_owner_idx, lead_supporter_idx (mig 024), opportunity_owner_idx, opportunity_supporter_idx (mig 028).

-- app.list_leads: bản trước 20261217000891. Thêm lọc nhiều Sale phụ trách, Sale hỗ trợ.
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

-- app.export_leads: bản trước 20261217000891. Thêm lọc nhiều Sale phụ trách, Sale hỗ trợ.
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

-- app.lead_board: bản trước 20261217000891. Thêm lọc nhiều Sale phụ trách, Sale hỗ trợ.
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

-- app.lead_group_counts: bản trước 20261217000890. Thêm lọc nhiều Sale phụ trách, Sale hỗ trợ.
CREATE OR REPLACE FUNCTION app.lead_group_counts(p_filters jsonb DEFAULT '{}'::jsonb, p_fields text[] DEFAULT ARRAY[]::text[], p_date_levels jsonb DEFAULT '{}'::jsonb)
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
  v_owner_ids uuid[] := array(select jsonb_array_elements_text(p_filters -> 'owner_ids')::uuid);
  v_supporter_ids uuid[] := array(select jsonb_array_elements_text(p_filters -> 'supporter_ids')::uuid);
  v_supporter_none boolean := coalesce((p_filters ->> 'supporter_none')::boolean, false);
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
  v_result jsonb;
begin
  if v_scope is null then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền xem danh sách lead.');
  end if;
  -- Luật Group By nhiều cấp (mig 890): số cấp tối đa lấy từ tham số list_group_by_max_levels; cấm nhóm theo tên, SĐT; trường ngày có mức gom.
  perform app.assert_group_by_fields(p_fields, array['stage', 'substage', 'source_type', 'source', 'channel', 'study_mode', 'campaign', 'owner', 'supporter', 'branch', 'record_status', 'school', 'student_birth_year', 'need', 'created_at', 'next_appointment_at'], array['created_at', 'next_appointment_at'], p_date_levels);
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
       -- Luật lọc theo Sale (mig 900): nhiều người là HOẶC; «Chưa giao» (hỗ trợ trống) cũng là một lựa chọn trong cùng ô.
       and (cardinality(v_owner_ids) = 0 or l.owner_id = any (v_owner_ids))
       and ((cardinality(v_supporter_ids) = 0 and not v_supporter_none) or l.supporter_id = any (v_supporter_ids)
            or (v_supporter_none and l.supporter_id is null))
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
  v as (
    select to_jsonb(x) as j
      from (select f.stage_code as stage, f.substage_code as substage, f.source_type_code as source_type, f.source_code as source,
                   f.channel_code as channel, f.study_mode_code as study_mode, f.campaign_id::text as campaign, f.owner_id::text as owner,
                   f.supporter_id::text as supporter, f.branch_id::text as branch, f.record_status as record_status,
                   -- Trường học, năm sinh nằm ở em đầu (app.lead_first), chỉ tính khi nhóm theo chúng.
                   case when 'school' = any (p_fields) then (app.lead_first(f.id)).school end as school,
                   case when 'student_birth_year' = any (p_fields) then (app.lead_first(f.id)).birth_year::text end as student_birth_year, f.need as need, f.created_at as created_at,
                   f.next_appointment_at as next_appointment_at
              from f) x
  ),
  grouped as (
    select app.group_key_values(v.j, p_fields, p_date_levels) as ks, count(*) as n from v group by 1
  )
  select app.group_counts_result('LEAD', p_fields, p_date_levels,
           coalesce(jsonb_agg(jsonb_build_object('ks', to_jsonb(g.ks), 'n', g.n)), '[]'::jsonb))
    into v_result
    from grouped g;
  return v_result;
end;
$function$;

-- app.list_opportunities: bản trước 20261218000897. Thêm lọc nhiều Sale phụ trách, Sale hỗ trợ.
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
             'stage_changed_at', p.stage_changed_at, 'last_activity_at', p.last_activity_at,
             'care_status', p.care_status, 'opportunity_kind', p.opportunity_kind,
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

-- app.export_opportunities: bản trước 20261218000897. Thêm lọc nhiều Sale phụ trách, Sale hỗ trợ.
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
           'care_status', f.care_status, 'opportunity_kind', f.opportunity_kind, 'stop_reason_group', sgr.name, 'stop_reason', sr.name,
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
    left join app.catalog_item ss on ss.catalog_code = 'OPP_SUBSTAGE' and ss.code = f.substage_code
    left join app.catalog_item sgr on sgr.catalog_code = 'OPP_STOP_REASON_GROUP' and sgr.code = f.stop_reason_group_code
    left join app.catalog_item sr on sr.catalog_code = 'OPP_STOP_REASON' and sr.code = f.stop_reason_code;
  -- Ghi nhật ký xuất TRƯỚC khi trả dữ liệu (cùng giao dịch): lỗi ở đây thì không có file.
  perform app.log_export('OPPORTUNITY', p_filters, v_count);
  return jsonb_build_object('total', v_total, 'exported', v_count, 'truncated', v_total > v_count, 'rows', v_rows);
end;
$function$;

-- app.opportunity_board: bản trước 20261218000897. Thêm lọc nhiều Sale phụ trách, Sale hỗ trợ.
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
               'care_status', t.care_status, 'next_appointment_at', t.next_appointment_at, 'created_at', t.created_at)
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

-- app.opportunity_group_counts: bản trước 20261218000897. Thêm lọc nhiều Sale phụ trách, Sale hỗ trợ.
CREATE OR REPLACE FUNCTION app.opportunity_group_counts(p_filters jsonb DEFAULT '{}'::jsonb, p_fields text[] DEFAULT ARRAY[]::text[], p_date_levels jsonb DEFAULT '{}'::jsonb)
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
  v_empty text[] := array(select jsonb_array_elements_text(p_filters -> 'empty_fields'));
  v_extra boolean := coalesce(p_filters ?| array['assigned_from', 'assigned_to', 'updated_from', 'updated_to', 'stage_changed_from', 'stage_changed_to', 'last_activity_from', 'last_activity_to', 'order_closed_from', 'order_closed_to', 'test_from', 'test_to', 'test_status', 'test_level', 'birth_from', 'birth_to', 'birth_year_from', 'birth_year_to', 'school_q', 'need_q', 'goal_q', 'self_rating_q', 'self_rating', 'skip_reason', 'info_missing', 'origin'] or (p_filters -> 'empty_fields') ?| array['self_rating', 'skip_reason', 'goal', 'birth_date', 'order_closed', 'test_at', 'test_status', 'test_level'], false); -- bộ lọc mới mig 893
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
  v_result jsonb;
begin
  if v_scope is null then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền xem danh sách cơ hội.');
  end if;
  -- Luật Group By nhiều cấp (mig 890, mở rộng mig 893): số cấp tối đa lấy từ tham số list_group_by_max_levels; cấm nhóm theo tên, SĐT; trường ngày có mức gom.
  perform app.assert_group_by_fields(p_fields, array['stage', 'substage', 'source_type', 'source', 'channel', 'study_mode', 'campaign', 'owner', 'supporter', 'branch', 'record_status', 'care_status', 'opportunity_kind', 'stop_reason_group', 'stop_reason', 'school', 'student_birth_year', 'need', 'self_rating', 'skip_reason', 'origin', 'info_missing', 'created_at', 'next_appointment_at', 'assigned_at', 'updated_at', 'stage_changed_at', 'last_activity_at', 'external_order_closed_on', 'test_at', 'test_status', 'test_level'], array['created_at', 'next_appointment_at', 'assigned_at', 'updated_at', 'stage_changed_at', 'last_activity_at', 'external_order_closed_on', 'test_at'], p_date_levels);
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
       -- Luật lọc theo Sale (mig 900): nhiều người là HOẶC; «Chưa giao» (hỗ trợ trống) cũng là một lựa chọn trong cùng ô.
       and (cardinality(v_owner_ids) = 0 or o.owner_id = any (v_owner_ids))
       and ((cardinality(v_supporter_ids) = 0 and not v_supporter_none) or o.supporter_id = any (v_supporter_ids)
            or (v_supporter_none and o.supporter_id is null))
       -- Bộ lọc của dòng nhóm (mig 891) áp luôn cho số đếm: người hỗ trợ, trạng thái bản ghi, trường, năm sinh, nhu cầu, giá trị trống.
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
       and (v_birth_year is null or (app.opp_first(o.id)).birth_year = v_birth_year)
       and ('substage' <> all (v_empty) or coalesce(o.substage_code, '') = '')
       and ('channel' <> all (v_empty) or coalesce(o.channel_code, '') = '')
       and ('study_mode' <> all (v_empty) or coalesce(o.study_mode_code, '') = '')
       and ('campaign' <> all (v_empty) or o.campaign_id is null)
       and ('supporter' <> all (v_empty) or o.supporter_id is null)
       and ('school' <> all (v_empty) or coalesce(btrim((app.opp_first(o.id)).school), '') = '')
       and ('need' <> all (v_empty) or coalesce(btrim(o.need), '') = '')
       and ('student_birth_year' <> all (v_empty) or (app.opp_first(o.id)).birth_year is null)
       and (not v_extra or app.opp_extra_match(o, p_filters)) -- mig 893: mốc, phiếu test, chứa chữ, học lực, lý do bỏ test...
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
  v as (
    select to_jsonb(x) as j
      from (select f.stage_code as stage, f.substage_code as substage, f.source_type_code as source_type, f.source_code as source,
                   f.channel_code as channel, f.study_mode_code as study_mode, f.campaign_id::text as campaign, f.owner_id::text as owner,
                   f.supporter_id::text as supporter, f.branch_id::text as branch, f.record_status as record_status,
                   f.care_status as care_status, f.opportunity_kind as opportunity_kind,
                   f.stop_reason_group_code as stop_reason_group, f.stop_reason_code as stop_reason,
                   -- Trường học, năm sinh nằm ở em đầu (app.opp_first), chỉ tính khi nhóm theo chúng.
                   case when 'school' = any (p_fields) then (app.opp_first(f.id)).school end as school,
                   case when 'student_birth_year' = any (p_fields) then (app.opp_first(f.id)).birth_year::text end as student_birth_year, f.need as need, f.created_at as created_at,
                   f.next_appointment_at as next_appointment_at, f.assigned_at as assigned_at, f.updated_at as updated_at,
                   f.stage_changed_at as stage_changed_at, f.last_activity_at as last_activity_at,
                   f.external_order_closed_on as external_order_closed_on, f.skip_reason_code as skip_reason,
                   case when f.lead_id is null then 'DIRECT' else 'LEAD' end as origin, f.student_info_missing::text as info_missing,
                   -- Học lực (em đầu) và phiếu test mới nhất: chỉ tính khi nhóm theo chúng.
                   case when 'self_rating' = any (p_fields) then nullif(btrim((app.opp_first(f.id)).self_rating), '') end as self_rating,
                   case when 'test_at' = any (p_fields) then (app.opp_latest_test(f.id)).scheduled_at end as test_at,
                   case when 'test_status' = any (p_fields) then (app.opp_latest_test(f.id)).status_code end as test_status,
                   case when 'test_level' = any (p_fields) then (app.opp_latest_test(f.id)).suggested_level_code end as test_level
              from f) x
  ),
  grouped as (
    select app.group_key_values(v.j, p_fields, p_date_levels) as ks, count(*) as n from v group by 1
  )
  select app.group_counts_result('OPPORTUNITY', p_fields, p_date_levels,
           coalesce(jsonb_agg(jsonb_build_object('ks', to_jsonb(g.ks), 'n', g.n)), '[]'::jsonb))
    into v_result
    from grouped g;
  return v_result;
end;
$function$;

-- Người đang phụ trách hoặc hỗ trợ ít nhất một lead / cơ hội trong phạm vi được xem, cho ô chọn của hộp Lọc nâng cao.
-- Ai gọi: người có LEAD · XEM hoặc OPPORTUNITY · XEM (không cần quyền Giao việc; tên các người này vốn đã hiện ở cột danh sách).
-- Vào: 'LEAD' hoặc 'OPPORTUNITY'. Ra: mã người, tên, mã cơ sở, đã khoá chưa, có phụ trách / hỗ trợ bản ghi nào không; xếp theo tên.
-- Gồm cả tài khoản đã khoá để lọc được bản ghi của người đã nghỉ. Không phân trang: mỗi nhân sự một dòng.
create function app.list_record_staff(p_entity_type text)
returns table (id uuid, display_name text, branch_code text, is_locked boolean, is_owner boolean, is_supporter boolean)
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_scope text;
  v_branches uuid[] := (select app.my_branch_ids());
begin
  if p_entity_type is null or p_entity_type not in ('LEAD', 'OPPORTUNITY') then
    perform app.raise_error('HMT_LOAI_BAN_GHI_SAI', 'Chưa lọc theo người được cho loại bản ghi này.');
  end if;
  v_scope := app.permission_scope(p_entity_type, 'XEM');
  if v_scope is null then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền xem danh sách này.');
  end if;
  return query
    with r as (
      select l.owner_id, l.supporter_id from app.lead l
       where p_entity_type = 'LEAD' and (v_scope = 'TOAN_HE_THONG' or (v_scope = 'CO_SO' and l.branch_id = any (v_branches)))
      union
      select o.owner_id, o.supporter_id from app.opportunity o
       where p_entity_type = 'OPPORTUNITY' and (v_scope = 'TOAN_HE_THONG' or (v_scope = 'CO_SO' and o.branch_id = any (v_branches)))
    ),
    p as (
      select r.owner_id as user_id, true as own, false as sup from r
      union
      select r.supporter_id, false, true from r where r.supporter_id is not null
    )
    select u.id, u.display_name, b.code, u.is_locked, bool_or(p.own), bool_or(p.sup)
      from p
      join app.user_account u on u.id = p.user_id
      left join app.branch b on b.id = u.branch_id
     group by u.id, u.display_name, b.code, u.is_locked
     order by u.display_name, u.id;
end;
$$;

revoke execute on function app.list_record_staff(text) from public, anon;
grant execute on function app.list_record_staff(text) to authenticated;
