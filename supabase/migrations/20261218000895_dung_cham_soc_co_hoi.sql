-- Đợt 7 việc 4 (TS-08): «Dừng chăm sóc» và «Chăm sóc lại» cơ hội. Anh Trường chốt Q-46 (tên), Q-47 (lý do hai cấp), 18/12/2026;
-- Chat duyệt kế hoạch 22:52 18/12 (C1: chặn khi có đơn Đã duyệt; L8D được dừng kèm cảnh báo; C7: cách so cùng phụ huynh + học sinh).
-- Kế hoạch: HOP-THU/KE-HOACH-THAT-BAI-TAI-KHAI-THAC.md. Mô tả hàm: docs/nghiep-vu/dung-cham-soc-co-hoi.md.
--
-- Làm gì:
--  (1) Cơ hội thêm trạng thái chăm sóc tách khỏi giai đoạn: active (Đang chăm sóc) / lost (Dừng chăm sóc). Dừng thì giai đoạn, nhóm con giữ nguyên.
--  (2) Hai danh mục mở hai tầng: «Nhóm lý do dừng chăm sóc» → «Lý do dừng chăm sóc» (Q-47). Lý do gợi ý theo nhóm con nằm ở extra.suggest_substages;
--      lý do hệ thống (extra.system = true, «Chuyển tái khai thác») không chọn tay được.
--  (3) app.opportunity_care_info: một lần gọi cho trang cơ hội và hộp «Dừng chăm sóc» (trạng thái, lý do gợi ý, những gì sẽ huỷ kèm, chỗ chặn).
--  (4) app.stop_opportunity_care: dừng chăm sóc, huỷ kèm lịch hẹn Chưa làm, phiếu test Nháp, đơn Nháp/Đã trình, báo giá còn mở (một giao dịch).
--  (5) app.resume_opportunity_care: chăm sóc lại, giữ giai đoạn; chặn khi cùng phụ huynh + học sinh đã có cơ hội đang chăm sóc khác.
--  (6) Trigger chặn thao tác trên cơ hội đang dừng (đổi giai đoạn, giao người, tạo lịch hẹn, phiếu test, báo giá, đơn; mở lại lịch hẹn, phiếu đã huỷ).
-- Không đổi ma trận quyền: dùng OPPORTUNITY · SUA theo cơ sở của cơ hội. Không đổi hàm danh sách (lọc theo chăm sóc làm ở mig 897 sau mig 893).

select set_config('hmt.migration', 'on', false);

-- ---------------------------------------------------------------------------
-- 1. Danh mục lý do dừng chăm sóc (Q-47, bản anh OK 22:25 18/12).
-- ---------------------------------------------------------------------------
insert into app.catalog (code, name, kind, parent_catalog, linked_catalog, description, sort_order) values
  ('OPP_STOP_REASON_GROUP', 'Nhóm lý do dừng chăm sóc', 'MO', null, null,
   'Tầng 1 của lý do dừng chăm sóc cơ hội (để thống kê). Nhóm «Hệ thống» chỉ hệ thống dùng.', 90),
  ('OPP_STOP_REASON', 'Lý do dừng chăm sóc', 'MO', 'OPP_STOP_REASON_GROUP', null,
   'Tầng 2. extra.suggest_substages: nhóm con cơ hội mà lý do này được điền sẵn; extra.system: lý do hệ thống, không chọn tay.', 91);

insert into app.catalog_item (catalog_code, code, name, sort_order, is_locked, requires_note) values
  ('OPP_STOP_REASON_GROUP', 'NHU_CAU', 'Nhu cầu', 1, false, false),
  ('OPP_STOP_REASON_GROUP', 'SAN_PHAM', 'Sản phẩm', 2, false, false),
  ('OPP_STOP_REASON_GROUP', 'HOC_PHI', 'Học phí', 3, false, false),
  ('OPP_STOP_REASON_GROUP', 'THOI_GIAN_DIA_DIEM', 'Thời gian, địa điểm', 4, false, false),
  ('OPP_STOP_REASON_GROUP', 'LIEN_LAC', 'Liên lạc', 5, false, false),
  ('OPP_STOP_REASON_GROUP', 'DU_LIEU', 'Dữ liệu', 6, false, false),
  ('OPP_STOP_REASON_GROUP', 'HE_THONG', 'Hệ thống', 7, true, false),
  ('OPP_STOP_REASON_GROUP', 'KHAC', 'Khác', 8, true, false);

insert into app.catalog_item (catalog_code, code, name, sort_order, is_locked, requires_note, parent_id, extra)
select 'OPP_STOP_REASON', v.code, v.name, v.sort_order, v.is_locked, v.requires_note, g.id, v.extra::jsonb
  from (values
    ('NHU_CAU', 'KHONG_CO_NHU_CAU', 'Không có nhu cầu', 1, false, false, '{"suggest_substages": ["L3A", "L7R"]}'),
    ('NHU_CAU', 'CHUA_CO_NHU_CAU', 'Chưa có nhu cầu thời điểm này', 2, false, false, '{"suggest_substages": ["L3B"]}'),
    ('NHU_CAU', 'CON_KHONG_MUON_HOC', 'Con không muốn học', 3, false, false, '{"suggest_substages": ["L5F", "L7S"]}'),
    ('NHU_CAU', 'DANG_HOC_NOI_KHAC', 'Đang học ở nơi khác', 4, false, false, '{"suggest_substages": ["L3C"]}'),
    ('SAN_PHAM', 'KHONG_PHU_HOP_CHUONG_TRINH', 'Không phù hợp chương trình', 5, false, false, '{"suggest_substages": ["L3D", "L7N"]}'),
    ('SAN_PHAM', 'KHONG_PHU_HOP_DO_TUOI', 'Không phù hợp độ tuổi', 6, false, false, '{"suggest_substages": ["L3F"]}'),
    ('SAN_PHAM', 'KHONG_PHU_HOP_HINH_THUC', 'Không phù hợp hình thức học', 7, false, false, '{"suggest_substages": ["L7P"]}'),
    ('HOC_PHI', 'KHONG_PHU_HOP_HOC_PHI', 'Không phù hợp học phí', 8, false, false, '{"suggest_substages": ["L3E", "L7M"]}'),
    ('HOC_PHI', 'KHONG_DONG_Y_THANH_TOAN', 'Không đồng ý chính sách thanh toán', 9, false, false, '{"suggest_substages": ["L8A", "L8B"]}'),
    ('THOI_GIAN_DIA_DIEM', 'KHONG_PHU_HOP_THOI_GIAN', 'Không phù hợp thời gian học', 10, false, false, '{"suggest_substages": ["L7O"]}'),
    ('THOI_GIAN_DIA_DIEM', 'KHONG_PHU_HOP_DIA_DIEM', 'Không phù hợp địa điểm', 11, false, false, '{"suggest_substages": ["L3G", "L7Q"]}'),
    ('LIEN_LAC', 'KHONG_LIEN_LAC_DUOC', 'Không liên lạc được', 12, false, false, '{"suggest_substages": ["L2B", "L5C"]}'),
    ('LIEN_LAC', 'KHONG_NGHE_MAY', 'Không nghe máy nhiều lần', 13, false, false, '{"suggest_substages": ["L3H"]}'),
    ('LIEN_LAC', 'HUY_TEST_NHIEU_LAN', 'Huỷ test nhiều lần', 14, false, false, '{"suggest_substages": ["L5O"]}'),
    ('DU_LIEU', 'DATA_SAI_THONG_TIN', 'Data sai thông tin', 15, false, false, '{}'),
    ('DU_LIEU', 'DATA_TRUNG', 'Data trùng', 16, false, false, '{}'),
    ('DU_LIEU', 'DATA_RAC', 'Data rác', 17, false, false, '{}'),
    ('HE_THONG', 'CHUYEN_TAI_KHAI_THAC', 'Chuyển tái khai thác', 18, true, false, '{"system": true}'),
    ('KHAC', 'KHAC', 'Khác', 19, true, true, '{}')
  ) as v (group_code, code, name, sort_order, is_locked, requires_note, extra)
  join app.catalog_item g on g.catalog_code = 'OPP_STOP_REASON_GROUP' and g.code = v.group_code;

-- Lý do huỷ phiếu test khi cơ hội dừng chăm sóc: mục kỹ thuật, KHÔNG nối nhóm con (không đổi nhóm con L5), để Ngừng sẵn nên không hiện
-- ở ô chọn huỷ phiếu bằng tay; khoá để không ai bật lại nhầm. Tên vẫn hiện đúng ở lịch sử phiếu.
insert into app.catalog_item (catalog_code, code, name, sort_order, is_active, is_locked, requires_note)
values ('TEST_CANCEL_REASON', 'DUNG_CHAM_SOC', 'Cơ hội dừng chăm sóc', 99, false, true, false);

-- ---------------------------------------------------------------------------
-- 2. Cột mới của cơ hội. Dữ liệu cũ mặc định Đang chăm sóc, không cần điền bù.
-- ---------------------------------------------------------------------------
alter table app.opportunity
  add column care_status text not null default 'active' check (care_status in ('active', 'lost')),
  add column stop_reason_group_catalog text not null default 'OPP_STOP_REASON_GROUP'
    check (stop_reason_group_catalog = 'OPP_STOP_REASON_GROUP'),
  add column stop_reason_group_code text,
  add column stop_reason_catalog text not null default 'OPP_STOP_REASON' check (stop_reason_catalog = 'OPP_STOP_REASON'),
  add column stop_reason_code text,
  add column stop_note text,
  add column stopped_at timestamptz,
  add column stopped_by uuid references app.user_account (id),
  add constraint opportunity_stop_reason_group_fk foreign key (stop_reason_group_catalog, stop_reason_group_code)
    references app.catalog_item (catalog_code, code),
  add constraint opportunity_stop_reason_fk foreign key (stop_reason_catalog, stop_reason_code)
    references app.catalog_item (catalog_code, code),
  -- Luật: Dừng chăm sóc thì phải có nhóm lý do, lý do, lúc dừng, người dừng; Đang chăm sóc thì các cột này trống.
  add constraint opportunity_care_fields_check check (
    (care_status = 'lost') = (stop_reason_group_code is not null and stop_reason_code is not null
                              and stopped_at is not null and stopped_by is not null)
    and (care_status = 'lost' or stop_note is null));

comment on column app.opportunity.care_status is 'Chăm sóc: active = Đang chăm sóc, lost = Dừng chăm sóc (Q-46). Tách khỏi giai đoạn; giai đoạn giữ nguyên khi dừng.';
comment on column app.opportunity.stop_reason_code is 'Lý do dừng chăm sóc (danh mục OPP_STOP_REASON, Q-47). Chăm sóc lại thì xoá; lịch sử ở audit_log và ghi chú hệ thống.';

-- Chỉ mục (lý do): người dừng là khoá ngoại tới user_account; một phần vì phần lớn cơ hội đang chăm sóc (cột trống).
create index opportunity_stopped_by_idx on app.opportunity (stopped_by) where stopped_by is not null;
-- Chỉ mục (lý do): kiểm «cùng phụ huynh đã có cơ hội đang chăm sóc» khi Chăm sóc lại, Tái khai thác (C7) tra theo phụ huynh trong
-- các cơ hội đang chăm sóc, đang dùng. Lọc danh sách theo chăm sóc làm ở mig 897 kèm chỉ mục riêng.
create index opportunity_parent_active_care_idx on app.opportunity (parent_id)
  where care_status = 'active' and record_status = 'DANG_DUNG';

-- ---------------------------------------------------------------------------
-- 3. Hàm con dùng chung.
-- ---------------------------------------------------------------------------

-- Lý do gợi ý cho nhóm con hiện tại: mục đang dùng, không phải lý do hệ thống, có nhóm con trong extra.suggest_substages.
-- Nội bộ (hàm nghiệp vụ gọi). Kết quả: (group_code, reason_code) hoặc dòng trống.
create or replace function app.opp_stop_suggestion(p_substage_code text, out group_code text, out reason_code text)
language sql
stable
security definer
set search_path = ''
as $$
  select g.code, r.code
    from app.catalog_item r
    join app.catalog_item g on g.id = r.parent_id
   where r.catalog_code = 'OPP_STOP_REASON' and r.is_active and g.is_active
     and coalesce((r.extra ->> 'system')::boolean, false) = false
     and (r.extra -> 'suggest_substages') ? p_substage_code
   order by g.sort_order, r.sort_order
   limit 1;
$$;
revoke execute on function app.opp_stop_suggestion(text) from public, anon, authenticated;

-- Cùng học sinh (C7, Chat duyệt 22:52 18/12), so em đầu của hai cơ hội:
--  cả hai có hồ sơ học sinh thì so mã hồ sơ; không thì so tên (bỏ dấu, viết thường) và năm sinh nếu cả hai có;
--  cả hai chưa có tên em thì coi như cùng (cùng phụ huynh, chưa phân biệt được em nào). Nội bộ.
create or replace function app.opp_same_student(p_a uuid, p_b uuid)
returns boolean
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_a app.prospect_student_v := app.opp_first(p_a);
  v_b app.prospect_student_v := app.opp_first(p_b);
begin
  if v_a.student_id is not null and v_b.student_id is not null then
    return v_a.student_id = v_b.student_id;
  end if;
  if v_a.full_name is null and v_b.full_name is null then
    return true;
  end if;
  if v_a.full_name is null or v_b.full_name is null then
    return false;
  end if;
  return app.fold_text(v_a.full_name) = app.fold_text(v_b.full_name)
     and (v_a.birth_year is null or v_b.birth_year is null or v_a.birth_year = v_b.birth_year);
end;
$$;
revoke execute on function app.opp_same_student(uuid, uuid) from public, anon, authenticated;

-- Cơ hội đang chăm sóc khác của cùng phụ huynh + học sinh (C7). Trả mã cơ hội đầu tiên tìm được, không có thì null. Nội bộ.
create or replace function app.opp_active_duplicate_code(p_id uuid)
returns text
language sql
stable
security definer
set search_path = ''
as $$
  select o.code
    from app.opportunity me
    join app.opportunity o on o.parent_id = me.parent_id and o.id <> me.id
   where me.id = p_id and o.care_status = 'active' and o.record_status = 'DANG_DUNG'
     and app.opp_same_student(me.id, o.id)
   order by o.created_at, o.id
   limit 1;
$$;
revoke execute on function app.opp_active_duplicate_code(uuid) from public, anon, authenticated;

-- Chỗ chặn dừng chăm sóc (dùng chung cho xem trước và dừng thật). Trả (code, message) của chặn đầu tiên, không chặn thì dòng trống. Nội bộ.
create or replace function app.opp_stop_blocker(p_id uuid, out code text, out message text)
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_codes text;
begin
  -- Luật C1 (Chat 22:52 18/12): có đơn Đã duyệt thì không dừng chăm sóc được (khách đã chốt mua trên hệ thống).
  select string_agg(o.code, ', ' order by o.code) into v_codes
    from app.sales_order o where o.opportunity_id = p_id and o.status_code = 'DA_DUYET';
  if v_codes is not null then
    code := 'HMT_CO_HOI_CO_DON_DA_DUYET';
    message := format('Cơ hội đã có đơn đã duyệt (%s), không dừng chăm sóc được.', v_codes);
    return;
  end if;
  -- Luật: phiếu test đang làm (Đang test, Chờ giáo viên nhận xét) thì chờ xong hoặc huỷ phiếu trước; không huỷ ngang bài đang làm.
  select string_agg(t.code, ', ' order by t.code) into v_codes
    from app.student_test t where t.opportunity_id = p_id and t.status_code in ('TESTING', 'TEACHER_REVIEW');
  if v_codes is not null then
    code := 'HMT_PHIEU_DANG_DO';
    message := format('Cơ hội còn phiếu test đang làm (%s). Hoàn thành hoặc huỷ phiếu trước khi dừng chăm sóc.', v_codes);
  end if;
end;
$$;
revoke execute on function app.opp_stop_blocker(uuid) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- 4. app.opportunity_care_info: dữ liệu cho trang cơ hội và hộp «Dừng chăm sóc», MỘT lần gọi.
-- Ai gọi: người xem được cơ hội (OPPORTUNITY · XEM theo cơ sở). Vào: p_id. Ra: jsonb
--   {care_status, stop: {group_code, group_name, reason_code, reason_name, note, stopped_at, stopped_by_name} | null,
--    suggestion: {group_code, reason_code} | null, will_cancel: {appointments, tests, quotations, orders},
--    blocker: {code, message} | null, sheet_order_warning: bool, duplicate_code: text | null}.
-- ---------------------------------------------------------------------------
create or replace function app.opportunity_care_info(p_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_opp app.opportunity;
  v_sug record;
  v_block record;
begin
  select * into v_opp from app.opportunity where id = p_id;
  if v_opp.id is null then
    perform app.raise_error('HMT_KHONG_TIM_THAY', 'Không tìm thấy cơ hội.');
  end if;
  perform app.assert_can('OPPORTUNITY', 'XEM', v_opp.branch_id);
  select * into v_sug from app.opp_stop_suggestion(v_opp.substage_code);
  select * into v_block from app.opp_stop_blocker(p_id);
  return jsonb_build_object(
    'care_status', v_opp.care_status,
    'stop', case when v_opp.care_status = 'lost' then jsonb_build_object(
        'group_code', v_opp.stop_reason_group_code,
        'group_name', (select name from app.catalog_item where catalog_code = 'OPP_STOP_REASON_GROUP' and code = v_opp.stop_reason_group_code),
        'reason_code', v_opp.stop_reason_code,
        'reason_name', (select name from app.catalog_item where catalog_code = 'OPP_STOP_REASON' and code = v_opp.stop_reason_code),
        'note', v_opp.stop_note,
        'stopped_at', v_opp.stopped_at,
        'stopped_by_name', app.staff_display_name(v_opp.stopped_by)) end,
    'suggestion', case when v_sug.reason_code is not null then
        jsonb_build_object('group_code', v_sug.group_code, 'reason_code', v_sug.reason_code) end,
    'will_cancel', jsonb_build_object(
        'appointments', (select count(*) from app.appointment where opportunity_id = p_id and status = 'CHUA_LAM'),
        'tests', (select count(*) from app.student_test where opportunity_id = p_id and status_code = 'DRAFT'),
        'quotations', (select count(*) from app.quotation where opportunity_id = p_id and status_code in ('NHAP', 'DA_GUI')),
        'orders', (select count(*) from app.sales_order where opportunity_id = p_id and status_code in ('NHAP', 'DA_TRINH'))),
    'blocker', case when v_block.code is not null then jsonb_build_object('code', v_block.code, 'message', v_block.message) end,
    -- Luật C1: L8D (đơn chốt trên Sheet cũ, ngoài hệ thống) vẫn được dừng, hộp cảnh báo một dòng.
    'sheet_order_warning', v_opp.external_order_closed_on is not null,
    'duplicate_code', case when v_opp.care_status = 'lost' then app.opp_active_duplicate_code(p_id) end);
end;
$$;
revoke execute on function app.opportunity_care_info(uuid) from public, anon;
grant execute on function app.opportunity_care_info(uuid) to authenticated;

-- ---------------------------------------------------------------------------
-- 5. Huỷ kèm khi dừng chăm sóc (nội bộ, gọi trong giao dịch của stop_opportunity_care và renew sau này).
-- Thứ tự: đơn trước (báo giá có đơn đang sống thì không huỷ được), rồi báo giá, phiếu test Nháp, lịch hẹn Chưa làm.
-- Đơn, báo giá đi qua hàm huỷ sẵn có nên giữ đủ luật của chúng (R-TIEN-38: đơn Nháp chỉ người lập, đơn Đã trình chỉ người duyệt huỷ).
-- Phiếu test Nháp và lịch hẹn huỷ thẳng, KHÔNG đổi nhóm con L5 (giai đoạn giữ nguyên khi dừng). Ra: jsonb đếm số đã huỷ.
-- ---------------------------------------------------------------------------
create or replace function app.opp_cancel_open_work(p_id uuid, p_reason_text text)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_row record;
  v_orders integer := 0;
  v_quotes integer := 0;
  v_tests integer := 0;
  v_appts integer := 0;
  v_note text := 'Cơ hội dừng chăm sóc: ' || p_reason_text;
begin
  for v_row in select id from app.sales_order where opportunity_id = p_id and status_code in ('NHAP', 'DA_TRINH') order by created_at, id loop
    perform app.cancel_order(v_row.id, 'KHAC', v_note);
    v_orders := v_orders + 1;
  end loop;
  for v_row in select id from app.quotation where opportunity_id = p_id and status_code in ('NHAP', 'DA_GUI') order by created_at, id loop
    perform app.cancel_quotation(v_row.id, v_note);
    v_quotes := v_quotes + 1;
  end loop;
  for v_row in select id from app.student_test where opportunity_id = p_id and status_code = 'DRAFT' order by created_at, id loop
    update app.student_test
       set status_code = 'CANCELLED', cancel_reason_code = 'DUNG_CHAM_SOC', cancel_note = v_note,
           cancelled_at = now(), cancelled_by = auth.uid()
     where id = v_row.id;
    perform app.cancel_test_reminder(v_row.id);
    v_tests := v_tests + 1;
  end loop;
  update app.appointment
     set status = 'HUY', cancel_reason_code = 'KHAC', cancel_note = v_note, cancelled_at = now(), cancelled_by = auth.uid()
   where opportunity_id = p_id and status = 'CHUA_LAM';
  get diagnostics v_appts = row_count;
  return jsonb_build_object('orders', v_orders, 'quotations', v_quotes, 'tests', v_tests, 'appointments', v_appts);
end;
$$;
revoke execute on function app.opp_cancel_open_work(uuid, text) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- 6. app.stop_opportunity_care: Dừng chăm sóc một cơ hội.
-- Ai gọi: người có OPPORTUNITY · SUA ở cơ sở của cơ hội. Vào: p_id, p_reason_code (lý do tầng 2), p_note (bắt buộc khi lý do «Khác»).
-- Ra: jsonb {id, code, cancelled: {orders, quotations, tests, appointments}}.
-- Luật: Q-46, Q-47, C1 (KE-HOACH-THAT-BAI-TAI-KHAI-THAC.md mục 0, 3). Lý do hệ thống chỉ hàm nội bộ gắn (p_system = true, không cấp cho giao diện).
-- ---------------------------------------------------------------------------
create or replace function app.stop_opportunity_care_internal(p_id uuid, p_reason_code text, p_note text, p_system boolean)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_opp app.opportunity;
  v_reason app.catalog_item;
  v_group app.catalog_item;
  v_block record;
  v_note text := nullif(btrim(coalesce(p_note, '')), '');
  v_cancelled jsonb;
  v_line text;
begin
  select * into v_opp from app.opportunity where id = p_id for update;
  if v_opp.id is null then
    perform app.raise_error('HMT_KHONG_TIM_THAY', 'Không tìm thấy cơ hội.');
  end if;
  perform app.assert_can('OPPORTUNITY', 'SUA', v_opp.branch_id);
  -- Luật R-CRM-22: cơ hội đã gộp chỉ xem.
  if v_opp.record_status = 'DA_GOP' then
    perform app.raise_error('HMT_BAN_GHI_DA_GOP', 'Cơ hội này đã gộp vào bản khác, chỉ xem được.');
  end if;
  -- Luật: đã dừng thì không dừng lần nữa.
  if v_opp.care_status = 'lost' then
    perform app.raise_error('HMT_CO_HOI_DUNG_CHAM_SOC', 'Cơ hội đã dừng chăm sóc.');
  end if;
  -- Luật Q-47: bắt buộc chọn lý do đang dùng trong danh mục.
  if p_reason_code is null then
    perform app.raise_error('HMT_THIEU_LY_DO', 'Chọn lý do dừng chăm sóc.');
  end if;
  select * into v_reason from app.catalog_item where catalog_code = 'OPP_STOP_REASON' and code = p_reason_code and is_active;
  select * into v_group from app.catalog_item where id = v_reason.parent_id and is_active;
  if v_reason.id is null or v_group.id is null then
    perform app.raise_error('HMT_LY_DO_SAI', 'Lý do dừng chăm sóc không có trong danh mục hoặc đã ngừng dùng.');
  end if;
  -- Luật Q-47: lý do hệ thống («Chuyển tái khai thác») không chọn tay.
  if coalesce((v_reason.extra ->> 'system')::boolean, false) and not p_system then
    perform app.raise_error('HMT_LY_DO_HE_THONG', 'Lý do này do hệ thống tự gắn, không chọn tay được.');
  end if;
  -- Luật R-HT-04: lý do «Khác» bắt buộc ghi chú.
  if v_reason.requires_note and v_note is null then
    perform app.raise_error('HMT_THIEU_GHI_CHU', 'Chọn «Khác» thì phải ghi chú lý do.');
  end if;
  -- Luật C1 và phiếu đang làm: xem app.opp_stop_blocker.
  select * into v_block from app.opp_stop_blocker(p_id);
  if v_block.code is not null then
    perform app.raise_error(v_block.code, v_block.message);
  end if;

  -- Luật C1: đơn Nháp, Đã trình, báo giá còn mở, phiếu test Nháp, lịch hẹn Chưa làm huỷ kèm trong cùng giao dịch.
  v_cancelled := app.opp_cancel_open_work(p_id, v_reason.name);

  update app.opportunity
     set care_status = 'lost', stop_reason_group_code = v_group.code, stop_reason_code = v_reason.code, stop_note = v_note,
         stopped_at = now(), stopped_by = auth.uid()
   where id = p_id;

  v_line := format('Dừng chăm sóc. Lý do: %s › %s.', v_group.name, v_reason.name);
  if v_note is not null then
    v_line := v_line || format(' Ghi chú: %s', v_note);
  end if;
  perform app.add_system_note('OPPORTUNITY', p_id, v_line);
  return jsonb_build_object('id', p_id, 'code', v_opp.code, 'cancelled', v_cancelled);
end;
$$;
revoke execute on function app.stop_opportunity_care_internal(uuid, text, text, boolean) from public, anon, authenticated;

create or replace function app.stop_opportunity_care(p_id uuid, p_reason_code text, p_note text default null)
returns jsonb
language sql
security definer
set search_path = ''
as $$
  select app.stop_opportunity_care_internal(p_id, p_reason_code, p_note, false);
$$;
revoke execute on function app.stop_opportunity_care(uuid, text, text) from public, anon;
grant execute on function app.stop_opportunity_care(uuid, text, text) to authenticated;

-- ---------------------------------------------------------------------------
-- 7. app.resume_opportunity_care: «Chăm sóc lại».
-- Ai gọi: OPPORTUNITY · SUA ở cơ sở của cơ hội. Vào: p_id. Ra: jsonb {id, code}.
-- Luật: Q-46; giai đoạn, nhóm con giữ nguyên; những gì đã huỷ kèm không mở lại. C7: cùng phụ huynh + học sinh đã có cơ hội đang chăm sóc thì chặn.
-- ---------------------------------------------------------------------------
create or replace function app.resume_opportunity_care(p_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_opp app.opportunity;
  v_dup text;
begin
  select * into v_opp from app.opportunity where id = p_id for update;
  if v_opp.id is null then
    perform app.raise_error('HMT_KHONG_TIM_THAY', 'Không tìm thấy cơ hội.');
  end if;
  perform app.assert_can('OPPORTUNITY', 'SUA', v_opp.branch_id);
  if v_opp.record_status = 'DA_GOP' then
    perform app.raise_error('HMT_BAN_GHI_DA_GOP', 'Cơ hội này đã gộp vào bản khác, chỉ xem được.');
  end if;
  -- Luật: chỉ cơ hội đang dừng mới chăm sóc lại.
  if v_opp.care_status = 'active' then
    perform app.raise_error('HMT_CO_HOI_DANG_CHAM_SOC', 'Cơ hội đang được chăm sóc.');
  end if;
  -- Luật C7: khoá dòng phụ huynh để hai người bấm cùng lúc không tạo hai cơ hội đang chăm sóc cho cùng em.
  perform 1 from app.parent where id = v_opp.parent_id for update;
  v_dup := app.opp_active_duplicate_code(p_id);
  if v_dup is not null then
    perform app.raise_error('HMT_TRUNG_CO_HOI_DANG_CHAM_SOC',
      format('Phụ huynh và học sinh này đang có cơ hội %s được chăm sóc. Mở cơ hội đó thay vì chăm sóc lại cơ hội này.', v_dup));
  end if;

  update app.opportunity
     set care_status = 'active', stop_reason_group_code = null, stop_reason_code = null, stop_note = null,
         stopped_at = null, stopped_by = null
   where id = p_id;
  perform app.add_system_note('OPPORTUNITY', p_id, 'Chăm sóc lại (giữ nguyên giai đoạn).');
  return jsonb_build_object('id', p_id, 'code', v_opp.code);
end;
$$;
revoke execute on function app.resume_opportunity_care(uuid) from public, anon;
grant execute on function app.resume_opportunity_care(uuid) to authenticated;

-- ---------------------------------------------------------------------------
-- 8. Chặn thao tác trên cơ hội đang dừng chăm sóc (chặn ở bảng nên mọi hàm đều bị chặn; migration được bỏ qua).
-- Ghi chú, xem, sửa thông tin hồ sơ vẫn được.
-- ---------------------------------------------------------------------------
create or replace function app.tg_opportunity_dung_cham_soc()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  -- Luật: cơ hội đang dừng không đổi giai đoạn, nhóm con, cơ sở, người phụ trách, người hỗ trợ.
  if old.care_status = 'lost' and new.care_status = 'lost' and not app.is_migration()
     and (new.stage_code is distinct from old.stage_code or new.substage_code is distinct from old.substage_code
          or new.branch_id is distinct from old.branch_id or new.owner_id is distinct from old.owner_id
          or new.supporter_id is distinct from old.supporter_id) then
    perform app.raise_error('HMT_CO_HOI_DUNG_CHAM_SOC', 'Cơ hội đang dừng chăm sóc: bấm «Chăm sóc lại» trước.');
  end if;
  return new;
end;
$$;
create trigger opportunity_dung_cham_soc before update on app.opportunity
  for each row execute function app.tg_opportunity_dung_cham_soc();

-- Luật: không tạo lịch hẹn, phiếu test, báo giá, đơn mới cho cơ hội đang dừng; không mở lại lịch hẹn hay phiếu test đã huỷ của nó.
create or replace function app.tg_chan_co_hoi_dung_cham_soc()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if new.opportunity_id is null or app.is_migration() then
    return new;
  end if;
  if TG_OP = 'UPDATE' then
    -- Chỉ chặn mở lại (đã huỷ → chưa huỷ); việc khác trên bản ghi cũ đi theo luật riêng của nó.
    -- IF lồng: mỗi bảng chỉ đọc cột trạng thái của chính nó.
    if TG_TABLE_NAME = 'appointment' then
      if not (old.status = 'HUY' and new.status <> 'HUY') then
        return new;
      end if;
    elsif TG_TABLE_NAME = 'student_test' then
      if not (old.status_code = 'CANCELLED' and new.status_code <> 'CANCELLED') then
        return new;
      end if;
    end if;
  end if;
  if exists (select from app.opportunity where id = new.opportunity_id and care_status = 'lost') then
    perform app.raise_error('HMT_CO_HOI_DUNG_CHAM_SOC', 'Cơ hội đang dừng chăm sóc: bấm «Chăm sóc lại» trước.');
  end if;
  return new;
end;
$$;
create trigger appointment_chan_co_hoi_dung_cham_soc before insert or update of status on app.appointment
  for each row execute function app.tg_chan_co_hoi_dung_cham_soc();
create trigger student_test_chan_co_hoi_dung_cham_soc before insert or update of status_code on app.student_test
  for each row execute function app.tg_chan_co_hoi_dung_cham_soc();
create trigger quotation_chan_co_hoi_dung_cham_soc before insert on app.quotation
  for each row execute function app.tg_chan_co_hoi_dung_cham_soc();
create trigger sales_order_chan_co_hoi_dung_cham_soc before insert on app.sales_order
  for each row execute function app.tg_chan_co_hoi_dung_cham_soc();

select set_config('hmt.migration', '', false);
