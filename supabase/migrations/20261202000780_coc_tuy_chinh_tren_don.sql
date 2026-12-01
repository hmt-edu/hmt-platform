-- Migration 780 (Code D, 02/12/2026, thẻ D6, anh Trường chốt, Chat cấp số 00:50, rủi ro CAO: tiền).
-- Đơn Nháp chọn điều khoản «cọc + phần còn lại» được nhập riêng SỐ TIỀN CỌC và HẠN PHẦN CÒN LẠI. Luật: R-TIEN-07 (sửa 02/12), R-TIEN-20.
-- Để trống = theo điều khoản như trước. Đơn đã có giữ nguyên: không điền ngược, không tính lại lịch.
-- Cách tính nợ không đổi: công nợ và quá hạn đọc app.sales_order_installment (tiền đã vào trừ lần lượt từ đợt 1; hạn = ngày duyệt + due_days),
-- mà bảng này chỉ được ghi ở app.order_refresh_totals.

select set_config('hmt.migration', 'on', false);
alter table app.sales_order
  add column deposit_amount bigint check (deposit_amount is null or deposit_amount > 0),
  add column balance_due_days integer check (balance_due_days is null or balance_due_days >= 0);
comment on column app.sales_order.deposit_amount is 'Tiền cọc nhập riêng cho đơn (đợt 1). Null: theo điều khoản thanh toán.';
comment on column app.sales_order.balance_due_days is 'Số ngày sau duyệt đơn đến hạn phần còn lại (đợt 2). Null: theo điều khoản thanh toán.';
select set_config('hmt.migration', '', false);

-- Đổi điều khoản bằng bất kỳ đường nào thì bỏ hai số riêng (chúng chỉ có nghĩa với điều khoản đã chọn lúc nhập).
create or replace function app.tg_sales_order_reset_deposit()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if new.payment_term_id is distinct from old.payment_term_id then
    new.deposit_amount := null;
    new.balance_due_days := null;
  end if;
  return new;
end;
$$;
create trigger sales_order_reset_deposit before update of payment_term_id on app.sales_order
  for each row execute function app.tg_sales_order_reset_deposit();

-- Thân chép từ migration 051, chỉ thêm nhánh đơn có số riêng.
create or replace function app.order_refresh_totals(p_order_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_o app.sales_order;
  v_total bigint;
  v_ack boolean;
  v_deposit bigint;
begin
  select * into v_o from app.sales_order where id = p_order_id;
  select coalesce(sum(line_total), 0), coalesce(bool_or(needs_acknowledgement), false)
    into v_total, v_ack from app.sales_order_line where order_id = p_order_id;
  update app.sales_order set total_amount = v_total, needs_acknowledgement = v_ack where id = p_order_id;
  delete from app.sales_order_installment where order_id = p_order_id;
  if v_o.payment_term_id is not null and v_total > 0 then
    if v_o.deposit_amount is null and v_o.balance_due_days is null then
      insert into app.sales_order_installment (order_id, seq, due_days, amount)
      select p_order_id, t.seq, t.due_days, t.amount from app.payment_term_amounts(v_o.payment_term_id, v_total) t;
    else
      -- Điều khoản đúng hai đợt, đợt 1 cố định (app.set_order_deposit đã kiểm).
      select coalesce(v_o.deposit_amount, i.fixed_amount) into v_deposit
        from app.payment_term_installment i where i.term_id = v_o.payment_term_id and i.seq = 1;
      if v_deposit >= v_total then
        perform app.raise_error('HMT_COC_VUOT_DON',
          'Tiền cọc không nhỏ hơn tổng đơn. Để trống tiền cọc và hạn riêng (theo điều khoản) rồi lưu, sau đó nhập lại.');
      end if;
      insert into app.sales_order_installment (order_id, seq, due_days, amount)
      select p_order_id, i.seq,
             case when i.seq = 1 then i.due_days else coalesce(v_o.balance_due_days, i.due_days) end,
             case when i.seq = 1 then v_deposit else v_total - v_deposit end
        from app.payment_term_installment i where i.term_id = v_o.payment_term_id;
    end if;
  end if;
end;
$$;

-- app.set_order_deposit(đơn, tiền cọc, hạn phần còn lại): đặt hoặc bỏ (null) hai số riêng của đơn Nháp. Cùng quyền với app.edit_order.
create or replace function app.set_order_deposit(p_id uuid, p_deposit bigint default null, p_balance_days integer default null)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_o app.sales_order;
  v_count integer;
  v_fixed bigint;
  v_max_days integer;
  v_min bigint;
begin
  select * into v_o from app.sales_order where id = p_id for update;
  if v_o.id is null then
    perform app.raise_error('HMT_KHONG_TIM_THAY', 'Không tìm thấy đơn hàng.');
  end if;
  perform app.assert_can('SALES_ORDER', 'SUA', v_o.branch_id);
  perform app.require_feature('BAN_HANG', v_o.branch_id);
  if v_o.status_code <> 'NHAP' then
    perform app.raise_error('HMT_DON_DA_KHOA', 'Đơn đã trình: không sửa được. Nhờ người duyệt từ chối để đưa về Nháp.');
  end if;
  if p_deposit is not distinct from v_o.deposit_amount and p_balance_days is not distinct from v_o.balance_due_days then
    return;
  end if;
  if p_deposit is not null or p_balance_days is not null then
    select count(*), max(i.fixed_amount) filter (where i.seq = 1), max(i.due_days) filter (where i.seq = 2) -- allow-number: mức tính của điều khoản cọc đúng hai đợt, đợt 2 là phần còn lại
      into v_count, v_fixed, v_max_days
      from app.payment_term_installment i where i.term_id = v_o.payment_term_id;
    if v_count <> 2 or v_fixed is null then -- allow-number: điều khoản cọc gồm đúng hai đợt
      perform app.raise_error('HMT_COC_DIEU_KHOAN', 'Chỉ điều khoản cọc rồi đóng phần còn lại mới nhập được tiền cọc và hạn riêng.');
    end if;
    if p_deposit is not null then
      v_min := app.get_setting_int('deposit_min_amount', v_o.branch_id);
      if p_deposit < v_min then
        perform app.raise_error('HMT_COC_DUOI_TOI_THIEU',
          format('Tiền cọc tối thiểu là %s đ.', replace(to_char(v_min, 'FM999G999G999G999'), ',', '.')));
      end if;
      if p_deposit >= v_o.total_amount then
        perform app.raise_error('HMT_COC_VUOT_DON', 'Tiền cọc phải nhỏ hơn tổng đơn. Đóng đủ một lần thì chọn điều khoản thanh toán một lần.');
      end if;
    end if;
    if p_balance_days is not null and (p_balance_days < 0 or p_balance_days > v_max_days) then
      perform app.raise_error('HMT_HAN_CON_LAI_SAI',
        format('Hạn phần còn lại từ 0 đến %s ngày sau khi duyệt đơn (theo điều khoản).', v_max_days));
    end if;
  end if;
  update app.sales_order set deposit_amount = p_deposit, balance_due_days = p_balance_days where id = p_id;
  perform app.order_refresh_totals(p_id);
  perform app.order_add_event(p_id, 'SUA', 'NHAP', 'NHAP', null, null,
    'Sửa đơn' || E'\n'
      || 'tiền cọc: ' || coalesce(replace(to_char(p_deposit, 'FM999G999G999G999'), ',', '.') || ' đ', 'theo điều khoản') || E'\n'
      || 'hạn phần còn lại: ' || coalesce(p_balance_days::text || ' ngày sau duyệt', 'theo điều khoản'));
end;
$$;
revoke execute on function app.set_order_deposit(uuid, bigint, integer) from public, anon;
grant execute on function app.set_order_deposit(uuid, bigint, integer) to authenticated;
revoke execute on function app.tg_sales_order_reset_deposit() from public, anon, authenticated;
