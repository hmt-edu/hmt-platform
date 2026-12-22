-- Migration 945 (Q-123, anh Trường OK 22/12 qua Chat 14:07): lead đã có cơ hội không kéo tay về C1 «Data mới».
-- (1) app.change_lead_stage (bản mig 938): chặn về C1 khi lead có cơ hội đang dùng (HMT_LEAD_CO_CO_HOI_VE_C1). Mọi đường đổi giai đoạn lead
--     đi qua hàm này (kéo thả Kanban, chọn ở bản ghi, giao kèm giai đoạn mig 894) nên chặn một chỗ. Lead đang ở C1 sẵn thì không chặn
--     (đổi nhóm con trong C1, hoàn tác về đúng chỗ cũ).
-- (2) app.lead_board (bản mig 900, lọc nhiều Sale): mỗi thẻ thêm has_opportunity để giao diện không cho thả thẻ đó vào cột C1. Chỉ thêm khoá đó.
-- Chỉ mục: không thêm; dùng opportunity_lead_idx (opportunity.lead_id), chỉ tính cho thẻ đang hiện (đã giới hạn số thẻ mỗi cột).
-- Chữ ký và GRANT giữ nguyên (create or replace).

select set_config('hmt.migration', 'on', false);

-- (1)
create or replace function app.change_lead_stage(
  p_id uuid, p_stage_code text, p_substage_code text default null,
  p_expect_stage text default null, p_expect_substage text default null)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_lead app.lead;
begin
  select * into v_lead from app.lead where id = p_id;
  if v_lead.id is null then
    perform app.raise_error('HMT_KHONG_TIM_THAY', 'Không tìm thấy lead.');
  end if;
  perform app.assert_can('LEAD', 'SUA', v_lead.branch_id);
  if v_lead.record_status = 'DA_GOP' then
    perform app.raise_error('HMT_BAN_GHI_DA_GOP', 'Lead này đã gộp vào bản khác, chỉ xem được.');
  end if;
  -- Luật mig 938: Hoàn tác chỉ khi lead còn đúng giai đoạn, nhóm con mà thao tác vừa đặt.
  if p_expect_stage is not null
     and (v_lead.stage_code is distinct from p_expect_stage or v_lead.substage_code is distinct from p_expect_substage) then
    perform app.raise_error('HMT_HOAN_TAC_DA_DOI', 'Lead đã đổi sau thao tác này, không hoàn tác được. Tải lại để xem giai đoạn hiện tại.');
  end if;
  -- Luật R-CRM-09: C4D chỉ hệ thống gắn.
  if p_substage_code = 'C4D' then
    perform app.raise_error('HMT_C4D_HE_THONG', 'Nhóm con "Tạo cơ hội thành công" do hệ thống tự gắn, không chọn được.');
  end if;
  -- Luật mig 945 (Q-123, anh OK 22/12): lead đã có cơ hội đang dùng không về lại C1 «Data mới» (kéo tay, chọn ở bản ghi, giao kèm giai đoạn).
  if p_stage_code = 'C1' and v_lead.stage_code is distinct from 'C1' and exists (
       select from app.opportunity o where o.lead_id = p_id and o.record_status = 'DANG_DUNG') then
    perform app.raise_error('HMT_LEAD_CO_CO_HOI_VE_C1', 'Lead đã có cơ hội nên không chuyển về «Data mới» được.');
  end if;
  perform app.assert_catalog_code_active('LEAD_STAGE', p_stage_code);
  if p_substage_code is not null then
    perform app.assert_catalog_code_active('LEAD_SUBSTAGE', p_substage_code);
  end if;
  -- Luật R-CRM-41: giai đoạn có nhóm con chọn tay thì phải chọn một nhóm con.
  if p_substage_code is null and exists (
       select from app.catalog_item s
         join app.catalog_item st on st.id = s.parent_id and st.catalog_code = 'LEAD_STAGE'
        where s.catalog_code = 'LEAD_SUBSTAGE' and st.code = p_stage_code and s.is_active and s.code <> 'C4D') then
    perform app.raise_error('HMT_THIEU_NHOM_CON',
      format('Chọn nhóm con khi chuyển lead sang giai đoạn %s.', p_stage_code));
  end if;
  update app.lead set stage_code = p_stage_code, substage_code = p_substage_code where id = p_id;
end;
$$;

-- (2)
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
               'next_appointment_at', t.next_appointment_at, 'created_at', t.created_at,
               -- Mig 945: thẻ có cơ hội đang dùng thì không kéo về C1 (chỉ thẻ đang hiện, chỉ mục opportunity_lead_idx).
               'has_opportunity', exists (select from app.opportunity o where o.lead_id = t.id and o.record_status = 'DANG_DUNG'))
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

select set_config('hmt.migration', '', false);
