-- Migration 952 (Q-124, anh Trường chốt 22/12 qua Chat 15:25, sau #1618 mig 946): nạp học sinh thôi ghi khối; đối soát khối theo khối tính.
-- Sau mig 950 khối của học sinh tính từ năm sinh (app.student_grade); cột app.student.grade không còn hàm đọc nào dùng.
--   (1) app.import_one_student (bản mig 946, bản mới nhất theo grep -i): cột khoi không bắt buộc, không lưu. Có ghi thì vẫn kiểm số 1..12
--       (HMT_KHOI_SAI); khác khối tính từ năm sinh thì cảnh báo dòng, vẫn nạp. Năm sinh vẫn bắt buộc như cũ (khối luôn tính được).
--   (2) app.legacy_fp_hoc_sinh (bản mig 935): trường khoi của mã băm đối soát lấy khối tính từ năm sinh, không lấy cột cũ; lệch nghĩa là
--       khối trong file khác khối tính (em học sớm/muộn tuổi hoặc năm sinh sai).
-- Giao diện: mẫu nạp Học sinh bỏ khoi khỏi cột bắt buộc.
-- Chỉ mục: không thêm.

select set_config('hmt.migration', 'on', false);

-- (1)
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

  -- Luật R-V2-29, sửa theo Q-124 (mig 952): khối tính từ năm sinh nên cột khoi không bắt buộc và không lưu.
  -- Có ghi thì vẫn phải là số 1 đến 12; khác khối tính từ năm sinh thì cảnh báo (em học sớm/muộn tuổi hoặc năm sinh sai).
  if app.import_text(p_row ->> 'khoi') is not null then
    if app.import_text(p_row ->> 'khoi') !~ '^[0-9]{1,2}$' then
      perform app.raise_error('HMT_KHOI_SAI', 'Khối cần là số từ 1 đến 12.');
    end if;
    v_grade := app.import_text(p_row ->> 'khoi')::integer;
    if v_grade < 1 or v_grade > 12 then -- allow-number: khối 1 đến 12, như ràng buộc cột grade
      perform app.raise_error('HMT_KHOI_SAI', 'Khối cần là số từ 1 đến 12.');
    end if;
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
  -- Mig 952: khối trong file khác khối tính từ năm sinh thì cảnh báo, vẫn nạp (khối hiện ra là khối tính).
  if v_grade is not null and app.student_grade(v_year, v_branch) is distinct from v_grade::smallint then
    v_warnings := v_warnings || to_jsonb(format('Khối trong file (%s) khác khối tính từ năm sinh (%s); hệ thống dùng khối tính từ năm sinh.',
                                                v_grade, coalesce(app.student_grade(v_year, v_branch)::text, 'không có')));
  end if;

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
          app.import_text(p_row ->> 'loai_truong'), null, v_gender, app.import_text(p_row ->> 'ghi_chu'), v_branch, v_legacy)
  returning id into v_id;
  -- Nối em trong danh sách em của cơ hội (nạp Cơ hội trước, mig 155: «nối ở lượt nạp Học sinh») với hồ sơ học sinh vừa tạo.
  v_linked := app.import_link_prospect_student(v_id);
  if v_linked > 0 then
    v_warnings := v_warnings || to_jsonb(format('Đã nối với %s em trong danh sách em của cơ hội.', v_linked));
  end if;
  return jsonb_build_object('status', 'HOP_LE', 'code', v_code, 'initial', v_initial, 'message', null, 'warnings', v_warnings);
end;
$$;

-- (2)
create or replace function app.legacy_fp_hoc_sinh(p_branch uuid, p_salt text, p_after text, p_limit integer)
returns table (ref text, h jsonb)
language sql
stable
set search_path = ''
as $$
  select s.k, jsonb_build_object(
           'ho_ten', app.legacy_hset(p_salt, 'ho_ten', 'ten', array[s.full_name]),
           'nam_sinh', app.legacy_hset(p_salt, 'nam_sinh', 'nam', array[s.birth_year::text]),
           'khoi', app.legacy_hset(p_salt, 'khoi', 'so', array[app.student_grade(s.birth_year, s.branch_id)::text]),
           'sdt_ph', app.legacy_hset(p_salt, 'sdt_ph', 'sdt', array[p.phone, p.phone_2]),
           'ten_ph', app.legacy_hset(p_salt, 'ten_ph', 'ten', array[p.full_name]),
           'co_so', app.legacy_hset(p_salt, 'co_so', 'chu', array[b.code, b.name]))
    from (select x.*, app.legacy_hash(p_salt, 'ref', x.legacy_ref) k from app.student x
           where x.branch_id = p_branch and x.legacy_ref is not null
             and (p_after is null or app.legacy_hash(p_salt, 'ref', x.legacy_ref) > p_after)
           order by k limit p_limit) s
    join app.branch b on b.id = s.branch_id
    left join app.parent p on p.id = s.parent_id
   order by s.k
$$;

select set_config('hmt.migration', '', false);
