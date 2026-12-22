-- Mig 942 (Chat 14:00 22/12, mức CAO, Q-116 (b)): nạp doanh số lịch sử nhận học sinh đang thuộc CƠ SỞ KHÁC với cột co_so của dòng
--   (17 dòng HMT_NAP_KHAC_CO_SO của Migrate: em chuyển cơ sở, doanh số phát sinh ở cơ sở cũ).
-- Làm gì: định nghĩa lại app.import_legacy_revenue_one (mig 934). Chỉ đổi luật tìm học sinh và thêm cảnh báo; phần còn lại giữ nguyên.
-- Ai gọi: như mig 934 (app.import_legacy_revenue, chỉ Quản trị ADMIN · Tạo).
-- Luật:
--   L1 tìm học sinh theo hoc_sinh_ma_cu ở cơ sở của dòng trước; không có thì tìm ở mọi cơ sở. Mã cũ khớp đúng một học sinh thì nhận,
--      khớp nhiều học sinh (mã cũ trùng giữa các cơ sở) thì báo lỗi HMT_NAP_HS_TRUNG_MA_CO_SO_KHAC, không đoán.
--   L2 doanh số ghi branch_id = cơ sở của dòng (cột co_so), KHÔNG đổi cơ sở của học sinh. Kết quả dòng có warnings
--      [{code HS_CO_SO_KHAC, message}] để người nạp thấy.
--   L3 phạm vi: người nạp vẫn phải có phạm vi cơ sở của DÒNG (HMT_NAP_NGOAI_CO_SO, như mig 934); không xét cơ sở của học sinh.
--   L4 chạy lại theo ma_dong_cu như mig 934: cùng số GIU (vẫn kèm cảnh báo), khác DOI, không nhân đôi.
-- Báo cáo đọc legacy_revenue (đã tra, không phải sửa): app.bckd_orders, app.bckd_lines, app.bckd_new_students (M01 doanh số, M02 HS mới,
--   M03, 12 tháng) đều lọc và gom theo lr.branch_id = cơ sở của dòng doanh số, không join student.branch_id. HS mới của em chuyển cơ sở
--   tính cho cơ sở của dòng. Bảng nhân viên (mig 925) bỏ dòng không có nhân viên (dòng lịch sử staff null) như cũ; app.bckd_hs_new
--   (tỉ lệ chốt sau test) không cộng dòng lịch sử. RLS legacy_revenue theo branch_id của dòng (mig 934).
-- Chỉ mục: không thêm (student(legacy_ref) có sẵn từ apply_standard).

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
                  when st.grade is not null then 'K' || lpad(st.grade::text, 2, '0') end; -- allow-number: độ rộng 2 chữ số của mã khối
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
