-- Mig 814: «đơn đầu kỳ» cho ghi danh nạp từ dữ liệu cũ (KHO 3.4 phần 2; anh chốt 08/12 16:43 mục 1 và 23:49 sáu điểm, QUYET-DINH-ANH B).
-- Mỗi ghi danh nạp sinh một đơn đầu kỳ: đơn thu 0 đồng, không đợt đóng tiền, một dòng ghi giờ còn lại và tiền còn lại (cột Sheet
-- hoc_phi_con_du_dong, BẮT BUỘC; thiếu thì dòng Lỗi; không có đường kế toán nhập tay). Tiền còn lại KHÔNG gộp vào thu thừa của Số dư.
-- Mã chung dãy DH; loại «Đầu kỳ» lọc được ở danh sách đơn CRM; ẩn ở cổng phụ huynh.
-- Hoàn toàn bộ = tiền còn lại − giờ học sau ngày chốt × đơn giá đầu kỳ (tiền còn lại ÷ giờ còn lại); hoàn một phần, dừng học dùng
-- cùng đơn giá đầu kỳ. Đơn đầu kỳ không trình, duyệt, huỷ, không thu tiền vào được.

-- ---------------------------------------------------------------------------
-- 1. Cột và ràng buộc
-- ---------------------------------------------------------------------------
-- Đơn đầu kỳ không có cơ hội hay phiếu tái tục làm gốc.
alter table app.sales_order add column is_opening boolean not null default false;
alter table app.sales_order drop constraint sales_order_check;
alter table app.sales_order add constraint sales_order_check
  check (case when is_opening then num_nonnulls(opportunity_id, renewal_ticket_id) = 0
              else num_nonnulls(opportunity_id, renewal_ticket_id) = 1 end);
-- Chỉ mục: lọc loại «Đầu kỳ» ở danh sách đơn (ít dòng so với cả bảng nên dùng chỉ mục một phần).
create index sales_order_opening_idx on app.sales_order (branch_id, created_at) where is_opening;

-- Dòng đơn đầu kỳ: tiền còn lại chụp ở opening_amount; thành tiền, đơn giá giữ 0 để mọi công thức công nợ không thấy nợ.
-- Dòng đầu kỳ không có gói bán; hình thức học có thể trống (ghi danh ở lớp đã đóng).
alter table app.sales_order_line add column opening_amount bigint check (opening_amount >= 0);
alter table app.sales_order_line alter column package_id drop not null;
alter table app.sales_order_line alter column delivery_mode_code drop not null;
alter table app.sales_order_line add constraint sales_order_line_opening_check
  check (case when opening_amount is null then package_id is not null and delivery_mode_code is not null
              else line_total = 0 and unit_price = 0 and gross_amount = 0 and student_id is not null end);

-- ---------------------------------------------------------------------------
-- 2. Tạo đơn đầu kỳ cho một ghi danh nạp
-- ---------------------------------------------------------------------------
-- Làm gì: tạo đơn đầu kỳ (Đã duyệt) một dòng cho ghi danh vừa nạp, gắn ghi danh vào dòng đó. Ai gọi: app.import_one_enrollment.
-- Đầu vào: ghi danh, giờ còn lại (> 0), tiền còn lại (>= 0, đồng). Kết quả: id đơn.
-- Luật (anh chốt 23:49): đơn thu 0 đồng, không đợt đóng; mã dãy DH của cơ sở; ngày tính giá = ngày chốt số dư của cơ sở.
create or replace function app.create_opening_order(p_enrollment_id uuid, p_hours numeric, p_amount bigint)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  e app.enrollment;
  v_branch_code text;
  v_order uuid;
  v_date date;
begin
  select * into e from app.enrollment where id = p_enrollment_id;
  if e.id is null then
    perform app.raise_error('HMT_KHONG_TIM_THAY', 'Không tìm thấy ghi danh.');
  end if;
  select code into v_branch_code from app.branch where id = e.branch_id;
  v_date := coalesce(app.get_setting('opening_balance_date', e.branch_id)::date, (now() at time zone 'Asia/Ho_Chi_Minh')::date);
  -- Đơn tạo ở Nháp để chèn dòng (dòng chỉ chèn được khi đơn Nháp), rồi chuyển Đã trình, Đã duyệt như luồng thường.
  insert into app.sales_order (code, branch_id, parent_id, priced_on, is_opening, legacy_ref, total_amount)
  values (app.issue_document_number('DH', v_branch_code), e.branch_id, e.parent_id, v_date, true, e.legacy_ref, 0)
  returning id into v_order;
  insert into app.sales_order_line (order_id, line_no, student_id, package_code, package_name, package_type_code, delivery_mode_code,
                                    unit_code, quantity, unit_price, gross_amount, line_total, opening_amount, subject_code)
  values (v_order, 1, e.student_id, 'DAU_KY', 'Học phí còn lại đầu kỳ', 'DAU_KY', e.delivery_mode_code,
          'GIO', p_hours, 0, 0, 0, p_amount, e.subject_code);
  update app.sales_order set status_code = 'DA_TRINH', submitted_at = now(), submitted_by = auth.uid() where id = v_order;
  update app.sales_order set status_code = 'DA_DUYET', approved_at = now(), approved_by = auth.uid(), approval_route = 'TU_DUYET'
   where id = v_order;
  perform app.order_add_event(v_order, 'TAO', null, 'DA_DUYET', p_note => 'Đơn đầu kỳ tạo khi nạp dữ liệu cũ.');
  update app.enrollment set order_id = v_order, order_line_id = (select l.id from app.sales_order_line l where l.order_id = v_order)
   where id = e.id;
  return v_order;
end;
$$;
revoke execute on function app.create_opening_order(uuid, numeric, bigint) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- 3. Chặn trình, duyệt, huỷ và thu tiền vào đơn đầu kỳ
-- ---------------------------------------------------------------------------
-- Làm gì: đơn đầu kỳ đã Đã duyệt thì không đổi trạng thái nữa (không huỷ: huỷ sẽ thu hồi giờ đầu kỳ). Ai gọi: trigger trước khi sửa đơn.
create or replace function app.tg_sales_order_opening_guard()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if old.is_opening and old.status_code = 'DA_DUYET' and new.status_code is distinct from old.status_code and not app.is_migration() then
    perform app.raise_error('HMT_DON_DAU_KY_KHOA', 'Đơn đầu kỳ nạp từ dữ liệu cũ: không trình, duyệt hay huỷ được.');
  end if;
  if new.is_opening is distinct from old.is_opening and not app.is_migration() then
    perform app.raise_error('HMT_DON_DAU_KY_KHOA', 'Không đổi được loại đơn đầu kỳ.');
  end if;
  return new;
end;
$$;
create trigger sales_order_opening_guard before update on app.sales_order
  for each row execute function app.tg_sales_order_opening_guard();

-- Làm gì: không thu tiền vào đơn đầu kỳ (công nợ đầu kỳ nằm ở sổ Số dư, anh chốt 23:49). Ai gọi: trigger trước khi thêm phiếu thu,
-- khoản tiền vào, phân bổ tiền.
create or replace function app.tg_opening_order_no_money()
returns trigger
language plpgsql
set search_path = ''
as $$
declare
  v_opening boolean;
begin
  if TG_TABLE_NAME = 'money_in_allocation' then
    select o.is_opening into v_opening from app.sales_order_line l join app.sales_order o on o.id = l.order_id where l.id = new.order_line_id;
  else
    select o.is_opening into v_opening from app.sales_order o where o.id = new.order_id;
  end if;
  if coalesce(v_opening, false) then
    perform app.raise_error('HMT_DON_DAU_KY_KHONG_THU', 'Đơn đầu kỳ không thu tiền: công nợ đầu kỳ nằm ở Số dư của học sinh.');
  end if;
  return new;
end;
$$;
create trigger receipt_opening_no_money before insert or update of order_id on app.receipt
  for each row execute function app.tg_opening_order_no_money();
create trigger money_in_opening_no_money before insert or update of order_id on app.money_in
  for each row execute function app.tg_opening_order_no_money();
create trigger money_in_allocation_opening_no_money before insert or update of order_line_id on app.money_in_allocation
  for each row execute function app.tg_opening_order_no_money();


-- 4. Nạp ghi danh: cột hoc_phi_con_du_dong bắt buộc, sinh đơn đầu kỳ khi còn giờ. (bản trước: 20261208000813_nap_phhs_ghi_danh_so_du_luat_moi.sql)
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
  -- Luật đơn đầu kỳ (anh chốt 23:49): cột học phí còn dư BẮT BUỘC, số đồng không âm; thiếu thì dòng Lỗi (không có đường nhập tay).
  -- Tiền còn lại không gộp vào thu thừa của Số dư.
  if app.import_txt(p_row, 'hoc_phi_con_du_dong') is null then
    perform app.raise_error('HMT_NAP_THIEU_COT', 'Thiếu giá trị cột hoc_phi_con_du_dong (học phí còn dư của ghi danh, đồng; không còn thì ghi 0).');
  end if;
  v_amount := app.import_num(p_row, 'hoc_phi_con_du_dong')::bigint;
  if v_amount < 0 then
    perform app.raise_error('HMT_NAP_TIEN_AM', 'Học phí còn dư không được âm.');
  end if;
  -- Còn tiền mà hết giờ thì không tính được đơn giá đầu kỳ: sửa ở file nguồn.
  if v_amount > 0 and v_remaining = 0 then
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
  perform app.add_opening_hours(v_id, v_remaining, 'NAP-' || to_char(now(), 'YYYYMMDD'));
  insert into app.legacy_enrollment_check (enrollment_id, branch_id, class_id, student_id, student_legacy_ref, class_legacy_ref, session_hours,
                                           studied_before_hours, planned_hours, studied_hours, remaining_hours, source_tab, source_row)
  values (v_id, st.branch_id, c.id, st.id, v_student_ref, v_class_ref, v_hours, coalesce(app.import_num(p_row, 'gio_da_hoc_cu', false), 0),
          v_planned, v_studied, v_remaining, app.import_txt(p_row, 'nguon_tab'), nullif(app.import_txt(p_row, 'nguon_dong'), '')::integer);
  -- Đơn đầu kỳ: chỉ khi còn giờ (đơn giá đầu kỳ = tiền còn lại ÷ giờ còn lại).
  if v_remaining > 0 then
    perform app.create_opening_order(v_id, v_remaining, v_amount);
  end if;
  return jsonb_build_object('status', 'HOP_LE', 'code', v_code, 'message', null, 'warnings', v_warnings, 'enrollment_id', v_id);
end;
$$;

-- 5. Tính hoàn phí: đơn đầu kỳ dùng tiền còn lại và đơn giá đầu kỳ. (bản trước: 20261118000450_sua_tinh_hoan_phi_t1_t2.sql)
create or replace function app.compute_refund(p_enrollment_id uuid, p_kind text, p_hours_refund numeric default null)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  e app.enrollment;
  l app.sales_order_line;
  v_paid bigint;
  v_used numeric;
  v_left numeric;
  v_fee_percent numeric;
  v_net numeric;
  v_hours numeric;
  v_base numeric;
  v_fee bigint;
  v_refund bigint;
  v_prior_base bigint;
  v_gift numeric;
  v_cap numeric;
begin
  select * into e from app.enrollment where id = p_enrollment_id;
  if e.id is null then
    perform app.raise_error('HMT_KHONG_TIM_THAY', 'Không tìm thấy ghi danh.');
  end if;
  if p_kind not in ('TOAN_BO', 'MOT_PHAN') then
    perform app.raise_error('HMT_HOAN_PHI_LOAI_SAI', 'Loại hoàn phí không hợp lệ: chọn hoàn toàn bộ hoặc hoàn một phần.');
  end if;
  select * into l from app.sales_order_line where id = e.order_line_id;
  if l.id is null then
    perform app.raise_error('HMT_HOAN_PHI_KHONG_CO_DON', 'Ghi danh này không có dòng đơn nên chưa tính được tiền hoàn (cần giá).');
  end if;
  select coalesce(sum(a.amount), 0) into v_paid from app.money_in_allocation a where a.order_line_id = l.id;
  -- Đơn đầu kỳ (mig 814): «đã đóng» là tiền còn lại chụp lúc nạp.
  if l.opening_amount is not null then
    v_paid := l.opening_amount;
  end if;
  -- Giờ đã học: tổng giờ trừ theo buổi Done (R-GIO-04), giờ tặng cũng được dùng nên đã nằm trong số này.
  select coalesce(sum(-g.hours), 0) into v_used from app.hour_ledger g where g.enrollment_id = e.id and g.entry_type = 'TRU_BUOI';
  v_left := app.enrollment_hours_balance(e.id);
  -- Sửa T1 (R-TIEN-28, R-TIEN-31): tiền gốc của các lần hoàn trước đã duyệt hoặc đã chi cho cùng ghi danh không được hoàn lần nữa.
  select coalesce(sum(r.base_amount), 0) into v_prior_base
    from app.refund_request r where r.enrollment_id = e.id and r.status_code in ('DA_DUYET', 'DA_CHI');
  -- Sửa T2 (R-TIEN-28 «Giờ tặng không hoàn»): giờ hoàn một phần không vượt giờ còn lại trừ phần giờ tặng đã cấp.
  select coalesce(sum(g.hours), 0) into v_gift from app.hour_ledger g where g.enrollment_id = e.id and g.entry_type = 'CAP_TANG';
  v_cap := greatest(v_left - v_gift, 0);
  v_fee_percent := app.get_setting('refund_processing_fee_percent', e.branch_id)::numeric;
  -- Giá sau chiết khấu mỗi giờ: thành tiền dòng ÷ số giờ mua (chiết khấu lộ trình đã nằm trong thành tiền).
  v_net := l.line_total::numeric / l.quantity;
  -- Đơn đầu kỳ: đơn giá đầu kỳ = tiền còn lại ÷ giờ còn lại (anh chốt 23:49).
  if l.opening_amount is not null then
    v_net := l.opening_amount::numeric / l.quantity;
  end if;

  if p_kind = 'TOAN_BO' then
    -- Luật R-TIEN-28: tiền hoàn tính trên giá gốc, bỏ chiết khấu lộ trình; giờ tặng không hoàn.
    v_hours := greatest(v_left, 0);
    v_base := v_paid - v_used * l.unit_price - v_prior_base;
    -- Đơn đầu kỳ (ngoại lệ R-TIEN-28, anh chốt 23:49): tiền còn lại − giờ học sau ngày chốt × đơn giá đầu kỳ. Giờ trừ buổi của ghi danh
    -- nạp đều sau ngày chốt (giờ trước đó đã nằm trong số dư đầu kỳ).
    if l.opening_amount is not null then
      v_base := v_paid - v_used * v_net - v_prior_base;
    end if;
  else
    -- Luật R-TIEN-31: hoàn một phần = giờ hoàn × giá sau chiết khấu.
    v_hours := p_hours_refund;
    if v_hours is null or v_hours <= 0 or v_hours > v_cap then
      perform app.raise_error('HMT_HOAN_PHI_GIO_SAI', 'Giờ hoàn phải lớn hơn 0 và không quá số giờ còn lại (không tính giờ tặng).');
    end if;
    v_base := v_hours * v_net;
  end if;

  -- Phí xử lý tính trên số còn lại (R-TIEN-28), làm tròn đồng.
  v_fee := round(v_base * v_fee_percent / 100); -- allow-number: đổi phần trăm sang tỉ lệ
  v_refund := round(v_base)::bigint - v_fee;
  if v_refund <= 0 then
    perform app.raise_error('HMT_HOAN_PHI_KHONG_CON_TIEN', 'Không còn tiền để hoàn sau khi trừ giờ đã học và phí xử lý.');
  end if;

  return jsonb_build_object('paid_amount', v_paid, 'hours_used', v_used, 'unit_price_base', case when l.opening_amount is not null then round(v_net) else l.unit_price end, 'unit_price_net', v_net,
                            'hours_refund', v_hours, 'base_amount', round(v_base)::bigint, 'fee_percent', v_fee_percent,
                            'fee_amount', v_fee, 'refund_amount', v_refund);
end;
$$;

-- 6. Số dư khi dừng học: đơn đầu kỳ dùng đơn giá đầu kỳ. (bản trước: 20261118000456_sua_t5_dung_hoc_tru_da_hoan.sql)
create or replace function app.compute_stop_balance(p_enrollment_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  e app.enrollment;
  l app.sales_order_line;
  v_left numeric;
  v_granted numeric;
  v_used numeric;
  v_paid_left numeric;
  v_net numeric;
  v_refunded numeric;
begin
  select * into e from app.enrollment where id = p_enrollment_id;
  select * into l from app.sales_order_line where id = e.order_line_id;
  if l.id is null then
    perform app.raise_error('HMT_DUNG_HOC_KHONG_CO_DON', 'Ghi danh này không có dòng đơn nên chưa tính được số dư (cần giá).');
  end if;
  v_left := greatest(app.enrollment_hours_balance(e.id), 0);
  select coalesce(sum(g.hours), 0) into v_granted from app.hour_ledger g where g.enrollment_id = e.id and g.entry_type in ('CAP_MUA', 'DAU_KY');
  select coalesce(sum(-g.hours), 0) into v_used from app.hour_ledger g where g.enrollment_id = e.id and g.entry_type = 'TRU_BUOI';
  -- Luật R-GD-16: giờ tặng còn lại bị huỷ, không quy ra tiền; coi giờ tặng được dùng sau cùng.
  -- Sửa T5 (R-TIEN-28, R-GD-16): giờ mua đã hoàn một phần (yêu cầu hoàn phí đã duyệt, đã chi) không còn để quy thành số dư, nếu không tiền bị trả hai lần.
  select coalesce(sum(r.hours_refund), 0) into v_refunded
    from app.refund_request r where r.enrollment_id = e.id and r.kind_code = 'MOT_PHAN' and r.status_code in ('DA_DUYET', 'DA_CHI');
  v_paid_left := greatest(least(v_granted - v_used - v_refunded, v_left), 0);
  v_net := l.line_total::numeric / l.quantity;
  -- Đơn đầu kỳ (mig 814): đơn giá đầu kỳ = tiền còn lại ÷ giờ còn lại.
  if l.opening_amount is not null then
    v_net := l.opening_amount::numeric / l.quantity;
  end if;
  return jsonb_build_object('hours_left', v_left, 'hours_paid_left', v_paid_left, 'hours_cancelled', v_left - v_paid_left,
                            'unit_price_net', round(v_net, 2), -- allow-number: làm tròn 2 chữ số thập phân của đơn giá
                            'balance_amount', round(v_paid_left * v_net)::bigint);
end;
$$;

-- 7. Chụp môn, khối từ gói: bỏ qua dòng đầu kỳ. (bản trước: 20261126000676_dong_tang_tinh_tien.sql)
create or replace function app.tg_sales_line_snapshot()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  p app.sales_package;
begin
  if TG_TABLE_NAME = 'sales_order_line' then
    if (to_jsonb(new) ->> 'quotation_line_id') is not null then
      select q.subject_code, q.grade_code, q.is_gift_line, q.list_unit_price
        into new.subject_code, new.grade_code, new.is_gift_line, new.list_unit_price
        from app.quotation_line q where q.id = (to_jsonb(new) ->> 'quotation_line_id')::uuid;
      return new;
    end if;
  end if;
  -- Dòng đơn đầu kỳ (mig 814) không có gói bán: giữ môn chép từ ghi danh.
  if new.package_id is null then
    return new;
  end if;
  select * into p from app.sales_package where id = new.package_id;
  new.subject_code := p.subject_code;
  new.grade_code := nullif(new.grade_code, '');
  if new.grade_code is null then
    if cardinality(p.grade_codes) = 1 then
      new.grade_code := p.grade_codes[1];
    end if;
  elsif not new.grade_code = any (p.grade_codes) then
    perform app.raise_error('HMT_KHOI_KHONG_THUOC_SAN_PHAM',
      format('Dòng %s: khối đã chọn không thuộc sản phẩm %s.', new.line_no, p.code));
  end if;
  return new;
end;
$$;

-- 8a. Danh sách đơn: lọc và trả loại đơn đầu kỳ. (bản trước: 20261129000716_list_orders_da_chuyen_phi.sql)
create or replace function app.list_orders(
  p_filters jsonb default '{}'::jsonb, p_sort text default 'created_desc', p_limit integer default null, p_offset integer default 0)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_scope text := app.permission_scope('SALES_ORDER', 'XEM');
  v_my_branch uuid := app.current_branch_id();
  v_limit integer := least(greatest(coalesce(p_limit, app.get_setting_int('list_page_size_default')), 1),
                           app.get_setting_int('list_page_size_max'));
  v_offset integer := greatest(coalesce(p_offset, 0), 0);
  v_q text := app.fold_text(nullif(btrim(coalesce(p_filters ->> 'q', '')), ''));
  v_status text[] := array(select jsonb_array_elements_text(p_filters -> 'status'));
  v_branch uuid := nullif(p_filters ->> 'branch_id', '')::uuid;
  -- C95: người lập của bản ghi; dùng để mở một nhóm Group By «Sale».
  v_creator uuid := nullif(p_filters ->> 'creator_id', '')::uuid;
  v_opp uuid := nullif(p_filters ->> 'opportunity_id', '')::uuid;
  v_quo uuid := nullif(p_filters ->> 'quotation_id', '')::uuid;
  -- C-27-21: đơn của một phiếu tái tục (nút «Đơn hàng» trên phiếu).
  v_ticket uuid := nullif(p_filters ->> 'upsale_ticket_id', '')::uuid;
  v_parent uuid := nullif(p_filters ->> 'parent_id', '')::uuid;
  -- Mig 814: loại đơn (true = chỉ đơn đầu kỳ, false = chỉ đơn bán; trống = cả hai).
  v_opening boolean := nullif(p_filters ->> 'is_opening', '')::boolean;
  v_mine boolean := coalesce((p_filters ->> 'mine')::boolean, false);
  v_waiting boolean := coalesce((p_filters ->> 'waiting_me')::boolean, false);
  v_from timestamptz := nullif(p_filters ->> 'created_from', '')::timestamptz;
  v_to timestamptz := nullif(p_filters ->> 'created_to', '')::timestamptz;
  v_result jsonb;
begin
  if v_scope is null then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền xem danh sách đơn hàng.');
  end if;
  -- not materialized: f dùng hai lần (đếm và lấy trang).
  with f as not materialized (
    select o.*
      from app.sales_order o
     where (v_scope = 'TOAN_HE_THONG' or (v_scope = 'CO_SO' and o.branch_id = v_my_branch))
       and (v_q is null or o.search_text like '%' || v_q || '%')
       and (cardinality(v_status) = 0 or o.status_code = any (v_status))
       and (v_branch is null or o.branch_id = v_branch)
       and (v_creator is null or o.created_by = v_creator)
       and (v_opp is null or o.opportunity_id = v_opp)
       and (v_quo is null or o.quotation_id = v_quo)
       and (v_ticket is null or o.renewal_ticket_id = v_ticket)
       and (v_parent is null or o.parent_id = v_parent)
       and (v_opening is null or o.is_opening = v_opening)
       and (not v_mine or o.created_by = auth.uid())
       and (not v_waiting or (o.status_code = 'DA_TRINH' and (o.assigned_approver_id = auth.uid() or o.approval_route = 'TRUONG_CS' and (select app.is_branch_manager_at(auth.uid(), 'SALES_ORDER', o.branch_id)))))
       and (v_from is null or o.created_at >= v_from)
       and (v_to is null or o.created_at < v_to)
  ),
  page as (
    select * from f
     order by case when p_sort = 'created_asc' then f.created_at end asc,
              case when p_sort = 'total_desc' then f.total_amount end desc,
              f.created_at desc, f.id
     limit v_limit offset v_offset
  )
  select jsonb_build_object(
           'total', (select count(*) from f),
           'rows', coalesce(jsonb_agg(jsonb_build_object(
             'id', p.id, 'code', p.code, 'status_code', p.status_code,
             'status', (select c.name from app.catalog_item c where c.catalog_code = 'ORDER_STATUS' and c.code = p.status_code),
             'parent_id', p.parent_id, 'parent_code', par.code, 'parent_name', par.full_name, 'parent_phone', par.phone,
             'opportunity_id', p.opportunity_id, 'opportunity_code', op.code,
             'quotation_id', p.quotation_id, 'quotation_code', q.code,
             'student_name', (select coalesce(s.full_name, v.full_name) from app.sales_order_line l
                                left join app.prospect_student_v v on v.id = l.prospect_student_id
                                left join app.student s on s.id = l.student_id
                               where l.order_id = p.id order by l.line_no limit 1),
             -- Tên các em theo thứ tự dòng, không trùng; chỉ gom cho các đơn của trang đang hiện (p là trang, không quét cả bảng).
             'student_names', (select coalesce(jsonb_agg(x.nm order by x.first_line), '[]'::jsonb)
                                 from (select coalesce(s.full_name, v.full_name) as nm, min(l.line_no) as first_line
                                         from app.sales_order_line l
                                         left join app.prospect_student_v v on v.id = l.prospect_student_id
                                         left join app.student s on s.id = l.student_id
                                        where l.order_id = p.id and coalesce(s.full_name, v.full_name) is not null
                                        group by coalesce(s.full_name, v.full_name)) x),
             'line_count', (select count(*) from app.sales_order_line l where l.order_id = p.id),
             'total_amount', p.total_amount, 'needs_acknowledgement', p.needs_acknowledgement, 'is_opening', p.is_opening,
             -- Tiền đã thu của đơn (khoản tiền vào, kể cả khoản âm hoàn tác) cho cột «Đã thu», «Còn phải thu», «Thu tiền» của canvas BH06; chỉ tính cho đơn của trang đang hiện.
             'paid_amount', (select coalesce(sum(m.amount), 0)::bigint from app.money_in m where m.order_id = p.id),
             'fee_transferred_at', p.fee_transferred_at,
             'submitted_at', p.submitted_at, 'approved_at', p.approved_at, 'created_at', p.created_at, 'branch_code', b.code,
             'created_by_name', app.staff_display_name(p.created_by),
             'approver_name', app.staff_display_name(p.assigned_approver_id))
             order by case when p_sort = 'created_asc' then p.created_at end asc,
                      case when p_sort = 'total_desc' then p.total_amount end desc,
                      p.created_at desc, p.id), '[]'::jsonb))
    into v_result
    from page p
    join app.branch b on b.id = p.branch_id
    join app.parent par on par.id = p.parent_id
    left join app.opportunity op on op.id = p.opportunity_id
    left join app.quotation q on q.id = p.quotation_id;
  return v_result;
end;
$$;

-- 8b. Đếm nhóm đơn: cùng bộ lọc loại đơn. (bản trước: 20261128000713_tai_tuc_bo_giai_doan_theo_config.sql)
create or replace function app.order_group_counts(p_filters jsonb default '{}'::jsonb, p_fields text[] default array[]::text[])
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_scope text := app.permission_scope('SALES_ORDER', 'XEM');
  v_my_branch uuid := app.current_branch_id();
  v_q text := app.fold_text(nullif(btrim(coalesce(p_filters ->> 'q', '')), ''));
  v_status text[] := array(select jsonb_array_elements_text(p_filters -> 'status'));
  v_branch uuid := nullif(p_filters ->> 'branch_id', '')::uuid;
  -- C95: người lập của bản ghi; dùng để mở một nhóm Group By «Sale».
  v_creator uuid := nullif(p_filters ->> 'creator_id', '')::uuid;
  v_opp uuid := nullif(p_filters ->> 'opportunity_id', '')::uuid;
  v_quo uuid := nullif(p_filters ->> 'quotation_id', '')::uuid;
  -- C-27-21: đơn của một phiếu tái tục (nút «Đơn hàng» trên phiếu).
  v_ticket uuid := nullif(p_filters ->> 'upsale_ticket_id', '')::uuid;
  v_parent uuid := nullif(p_filters ->> 'parent_id', '')::uuid;
  -- Mig 814: loại đơn (true = chỉ đơn đầu kỳ, false = chỉ đơn bán; trống = cả hai).
  v_opening boolean := nullif(p_filters ->> 'is_opening', '')::boolean;
  v_mine boolean := coalesce((p_filters ->> 'mine')::boolean, false);
  v_waiting boolean := coalesce((p_filters ->> 'waiting_me')::boolean, false);
  v_from timestamptz := nullif(p_filters ->> 'created_from', '')::timestamptz;
  v_to timestamptz := nullif(p_filters ->> 'created_to', '')::timestamptz;
  v_f1 text := p_fields[1];
  v_f2 text := p_fields[2]; -- allow-number: luật Group By tối đa hai cấp (K1_nhom), không phải số nghiệp vụ cấu hình
  v_result jsonb;
begin
  -- Luật: quyền xem đơn hàng.
  if v_scope is null then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền xem danh sách đơn hàng.');
  end if;
  -- Luật Đ35: chỉ nhóm theo trường cho phép, tối đa hai cấp, hai cấp khác nhau.
  if coalesce(cardinality(p_fields), 0) not between 1 and 2 -- allow-number: luật Group By tối đa hai cấp (K1_nhom), không phải số nghiệp vụ cấu hình
     or exists (select from unnest(p_fields) x where x not in ('status', 'branch', 'sale'))
     or (v_f2 is not null and v_f1 = v_f2) then
    perform app.raise_error('HMT_NHOM_SAI', 'Chọn một hoặc hai trường nhóm khác nhau (tình trạng, cơ sở, sale).');
  end if;
  with f as not materialized (
    select o.*
      from app.sales_order o
     where (v_scope = 'TOAN_HE_THONG' or (v_scope = 'CO_SO' and o.branch_id = v_my_branch))
       and (v_q is null or o.search_text like '%' || v_q || '%')
       and (cardinality(v_status) = 0 or o.status_code = any (v_status))
       and (v_branch is null or o.branch_id = v_branch)
       and (v_creator is null or o.created_by = v_creator)
       and (v_opp is null or o.opportunity_id = v_opp)
       and (v_quo is null or o.quotation_id = v_quo)
       and (v_ticket is null or o.renewal_ticket_id = v_ticket)
       and (v_parent is null or o.parent_id = v_parent)
       and (v_opening is null or o.is_opening = v_opening)
       and (not v_mine or o.created_by = auth.uid())
       and (not v_waiting or (o.status_code = 'DA_TRINH' and (o.assigned_approver_id = auth.uid() or o.approval_route = 'TRUONG_CS' and (select app.is_branch_manager_at(auth.uid(), 'SALES_ORDER', o.branch_id)))))
       and (v_from is null or o.created_at >= v_from)
       and (v_to is null or o.created_at < v_to)
  ),
  keyed as (
    select case v_f1 when 'status' then f.status_code when 'branch' then f.branch_id::text when 'sale' then f.created_by::text end as k1,
           case v_f2 when 'status' then f.status_code when 'branch' then f.branch_id::text when 'sale' then f.created_by::text end as k2
      from f
  ),
  grouped as (select k1, k2, count(*) as n from keyed group by k1, k2)
  select jsonb_build_object(
           'total', (select coalesce(sum(n), 0) from grouped),
           'groups', coalesce(jsonb_agg(jsonb_build_object(
             'k1', coalesce(g.k1, ''), 'l1', app.order_group_label(v_f1, g.k1),
             'k2', case when v_f2 is null then null else coalesce(g.k2, '') end,
             'l2', case when v_f2 is null then null else app.order_group_label(v_f2, g.k2) end,
             'count', g.n) order by g.k1 nulls first, g.k2 nulls first), '[]'::jsonb))
    into v_result
    from grouped g;
  return v_result;
end;
$$;

-- 8c. Xuất đơn: cùng bộ lọc loại đơn. (bản trước: 20261129000717_xuat_nhom_loc_theo_phieu.sql)
create or replace function app.export_orders(p_filters jsonb default '{}'::jsonb)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_scope text := app.permission_scope('SALES_ORDER', 'XUAT');
  v_my_branch uuid := app.current_branch_id();
  v_q text := app.fold_text(nullif(btrim(coalesce(p_filters ->> 'q', '')), ''));
  v_status text[] := array(select jsonb_array_elements_text(p_filters -> 'status'));
  v_branch uuid := nullif(p_filters ->> 'branch_id', '')::uuid;
  v_opp uuid := nullif(p_filters ->> 'opportunity_id', '')::uuid;
  v_quo uuid := nullif(p_filters ->> 'quotation_id', '')::uuid;
  v_parent uuid := nullif(p_filters ->> 'parent_id', '')::uuid;
  -- Mig 814: loại đơn (true = chỉ đơn đầu kỳ, false = chỉ đơn bán; trống = cả hai).
  v_opening boolean := nullif(p_filters ->> 'is_opening', '')::boolean;
  v_ticket uuid := nullif(p_filters ->> 'upsale_ticket_id', '')::uuid;
  v_mine boolean := coalesce((p_filters ->> 'mine')::boolean, false);
  v_waiting boolean := coalesce((p_filters ->> 'waiting_me')::boolean, false);
  v_from timestamptz := nullif(p_filters ->> 'created_from', '')::timestamptz;
  v_to timestamptz := nullif(p_filters ->> 'created_to', '')::timestamptz;
  v_max integer := app.get_setting_int('export_max_rows');
  v_total bigint;
  v_rows jsonb;
  v_count integer;
begin
  -- Phạm vi dòng lấy từ quyền Xuất, không phải Xem.
  if v_scope is null then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền xuất danh sách đơn hàng.');
  end if;
  select count(*) into v_total
    from app.sales_order o
   where (v_scope = 'TOAN_HE_THONG' or o.branch_id = v_my_branch)
     and (v_q is null or o.search_text like '%' || v_q || '%')
     and (cardinality(v_status) = 0 or o.status_code = any (v_status))
     and (v_branch is null or o.branch_id = v_branch)
     and (v_opp is null or o.opportunity_id = v_opp)
     and (v_quo is null or o.quotation_id = v_quo)
     and (v_parent is null or o.parent_id = v_parent)
     and (v_ticket is null or o.renewal_ticket_id = v_ticket)
     and (not v_mine or o.created_by = auth.uid())
     and (not v_waiting or (o.status_code = 'DA_TRINH' and (o.assigned_approver_id = auth.uid() or o.approval_route = 'TRUONG_CS' and (select app.is_branch_manager_at(auth.uid(), 'SALES_ORDER', o.branch_id)))))
     and (v_from is null or o.created_at >= v_from)
     and (v_to is null or o.created_at < v_to);
  with f as (
    select o.*
      from app.sales_order o
     where (v_scope = 'TOAN_HE_THONG' or o.branch_id = v_my_branch)
       and (v_q is null or o.search_text like '%' || v_q || '%')
       and (cardinality(v_status) = 0 or o.status_code = any (v_status))
       and (v_branch is null or o.branch_id = v_branch)
       and (v_opp is null or o.opportunity_id = v_opp)
       and (v_quo is null or o.quotation_id = v_quo)
       and (v_parent is null or o.parent_id = v_parent)
       and (v_opening is null or o.is_opening = v_opening)
       and (v_ticket is null or o.renewal_ticket_id = v_ticket)
       and (not v_mine or o.created_by = auth.uid())
       and (not v_waiting or (o.status_code = 'DA_TRINH' and (o.assigned_approver_id = auth.uid() or o.approval_route = 'TRUONG_CS' and (select app.is_branch_manager_at(auth.uid(), 'SALES_ORDER', o.branch_id)))))
       and (v_from is null or o.created_at >= v_from)
       and (v_to is null or o.created_at < v_to)
     order by o.created_at desc, o.id
     limit v_max
  )
  select coalesce(jsonb_agg(jsonb_build_object(
           'code', f.code,
           'status', (select c.name from app.catalog_item c where c.catalog_code = 'ORDER_STATUS' and c.code = f.status_code),
           'parent_name', par.full_name, 'parent_phone', par.phone, 'opportunity', op.code, 'quotation', q.code,
           'students', (select string_agg(distinct coalesce(s.full_name, v.full_name), '; ') from app.sales_order_line l
                          left join app.prospect_student_v v on v.id = l.prospect_student_id
                          left join app.student s on s.id = l.student_id where l.order_id = f.id),
           'total_amount', f.total_amount, 'submitted_at', f.submitted_at, 'approved_at', f.approved_at,
           'branch', b.code, 'created_by', app.staff_display_name(f.created_by), 'created_at', f.created_at)
           order by f.created_at desc, f.id), '[]'::jsonb),
         count(*)::integer
    into v_rows, v_count
    from f
    join app.branch b on b.id = f.branch_id
    join app.parent par on par.id = f.parent_id
    left join app.opportunity op on op.id = f.opportunity_id
    left join app.quotation q on q.id = f.quotation_id;
  perform app.log_export('SALES_ORDER', p_filters, v_count);
  return jsonb_build_object('total', v_total, 'exported', v_count, 'truncated', v_total > v_count, 'rows', v_rows);
end;
$$;

-- 9a. Cổng phụ huynh, giờ và đơn: ẩn đơn đầu kỳ. (bản trước: 20261129000715_chuyen_phi_dong_don_cu.sql)
create or replace function app.ph_hours_orders(p_student_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_branch uuid := app.portal_require_student(p_student_id);
  v_today date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
  v_left numeric;
  v_weekly numeric;
  v_end date;
  v_orders jsonb;
  v_receipts jsonb;
begin
  -- Giờ còn và giờ học mỗi tuần.
  select coalesce(sum(h.hours), 0) into v_left
    from app.hour_ledger h join app.enrollment e on e.id = h.enrollment_id
   where e.student_id = p_student_id and e.status_code in ('DA_XEP_LOP', 'DANG_HOC');
  select coalesce(sum(extract(epoch from (s.end_time - s.start_time)) / 3600.0 / s.repeat_weeks), 0) into v_weekly -- allow-number: 3600 giây một giờ
    from app.class_slot s
   where s.is_active and s.class_id in (select ec.class_id from app.enrollment e join app.enrollment_class ec on ec.enrollment_id = e.id and ec.end_date is null
                                         where e.student_id = p_student_id and e.status_code in ('DA_XEP_LOP', 'DANG_HOC'));
  if v_left > 0 and v_weekly > 0 then
    v_end := v_today + ceil(v_left / v_weekly * 7)::integer; -- allow-number: 7 ngày một tuần
  end if;
  -- Đơn của phụ huynh có dòng dành cho em (Đã duyệt).
  select coalesce(jsonb_agg(x.j order by x.created_at desc), '[]'::jsonb) into v_orders
    from (select o.created_at, jsonb_build_object(
            'id', o.id, 'code', o.code,
            'name', (select string_agg(l.package_name, ', ' order by l.line_no) from app.sales_order_line l where l.order_id = o.id and l.student_id = p_student_id),
            'hours', (select sum(l.quantity + l.gifted_quantity) from app.sales_order_line l where l.order_id = o.id and l.student_id = p_student_id and l.unit_code = 'GIO'),
            'total', o.total_amount, 'paid', app.order_paid_amount(o.id), 'remaining', case when o.fee_transferred_at is null then greatest(o.total_amount - app.order_paid_amount(o.id), 0) else 0 end,
            'status', case when o.fee_transferred_at is not null then 'DA_CHUYEN_PHI' end) as j
            from app.sales_order o
           where o.status_code = 'DA_DUYET' and not o.is_opening and o.parent_id in (select app.portal_parent_ids())
             and exists (select 1 from app.sales_order_line l where l.order_id = o.id and l.student_id = p_student_id)
           order by o.created_at desc limit 20) x; -- allow-number: trần số đơn hiện trên màn
  select coalesce(jsonb_agg(r.j order by r.paid_on desc), '[]'::jsonb) into v_receipts
    from (select rc.paid_on, jsonb_build_object('code', rc.code, 'paid_on', rc.paid_on, 'amount', rc.amount, 'order_code', o.code) as j
            from app.receipt rc join app.sales_order o on o.id = rc.order_id
           where rc.status_code = 'DA_DUYET' and rc.parent_id in (select app.portal_parent_ids())
             and exists (select 1 from app.sales_order_line l where l.order_id = o.id and l.student_id = p_student_id)
           order by rc.paid_on desc limit 5) r; -- allow-number: năm phiếu thu gần nhất theo khung PH03
  return jsonb_build_object('hours_left', v_left, 'projected_end', v_end,
                            'is_low', v_left <= app.portal_low_hours_threshold(v_branch),
                            'orders', v_orders, 'receipts', v_receipts);
end;
$$;

-- 9b. Cổng phụ huynh, chi tiết đơn: ẩn đơn đầu kỳ. (bản trước: 20261129000715_chuyen_phi_dong_don_cu.sql)
create or replace function app.ph_order(p_order_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  o app.sales_order;
  v_paid bigint;
begin
  select * into o from app.sales_order where id = p_order_id and parent_id in (select app.portal_parent_ids()) and status_code = 'DA_DUYET' and not is_opening;
  -- Luật quyền riêng: đơn người khác báo như không có.
  if o.id is null then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền xem dữ liệu này.');
  end if;
  perform app.require_feature('HOC_TAP', o.branch_id);
  v_paid := app.order_paid_amount(o.id);
  return jsonb_build_object(
    'code', o.code,
    'name', (select string_agg(l.package_name, ', ' order by l.line_no) from app.sales_order_line l where l.order_id = o.id),
    'hours', (select sum(l.quantity + l.gifted_quantity) from app.sales_order_line l where l.order_id = o.id and l.unit_code = 'GIO'),
    'total', o.total_amount, 'paid', v_paid, 'remaining', case when o.fee_transferred_at is null then greatest(o.total_amount - v_paid, 0) else 0 end,
    'status', case when o.fee_transferred_at is not null then 'DA_CHUYEN_PHI' when v_paid >= o.total_amount then 'DA_THU_DU' else 'CON_THIEU' end,
    'receipts', (select coalesce(jsonb_agg(jsonb_build_object('code', rc.code, 'paid_on', rc.paid_on, 'amount', rc.amount) order by rc.paid_on desc), '[]'::jsonb)
                   from app.receipt rc where rc.order_id = o.id and rc.status_code = 'DA_DUYET'));
end;
$$;
