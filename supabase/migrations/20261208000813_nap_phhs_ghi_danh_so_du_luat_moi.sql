-- Code C (08/12/2026, KHO 3.4, migration 813): nạp Phụ huynh, Học sinh, Ghi danh, Số dư theo luật hiện hành (anh chốt 08/12 16:43, rà 3.1).
-- Phụ huynh: cột email (mig 709). Học sinh: ngày sinh chỉ có năm vẫn nạp, đánh dấu thiếu ngày sinh; nối em trong danh sách em của cơ hội.
-- Ghi danh: mã ghi danh cũ; «Đã xếp lớp» giữ DA_XEP_LOP; bảo lưu có hạn; em của lớp đóng (mig 812) nạp Chờ xếp lớp; ngày chốt theo cơ sở.
-- Số dư: ngày chốt theo cơ sở; tiền tính bằng đồng. «Đơn đầu kỳ» cho ghi danh nạp: migration 814.
select set_config('hmt.migration', 'on', false);

-- Ghi danh của lớp đóng không có lớp trong hệ thống: dòng đối chiếu cho phép trống lớp.
alter table app.legacy_enrollment_check alter column class_id drop not null;

create or replace function app.import_one_parent(p_row jsonb)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_legacy text;
  v_name text;
  v_initial text;
  v_phone text;
  v_phone_2 text;
  v_branch uuid;
  v_existing text;
  v_code text;
  v_email text;
begin
  if jsonb_typeof(p_row) <> 'object' then
    perform app.raise_error('HMT_DONG_SAI', 'Dòng không đúng định dạng.');
  end if;
  v_name := app.import_text(p_row ->> 'ho_ten');
  v_initial := app.import_initial(v_name);
  v_legacy := app.import_text(p_row ->> 'ma_cu');
  if v_legacy is null then
    perform app.raise_error('HMT_THIEU_MA_CU', 'Thiếu mã cũ.');
  end if;
  if v_name is null then
    perform app.raise_error('HMT_THIEU_HO_TEN', 'Thiếu họ tên.');
  end if;
  v_phone := app.import_phone(p_row ->> 'sdt', true);
  v_phone_2 := app.import_phone(p_row ->> 'sdt_2', false);
  -- Số thứ hai trùng số chính thì coi như không có.
  if v_phone_2 = v_phone then
    v_phone_2 := null;
  end if;
  -- Luật: cơ sở phải là mã cơ sở có thật.
  v_branch := app.import_branch(p_row ->> 'co_so');
  -- Email phụ huynh (mig 709, cột email không bắt buộc): chữ thường, đúng dạng như ràng buộc parent_email_format.
  v_email := lower(app.import_text(p_row ->> 'email'));
  if v_email is not null and v_email !~ '^[^@[:space:]]+@[^@[:space:]]+\.[^@[:space:]]+$' then
    perform app.raise_error('HMT_EMAIL_SAI', 'Email phụ huynh sai định dạng.');
  end if;

  -- Luật R-V2-30: trùng mã cũ thì bỏ qua.
  select code into v_existing from app.parent where legacy_ref = v_legacy order by created_at, id limit 1;
  if v_existing is not null then
    return jsonb_build_object('status', 'TRUNG', 'code', v_existing, 'initial', v_initial, 'message', 'Trùng mã cũ, đã có hồ sơ');
  end if;
  -- Luật R-V2-04: trùng SĐT (kể cả SĐT thứ hai) với hồ sơ có sẵn thì bỏ qua, không gộp.
  select p.code into v_existing from app.parent p
   where p.phone in (v_phone, coalesce(v_phone_2, v_phone)) or p.phone_2 in (v_phone, coalesce(v_phone_2, v_phone))
   order by (p.record_status = 'DANG_DUNG') desc, p.created_at, p.id limit 1;
  if v_existing is not null then
    return jsonb_build_object('status', 'TRUNG', 'code', v_existing, 'initial', v_initial, 'message', 'Trùng số điện thoại, đã có hồ sơ');
  end if;

  v_code := app.issue_person_code('PH');
  insert into app.parent (code, full_name, phone, phone_2, relative_name, address, branch_id, legacy_ref, email)
  values (v_code, v_name, v_phone, v_phone_2, app.import_text(p_row ->> 'ho_ten_2'), app.import_text(p_row ->> 'dia_chi'),
          v_branch, v_legacy, v_email);
  return jsonb_build_object('status', 'HOP_LE', 'code', v_code, 'initial', v_initial, 'message', null);
end;
$$;

create or replace function app.import_one_student(p_row jsonb)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_legacy text;
  v_name text;
  v_initial text;
  v_birth date;
  v_gender text;
  v_gender_in text;
  v_grade integer;
  v_phone text;
  v_branch uuid;
  v_parent uuid;
  v_existing text;
  v_code text;
  v_year integer;
  v_id uuid;
  v_linked integer;
  v_warnings jsonb := '[]'::jsonb;
begin
  if jsonb_typeof(p_row) <> 'object' then
    perform app.raise_error('HMT_DONG_SAI', 'Dòng không đúng định dạng.');
  end if;
  v_name := app.import_text(p_row ->> 'ho_ten');
  v_initial := app.import_initial(v_name);
  v_legacy := app.import_text(p_row ->> 'ma_cu');
  if v_legacy is null then
    perform app.raise_error('HMT_THIEU_MA_CU', 'Thiếu mã cũ.');
  end if;
  if v_name is null then
    perform app.raise_error('HMT_THIEU_HO_TEN', 'Thiếu họ tên.');
  end if;

  -- Luật R-V2-29: bắt buộc có năm sinh. Dạng yyyy-mm-dd, hoặc (anh chốt 08/12, 3.1 câu 4) chỉ năm yyyy: vẫn nạp, đánh dấu thiếu ngày sinh
  -- (birth_date trống, cảnh báo). Không ở tương lai, từ năm 1900.
  if app.import_text(p_row ->> 'ngay_sinh') is null then
    perform app.raise_error('HMT_NGAY_SINH_SAI', 'Thiếu ngày sinh (học sinh bắt buộc có năm sinh).');
  end if;
  if app.import_text(p_row ->> 'ngay_sinh') ~ '^[0-9]{4}$' then
    v_year := app.import_text(p_row ->> 'ngay_sinh')::integer;
    v_warnings := v_warnings || to_jsonb('Chỉ có năm sinh: thiếu ngày sinh, bổ sung sau ở hồ sơ học sinh.'::text);
  else
    if app.import_text(p_row ->> 'ngay_sinh') !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}$' then
      perform app.raise_error('HMT_NGAY_SINH_SAI', 'Ngày sinh cần dạng yyyy-mm-dd hoặc chỉ năm yyyy.');
    end if;
    begin
      v_birth := app.import_text(p_row ->> 'ngay_sinh')::date;
    exception when others then
      perform app.raise_error('HMT_NGAY_SINH_SAI', 'Ngày sinh không có thật.');
    end;
    if v_birth > current_date then
      perform app.raise_error('HMT_NGAY_SINH_SAI', 'Ngày sinh phải từ năm 1900 và không ở tương lai.');
    end if;
    v_year := extract(year from v_birth)::integer;
  end if;
  if v_year < 1900 or v_year > extract(year from current_date)::integer then -- allow-number: năm tối thiểu 1900 như ràng buộc cột birth_year
    perform app.raise_error('HMT_NGAY_SINH_SAI', 'Ngày sinh phải từ năm 1900 và không ở tương lai.');
  end if;

  -- Luật R-V2-29: khối là số nguyên 1 đến 12.
  if app.import_text(p_row ->> 'khoi') is null or app.import_text(p_row ->> 'khoi') !~ '^[0-9]{1,2}$' then
    perform app.raise_error('HMT_KHOI_SAI', 'Khối cần là số từ 1 đến 12.');
  end if;
  v_grade := app.import_text(p_row ->> 'khoi')::integer;
  if v_grade < 1 or v_grade > 12 then -- allow-number: khối 1 đến 12, như ràng buộc cột grade
    perform app.raise_error('HMT_KHOI_SAI', 'Khối cần là số từ 1 đến 12.');
  end if;

  -- Giới tính (không bắt buộc): Nam / Nữ.
  v_gender_in := app.import_text(p_row ->> 'gioi_tinh');
  if v_gender_in is not null then
    v_gender := case app.fold_text(v_gender_in) when 'nam' then 'NAM' when 'nu' then 'NU' else null end;
    if v_gender is null then
      perform app.raise_error('HMT_GIOI_TINH_SAI', 'Giới tính chỉ nhận Nam hoặc Nữ.');
    end if;
  end if;

  v_phone := app.import_phone(p_row ->> 'sdt_ph', true);
  v_branch := app.import_branch(p_row ->> 'co_so');

  -- Luật R-V2-30: trùng mã cũ thì bỏ qua, không ghi đè.
  select code into v_existing from app.student where legacy_ref = v_legacy order by created_at, id limit 1;
  if v_existing is not null then
    return jsonb_build_object('status', 'TRUNG', 'code', v_existing, 'initial', v_initial, 'message', 'Trùng mã cũ, đã có hồ sơ');
  end if;

  -- Luật: phụ huynh khớp theo SĐT (số chính hoặc số thứ hai); hồ sơ đã gộp thì lấy bản giữ lại. Không khớp: LOI, không tự tạo phụ huynh.
  select coalesce(p.merged_into_id, p.id) into v_parent from app.parent p
   where p.phone = v_phone or p.phone_2 = v_phone
   order by (p.record_status = 'DANG_DUNG') desc, p.created_at, p.id limit 1;
  if v_parent is null then
    perform app.raise_error('HMT_PHU_HUYNH_KHONG_KHOP', 'Không khớp phụ huynh nào theo số điện thoại; nạp phụ huynh trước.');
  end if;

  -- Luật R-CRM-27: cùng phụ huynh, tên chuẩn hoá và năm sinh với học sinh có sẵn thì bỏ qua.
  select s.code into v_existing from app.student s
   where s.parent_id = v_parent and app.normalize_person_name(s.full_name) = app.normalize_person_name(v_name)
     and s.birth_year = v_year
   order by (s.record_status = 'DANG_DUNG') desc, s.created_at, s.id limit 1;
  if v_existing is not null then
    return jsonb_build_object('status', 'TRUNG', 'code', v_existing, 'initial', v_initial, 'message', 'Trùng học sinh của phụ huynh này, đã có hồ sơ',
                              'warnings', v_warnings);
  end if;

  v_code := app.issue_person_code('HS');
  insert into app.student (code, parent_id, full_name, birth_date, birth_year, school, school_type, grade, gender, goal, branch_id, legacy_ref)
  values (v_code, v_parent, v_name, v_birth, v_year, app.import_text(p_row ->> 'truong'),
          app.import_text(p_row ->> 'loai_truong'), v_grade, v_gender, app.import_text(p_row ->> 'ghi_chu'), v_branch, v_legacy)
  returning id into v_id;
  -- Nối em trong danh sách em của cơ hội (nạp Cơ hội trước, mig 155: «nối ở lượt nạp Học sinh») với hồ sơ học sinh vừa tạo.
  v_linked := app.import_link_prospect_student(v_id);
  if v_linked > 0 then
    v_warnings := v_warnings || to_jsonb(format('Đã nối với %s em trong danh sách em của cơ hội.', v_linked));
  end if;
  return jsonb_build_object('status', 'HOP_LE', 'code', v_code, 'initial', v_initial, 'message', null, 'warnings', v_warnings);
end;
$$;

create or replace function app.add_opening_hours(p_enrollment_id uuid, p_hours numeric, p_source_ref text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  e app.enrollment;
begin
  select * into e from app.enrollment where id = p_enrollment_id;
  if e.id is null then
    perform app.raise_error('HMT_KHONG_TIM_THAY', 'Không tìm thấy ghi danh.');
  end if;
  if p_hours is null then
    return;
  end if;
  insert into app.hour_ledger (enrollment_id, branch_id, entry_type, hours, source_ref, entry_date)
  -- Ngày chốt số dư theo cơ sở của ghi danh (anh chốt 08/12, 3.1 câu 9; tham số ghi đè theo cơ sở từ mig 812).
  values (e.id, e.branch_id, 'DAU_KY', p_hours, p_source_ref, app.get_setting('opening_balance_date', e.branch_id)::date);
end;
$$;

create or replace function app.import_one_balance(p_row jsonb)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_ref text := app.import_txt(p_row, 'hoc_sinh_ma_cu');
  v_debt bigint := app.import_money(p_row, 'cong_no_phai_thu_dong');
  v_credit bigint := app.import_money(p_row, 'tien_thu_thua_dong');
  v_date date;
  st app.student;
  v_warnings jsonb := '[]'::jsonb;
begin
  if v_ref is null then
    perform app.raise_error('HMT_NAP_THIEU_COT', 'Thiếu giá trị cột hoc_sinh_ma_cu.');
  end if;
  select * into st from app.student where legacy_ref = v_ref order by created_at, id limit 1;
  if st.id is null then
    perform app.raise_error('HMT_NAP_HOC_SINH_CHUA_CO', 'Không tìm thấy học sinh theo hoc_sinh_ma_cu. Nạp tab Học sinh trước.');
  end if;
  -- Ngày chốt: cột ngay_chot, trống thì tham số theo cơ sở của học sinh (anh chốt 08/12). Tiền tính bằng ĐỒNG (script gom đã đổi từ nghìn đồng).
  v_date := coalesce(app.import_date(p_row, 'ngay_chot', false), app.get_setting('opening_balance_date', st.branch_id)::date);
  -- Luật R-V2-30: trùng thì bỏ qua, không ghi đè.
  if exists (select from app.customer_balance_entry where legacy_ref = v_ref) then
    return jsonb_build_object('status', 'TRUNG', 'code', null, 'message', null, 'warnings', '[]'::jsonb);
  end if;
  if v_debt = 0 and v_credit = 0 then
    return jsonb_build_object('status', 'HOP_LE', 'code', null, 'message', null,
                              'warnings', to_jsonb(array['Không có công nợ hay tiền thu thừa: không ghi dòng nào.']));
  end if;
  if v_debt > 0 and v_credit > 0 then
    v_warnings := v_warnings || to_jsonb('Vừa có công nợ vừa có tiền thu thừa: kiểm lại file nguồn kẻo cộng trùng.'::text);
  end if;
  -- Luật R-V2-32: công nợ đầu kỳ là số âm, tiền thu thừa là số dương.
  if v_debt > 0 then
    insert into app.customer_balance_entry (parent_id, student_id, branch_id, entry_type, amount, entry_date, source_ref, legacy_ref)
    values (st.parent_id, st.id, st.branch_id, 'DAU_KY_CONG_NO', -v_debt, v_date, 'NAP-' || to_char(now(), 'YYYYMMDD'), v_ref);
  end if;
  if v_credit > 0 then
    insert into app.customer_balance_entry (parent_id, student_id, branch_id, entry_type, amount, entry_date, source_ref, legacy_ref)
    values (st.parent_id, st.id, st.branch_id, 'DAU_KY_THU_THUA', v_credit, v_date, 'NAP-' || to_char(now(), 'YYYYMMDD'), v_ref);
  end if;
  return jsonb_build_object('status', 'HOP_LE', 'code', null, 'message', null, 'warnings', v_warnings);
end;
$$;

-- Nối em trong danh sách em của cơ hội với hồ sơ học sinh vừa nạp. Ai gọi: app.import_one_student (nội bộ).
-- Luật: em của cơ hội cùng phụ huynh, chưa gắn học sinh, tên chuẩn hoá trùng và năm sinh trùng (hoặc em chưa có năm sinh). Gắn thì xoá các ô
-- tạm của em (ràng buộc prospect_student_read_through: đã gắn học sinh thì đọc qua hồ sơ học sinh), như lúc duyệt đơn (mig 051).
-- Kết quả: số em đã nối.
create or replace function app.import_link_prospect_student(p_student_id uuid)
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
  st app.student;
  v_n integer;
begin
  select * into st from app.student where id = p_student_id;
  update app.prospect_student ps
     set student_id = st.id, full_name = null, birth_date = null, birth_year = null, school = null, self_rating = null, goal = null
    from app.opportunity o
   where ps.opportunity_id = o.id and o.parent_id = st.parent_id and ps.student_id is null
     and app.normalize_person_name(ps.full_name) = app.normalize_person_name(st.full_name)
     and (ps.birth_year is null or ps.birth_year = st.birth_year);
  get diagnostics v_n = row_count;
  return v_n;
end;
$$;

-- Ghi danh (thay bản 150). Luật (anh chốt 08/12, 3.1):
--   mã ghi danh cũ: cột ma_ghi_danh_cu nếu có (hai ghi danh của một em trong cùng lớp là hợp lệ, R-GIO-04), không thì hoc_sinh_ma_cu|ma_lop_cu như cũ;
--   «Đã xếp lớp» giữ DA_XEP_LOP và mở dòng xếp lớp (R-GD-05: lên Đang học khi có buổi Hoàn thành đầu tiên);
--   Bảo lưu: có cột bao_luu_den thì tạo bảo lưu đang chạy (R-GD-09) để Tiếp tục học, Gia hạn, tự hết hạn chạy luật thường;
--   em còn giờ ở lớp ĐÓNG (lớp không nạp, mig 812 HMT_NAP_LOP_DONG): nạp ghi danh Chờ xếp lớp, không có dòng xếp lớp.
create or replace function app.import_one_enrollment(p_row jsonb)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_student_ref text := app.import_txt(p_row, 'hoc_sinh_ma_cu');
  v_class_ref text := app.import_txt(p_row, 'ma_lop_cu');
  v_legacy text;
  v_existing text;
  st app.student;
  c app.class;
  v_closed boolean := false;
  v_status text;
  v_start date;
  v_planned numeric;
  v_studied numeric;
  v_remaining numeric;
  v_hours numeric;
  v_id uuid;
  v_code text;
  v_warnings jsonb := '[]'::jsonb;
begin
  if v_student_ref is null or v_class_ref is null then
    perform app.raise_error('HMT_NAP_THIEU_COT', 'Thiếu cột hoc_sinh_ma_cu hoặc ma_lop_cu.');
  end if;
  -- Luật R-GIO-04 (3.1): mã ghi danh cũ phân biệt hai ghi danh cùng em cùng lớp; trùng mã cũ thì bỏ qua (R-V2-30).
  v_legacy := coalesce(app.import_txt(p_row, 'ma_ghi_danh_cu'), v_student_ref || '|' || v_class_ref);
  select code into v_existing from app.enrollment where legacy_ref = v_legacy limit 1;
  if v_existing is not null then
    return jsonb_build_object('status', 'TRUNG', 'code', v_existing, 'message', null, 'warnings', '[]'::jsonb);
  end if;
  select * into st from app.student where legacy_ref = v_student_ref order by created_at, id limit 1;
  if st.id is null then
    perform app.raise_error('HMT_NAP_HOC_SINH_CHUA_CO', 'Không tìm thấy học sinh theo hoc_sinh_ma_cu. Nạp tab Học sinh trước.');
  end if;
  select * into c from app.class where legacy_ref = v_class_ref limit 1;
  if c.id is null then
    -- Lớp đóng không nạp (mig 812): lần nạp Lớp gần nhất của mã này báo HMT_NAP_LOP_DONG thì ghi danh về Chờ xếp lớp.
    select coalesce(x.error_code = 'HMT_NAP_LOP_DONG', false) into v_closed from app.import_row_result x
     where x.kind = 'LOP' and x.legacy_ref = v_class_ref order by x.created_at desc limit 1;
    if not coalesce(v_closed, false) then
      perform app.raise_error('HMT_NAP_LOP_CHUA_CO', 'Không tìm thấy lớp theo ma_lop_cu. Nạp tab Lớp trước.');
    end if;
  elsif st.branch_id is distinct from c.branch_id then
    perform app.raise_error('HMT_NAP_KHAC_CO_SO', 'Học sinh và lớp thuộc hai cơ sở khác nhau.');
  end if;
  v_status := app.import_enrollment_status(app.import_txt(p_row, 'tinh_trang_moi'));
  if v_status = 'CHO_XEP_LOP' and app.import_txt(p_row, 'tinh_trang_moi') is null then
    v_warnings := v_warnings || to_jsonb('Tình trạng trống: đặt Chờ xếp lớp.'::text);
  end if;
  if coalesce(v_closed, false) then
    v_status := 'CHO_XEP_LOP';
    v_warnings := v_warnings || to_jsonb('Lớp cũ đã đóng (không nạp): ghi danh nạp ở Chờ xếp lớp.'::text);
  end if;
  v_planned := app.import_num(p_row, 'gio_du_kien');
  v_studied := app.import_num(p_row, 'gio_da_hoc');
  v_remaining := app.import_num(p_row, 'gio_con_lai');
  -- Luật Q-253 (H6 mặc định): giờ còn lại không âm; học vượt giờ đã mua phải xử lý ở file nguồn trước khi nạp.
  if v_remaining < 0 then
    perform app.raise_error('HMT_NAP_GIO_AM', 'Giờ còn lại không được âm. Sửa số dư trong file nguồn rồi nạp lại.');
  end if;
  -- Luật R-V2-32: số dư giờ phải khớp dự kiến trừ đã học (sai lệch tối đa 0,01 giờ do làm tròn).
  if abs(v_remaining - (v_planned - v_studied)) > 0.01 then -- allow-number: sai số làm tròn của giờ học
    perform app.raise_error('HMT_NAP_GIO_LECH', 'Giờ còn lại phải bằng giờ dự kiến trừ giờ đã học.');
  end if;
  v_hours := app.import_num(p_row, 'thoi_luong_buoi');
  v_start := app.import_date(p_row, 'ngay_vao_lop', v_status in ('DANG_HOC', 'BAO_LUU'));
  v_code := app.issue_enrollment_code();
  insert into app.enrollment (code, student_id, parent_id, branch_id, subject_code, status_code, start_date, legacy_ref, delivery_mode_code)
  values (v_code, st.id, st.parent_id, st.branch_id, coalesce(c.subject_code, app.import_match_catalog('SUBJECT', coalesce(app.import_txt(p_row, 'mon'), ''))),
          v_status, v_start, v_legacy, c.delivery_mode_code)
  returning id into v_id;
  -- Đã xếp lớp, đang học, bảo lưu: có dòng xếp lớp đang mở. Đã xếp lớp chưa có ngày vào lớp thì lấy ngày chốt của cơ sở.
  if c.id is not null and v_status in ('DA_XEP_LOP', 'DANG_HOC', 'BAO_LUU') then
    insert into app.enrollment_class (enrollment_id, class_id, branch_id, start_date)
    values (v_id, c.id, c.branch_id, coalesce(v_start, app.get_setting('opening_balance_date', c.branch_id)::date));
  end if;
  if v_status = 'BAO_LUU' then
    v_warnings := v_warnings || app.import_enrollment_hold(v_id, p_row);
  end if;
  -- Dòng Số dư đầu kỳ, mỗi ghi danh một dòng (R-V2-33).
  perform app.add_opening_hours(v_id, v_remaining, 'NAP-' || to_char(now(), 'YYYYMMDD'));
  insert into app.legacy_enrollment_check (enrollment_id, branch_id, class_id, student_id, student_legacy_ref, class_legacy_ref, session_hours,
                                           studied_before_hours, planned_hours, studied_hours, remaining_hours, source_tab, source_row)
  values (v_id, st.branch_id, c.id, st.id, v_student_ref, v_class_ref, v_hours, coalesce(app.import_num(p_row, 'gio_da_hoc_cu', false), 0),
          v_planned, v_studied, v_remaining, app.import_txt(p_row, 'nguon_tab'), nullif(app.import_txt(p_row, 'nguon_dong'), '')::integer);
  return jsonb_build_object('status', 'HOP_LE', 'code', v_code, 'message', null, 'warnings', v_warnings, 'enrollment_id', v_id);
end;
$$;

-- Tình trạng ghi danh từ chữ cũ. Luật: trống thì Chờ xếp lớp; theo danh mục ENROLLMENT_STATUS (tên hoặc mã); «Đã xếp lớp» là DA_XEP_LOP (R-GD-05).
create or replace function app.import_enrollment_status(p_text text)
returns text
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_status text;
begin
  if p_text is null then
    return 'CHO_XEP_LOP';
  end if;
  v_status := app.import_match_catalog('ENROLLMENT_STATUS', p_text);
  if v_status is null then
    perform app.raise_error('HMT_NAP_TINH_TRANG_SAI', 'Cột tinh_trang_moi không đúng tình trạng ghi danh trong danh mục (ví dụ Đang học).');
  end if;
  return v_status;
end;
$$;

-- Bảo lưu của ghi danh nạp (R-GD-09). Cột bao_luu_den (yyyy-mm-dd) bắt buộc để có bảo lưu đang chạy; ngày bắt đầu: bao_luu_tu, trống thì ngày chốt.
-- Thiếu bao_luu_den: không tạo, trả cảnh báo (Admin lập phiếu bảo lưu tay). Lý do: KHAC, ghi chú «Nạp dữ liệu cũ». Kết quả: mảng cảnh báo.
create or replace function app.import_enrollment_hold(p_enrollment_id uuid, p_row jsonb)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  e app.enrollment;
  v_end date := app.import_date(p_row, 'bao_luu_den', false);
  v_from date;
  v_months integer;
begin
  select * into e from app.enrollment where id = p_enrollment_id;
  if v_end is null then
    return jsonb_build_array('Bảo lưu chưa có hạn (cột bao_luu_den): lập phiếu bảo lưu tay để có hạn, Tiếp tục học, Gia hạn.');
  end if;
  v_from := coalesce(app.import_date(p_row, 'bao_luu_tu', false), app.get_setting('opening_balance_date', e.branch_id)::date);
  if v_end <= v_from then
    perform app.raise_error('HMT_NAP_NGAY_SAI', 'Cột bao_luu_den phải sau ngày bắt đầu bảo lưu.');
  end if;
  -- Số tháng (làm tròn lên, ít nhất 1) chỉ để hiển thị; hạn thật là end_date.
  v_months := greatest(1, (extract(year from age(v_end, v_from)) * 12 + extract(month from age(v_end, v_from)) -- allow-number: 12 tháng một năm
                          + case when extract(day from age(v_end, v_from)) > 0 then 1 else 0 end)::integer);
  insert into app.enrollment_hold (enrollment_id, student_id, branch_id, kind_code, months, start_date, end_date, return_status_code,
                                   reason_code, note, status_code, approved_by, approved_at)
  values (e.id, e.student_id, e.branch_id, 'MOI', v_months, v_from, v_end, 'DANG_HOC', 'KHAC', 'Nạp dữ liệu cũ', 'DANG_BAO_LUU', auth.uid(), now());
  return '[]'::jsonb;
end;
$$;

revoke execute on function app.import_link_prospect_student(uuid), app.import_enrollment_status(text), app.import_enrollment_hold(uuid, jsonb)
  from public, anon, authenticated;

select set_config('hmt.migration', '', false);
