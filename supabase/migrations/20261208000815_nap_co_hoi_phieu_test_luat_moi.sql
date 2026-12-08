-- Code C (08/12/2026, KHO 3.5, migration 815): nạp Cơ hội và Phiếu test theo luật hiện hành (anh chốt 08/12 16:40, 16:43; rà 3.1).
-- Cơ hội: không tạo lead gốc (tạo trực tiếp, mig 672); nhóm con L5, L6, L8 hệ thống tự đặt (chữ cũ vào ghi chú); suy loại nguồn từ mục cha
-- của nguồn; người phụ trách tra cả tên đăng nhập hiện tại.
-- Phiếu test: «Hoàn thành (dữ liệu cũ)» tính là hoàn thành; ghép giáo viên chấm; hình thức, cấp đề trống là mục «Không rõ (dữ liệu cũ)» (Ngừng);
-- môn trống là Toán (như cũ).
select set_config('hmt.migration', 'on', false);

-- Mục «Không rõ (dữ liệu cũ)» của hình thức test và cấp đề: Ngừng ngay (không chọn được ở màn), chỉ phiếu nạp mang (anh chốt 08/12, câu 7).
insert into app.catalog_item (catalog_code, code, name, sort_order, is_active, is_locked)
values ('TEST_MODE', 'KHONG_RO', 'Không rõ (dữ liệu cũ)', 99, false, true), -- allow-number: thứ tự cuối danh mục
       ('TEST_LEVEL', 'KHONG_RO', 'Không rõ (dữ liệu cũ)', 99, false, true) -- allow-number: thứ tự cuối danh mục
on conflict (catalog_code, code) do nothing;

-- Đếm phiếu của cơ hội. Luật R-V2-31 (3.1): phiếu «Hoàn thành (dữ liệu cũ)» tính là Hoàn thành (R-CRM-12, R-CRM-14 khi sang L7, L8).
create or replace function app.opportunity_test_state(p_opportunity_id uuid)
returns table (in_progress integer, completed integer, cancelled integer, in_progress_codes text[])
language sql
stable
security definer
set search_path = ''
as $$
  select count(*) filter (where t.status_code in ('DRAFT', 'TESTING', 'TEACHER_REVIEW'))::integer,
         count(*) filter (where t.status_code in ('COMPLETED', 'COMPLETED_LEGACY'))::integer,
         count(*) filter (where t.status_code = 'CANCELLED')::integer,
         coalesce(array_agg(t.code order by t.code) filter (where t.status_code in ('DRAFT', 'TESTING', 'TEACHER_REVIEW')),
                  array[]::text[])
    from app.student_test t
   where t.opportunity_id = p_opportunity_id;
$$;

-- Loại nguồn suy từ mục cha của nguồn (tầng SOURCE thuộc một SOURCE_TYPE). Nội bộ, hàm nạp gọi.
-- Kết quả: mã loại nguồn; trống nếu không có nguồn khớp tên hoặc tên khớp ở nhiều loại (không đoán).
create or replace function app.import_source_type_of(p_source_name text)
returns text
language sql
stable
security definer
set search_path = ''
as $$
  select case when count(distinct t.code) = 1 then min(t.code) end
    from app.catalog_item s join app.catalog_item t on t.id = s.parent_id and t.catalog_code = 'SOURCE_TYPE'
   where s.catalog_code = 'SOURCE' and s.is_active
     and (app.fold_text(s.name) = app.fold_text(p_source_name) or s.code = upper(btrim(p_source_name))
          or app.fold_text(coalesce(s.legacy_ref, '')) = app.fold_text(p_source_name));
$$;

-- Nhóm con do hệ thống của cơ hội nạp. Nội bộ: import_one_opportunity, import_one_student_test gọi.
-- Luật R-CRM-15: L5 theo phiếu kiểm tra (opportunity_l5_substage). R-CRM-13: L6A khi có phiếu chờ chấm mà chưa phiếu nào hoàn thành, còn lại L6B
-- (cơ hội cũ ở L6 không có phiếu nạp: coi như đã có kết quả). R-CRM-17 (05/12): L8 theo tiến độ đơn (opp_l8_substage). Giai đoạn khác: không đổi.
create or replace function app.import_opp_refresh_substage(p_opportunity_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_stage text;
  v_state record;
  v_sub text;
begin
  select stage_code into v_stage from app.opportunity where id = p_opportunity_id;
  if v_stage = 'L5' then
    v_sub := app.opportunity_l5_substage(p_opportunity_id);
  elsif v_stage = 'L6' then
    select * into v_state from app.opportunity_test_state(p_opportunity_id);
    v_sub := case when v_state.completed = 0 and exists (select from app.student_test where opportunity_id = p_opportunity_id
                                                           and status_code = 'TEACHER_REVIEW') then 'L6A' else 'L6B' end;
  elsif v_stage = 'L8' then
    v_sub := app.opp_l8_substage(p_opportunity_id);
  else
    return;
  end if;
  update app.opportunity set substage_code = v_sub where id = p_opportunity_id and substage_code is distinct from v_sub;
end;
$$;

-- Giáo viên chấm của phiếu nạp (cột gv_cham): mã nhân viên cũ (legacy_staff_code, mig 812), không thấy thì tên đăng nhập cũ hoặc hiện tại.
-- Nội bộ. Kết quả: id tài khoản nhân viên, trống nếu không thấy.
create or replace function app.import_find_staff(p_text text)
returns uuid
language sql
stable
security definer
set search_path = ''
as $$
  select id from app.user_account
   where (legacy_staff_code = btrim(p_text) or legacy_ref = btrim(p_text) or lower(username) = lower(btrim(p_text)))
     and student_code is null and parent_code is null
   order by (legacy_staff_code = btrim(p_text)) desc, created_at, id
   limit 1;
$$;

-- Cơ hội nạp (thay bản 155, đã vá tại chỗ ở mig 616, 759).
create or replace function app.import_one_opportunity(p_row jsonb)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_legacy text;
  v_parent_name text;
  v_initial text;
  v_phone text;
  v_phone_2 text;
  v_branch uuid;
  v_created date;
  v_owner uuid;
  v_owner_name text;
  v_type_name text;
  v_source_name text;
  v_channel_name text;
  v_type_code text;
  v_type_defaulted boolean := false;
  v_type_raw_missing boolean := false;
  v_source_code text;
  v_channel_code text;
  v_stage text;
  v_substage text;
  v_stage_order integer;
  v_l5_order integer;
  v_names text[];
  v_years text[];
  v_year integer;
  v_school text;
  v_skip text;
  v_existing text;
  v_parent_id uuid;
  v_parent_code text;
  v_warnings jsonb := '[]'::jsonb;
  v_old_substage text;
  v_opp_id uuid;
  v_code text;
  v_note text;
  v_i integer;
  v_missing boolean;
  v_attached boolean := false;
begin
  if jsonb_typeof(p_row) <> 'object' then
    perform app.raise_error('HMT_DONG_SAI', 'Dòng không đúng định dạng.');
  end if;
  v_parent_name := app.import_text(p_row ->> 'ho_ten_ph');
  v_initial := app.import_initial(v_parent_name);
  v_legacy := app.import_text(p_row ->> 'ma_cu');
  if v_legacy is null then
    perform app.raise_error('HMT_THIEU_MA_CU', 'Thiếu mã cũ.');
  end if;

  -- Luật R-V2-30: trùng mã cũ thì bỏ qua, không ghi đè.
  select code into v_existing from app.opportunity where legacy_ref = v_legacy order by created_at, id limit 1;
  if v_existing is not null then
    return jsonb_build_object('status', 'TRUNG', 'code', v_existing, 'initial', v_initial, 'message', 'Trùng mã cũ, đã có cơ hội');
  end if;

  if v_parent_name is null then
    perform app.raise_error('HMT_THIEU_HO_TEN', 'Thiếu họ tên phụ huynh.');
  end if;
  v_phone := app.import_phone(p_row ->> 'sdt_ph', true);
  v_phone_2 := app.import_phone(p_row ->> 'sdt_2', false);
  if v_phone_2 = v_phone then
    v_phone_2 := null;
  end if;
  v_branch := app.import_branch(p_row ->> 'co_so');
  -- Luật R-HT-02: dữ liệu nghiệp vụ không ghi cơ sở văn phòng.
  if not exists (select from app.branch where id = v_branch and not is_office) then
    perform app.raise_error('HMT_CO_SO_VAN_PHONG', 'Cơ sở văn phòng (Hội sở) không có cơ hội.');
  end if;
  -- Luật: ngày tạo cũ đúng dạng yyyy-mm-dd, không ở tương lai.
  if app.import_text(p_row ->> 'ngay_tao') is null or app.import_text(p_row ->> 'ngay_tao') !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}$' then
    perform app.raise_error('HMT_NGAY_SAI', 'Ngày tạo cần đúng dạng yyyy-mm-dd.');
  end if;
  begin
    v_created := (app.import_text(p_row ->> 'ngay_tao'))::date;
  exception when others then
    perform app.raise_error('HMT_NGAY_SAI', 'Ngày tạo không phải ngày có thật.');
  end;
  if v_created > current_date then
    perform app.raise_error('HMT_NGAY_SAI', 'Ngày tạo không được ở tương lai.');
  end if;

  -- Luật: người phụ trách là tên đăng nhập (legacy_ref của tài khoản), cùng cơ sở. Tài khoản đã khoá (người nghỉ) vẫn nhận cơ hội cũ, kèm cảnh báo.
  v_owner_name := app.import_text(p_row ->> 'nguoi_phu_trach');
  if v_owner_name is null then
    perform app.raise_error('HMT_NGUOI_PHU_TRACH_SAI', 'Thiếu người phụ trách.');
  end if;
  -- Mig 815 (3.1): tra theo tên đăng nhập cũ (legacy_ref) hoặc tên đăng nhập hiện tại (username), chỉ tài khoản nhân viên.
  select id into v_owner from app.user_account
   where (legacy_ref = v_owner_name or lower(username) = lower(v_owner_name)) and student_code is null and parent_code is null
   order by (legacy_ref = v_owner_name) desc, created_at, id limit 1;
  if v_owner is null then
    perform app.raise_error('HMT_NGUOI_PHU_TRACH_SAI', 'Người phụ trách chưa có tài khoản (nạp Người dùng trước).');
  end if;
  if not exists (select from app.user_account where id = v_owner and branch_id = v_branch) then
    perform app.raise_error('HMT_NGUOI_PHU_TRACH_SAI', 'Người phụ trách không thuộc cơ sở của dòng này.');
  end if;
  if exists (select from app.user_account where id = v_owner and is_locked) then
    v_warnings := v_warnings || to_jsonb('Người phụ trách đã nghỉ hoặc bị khoá.'::text);
  end if;

  -- Luật: nguồn ba tầng khớp theo tên với danh mục; nguồn thuộc loại, kênh thuộc nguồn; nguồn có kênh thì phải có kênh (như lead).
  v_type_name := app.import_text(p_row ->> 'nguon_goc');
  v_source_name := app.import_text(p_row ->> 'nguon');
  v_channel_name := app.import_text(p_row ->> 'medium');
  if v_source_name is null then
    perform app.raise_error('HMT_THIEU_NGUON', 'Thiếu nguồn.');
  end if;
  -- Mig 815 (3.1): nguon_goc trống thì suy loại nguồn từ mục cha của nguồn (Telemarketing, Event không còn bị ép Marketing).
  if v_type_name is null then
    v_type_raw_missing := true;
    v_type_defaulted := true;
    v_warnings := v_warnings || to_jsonb('Loại nguồn suy mặc định.'::text);
    v_type_code := app.import_source_type_of(v_source_name);
    if v_type_code is null then
      perform app.raise_error('HMT_NGUON_SAI', 'Nguồn không có trong danh mục, hoặc trùng tên ở nhiều loại nguồn (điền cột nguon_goc).');
    end if;
  else
    v_type_code := app.import_match_catalog('SOURCE_TYPE', v_type_name);
  end if;
  if v_type_code is null then
    -- Quyết định Chat 15/11 (cột nguon_goc của script là chữ tự do, không phải tên loại nguồn): "BGĐ" thành Ban Giám Đốc; mọi giá trị khác
    -- không khớp thành Marketing, KÈM CẢNH BÁO (không phải lỗi); chữ gốc ghi vào ghi chú của cơ hội. Luật HMT_NGUON_SAI về nguồn thuộc loại giữ nguyên.
    -- Mig 815: chữ tự do không khớp loại nguồn thì suy từ mục cha của nguồn; không suy được thì Marketing như 30/11 (A-30-25).
    v_type_code := coalesce(app.import_source_type_of(v_source_name), 'MARKETING');
    v_type_defaulted := true;
    v_warnings := v_warnings || to_jsonb('Loại nguồn suy mặc định.'::text);
  end if;
  v_source_code := app.import_match_catalog('SOURCE', v_source_name, (select id from app.catalog_item where catalog_code = 'SOURCE_TYPE' and code = v_type_code));
  if v_source_code is null then
    perform app.raise_error('HMT_NGUON_SAI', 'Nguồn không có trong danh mục hoặc không thuộc loại nguồn.');
  end if;
  if v_channel_name is not null then
    v_channel_code := app.import_match_catalog('SOURCE_CHANNEL', v_channel_name, (select id from app.catalog_item where catalog_code = 'SOURCE' and code = v_source_code));
    if v_channel_code is null then
      perform app.raise_error('HMT_NGUON_SAI', 'Kênh không có trong danh mục hoặc không thuộc nguồn.');
    end if;
  elsif exists (select from app.catalog_item c join app.catalog_item s on s.id = c.parent_id
                 where c.catalog_code = 'SOURCE_CHANNEL' and c.is_active and s.catalog_code = 'SOURCE' and s.code = v_source_code) then
    perform app.raise_error('HMT_THIEU_NGUON', 'Nguồn này bắt buộc có kênh (cột medium).');
  end if;

  -- Luật: giai đoạn L1 đến L8, nhóm con thuộc đúng giai đoạn. Nạp thẳng giai đoạn, không đi qua luật chuyển giai đoạn.
  v_stage := upper(app.import_text(p_row ->> 'giai_doan'));
  if v_stage is null or not exists (select from app.catalog_item where catalog_code = 'OPP_STAGE' and code = v_stage and is_active) then
    perform app.raise_error('HMT_GIAI_DOAN_SAI', 'Giai đoạn cơ hội không có trong danh mục.');
  end if;
  v_substage := upper(app.import_text(p_row ->> 'nhom_con'));
  -- Mig 815 (anh chốt 08/12, câu 5): nhóm con L5, L6, L8 do hệ thống tự đặt; chữ cũ của file đưa vào ghi chú.
  if v_stage in ('L5', 'L6', 'L8') then
    v_old_substage := app.import_text(p_row ->> 'nhom_con');
    v_substage := null;
  end if;
  if v_substage is not null and not exists (
       select from app.catalog_item c join app.catalog_item s on s.id = c.parent_id
        where c.catalog_code = 'OPP_SUBSTAGE' and c.code = v_substage and c.is_active
          and s.catalog_code = 'OPP_STAGE' and s.code = v_stage) then
    perform app.raise_error('HMT_NHOM_CON_SAI', 'Nhóm con không có trong danh mục hoặc không thuộc giai đoạn.');
  end if;
  select sort_order into v_stage_order from app.catalog_item where catalog_code = 'OPP_STAGE' and code = v_stage;
  select sort_order into v_l5_order from app.catalog_item where catalog_code = 'OPP_STAGE' and code = 'L5';

  -- Danh sách em: tối đa 5; tên trống vẫn nạp (cơ hội chưa có em). Năm sinh từng em tuỳ chọn.
  v_names := array(select btrim(x) from unnest(string_to_array(coalesce(p_row ->> 'danh_sach_em', ''), ';')) x where btrim(x) <> '');
  v_years := array(select btrim(x) from unnest(string_to_array(coalesce(p_row ->> 'nam_sinh', ''), ';')) x);
  if cardinality(v_names) > 5 then -- allow-number: tối đa 5 em mỗi cơ hội (R-CRM-26, Đ75)
    perform app.raise_error('HMT_QUA_NHIEU_EM', 'Một cơ hội có tối đa 5 em.');
  end if;
  for v_i in 1 .. cardinality(v_years) loop
    if v_years[v_i] <> '' and (v_years[v_i] !~ '^[0-9]{4}$' or v_years[v_i]::integer < 1900 or v_years[v_i]::integer > extract(year from current_date)::integer) then -- allow-number: năm sinh tối thiểu
      perform app.raise_error('HMT_NAM_SINH_SAI', 'Năm sinh em không hợp lệ (bốn chữ số).');
    end if;
  end loop;
  v_year := case when cardinality(v_years) >= 1 and v_years[1] <> '' then v_years[1]::integer end;
  -- Luật R-CRM-03 có NGOẠI LỆ CHỈ CHO LƯỢT NẠP (anh chốt 05/11): từ L5 trở lên thiếu tên và/hoặc năm sinh em vẫn nạp, đánh dấu
  -- student_info_missing + cảnh báo; năm sinh KHÔNG suy từ khối. Phải bổ sung trước khi sang bước tiếp theo hoặc ghi danh.
  v_missing := v_stage_order >= v_l5_order and (cardinality(v_names) = 0 or v_year is null);
  if v_missing then
    v_warnings := v_warnings || to_jsonb('Thiếu thông tin em (dữ liệu cũ), cần bổ sung tên và năm sinh em trước bước tiếp theo.'::text);
  end if;
  v_school := app.import_text(p_row ->> 'truong');
  -- Cơ hội L7, L8 chưa có phiếu kiểm tra: lý do bỏ qua test là "Nạp dữ liệu cũ".
  v_skip := case when v_stage in ('L7', 'L8') then 'NAP_CU' end;

  -- Luật (anh chốt 05/11): phụ huynh khớp theo SĐT chính hoặc thứ hai; có sẵn thì GẮN vào đó kèm cảnh báo, chưa có thì tạo mới (có mã cũ).
  select coalesce(p.merged_into_id, p.id), p.code into v_parent_id, v_parent_code
    from app.parent p
   where p.phone in (v_phone, coalesce(v_phone_2, v_phone)) or p.phone_2 in (v_phone, coalesce(v_phone_2, v_phone))
   order by (p.record_status = 'DANG_DUNG') desc, p.created_at, p.id limit 1;
  if v_parent_id is not null then
    v_attached := true;
    v_warnings := v_warnings || to_jsonb('Gắn vào phụ huynh có sẵn (mã ' || v_parent_code || ').');
  else
    v_parent_code := app.issue_person_code('PH');
    insert into app.parent (code, full_name, phone, phone_2, address, branch_id, opportunity_import)
    values (v_parent_code, v_parent_name, v_phone, v_phone_2, app.import_text(p_row ->> 'dia_chi'), v_branch, true)
    returning id into v_parent_id;
  end if;

  -- Mig 815 (anh chốt 08/12 16:40, câu 6): KHÔNG tạo lead gốc; cơ hội nạp như «tạo trực tiếp» (lead_id trống, mig 672), có mã cũ legacy_ref.
  v_code := app.issue_crm_code('CO');
  -- Tạo ở L1 rồi nâng thẳng lên giai đoạn trong file SAU khi có danh sách em: trigger R-CRM-03 (từ L5 cần em có tên, năm sinh) kiểm danh sách em
  -- (cơ hội có dấu thiếu thông tin em được miễn). Nâng một lần (L1 đến giai đoạn bất kỳ là đi tới, không vi phạm R-CRM-02).
  insert into app.opportunity (code, parent_id, branch_id, owner_id, need,
                               source_type_code, source_code, channel_code, legacy_ref, legacy_created_at, student_info_missing)
  values (v_code, v_parent_id, v_branch, v_owner, app.import_text(p_row ->> 'nhu_cau'),
          v_type_code, v_source_code, v_channel_code, v_legacy, v_created, v_missing)
  returning id into v_opp_id;

  -- Danh sách em (vị trí 1 đến 5) của cơ hội: hồ sơ học sinh chưa có, em chỉ là chữ (nối hồ sơ học sinh ở lượt nạp Học sinh sau).
  for v_i in 1 .. cardinality(v_names) loop
    insert into app.prospect_student (opportunity_id, branch_id, position, full_name, birth_year, school)
    values (v_opp_id, v_branch, v_i, v_names[v_i],
            case when v_i <= cardinality(v_years) and v_years[v_i] <> '' then v_years[v_i]::integer end, v_school);
  end loop;

  update app.opportunity
     set stage_code = v_stage, substage_code = v_substage, skip_reason_code = v_skip,
         skip_note = case when v_skip is not null then 'Nạp dữ liệu cũ' end
   where id = v_opp_id;
  -- Nhóm con do hệ thống: L5 theo phiếu kiểm tra, L6 theo kết quả phiếu, L8 theo tiến độ đơn (mig 789). Nạp Phiếu test sau thì tính lại.
  perform app.import_opp_refresh_substage(v_opp_id);

  -- Ghi chú gắn cơ hội: ghi chú gốc, tình trạng cũ, khối lớp, người phụ trách gốc (mỗi phần một dòng; chỉ lưu trong ghi chú của cơ hội).
  v_note := concat_ws(E'\n',
    app.import_text(p_row ->> 'ghi_chu'),
    case when app.import_text(p_row ->> 'tinh_trang_cu') is not null then 'Tình trạng cũ: ' || app.import_text(p_row ->> 'tinh_trang_cu') end,
    case when app.import_text(p_row ->> 'khoi') is not null then 'Khối: ' || app.import_text(p_row ->> 'khoi') end,
    case when app.import_text(p_row ->> 'nguoi_phu_trach_goc') is not null then 'Người phụ trách gốc: ' || app.import_text(p_row ->> 'nguoi_phu_trach_goc') end,
    case when v_type_defaulted and not v_type_raw_missing then 'Nguồn gốc (chữ gốc): ' || v_type_name end,
    case when v_old_substage is not null then 'Nhóm con cũ: ' || v_old_substage end,
    -- Không ghi mã cũ vào ghi chú: mã cũ của cơ hội là SĐT phụ huynh (luật nạp: không lộ họ tên, SĐT, mã cũ); mã cũ giữ ở legacy_ref.
    'Nạp dữ liệu cũ.');
  if v_note is not null and btrim(v_note) <> '' then
    insert into app.note (entity_type, entity_id, body) values ('OPPORTUNITY', v_opp_id, v_note);
  end if;

  return jsonb_build_object('status', 'HOP_LE', 'code', v_code, 'initial', v_initial, 'message', null, 'warnings', v_warnings,
                            'stage', v_stage, 'student_missing', v_missing, 'attached_parent', v_attached, 'source_type_defaulted', v_type_defaulted);
end;
$$;

-- Phiếu test nạp (thay bản 151). Thêm: hinh_thuc_test, cap_de, gv_cham (không bắt buộc); tính lại nhóm con cơ hội.
create or replace function app.import_one_student_test(p_row jsonb)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_legacy text := app.import_txt(p_row, 'ma_cu');
  v_existing text;
  v_phone text;
  v_phone2 text;
  v_opp app.opportunity;
  v_student uuid;
  v_prospect uuid;
  v_name text := app.import_txt(p_row, 'ho_ten_hs');
  v_date date := app.import_date(p_row, 'ngay_test');
  v_time text := app.import_txt(p_row, 'gio_test');
  v_subject text;
  v_grade text;
  v_score numeric;
  v_state text := app.fold_text(coalesce(app.import_txt(p_row, 'trang_thai_phieu'), ''));
  v_status text;
  v_cancel text;
  v_warnings jsonb := '[]'::jsonb;
  v_code text;
  v_mode text := 'KHONG_RO';
  v_level text := 'KHONG_RO';
  v_grader uuid;
  v_id uuid;
begin
  if v_legacy is null then
    perform app.raise_error('HMT_NAP_THIEU_COT', 'Thiếu giá trị cột ma_cu.');
  end if;
  -- Luật R-V2-30: trùng mã cũ thì bỏ qua, không ghi đè.
  select code into v_existing from app.student_test where legacy_ref = v_legacy limit 1;
  if v_existing is not null then
    return jsonb_build_object('status', 'TRUNG', 'code', v_existing, 'message', null, 'warnings', '[]'::jsonb);
  end if;
  if v_name is null then
    perform app.raise_error('HMT_NAP_THIEU_COT', 'Thiếu giá trị cột ho_ten_hs.');
  end if;
  if v_time is not null and v_time !~ '^[0-9]{1,2}:[0-9]{2}$' then
    perform app.raise_error('HMT_NAP_GIO_SAI', 'Cột gio_test phải có dạng hh:mm, ví dụ 17:30.');
  end if;
  -- Cơ hội: mã cũ của cơ hội là số điện thoại phụ huynh (số chính, không thấy thì số thứ hai).
  v_phone := app.import_phone(p_row ->> 'sdt_ph', true);
  v_phone2 := app.import_phone(p_row ->> 'sdt_2', false);
  select * into v_opp from app.opportunity where legacy_ref = v_phone order by created_at, id limit 1;
  if v_opp.id is null and v_phone2 is not null then
    select * into v_opp from app.opportunity where legacy_ref = v_phone2 order by created_at, id limit 1;
  end if;
  if v_opp.id is null then
    perform app.raise_error('HMT_NAP_CO_HOI_CHUA_CO', 'Không tìm thấy cơ hội theo số điện thoại. Nạp tab Cơ hội trước.');
  end if;
  -- Học sinh: cùng phụ huynh của cơ hội và cùng tên chuẩn hoá.
  -- Phiếu gắn vào em trong danh sách em của cơ hội (cột prospect_student_id bắt buộc), tên chuẩn hoá khớp ho_ten_hs.
  select v.id, v.student_id into v_prospect, v_student from app.prospect_student_v v
   where v.opportunity_id = v_opp.id and app.normalize_person_name(v.full_name) = app.normalize_person_name(v_name)
   order by v.position limit 1;
  if v_prospect is null then
    perform app.raise_error('HMT_NAP_EM_CHUA_CO', 'Tên học sinh của phiếu không có trong danh sách em của cơ hội.');
  end if;
  if v_student is null then
    select id into v_student from app.student
     where parent_id = v_opp.parent_id and app.normalize_person_name(full_name) = app.normalize_person_name(v_name)
     order by created_at, id limit 1;
  end if;
  if v_student is null then
    perform app.raise_error('HMT_NAP_HOC_SINH_CHUA_CO', 'Không tìm thấy học sinh của phiếu trong hồ sơ phụ huynh. Nạp tab Học sinh trước.');
  end if;
  v_subject := app.import_match_catalog('SUBJECT', coalesce(app.import_txt(p_row, 'mon'), 'Toán'));
  if v_subject is null then
    perform app.raise_error('HMT_NAP_MON_SAI', 'Cột mon không có trong danh mục môn.');
  end if;
  if app.import_txt(p_row, 'khoi') !~ '^[0-9]{1,2}$' then
    perform app.raise_error('HMT_NAP_KHOI_SAI', 'Cột khoi phải là số khối, ví dụ 6.');
  end if;
  v_grade := 'K' || lpad(app.import_txt(p_row, 'khoi'), 2, '0'); -- allow-number: độ rộng 2 chữ số của mã khối
  if not exists (select from app.catalog_item where catalog_code = 'GRADE' and code = v_grade and is_active) then
    perform app.raise_error('HMT_NAP_KHOI_SAI', 'Khối không có trong danh mục khối.');
  end if;
  v_score := app.import_num(p_row, 'diem', false);
  if v_score is not null and (v_score < 0 or v_score > 10) then -- allow-number: thang điểm 0 đến 10 của R-CRM-10
    perform app.raise_error('HMT_NAP_SO_SAI', 'Cột diem phải từ 0 đến 10.');
  end if;
  -- Trạng thái (R-V2-31).
  if v_state = '' then
    v_status := 'DRAFT';
    v_warnings := v_warnings || to_jsonb('Trạng thái phiếu trống: đặt Nháp.'::text);
  elsif v_state like 'hoan thanh%' then
    v_status := case when v_score is null then 'TEACHER_REVIEW' else 'COMPLETED_LEGACY' end;
  elsif v_state like 'cho gv%' or v_state like 'cho giao vien%' then
    v_status := 'TEACHER_REVIEW';
  elsif v_state like 'huy%' then
    v_status := 'CANCELLED';
    -- Ô trống không được khớp với mục danh mục nào (hàm tra khớp coi chữ rỗng bằng mã cũ rỗng).
    if app.import_txt(p_row, 'ly_do_huy') is not null then
      v_cancel := app.import_match_catalog('TEST_CANCEL_REASON', app.import_txt(p_row, 'ly_do_huy'));
    end if;
    if v_cancel is null then
      perform app.raise_error('HMT_NAP_LY_DO_HUY_SAI', 'Phiếu huỷ cần cột ly_do_huy có trong danh mục lý do huỷ test.');
    end if;
  elsif v_state like 'nhap%' then
    v_status := 'DRAFT';
  else
    perform app.raise_error('HMT_NAP_TINH_TRANG_SAI', 'Cột trang_thai_phieu không đúng (Nháp, Hoàn thành, Chờ GV chấm, Huỷ).');
  end if;
  -- Mig 815 (anh chốt 08/12, câu 7): hình thức, cấp đề theo danh mục; trống là «Không rõ (dữ liệu cũ)».
  if app.import_txt(p_row, 'hinh_thuc_test') is not null then
    v_mode := app.import_match_catalog('TEST_MODE', app.import_txt(p_row, 'hinh_thuc_test'));
    if v_mode is null then
      perform app.raise_error('HMT_NAP_HINH_THUC_SAI', 'Cột hinh_thuc_test không có trong danh mục hình thức test (Offline, Online).');
    end if;
  end if;
  if app.import_txt(p_row, 'cap_de') is not null then
    v_level := app.import_match_catalog('TEST_LEVEL', app.import_txt(p_row, 'cap_de'));
    if v_level is null then
      perform app.raise_error('HMT_NAP_CAP_DE_SAI', 'Cột cap_de không có trong danh mục cấp đề (Cơ bản, Nâng cao).');
    end if;
  end if;
  -- Mig 815 (3.1): ghép giáo viên chấm (cột gv_cham) để phiếu Chờ chấm hiện ở màn chấm của giáo viên; không thấy thì cảnh báo, để trống.
  if app.import_txt(p_row, 'gv_cham') is not null then
    v_grader := app.import_find_staff(app.import_txt(p_row, 'gv_cham'));
    if v_grader is null then
      v_warnings := v_warnings || to_jsonb('Chưa ghép được giáo viên chấm (gv_cham).'::text);
    end if;
  end if;
  v_code := app.issue_crm_code('PKT');
  insert into app.student_test (code, opportunity_id, student_id, branch_id, test_branch_id, created_branch_id, subject_code, grade_code, mode_code,
                                level_code, scheduled_at, owner_id, grader_id, prospect_student_id, status_code, cancel_reason_code, cancelled_at, completed_at, score, result_note, legacy_ref)
  values (v_code, v_opp.id, v_student, v_opp.branch_id, v_opp.branch_id, v_opp.branch_id, v_subject, v_grade, v_mode, v_level,
          (v_date::text || ' ' || coalesce(v_time, '00:00'))::timestamp at time zone 'Asia/Ho_Chi_Minh', v_opp.owner_id, v_grader, v_prospect, v_status, v_cancel,
          case when v_status = 'CANCELLED' then now() end, case when v_status = 'COMPLETED_LEGACY' then now() end, v_score,
          app.import_txt(p_row, 'ghi_chu'), v_legacy)
  returning id into v_id;
  -- Nhóm con L5, L6 của cơ hội tính lại theo phiếu vừa nạp.
  perform app.import_opp_refresh_substage(v_opp.id);
  return jsonb_build_object('status', 'HOP_LE', 'code', v_code, 'message', null, 'warnings', v_warnings);
end;
$$;

revoke execute on function app.import_source_type_of(text), app.import_opp_refresh_substage(uuid), app.import_find_staff(text)
  from public, anon, authenticated;

select set_config('hmt.migration', '', false);
