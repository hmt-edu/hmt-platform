-- Mig 997 (Code A, CAO; Chat giao 00:10 23/12, chọn a và x lúc 00:36): ghi danh Dừng hoặc Hoàn thành của lớp CÒN CHẠY có dòng xếp lớp ĐÃ ĐÓNG.
-- Lý do: vòng nạp 1 có 445 ghi danh báo «chưa có lớp» khi đối từng dòng: mig 966 chỉ tạo dòng xếp lớp đã đóng cho lớp đã kết thúc.
--   (1) app.import_one_enrollment_one (chép bản mig 966): lớp còn chạy, ghi danh Dừng ra lớp ngày dừng (DUNG), Hoàn thành ra lớp ngày dừng
--       của file (KET_THUC). Cần đủ ngay_vao_lop và ngày dừng; không lấy ngày khai giảng, ngày kết thúc dự kiến (ngày đoán). Thiếu thì không tạo
--       dòng, cảnh báo [XEP_LOP_THIEU_NGAY]. Ngày ra trước ngày vào: HMT_NAP_NGAY_SAI (như 966). Sổ giờ, đơn đầu kỳ, phiếu dừng như cũ.
--   (2) app.build_session_roster (chép bản mig 968): dòng xếp lớp đã đóng của ghi danh nạp Dừng, Hoàn thành không vào danh sách buổi, kể cả
--       buổi Nháp nằm giữa ngày vào và ngày ra (lịch tự chốt), vì điểm danh cũ đã nạp riêng (Chat chọn a).
-- Không đổi: sĩ số, danh sách học sinh của lớp đếm «đang học» theo end_date trống (dòng đã đóng vào nhóm «Đã rời»). Báo cáo kinh doanh
-- (bckd_e_active, bckd_e_flow) đếm theo lịch sử ngày vào, ngày ra như với mig 966 (Chat chọn x). Không bảng, không chỉ mục, không quyền mới.
select set_config('hmt.migration', 'on', false);

-- (1) app.import_one_enrollment_one: chép bản 20261222000966_nap_lop_rieng_ket_thuc.sql, thêm đoạn ghi «Mig 997».
create or replace function app.import_one_enrollment_one(p_row jsonb)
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
  v_file_status text;
  v_more jsonb;
  v_end date;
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
    -- Mig 961 (Chat 16:00 22/12, Q-127): dòng trùng mà file là Đang học / Bảo lưu / Đã xếp lớp, ghi danh trên máy Chờ xếp lớp vì lớp từng báo
    -- HMT_NAP_LOP_DONG, nay lớp đã nạp: gắn vào lớp với ngày vào lớp và tình trạng như file (đủ điều kiện), không thì «Cần xem».
    else
      v_file_status := app.import_enrollment_status(app.import_txt(p_row, 'tinh_trang_moi'));
      select status_code into v_status from app.enrollment where id = v_id;
      select * into c from app.class where legacy_ref = v_class_ref and status_code <> 'HUY' limit 1;
      if v_file_status in ('DANG_HOC', 'BAO_LUU', 'DA_XEP_LOP') and v_status = 'CHO_XEP_LOP' and c.id is not null
         and exists (select 1 from app.import_row_result x where x.kind = 'LOP' and x.legacy_ref = v_class_ref and x.error_code = 'HMT_NAP_LOP_DONG') then
        v_block := app.import_enrollment_reattach_block(v_id, c.id);
        if v_block is null then
          begin
            v_more := app.import_enrollment_reattach(v_id, c.id, v_file_status, p_row);
          exception when others then
            v_block := 'dòng file thiếu hoặc sai ngày vào lớp, ngày bảo lưu';
          end;
        end if;
        if v_block is null then
          v_warnings := jsonb_build_array('Đã sửa: Chờ xếp lớp → gắn vào lớp đã nạp (mig 961), tình trạng và ngày vào lớp như file.'::text) || v_more;
        else
          v_warnings := jsonb_build_array('Cần xem: lớp nay đã nạp, ghi danh đang Chờ xếp lớp, chưa gắn lại (' || v_block || ').');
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
  -- Luật mig 966: lớp đã đóng (lớp riêng đã kết thúc) chỉ nhận ghi danh Dừng hoặc Hoàn thành.
  if c.status_code = 'DA_DONG' and v_status not in ('DUNG', 'HOAN_THANH') then
    perform app.raise_error('HMT_NAP_LOP_DA_DONG', 'Lớp đã kết thúc: ghi danh chỉ được là Dừng hoặc Hoàn thành.');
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
  -- Mig 966 (Chat OK b 22/12): ghi danh Hoàn thành của lớp đã đóng theo cùng luật như Dừng: sổ giờ 0, không đơn đầu kỳ, số file ở dòng đối chiếu.
  if v_status = 'HOAN_THANH' and c.status_code = 'DA_DONG' then
    if v_remaining > 0 then
      v_warnings := v_warnings || to_jsonb('Cần xem: ghi danh Hoàn thành của lớp đã kết thúc còn giờ ở file; hệ thống ghi giờ còn lại 0.'::text);
    end if;
    if v_amount > 0 then
      v_warnings := v_warnings || to_jsonb('Cần xem: ghi danh Hoàn thành của lớp đã kết thúc còn học phí dư ở file; không tạo đơn đầu kỳ, không tự xử tiền.'::text);
    end if;
  elsif v_status = 'DUNG' then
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
  -- Mig 966 (Chat OK c 22/12): ghi danh của lớp đã đóng có dòng xếp lớp ĐÃ ĐÓNG khi biết ngày ra lớp; không đoán ngày.
  --   Dừng: ra lớp ngày dừng, lý do DUNG; thiếu ngày dừng thì không có dòng xếp lớp (cảnh báo [DUNG_THIEU_NGAY] của bước kiểm).
  --   Hoàn thành: ra lớp ngày dừng (nếu file có), không thì ngày kết thúc lớp; thiếu cả hai thì không có dòng xếp lớp, [HOAN_THANH_THIEU_NGAY].
  --   Ngày vào lớp: ngay_vao_lop, trống thì ngày khai giảng của lớp. Ghi danh vẫn trỏ lớp qua dòng đối chiếu (class_id) trong mọi trường hợp.
  if c.status_code = 'DA_DONG' then
    v_end := case when v_status = 'DUNG' then (v_stop ->> 'stop_date')::date
                  else coalesce(app.import_date(p_row, 'ngay_dung', false), c.expected_end_date) end;
    if v_end is not null then
      if v_end < coalesce(v_start, c.start_date) then
        perform app.raise_error('HMT_NAP_NGAY_SAI', 'Ngày ra lớp (ngày dừng hoặc ngày kết thúc lớp) không được trước ngày vào lớp.');
      end if;
      insert into app.enrollment_class (enrollment_id, class_id, branch_id, start_date, end_date, end_reason)
      values (v_id, c.id, c.branch_id, coalesce(v_start, c.start_date), v_end, case when v_status = 'DUNG' then 'DUNG' else 'KET_THUC' end);
    elsif v_status = 'HOAN_THANH' then
      v_warnings := v_warnings || to_jsonb('Cần xem: ghi danh Hoàn thành thiếu ngày dừng và lớp thiếu ngày kết thúc, chưa ghi ngày ra lớp [HOAN_THANH_THIEU_NGAY].'::text);
    end if;
  end if;
  -- Mig 997 (Chat 00:10, 00:36 23/12): ghi danh Dừng hoặc Hoàn thành của lớp CÒN CHẠY cũng có dòng xếp lớp ĐÃ ĐÓNG khi file đủ ngày vào, ngày ra.
  --   Dừng: ra lớp ngày dừng, lý do DUNG. Hoàn thành: ra lớp ngày dừng của file, lý do KET_THUC.
  --   Không đoán ngày: không lấy ngày khai giảng, ngày kết thúc dự kiến của lớp. Thiếu ngày thì không tạo dòng, cảnh báo [XEP_LOP_THIEU_NGAY].
  --   Dòng này không vào danh sách buổi (app.build_session_roster, mig 997). Sổ giờ, đơn đầu kỳ như cũ.
  if c.id is not null and c.status_code not in ('DA_DONG', 'HUY') and v_status in ('DUNG', 'HOAN_THANH') then
    v_end := case when v_status = 'DUNG' then (v_stop ->> 'stop_date')::date else app.import_date(p_row, 'ngay_dung', false) end;
    if v_start is null or v_end is null then
      v_warnings := v_warnings || to_jsonb('Cần xem: ghi danh Dừng hoặc Hoàn thành thiếu ngày vào lớp hoặc ngày dừng, chưa ghi dòng xếp lớp đã đóng [XEP_LOP_THIEU_NGAY].'::text);
    else
      if v_end < v_start then
        perform app.raise_error('HMT_NAP_NGAY_SAI', 'Ngày ra lớp (ngày dừng) không được trước ngày vào lớp.');
      end if;
      insert into app.enrollment_class (enrollment_id, class_id, branch_id, start_date, end_date, end_reason)
      values (v_id, c.id, c.branch_id, v_start, v_end, case when v_status = 'DUNG' then 'DUNG' else 'KET_THUC' end);
    end if;
  end if;
  -- Dòng Số dư đầu kỳ, mỗi ghi danh một dòng (R-V2-33).
  -- 922: ghi danh Dừng ghi 0 giờ (dòng đối chiếu giữ số của file).
  perform app.add_opening_hours(v_id, case when v_status = 'DUNG' or c.status_code = 'DA_DONG' then 0 else v_remaining end, 'NAP-' || to_char(now(), 'YYYYMMDD'));
  if v_status = 'DUNG' then
    perform app.import_enrollment_stop_create(v_id, v_stop);
  end if;
  insert into app.legacy_enrollment_check (enrollment_id, branch_id, class_id, student_id, student_legacy_ref, class_legacy_ref, session_hours,
                                           studied_before_hours, planned_hours, studied_hours, remaining_hours, source_tab, source_row)
  values (v_id, v_branch, c.id, st.id, v_student_ref, v_class_ref, v_hours, coalesce(app.import_num(p_row, 'gio_da_hoc_cu', false), 0),
          v_planned, v_studied, v_remaining, app.import_txt(p_row, 'nguon_tab'), nullif(app.import_txt(p_row, 'nguon_dong'), '')::integer);
  -- Đơn đầu kỳ: chỉ khi còn giờ (đơn giá đầu kỳ = tiền còn lại ÷ giờ còn lại).
  if v_remaining > 0 and v_status <> 'DUNG' and c.status_code is distinct from 'DA_DONG' then
    perform app.create_opening_order(v_id, v_remaining, v_amount);
  end if;
  return jsonb_build_object('status', 'HOP_LE', 'code', v_code, 'message', null, 'warnings', v_warnings, 'enrollment_id', v_id);
end;
$$;
revoke execute on function app.import_one_enrollment_one(jsonb) from public, anon, authenticated;

-- (2) app.build_session_roster: chép bản 20261222000968_bao_luu_theo_ngay.sql, thêm đoạn ghi «997».
create or replace function app.build_session_roster(p_session_id uuid)
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
  s app.class_session;
  v_hours numeric := app.session_hours(p_session_id);
  v_deducts boolean;
  v_ahead integer := app.get_setting_int('max_sessions_ahead', (select branch_id from app.class_session where id = p_session_id));
  r record;
  v_pick uuid;
  v_reason text;
  v_n integer := 0;
begin
  select * into s from app.class_session where id = p_session_id for update;
  if s.status_code <> 'NHAP' then
    perform app.raise_error('HMT_BUOI_KHONG_CHOT_DUOC', 'Chỉ chốt danh sách buổi đang ở Nháp.');
  end if;
  v_deducts := app.session_deducts_hours(s);
  for r in
    select e.student_id,
           (array_agg(e.id order by ec.start_date, e.created_at, e.id)) as enr_ids
      from app.enrollment_class ec
      join app.enrollment e on e.id = ec.enrollment_id
     where ec.class_id = s.class_id and (ec.end_date is null or ec.end_date >= s.session_date)
       -- 997: dòng xếp lớp đã đóng của ghi danh nạp Dừng hoặc Hoàn thành (mig 966, 997) chỉ để giữ lịch sử, không vào danh sách buổi
       -- (điểm danh cũ đã nạp riêng; Chat chọn a, 00:36 23/12).
       and not (ec.end_date is not null and e.legacy_ref is not null and e.status_code in ('DUNG', 'HOAN_THANH'))
       -- Luật R-GIO-02: ghi danh sinh sau ngày buổi không lọt vào danh sách.
       and (e.created_at at time zone 'Asia/Ho_Chi_Minh')::date <= s.session_date
       -- Luật R-BUOI-05, R-BUOI-03 (BUOI-09, BUOI-07): buổi học bổ trợ và học bù chỉ có các em yếu được chọn trong yêu cầu (không phải cả lớp).
       and (not (s.type_code in ('BO_TRO', 'HOC_BU') or s.no_charge)
            or e.student_id in (select rs.student_id from app.session_request_student rs
                                  join app.session_request q on q.id = rs.request_id where q.created_session_id = s.id and rs.is_active))
     group by e.student_id
  loop
    v_pick := null;
    v_reason := null;
    -- Mỗi em chọn một ghi danh đủ điều kiện, ưu tiên ghi danh vào lớp sớm nhất (R-GIO-04).
    select e.id into v_pick
      from unnest(r.enr_ids) with ordinality as t (eid, ord)
      join app.enrollment e on e.id = t.eid
      join app.enrollment_class ec on ec.enrollment_id = e.id and ec.class_id = s.class_id
     where ec.start_date <= s.session_date and (ec.end_date is null or ec.end_date >= s.session_date)
       and e.status_code in ('DA_XEP_LOP', 'DANG_HOC')
       -- 968: bảo lưu đã duyệt phủ ngày buổi thì không vào danh sách, kể cả khi lịch hằng ngày chưa kịp đổi tình trạng ghi danh (R-GIO-03).
       and not app.enrollment_on_hold_at(e.id, s.session_date)
       and (not v_deducts
            -- G1: trừ giờ đã giữ chỗ ở các buổi Đã chốt chưa Done diễn ra trước (R-GIO-03).
            or app.enrollment_hours_balance(e.id) - app.enrollment_hours_reserved(e.id, s.id) + case when e.pay_later_enabled then v_ahead * v_hours else 0 end >= v_hours)
     order by t.ord
     limit 1;
    if v_pick is null then
      -- Lý do của ghi danh đầu tiên (Luật R-GIO-03).
      select case
               when ec.start_date > s.session_date then 'CHUA_TOI_NGAY_VAO'
               when e.status_code = 'BAO_LUU' or app.enrollment_on_hold_at(e.id, s.session_date) then 'BAO_LUU'
               when e.status_code in ('DUNG', 'HOAN_PHI', 'HOAN_THANH', 'CHUYEN_LOP') then 'KET_THUC'
               else 'HET_GIO'
             end into v_reason
        from unnest(r.enr_ids) with ordinality as t (eid, ord)
        join app.enrollment e on e.id = t.eid
        join app.enrollment_class ec on ec.enrollment_id = e.id and ec.class_id = s.class_id
       order by t.ord limit 1;
      insert into app.session_attendance (session_id, class_id, branch_id, student_id, is_active, excluded_reason)
      values (s.id, s.class_id, s.branch_id, r.student_id, false, v_reason);
    else
      insert into app.session_attendance (session_id, class_id, branch_id, student_id, enrollment_id)
      values (s.id, s.class_id, s.branch_id, r.student_id, v_pick);
      v_n := v_n + 1;
    end if;
  end loop;
  update app.class_session set status_code = 'DA_CHOT' where id = s.id;
  return v_n;
end;
$$;

select set_config('hmt.migration', '', false);
