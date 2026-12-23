-- 11.3 (Q-60, mức CAO, anh duyệt số liệu trước khi chạy bản chính): đưa created_at của lead và cơ hội ĐẾN TỪ FILE NẠP về ngày gốc.
-- Dấu vết chọn bản ghi: legacy_ref khác trống VÀ legacy_created_at khác trống (chỉ hàm nạp app.import_one_opportunity ghi hai cột này; không dựa vào ngày,
-- không đụng bản ghi người dùng tạo tay). Bản ghi tạo tay đã gộp vào bản ghi nạp cùng SĐT: chỉ đổi created_at, không đụng gì khác.
-- Chạy lại không đổi gì: điều kiện imported_at is null; imported_at giữ giờ nạp thật (= created_at cũ). Dòng nạp thiếu legacy_created_at: để nguyên.
-- Không đổi: phiếu test, phụ huynh, học sinh (không có ngày gốc trong DB).
-- Chỉ mục: imported_at không lọc, không sắp xếp ở danh sách nên không thêm; cột created_at đã có chỉ mục (opportunity_*_idx), giữ nguyên.
-- Khung chung (app.tg_fill_standard_columns) ép created_at = now() khi tạo và giữ nguyên khi sửa, nên bản này (1) cho phép đúng một ngoại lệ hẹp:
-- bảng lead, cơ hội, khi giao dịch đặt app.import_created_at (chỉ hàm nạp đặt); (2) tắt trigger của hai bảng trong lúc sửa dữ liệu một lần, rồi bật lại.

alter table app.lead add column imported_at timestamptz;
alter table app.opportunity add column imported_at timestamptz;
comment on column app.lead.imported_at is 'Giờ nạp thật vào hệ thống (chỉ bản ghi nạp từ dữ liệu cũ, Q-60). created_at của bản ghi nạp là ngày gốc.';
comment on column app.opportunity.imported_at is 'Giờ nạp thật vào hệ thống (chỉ bản ghi nạp từ dữ liệu cũ, Q-60). created_at của bản ghi nạp là ngày gốc.';

-- Luật Q-60: ngoại lệ hẹp của trigger khung chung. Mọi bảng khác và mọi lần sửa vẫn như cũ.
create or replace function app.tg_fill_standard_columns()
returns trigger
language plpgsql
set search_path = ''
as $$
declare
  v_import text := nullif(current_setting('app.import_created_at', true), '');
begin
  if TG_OP = 'INSERT' then
    new.created_at := now();
    -- Q-60: hàm nạp đặt ngày gốc cho cơ hội, lead.
    if v_import is not null and TG_TABLE_SCHEMA = 'app' and TG_TABLE_NAME in ('opportunity', 'lead') then
      new.created_at := v_import::timestamptz;
    end if;
    new.created_by := app.current_actor();
  else
    new.created_at := old.created_at;
    new.created_by := old.created_by;
  end if;
  new.updated_at := now();
  new.updated_by := app.current_actor();
  return new;
end;
$$;


-- app.q60_dua_created_at_ve_ngay_goc(): sửa created_at của lead, cơ hội NẠP về ngày gốc. Ai gọi: chỉ migration này (và bài kiểm thử); không cấp cho ai.
-- Đầu ra: số cơ hội, số lead đã đổi. Luật Q-60: sửa dữ liệu một lần cho bản ghi nạp có ngày gốc. Tắt các trigger của hai bảng (đúng việc này: không đụng updated_at,
-- không ghi nhật ký từng dòng), sửa, bật lại; cả bước trong một giao dịch.
create or replace function app.q60_dua_created_at_ve_ngay_goc()
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_opp integer;
  v_lead integer;
  v_audit_opp smallint;
begin
  alter table app.opportunity disable trigger user;
  alter table app.lead disable trigger user;

  update app.opportunity
     set imported_at = created_at,
         created_at = (legacy_created_at::timestamp) at time zone 'Asia/Ho_Chi_Minh'
   where legacy_ref is not null and legacy_created_at is not null and imported_at is null;
  get diagnostics v_opp = row_count;

  update app.lead
     set imported_at = created_at,
         created_at = (legacy_created_at::timestamp) at time zone 'Asia/Ho_Chi_Minh'
   where legacy_ref is not null and legacy_created_at is not null and imported_at is null;
  get diagnostics v_lead = row_count;

  alter table app.opportunity enable trigger user;
  alter table app.lead enable trigger user;

  -- Nhật ký MỘT dòng tổng (không chép dữ liệu cá nhân). record_id là mã trống vì đây là thao tác cả bảng.
  select id into v_audit_opp from app.audited_table where table_name = 'app.opportunity';
  if v_audit_opp is not null and v_opp + v_lead > 0 then
    insert into app.audit_log (table_id, record_id, action, changes)
    values (v_audit_opp, '00000000-0000-0000-0000-000000000000', 'U',
            jsonb_build_object('q60_dua_created_at_ve_ngay_goc', jsonb_build_object('co_hoi', v_opp, 'lead', v_lead)));
  end if;
  return jsonb_build_object('co_hoi', v_opp, 'lead', v_lead);
end;
$$;
revoke all on function app.q60_dua_created_at_ve_ngay_goc() from public, anon, authenticated;
select app.q60_dua_created_at_ve_ngay_goc();

-- app.import_one_opportunity: bản trước 20261213000851_hinh_thuc_hoc_lead_co_hoi.sql. Thêm imported_at và created_at = ngày gốc (Q-60).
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
  v_study text;
  v_l8d_on date;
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
  -- Mig 851: hình thức học (cột hinh_thuc, tuỳ chọn): theo danh mục STUDY_MODE; trống thì để trống (khác ghi danh, không mặc định Offline).
  if app.import_text(p_row ->> 'hinh_thuc') is not null then
    v_study := app.import_match_catalog('STUDY_MODE', app.import_text(p_row ->> 'hinh_thuc'));
    if v_study is null then
      perform app.raise_error('HMT_NAP_HINH_THUC_SAI', 'Cột hinh_thuc không có trong danh mục hình thức học (Offline, Online...).');
    end if;
  end if;
  -- Mig 851 (L8D của mig 850): nhóm con L8D «Đã chốt – đơn trên Sheet» là ngoại lệ DUY NHẤT của L8 do hệ thống đặt: giai đoạn L8, cột
  -- ngay_chot_don_sheet bắt buộc (yyyy-mm-dd, không ở tương lai), cơ sở của dòng phải bật tham số opp_l8_external_order_enabled.
  if v_substage = 'L8D' then
    if v_stage <> 'L8' then
      perform app.raise_error('HMT_NHOM_CON_SAI', 'Nhóm con L8D chỉ dùng cho giai đoạn L8.');
    end if;
    if not coalesce(app.get_setting_bool('opp_l8_external_order_enabled', v_branch), false) then
      perform app.raise_error('HMT_NAP_L8D_TAT', 'Cơ sở này chưa bật «Đã chốt – đơn trên Sheet» (tham số opp_l8_external_order_enabled).');
    end if;
    v_l8d_on := app.import_date(p_row, 'ngay_chot_don_sheet', true);
    if v_l8d_on > current_date then
      perform app.raise_error('HMT_NAP_NGAY_SAI', 'Cột ngay_chot_don_sheet không được ở tương lai.');
    end if;
  elsif app.import_text(p_row ->> 'ngay_chot_don_sheet') is not null then
    perform app.raise_error('HMT_NAP_NGAY_CHOT_THUA', 'Cột ngay_chot_don_sheet chỉ dùng cho nhóm con L8D.');
  end if;
  -- Mig 815 (anh chốt 08/12, câu 5): nhóm con L5, L6, L8 do hệ thống tự đặt; chữ cũ của file đưa vào ghi chú.
  if v_stage in ('L5', 'L6', 'L8') and v_substage is distinct from 'L8D' then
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
  -- Q-60 (mig 909): created_at của cơ hội nạp = ngày gốc trong file (0 giờ, giờ Việt Nam); imported_at giữ giờ nạp thật để truy vết.
  -- Trigger khung chung chỉ nhận giá trị này khi giao dịch đặt app.import_created_at (đặt ngay đây, xoá ngay sau câu chèn).
  if v_created is not null then
    perform set_config('app.import_created_at', ((v_created::timestamp) at time zone 'Asia/Ho_Chi_Minh')::text, true);
  end if;
  insert into app.opportunity (code, parent_id, branch_id, owner_id, need,
                               source_type_code, source_code, channel_code, legacy_ref, legacy_created_at, student_info_missing, study_mode_code, imported_at)
  values (v_code, v_parent_id, v_branch, v_owner, app.import_text(p_row ->> 'nhu_cau'),
          v_type_code, v_source_code, v_channel_code, v_legacy, v_created, v_missing, v_study, now())
  returning id into v_opp_id;
  perform set_config('app.import_created_at', '', true);

  -- Danh sách em (vị trí 1 đến 5) của cơ hội: em là chữ; có hồ sơ học sinh khớp thì nối ngay (mig 820), chưa có thì nối ở lượt nạp Học sinh sau.
  for v_i in 1 .. cardinality(v_names) loop
    insert into app.prospect_student (opportunity_id, branch_id, position, full_name, birth_year, school)
    values (v_opp_id, v_branch, v_i, v_names[v_i],
            case when v_i <= cardinality(v_years) and v_years[v_i] <> '' then v_years[v_i]::integer end, v_school);
  end loop;
  -- Mig 820: «Nạp cả bộ» nạp Học sinh TRƯỚC Cơ hội (thứ tự 816), nên lúc nạp Học sinh chưa có em nào để nối. Nối ngay các em vừa tạo
  -- với hồ sơ học sinh có sẵn của cùng phụ huynh (cùng tên chuẩn hoá, năm sinh khớp hoặc trống), cùng luật với lượt nạp Học sinh (mig 813).
  perform app.import_link_prospect_student(s.id) from app.student s where s.parent_id = v_parent_id order by s.created_at, s.id;

  update app.opportunity
     set stage_code = v_stage, substage_code = v_substage, skip_reason_code = v_skip, external_order_closed_on = v_l8d_on,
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
