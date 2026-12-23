-- Đợt 7 việc 5 (TS-08): «Tái khai thác» (Renew) cơ hội. Anh Trường chốt Q-48 (sửa 22:28 18/12): tiền tố Renew gắn vào LOẠI NGUỒN
-- (Renew Marketing, Renew Telemarketing, Renew Event, Renew Ban Giám Đốc); Nguồn và Kênh (Medium) giữ như cơ hội gốc. Chat duyệt C5, C6, C7 lúc 22:52 18/12.
-- Kế hoạch: HOP-THU/KE-HOACH-THAT-BAI-TAI-KHAI-THAC.md. Mô tả hàm: docs/nghiep-vu/dung-cham-soc-co-hoi.md (mục Tái khai thác). Cần mig 895.
--
-- Làm gì:
--  (1) Loại nguồn thêm 4 mục Renew, extra.renew_of = mã loại gốc. Luật «nguồn thuộc loại nguồn» của cơ hội nới đúng một nhánh: loại Renew nhận
--      nguồn của loại gốc. Lead không nhận loại Renew (luật nguồn của lead không đổi nên tự bị chặn).
--  (2) Cơ hội thêm opportunity_kind (NEW Mới / RENEW Tái khai thác) và renewed_from_id (cơ hội gốc).
--  (3) app.renew_opportunities(p_ids, p_owner_id): một hoặc hàng loạt. Cơ hội đang chăm sóc thì tự Dừng chăm sóc lý do hệ thống
--      «Chuyển tái khai thác»; đang dừng thì giữ lý do cũ. Tạo cơ hội MỚI ở L1. Dòng không qua luật thì bỏ qua, trả lý do.
--  (4) report.lead_funnel (C5): cột cơ hội bỏ cơ hội Renew; cột đã chốt đếm theo lead (lead có cơ hội gốc hoặc Renew nối tiếp lên L8 tính một lần).

select set_config('hmt.migration', 'on', false);

-- ---------------------------------------------------------------------------
-- 1. Loại nguồn Renew (Q-48).
-- ---------------------------------------------------------------------------
-- Loại gốc đang Ngừng (Ban Giám Đốc, từ 30/11) thì bản Renew cũng Ngừng: không hiện ở ô lọc đang dùng, vẫn gắn được cho cơ hội gốc cũ mang loại đó.
insert into app.catalog_item (catalog_code, code, name, sort_order, is_active, is_locked, extra)
select 'SOURCE_TYPE', 'RENEW_' || t.code, 'Renew ' || t.name, 100 + t.sort_order, t.is_active, true, jsonb_build_object('renew_of', t.code)
  from app.catalog_item t
 where t.catalog_code = 'SOURCE_TYPE' and t.code in ('MARKETING', 'TELEMARKETING', 'EVENT', 'BAN_GIAM_DOC');

-- Loại nguồn Renew tương ứng một loại nguồn (gốc đã là Renew thì giữ nguyên, không thêm tiền tố lần hai). Loại gốc không có bản Renew
-- (loại cũ đã Ngừng như REFERRAL, UPSALE: mig 087 đã dời về Marketing) thì dùng Renew Marketing. Nội bộ.
create or replace function app.renew_source_type(p_source_type_code text)
returns text
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce(
    (select code from app.catalog_item where catalog_code = 'SOURCE_TYPE' and code = p_source_type_code and extra ? 'renew_of'),
    (select code from app.catalog_item where catalog_code = 'SOURCE_TYPE' and extra ->> 'renew_of' = p_source_type_code),
    (select code from app.catalog_item where catalog_code = 'SOURCE_TYPE' and extra ->> 'renew_of' = 'MARKETING'));
$$;
revoke execute on function app.renew_source_type(text) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- 2. Cột mới của cơ hội.
-- ---------------------------------------------------------------------------
alter table app.opportunity
  add column opportunity_kind text not null default 'NEW' check (opportunity_kind in ('NEW', 'RENEW')),
  add column renewed_from_id uuid references app.opportunity (id),
  add constraint opportunity_renew_link_check check ((opportunity_kind = 'RENEW') = (renewed_from_id is not null));
comment on column app.opportunity.opportunity_kind is 'Loại cơ hội: NEW Mới, RENEW Tái khai thác (Q-48).';
comment on column app.opportunity.renewed_from_id is 'Cơ hội gốc của cơ hội Tái khai thác.';
-- Chỉ mục (lý do): khoá ngoại; trang cơ hội gốc tìm «Đã tái khai thác thành …». Một phần vì phần lớn cơ hội là Mới.
create index opportunity_renewed_from_idx on app.opportunity (renewed_from_id) where renewed_from_id is not null;

-- ---------------------------------------------------------------------------
-- 3. Trigger kiểm cơ hội (thay bản mig 072): thêm nhánh loại nguồn Renew. Các luật còn lại giữ nguyên từng chữ.
-- ---------------------------------------------------------------------------
create or replace function app.tg_opportunity_checks()
returns trigger
language plpgsql
set search_path = ''
as $$
declare
  v_old_order integer;
  v_new_order integer;
  v_l5_order integer;
  v_first app.prospect_student_v;
begin
  -- Luật: nguồn thuộc đúng loại nguồn, kênh thuộc đúng nguồn (như lead).
  -- Q-48 (18/12): loại nguồn Renew nhận nguồn của loại gốc (extra.renew_of), Nguồn và Kênh giữ như cơ hội gốc.
  if not exists (select from app.catalog_item s join app.catalog_item t on t.id = s.parent_id
                  where s.catalog_code = 'SOURCE' and s.code = new.source_code and t.catalog_code = 'SOURCE_TYPE'
                    and (t.code = new.source_type_code
                         or t.code = (select r.extra ->> 'renew_of' from app.catalog_item r
                                       where r.catalog_code = 'SOURCE_TYPE' and r.code = new.source_type_code))) then
    perform app.raise_error('HMT_NGUON_SAI', 'Nguồn không thuộc loại nguồn đã chọn.');
  end if;
  if new.channel_code is not null and not exists (
       select from app.catalog_item c join app.catalog_item s on s.id = c.parent_id
        where c.catalog_code = 'SOURCE_CHANNEL' and c.code = new.channel_code
          and s.catalog_code = 'SOURCE' and s.code = new.source_code) then
    perform app.raise_error('HMT_NGUON_SAI', 'Kênh không thuộc nguồn đã chọn.');
  end if;
  -- Luật: nhóm con thuộc đúng giai đoạn.
  if new.substage_code is not null and not exists (
       select from app.catalog_item c join app.catalog_item s on s.id = c.parent_id
        where c.catalog_code = 'OPP_SUBSTAGE' and c.code = new.substage_code
          and s.catalog_code = 'OPP_STAGE' and s.code = new.stage_code) then
    perform app.raise_error('HMT_NHOM_CON_SAI', 'Nhóm con không thuộc giai đoạn đã chọn.');
  end if;
  -- Luật: dữ liệu nghiệp vụ không ghi cơ sở văn phòng (Hội sở CS3, R-HT-02).
  if not exists (select from app.branch where id = new.branch_id and not is_office) then
    perform app.raise_error('HMT_CO_SO_VAN_PHONG', 'Cơ sở văn phòng (Hội sở) không có cơ hội.');
  end if;

  if not app.is_migration() then
    -- Luật R-CRM-02: giai đoạn cơ hội chỉ đi tới, không lùi.
    if TG_OP = 'UPDATE' and new.stage_code is distinct from old.stage_code then
      select sort_order into v_old_order from app.catalog_item where catalog_code = 'OPP_STAGE' and code = old.stage_code;
      select sort_order into v_new_order from app.catalog_item where catalog_code = 'OPP_STAGE' and code = new.stage_code;
      if v_new_order < v_old_order then
        perform app.raise_error('HMT_CO_HOI_KHONG_LUI', 'Giai đoạn cơ hội chỉ đi tới, không lùi lại.');
      end if;
    end if;
    -- Luật R-CRM-03: từ L5 trở lên bắt buộc có tên và năm sinh học sinh.
    select sort_order into v_l5_order from app.catalog_item where catalog_code = 'OPP_STAGE' and code = 'L5';
    select sort_order into v_new_order from app.catalog_item where catalog_code = 'OPP_STAGE' and code = new.stage_code;
    if v_new_order >= v_l5_order then
      select * into v_first from app.prospect_student_v where opportunity_id = new.id order by position limit 1;
    end if;
    if v_new_order >= v_l5_order and not new.student_info_missing and (v_first.full_name is null or v_first.birth_year is null) then
      perform app.raise_error('HMT_THIEU_HOC_SINH',
        'Từ giai đoạn L5 trở lên cơ hội bắt buộc có tên và năm sinh của học sinh.');
    end if;
  end if;
  return new;
end;
$$;

-- ---------------------------------------------------------------------------
-- 4. Tái khai thác một cơ hội (nội bộ; renew_opportunities gọi trong khối bắt lỗi riêng từng dòng).
-- Vào: p_id, p_owner_id (người phụ trách chung khi giao hàng loạt; trống thì theo C6). Ra: jsonb {from_code, id, code}.
-- ---------------------------------------------------------------------------
create or replace function app.renew_one_opportunity(p_id uuid, p_owner_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_opp app.opportunity;
  v_owner uuid;
  v_dup text;
  v_id uuid;
  v_code text;
begin
  select * into v_opp from app.opportunity where id = p_id for update;
  if v_opp.id is null then
    perform app.raise_error('HMT_KHONG_TIM_THAY', 'Không tìm thấy cơ hội.');
  end if;
  perform app.assert_can('OPPORTUNITY', 'SUA', v_opp.branch_id);
  perform app.assert_can('OPPORTUNITY', 'TAO', v_opp.branch_id);
  if v_opp.record_status = 'DA_GOP' then
    perform app.raise_error('HMT_BAN_GHI_DA_GOP', 'Cơ hội này đã gộp vào bản khác, chỉ xem được.');
  end if;

  if v_opp.care_status = 'active' then
    -- Q-48: cơ hội đang chăm sóc tự Dừng chăm sóc với lý do hệ thống «Chuyển tái khai thác» (cùng luật chặn và huỷ kèm của mig 895).
    perform app.stop_opportunity_care_internal(p_id, 'CHUYEN_TAI_KHAI_THAC', null, true);
  elsif exists (select from app.sales_order where opportunity_id = p_id and status_code = 'DA_DUYET') then
    -- Luật C1: có đơn Đã duyệt thì không tái khai thác (cơ hội đang dừng giữ lý do cũ, chỉ kiểm chặn).
    perform app.raise_error('HMT_CO_HOI_CO_DON_DA_DUYET', 'Cơ hội đã có đơn đã duyệt, không tái khai thác được.');
  end if;

  -- Luật C7: khoá dòng phụ huynh; cùng phụ huynh + học sinh đã có cơ hội đang chăm sóc khác thì bỏ qua.
  perform 1 from app.parent where id = v_opp.parent_id for update;
  v_dup := app.opp_active_duplicate_code(p_id);
  if v_dup is not null then
    perform app.raise_error('HMT_TRUNG_CO_HOI_DANG_CHAM_SOC',
      format('Phụ huynh và học sinh này đang có cơ hội %s được chăm sóc.', v_dup));
  end if;

  -- Luật C6: người phụ trách = người chọn chung (hàng loạt), không thì người cũ nếu còn hoạt động ở cơ sở, không thì người bấm.
  if p_owner_id is not null then
    if p_owner_id <> auth.uid() then
      perform app.assert_can('OPPORTUNITY', 'GIAO_VIEC', v_opp.branch_id);
    end if;
    v_owner := p_owner_id;
  elsif exists (select from app.user_account
                 where id = v_opp.owner_id and not is_locked and student_code is null and parent_code is null
                   and app.user_in_branch(id, v_opp.branch_id)) then
    -- Cùng điều kiện với app.assert_staff_in_branch (mig 863): chưa khoá, là nhân sự, thuộc cơ sở của cơ hội.
    v_owner := v_opp.owner_id;
  else
    v_owner := auth.uid();
  end if;
  perform app.assert_staff_in_branch(v_owner, v_opp.branch_id);

  -- Q-48: cơ hội MỚI ở L1; loại nguồn Renew tương ứng, Nguồn và Kênh giữ. C6: chiến dịch để trống (chiến dịch cũ đã kết thúc).
  v_code := app.issue_crm_code('CO');
  insert into app.opportunity (
    code, lead_id, parent_id, branch_id, owner_id, supporter_id, need,
    source_type_code, source_code, channel_code, campaign_id, stage_code, substage_code, study_mode_code,
    opportunity_kind, renewed_from_id)
  values (
    v_code, v_opp.lead_id, v_opp.parent_id, v_opp.branch_id, v_owner, null, v_opp.need,
    app.renew_source_type(v_opp.source_type_code), v_opp.source_code, v_opp.channel_code, null, 'L1', null, v_opp.study_mode_code,
    'RENEW', p_id)
  returning id into v_id;

  -- C6: chép danh sách em của cơ hội gốc (hồ sơ học sinh, tên, năm sinh, trường…). Lịch hẹn, phiếu test, báo giá KHÔNG chép.
  insert into app.prospect_student (opportunity_id, branch_id, position, student_id, full_name, birth_date, birth_year, school, self_rating, goal)
  select v_id, ps.branch_id, ps.position, ps.student_id, ps.full_name, ps.birth_date, ps.birth_year, ps.school, ps.self_rating, ps.goal
    from app.prospect_student ps where ps.opportunity_id = p_id;

  perform app.add_system_note('OPPORTUNITY', p_id, format('Tái khai thác thành cơ hội %s.', v_code));
  perform app.add_system_note('OPPORTUNITY', v_id, format('Tái khai thác từ cơ hội %s.', v_opp.code));
  return jsonb_build_object('from_code', v_opp.code, 'id', v_id, 'code', v_code);
end;
$$;
revoke execute on function app.renew_one_opportunity(uuid, uuid) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- 5. app.renew_opportunities: «Tái khai thác» một hoặc nhiều cơ hội.
-- Ai gọi: OPPORTUNITY · SUA + TAO ở cơ sở của từng cơ hội (giao người khác cần GIAO_VIEC). Vào: p_ids, p_owner_id (tuỳ chọn).
-- Ra: jsonb {created: [{from_code, id, code}], skipped: [{id, code, error_code, reason}]}. Giao diện báo «n đã tái khai thác, m bỏ qua: <lý do>».
-- Mỗi dòng chạy trong khối riêng: dòng lỗi hoàn tác phần của nó, dòng khác vẫn tạo.
-- ---------------------------------------------------------------------------
create or replace function app.renew_opportunities(p_ids uuid[], p_owner_id uuid default null)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_id uuid;
  v_created jsonb := '[]'::jsonb;
  v_skipped jsonb := '[]'::jsonb;
  v_hint text;
  v_msg text;
begin
  if coalesce(cardinality(p_ids), 0) = 0 then
    perform app.raise_error('HMT_THIEU_THONG_TIN', 'Chọn ít nhất một cơ hội.');
  end if;
  -- Luật hiệu năng: mỗi lần tối đa số dòng một trang danh sách (tham số list_page_size_max).
  if cardinality(p_ids) > app.get_setting_int('list_page_size_max') then
    perform app.raise_error('HMT_QUA_NHIEU_DONG',
      format('Mỗi lần tái khai thác tối đa %s cơ hội.', app.get_setting_int('list_page_size_max')));
  end if;
  foreach v_id in array (select array_agg(distinct x) from unnest(p_ids) x) loop
    begin
      v_created := v_created || jsonb_build_array(app.renew_one_opportunity(v_id, p_owner_id));
    exception when others then
      get stacked diagnostics v_hint = pg_exception_hint, v_msg = message_text;
      -- Chỉ bỏ qua lỗi nghiệp vụ có mã HMT_; lỗi khác (hỏng dữ liệu, lỗi máy chủ) thì dừng cả lần để không che lỗi.
      if coalesce(v_hint, '') not like 'HMT\_%' then
        raise;
      end if;
      v_skipped := v_skipped || jsonb_build_array(jsonb_build_object(
        'id', v_id, 'code', (select code from app.opportunity where id = v_id), 'error_code', v_hint, 'reason', v_msg));
    end;
  end loop;
  return jsonb_build_object('created', v_created, 'skipped', v_skipped);
end;
$$;
revoke execute on function app.renew_opportunities(uuid[], uuid) from public, anon;
grant execute on function app.renew_opportunities(uuid[], uuid) to authenticated;

-- ---------------------------------------------------------------------------
-- 6. report.lead_funnel (C5, Chat duyệt 22:52 18/12). Giữ tên, thứ tự cột.
--    opportunities: không đếm cơ hội Renew (không đếm trùng). opportunities_won: đếm LEAD có cơ hội (gốc hoặc Renew nối tiếp) ở L8, mỗi lead một lần.
-- ---------------------------------------------------------------------------
create or replace view report.lead_funnel with (security_invoker = true) as
select l.branch_id,
       (l.created_at at time zone 'Asia/Ho_Chi_Minh')::date - extract(day from (l.created_at at time zone 'Asia/Ho_Chi_Minh'))::int + 1 as month_start,
       l.source_type_code, l.source_code, l.campaign_id, l.owner_id,
       count(distinct l.id) as leads,
       count(distinct o.id) filter (where o.opportunity_kind = 'NEW') as opportunities,
       count(distinct l.id) filter (where o.stage_code = 'L8') as opportunities_won
  from app.lead l
  left join app.opportunity o on o.lead_id = l.id and o.record_status = 'DANG_DUNG'
 where l.record_status = 'DANG_DUNG'
 group by 1, 2, 3, 4, 5, 6;

select set_config('hmt.migration', '', false);
