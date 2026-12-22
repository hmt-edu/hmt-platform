-- Mig 932 (Chat 09:50 22/12; Q-104 anh OK 09:20): cập nhật «học phí còn dư» (tiền còn lại đầu kỳ) cho ghi danh ĐÃ NẠP.
-- Bối cảnh: ghi danh nạp từ dữ liệu cũ có đơn đầu kỳ (mig 814): đơn 0 đồng, một dòng ghi giờ còn lại (quantity) và tiền còn lại
-- (sales_order_line.opening_amount). File cũ để cột học phí còn dư gần như toàn 0, nay tính lại theo Q-104 (giờ còn lại × đơn giá sau
-- ưu đãi) và cần ghi vào ghi danh đã nạp mà không nạp lại.
-- Làm gì: app.update_opening_amounts(dòng, ghi thật?) nhận mảng {ma_ghi_danh_cu, hoc_phi_con_du_dong[, row]}; mỗi dòng sửa
-- opening_amount của dòng đơn đầu kỳ, đúng chỗ app.import_one_enrollment ghi khi nạp mới (app.create_opening_order). Không đụng giờ,
-- sổ giờ, công nợ, thu thừa (Số dư nằm ở sổ riêng, không đổi).
-- Ai gọi: chỉ Quản trị (ADMIN · Tạo, như nạp dữ liệu cũ), qua rpc: dùng được cả bản chính (không cần quyền máy chủ).
-- Luật:
--   R1 chỉ ghi danh có legacy_ref (ghi danh nạp); tìm theo ma_ghi_danh_cu.
--   R2 ghi danh còn đơn đầu kỳ 0 đồng Đã duyệt, chưa có phiếu thu, chưa có khoản tiền vào gắn đơn.
--   R3 sổ giờ chưa có dòng nào ngoài DAU_KY (chưa điểm danh trừ giờ, chưa điều chỉnh, dừng, hoàn): số tiền đã dùng tính đơn giá thì không sửa.
--   R4 ghi danh đã kết thúc (Dừng, Hoàn phí, Chuyển lớp, Hoàn thành) không sửa.
--   R5 số tiền: đồng nguyên, không âm (cùng câu lỗi như nạp); còn tiền mà không có đơn đầu kỳ (hết giờ) thì báo lỗi như nạp.
--   R6 chạy lại cùng số thì không đổi gì (trạng thái GIU), không ghi lịch sử thừa.
--   R7 mỗi lần đổi ghi một sự kiện «SUA» vào dòng thời gian đơn (số cũ → số mới); trigger nhật ký ghi dòng đơn đổi.
--   R8 p_commit = false: xem trước, không ghi gì. Mỗi dòng một giao dịch con: dòng lỗi không làm hỏng dòng khác.
-- Kết quả: {total, doi, giu, loi, rows: [{row, code, status DOI|GIU|LOI, old_amount, new_amount, error_code, message}]}. Không trả mã cũ,
-- không tên, không SĐT.
-- Khoá dòng đơn: đơn đầu kỳ đã Đã duyệt nên trigger app.tg_sales_order_child_lock chặn sửa dòng; thêm cờ giao dịch hmt.opening_fix
-- (chỉ hàm này bật, chỉ cho UPDATE dòng đơn) thay vì bật cờ migration chung.
-- Chỉ mục: không thêm. enrollment(legacy_ref) có chỉ mục (apply_standard), hour_ledger(enrollment_id, seq), receipt(order_id, status_code).

-- ---------------------------------------------------------------------------
-- 1. Trigger khoá dòng đơn: thân giữ nguyên mig 051, thêm cờ hmt.opening_fix cho UPDATE dòng đơn.
-- ---------------------------------------------------------------------------
create or replace function app.tg_sales_order_child_lock()
returns trigger
language plpgsql
set search_path = ''
as $$
declare
  v_status text;
begin
  if TG_TABLE_NAME in ('sales_order_line', 'sales_order_installment') then
    select o.status_code into v_status from app.sales_order o where o.id = coalesce(new.order_id, old.order_id);
  else
    select o.status_code into v_status
      from app.sales_order_line l join app.sales_order o on o.id = l.order_id where l.id = coalesce(new.line_id, old.line_id);
  end if;
  if v_status is distinct from 'NHAP' and not app.is_migration()
     and not (coalesce(current_setting('hmt.order_cancel', true), '') = 'on' and TG_TABLE_NAME = 'sales_order_line' and TG_OP = 'UPDATE')
     and not (coalesce(current_setting('hmt.order_approve', true), '') = 'on'
              and TG_TABLE_NAME in ('sales_order_installment', 'sales_order_line') and TG_OP = 'UPDATE')
     -- Mig 932: app.update_opening_amounts sửa tiền còn lại của dòng đơn đầu kỳ.
     and not (coalesce(current_setting('hmt.opening_fix', true), '') = 'on' and TG_TABLE_NAME = 'sales_order_line' and TG_OP = 'UPDATE') then
    perform app.raise_error('HMT_DON_DA_KHOA', 'Đơn đã trình hoặc đã khoá: dòng và lịch đóng tiền không sửa được.');
  end if;
  return coalesce(new, old);
end;
$$;

-- ---------------------------------------------------------------------------
-- 2. Một dòng
-- ---------------------------------------------------------------------------
-- Làm gì: kiểm và (khi p_commit) ghi tiền còn lại đầu kỳ cho một ghi danh nạp. Ai gọi: app.update_opening_amounts (nội bộ).
-- Đầu vào: dòng {ma_ghi_danh_cu, hoc_phi_con_du_dong}. Kết quả: {code, status DOI|GIU, old_amount, new_amount}. Lỗi có mã.
create or replace function app.update_opening_amount_one(p_row jsonb, p_commit boolean)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_legacy text := app.import_txt(p_row, 'ma_ghi_danh_cu');
  e app.enrollment;
  o app.sales_order;
  l app.sales_order_line;
  v_money numeric;
  v_amount bigint;
begin
  -- R1: chỉ ghi danh nạp, tìm theo mã cũ.
  if v_legacy is null then
    perform app.raise_error('HMT_NAP_THIEU_COT', 'Thiếu cột ma_ghi_danh_cu.');
  end if;
  select * into e from app.enrollment where legacy_ref = v_legacy order by created_at, id limit 1;
  if e.id is null then
    perform app.raise_error('HMT_NAP_GHI_DANH_CHUA_CO', 'Không tìm thấy ghi danh đã nạp theo ma_ghi_danh_cu.');
  end if;
  -- R5: số tiền như cột học phí còn dư khi nạp (mig 814, 821).
  if app.import_txt(p_row, 'hoc_phi_con_du_dong') is null then
    perform app.raise_error('HMT_NAP_THIEU_COT', 'Thiếu giá trị cột hoc_phi_con_du_dong (học phí còn dư của ghi danh, đồng; không còn thì ghi 0).');
  end if;
  v_money := app.import_num(p_row, 'hoc_phi_con_du_dong');
  if v_money <> trunc(v_money) then
    perform app.raise_error('HMT_NAP_TIEN_SAI', 'Cột hoc_phi_con_du_dong phải là số tiền đồng nguyên, từ 0 trở lên.');
  end if;
  v_amount := v_money::bigint;
  if v_amount < 0 then
    perform app.raise_error('HMT_NAP_TIEN_AM', 'Học phí còn dư không được âm.');
  end if;
  -- R4: ghi danh đã kết thúc không sửa.
  if e.status_code in ('DUNG', 'HOAN_PHI', 'CHUYEN_LOP', 'HOAN_THANH') then
    perform app.raise_error('HMT_SO_DU_DAU_KY_KHOA', 'Ghi danh đã kết thúc (dừng, hoàn phí, chuyển lớp, hoàn thành): không sửa học phí còn dư.');
  end if;
  select * into o from app.sales_order where id = e.order_id;
  select * into l from app.sales_order_line where id = e.order_line_id;
  -- R5: không có đơn đầu kỳ (nạp lúc hết giờ): 0 đồng thì không có gì để ghi; còn tiền thì báo như khi nạp.
  if o.id is null or not o.is_opening then
    if o.id is null and v_amount = 0 then
      return jsonb_build_object('code', e.code, 'status', 'GIU', 'old_amount', null, 'new_amount', 0);
    end if;
    if o.id is null then
      perform app.raise_error('HMT_NAP_TIEN_KHONG_GIO', 'Còn học phí dư nhưng ghi danh không có đơn đầu kỳ (giờ còn lại bằng 0). Sửa file nguồn.');
    end if;
    perform app.raise_error('HMT_SO_DU_DAU_KY_KHOA', 'Ghi danh gắn đơn bán thường, không phải đơn đầu kỳ: không sửa ở đây.');
  end if;
  -- R2: đơn đầu kỳ 0 đồng, Đã duyệt, chưa có tiền vào.
  if o.status_code <> 'DA_DUYET' or o.total_amount <> 0 or l.id is null or l.opening_amount is null then
    perform app.raise_error('HMT_SO_DU_DAU_KY_KHOA', 'Đơn đầu kỳ của ghi danh không còn ở trạng thái nạp (Đã duyệt, 0 đồng): không sửa.');
  end if;
  if exists (select from app.receipt r where r.order_id = o.id) or exists (select from app.money_in m where m.order_id = o.id) then
    perform app.raise_error('HMT_SO_DU_DAU_KY_KHOA', 'Đơn đầu kỳ đã có phiếu thu hoặc khoản tiền vào: không sửa học phí còn dư.');
  end if;
  -- R3: sổ giờ chỉ có dòng đầu kỳ (chưa điểm danh trừ giờ, chưa điều chỉnh).
  if exists (select from app.hour_ledger h where h.enrollment_id = e.id and h.entry_type <> 'DAU_KY') then
    perform app.raise_error('HMT_SO_DU_DAU_KY_KHOA', 'Ghi danh đã có giao dịch giờ sau đầu kỳ (điểm danh, điều chỉnh): không sửa học phí còn dư.');
  end if;
  -- R6: cùng số thì không đổi.
  if l.opening_amount = v_amount then
    return jsonb_build_object('code', e.code, 'status', 'GIU', 'old_amount', l.opening_amount, 'new_amount', v_amount);
  end if;
  if p_commit then
    perform set_config('hmt.opening_fix', 'on', true);
    update app.sales_order_line set opening_amount = v_amount where id = l.id;
    perform set_config('hmt.opening_fix', '', true);
    -- R7: lịch sử trên dòng thời gian đơn.
    perform app.order_add_event(o.id, 'SUA', o.status_code, o.status_code,
      p_note => format('Cập nhật học phí còn dư đầu kỳ (Q-104): %s → %s đồng.', l.opening_amount, v_amount));
  end if;
  return jsonb_build_object('code', e.code, 'status', 'DOI', 'old_amount', l.opening_amount, 'new_amount', v_amount);
end;
$$;
revoke execute on function app.update_opening_amount_one(jsonb, boolean) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- 3. Cả tệp
-- ---------------------------------------------------------------------------
-- Làm gì: chạy app.update_opening_amount_one cho từng dòng, mỗi dòng một giao dịch con (R8). Ai gọi: Quản trị (ADMIN · Tạo).
-- Đầu vào: p_rows mảng dòng (tối đa import_max_rows), p_commit (false = xem trước). Kết quả: như đầu file.
create or replace function app.update_opening_amounts(p_rows jsonb, p_commit boolean default false)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_max integer := app.get_setting_int('import_max_rows');
  v_row jsonb;
  v_i integer := 0;
  v_rown integer;
  v_one jsonb;
  v_rows jsonb := '[]'::jsonb;
  v_doi integer := 0;
  v_giu integer := 0;
  v_loi integer := 0;
  v_hint text;
  v_msg text;
begin
  -- Luật: chỉ Quản trị (như nạp dữ liệu cũ).
  if not app.has_permission('ADMIN', 'TAO') then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Chỉ quản trị viên được sửa học phí còn dư đầu kỳ.');
  end if;
  if jsonb_typeof(p_rows) is distinct from 'array' or jsonb_array_length(p_rows) = 0 then
    perform app.raise_error('HMT_THIEU_THONG_TIN', 'Chưa có dòng nào.');
  end if;
  if jsonb_array_length(p_rows) > v_max then
    perform app.raise_error('HMT_QUA_NHIEU_DONG', format('Có %s dòng, tối đa %s dòng mỗi lần.', jsonb_array_length(p_rows), v_max));
  end if;
  for v_row in select value from jsonb_array_elements(p_rows) loop
    v_i := v_i + 1;
    v_rown := case when jsonb_typeof(v_row) = 'object' and (v_row ->> 'row') ~ '^[0-9]{1,9}$' then (v_row ->> 'row')::integer else v_i end;
    begin
      v_one := app.update_opening_amount_one(v_row, p_commit);
      if v_one ->> 'status' = 'DOI' then v_doi := v_doi + 1; else v_giu := v_giu + 1; end if;
      v_rows := v_rows || jsonb_build_array(v_one || jsonb_build_object('row', v_rown, 'error_code', null, 'message', null));
    exception when others then
      get stacked diagnostics v_hint = pg_exception_hint, v_msg = message_text;
      v_loi := v_loi + 1;
      v_rows := v_rows || jsonb_build_array(jsonb_build_object('row', v_rown, 'code', null, 'status', 'LOI',
        'error_code', case when v_hint like 'HMT\_%' then v_hint else 'HMT_LOI_KHAC' end,
        'message', case when v_hint like 'HMT\_%' then v_msg else 'Lỗi không xác định ở dòng này.' end));
    end;
  end loop;
  return jsonb_build_object('commit', p_commit, 'total', v_i, 'doi', v_doi, 'giu', v_giu, 'loi', v_loi, 'rows', v_rows);
end;
$$;
revoke execute on function app.update_opening_amounts(jsonb, boolean) from public, anon;
grant execute on function app.update_opening_amounts(jsonb, boolean) to authenticated;
