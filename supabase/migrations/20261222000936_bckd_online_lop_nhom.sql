-- Mig 936 (Code E, CAO; Chat cấp số và xác nhận phạm vi 12:18 22/12; anh OK Q-117, Q-118 lúc 11:38 22/12).
-- Q-117: lead ONLINE vẫn tính vào cơ sở của nhân sự phụ trách (Q-98); phễu (T1, T2) ghi thêm «trong đó ONLINE: N» trong CÙNG thẻ.
--   (1) Cột app.opportunity.legacy_branch_code: cơ sở GỐC ghi trong file nạp (ví dụ ONLINE). Trước mig này dòng nạp không giữ dấu nào
--       (Migrate 11:48 22/12: legacy_ref là SĐT trơn, nguồn/kênh giống dòng thường), nên phải có cột riêng.
--   (2) Tham số bc_online_source_codes: mã nguồn (source_code) hoặc kênh (channel_code) tính là ONLINE cho cơ hội tạo trên hệ thống mới;
--       mặc định KHONG (chưa mã nào; Chat/anh chọn mã ở màn Tham số, không viết cứng trong code).
--   (3) app.bckd_is_online, app.bckd_online_counts, app.bckd_attach_online: đếm cơ hội ONLINE ở bước đầu phễu (cùng tập cơ hội của
--       M05_SO_DAT_BUOC, app.bckd_cohort mig 917), gắn vào M05: online_count (cả phạm vi) và by_branch[].online_count (T1).
--   (4) app.import_one_opportunity: chép bản mig 909, thêm cột file co_so_goc → legacy_branch_code. Dòng TRÙNG: chỉ ghi bổ sung cơ sở gốc
--       khi cơ hội đã có chưa có (để Migrate điền dấu cho cơ hội đã nạp), mọi trường khác giữ nguyên (R-V2-30).
-- Q-118: «Lớp đang chạy» chỉ đếm LỚP NHÓM; kèm riêng thành dòng phụ «Kèm riêng: N học sinh đang học kèm»; Bảng lớp lọc Lớp nhóm / Kèm riêng.
--   (5) app.bckd_e_scale: chép bản mig 918; value = số lớp nhóm; thêm private_students; cột classes của từng chiều chỉ đếm lớp nhóm
--       (thêm private_classes). Sĩ số TB, % lấp đầy vốn chỉ tính lớp nhóm (giữ). «Học sinh trong lớp» giữ cả lượt kèm riêng.
--   (6) app.report_class_table: chép bản mig 930, thêm p_class_kind (NHOM | RIENG | trống = mọi lớp). Đổi chữ ký nên xoá bản 3 tham số.
--   (7) app.report_business: chép bản mig 926, thêm bước (3) cho phần TUYEN_SINH.
-- (8) Chat 11:50/12:18 22/12: 33 cơ hội do tài khoản thử tạo trên cơ sở THẬT CS1 của staging (Migrate 11:48: mã CO000001–CO000020,
--     CO000113–CO000120, CO000146–CO000150, legacy_ref trống) đánh dấu is_demo, cùng báo giá, đơn, phiếu thu, ghi danh của chúng
--     (Ra soát 13:09: doanh số lọc theo dấu của đơn), để báo cáo không đếm. Đánh dấu CHỈ chạy khi môi trường là STAGING.
-- Chỉ mục: legacy_branch_code chỉ đọc theo từng cơ hội trong tập phễu (đã lọc bằng chỉ mục created_at, branch_id), không lọc, không sắp xếp
-- ở danh sách nên không thêm chỉ mục. Quyền: hàm con mới revoke hết; report_business, report_class_table chỉ cho authenticated (như cũ).

select set_config('hmt.migration', 'on', false);

-- (1) Cột cơ sở gốc của cơ hội nạp.
alter table app.opportunity add column legacy_branch_code text;
comment on column app.opportunity.legacy_branch_code is
  'Cơ sở gốc ghi trong file nạp (cột co_so_goc, viết hoa; ví dụ ONLINE). Chỉ hàm nạp ghi. Báo cáo KD đếm «trong đó ONLINE» (mig 936, Q-117).';

-- (2) Tham số mã nguồn / kênh tính là ONLINE. Một danh sách chung, không ghi đè theo cơ sở.
insert into app.setting_def
  (key, name, value_type, unit, min_value, max_value, value, allow_branch_override, module, legacy_ref, description)
values
  ('bc_online_source_codes', 'Nguồn hoặc kênh tính là ONLINE trong báo cáo Khối Kinh doanh', 'TEXT', null, null, null, 'KHONG', false, 'BAO_CAO', null,
   'Mã nguồn hoặc mã kênh cách nhau bằng dấu phẩy; không mã nào thì ghi KHONG. Cơ hội có nguồn hoặc kênh thuộc danh sách, hoặc cơ hội nạp có cơ sở gốc ONLINE, được đếm vào dòng «trong đó ONLINE» của phễu tuyển sinh.')
on conflict (key) do nothing;

-- (3a) Cơ hội có phải ONLINE. Ai gọi: app.bckd_online_counts. Đầu vào: cơ sở gốc, mã nguồn, mã kênh. Kết quả: true/false.
-- Luật Q-117: cơ sở gốc của dòng nạp là ONLINE, HOẶC nguồn/kênh nằm trong tham số bc_online_source_codes (so không phân biệt hoa thường).
create or replace function app.bckd_is_online(p_origin text, p_source_code text, p_channel_code text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce(upper(btrim(p_origin)) = 'ONLINE', false)
      or exists (select from unnest(string_to_array(coalesce(app.get_setting('bc_online_source_codes'), ''), ',')) x
                  where btrim(x) <> '' and upper(btrim(x)) <> 'KHONG'
                    and upper(btrim(x)) in (upper(coalesce(p_source_code, '')), upper(coalesce(p_channel_code, ''))));
$$;
revoke execute on function app.bckd_is_online(text, text, text) from public, anon, authenticated;

-- (3b) Số cơ hội ONLINE ở bước đầu phễu theo cơ sở. Ai gọi: app.bckd_attach_online. Đầu vào như app.bckd_funnel_raw (mig 917).
-- Kết quả: mỗi cơ sở một dòng (cơ sở không có thì 0). Cùng tập cơ hội của phễu: app.bckd_cohort (tạo trong kỳ, đang dùng, không mẫu).
create or replace function app.bckd_online_counts(p_from date, p_to date, p_branches uuid[], p_skip_imported boolean)
returns table (branch_id uuid, n bigint)
language sql
stable
security definer
set search_path = ''
as $$
  select b.id, count(o.id)
    from unnest(p_branches) as b(id)
    left join app.bckd_cohort(p_from, p_to, p_branches, p_skip_imported) c on c.branch_id = b.id
    left join app.opportunity o on o.id = c.opportunity_id and app.bckd_is_online(o.legacy_branch_code, o.source_code, o.channel_code)
   group by b.id;
$$;
revoke execute on function app.bckd_online_counts(date, date, uuid[], boolean) from public, anon, authenticated;

-- (3c) Gắn số ONLINE vào M05_SO_DAT_BUOC. Ai gọi: app.report_business (phần TUYEN_SINH). Đầu vào: kết quả phần, tầng, kỳ, cơ sở, cờ bỏ nạp.
-- Kết quả: kết quả phần, M05 có online_count; T1 thêm online_count vào từng by_branch. Không có M05 thì trả nguyên.
create or replace function app.bckd_attach_online(p_res jsonb, p_tier text, p_from date, p_to date, p_branches uuid[], p_skip_imported boolean)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  with t as materialized (select * from app.bckd_online_counts(p_from, p_to, p_branches, p_skip_imported)),
  base as (select jsonb_set(p_res, '{M05_SO_DAT_BUOC,online_count}', to_jsonb((select coalesce(sum(t.n), 0) from t))) as j)
  select case
           when p_res -> 'M05_SO_DAT_BUOC' is null then p_res
           when p_tier = 'T1' and jsonb_typeof(p_res #> '{M05_SO_DAT_BUOC,by_branch}') = 'array' then
             jsonb_set(base.j, '{M05_SO_DAT_BUOC,by_branch}', (
               select coalesce(jsonb_agg(x.e || jsonb_build_object('online_count', coalesce(t.n, 0)) order by x.ord), '[]'::jsonb)
                 from jsonb_array_elements(p_res #> '{M05_SO_DAT_BUOC,by_branch}') with ordinality as x(e, ord)
                 left join t on t.branch_id::text = x.e ->> 'branch_id'))
           else base.j
         end
    from base;
$$;
revoke execute on function app.bckd_attach_online(jsonb, text, date, date, uuid[], boolean) from public, anon, authenticated;

-- (4) app.import_one_opportunity: chép bản 20261221000909_q60_ngay_tao_ban_ghi_nap.sql, đổi chỗ ghi «Mig 936».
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
  v_origin text;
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
  -- Mig 936 (Q-117): cơ sở gốc trong file (cột co_so_goc, ví dụ ONLINE), viết hoa, bỏ khoảng trắng; trống thì không ghi.
  v_origin := upper(app.import_text(p_row ->> 'co_so_goc'));
  select code into v_existing from app.opportunity where legacy_ref = v_legacy order by created_at, id limit 1;
  if v_existing is not null then
    -- Mig 936 (Q-117, Chat 11:50 22/12): dòng trùng KHÔNG ghi đè gì, trừ một ngoại lệ hẹp: cơ hội đã nạp chưa có cơ sở gốc mà file có
    -- thì ghi bổ sung cơ sở gốc (Migrate điền dấu ONLINE cho cơ hội đã nạp trước mig 936). Đã có cơ sở gốc thì giữ nguyên.
    if v_origin is not null then
      update app.opportunity set legacy_branch_code = v_origin
       where code = v_existing and legacy_branch_code is null;
      if found then
        return jsonb_build_object('status', 'TRUNG', 'code', v_existing, 'initial', v_initial,
                                  'message', 'Trùng mã cũ, đã có cơ hội; đã ghi bổ sung cơ sở gốc ' || v_origin);
      end if;
    end if;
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
                               source_type_code, source_code, channel_code, legacy_ref, legacy_created_at, student_info_missing, study_mode_code, imported_at,
                               legacy_branch_code)
  values (v_code, v_parent_id, v_branch, v_owner, app.import_text(p_row ->> 'nhu_cau'),
          v_type_code, v_source_code, v_channel_code, v_legacy, v_created, v_missing, v_study, now(),
          v_origin)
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

-- (5) app.bckd_e_scale: chép bản 20261221000918_bckd_tai_tuc_quy_mo_lop.sql, đổi chỗ ghi «Mig 936».
create or replace function app.bckd_e_scale(p_tier text, p_to date, p_branches uuid[])
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  with v as (select least(p_to, (now() at time zone 'Asia/Ho_Chi_Minh')::date) as d),
  r as materialized (select x.* from v cross join lateral app.bckd_e_scale_dims(p_branches, v.d) x),
  -- Tổng toàn phạm vi cộng từ chiều cơ sở (mỗi lớp thuộc đúng một cơ sở, nên không đếm trùng).
  tot as (select sum(r.classes) as classes, sum(r.group_classes) as gc, sum(r.students) as st, sum(r.group_students) as gs,
                 app.bckd_pct(sum(r.fill_num), sum(r.fill_den)) as fill from r where r.dim = 'branch'),
  lab as (
    select r.*, coalesce(case r.dim when 'branch' then b.name else ci.name end, nullif(r.key, ''), 'Chưa có') as label,
           case r.dim when 'branch' then b.sort_order else ci.sort_order end as ord
      from r
      left join app.branch b on r.dim = 'branch' and b.id::text = r.key
      left join app.catalog_item ci on r.dim <> 'branch' and ci.code = r.key
                                   and ci.catalog_code = case r.dim when 'grade' then 'GRADE' when 'subject' then 'SUBJECT'
                                                                    when 'ctype' then 'CLASS_TYPE' when 'level' then 'LEVEL'
                                                                    when 'mode' then 'STUDY_MODE' end
     where r.dim <> 'branch' or p_tier = 'T1'),
  -- Mig 936 (Q-118): học sinh đang học kèm = em khác nhau đang học ít nhất một lớp kèm riêng (LR) Đã duyệt, cùng ngày chụp.
  ps as (select count(distinct a.student_id) as n
           from v cross join lateral app.bckd_e_active(p_branches, array[v.d]) a
           join app.class c on c.id = a.class_id and c.status_code = 'DA_DUYET' and c.class_type_code = 'LR'),
  -- Mig 936 (Q-118): cột «Số lớp» của từng chiều chỉ đếm lớp nhóm; kèm riêng tách riêng (private_classes).
  dims as (
    select jsonb_object_agg(g.dim, g.rows) as j
      from (select l.dim, jsonb_agg(jsonb_build_object('key', l.key, 'label', l.label, 'classes', l.group_classes,
                                                       'private_classes', l.classes - l.group_classes, 'students', l.students,
                                                       'avg_size', l.avg_size, 'fill_pct', l.fill_pct)
                                    order by case when l.dim = 'grade' then l.ord end nulls last, l.students desc, l.label) as rows
              from lab l group by l.dim) g)
  -- Mig 936 (Q-118, anh OK 11:38 22/12): «Lớp đang chạy» chỉ đếm LỚP NHÓM; kèm riêng thành dòng phụ (số học sinh đang học kèm).
  select app.bckd_e_pack(p_tier, coalesce(t.gc, 0), null, coalesce(t.gc, 0)::bigint, null, null, null, null, null,
           jsonb_build_object('as_of', (select v.d from v), 'group_classes', coalesce(t.gc, 0), 'private_classes', coalesce(t.classes - t.gc, 0),
                              'private_students', coalesce((select ps.n from ps), 0),
                              'students', coalesce(t.st, 0),
                              'avg_size', case when t.gc > 0 then round(t.gs / t.gc::numeric, 1) end, -- allow-number: một chữ số lẻ
                              'fill_pct', t.fill,
                              'by_dim', coalesce((select dims.j from dims), '{}')))
    from tot t;
$$;

-- (6) app.report_class_table: chép bản 20261222000930_bckd_bang_lop_thac_nuoc.sql, đổi chỗ ghi «Mig 936». Đổi chữ ký: xoá bản 3 tham số.
drop function app.report_class_table(uuid, integer, integer);
create or replace function app.report_class_table(p_branch uuid, p_limit integer default 50, p_offset integer default 0,
                                                   p_class_kind text default null)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_branches uuid[] := app.bckd_scope('T2', p_branch);
  v_today date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
  v_win_from date := (now() at time zone 'Asia/Ho_Chi_Minh')::date - app.get_setting_int('bc_attend_window_days', p_branch)::integer;
  v_renew_from date := ((now() at time zone 'Asia/Ho_Chi_Minh')::date - make_interval(months => app.get_setting_int('bc_potential_months')::integer))::date;
  v_limit integer := least(greatest(coalesce(p_limit, 50), 1), 100); -- allow-number: phân trang mặc định 50, tối đa 100 (luật Hiệu năng)
begin
  -- Mig 936 (Q-118): lọc Lớp nhóm (NHOM) / Kèm riêng (RIENG); trống là mọi lớp.
  if p_class_kind is not null and p_class_kind not in ('NHOM', 'RIENG') then
    perform app.raise_error('HMT_BAO_CAO_LOAI_LOP_SAI', 'Loại lớp không hợp lệ: chọn Lớp nhóm hoặc Kèm riêng.');
  end if;
  return (
    -- Mig 930: em đang học hôm nay tính MỘT lần (trước đây gọi lại app.bckd_e_active cho từng lớp thiếu số lấp đầy).
    with act as materialized (select a.class_id, a.student_id from app.bckd_e_active(v_branches, array[v_today]) a),
    -- Luật mig 930 (Chat 05:24 22/12): bảng lớp CÙNG tập với thẻ «Lớp đang chạy» (app.bckd_t2_head, M17 mig 923):
    -- Đã duyệt, không phải lớp mẫu, có ít nhất một em đang học hôm nay. Lớp chưa có hay không còn em nào không vào bảng.
    cls as (
      select c.id, c.code, c.grade_code, c.class_type_code, c.max_students as class_max, g.display_name as group_name
        from app.class c
        left join app.class_group g on g.id = c.group_id
       where c.branch_id = any (v_branches) and c.status_code = 'DA_DUYET' and not c.is_demo
         and exists (select from act where act.class_id = c.id)
         -- Mig 936 (Q-118): kèm riêng là loại lớp LR (cùng luật QUY_MO_LOP, mig 918).
         and (p_class_kind is null or (c.class_type_code = 'LR') = (p_class_kind = 'RIENG'))),
    fill as (select * from app.bckd_e_fill(v_branches, v_today)),
    att as (select a.class_id, app.bckd_pct(sum(a.present), sum(a.marked)) as pct, sum(a.marked) as n
              from app.bckd_e_attend(v_branches, v_win_from, v_today) a group by a.class_id),
    hw as (select h.class_id, app.bckd_pct(sum(h.done_count), sum(h.required_count)) as pct
             from report.homework_summary h
            where h.branch_id = any (v_branches) and h.month_start >= date_trunc('month', v_win_from)::date group by h.class_id),
    rn as (select t.class_id, app.bckd_pct(count(*) filter (where t.outcome = 'CHOT'), count(*)) as pct, count(*) as n
             from app.bckd_e_tickets(v_branches) t
            where t.outcome in ('CHOT', 'MAT', 'QUA_HAN') and t.end_date between v_renew_from and v_today group by t.class_id),
    tc as (select s.class_id, string_agg(distinct u.display_name, ', ') as teacher_name
             from app.class_slot s join app.user_account u on u.id = s.teacher_id
            where s.is_active and s.class_id in (select cls.id from cls)
            group by s.class_id),
    r as (
      select c.id, c.code, c.group_name, tc.teacher_name, c.grade_code, c.class_type_code,
             coalesce(f.students, (select count(distinct act.student_id) from act where act.class_id = c.id)) as students,
             coalesce(f.max_students, c.class_max) as max_students, f.fill_pct, f.bucket, att.pct as attend_pct, hw.pct as homework_pct,
             rn.pct as renew_pct, rn.n as renew_n,
             app.bckd_rate_status(att.pct, null::integer, app.get_setting_int('bc_attend_good_pct', p_branch), app.get_setting_int('bc_attend_bad_pct', p_branch), true, p_branch) as attend_status,
             app.bckd_rate_status(rn.pct, rn.n::integer, app.get_setting_int('bc_renew_good_pct', p_branch), app.get_setting_int('bc_renew_bad_pct', p_branch), true, p_branch) as renew_status
        from cls c left join fill f on f.class_id = c.id left join att on att.class_id = c.id
        left join hw on hw.class_id = c.id left join rn on rn.class_id = c.id left join tc on tc.class_id = c.id),
    s as (
      select r.*, (case when r.bucket = 'VANG' then 1 else 0 end + case when r.attend_status = 'XAU' then 1 else 0 end
                   + case when r.renew_status = 'XAU' then 1 else 0 end) as bad_count
        from r)
    select jsonb_build_object(
      'total', (select count(*) from s),
      'rows', coalesce((select jsonb_agg(to_jsonb(p) order by p.bad_count desc, p.attend_pct nulls last, p.code)
                          from (select * from s order by s.bad_count desc, s.attend_pct nulls last, s.code limit v_limit offset greatest(coalesce(p_offset, 0), 0)) p), '[]')));
end;
$$;
revoke all on function app.report_class_table(uuid, integer, integer, text) from public, anon;
grant execute on function app.report_class_table(uuid, integer, integer, text) to authenticated;

-- (7) app.report_business: chép bản 20261222000926_bckd_bo_co_so_khoi_bao_cao.sql, đổi chỗ ghi «Mig 936». Quyền giữ (create or replace).
create or replace function app.report_business(p_tier text, p_section text, p_from date, p_to date, p_branch uuid default null,
                                               p_cmp text default 'prev', p_skip_imported boolean default false)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_branches uuid[] := app.bckd_scope(p_tier, p_branch);
  v_all uuid[];
  v_cf date;
  v_ct date;
  v_days record;
  v_res jsonb;
begin
  -- Luật: khoảng ngày bắt buộc, ngày đến không trước ngày từ.
  if p_from is null or p_to is null or p_to < p_from then
    perform app.raise_error('HMT_BAO_CAO_KHOANG_NGAY_SAI', 'Khoảng ngày không hợp lệ: ngày đến phải sau hoặc bằng ngày từ.');
  end if;
  -- Luật: chỉ hai kiểu so sánh.
  if coalesce(p_cmp, 'prev') not in ('prev', 'yoy') then
    perform app.raise_error('HMT_BAO_CAO_SO_SANH_SAI', 'Kiểu so sánh không hợp lệ: chọn kỳ trước hoặc cùng kỳ năm trước.');
  end if;
  select r.cmp_from, r.cmp_to into v_cf, v_ct from app.bckd_compare_range(p_from, p_to, coalesce(p_cmp, 'prev')) r;
  select * into v_days from app.bckd_days(p_from, p_to);
  -- Luật mig 926: TB hệ thống chỉ tính cơ sở trong báo cáo Khối Kinh doanh (bỏ cơ sở ở tham số bc_excluded_branches).
  v_all := app.bckd_report_branches();

  -- Luật: bốn phần; TAI_TUC và LOP do mig 918 cung cấp (app.bckd_section_e).
  if p_section = 'KET_QUA' then
    v_res := app.bckd_section_ket_qua(p_tier, p_from, p_to, v_cf, v_ct, v_branches, v_all);
  elsif p_section = 'TUYEN_SINH' then
    v_res := app.bckd_section_tuyen_sinh(p_tier, p_from, p_to, v_cf, v_ct, v_branches, v_all, coalesce(p_skip_imported, false));
  elsif p_section in ('TAI_TUC', 'LOP') then
    if to_regprocedure('app.bckd_section_e(text, date, date, date, date, uuid[], uuid, text[])') is null then
      perform app.raise_error('HMT_BAO_CAO_PHAN_CHUA_CO', 'Phần báo cáo này chưa có số liệu.');
    end if;
    v_res := app.bckd_section_e(p_tier, p_from, p_to, v_cf, v_ct, v_branches, p_branch, array[p_section]);
  else
    perform app.raise_error('HMT_BAO_CAO_PHAN_SAI', 'Phần báo cáo không hợp lệ.');
  end if;

  -- Luật mig 921 (anh Trường, Chat 20:32 21/12): Tầng 1 mỗi chỉ số phải so được giữa các cơ sở; thêm số theo từng cơ sở.
  if p_tier = 'T1' then
    v_res := app.bckd_t1_enrich(p_section, v_res, p_from, p_to, v_cf, v_ct, v_branches, coalesce(p_skip_imported, false));
  else
    -- Luật mig 924 (việc 14.7 mục B): Tầng 2 thêm số theo bản mẫu.
    v_res := app.bckd_t2_enrich(p_section, v_res, p_from, p_to, v_cf, v_ct, v_branches, v_all);
  end if;

  -- Mig 936 (Q-117, anh OK 11:38 22/12): phễu ghi thêm «trong đó ONLINE» (số cơ hội ONLINE ở bước đầu), cùng thẻ, không thẻ mới.
  if p_section = 'TUYEN_SINH' then
    v_res := app.bckd_attach_online(v_res, p_tier, p_from, p_to, v_branches, coalesce(p_skip_imported, false));
  end if;

  return jsonb_build_object(
    'meta', jsonb_build_object(
      'tier', p_tier, 'section', p_section, 'from', p_from, 'to', p_to, 'cmp_from', v_cf, 'cmp_to', v_ct,
      'as_of', (now() at time zone 'Asia/Ho_Chi_Minh')::date, 'days_total', v_days.days_total, 'days_elapsed', v_days.days_elapsed,
      'branches', (select coalesce(jsonb_agg(jsonb_build_object('id', b.id, 'code', b.code, 'name', b.name) order by x.ord), '[]'::jsonb)
                     from unnest(v_branches) with ordinality as x(id, ord) join app.branch b on b.id = x.id),
      'notes', coalesce(v_res -> 'notes', '[]'::jsonb)),
    'metrics', v_res - 'notes');
end;
$$;

-- (8a) Đánh dấu dữ liệu mẫu cho cơ hội do tài khoản thử tạo trên cơ sở thật. Ai gọi: khối (8b) của migration này (chỉ STAGING), pgTAP.
-- Đầu vào: mã cơ sở, danh sách mã cơ hội. Kết quả: {opportunities, orders} số cơ hội, số đơn đã nhận dấu (tính cả đã có dấu).
-- Luật (Ra soát 13:09 22/12): báo cáo doanh số lọc theo dấu của ĐƠN (bckd_orders), học sinh đang học theo dấu của GHI DANH, nên dấu phải
-- đặt cả trên các bản ghi nối với cơ hội: báo giá (opportunity_id), đơn (opportunity_id), phiếu thu (order_id), ghi danh (đơn hoặc dòng đơn).
-- Chỉ cơ hội đúng mã, đúng cơ sở, KHÔNG có mã cũ (không phải dòng nạp). Chạy lại không đổi gì.
create or replace function app.bckd_mark_demo_opportunities(p_branch_code text, p_codes text[])
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_opp uuid[];
  v_ord uuid[];
begin
  select coalesce(array_agg(o.id), '{}') into v_opp
    from app.opportunity o
    join app.branch b on b.id = o.branch_id
   where b.code = p_branch_code and o.legacy_ref is null and o.code = any (p_codes);
  select coalesce(array_agg(so.id), '{}') into v_ord from app.sales_order so where so.opportunity_id = any (v_opp);

  update app.opportunity set is_demo = true where id = any (v_opp) and not is_demo;
  update app.quotation set is_demo = true where opportunity_id = any (v_opp) and not is_demo;
  update app.sales_order set is_demo = true where id = any (v_ord) and not is_demo;
  update app.receipt set is_demo = true where order_id = any (v_ord) and not is_demo;
  update app.enrollment e set is_demo = true
   where not e.is_demo
     and (e.order_id = any (v_ord)
          or e.order_line_id in (select l.id from app.sales_order_line l where l.order_id = any (v_ord)));
  return jsonb_build_object('opportunities', cardinality(v_opp), 'orders', cardinality(v_ord));
end;
$$;
revoke execute on function app.bckd_mark_demo_opportunities(text, text[]) from public, anon, authenticated;

-- (8b) Chỉ STAGING: 33 cơ hội tài khoản thử tạo trên CS1 thật (Migrate 11:48 22/12) và đơn, phiếu thu, ghi danh của chúng.
do $$
begin
  if exists (select from app.deployment_env where env_code = 'STAGING') then
    -- Mã do Migrate liệt kê 11:48 22/12: CO000001–CO000020, CO000113–CO000120, CO000146–CO000150.
    perform app.bckd_mark_demo_opportunities('CS1', array(select 'CO' || lpad(g::text, 6, '0') from (select generate_series(1, 20) union all select generate_series(113, 120) union all select generate_series(146, 150)) s(g))); -- allow-number: mã cơ hội thử do Migrate liệt kê
  end if;
end;
$$;

select set_config('hmt.migration', '', false);
