-- Migration 959 (Code A, 22/12/2026, mức CAO, Q-130 anh OK, Chat giao 16:08): nạp lớp Toán hai buổi thành hai lớp Đại số + Hình học trong một nhóm lớp.
-- Luật: R-LOP-14 (nhóm lớp gắn lớp DAI và HINH cùng cơ sở, cùng khối; nhóm không mã, tên chung là tham chiếu), R-GD-14 (học cả Đại và Hình
--   là hai ghi danh riêng, mỗi ghi danh một quỹ giờ). Mã trung gian (Chat 16:06, thư migrate.md): ma_lop_cu = mã Excel + «-Đ»/«-H» (8A1-Đ, 8A1-H),
--   duy nhất nên không đụng khoá legacy_ref của lớp; tên nhóm = mã Excel gốc (8A1). Ô tìm lớp so search_text (mã + mã cũ) kiểu «chứa»
--   nên gõ «8A1» đã ra cả hai lớp, không phải sửa.
-- Thay đổi:
--   1. Tab Lớp thêm cột ten_nhom (không bắt buộc): tìm hoặc tạo app.class_group (cơ sở + khối + tên), gắn lớp qua app.create_class (đã kiểm R-LOP-14).
--      Có ten_nhom mà môn không phải Đại số / Hình học: HMT_NAP_NHOM_SAI. Thay app.import_one_class (bản mig 927, chỉ thêm đoạn ghi «mig 959»).
--   2. Tab Ghi danh thêm cột ma_lop_cu_2 (không bắt buộc): ma_lop_cu là lớp Đại, ma_lop_cu_2 là lớp Hình (em Mix: hai lớp khác nhóm). Một dòng file
--      sinh HAI ghi danh (legacy_ref = mã ghi danh cũ + «#DAI» / «#HINH»). Giờ (dự kiến, đã học, còn lại, đã học cũ) và học phí còn dư chia theo
--      thời lượng buổi của hai lớp; tổng đúng bằng file, phần lẻ dồn ghi danh Đại. Trống ma_lop_cu_2: một ghi danh, giữ trọn số như cũ.
--      Hàm nạp một ghi danh (bản mig 947) đổi tên thành app.import_one_enrollment_one, không sửa thân; app.import_one_enrollment mới chỉ rẽ nhánh.
-- Không đổi bảng, quyền, chỉ mục (câu đọc mới theo legacy_ref, class_id, branch_id đều có chỉ mục sẵn).
select set_config('hmt.migration', 'on', false);

alter function app.import_one_enrollment(jsonb) rename to import_one_enrollment_one;
comment on function app.import_one_enrollment_one(jsonb) is
  'Nạp MỘT ghi danh từ một dòng file (bản mig 947, đổi tên ở mig 959). Nội bộ, gọi qua app.import_one_enrollment.';

-- app.import_class_session_hours(lớp): thời lượng một buổi (giờ) theo khung giờ đang dùng của lớp, trung bình các khung; không có khung thì null.
-- Nội bộ, dùng để chia giờ, tiền giữa lớp Đại và lớp Hình (mig 959).
create or replace function app.import_class_session_hours(p_class_id uuid)
returns numeric
language sql
stable
security definer
set search_path = ''
as $$
  select avg(extract(epoch from (s.end_time - s.start_time)) / 3600) -- allow-number: số giây một giờ
    from app.class_slot s
   where s.class_id = p_class_id and s.is_active;
$$;
revoke execute on function app.import_class_session_hours(uuid) from public, anon, authenticated;

-- app.import_split_amount(tổng, tử, mẫu, số chữ số): phần của ghi danh Hình = tổng × tử ÷ mẫu (nhân trước rồi chia để không sai số thập phân),
-- cắt bớt theo số chữ số; phần Đại = tổng trừ phần Hình (phần lẻ dồn Đại, tổng luôn đúng bằng file). Nội bộ. Kết quả: {dai, hinh}.
create or replace function app.import_split_amount(p_total numeric, p_num numeric, p_den numeric, p_digits integer)
returns jsonb
language sql
immutable
set search_path = ''
as $$
  select jsonb_build_object('dai', p_total - trunc(p_total * p_num / p_den, p_digits), 'hinh', trunc(p_total * p_num / p_den, p_digits));
$$;
revoke execute on function app.import_split_amount(numeric, numeric, numeric, integer) from public, anon, authenticated;

-- app.import_one_enrollment_pair(dòng): dòng ghi danh có ma_lop_cu_2 → hai ghi danh Đại, Hình (R-GD-14). Nội bộ (Admin qua app.import_training_records).
-- Kết quả như app.import_one_enrollment_one: {status HOP_LE|TRUNG, code «mã Đại, mã Hình», warnings, enrollment_id (của ghi danh Đại)}.
-- Lỗi: HMT_NAP_DAI_HINH_SAI (hai lớp không phải một Đại số, một Hình học), các lỗi của từng nửa (cả dòng không ghi gì).
create or replace function app.import_one_enrollment_pair(p_row jsonb)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_ref_dai text := app.import_txt(p_row, 'ma_lop_cu');
  v_ref_hinh text := app.import_txt(p_row, 'ma_lop_cu_2');
  v_legacy text := coalesce(app.import_txt(p_row, 'ma_ghi_danh_cu'), app.import_txt(p_row, 'hoc_sinh_ma_cu') || '|' || v_ref_dai);
  c_dai app.class;
  c_hinh app.class;
  v_h_dai numeric;
  v_h_hinh numeric;
  v_num numeric;
  v_den numeric;
  v_planned jsonb;
  v_studied jsonb;
  v_before jsonb;
  v_money jsonb;
  v_rem_hinh numeric;
  v_rem_dai numeric;
  v_row_dai jsonb;
  v_row_hinh jsonb;
  r_dai jsonb;
  r_hinh jsonb;
begin
  select * into c_dai from app.class where legacy_ref = v_ref_dai limit 1;
  select * into c_hinh from app.class where legacy_ref = v_ref_hinh limit 1;
  -- Luật R-GD-14: một lớp Đại số (ma_lop_cu), một lớp Hình học (ma_lop_cu_2). Lớp chưa có thì để nửa đó báo lỗi như dòng thường.
  if (c_dai.id is not null and c_dai.subject_code <> 'DAI') or (c_hinh.id is not null and c_hinh.subject_code <> 'HINH') then
    perform app.raise_error('HMT_NAP_DAI_HINH_SAI', 'Ghi danh hai lớp: ma_lop_cu phải là lớp Đại số, ma_lop_cu_2 là lớp Hình học.');
  end if;
  -- Luật mig 959 (Chat 16:08): chia theo thời lượng buổi của hai lớp; thiếu khung giờ thì chia đều.
  v_h_dai := app.import_class_session_hours(c_dai.id);
  v_h_hinh := app.import_class_session_hours(c_hinh.id);
  if coalesce(v_h_dai, 0) > 0 and coalesce(v_h_hinh, 0) > 0 then
    v_num := v_h_hinh;
    v_den := v_h_dai + v_h_hinh;
  else
    v_num := 1; -- allow-number: chia đều hai lớp khi không có khung giờ
    v_den := 2; -- allow-number: chia đều hai lớp khi không có khung giờ
  end if;
  -- Giờ làm tròn 0,01 (numeric(6,2)). Chia giờ đã học và giờ còn lại; giờ dự kiến Hình = đã học + còn lại của Hình (giữ luật R-V2-32
  -- đúng tuyệt đối ở từng nửa); phần Đại = tổng file trừ phần Hình (phần lẻ dồn Đại, không âm).
  v_studied := app.import_split_amount(app.import_num(p_row, 'gio_da_hoc'), v_num, v_den, 2); -- allow-number: 2 chữ số thập phân của giờ
  v_rem_hinh := trunc(app.import_num(p_row, 'gio_con_lai') * v_num / v_den, 2); -- allow-number: 2 chữ số thập phân của giờ
  v_rem_dai := app.import_num(p_row, 'gio_con_lai') - v_rem_hinh;
  v_planned := jsonb_build_object('hinh', (v_studied ->> 'hinh')::numeric + v_rem_hinh,
                                  'dai', app.import_num(p_row, 'gio_du_kien') - ((v_studied ->> 'hinh')::numeric + v_rem_hinh));
  v_before := app.import_split_amount(coalesce(app.import_num(p_row, 'gio_da_hoc_cu', false), 0), v_num, v_den, 2); -- allow-number: 2 chữ số thập phân
  -- Học phí còn dư: đồng nguyên, cùng tỉ lệ; nửa nào hết giờ thì tiền dồn nửa kia (không sinh đơn đầu kỳ có tiền mà 0 giờ).
  if app.import_txt(p_row, 'hoc_phi_con_du_dong') is null then
    perform app.raise_error('HMT_NAP_THIEU_COT', 'Thiếu giá trị cột hoc_phi_con_du_dong (học phí còn dư của ghi danh, đồng; không còn thì ghi 0).');
  end if;
  v_money := app.import_split_amount(app.import_num(p_row, 'hoc_phi_con_du_dong'),
                                     case when v_rem_hinh <= 0 then 0 when v_rem_dai <= 0 then v_den else v_num end, v_den, 0);
  v_row_dai := (p_row - 'ma_lop_cu_2') || jsonb_build_object('ma_ghi_danh_cu', v_legacy || '#DAI', 'ma_lop_cu', v_ref_dai,
    'gio_du_kien', v_planned ->> 'dai', 'gio_da_hoc', v_studied ->> 'dai', 'gio_con_lai', v_rem_dai::text, 'gio_da_hoc_cu', v_before ->> 'dai',
    'hoc_phi_con_du_dong', v_money ->> 'dai', 'thoi_luong_buoi', coalesce(round(v_h_dai, 2)::text, app.import_txt(p_row, 'thoi_luong_buoi'))); -- allow-number: 2 chữ số
  v_row_hinh := (p_row - 'ma_lop_cu_2') || jsonb_build_object('ma_ghi_danh_cu', v_legacy || '#HINH', 'ma_lop_cu', v_ref_hinh,
    'gio_du_kien', v_planned ->> 'hinh', 'gio_da_hoc', v_studied ->> 'hinh', 'gio_con_lai', v_rem_hinh::text, 'gio_da_hoc_cu', v_before ->> 'hinh',
    'hoc_phi_con_du_dong', v_money ->> 'hinh', 'thoi_luong_buoi', coalesce(round(v_h_hinh, 2)::text, app.import_txt(p_row, 'thoi_luong_buoi'))); -- allow-number: 2 chữ số
  r_dai := app.import_one_enrollment_one(v_row_dai);
  r_hinh := app.import_one_enrollment_one(v_row_hinh);
  -- Nạp lại: Trùng khi cả hai nửa đã có; có một nửa thì nạp nốt nửa kia (đếm Hợp lệ).
  return jsonb_build_object(
    'status', case when r_dai ->> 'status' = 'TRUNG' and r_hinh ->> 'status' = 'TRUNG' then 'TRUNG' else 'HOP_LE' end,
    'code', (r_dai ->> 'code') || ', ' || (r_hinh ->> 'code'), 'message', null,
    'warnings', jsonb_build_array(format('Tách hai ghi danh Đại/Hình [DAI_HINH]: giờ còn lại %s + %s, học phí còn dư %s + %s.',
                                         v_rem_dai, v_rem_hinh, v_money ->> 'dai', v_money ->> 'hinh'))
                || coalesce(r_dai -> 'warnings', '[]'::jsonb) || coalesce(r_hinh -> 'warnings', '[]'::jsonb),
    'enrollment_id', r_dai -> 'enrollment_id');
end;
$$;
revoke execute on function app.import_one_enrollment_pair(jsonb) from public, anon, authenticated;

-- app.import_one_enrollment(dòng): nạp một dòng tab Ghi danh. Có ma_lop_cu_2 thì tách hai ghi danh Đại/Hình (mig 959), không thì như mig 947.
create or replace function app.import_one_enrollment(p_row jsonb)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
begin
  if app.import_txt(p_row, 'ma_lop_cu_2') is not null then
    return app.import_one_enrollment_pair(p_row);
  end if;
  return app.import_one_enrollment_one(p_row);
end;
$$;
revoke execute on function app.import_one_enrollment(jsonb) from public, anon, authenticated;

-- app.import_class_group(cơ sở, khối, tên): nhóm lớp có tên này ở cơ sở + khối, chưa có thì tạo (R-LOP-14). Nội bộ. Kết quả: id nhóm.
create or replace function app.import_class_group(p_branch_id uuid, p_grade_code text, p_name text)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_id uuid;
begin
  select g.id into v_id from app.class_group g
   where g.branch_id = p_branch_id and g.grade_code = p_grade_code and g.display_name = p_name
   order by g.created_at limit 1;
  if v_id is null then
    insert into app.class_group (branch_id, grade_code, display_name) values (p_branch_id, p_grade_code, p_name) returning id into v_id;
  end if;
  return v_id;
end;
$$;
revoke execute on function app.import_class_group(uuid, text, text) from public, anon, authenticated;

create or replace function app.import_one_class(p_row jsonb)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_legacy text := app.import_txt(p_row, 'ma_lop_cu');
  v_existing text;
  v_branch uuid;
  v_subject text;
  v_grade text;
  v_type text;
  v_level text;
  v_status text;
  v_teacher uuid;
  v_gv text := app.import_txt(p_row, 'ma_gv');
  v_cutover date;
  v_first date;
  v_private text;
  v_mode text;
  v_fold text;
  v_slots jsonb;
  v_total integer;
  v_done integer;
  v_created jsonb;
  v_warnings jsonb := '[]'::jsonb;
  v_no_teacher boolean := false;
  v_loai text := app.import_txt(p_row, 'loai_lop');
  v_no_schedule boolean := false;
  v_group_name text := app.import_txt(p_row, 'ten_nhom');
  v_group uuid;
begin
  if v_legacy is null then
    perform app.raise_error('HMT_NAP_THIEU_COT', 'Thiếu giá trị cột ma_lop_cu.');
  end if;
  -- Luật R-V2-30: trùng mã cũ thì bỏ qua, không ghi đè.
  select code into v_existing from app.class where legacy_ref = v_legacy limit 1;
  if v_existing is not null then
    return jsonb_build_object('status', 'TRUNG', 'code', v_existing, 'message', null, 'warnings', '[]'::jsonb, 'no_teacher', false);
  end if;
  select id into v_branch from app.branch where code = upper(app.import_txt(p_row, 'co_so'));
  if v_branch is null then
    perform app.raise_error('HMT_NAP_CO_SO_SAI', 'Cột co_so không đúng mã cơ sở (ví dụ CS5).');
  end if;
  -- Luật (anh chốt 08/12, 3.1 câu 9): ngày chốt số dư theo TỪNG cơ sở (opening_balance_date cho ghi đè theo cơ sở).
  v_cutover := app.get_setting('opening_balance_date', v_branch)::date;
  -- Luật (anh chốt 08/12, 3.1 câu 3): KHÔNG nạp lớp đóng. tinh_trang chỉ nhận giá trị chuẩn (bỏ cách dò chữ «dong»: «Hoạt động» từng bị hiểu là đóng).
  v_status := app.import_txt(p_row, 'tinh_trang');
  if v_status is null then
    perform app.raise_error('HMT_NAP_THIEU_COT', 'Thiếu giá trị cột tinh_trang.');
  end if;
  v_fold := app.fold_text(v_status);
  if v_fold in ('da dong', 'dong', 'dong lop', 'ket thuc', 'da ket thuc', 'huy', 'da huy') then
    perform app.raise_error('HMT_NAP_LOP_DONG', 'Lớp đã đóng: không nạp (ghi danh còn giờ của lớp này nạp ở trạng thái Chờ xếp lớp).');
  end if;
  if v_fold not in ('dang chay', 'dang hoc', 'hoat dong', 'dang hoat dong', 'sap khai giang', 'chua khai giang') then
    perform app.raise_error('HMT_NAP_TINH_TRANG_SAI', 'Cột tinh_trang chỉ nhận: Đang chạy, Đang học, Hoạt động, Sắp khai giảng (lớp mở) hoặc Đã đóng, Kết thúc, Huỷ (không nạp).');
  end if;
  v_subject := app.import_match_catalog('SUBJECT', coalesce(app.import_txt(p_row, 'mon'), ''));
  if v_subject is null then
    perform app.raise_error('HMT_NAP_MON_SAI', 'Cột mon không có trong danh mục môn.');
  end if;
  if app.import_txt(p_row, 'khoi') !~ '^[0-9]{1,2}$' then
    perform app.raise_error('HMT_NAP_KHOI_SAI', 'Cột khoi phải là số khối, ví dụ 8.');
  end if;
  v_grade := 'K' || lpad(app.import_txt(p_row, 'khoi'), 2, '0'); -- allow-number: độ rộng 2 chữ số của mã khối
  if not exists (select from app.catalog_item where catalog_code = 'GRADE' and code = v_grade and is_active) then
    perform app.raise_error('HMT_NAP_KHOI_SAI', 'Khối không có trong danh mục khối.');
  end if;
  -- Luật mig 959 (R-LOP-14, Q-130): cột ten_nhom gắn lớp vào nhóm lớp (tạo nếu chưa có, cùng cơ sở + khối); chỉ lớp Đại số, Hình học.
  if v_group_name is not null then
    if v_subject not in ('DAI', 'HINH') then
      perform app.raise_error('HMT_NAP_NHOM_SAI', 'Cột ten_nhom chỉ dùng cho lớp Đại số hoặc Hình học.');
    end if;
    v_group := app.import_class_group(v_branch, v_grade, v_group_name);
  end if;
  -- Bốn cột mới (Q-187): thiếu thì báo lỗi, không đoán.
  if app.import_txt(p_row, 'nam_hoc') is null or app.import_txt(p_row, 'so_buoi') is null then
    perform app.raise_error('HMT_NAP_THIEU_COT', 'Thiếu cột nam_hoc hoặc so_buoi.');
  end if;
  if v_loai is not null and app.fold_text(v_loai) like '%rieng%' then
    v_type := 'LR';
    -- Luật mig 771: lớp riêng cũng chia Cơ bản/Nâng cao (chỉ đặt lúc tạo). phan_loai trống thì Cơ bản như mig 771 làm với lớp riêng có sẵn.
    v_private := upper(coalesce(app.import_txt(p_row, 'phan_loai'), 'CB'));
    if v_private not in ('CB', 'NC') then
      perform app.raise_error('HMT_NAP_THIEU_COT', 'Lớp riêng: cột phan_loai là CB, NC hoặc để trống (Cơ bản).');
    end if;
    if app.import_txt(p_row, 'phan_loai') is null then
      v_warnings := v_warnings || to_jsonb('Lớp riêng chưa ghi phan_loai: đặt Cơ bản.'::text);
    end if;
  else
    v_type := upper(coalesce(app.import_txt(p_row, 'phan_loai'), ''));
    if v_type not in ('CB', 'NC') then
      perform app.raise_error('HMT_NAP_THIEU_COT', 'Lớp chung cần cột phan_loai là CB hoặc NC.');
    end if;
    v_level := upper(coalesce(app.import_txt(p_row, 'trinh_do'), ''));
    if not exists (select from app.catalog_item where catalog_code = 'LEVEL' and code = v_level and is_active) then
      perform app.raise_error('HMT_NAP_THIEU_COT', 'Lớp chung cần cột trinh_do có trong danh mục trình độ (ví dụ A).');
    end if;
  end if;
  v_total := app.import_num(p_row, 'so_buoi')::integer;
  if v_total <= 0 then
    perform app.raise_error('HMT_NAP_SO_SAI', 'Cột so_buoi phải lớn hơn 0 (số buổi còn lại kể từ ngày chốt).');
  end if;
  -- Mig 817 (anh chốt 08/12, 3.1 câu 2): cột so_buoi_da_hoc (không bắt buộc) là số buổi đã học ở hệ thống cũ; buổi sinh mới đánh số nối tiếp.
  -- Trống thì 0 (đánh số từ 1). Cột tong_so_buoi (không bắt buộc) phải bằng so_buoi_da_hoc + so_buoi; tổng số buổi của lớp là tổng này.
  v_done := coalesce(app.import_num(p_row, 'so_buoi_da_hoc', false), 0)::integer;
  if v_done < 0 then
    perform app.raise_error('HMT_NAP_SO_SAI', 'Cột so_buoi_da_hoc không được âm.');
  end if;
  if app.import_num(p_row, 'tong_so_buoi', false) is not null and app.import_num(p_row, 'tong_so_buoi', false)::integer <> v_done + v_total then
    perform app.raise_error('HMT_NAP_SO_SAI', 'Cột tong_so_buoi phải bằng so_buoi_da_hoc cộng so_buoi (số buổi còn lại).');
  end if;
  -- Hình thức học (mig 574, cột hinh_thuc không bắt buộc): theo danh mục STUDY_MODE; trống thì Offline.
  v_mode := 'OFF';
  if app.import_txt(p_row, 'hinh_thuc') is not null then
    v_mode := app.import_match_catalog('STUDY_MODE', app.import_txt(p_row, 'hinh_thuc'));
    if v_mode is null then
      perform app.raise_error('HMT_NAP_HINH_THUC_SAI', 'Cột hinh_thuc không có trong danh mục hình thức học (Offline, Online...).');
    end if;
  end if;
  -- Luật R-LOP-13 (3.1): buổi đầu không trước ngày khai giảng: sinh buổi từ ngày muộn hơn trong (ngày chốt, ngày khai giảng).
  v_first := greatest(v_cutover, coalesce(app.import_date(p_row, 'ngay_khai_giang', false), v_cutover));
  -- Mig 927 (Chat 01:49 22/12): LỚP RIÊNG được để trống lich_hoc: vẫn tạo lớp, không sinh buổi, cảnh báo «Cần xem» để xếp lịch tay.
  -- Lớp chung vẫn bắt buộc lịch (import_parse_schedule báo HMT_NAP_LICH_SAI như cũ). Lịch có ghi mà sai dạng thì vẫn lỗi, kể cả lớp riêng.
  if v_type = 'LR' and app.import_txt(p_row, 'lich_hoc') is null then
    v_no_schedule := true;
    v_slots := '[]'::jsonb;
    v_warnings := v_warnings || to_jsonb('Cần xem: lớp riêng chưa có lịch, xếp lịch tay.'::text);
  else
    v_slots := app.import_parse_schedule(app.import_txt(p_row, 'lich_hoc'), v_first);
  end if;
  -- Giáo viên (Q-187, sửa 08/12): ghép theo mã nhân viên cũ lưu khi nạp Người dùng (legacy_staff_code); không thấy thì theo mã nhân sự 'GV' + ma_gv
  -- hoặc đúng ma_gv như cũ. Không thấy thì cảnh báo và để trống.
  if v_gv is not null then
    select id into v_teacher from app.user_account where legacy_staff_code = v_gv and student_code is null and parent_code is null order by created_at limit 1;
    if v_teacher is null then
      select id into v_teacher from app.user_account where staff_code in ('GV' || v_gv, upper(v_gv)) order by created_at limit 1;
    end if;
  end if;
  if v_teacher is null then
    v_no_teacher := true;
    v_warnings := v_warnings || to_jsonb('Chưa ghép được giáo viên (ma_gv) cho lớp này.'::text);
  else
    -- Mig 927: khung giờ rỗng thì jsonb_agg trả null; giữ mảng rỗng.
    select coalesce(jsonb_agg(s || jsonb_build_object('teacher_id', v_teacher)), '[]'::jsonb) into v_slots from jsonb_array_elements(v_slots) s;
  end if;
  v_created := app.create_class(jsonb_build_object('branch_id', v_branch, 'year_code', app.import_txt(p_row, 'nam_hoc'), 'subject_code', v_subject,
    'grade_code', v_grade, 'class_type_code', v_type, 'level_code', v_level,
    'max_students', coalesce(app.import_num(p_row, 'si_so_toi_da', false), 0)::integer,
    'start_date', coalesce(app.import_date(p_row, 'ngay_khai_giang', false), v_cutover), 'total_sessions', v_done + v_total,
    'legacy_ref', v_legacy, 'slots', v_slots, 'delivery_mode_code', v_mode, 'private_type_code', v_private,
    'group_id', v_group)); -- mig 959: nhóm lớp (null = không nhóm)
  -- Ghi số buổi đã học trước khi duyệt (lúc duyệt mới sinh buổi).
  update app.class set legacy_sessions_done = v_done where id = (v_created ->> 'id')::uuid;
  if v_no_schedule then
    -- Mig 927: không đi đường Trình → Xác nhận → Duyệt vì R-LOP-03 bắt trình lớp phải có khung giờ. Lớp nạp là lớp đang chạy ở hệ thống cũ:
    -- đặt thẳng Đã duyệt, ghi sự kiện Duyệt kèm lý do, KHÔNG sinh buổi. Xếp lịch tay sau ở màn Lớp (save_class_timetable với lớp Đã duyệt
    -- tự sinh buổi từ ngày áp dụng, đánh số nối tiếp legacy_sessions_done).
    update app.class set status_code = 'DA_DUYET' where id = (v_created ->> 'id')::uuid;
    perform app.class_add_event((v_created ->> 'id')::uuid, 'DUYET', 'NHAP', 'DA_DUYET', 'Nạp dữ liệu cũ: lớp riêng chưa có lịch, xếp lịch tay.');
  else
    perform app.transition_class((v_created ->> 'id')::uuid, 'DA_TRINH');
    perform app.transition_class((v_created ->> 'id')::uuid, 'DA_XAC_NHAN');
    perform app.transition_class((v_created ->> 'id')::uuid, 'DA_DUYET');
  end if;
  return jsonb_build_object('status', 'HOP_LE', 'code', v_created ->> 'code', 'message', null, 'warnings', v_warnings,
                            'no_teacher', v_no_teacher, 'legacy_ref', v_legacy);
end;
$$;

select set_config('hmt.migration', '', false);
