-- Migration 928 (Code E, Chat giao GẤP 03:15 22/12/2026, mức CAO): nạp ghi danh «Dừng» không cần lớp.
-- Lỗi (nạp 16.2 staging, thư migrate 03:12): ghi danh nguồn «Dừng» thuộc lớp cũ đã đóng (lớp không nạp, mig 812) bị app.import_one_enrollment
-- chuyển «Chờ xếp lớp» kèm giờ còn lại của file và đơn đầu kỳ → giờ trên máy cao hơn file, số Dừng thấp hơn file.
-- Luật mới (Chat chốt): tình trạng Dừng thì KHÔNG cần lớp: lớp đã đóng hay không tìm thấy lớp đều nạp ghi danh Dừng, giờ còn lại 0,
--   có phiếu dừng Đã duyệt như mig 922, không sinh đơn đầu kỳ, không xếp lớp. Ghi danh tình trạng khác giữ luật cũ (lớp đóng → Chờ xếp lớp;
--   không có lớp → HMT_NAP_LOP_CHUA_CO). Học sinh và lớp khác cơ sở vẫn chặn khi có lớp.
-- Nhánh sửa dữ liệu đã nạp (Chat chốt phương án A 03:36 22/12): nạp lại file Ghi danh, dòng TRÙNG mã cũ mà file là Dừng, ghi danh trên máy
--   đang Chờ xếp lớp thì chuyển Dừng (giờ về 0 bằng dòng điều chỉnh, huỷ đơn đầu kỳ, phiếu dừng Đã duyệt), CHỈ khi đủ mọi điều kiện ở
--   app.import_enrollment_fix_stop_block; thiếu điều kiện nào thì cảnh báo «Cần xem», không sửa. Chỉ chạy trên staging (app.deployment_env).
--   Dòng sửa vẫn đếm là Trùng; cảnh báo «Đã sửa: …» để đếm theo cơ sở ở bước xem trước.
-- Thay app.import_one_enrollment (chép bản mig 922, đổi các chỗ ghi «mig 928»), thêm hai hàm nội bộ. Không đổi bảng, quyền, chỉ mục.
select set_config('hmt.migration', 'on', false);

-- Lý do KHÔNG sửa ghi danh đã nạp sang Dừng (null = được sửa). Nội bộ, gọi từ app.import_one_enrollment. Luật mig 928 (Chat 03:36 22/12):
-- chỉ staging; ghi danh Chờ xếp lớp; chưa xếp lớp; 0 buổi đã học (không điểm danh, sổ giờ chỉ có dòng đầu kỳ);
-- không phiếu bảo lưu, dừng, chuyển lớp, hoàn phí, số dư khách; đơn (nếu có) chỉ là đơn đầu kỳ 0đ, chưa có tiền thu nào.
create or replace function app.import_enrollment_fix_stop_block(p_enrollment_id uuid)
returns text
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  e app.enrollment;
  o app.sales_order;
begin
  select * into e from app.enrollment where id = p_enrollment_id;
  -- Luật: chỉ môi trường thử nghiệm (bản chạy thật nạp lần đầu đã theo luật mới, không cần sửa).
  if not coalesce((select x.env_code = 'STAGING' from app.deployment_env x), false) then
    return 'không phải staging';
  end if;
  -- Luật: ghi danh đang Chờ xếp lớp.
  if e.status_code is distinct from 'CHO_XEP_LOP' then
    return 'ghi danh không ở Chờ xếp lớp';
  end if;
  -- Luật: chưa xếp lớp.
  if exists (select 1 from app.enrollment_class ec where ec.enrollment_id = e.id) then
    return 'ghi danh đã xếp lớp';
  end if;
  -- Luật: 0 buổi đã học: không có điểm danh, sổ giờ chỉ có dòng đầu kỳ.
  if exists (select 1 from app.session_attendance a where a.enrollment_id = e.id)
     or exists (select 1 from app.hour_ledger h where h.enrollment_id = e.id and h.entry_type <> 'DAU_KY') then
    return 'ghi danh đã có buổi học hoặc giờ phát sinh';
  end if;
  -- Luật: không có phiếu hay tiền gắn với ghi danh.
  if exists (select 1 from app.enrollment_hold x where x.enrollment_id = e.id)
     or exists (select 1 from app.enrollment_stop x where x.enrollment_id = e.id)
     or exists (select 1 from app.class_transfer x where x.enrollment_id = e.id)
     or exists (select 1 from app.refund_request x where x.enrollment_id = e.id)
     or exists (select 1 from app.customer_balance_entry x where x.enrollment_id = e.id) then
    return 'ghi danh đã có phiếu hoặc số dư phát sinh';
  end if;
  -- Luật: đơn (nếu có) chỉ là đơn đầu kỳ 0đ, chưa thu tiền thật.
  if e.order_id is not null then
    select * into o from app.sales_order where id = e.order_id;
    if not o.is_opening or o.total_amount <> 0 or o.status_code <> 'DA_DUYET' then
      return 'đơn của ghi danh không phải đơn đầu kỳ 0đ';
    end if;
    if exists (select 1 from app.receipt x where x.order_id = o.id) or exists (select 1 from app.money_in x where x.order_id = o.id)
       or exists (select 1 from app.sales_order_installment x where x.order_id = o.id)
       or exists (select 1 from app.order_pay_later x where x.order_id = o.id) then
      return 'đơn đầu kỳ đã có thu tiền';
    end if;
  end if;
  return null;
end;
$$;
revoke execute on function app.import_enrollment_fix_stop_block(uuid) from public, anon, authenticated;

-- Sửa ghi danh đã nạp sang Dừng (đã qua app.import_enrollment_fix_stop_block). Nội bộ. Luật mig 928:
-- giờ còn lại về 0 (dòng điều chỉnh, sổ giờ chỉ thêm), huỷ đơn đầu kỳ (cờ hmt.migration bật trong phạm vi để qua khoá đơn đầu kỳ,
-- như app.merge_move_refs), đổi tình trạng Dừng, tạo phiếu dừng Đã duyệt như mig 922. Nhật ký: trigger audit của từng bảng.
create or replace function app.import_enrollment_fix_stop(p_enrollment_id uuid, p_stop jsonb)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  e app.enrollment;
  v_balance numeric;
  v_prev text := coalesce(current_setting('hmt.migration', true), '');
begin
  select * into e from app.enrollment where id = p_enrollment_id;
  v_balance := app.enrollment_hours_balance(e.id);
  if v_balance <> 0 then
    insert into app.hour_ledger (enrollment_id, branch_id, entry_type, hours, reason_code, note)
    values (e.id, e.branch_id, 'DIEU_CHINH', -v_balance, 'CHUYEN_DU_LIEU_CU', 'Nạp lại dữ liệu cũ: ghi danh Dừng, giờ còn lại về 0 (mig 928).');
  end if;
  if e.order_id is not null then
    perform set_config('hmt.migration', 'on', true);
    update app.sales_order set status_code = 'HUY', cancel_reason_code = 'KHAC', cancel_note = 'Nạp lại dữ liệu cũ: ghi danh Dừng (mig 928).',
           cancelled_at = now(), cancelled_by = auth.uid()
     where id = e.order_id;
    perform set_config('hmt.order_cancel', 'on', true);
    update app.sales_order_line set is_live = false where order_id = e.order_id;
    perform set_config('hmt.order_cancel', '', true);
    perform set_config('hmt.migration', v_prev, true);
    perform app.order_add_event(e.order_id, 'HUY', 'DA_DUYET', 'HUY', 'ORDER_CANCEL_REASON', 'KHAC',
                                'Nạp lại dữ liệu cũ: ghi danh Dừng (mig 928).', false);
  end if;
  update app.enrollment set status_code = 'DUNG' where id = e.id;
  perform app.import_enrollment_stop_create(e.id, p_stop);
end;
$$;
revoke execute on function app.import_enrollment_fix_stop(uuid, jsonb) from public, anon, authenticated;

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
            v_block := 'dòng file thiếu hoặc sai ngày dừng, lý do dừng';
          end;
        end if;
        if v_block is null then
          perform app.import_enrollment_fix_stop(v_id, v_stop);
          v_warnings := to_jsonb('Đã sửa: Chờ xếp lớp → Dừng (mig 928): giờ còn lại về 0, huỷ đơn đầu kỳ nếu có, tạo phiếu dừng.'::text);
        else
          v_warnings := to_jsonb('Cần xem: file là Dừng nhưng ghi danh đang Chờ xếp lớp, chưa sửa (' || v_block || ').');
        end if;
        v_warnings := jsonb_build_array(v_warnings);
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
  elsif st.branch_id is distinct from c.branch_id then
    perform app.raise_error('HMT_NAP_KHAC_CO_SO', 'Học sinh và lớp thuộc hai cơ sở khác nhau.');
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

select set_config('hmt.migration', '', false);
