-- A-30-25 (anh Trường chốt 30/11): cấu trúc nguồn là Source > Channel > Medium > Campaign; Source chỉ còn Marketing, Telemarketing, Event.
-- Trên màn: tầng SOURCE_TYPE gọi là "Source", tầng SOURCE gọi là "Channel", tầng SOURCE_CHANNEL gọi là "Medium" (tên cột và mã trong DB giữ nguyên).
-- Làm gì:
--  (1) Chuyển mục "Ban Giám Đốc" của tầng SOURCE về dưới loại MARKETING (đổi cha, giữ mã, tên, thứ tự); không có tầng dưới.
--  (2) Lead và cơ hội cũ mang loại BAN_GIAM_DOC: đổi source_type_code sang MARKETING; source_code, channel_code giữ nguyên.
--  (3) Ngừng (không xoá) loại BAN_GIAM_DOC.
--  (4) Thay app.import_one_opportunity (bản mig 155): chữ "BGĐ" ở cột nguon_goc không còn suy ra loại Ban Giám Đốc.
-- Chạy lại được (idempotent). Không thêm bảng, cột, chỉ mục, quyền.

select set_config('hmt.migration', 'on', false);

do $$
declare
  v_marketing uuid;
  v_lead integer;
  v_opp integer;
begin
  select id into v_marketing from app.catalog_item where catalog_code = 'SOURCE_TYPE' and code = 'MARKETING';
  if v_marketing is null then
    raise exception 'A-30-25: không có loại nguồn MARKETING';
  end if;

  select count(*) into v_lead from app.lead where source_type_code = 'BAN_GIAM_DOC';
  select count(*) into v_opp from app.opportunity where source_type_code = 'BAN_GIAM_DOC';
  raise notice 'A-30-25: lead đổi loại sang MARKETING: %, cơ hội đổi loại: %', v_lead, v_opp;

  update app.catalog_item set parent_id = v_marketing where catalog_code = 'SOURCE' and code = 'BAN_GIAM_DOC';

  update app.lead set source_type_code = 'MARKETING' where source_type_code = 'BAN_GIAM_DOC' and source_code = 'BAN_GIAM_DOC';
  update app.opportunity set source_type_code = 'MARKETING' where source_type_code = 'BAN_GIAM_DOC' and source_code = 'BAN_GIAM_DOC';

  if exists (select from app.lead where source_type_code = 'BAN_GIAM_DOC')
     or exists (select from app.opportunity where source_type_code = 'BAN_GIAM_DOC') then
    raise exception 'A-30-25: còn lead hoặc cơ hội mang loại Ban Giám Đốc mà nguồn khác Ban Giám Đốc: dừng migration, cần xem tay.';
  end if;

  update app.catalog_item set is_active = false where catalog_code = 'SOURCE_TYPE' and code = 'BAN_GIAM_DOC';
end;
$$;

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
  v_lead_id uuid;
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
  select id into v_owner from app.user_account where legacy_ref = v_owner_name and student_code is null order by created_at, id limit 1;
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
  if v_type_name is null then
    v_type_name := 'Marketing';
    v_type_raw_missing := true;
    v_type_defaulted := true;
    v_warnings := v_warnings || to_jsonb('Loại nguồn suy mặc định.'::text);
  end if;
  v_type_code := app.import_match_catalog('SOURCE_TYPE', v_type_name);
  if v_type_code is null then
    -- (30/11, A-30-25) Không còn loại Ban Giám Đốc: chữ không khớp (kể cả "BGĐ") thành Marketing, KÈM CẢNH BÁO; chữ gốc ghi vào ghi chú của cơ hội.
    -- Ban Giám Đốc là nguồn (Channel) dưới Marketing. Luật HMT_NGUON_SAI về nguồn thuộc loại giữ nguyên.
    v_type_code := 'MARKETING';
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

  -- Lead gốc: về C4D "Tạo cơ hội thành công" (R-CRM-09), mang nguồn, người phụ trách như cơ hội.
  insert into app.lead (code, parent_name, parent_phone, parent_phone_2, address, need, parent_id, branch_id, owner_id,
                        source_type_code, source_code, channel_code, stage_code, substage_code, legacy_ref, legacy_created_at)
  values (app.issue_crm_code('LD'), v_parent_name, v_phone, v_phone_2, app.import_text(p_row ->> 'dia_chi'), app.import_text(p_row ->> 'nhu_cau'),
          v_parent_id, v_branch, v_owner, v_type_code, v_source_code, v_channel_code, 'C4', 'C4D', v_legacy, v_created)
  returning id into v_lead_id;

  v_code := app.issue_crm_code('CO');
  -- Tạo ở L1 rồi nâng thẳng lên giai đoạn trong file SAU khi có danh sách em: trigger R-CRM-03 (từ L5 cần em có tên, năm sinh) kiểm danh sách em
  -- (cơ hội có dấu thiếu thông tin em được miễn). Nâng một lần (L1 đến giai đoạn bất kỳ là đi tới, không vi phạm R-CRM-02).
  insert into app.opportunity (code, lead_id, parent_id, branch_id, owner_id, need,
                               source_type_code, source_code, channel_code, legacy_ref, legacy_created_at, student_info_missing)
  values (v_code, v_lead_id, v_parent_id, v_branch, v_owner, app.import_text(p_row ->> 'nhu_cau'),
          v_type_code, v_source_code, v_channel_code, v_legacy, v_created, v_missing)
  returning id into v_opp_id;

  -- Danh sách em (vị trí 1 đến 5) của lead gốc và của cơ hội: hồ sơ học sinh chưa có, em chỉ là chữ (nối hồ sơ học sinh ở lượt nạp Học sinh sau).
  for v_i in 1 .. cardinality(v_names) loop
    insert into app.prospect_student (lead_id, branch_id, position, full_name, birth_year, school)
    values (v_lead_id, v_branch, v_i, v_names[v_i],
            case when v_i <= cardinality(v_years) and v_years[v_i] <> '' then v_years[v_i]::integer end, v_school);
    insert into app.prospect_student (opportunity_id, branch_id, position, full_name, birth_year, school)
    values (v_opp_id, v_branch, v_i, v_names[v_i],
            case when v_i <= cardinality(v_years) and v_years[v_i] <> '' then v_years[v_i]::integer end, v_school);
  end loop;

  update app.opportunity
     set stage_code = v_stage, substage_code = v_substage, skip_reason_code = v_skip,
         skip_note = case when v_skip is not null then 'Nạp dữ liệu cũ' end
   where id = v_opp_id;

  -- Ghi chú gắn cơ hội: ghi chú gốc, tình trạng cũ, khối lớp, người phụ trách gốc (mỗi phần một dòng; chỉ lưu trong ghi chú của cơ hội).
  v_note := concat_ws(E'\n',
    app.import_text(p_row ->> 'ghi_chu'),
    case when app.import_text(p_row ->> 'tinh_trang_cu') is not null then 'Tình trạng cũ: ' || app.import_text(p_row ->> 'tinh_trang_cu') end,
    case when app.import_text(p_row ->> 'khoi') is not null then 'Khối: ' || app.import_text(p_row ->> 'khoi') end,
    case when app.import_text(p_row ->> 'nguoi_phu_trach_goc') is not null then 'Người phụ trách gốc: ' || app.import_text(p_row ->> 'nguoi_phu_trach_goc') end,
    case when v_type_defaulted and not v_type_raw_missing then 'Nguồn gốc (chữ gốc): ' || v_type_name end);
  if v_note is not null and btrim(v_note) <> '' then
    insert into app.note (entity_type, entity_id, body) values ('OPPORTUNITY', v_opp_id, v_note);
  end if;

  return jsonb_build_object('status', 'HOP_LE', 'code', v_code, 'initial', v_initial, 'message', null, 'warnings', v_warnings,
                            'stage', v_stage, 'student_missing', v_missing, 'attached_parent', v_attached, 'source_type_defaulted', v_type_defaulted);
end;
$$;

revoke execute on function app.import_one_opportunity(jsonb) from public, anon, authenticated;

select set_config('hmt.migration', '', false);
