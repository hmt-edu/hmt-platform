-- Migration 947 (Code A, 22/12/2026, mức CAO, Chat giao 15:06, OK phân tích 15:25): nạp ghi danh học sinh học ở cơ sở khác; Dừng thiếu ngày dừng.
-- Lỗi (nạp staging 22/12, thư migrate): app.import_one_enrollment chặn HMT_NAP_KHAC_CO_SO khi hồ sơ học sinh ở cơ sở khác cơ sở lớp
--   (~26 em học ở cơ sở này, hồ sơ ở cơ sở khác) → ghi danh, số dư, doanh số của các em bị Hoãn. 231 ghi danh Dừng không có ngày dừng trong
--   nguồn → luật 922 bắt buộc ngay_dung nên cả dòng Lỗi.
-- Luật mới (Chat chốt):
--   - Có lớp mà học sinh khác cơ sở lớp: vẫn nạp. enrollment.branch_id = cơ sở LỚP (giống app.move_enrollment_class khi chuyển cơ sở, R-GD-10),
--     student.branch_id (cơ sở tiếp nhận, R-CRM-28) không đổi. Dòng xếp lớp, sổ giờ, đơn đầu kỳ, phiếu dừng, dòng đối chiếu theo e.branch_id.
--     Cảnh báo «[HS_KHAC_CO_SO_LOP]». Quản trị phạm vi CO_SO chỉ nạp vào lớp cơ sở mình (HMT_NAP_NGOAI_CO_SO).
--   - Ghi danh Dừng để trống ngay_dung: vẫn nạp, phiếu dừng legacy_stop_date null, cảnh báo «[DUNG_THIEU_NGAY]». ngay_dung sai dạng vẫn Lỗi.
--     Nhánh sửa Chờ xếp lớp → Dừng (mig 928) theo cùng luật (dòng thiếu ngày dừng nay được sửa).
--   - Chưa làm (Chat 15:25): nạp lớp nguồn Đã đóng; phiếu tái tục của em học khác cơ sở (mig 713 vẫn chặn HMT_HOC_SINH_KHAC_CO_SO).
-- Thay app.import_enrollment_stop_check (bản mig 922) và app.import_one_enrollment (bản mig 928, đổi các chỗ ghi «mig 947»).
-- Không đổi bảng, quyền, chỉ mục (hàm nạp chỉ Admin qua app.import_training_records).
select set_config('hmt.migration', 'on', false);

-- app.import_enrollment_stop_check(dòng): kiểm ngày dừng, lý do dừng của dòng ghi danh Dừng (nội bộ). Kết quả: stop_date (có thể null),
-- reason_code, warnings. Luật 922, sửa mig 947: ngày dừng KHÔNG còn bắt buộc.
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
  -- Luật mig 947 (Chat 15:25 22/12): ngày dừng trống vẫn nhận, cảnh báo để cơ sở điền sau; có ghi thì phải đúng dạng yyyy-mm-dd.
  v_date := app.import_date(p_row, 'ngay_dung', false);
  if v_date is null then
    v_warnings := v_warnings || to_jsonb('Cần xem: ghi danh Dừng thiếu ngày dừng (ngay_dung), cơ sở điền sau [DUNG_THIEU_NGAY].'::text);
  end if;
  -- Luật 922: ngày dừng không trước ngày vào lớp (nếu file có cả hai ngày).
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
revoke execute on function app.import_enrollment_stop_check(jsonb) from public, anon, authenticated;

-- app.import_one_enrollment: bản mig 928 + luật mig 947 (học sinh khác cơ sở lớp). Phần còn lại giữ nguyên.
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
  v_block text;
  v_branch uuid;
begin
  if v_student_ref is null or v_class_ref is null then
    perform app.raise_error('HMT_NAP_THIEU_COT', 'Thiếu cột hoc_sinh_ma_cu hoặc ma_lop_cu.');
  end if;
  -- Luật R-GIO-04 (3.1): mã ghi danh cũ phân biệt hai ghi danh cùng em cùng lớp; trùng mã cũ thì bỏ qua (R-V2-30).
  v_legacy := coalesce(app.import_txt(p_row, 'ma_ghi_danh_cu'), v_student_ref || '|' || v_class_ref);
  select id, code into v_id, v_existing from app.enrollment where legacy_ref = v_legacy limit 1;
  if v_existing is not null then
    -- Mig 928: dòng trùng mà file là Dừng: sửa ghi danh đã nạp nhầm Chờ xếp lớp (đủ điều kiện), không thì «Cần xem».
    if app.import_enrollment_status(app.import_txt(p_row, 'tinh_trang_moi')) = 'DUNG' then
      select status_code into v_status from app.enrollment where id = v_id;
      if v_status = 'CHO_XEP_LOP' then
        v_block := app.import_enrollment_fix_stop_block(v_id);
        if v_block is null then
          begin
            v_stop := app.import_enrollment_stop_check(p_row);
          exception when others then
            v_block := 'dòng file sai ngày dừng hoặc lý do dừng'; -- mig 947: thiếu ngày dừng không còn chặn
          end;
        end if;
        if v_block is null then
          perform app.import_enrollment_fix_stop(v_id, v_stop);
          v_warnings := to_jsonb('Đã sửa: Chờ xếp lớp → Dừng (mig 928): giờ còn lại về 0, huỷ đơn đầu kỳ nếu có, tạo phiếu dừng.'::text);
        else
          v_warnings := to_jsonb('Cần xem: file là Dừng nhưng ghi danh đang Chờ xếp lớp, chưa sửa (' || v_block || ').');
        end if;
        v_warnings := jsonb_build_array(v_warnings);
        -- Mig 947: dòng sửa thiếu ngày dừng thì kèm cảnh báo [DUNG_THIEU_NGAY] (và thiếu lý do) của bước kiểm.
        if v_block is null then
          v_warnings := v_warnings || (v_stop -> 'warnings');
        end if;
      end if;
    end if;
    return jsonb_build_object('status', 'TRUNG', 'code', v_existing, 'message', null, 'warnings', v_warnings);
  end if;
  select * into st from app.student where legacy_ref = v_student_ref order by created_at, id limit 1;
  if st.id is null then
    perform app.raise_error('HMT_NAP_HOC_SINH_CHUA_CO', 'Không tìm thấy học sinh theo hoc_sinh_ma_cu. Nạp tab Học sinh trước.');
  end if;
  -- Mig 928: đọc tình trạng trước khi tìm lớp (ghi danh Dừng không cần lớp).
  v_status := app.import_enrollment_status(app.import_txt(p_row, 'tinh_trang_moi'));
  select * into c from app.class where legacy_ref = v_class_ref limit 1;
  if c.id is null then
    -- Lớp đóng không nạp (mig 812): lần nạp Lớp gần nhất của mã này báo HMT_NAP_LOP_DONG thì ghi danh về Chờ xếp lớp.
    select coalesce(x.error_code = 'HMT_NAP_LOP_DONG', false) into v_closed from app.import_row_result x
     where x.kind = 'LOP' and x.legacy_ref = v_class_ref order by x.created_at desc limit 1;
    -- Luật mig 928 (Chat 03:15 22/12): ghi danh Dừng không cần lớp (lớp cũ đã đóng hoặc không nạp): nạp Dừng 0 giờ, không báo thiếu lớp.
    if not coalesce(v_closed, false) and v_status <> 'DUNG' then
      perform app.raise_error('HMT_NAP_LOP_CHUA_CO', 'Không tìm thấy lớp theo ma_lop_cu. Nạp tab Lớp trước.');
    end if;
  end if;
  -- Luật mig 947 (Chat OK 15:25 22/12; R-CRM-28, R-GD-10): học sinh học ở lớp của cơ sở khác cơ sở tiếp nhận vẫn nạp.
  -- Ghi danh theo cơ sở LỚP (như app.move_enrollment_class khi chuyển cơ sở), hồ sơ học sinh giữ cơ sở tiếp nhận.
  -- Không có lớp (Dừng, lớp đóng không nạp) thì ghi danh theo cơ sở học sinh như cũ.
  v_branch := coalesce(c.branch_id, st.branch_id);
  if c.id is not null and st.branch_id is distinct from c.branch_id then
    v_warnings := v_warnings || to_jsonb('Học sinh thuộc cơ sở khác cơ sở lớp: ghi danh theo cơ sở lớp, hồ sơ học sinh giữ cơ sở tiếp nhận [HS_KHAC_CO_SO_LOP].'::text);
  end if;
  -- Luật phạm vi (mig 947): quản trị chỉ có quyền ở cơ sở của mình thì chỉ nạp ghi danh vào cơ sở đó (cơ sở của ghi danh).
  if app.permission_scope('ADMIN', 'TAO') = 'CO_SO' and not (v_branch = any (app.my_branch_ids()::uuid[])) then
    perform app.raise_error('HMT_NAP_NGOAI_CO_SO', 'Chỉ nạp được ghi danh vào lớp của cơ sở mình.');
  end if;
  -- 922: ghi danh «Dừng»: kiểm ngày dừng, lý do trước khi ghi gì (app.import_enrollment_stop_check).
  if v_status = 'DUNG' then
    v_stop := app.import_enrollment_stop_check(p_row);
    v_warnings := v_warnings || (v_stop -> 'warnings');
  end if;
  if v_status = 'CHO_XEP_LOP' and app.import_txt(p_row, 'tinh_trang_moi') is null then
    v_warnings := v_warnings || to_jsonb('Tình trạng trống: đặt Chờ xếp lớp.'::text);
  end if;
  -- Luật mig 928: lớp cũ đã đóng chỉ chuyển Chờ xếp lớp với ghi danh KHÔNG phải Dừng (Dừng giữ Dừng, 0 giờ, có phiếu dừng như 922).
  if coalesce(v_closed, false) and v_status <> 'DUNG' then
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
  values (v_code, st.id, st.parent_id, v_branch, coalesce(c.subject_code, app.import_match_catalog('SUBJECT', coalesce(app.import_txt(p_row, 'mon'), ''))),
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
  values (v_id, v_branch, c.id, st.id, v_student_ref, v_class_ref, v_hours, coalesce(app.import_num(p_row, 'gio_da_hoc_cu', false), 0),
          v_planned, v_studied, v_remaining, app.import_txt(p_row, 'nguon_tab'), nullif(app.import_txt(p_row, 'nguon_dong'), '')::integer);
  -- Đơn đầu kỳ: chỉ khi còn giờ (đơn giá đầu kỳ = tiền còn lại ÷ giờ còn lại).
  if v_remaining > 0 and v_status <> 'DUNG' then
    perform app.create_opening_order(v_id, v_remaining, v_amount);
  end if;
  return jsonb_build_object('status', 'HOP_LE', 'code', v_code, 'message', null, 'warnings', v_warnings, 'enrollment_id', v_id);
end;
$$;

revoke execute on function app.import_one_enrollment(jsonb) from public, anon, authenticated;

select set_config('hmt.migration', '', false);
