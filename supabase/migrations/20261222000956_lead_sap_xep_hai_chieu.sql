-- Mig 956 (Soi UX 22/12, lô TS-L4 dòng 5; anh OK cho code-c sửa UI/UX, Q-131; Chat cấp số 956): danh sách Lead sắp được
-- cả hai chiều và theo thêm cột. Trước đây chỉ có name_asc, next_appointment_asc (bấm lần hai về thứ tự gốc, không có giảm dần).
-- Thêm giá trị p_sort: name_desc, next_appointment_desc, code_asc, code_desc, stage_asc, stage_desc. Giá trị cũ giữ nguyên nghĩa;
-- giá trị lạ vẫn về mặc định (mới nhất trước). Thứ tự phụ luôn là created_at desc, id nên phân trang ổn định.
-- Hai hàm (ai gọi: như cũ, mỗi hàm tự kiểm quyền; phạm vi dòng, nhật ký xuất không đổi):
--   app.list_leads   chép nguyên bản mig 901, CHỈ thêm dòng order by.
--   app.export_leads chép nguyên bản mig 902, CHỈ thêm dòng order by (file xuất cùng thứ tự với màn).
-- Không thêm chỉ mục: sắp xếp chạy trên tập đã lọc theo phạm vi (cùng cách với name_asc có từ mig 034), trả 50 dòng một trang.
-- Chưa sắp theo Sale phụ trách: cần tên hiển thị từng dòng trên cả tập đã lọc, để lô sau cùng đo EXPLAIN.

-- app.list_leads: bản trước 20261219000901. Chỉ thêm cách sắp xếp.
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
              case when p_sort = 'name_desc' then f.parent_name end desc nulls last,
              case when p_sort = 'next_appointment_desc' then f.next_appointment_at end desc nulls last,
              case when p_sort = 'code_asc' then f.code end asc,
              case when p_sort = 'code_desc' then f.code end desc,
              case when p_sort = 'stage_asc' then f.stage_code end asc,
              case when p_sort = 'stage_desc' then f.stage_code end desc,
              f.created_at desc, f.id
     limit v_limit offset v_offset
  )
  select jsonb_build_object(
           'total', (select count(*) from f),
           'rows', coalesce(jsonb_agg(jsonb_build_object(
             'id', p.id, 'code', p.code, 'parent_name', p.parent_name, 'parent_phone', p.parent_phone,
             'student_name', (app.lead_first(p.id)).full_name, 'student_birth_year', (app.lead_first(p.id)).birth_year,
             'school', (app.lead_first(p.id)).school, 'need', p.need,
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
                      case when p_sort = 'name_desc' then p.parent_name end desc nulls last,
                      case when p_sort = 'next_appointment_desc' then p.next_appointment_at end desc nulls last,
                      case when p_sort = 'code_asc' then p.code end asc,
                      case when p_sort = 'code_desc' then p.code end desc,
                      case when p_sort = 'stage_asc' then p.stage_code end asc,
                      case when p_sort = 'stage_desc' then p.stage_code end desc,
                      p.created_at desc, p.id), '[]'::jsonb))
    into v_result
    from page p
    join app.branch b on b.id = p.branch_id
    left join app.lead m on m.id = p.merged_into_id
    left join app.campaign c on c.id = p.campaign_id;
  return v_result;
end;
$function$;

-- app.export_leads: bản trước 20261220000902. Chỉ thêm cách sắp xếp.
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
              case when p_sort = 'name_desc' then l.parent_name end desc nulls last,
              case when p_sort = 'next_appointment_desc' then l.next_appointment_at end desc nulls last,
              case when p_sort = 'code_asc' then l.code end asc,
              case when p_sort = 'code_desc' then l.code end desc,
              case when p_sort = 'stage_asc' then l.stage_code end asc,
              case when p_sort = 'stage_desc' then l.stage_code end desc,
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
              case when p_sort = 'name_desc' then f.parent_name end desc nulls last,
              case when p_sort = 'next_appointment_desc' then f.next_appointment_at end desc nulls last,
              case when p_sort = 'code_asc' then f.code end asc,
              case when p_sort = 'code_desc' then f.code end desc,
              case when p_sort = 'stage_asc' then f.stage_code end asc,
              case when p_sort = 'stage_desc' then f.stage_code end desc,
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
