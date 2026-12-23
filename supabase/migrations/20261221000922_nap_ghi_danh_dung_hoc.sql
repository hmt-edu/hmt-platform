-- Migration 922 (Code E, 21/12/2026, thẻ 16.4 PR A + D, Chat chốt 22:11): nạp ghi danh «Dừng» kèm phiếu dừng học; đối soát thêm hai chỉ số.
-- Trước đây ghi danh nạp ở «Dừng» không có phiếu dừng (app.enrollment_stop): vẫn cộng giờ còn lại, vẫn sinh đơn đầu kỳ, báo cáo (mig 918) không đếm là dừng.
-- Luật (Chat chốt 22:11):
--   - Dòng Ghi danh tinh_trang_moi = Dừng nhận cột ngay_dung (yyyy-mm-dd, BẮT BUỘC) và ly_do_dung (danh mục Lý do dừng học; trống: «Lý do khác» kèm cảnh báo).
--   - Tạo phiếu dừng đã duyệt (ghi chú «Nạp dữ liệu cũ»), số liệu tiền, giờ của phiếu bằng 0; ngày dừng lưu ở cột mới enrollment_stop.legacy_stop_date.
--   - Ghi danh Dừng KHÔNG sinh đơn đầu kỳ; giờ còn lại ghi sổ = 0. File còn giờ hoặc học phí dư > 0: dòng vẫn nạp, cảnh báo «Cần xem» (không tự xử tiền).
--   - Đối soát tab DOI_SOAT thêm so_ghi_danh_dung, so_ghi_danh_bao_luu (ghi danh có mã cũ theo tình trạng).
-- Không đổi quyền (hàm nạp chỉ Admin qua app.import_training_records). Chỉ mục: không thêm (đếm đối soát lọc enrollment theo (branch_id, status_code):
-- enrollment_branch_status_idx đã có; phiếu dừng tra theo enrollment_id: enrollment_stop_enrollment_idx đã có).
select set_config('hmt.migration', 'on', false);

alter table app.enrollment_stop add column legacy_stop_date date;
comment on column app.enrollment_stop.legacy_stop_date is 'Ngày dừng học ở hệ thống cũ (chỉ phiếu nạp từ dữ liệu cũ, mig 922). Phiếu tạo trong hệ thống để trống.';

-- ---------------------------------------------------------------------------
-- app.import_enrollment_stop_check(dòng): kiểm cột dừng học của một dòng Ghi danh «Dừng» (nội bộ, hàm nạp gọi trước khi ghi).
-- Kết quả: {stop_date, reason_code, warnings}. Lỗi: HMT_NAP_THIEU_COT, HMT_NAP_NGAY_SAI (ngày dừng), HMT_NAP_LY_DO_DUNG_SAI.
-- ---------------------------------------------------------------------------
create or replace function app.import_enrollment_stop_check(p_row jsonb)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_date date;
  v_reason_text text := app.import_txt(p_row, 'ly_do_dung');
  v_reason text;
  v_warnings jsonb := '[]'::jsonb;
begin
  -- Luật 922: ngày dừng bắt buộc, đúng dạng yyyy-mm-dd.
  v_date := app.import_date(p_row, 'ngay_dung', true);
  -- Luật 922: ngày dừng không trước ngày vào lớp (nếu file có ngày vào lớp).
  if app.import_date(p_row, 'ngay_vao_lop', false) > v_date then
    perform app.raise_error('HMT_NAP_NGAY_SAI', 'Cột ngay_dung không được trước ngày vào lớp.');
  end if;
  -- Luật 922: lý do theo danh mục Lý do dừng học; trống thì «Lý do khác» và cảnh báo.
  if v_reason_text is null then
    v_reason := 'KHAC';
    v_warnings := v_warnings || to_jsonb('Thiếu lý do dừng (ly_do_dung): ghi «Lý do khác».'::text);
  else
    v_reason := app.import_match_catalog('STOP_REASON', v_reason_text);
    if v_reason is null then
      perform app.raise_error('HMT_NAP_LY_DO_DUNG_SAI', 'Cột ly_do_dung không có trong danh mục Lý do dừng học.');
    end if;
  end if;
  return jsonb_build_object('stop_date', v_date, 'reason_code', v_reason, 'warnings', v_warnings);
end;
$$;

-- ---------------------------------------------------------------------------
-- app.import_enrollment_stop_create(ghi danh, kết quả kiểm): tạo phiếu dừng ĐÃ DUYỆT cho ghi danh nạp ở «Dừng» (nội bộ).
-- Số liệu tiền, giờ bằng 0 (không tự xử tiền, Chat chốt 22:11); không người duyệt (dữ liệu cũ, không qua luồng duyệt R-V2-24).
-- ---------------------------------------------------------------------------
create or replace function app.import_enrollment_stop_create(p_enrollment_id uuid, p_stop jsonb)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  insert into app.enrollment_stop (enrollment_id, student_id, parent_id, branch_id, reason_code, note,
                                   hours_left, hours_paid_left, hours_cancelled, unit_price_net, balance_amount, status_code, legacy_stop_date)
  select e.id, e.student_id, e.parent_id, e.branch_id, p_stop ->> 'reason_code', 'Nạp dữ liệu cũ',
         0, 0, 0, 0, 0, 'DA_DUYET', (p_stop ->> 'stop_date')::date
    from app.enrollment e
   where e.id = p_enrollment_id;
end;
$$;
revoke execute on function app.import_enrollment_stop_check(jsonb), app.import_enrollment_stop_create(uuid, jsonb) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- app.import_one_enrollment: bản mig 821 + luật ghi danh «Dừng» (922). Phần còn lại giữ nguyên.
-- ---------------------------------------------------------------------------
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
  v_amount bigint;
  v_money numeric;
  v_stop jsonb;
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
  -- 922: ghi danh «Dừng»: kiểm ngày dừng, lý do trước khi ghi gì (app.import_enrollment_stop_check).
  if v_status = 'DUNG' then
    v_stop := app.import_enrollment_stop_check(p_row);
    v_warnings := v_warnings || (v_stop -> 'warnings');
  end if;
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
  -- Luật đơn đầu kỳ (anh chốt 23:49): cột học phí còn dư BẮT BUỘC, số đồng không âm; thiếu thì dòng Lỗi (không có đường nhập tay).
  -- Tiền còn lại không gộp vào thu thừa của Số dư.
  if app.import_txt(p_row, 'hoc_phi_con_du_dong') is null then
    perform app.raise_error('HMT_NAP_THIEU_COT', 'Thiếu giá trị cột hoc_phi_con_du_dong (học phí còn dư của ghi danh, đồng; không còn thì ghi 0).');
  end if;
  v_money := app.import_num(p_row, 'hoc_phi_con_du_dong');
  -- 821: tiền có phần lẻ (giá trị sau khi app.import_num đọc ô) không ép bigint im lặng (làm tròn); báo lỗi như app.import_money (mig 217),
  -- cùng câu, chỉ nêu tên cột, không in giá trị, tên, SĐT, mã cũ.
  if v_money <> trunc(v_money) then
    perform app.raise_error('HMT_NAP_TIEN_SAI', 'Cột hoc_phi_con_du_dong phải là số tiền đồng nguyên, từ 0 trở lên.');
  end if;
  v_amount := v_money::bigint;
  if v_amount < 0 then
    perform app.raise_error('HMT_NAP_TIEN_AM', 'Học phí còn dư không được âm.');
  end if;
  -- 922 (Chat chốt 21/12 22:11): ghi danh Dừng không giữ giờ, không sinh đơn đầu kỳ, không tự xử tiền. Giờ còn lại ghi sổ là 0;
  -- file còn giờ hoặc còn học phí dư thì dòng vẫn nạp, kèm cảnh báo «Cần xem» để người phụ trách xử lý tay.
  if v_status = 'DUNG' then
    if v_remaining > 0 then
      v_warnings := v_warnings || to_jsonb('Cần xem: ghi danh Dừng còn giờ ở file; hệ thống ghi giờ còn lại 0.'::text);
    end if;
    if v_amount > 0 then
      v_warnings := v_warnings || to_jsonb('Cần xem: ghi danh Dừng còn học phí dư ở file; hệ thống không tạo đơn đầu kỳ, không tự xử tiền.'::text);
    end if;
  -- Còn tiền mà hết giờ thì không tính được đơn giá đầu kỳ: sửa ở file nguồn.
  elsif v_amount > 0 and v_remaining = 0 then
    perform app.raise_error('HMT_NAP_TIEN_KHONG_GIO', 'Còn học phí dư nhưng giờ còn lại bằng 0. Sửa file nguồn rồi nạp lại.');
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
  -- 922: ghi danh Dừng ghi 0 giờ (dòng đối chiếu giữ số của file).
  perform app.add_opening_hours(v_id, case when v_status = 'DUNG' then 0 else v_remaining end, 'NAP-' || to_char(now(), 'YYYYMMDD'));
  if v_status = 'DUNG' then
    perform app.import_enrollment_stop_create(v_id, v_stop);
  end if;
  insert into app.legacy_enrollment_check (enrollment_id, branch_id, class_id, student_id, student_legacy_ref, class_legacy_ref, session_hours,
                                           studied_before_hours, planned_hours, studied_hours, remaining_hours, source_tab, source_row)
  values (v_id, st.branch_id, c.id, st.id, v_student_ref, v_class_ref, v_hours, coalesce(app.import_num(p_row, 'gio_da_hoc_cu', false), 0),
          v_planned, v_studied, v_remaining, app.import_txt(p_row, 'nguon_tab'), nullif(app.import_txt(p_row, 'nguon_dong'), '')::integer);
  -- Đơn đầu kỳ: chỉ khi còn giờ (đơn giá đầu kỳ = tiền còn lại ÷ giờ còn lại).
  if v_remaining > 0 and v_status <> 'DUNG' then
    perform app.create_opening_order(v_id, v_remaining, v_amount);
  end if;
  return jsonb_build_object('status', 'HOP_LE', 'code', v_code, 'message', null, 'warnings', v_warnings, 'enrollment_id', v_id);
end;
$$;
revoke execute on function app.import_one_enrollment(jsonb) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- app.import_reconcile_value: bản mig 816 + hai chỉ số so_ghi_danh_dung, so_ghi_danh_bao_luu (922).
-- ---------------------------------------------------------------------------
create or replace function app.import_reconcile_value(p_report jsonb, p_branch_id uuid, p_metric text)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select case
    when p_metric = 'so_phu_huynh' then jsonb_build_object('value', p_report -> 'parents', 'unit', 'ban_ghi')
    when p_metric = 'so_hoc_sinh' then jsonb_build_object('value', p_report -> 'students', 'unit', 'ban_ghi')
    when p_metric = 'so_lop' then jsonb_build_object('value', p_report -> 'classes', 'unit', 'ban_ghi')
    when p_metric = 'so_ghi_danh_dang_hoc' then jsonb_build_object('value', p_report -> 'enrollments_active', 'unit', 'ban_ghi')
    when p_metric = 'tong_gio_con_lai' then jsonb_build_object('value', p_report -> 'hours_left', 'unit', 'gio')
    when p_metric = 'tong_cong_no_dong' then jsonb_build_object('value', p_report -> 'debt_total_vnd', 'unit', 'dong')
    when p_metric = 'tong_thu_thua_dong' then jsonb_build_object('value', p_report -> 'credit_total_vnd', 'unit', 'dong')
    when p_metric = 'so_co_hoi' then jsonb_build_object('value', p_report -> 'opportunities_total', 'unit', 'ban_ghi')
    when p_metric ~ '^so_co_hoi_L[1-8]$' then
      jsonb_build_object('value', coalesce(p_report -> 'opportunities_by_stage' -> substr(p_metric, length('so_co_hoi_') + 1), '0'::jsonb), 'unit', 'ban_ghi')
    -- 922 (16.4 PR D): ghi danh có mã cũ theo tình trạng Dừng, Bảo lưu.
    when p_metric = 'so_ghi_danh_dung' then
      jsonb_build_object('value', (select count(*) from app.enrollment e
                                    where e.legacy_ref is not null and e.branch_id = p_branch_id and e.status_code = 'DUNG'), 'unit', 'ban_ghi')
    when p_metric = 'so_ghi_danh_bao_luu' then
      jsonb_build_object('value', (select count(*) from app.enrollment e
                                    where e.legacy_ref is not null and e.branch_id = p_branch_id and e.status_code = 'BAO_LUU'), 'unit', 'ban_ghi')
    when p_metric = 'so_phieu_test' then
      jsonb_build_object('value', (select count(*) from app.student_test t where t.legacy_ref is not null and t.branch_id = p_branch_id), 'unit', 'ban_ghi')
  end;
$$;
revoke execute on function app.import_reconcile_value(jsonb, uuid, text) from public, anon, authenticated;

select set_config('hmt.migration', '', false);
