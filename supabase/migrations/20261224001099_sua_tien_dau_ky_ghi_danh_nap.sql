-- Mig 1099 (Q-192 anh OK 17:43 24/12; Chat 17:43, 17:45, 21:00; Code A 17:46, 17:52): Kế toán «Sửa tiền đầu kỳ» cho MỘT ghi danh nạp.
-- Dựng trên mig 1097 (Code A, #1959): app.legacy_enrollment_check.hours_unknown («Cần kiểm giờ»), ràng buộc dòng đơn 0 giờ có tiền.
-- Bối cảnh: ghi danh nạp từ dữ liệu cũ giữ tiền còn lại đầu kỳ ở dòng đơn đầu kỳ (sales_order_line.opening_amount, mig 814).
--   File cũ điền sai thì Kế toán sửa số này (Q-192). Lõi nạp cả tệp app.update_opening_amount_one (mig 932) giữ nguyên, không đổi.
--   Số nhập là TIỀN ĐẦU KỲ (tiền còn lại tại ngày nạp), không phải số hiện tại (Chat 21:00): app.compute_refund tính tiền còn lại
--   hiện nay = tiền đầu kỳ − giờ học sau nạp × (tiền đầu kỳ ÷ giờ đầu kỳ) − tiền gốc các lần hoàn trước; nhập số hiện tại là trừ hai lần.
-- Hai hàm:
--   app.preview_enrollment_opening_amount(ghi danh, số mới): chỉ đọc, cho hộp xác nhận (tiền đầu kỳ cũ, mới; giờ đầu kỳ; đơn giá;
--     giờ đã học sau nạp; tiền còn lại hiện nay theo đúng công thức compute_refund).
--   app.set_enrollment_opening_amount(ghi danh, số mới, lý do): ghi.
-- Ai gọi: Kế toán · Duyệt trong cơ sở của ghi danh (app.assert_can('ACCOUNTING', 'DUYET', cơ sở)).
-- Luật (docs/nghiep-vu/dao-tao-d1-lop-ghi-danh-buoi.md, mục Mig 1099):
--   S1 chỉ ghi danh nạp (có legacy_ref).
--   S2 ghi danh còn hiệu lực (Chờ xếp lớp, Đã xếp lớp, Đang học, Bảo lưu); đã đóng thì chặn.
--   S3 đang có phiếu Hoàn (refund_request chưa xong, hoặc phiếu nghiệp vụ HOAN_PHI mở) hoặc phiếu Chuyển phí mở: chặn.
--   S4 số tiền đồng nguyên, không âm.
--   S5 đã có phiếu hoàn Đã chi: chặn (tiền đã trả theo số cũ; Chat 21:49). Đã học, đã Điều chỉnh giờ, đã «Đã kiểm giờ» vẫn sửa được:
--       số nhập là tiền đầu kỳ nên giờ học sau nạp vẫn trừ đúng (Chat 21:49 bỏ luật chặn 17:45). Khác lõi 932 (R3 chặn mọi giao dịch giờ
--       sau đầu kỳ): lõi 932 dùng cho nạp lại cả tệp, giữ nguyên.
--   S6 có đơn: phải là đơn đầu kỳ Đã duyệt 0 đồng, dòng có opening_amount, chưa có phiếu thu hay khoản tiền vào (như R2 mig 932).
--   S7 chưa có đơn (nạp lúc hết giờ hoặc chưa có giờ, Code A 17:46): tạo đơn đầu kỳ bằng app.create_opening_order với số giờ = giờ
--       đầu kỳ (dòng DAU_KY + các dòng Điều chỉnh giờ, như «Đã kiểm giờ» mig 1097) nếu dương, không thì 0. Đơn 0 giờ thì BẬT dấu «Cần kiểm giờ» (để Hoàn, Dừng học không chia cho 0; bấm «Đã kiểm giờ»
--       ghi số giờ dòng đơn, mig 1097). Không có dòng kiểm nạp để bật dấu thì chặn: cộng giờ trước. Số mới 0 mà chưa có đơn: không tạo.
--   S8 lý do bắt buộc (khi ghi). Cùng số thì không ghi gì (GIU).
--   S10 số mới làm «Tiền còn lại hiện nay» âm: chặn (Chat 21:49), câu báo nêu số giờ đã học và số tiền tối thiểu.
--   S9 ghi một sự kiện «SUA» ở dòng thời gian đơn (số cũ → số mới, lý do); trigger nhật ký ghi dòng đơn đổi. Không đổi giờ, sổ giờ,
--       công nợ, thu thừa.
-- Đơn giá một giờ (hộp xác nhận): tiền đầu kỳ mới ÷ giờ đầu kỳ (số giờ dòng đơn, cơ số Hoàn và Dừng học, mig 1097 L8); 0 giờ thì không có.
-- Tiền còn lại hiện nay: tiền đầu kỳ mới − giờ trừ buổi × đơn giá − tiền gốc hoàn trước (Đã duyệt, Đã chi), làm tròn đồng: đúng nhánh
--   đơn đầu kỳ «Hoàn toàn bộ» của app.compute_refund (mig 814) trước phí xử lý. Giờ đầu kỳ 0 thì không có.
-- Khoá dòng đơn: đơn Đã duyệt nên trigger app.tg_sales_order_child_lock chặn sửa dòng; dùng cờ giao dịch hmt.opening_fix (mig 932).
-- Chỉ mục: không thêm. Tra theo khoá: enrollment(id), sales_order_line(id), receipt(order_id), money_in(order_id), refund_request
--   (enrollment_id), hour_ledger(enrollment_id), legacy_enrollment_check(enrollment_id unique), ticket_task(branch_id, status_code).
select set_config('hmt.migration', 'on', false);

-- ---------------------------------------------------------------------------
-- 0. Số cho hộp xác nhận
-- ---------------------------------------------------------------------------
-- Làm gì: tính đơn giá và tiền còn lại hiện nay từ tiền đầu kỳ, giờ đầu kỳ, giờ đã học sau nạp, tiền gốc hoàn trước.
-- Ai gọi: app.opening_amount_plan (nội bộ). Công thức: nhánh đơn đầu kỳ «Hoàn toàn bộ» của app.compute_refund (mig 814), trước phí.
-- Kết quả: {new_amount, opening_hours, unit_price, hours_used, prior_refund, remaining_now}; giờ đầu kỳ 0 hoặc trống thì đơn giá,
--   tiền còn lại hiện nay để trống.
create or replace function app.opening_amount_numbers(p_amount bigint, p_hours numeric, p_used numeric, p_prior bigint)
returns jsonb
language sql
immutable
set search_path = ''
as $$
  select jsonb_build_object('new_amount', p_amount, 'opening_hours', p_hours,
    'unit_price', case when p_hours > 0 then round(p_amount::numeric / p_hours)::bigint end,
    'hours_used', p_used, 'prior_refund', p_prior,
    'remaining_now', case when p_hours > 0 then round(p_amount - p_used * (p_amount::numeric / p_hours) - p_prior)::bigint end);
$$;
revoke execute on function app.opening_amount_numbers(bigint, numeric, numeric, bigint) from public, anon, authenticated;

-- Làm gì: luật S10, số mới làm tiền còn lại hiện nay âm thì chặn (chỉ khi đổi số). Ai gọi: app.opening_amount_plan (nội bộ).
-- Đầu vào: kết quả app.opening_amount_numbers kèm status. Kết quả: chính nó.
create or replace function app.opening_amount_not_negative(p_plan jsonb)
returns jsonb
language plpgsql
stable
set search_path = ''
as $$
begin
  if p_plan ->> 'status' = 'DOI' and (p_plan ->> 'remaining_now')::bigint < 0 then
    perform app.raise_error('HMT_SO_DU_DAU_KY_AM', format(
      'Tiền đầu kỳ này nhỏ hơn số đã dùng: em đã học %s giờ sau ngày nạp, tiền còn lại hiện nay sẽ âm %s đồng. Kiểm lại số tiền hoặc giờ.',
      replace(rtrim(rtrim(p_plan ->> 'hours_used', '0'), '.'), '.', ','), -(p_plan ->> 'remaining_now')::bigint));
  end if;
  return p_plan;
end;
$$;
revoke execute on function app.opening_amount_not_negative(jsonb) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- 1. Kiểm và tính (dùng chung cho xem trước và ghi)
-- ---------------------------------------------------------------------------
-- Làm gì: kiểm các luật S1–S7 cho một ghi danh và số mới; không ghi gì. Ai gọi: hai hàm bên dưới (nội bộ).
-- Kết quả: app.opening_amount_numbers kèm {enrollment_id, order_id, line_id, old_amount, hours_left, creates_order, create_hours,
--   sets_hours_unknown, status DOI|GIU}. Lỗi có mã.
create or replace function app.opening_amount_plan(p_enrollment_id uuid, p_amount bigint)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  e app.enrollment;
  o app.sales_order;
  l app.sales_order_line;
  v_unknown boolean;
  v_has_check boolean;
  v_left numeric;
  v_create_hours numeric;
  v_old bigint;
  v_line_hours numeric;
  v_used numeric;
  v_prior bigint;
  v_open_hours numeric;
begin
  select * into e from app.enrollment where id = p_enrollment_id;
  if e.id is null then
    perform app.raise_error('HMT_KHONG_TIM_THAY', 'Không tìm thấy ghi danh.');
  end if;
  -- Quyền: Kế toán · Duyệt trong cơ sở của ghi danh.
  perform app.assert_can('ACCOUNTING', 'DUYET', e.branch_id);
  -- S1: chỉ ghi danh nạp.
  if e.legacy_ref is null then
    perform app.raise_error('HMT_SO_DU_DAU_KY_KHOA', 'Chỉ sửa tiền đầu kỳ cho ghi danh nạp từ dữ liệu cũ.');
  end if;
  -- S2: ghi danh còn hiệu lực.
  if e.status_code not in ('CHO_XEP_LOP', 'DA_XEP_LOP', 'DANG_HOC', 'BAO_LUU') then
    perform app.raise_error('HMT_SO_DU_DAU_KY_KHOA', 'Ghi danh đã đóng (dừng, hoàn phí, chuyển lớp, hoàn thành hoặc huỷ): không sửa tiền đầu kỳ.');
  end if;
  -- S3: phiếu Hoàn hoặc Chuyển phí đang mở.
  if exists (select from app.refund_request r where r.enrollment_id = e.id and r.status_code in ('NHAP', 'CHO_QL', 'CHO_KE_TOAN', 'DA_DUYET'))
     or exists (select from app.ticket_task k
                 where k.branch_id = e.branch_id and k.task_type in ('HOAN_PHI', 'CHUYEN_PHI')
                   and k.status_code in ('NHAP', 'CHO_DUYET', 'DA_DUYET') and k.payload ->> 'enrollment_id' = e.id::text) then
    perform app.raise_error('HMT_SO_DU_DAU_KY_KHOA', 'Ghi danh đang có phiếu Hoàn hoặc Chuyển phí chưa xong: xử lý phiếu trước rồi sửa tiền đầu kỳ.');
  end if;
  -- S4: số tiền đồng nguyên, không âm (kiểu bigint đã là số nguyên).
  if p_amount is null or p_amount < 0 then
    perform app.raise_error('HMT_NAP_TIEN_AM', 'Tiền đầu kỳ phải là số đồng từ 0 trở lên.');
  end if;
  -- S5: đã chi tiền hoàn theo số cũ thì không sửa.
  if exists (select from app.refund_request r where r.enrollment_id = e.id and r.status_code = 'DA_CHI') then
    perform app.raise_error('HMT_SO_DU_DAU_KY_KHOA', 'Ghi danh đã có phiếu hoàn Đã chi (tiền đã trả theo số cũ): không sửa tiền đầu kỳ.');
  end if;
  -- Dấu «Cần kiểm giờ» (mig 1097): dùng cho S7.
  select k.hours_unknown, true into v_unknown, v_has_check from app.legacy_enrollment_check k where k.enrollment_id = e.id;
  v_unknown := coalesce(v_unknown, false);
  v_has_check := coalesce(v_has_check, false);
  v_left := app.enrollment_hours_balance(e.id);
  -- Số cho hộp xác nhận, cùng nguồn với app.compute_refund: giờ trừ buổi sau nạp, tiền gốc các lần hoàn trước.
  select coalesce(sum(-g.hours), 0) into v_used from app.hour_ledger g where g.enrollment_id = e.id and g.entry_type = 'TRU_BUOI';
  select coalesce(sum(r.base_amount), 0) into v_prior
    from app.refund_request r where r.enrollment_id = e.id and r.status_code in ('DA_DUYET', 'DA_CHI');

  select * into o from app.sales_order where id = e.order_id;
  if o.id is not null then
    -- S6: đơn đầu kỳ còn ở trạng thái nạp.
    select * into l from app.sales_order_line where id = e.order_line_id;
    if not o.is_opening then
      perform app.raise_error('HMT_SO_DU_DAU_KY_KHOA', 'Ghi danh gắn đơn bán thường, không phải đơn đầu kỳ: không sửa ở đây.');
    end if;
    if o.status_code <> 'DA_DUYET' or o.total_amount <> 0 or l.id is null or l.opening_amount is null then
      perform app.raise_error('HMT_SO_DU_DAU_KY_KHOA', 'Đơn đầu kỳ của ghi danh không còn ở trạng thái nạp (Đã duyệt, 0 đồng): không sửa.');
    end if;
    if exists (select from app.receipt r where r.order_id = o.id) or exists (select from app.money_in m where m.order_id = o.id) then
      perform app.raise_error('HMT_SO_DU_DAU_KY_KHOA', 'Đơn đầu kỳ đã có phiếu thu hoặc khoản tiền vào: không sửa tiền đầu kỳ.');
    end if;
    v_old := l.opening_amount;
    v_line_hours := l.quantity;
    return app.opening_amount_not_negative(app.opening_amount_numbers(p_amount, v_line_hours, v_used, v_prior)
      || jsonb_build_object('enrollment_id', e.id, 'order_id', o.id, 'line_id', l.id, 'old_amount', v_old, 'hours_left', v_left,
           'creates_order', false, 'create_hours', null, 'sets_hours_unknown', false,
           'status', case when v_old = p_amount then 'GIU' else 'DOI' end));
  end if;

  -- S7: chưa có đơn đầu kỳ. Số mới 0 thì không có gì để ghi.
  if p_amount = 0 then
    return app.opening_amount_numbers(0, null, v_used, v_prior)
      || jsonb_build_object('enrollment_id', e.id, 'order_id', null, 'line_id', null, 'old_amount', null, 'hours_left', v_left,
           'creates_order', false, 'create_hours', null, 'sets_hours_unknown', false, 'status', 'GIU');
  end if;
  -- S7: giờ đầu kỳ = dòng đầu kỳ + điều chỉnh (không tính giờ trừ buổi, compute_refund trừ riêng).
  select coalesce(sum(g.hours), 0) into v_open_hours
    from app.hour_ledger g where g.enrollment_id = e.id and g.entry_type in ('DAU_KY', 'DIEU_CHINH');
  v_create_hours := greatest(v_open_hours, 0);
  if v_create_hours = 0 and not v_has_check then
    perform app.raise_error('HMT_GIO_DAU_KY_CHUA_HOP_LE', 'Ghi danh chưa có giờ nên chưa ghi được tiền đầu kỳ: Điều chỉnh giờ (cộng giờ) trước.');
  end if;
  return app.opening_amount_not_negative(app.opening_amount_numbers(p_amount, v_create_hours, v_used, v_prior)
    || jsonb_build_object('enrollment_id', e.id, 'order_id', null, 'line_id', null, 'old_amount', null, 'hours_left', v_left,
         'creates_order', true, 'create_hours', v_create_hours, 'sets_hours_unknown', v_create_hours = 0 and not v_unknown,
         'status', 'DOI'));
end;
$$;
revoke execute on function app.opening_amount_plan(uuid, bigint) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- 2. Xem trước (hộp xác nhận)
-- ---------------------------------------------------------------------------
-- Làm gì: trả kế hoạch của app.opening_amount_plan, không ghi gì. Ai gọi: giao diện GD-02 (Kế toán · Duyệt).
-- Đầu vào: ghi danh, tiền đầu kỳ mới. Kết quả: {old_amount, new_amount, opening_hours, unit_price, hours_used, prior_refund,
--   remaining_now, hours_left, creates_order, sets_hours_unknown, status}.
create or replace function app.preview_enrollment_opening_amount(p_enrollment_id uuid, p_amount bigint)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select p - 'enrollment_id' - 'order_id' - 'line_id' - 'create_hours'
    from app.opening_amount_plan(p_enrollment_id, p_amount) p;
$$;
revoke execute on function app.preview_enrollment_opening_amount(uuid, bigint) from public, anon;
grant execute on function app.preview_enrollment_opening_amount(uuid, bigint) to authenticated;

-- ---------------------------------------------------------------------------
-- 3. Ghi
-- ---------------------------------------------------------------------------
-- Làm gì: kiểm lại (app.opening_amount_plan), rồi ghi số mới vào dòng đơn đầu kỳ, hoặc tạo đơn đầu kỳ khi chưa có (S7). Một giao dịch.
-- Ai gọi: giao diện GD-02 (Kế toán · Duyệt). Đầu vào: ghi danh, số mới, lý do (bắt buộc).
-- Kết quả: như xem trước, kèm status DOI|GIU.
create or replace function app.set_enrollment_opening_amount(p_enrollment_id uuid, p_amount bigint, p_reason text)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_plan jsonb;
  v_order uuid;
  v_reason text := btrim(coalesce(p_reason, ''));
begin
  -- Khoá ghi danh: hai người cùng sửa thì lần lượt.
  perform from app.enrollment where id = p_enrollment_id for update;
  v_plan := app.opening_amount_plan(p_enrollment_id, p_amount);
  -- S8: lý do bắt buộc.
  if v_reason = '' then
    perform app.raise_error('HMT_CAN_GHI_CHU', 'Cần ghi lý do sửa tiền đầu kỳ.');
  end if;
  if v_plan ->> 'status' = 'GIU' then
    return v_plan - 'enrollment_id' - 'order_id' - 'line_id' - 'create_hours';
  end if;

  if (v_plan ->> 'creates_order')::boolean then
    -- S7: tạo đơn đầu kỳ (Đã duyệt, 0 đồng, một dòng giờ + tiền còn lại) như khi nạp.
    v_order := app.create_opening_order(p_enrollment_id, (v_plan ->> 'create_hours')::numeric, p_amount);
    if (v_plan ->> 'sets_hours_unknown')::boolean then
      update app.legacy_enrollment_check set hours_unknown = true where enrollment_id = p_enrollment_id;
    end if;
    -- S9: lịch sử trên dòng thời gian đơn.
    perform app.order_add_event(v_order, 'SUA', 'DA_DUYET', 'DA_DUYET',
      p_note => format('Sửa tiền đầu kỳ (Q-192): tạo đơn đầu kỳ, 0 → %s đồng. Lý do: %s', p_amount, v_reason));
  else
    v_order := (v_plan ->> 'order_id')::uuid;
    perform set_config('hmt.opening_fix', 'on', true);
    update app.sales_order_line set opening_amount = p_amount where id = (v_plan ->> 'line_id')::uuid;
    perform set_config('hmt.opening_fix', '', true);
    -- S9: lịch sử trên dòng thời gian đơn.
    perform app.order_add_event(v_order, 'SUA', 'DA_DUYET', 'DA_DUYET',
      p_note => format('Sửa tiền đầu kỳ (Q-192): %s → %s đồng. Lý do: %s', v_plan ->> 'old_amount', p_amount, v_reason));
  end if;
  return v_plan - 'enrollment_id' - 'order_id' - 'line_id' - 'create_hours';
end;
$$;
revoke execute on function app.set_enrollment_opening_amount(uuid, bigint, text) from public, anon;
grant execute on function app.set_enrollment_opening_amount(uuid, bigint, text) to authenticated;

select set_config('hmt.migration', '', false);
