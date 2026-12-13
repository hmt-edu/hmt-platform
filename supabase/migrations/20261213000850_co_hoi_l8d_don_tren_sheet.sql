-- Mig 850 (Chat giao 13/12 22:33, anh chốt 22:30; rủi ro CAO: luật lõi cơ hội L8). Chuyển dữ liệu cơ sở 4 theo phase: Phase 1 chỉ dùng tuyển sinh tới báo giá,
-- đơn vẫn lên ở Google Sheet. Ngoại lệ của R-CRM-17: nhóm con L8D «Đã chốt – đơn trên Sheet» do sale CHỌN TAY.
-- Luật:
--   (1) Chỉ chọn khi cơ hội đang ở L8, chưa có đơn còn sống (khác Huỷ) và cơ sở bật tham số opp_l8_external_order_enabled (mặc định TẮT).
--   (2) Bắt buộc ngày chốt (không ở tương lai); ghi chú tuỳ chọn. Ghi lịch sử «Chọn L8D».
--   (3) Có đơn gắn cơ hội thì L8D bị thay theo luật cũ (L8B, L8C; chỉ đi tới). Đơn đầu kỳ nạp (mig 814) cho em của cơ hội L8D thì chuyển L8C.
--   (4) Nhóm con L8 vẫn không đổi tay qua change_opportunity_stage (HMT_NHOM_CON_L8_HE_THONG); L8D chỉ qua app.set_opportunity_l8d.
select set_config('hmt.migration', 'on', false);

-- ---------------------------------------------------------------------------
-- 1. Danh mục, tham số, cột
-- ---------------------------------------------------------------------------
-- Nhóm con L8D thuộc giai đoạn L8 (thứ tự nối tiếp, không trùng).
insert into app.catalog_item (catalog_code, code, name, sort_order, parent_id)
select 'OPP_SUBSTAGE', 'L8D', 'Đã chốt – đơn trên Sheet', (select max(sort_order) + 1 from app.catalog_item where catalog_code = 'OPP_SUBSTAGE'), p.id
  from app.catalog_item p where p.catalog_code = 'OPP_STAGE' and p.code = 'L8';

-- Tham số theo cơ sở, mặc định TẮT (Cấu hình không viết cứng).
insert into app.setting_def
  (key, name, value_type, unit, min_value, max_value, value, allow_branch_override, module, legacy_ref, description)
values
  ('opp_l8_external_order_enabled', 'Cho chọn L8D «Đã chốt – đơn trên Sheet»', 'BOOL', null, null, null, 'false', true, 'BAN_HANG', null,
   'Bật cho cơ sở còn lên đơn ở Google Sheet (chuyển dữ liệu theo phase): sale chọn tay L8D cho cơ hội ở L8 chưa có đơn trên hệ thống. Mặc định tắt.');

-- Ngày chốt: bắt buộc khi nhóm con là L8D; giữ lại khi L8D đã bị thay bởi L8B, L8C (để xem lại). Cột không dùng để lọc, sắp xếp nên không thêm chỉ mục.
alter table app.opportunity add column external_order_closed_on date;
alter table app.opportunity add constraint opportunity_l8d_closed_on_check
  check (substage_code is distinct from 'L8D' or external_order_closed_on is not null);

-- ---------------------------------------------------------------------------
-- 2. app.opp_l8_substage: L8D còn nguyên khi chưa có đơn còn sống (nội bộ; gọi từ opp_sync_l8 và nạp phiếu test mig 815).
-- ---------------------------------------------------------------------------
create or replace function app.opp_l8_substage(p_opportunity_id uuid)
returns text
language sql
stable
security definer
set search_path = ''
as $$
  select case when count(*) = 0
              then case when (select substage_code from app.opportunity where id = p_opportunity_id) = 'L8D' then 'L8D' else 'L8A' end
              when bool_and(o.status_code = 'DA_DUYET') then 'L8C' else 'L8B' end
    from app.sales_order o where o.opportunity_id = p_opportunity_id and o.status_code <> 'HUY';
$$;
revoke execute on function app.opp_l8_substage(uuid) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- 3. app.opp_sync_l8: thứ tự đi tới L8A < L8D < L8B < L8C (L8D chỉ bị thay khi có đơn). Nội bộ; thân giữ nguyên bản mig 789 trừ so sánh thứ tự.
-- ---------------------------------------------------------------------------
create or replace function app.opp_sync_l8(p_opportunity_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  o app.opportunity;
  v_sub text;
  v_order text[] := array['L8A', 'L8D', 'L8B', 'L8C'];
begin
  select * into o from app.opportunity where id = p_opportunity_id for update;
  if o.id is null or o.stage_code <> 'L8' then
    return;
  end if;
  v_sub := app.opp_l8_substage(o.id);
  if coalesce(array_position(v_order, v_sub), 0) <= coalesce(array_position(v_order, o.substage_code), 0) then
    return;
  end if;
  update app.opportunity set substage_code = v_sub where id = o.id;
  perform app.add_system_note('OPPORTUNITY', o.id, 'Hệ thống chuyển ' || v_sub || ' theo tiến độ đơn hàng.');
end;
$$;
revoke execute on function app.opp_sync_l8(uuid) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- 4. app.set_opportunity_l8d: sale chọn L8D.
-- Ai gọi: người có quyền Cơ hội · Sửa ở cơ sở của cơ hội (không thêm quyền riêng, Chat duyệt 13/12).
-- Đầu vào: cơ hội, ngày chốt (bắt buộc, không ở tương lai), ghi chú (tuỳ chọn). Kết quả: không. Chọn lại khi đang L8D thì cập nhật ngày chốt.
-- Lỗi: HMT_L8D_CHUA_O_L8, HMT_L8D_TAT, HMT_L8D_DA_CO_DON, HMT_L8D_DA_QUA, HMT_L8D_THIEU_NGAY, HMT_L8D_NGAY_TUONG_LAI.
-- ---------------------------------------------------------------------------
create or replace function app.set_opportunity_l8d(p_id uuid, p_closed_on date, p_note text default null)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  o app.opportunity;
  v_note text := nullif(btrim(coalesce(p_note, '')), '');
begin
  select * into o from app.opportunity where id = p_id for update;
  if o.id is null then
    perform app.raise_error('HMT_KHONG_TIM_THAY', 'Không tìm thấy cơ hội.');
  end if;
  perform app.assert_can('OPPORTUNITY', 'SUA', o.branch_id);
  if o.record_status = 'DA_GOP' then
    perform app.raise_error('HMT_BAN_GHI_DA_GOP', 'Cơ hội này đã gộp vào bản khác, chỉ xem được.');
  end if;
  -- Luật (1): chỉ ở L8.
  if o.stage_code <> 'L8' then
    perform app.raise_error('HMT_L8D_CHUA_O_L8', 'Chỉ chọn «Đã chốt – đơn trên Sheet» khi cơ hội đã ở L8.');
  end if;
  -- Luật (1): cơ sở phải bật tham số (kiểm cả ở giao diện và ở đây).
  if not coalesce(app.get_setting_bool('opp_l8_external_order_enabled', o.branch_id), false) then
    perform app.raise_error('HMT_L8D_TAT', 'Cơ sở này chưa bật «Đã chốt – đơn trên Sheet».');
  end if;
  -- Luật (1): chưa có đơn còn sống trên hệ thống (khác Huỷ).
  if exists (select from app.sales_order where opportunity_id = o.id and status_code <> 'HUY') then
    perform app.raise_error('HMT_L8D_DA_CO_DON', 'Cơ hội đã có đơn hàng trên hệ thống, nhóm con L8 theo tiến độ đơn.');
  end if;
  -- Luật (1b): chỉ đi tới, không lùi: chỉ chọn được khi đang L8A (hoặc sửa ngày khi đang L8D). L8B, L8C (kể cả L8C do đơn đầu kỳ không gắn cơ hội,
  -- hay L8B còn lại sau khi đơn bị Huỷ) là đã qua bước này.
  if o.substage_code not in ('L8A', 'L8D') then
    perform app.raise_error('HMT_L8D_DA_QUA', 'Cơ hội đã qua bước này, không chọn L8D được.');
  end if;
  -- Luật (2): ngày chốt bắt buộc, không ở tương lai (giờ Việt Nam).
  if p_closed_on is null then
    perform app.raise_error('HMT_L8D_THIEU_NGAY', 'Cần nhập ngày chốt.');
  end if;
  if p_closed_on > (now() at time zone 'Asia/Ho_Chi_Minh')::date then
    perform app.raise_error('HMT_L8D_NGAY_TUONG_LAI', 'Ngày chốt không được ở tương lai.');
  end if;
  update app.opportunity set substage_code = 'L8D', external_order_closed_on = p_closed_on where id = o.id;
  perform app.add_system_note('OPPORTUNITY', o.id, 'Chọn L8D «Đã chốt – đơn trên Sheet», ngày chốt ' || to_char(p_closed_on, 'DD/MM/YYYY')
    || coalesce('. Ghi chú: ' || v_note, '') || '.');
end;
$$;
revoke execute on function app.set_opportunity_l8d(uuid, date, text) from public, anon;
grant execute on function app.set_opportunity_l8d(uuid, date, text) to authenticated;

-- ---------------------------------------------------------------------------
-- 5. Đơn đầu kỳ nạp cho em của cơ hội L8D thì chuyển L8C (luật (3)).
-- «Em của cơ hội»: hồ sơ học sinh gắn ở danh sách em (prospect_student.student_id, mig 813, 820; cột opportunity.student_id đã bỏ ở mig 43).
-- Trigger trên dòng đơn đầu kỳ (dòng có opening_amount, mig 814): chạy cùng giao dịch với việc tạo đơn đầu kỳ. Nội bộ.
-- ---------------------------------------------------------------------------
create or replace function app.opp_l8d_close_by_opening(p_student_id uuid)
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_id uuid;
  v_n integer := 0;
begin
  for v_id in
    select o.id from app.opportunity o
     where o.stage_code = 'L8' and o.substage_code = 'L8D'
       and exists (select from app.prospect_student ps where ps.opportunity_id = o.id and ps.student_id = p_student_id)
     order by o.id for update
  loop
    update app.opportunity set substage_code = 'L8C' where id = v_id;
    perform app.add_system_note('OPPORTUNITY', v_id, 'Hệ thống chuyển L8C: đã nạp đơn đầu kỳ cho em của cơ hội.');
    v_n := v_n + 1;
  end loop;
  return v_n;
end;
$$;
revoke execute on function app.opp_l8d_close_by_opening(uuid) from public, anon, authenticated;

create or replace function app.tg_opening_line_opp_l8d()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform app.opp_l8d_close_by_opening(new.student_id);
  return null;
end;
$$;
revoke execute on function app.tg_opening_line_opp_l8d() from public, anon, authenticated;
create trigger sales_order_line_opening_opp_l8d after insert on app.sales_order_line
  for each row when (new.opening_amount is not null and new.student_id is not null) execute function app.tg_opening_line_opp_l8d();

select set_config('hmt.migration', '', false);
