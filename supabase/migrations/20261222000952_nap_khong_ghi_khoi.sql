-- Migration 952 (Q-124, anh Trường chốt 22/12 qua Chat 15:25, sau #1618 mig 946): nạp học sinh thôi ghi khối; đối soát khối theo khối tính.
-- Sau mig 950 khối của học sinh tính từ năm sinh (app.student_grade). Còn một hàm đọc cột app.student.grade mà mig 950 chưa đổi:
-- nạp doanh số lịch sử (mục 3).
--   (1) app.import_one_student (bản mig 946, bản mới nhất theo grep -i): cột khoi không bắt buộc, không lưu. Có ghi thì vẫn kiểm số 1..12
--       (HMT_KHOI_SAI); khác khối tính từ năm sinh thì cảnh báo dòng, vẫn nạp. Năm sinh vẫn bắt buộc như cũ (khối luôn tính được).
--   (2) app.legacy_fp_hoc_sinh (bản mig 935): trường khoi của mã băm đối soát lấy khối tính từ năm sinh, không lấy cột cũ; lệch nghĩa là
--       khối trong file khác khối tính (em học sớm/muộn tuổi hoặc năm sinh sai).
--   (3) app.import_legacy_revenue_one (bản mig 942): file không có khối thì chụp khối tính từ năm sinh, không đọc cột cũ.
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


-- (3) app.import_legacy_revenue_one (bản mig 942, bản mới nhất theo grep -i): dòng doanh số lịch sử không có cột khoi thì chụp khối
--     tính từ năm sinh của em. Trước đây đọc student.grade, mà (1) thôi ghi cột này nên dòng nạp sau sẽ mất khối. Chỉ đổi chỗ khối.
create or replace function app.import_legacy_revenue_one(p_row jsonb, p_dry boolean)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_ref text := app.import_txt(p_row, 'ma_dong_cu');
  v_branch_code text := app.import_txt(p_row, 'co_so');
  v_student_ref text := app.import_txt(p_row, 'hoc_sinh_ma_cu');
  v_kind text := upper(app.import_txt(p_row, 'loai'));
  v_subject text := app.import_txt(p_row, 'mon');
  v_grade text := app.import_txt(p_row, 'khoi');
  v_day date;
  v_cutoff date;
  v_money numeric;
  v_branch uuid;
  st app.student;
  v_matches integer;
  v_warnings jsonb := '[]'::jsonb;
  r app.legacy_revenue;
begin
  -- Luật mã dòng cũ: bắt buộc, là khoá chạy lại.
  if v_ref is null or v_branch_code is null or v_student_ref is null or v_kind is null then
    perform app.raise_error('HMT_NAP_THIEU_COT', 'Thiếu một trong các cột ma_dong_cu, co_so, hoc_sinh_ma_cu, loai.');
  end if;
  -- Luật loại: Mới hoặc Tái tục (cột Loại HS của tab Lộ trình; tab Tái phí luôn Tái tục).
  if v_kind not in ('MOI', 'TAI_TUC') then
    perform app.raise_error('HMT_NAP_LOAI_SAI', 'Cột loai phải là MOI hoặc TAI_TUC.');
  end if;
  -- Luật ngày: ngày làm lộ trình / ngày lên, dạng yyyy-mm-dd.
  v_day := app.import_date(p_row, 'ngay');
  -- Luật số tiền: đồng nguyên, lớn hơn 0 (dòng 0 đồng không phải doanh số).
  v_money := app.import_num(p_row, 'so_tien_dong');
  if v_money <> trunc(v_money) or v_money <= 0 then
    perform app.raise_error('HMT_NAP_TIEN_SAI', 'Cột so_tien_dong phải là số tiền đồng nguyên, lớn hơn 0.');
  end if;
  -- Luật cơ sở: mã cơ sở có thật.
  select id into v_branch from app.branch where code = v_branch_code;
  if v_branch is null then
    perform app.raise_error('HMT_NAP_CO_SO_SAI', 'Không có cơ sở theo cột co_so.');
  end if;
  -- Luật phạm vi: quản trị chỉ có quyền ở cơ sở của mình thì chỉ nạp cho cơ sở đó.
  if app.permission_scope('ADMIN', 'TAO') = 'CO_SO' and not (v_branch = any (app.my_branch_ids()::uuid[])) then
    perform app.raise_error('HMT_NAP_NGOAI_CO_SO', 'Chỉ nạp được doanh số lịch sử của cơ sở mình.');
  end if;
  -- Luật ngày cắt (Chat 12:04): chỉ nhận ngày trước ngày cắt của cơ sở (tham số bc_legacy_cutoff).
  v_cutoff := app.get_setting('bc_legacy_cutoff', v_branch)::date;
  if v_day >= v_cutoff then
    perform app.raise_error('HMT_NAP_SAU_NGAY_CAT',
      format('Ngày %s không trước ngày cắt doanh số lịch sử của cơ sở (%s): doanh số từ ngày cắt lấy từ đơn trên hệ thống.',
             to_char(v_day, 'DD/MM/YYYY'), to_char(v_cutoff, 'DD/MM/YYYY')));
  end if;
  -- Luật học sinh: khớp mã cũ đã nạp ở đúng cơ sở của dòng trước (mã cũ có thể trùng giữa các cơ sở).
  select * into st from app.student where legacy_ref = v_student_ref and branch_id = v_branch order by created_at, id limit 1;
  -- Luật mig 942 (Chat 14:00): không có ở cơ sở của dòng thì nhận học sinh đang thuộc cơ sở khác (em chuyển cơ sở), khi mã cũ chỉ khớp
  --   MỘT học sinh. Doanh số vẫn ghi cho cơ sở của dòng (cột co_so), không đổi cơ sở của học sinh; trả cảnh báo HS_CO_SO_KHAC.
  if st.id is null then
    select count(*) into v_matches from app.student where legacy_ref = v_student_ref;
    if v_matches > 1 then
      perform app.raise_error('HMT_NAP_HS_TRUNG_MA_CO_SO_KHAC',
        'Mã học sinh cũ (hoc_sinh_ma_cu) khớp nhiều học sinh ở các cơ sở khác: không biết gắn em nào.');
    end if;
    select * into st from app.student where legacy_ref = v_student_ref;
    if st.id is null then
      perform app.raise_error('HMT_NAP_HOC_SINH_CHUA_CO', 'Không tìm thấy học sinh theo hoc_sinh_ma_cu. Nạp tab Học sinh trước.');
    end if;
    v_warnings := v_warnings || jsonb_build_array(jsonb_build_object('code', 'HS_CO_SO_KHAC',
      'message', format('Học sinh đang thuộc cơ sở %s; doanh số ghi cho cơ sở %s, không đổi cơ sở của học sinh.',
                        (select b.code from app.branch b where b.id = st.branch_id), v_branch_code)));
  end if;
  -- Luật môn (tuỳ chọn): mã môn trong danh mục.
  if v_subject is not null and not exists (select from app.catalog_item i where i.catalog_code = 'SUBJECT' and i.code = v_subject) then
    perform app.raise_error('HMT_NAP_MON_SAI', 'Cột mon không có trong danh mục Môn.');
  end if;
  -- Luật khối: cột khoi (số khối) nếu có, không thì khối của học sinh lúc nạp; mã khối hai chữ số như mig 931.
  v_grade := case when v_grade is not null then 'K' || lpad(v_grade, 2, '0') -- allow-number: độ rộng 2 chữ số của mã khối
                  -- Mig 952: file không có khối thì chụp khối tính từ năm sinh của em (app.student_grade), không đọc cột student.grade cũ.
                  when app.student_grade(st.birth_year, st.branch_id) is not null
                    then 'K' || lpad(app.student_grade(st.birth_year, st.branch_id)::text, 2, '0') end; -- allow-number: độ rộng 2 chữ số của mã khối
  if v_grade is not null and not exists (select from app.catalog_item i where i.catalog_code = 'PRODUCT_GRADE' and i.code = v_grade) then
    perform app.raise_error('HMT_NAP_KHOI_SAI', 'Cột khoi không có trong danh mục Khối.');
  end if;

  -- Luật chạy lại: cùng mã dòng cũ thì không thêm dòng; số giống hệt → GIU, khác → DOI (sửa file nguồn rồi nạp lại).
  select * into r from app.legacy_revenue where legacy_ref = v_ref;
  if r.id is not null then
    -- Luật (Chat 12:26): mã dòng cũ đã có ở cơ sở khác thì không cập nhật (không kéo dòng của cơ sở khác về cơ sở của dòng mới).
    if r.branch_id <> v_branch then
      perform app.raise_error('HMT_NAP_TRUNG_MA_CO_SO_KHAC', 'Mã dòng cũ (ma_dong_cu) đã nạp cho cơ sở khác: không sửa được từ dòng này.');
    end if;
    if r.branch_id = v_branch and r.student_id = st.id and r.revenue_on = v_day and r.amount = v_money::bigint
       and r.sale_kind = v_kind and r.subject_code is not distinct from v_subject and r.grade_code is not distinct from v_grade then
      return jsonb_build_object('status', 'GIU', 'amount', r.amount, 'warnings', v_warnings);
    end if;
    if not p_dry then
      update app.legacy_revenue
         set branch_id = v_branch, student_id = st.id, revenue_on = v_day, amount = v_money::bigint, sale_kind = v_kind,
             subject_code = v_subject, grade_code = v_grade
       where id = r.id;
    end if;
    return jsonb_build_object('status', 'DOI', 'amount', v_money::bigint, 'warnings', v_warnings);
  end if;
  if not p_dry then
    insert into app.legacy_revenue (legacy_ref, branch_id, student_id, revenue_on, amount, sale_kind, subject_code, grade_code)
    values (v_ref, v_branch, st.id, v_day, v_money::bigint, v_kind, v_subject, v_grade);
  end if;
  return jsonb_build_object('status', 'TAO', 'amount', v_money::bigint, 'warnings', v_warnings);
end;
$$;
revoke execute on function app.import_legacy_revenue_one(jsonb, boolean) from public, anon, authenticated;

select set_config('hmt.migration', '', false);
