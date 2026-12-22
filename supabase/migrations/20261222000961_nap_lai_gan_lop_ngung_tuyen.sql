-- Migration 961 (Code A, 22/12/2026, mức CAO, Chat 16:00 + 16:02 22/12, Q-127): «Đóng» trên Sheet là NGỪNG TUYỂN, lớp vẫn chạy.
-- Bộ gom (Khuon.gs, Gom.gs) nay quy đổi «Đóng» → «Đang chạy»; hàm nạp lớp không đổi (Đã đóng, Kết thúc, Huỷ vẫn không nạp).
-- Lần nạp staging trước, ghi danh của lớp «Đóng» bị về Chờ xếp lớp (lớp báo HMT_NAP_LOP_DONG). Migration này chỉ thêm nhánh NẠP LẠI:
--   dòng Trùng mà file là Đang học / Bảo lưu / Đã xếp lớp, ghi danh trên máy Chờ xếp lớp, lớp từng báo HMT_NAP_LOP_DONG nay đã nạp (không Huỷ)
--   → gắn vào lớp với ngày vào lớp và tình trạng như file, nếu app.import_enrollment_reattach_block trả rỗng (chỉ staging, chưa ai sửa tay,
--   chưa phát sinh gì, cùng cơ sở). Chạy lại không đổi thêm (ghi danh đã gắn không còn Chờ xếp lớp).
-- Thay app.import_one_enrollment_one (bản mig 947, đổi tên ở mig 959; chỗ đổi ghi «mig 961»). Không đổi bảng, quyền, chỉ mục.
select set_config('hmt.migration', 'on', false);

-- Lý do KHÔNG gắn lại ghi danh đã nạp vào lớp (null = được gắn). Nội bộ, gọi từ app.import_one_enrollment_one. Luật mig 961:
-- chỉ staging; ghi danh Chờ xếp lớp, chưa xếp lớp; chưa ai sửa tay (người sửa cuối là người nạp); 0 buổi đã học (sổ giờ chỉ có dòng đầu kỳ);
-- không phiếu bảo lưu, dừng, chuyển lớp, hoàn phí, số dư khách; cơ sở ghi danh trùng cơ sở lớp (sổ giờ, đơn đầu kỳ đã ghi theo cơ sở ghi danh).
create or replace function app.import_enrollment_reattach_block(p_enrollment_id uuid, p_class_id uuid)
returns text
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  e app.enrollment;
begin
  select * into e from app.enrollment where id = p_enrollment_id;
  -- Luật: chỉ môi trường thử nghiệm (như mig 928).
  if not coalesce((select x.env_code = 'STAGING' from app.deployment_env x), false) then
    return 'không phải staging';
  end if;
  -- Luật: ghi danh đang Chờ xếp lớp, chưa xếp lớp.
  if e.status_code is distinct from 'CHO_XEP_LOP' then
    return 'ghi danh không ở Chờ xếp lớp';
  end if;
  if exists (select 1 from app.enrollment_class ec where ec.enrollment_id = e.id) then
    return 'ghi danh đã xếp lớp';
  end if;
  -- Luật: không đụng ghi danh đã có người sửa tay.
  if e.updated_by is distinct from e.created_by then
    return 'ghi danh đã có người sửa';
  end if;
  -- Luật: 0 buổi đã học: không điểm danh, sổ giờ chỉ có dòng đầu kỳ.
  if exists (select 1 from app.session_attendance a where a.enrollment_id = e.id)
     or exists (select 1 from app.hour_ledger h where h.enrollment_id = e.id and h.entry_type <> 'DAU_KY') then
    return 'ghi danh đã có buổi học hoặc giờ phát sinh';
  end if;
  -- Luật: không có phiếu hay số dư gắn với ghi danh.
  if exists (select 1 from app.enrollment_hold x where x.enrollment_id = e.id)
     or exists (select 1 from app.enrollment_stop x where x.enrollment_id = e.id)
     or exists (select 1 from app.class_transfer x where x.enrollment_id = e.id)
     or exists (select 1 from app.refund_request x where x.enrollment_id = e.id)
     or exists (select 1 from app.customer_balance_entry x where x.enrollment_id = e.id) then
    return 'ghi danh đã có phiếu hoặc số dư phát sinh';
  end if;
  -- Luật: cơ sở ghi danh trùng cơ sở lớp (không chuyển cơ sở khi gắn lại).
  if e.branch_id is distinct from (select c.branch_id from app.class c where c.id = p_class_id) then
    return 'cơ sở ghi danh khác cơ sở lớp';
  end if;
  return null;
end;
$$;
revoke execute on function app.import_enrollment_reattach_block(uuid, uuid) from public, anon, authenticated;

-- Gắn lại ghi danh đã nạp vào lớp (đã qua app.import_enrollment_reattach_block). Nội bộ. Luật mig 961:
-- tình trạng như file, ngày vào lớp như file (Đang học, Bảo lưu bắt buộc), mở dòng xếp lớp, bảo lưu như lúc nạp (mig 813), dòng đối chiếu trỏ lớp.
-- Giờ còn lại, đơn đầu kỳ giữ nguyên (đã nạp đúng số file). Kết quả: mảng cảnh báo. Nhật ký: trigger audit của từng bảng.
create or replace function app.import_enrollment_reattach(p_enrollment_id uuid, p_class_id uuid, p_status text, p_row jsonb)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  c app.class;
  v_start date := app.import_date(p_row, 'ngay_vao_lop', p_status in ('DANG_HOC', 'BAO_LUU'));
  v_warnings jsonb := '[]'::jsonb;
begin
  select * into c from app.class where id = p_class_id;
  update app.enrollment set status_code = p_status, start_date = coalesce(v_start, start_date), delivery_mode_code = c.delivery_mode_code
   where id = p_enrollment_id;
  insert into app.enrollment_class (enrollment_id, class_id, branch_id, start_date)
  values (p_enrollment_id, c.id, c.branch_id, coalesce(v_start, app.get_setting('opening_balance_date', c.branch_id)::date));
  if p_status = 'BAO_LUU' then
    v_warnings := app.import_enrollment_hold(p_enrollment_id, p_row);
  end if;
  update app.legacy_enrollment_check set class_id = c.id where enrollment_id = p_enrollment_id and class_id is null;
  return v_warnings;
end;
$$;
revoke execute on function app.import_enrollment_reattach(uuid, uuid, text, jsonb) from public, anon, authenticated;

-- app.import_one_enrollment_one: bản mig 947 (đổi tên ở mig 959) + nhánh nạp lại mig 961. Phần còn lại giữ nguyên.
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
revoke execute on function app.import_one_enrollment_one(jsonb) from public, anon, authenticated;

select set_config('hmt.migration', '', false);
