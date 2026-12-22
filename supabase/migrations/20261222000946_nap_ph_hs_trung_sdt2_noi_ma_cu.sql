-- Mig 946 (Chat 14:34 22/12, mức CAO): sửa hai hàm nạp theo lỗi Migrate tìm ra 14:32 (phụ huynh CS5, CS2 thiếu, học sinh mất êm).
-- Làm gì: định nghĩa lại app.import_one_parent và app.import_one_student (bản mới nhất trên main: mig 813). Phần khác giữ nguyên.
-- Ai gọi: app.import_records (PHU_HUYNH, HOC_SINH; chỉ Quản trị ADMIN · Tạo), như cũ.
-- Luật:
--   P1 (sửa R-V2-04) phụ huynh chỉ TRÙNG khi SĐT 1 của dòng đã có ở hồ sơ có sẵn (cột phone hoặc phone_2 của hồ sơ đó).
--      Trước đây SĐT 2 của dòng trùng hồ sơ khác cũng bị coi là trùng, không tạo phụ huynh SĐT 1, không báo lỗi (11 PH CS5, 3 PH CS2),
--      kéo theo học sinh Hoãn vì không khớp phụ huynh theo SĐT 1.
--   P2 SĐT 2 trùng hồ sơ khác thì vẫn tạo phụ huynh, cảnh báo «[SDT_2_TRUNG_HO_SO_KHAC]» để người xem gộp sau.
--   H1 học sinh tìm phụ huynh theo SĐT: ưu tiên hồ sơ có số chính đúng SĐT, rồi mới đến hồ sơ chỉ có số thứ hai trùng.
--   H2 (sửa R-CRM-27) trùng «cùng phụ huynh + tên + năm sinh» với hồ sơ có sẵn: hồ sơ chưa có mã cũ thì gắn mã cũ của dòng và báo
--      «[NOI_HO_SO]» (trước đây bỏ mã cũ, ghi danh và doanh số sau đó không tìm ra em); hồ sơ đã có mã cũ khác thì LỖI
--      HMT_NAP_HS_TRUNG_MA_CU_KHAC, không coi là trùng êm.
--   C  mọi dòng không tạo mới nằm trong kết quả trả về (rows) kèm câu lý do (Trùng mã cũ / Trùng SĐT 1 / Nối hồ sơ) hoặc mã lỗi.
-- Chỉ mục: không thêm (parent(phone), parent(phone_2), student(legacy_ref), student(parent_id) có sẵn).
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
  v_other text;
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
  -- Luật R-V2-04 (sửa mig 946): chỉ coi TRÙNG khi SĐT 1 của dòng đã có ở hồ sơ có sẵn (số chính hoặc số thứ hai của hồ sơ đó).
  select p.code into v_existing from app.parent p
   where p.phone = v_phone or p.phone_2 = v_phone
   order by (p.record_status = 'DANG_DUNG') desc, p.created_at, p.id limit 1;
  if v_existing is not null then
    return jsonb_build_object('status', 'TRUNG', 'code', v_existing, 'initial', v_initial,
                              'message', 'Trùng số điện thoại 1 với hồ sơ có sẵn, không tạo mới');
  end if;
  -- Luật mig 946: SĐT 2 trùng hồ sơ khác thì VẪN tạo phụ huynh (không gộp ngầm), kèm cảnh báo để người xem gộp sau.
  if v_phone_2 is not null then
    select p.code into v_other from app.parent p
     where p.phone = v_phone_2 or p.phone_2 = v_phone_2
     order by (p.record_status = 'DANG_DUNG') desc, p.created_at, p.id limit 1;
    if v_other is not null then
      v_warnings := v_warnings || to_jsonb(format(
        'Số điện thoại 2 trùng hồ sơ phụ huynh %s có sẵn: vẫn tạo phụ huynh mới, xem gộp sau [SDT_2_TRUNG_HO_SO_KHAC].', v_other));
    end if;
  end if;

  v_code := app.issue_person_code('PH');
  insert into app.parent (code, full_name, phone, phone_2, relative_name, address, branch_id, legacy_ref, email)
  values (v_code, v_name, v_phone, v_phone_2, app.import_text(p_row ->> 'ho_ten_2'), app.import_text(p_row ->> 'dia_chi'),
          v_branch, v_legacy, v_email);
  return jsonb_build_object('status', 'HOP_LE', 'code', v_code, 'initial', v_initial, 'message', null, 'warnings', v_warnings);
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
  st app.student;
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
  -- Mig 946: phụ huynh có số chính đúng SĐT được ưu tiên hơn phụ huynh chỉ có số thứ hai trùng (nay có thể cùng tồn tại).
  select coalesce(p.merged_into_id, p.id) into v_parent from app.parent p
   where p.phone = v_phone or p.phone_2 = v_phone
   order by (p.phone = v_phone) desc, (p.record_status = 'DANG_DUNG') desc, p.created_at, p.id limit 1;
  if v_parent is null then
    perform app.raise_error('HMT_PHU_HUYNH_KHONG_KHOP', 'Không khớp phụ huynh nào theo số điện thoại; nạp phụ huynh trước.');
  end if;

  -- Luật R-CRM-27: cùng phụ huynh, tên chuẩn hoá và năm sinh với học sinh có sẵn thì không tạo hồ sơ mới.
  select s.* into st from app.student s
   where s.parent_id = v_parent and app.normalize_person_name(s.full_name) = app.normalize_person_name(v_name)
     and s.birth_year = v_year
   order by (s.record_status = 'DANG_DUNG') desc, s.created_at, s.id limit 1;
  if st.id is not null then
    -- Luật mig 946: hồ sơ có sẵn mang mã cũ KHÁC thì là LỖI rõ ràng (hai mã cũ cho một em), không coi là trùng êm.
    if st.legacy_ref is not null then
      perform app.raise_error('HMT_NAP_HS_TRUNG_MA_CU_KHAC', format(
        'Trùng học sinh %s (cùng phụ huynh, tên, năm sinh) nhưng hồ sơ đó mang mã cũ khác: kiểm hai dòng trong file cũ.', st.code));
    end if;
    -- Luật mig 946: hồ sơ có sẵn chưa có mã cũ (ví dụ em tạo từ cơ hội) thì gắn mã cũ của dòng, để ghi danh, doanh số tìm ra em.
    update app.student set legacy_ref = v_legacy where id = st.id;
    return jsonb_build_object('status', 'TRUNG', 'code', st.code, 'initial', v_initial,
                              'message', 'Đã có hồ sơ cùng phụ huynh, tên, năm sinh: gắn mã cũ của dòng vào hồ sơ đó',
                              'warnings', v_warnings || to_jsonb(format(
                                'Nối mã cũ vào hồ sơ học sinh %s có sẵn [NOI_HO_SO].', st.code)));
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
revoke execute on function app.import_one_parent(jsonb), app.import_one_student(jsonb) from public, anon, authenticated;
