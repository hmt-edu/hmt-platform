-- Mig 1097 (Chat 17:33 24/12 cấp số; anh chốt Q-191 cách (a); mức CAO: nạp dữ liệu, tiền đầu kỳ, hoàn phí).
-- Bối cảnh Q-191: em không có ở file Học phí mà có ở file doanh thu là em đã đóng tiền, chưa xếp lớp: nạp «Chờ xếp lớp», file không có giờ.
-- Trước: hàm nạp ghi danh đòi đủ ba cột giờ (trống là HMT_NAP_THIEU_COT) và chặn «còn tiền mà giờ còn lại 0» (HMT_NAP_TIEN_KHONG_GIO).
-- Luật (chỉ đổi luật 08/12 23:49 ở đúng điểm này; tiền vẫn KHÔNG gộp vào thu thừa của Số dư):
--   L1 Ghi danh Chờ xếp lớp để trống CẢ BA cột gio_du_kien, gio_da_hoc, gio_con_lai: nạp được, ghi 0 giờ, bật cờ giờ chưa rõ
--      (app.legacy_enrollment_check.hours_unknown, mig 1069), cảnh báo «[GIO_CHUA_RO]». Trống một hai cột vẫn LỖI như cũ.
--   L2 Ghi danh Chờ xếp lớp còn học phí dư mà giờ còn lại 0 (trống hoặc ghi 0): nạp được, đơn đầu kỳ 0 giờ, tiền = học phí còn dư,
--      bật cờ giờ chưa rõ, cảnh báo «[TIEN_CHO_GIO]». Tình trạng khác vẫn HMT_NAP_TIEN_KHONG_GIO.
--   L3 Dòng đơn: số lượng 0 chỉ cho dòng đơn đầu kỳ (opening_amount có giá trị); dòng bán thường vẫn phải > 0.
--   L4 Hoàn học phí (đã chặn ở mig 1069), Dừng học, Chuyển phí (app.compute_stop_balance) khoá khi giờ chưa rõ: HMT_GIO_CHUA_RO.
--   L5 Điều chỉnh giờ (dòng DIEU_CHINH ở sổ giờ, mig 1069 L4): dòng đơn đầu kỳ đang 0 giờ được ghi số giờ = số dư giờ sau điều chỉnh
--      (đơn giá đầu kỳ = tiền còn lại ÷ giờ đó), rồi mới tắt cờ. Số dư sau điều chỉnh không dương thì giữ cờ, giữ 0 giờ (vẫn khoá).
-- Cách sửa: hàm nạp và compute_stop_balance vá trên THÂN ĐANG CHẠY (pg_get_functiondef), mỗi chỗ thay khớp đúng một lần, không thì dừng
--   (bài học #1733). SQL động có chủ đích: execute thân hàm đã thay, không có dữ liệu người dùng.
--   app.import_one_enrollment_one: bản 997, vá 1069. app.compute_stop_balance: bản 814. app.tg_hour_adjust_clears_unknown: bản 1069 (viết lại cả hàm).
-- Chỉ mục: không thêm (đọc theo khoá có sẵn: enrollment.order_line_id, legacy_enrollment_check.enrollment_id unique).
select set_config('hmt.migration', 'on', false);

-- L3: dòng đơn đầu kỳ được 0 giờ.
alter table app.sales_order_line drop constraint sales_order_line_quantity_check;
alter table app.sales_order_line add constraint sales_order_line_quantity_check
  check (quantity > 0 or (quantity = 0 and opening_amount is not null));

create function pg_temp.patch_fn(p_fn regprocedure, p_old text, p_new text) returns void language plpgsql as $f$
declare
  v_def text := pg_get_functiondef(p_fn);
  v_n int := (length(v_def) - length(replace(v_def, p_old, ''))) / length(p_old);
begin
  if v_n <> 1 then
    raise exception 'Mig 1097: % chỗ thay khớp % lần (phải đúng 1): thân hàm đã khác, xem lại', p_fn, v_n;
  end if;
  execute replace(v_def, p_old, p_new);
end $f$;

-- L1, L2: app.import_one_enrollment_one.
select pg_temp.patch_fn('app.import_one_enrollment_one(jsonb)'::regprocedure,
  $o$  v_end date;
$o$,
  $n$  v_end date;
  v_hours_unknown boolean := false;
$n$);
select pg_temp.patch_fn('app.import_one_enrollment_one(jsonb)'::regprocedure,
  $o$  v_planned := app.import_num(p_row, 'gio_du_kien');
  v_studied := app.import_num(p_row, 'gio_da_hoc');
  v_remaining := app.import_num(p_row, 'gio_con_lai');
$o$,
  $n$  -- Mig 1097 (L1, Q-191 a): Chờ xếp lớp để trống cả ba cột giờ thì ghi 0 giờ, bật cờ giờ chưa rõ; trống một hai cột vẫn lỗi như cũ.
  if v_status = 'CHO_XEP_LOP' and app.import_txt(p_row, 'gio_du_kien') is null and app.import_txt(p_row, 'gio_da_hoc') is null
     and app.import_txt(p_row, 'gio_con_lai') is null then
    v_planned := 0;
    v_studied := 0;
    v_remaining := 0;
    v_hours_unknown := true;
    v_warnings := v_warnings || to_jsonb('Cần xem: Chờ xếp lớp, file không ghi giờ; ghi 0 giờ, giờ chưa rõ tới khi cơ sở Điều chỉnh giờ [GIO_CHUA_RO].'::text);
  else
    v_planned := app.import_num(p_row, 'gio_du_kien');
    v_studied := app.import_num(p_row, 'gio_da_hoc');
    v_remaining := app.import_num(p_row, 'gio_con_lai');
  end if;
$n$);
select pg_temp.patch_fn('app.import_one_enrollment_one(jsonb)'::regprocedure,
  $o$  elsif v_amount > 0 and v_remaining = 0 then
$o$,
  $n$  -- Mig 1097 (L2, Q-191 a): Chờ xếp lớp đã đóng tiền mà chưa có giờ: đơn đầu kỳ 0 giờ giữ tiền, giờ chưa rõ (hoàn, dừng, chuyển phí khoá).
  elsif v_amount > 0 and v_remaining = 0 and v_status = 'CHO_XEP_LOP' then
    v_hours_unknown := true;
    v_warnings := v_warnings || to_jsonb('Cần xem: Chờ xếp lớp còn học phí dư nhưng chưa có giờ; đơn đầu kỳ 0 giờ, cơ sở Điều chỉnh giờ khi xếp lớp [TIEN_CHO_GIO].'::text);
  elsif v_amount > 0 and v_remaining = 0 then
$n$);
select pg_temp.patch_fn('app.import_one_enrollment_one(jsonb)'::regprocedure,
  $o$          lower(coalesce(app.import_txt(p_row, 'gio_chua_ro'), '')) in ('có', 'co'));$o$,
  $n$          lower(coalesce(app.import_txt(p_row, 'gio_chua_ro'), '')) in ('có', 'co') or v_hours_unknown);$n$);
select pg_temp.patch_fn('app.import_one_enrollment_one(jsonb)'::regprocedure,
  $o$    perform app.create_opening_order(v_id, v_remaining, v_amount);
  end if;
$o$,
  $n$    perform app.create_opening_order(v_id, v_remaining, v_amount);
  -- Mig 1097 (L2): đơn đầu kỳ 0 giờ cho Chờ xếp lớp có tiền mà chưa có giờ.
  elsif v_remaining = 0 and v_amount > 0 and v_status = 'CHO_XEP_LOP' and c.status_code is distinct from 'DA_DONG' then
    perform app.create_opening_order(v_id, 0, v_amount);
  end if;
$n$);

-- L4: app.compute_stop_balance (Dừng học, Chuyển phí, bảng tính trên phiếu) khoá khi giờ chưa rõ, trước phép chia cho số giờ của dòng đơn.
select pg_temp.patch_fn('app.compute_stop_balance(uuid)'::regprocedure,
  $o$    perform app.raise_error('HMT_DUNG_HOC_KHONG_CO_DON', 'Ghi danh này không có dòng đơn nên chưa tính được số dư (cần giá).');
  end if;
$o$,
  $n$    perform app.raise_error('HMT_DUNG_HOC_KHONG_CO_DON', 'Ghi danh này không có dòng đơn nên chưa tính được số dư (cần giá).');
  end if;
  -- Mig 1097 (L4): file cũ không ghi giờ (cờ mig 1069) thì chưa tính được số dư; cơ sở Điều chỉnh giờ trước.
  if exists (select from app.legacy_enrollment_check k where k.enrollment_id = e.id and k.hours_unknown) then
    perform app.raise_error('HMT_GIO_CHUA_RO',
      'Giờ chưa rõ: file cũ không ghi giờ của ghi danh này. Cơ sở đối lại giờ và Điều chỉnh giờ trước khi dừng học hoặc chuyển phí.');
  end if;
$n$);

drop function pg_temp.patch_fn(regprocedure, text, text);

-- L5: Điều chỉnh giờ ghi số giờ cho dòng đơn đầu kỳ 0 giờ rồi mới tắt cờ. NỘI BỘ (trigger, không gọi từ giao diện).
-- Ai gọi: trigger hour_ledger_dieu_chinh_tat_gio_chua_ro (mig 1069, after insert DIEU_CHINH). Thay thân bản 1069.
create or replace function app.tg_hour_adjust_clears_unknown()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_line uuid;
  v_balance numeric;
begin
  if new.entry_type <> 'DIEU_CHINH'
     or not exists (select from app.legacy_enrollment_check k where k.enrollment_id = new.enrollment_id and k.hours_unknown) then
    return new;
  end if;
  -- Mig 1097 (L5): dòng đơn đầu kỳ đang 0 giờ (Chờ xếp lớp có tiền chưa có giờ) nhận số dư giờ sau điều chỉnh làm số giờ.
  select l.id into v_line
    from app.enrollment e join app.sales_order_line l on l.id = e.order_line_id
   where e.id = new.enrollment_id and l.opening_amount is not null and l.quantity = 0;
  if v_line is not null then
    v_balance := app.enrollment_hours_balance(new.enrollment_id);
    -- Số dư không dương thì chưa có đơn giá: giữ cờ, giữ 0 giờ (hoàn, dừng, chuyển phí vẫn khoá).
    if v_balance <= 0 then
      return new;
    end if;
    -- Đơn đầu kỳ đã Đã duyệt nên trigger khoá dòng đơn chặn sửa; cờ giao dịch hmt.opening_fix (mig 932) mở riêng cho bước này.
    perform set_config('hmt.opening_fix', 'on', true);
    update app.sales_order_line set quantity = v_balance where id = v_line;
    perform set_config('hmt.opening_fix', '', true);
  end if;
  -- Mig 1069 (L4): tắt cờ giờ chưa rõ.
  update app.legacy_enrollment_check set hours_unknown = false
   where enrollment_id = new.enrollment_id and hours_unknown;
  return new;
end;
$$;
revoke execute on function app.tg_hour_adjust_clears_unknown() from public, anon, authenticated;

select set_config('hmt.migration', '', false);
