-- Migration 999 (Chat 00:16, 02:45 23/12): Thu nợ đầu kỳ chặn sai «Ngày thu không được ở tương lai» từ 00:00 tới 07:00 giờ Việt Nam.
-- Gốc: app.create_opening_debt_receipt (mig 251) và app.save_opening_debt_receipt (mig 252) so ngày thu với current_date, là ngày UTC của máy chủ.
-- Từ 00:00 tới 07:00 giờ VN, ngày VN (ngày người dùng chọn «hôm nay») lớn hơn current_date một ngày nên bị coi là tương lai.
-- create còn lấy current_date làm ngày thu mặc định, nên phiếu tạo lúc đó ghi ngày hôm qua.
-- Sửa: (1) hàm app.vn_today(thời điểm) trả ngày theo giờ Việt Nam; (2) hai hàm trên chép bản mới nhất (251, 252), chỉ thay current_date bằng app.vn_today().
-- Quyền hai hàm giữ nguyên (create or replace không đổi grant). export_leads bản mới nhất (956) đã dùng ngày VN: không sửa.
select set_config('hmt.migration', 'on', false);

-- app.vn_today(thời điểm, mặc định bây giờ): ngày theo giờ Việt Nam (Asia/Ho_Chi_Minh). Ai gọi: hàm nội bộ và mọi người đăng nhập (không lộ dữ liệu).
-- Tham số thời điểm để bài kiểm thử truyền giờ cố định.
create function app.vn_today(p_at timestamptz default now())
returns date
language sql
stable
set search_path = ''
as $$
  select (p_at at time zone 'Asia/Ho_Chi_Minh')::date;
$$;
revoke all on function app.vn_today(timestamptz) from public, anon;
grant execute on function app.vn_today(timestamptz) to authenticated;

-- 4. app.create_opening_debt_receipt(phụ huynh, dữ liệu): CSKH tạo phiếu Thu nợ đầu kỳ (Nháp), không cần đơn. Ai gọi: Phiếu thu · Tạo ở cơ sở của phụ huynh; cần Bán hàng bật và cờ.
-- p_data: amount, payment_method_code, txn_ref, paid_on, collect_branch_id, receiver_id, note, student_id (tuỳ chọn, ghi chú tham chiếu: phải là con của phụ huynh). Kết quả {id, code, remaining_after}.
create or replace function app.create_opening_debt_receipt(p_parent_id uuid, p_data jsonb)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  pa app.parent;
  v_student uuid := nullif(p_data ->> 'student_id', '')::uuid;
  v_amount bigint;
  v_method text := nullif(btrim(coalesce(p_data ->> 'payment_method_code', '')), '');
  v_paid_on date;
  v_collect uuid;
  v_receiver uuid;
  v_remaining bigint;
  v_id uuid;
  v_code text;
  v_branch_code text;
begin
  select * into pa from app.parent where id = p_parent_id;
  if pa.id is null then
    perform app.raise_error('HMT_KHONG_TIM_THAY', 'Không tìm thấy phụ huynh.');
  end if;
  perform app.assert_can('RECEIPT', 'TAO', pa.branch_id);
  perform app.require_feature('BAN_HANG', pa.branch_id);
  if not app.get_setting_bool('opening_debt_receipt_enabled', pa.branch_id) then
    perform app.raise_error('HMT_TINH_NANG_TAT', 'Thu nợ đầu kỳ chưa được bật cho cơ sở này.');
  end if;
  -- Luật R-V2-15: số tiền là số nguyên đồng, lớn hơn 0, không vượt nợ đầu kỳ còn lại.
  begin
    v_amount := (p_data ->> 'amount')::bigint;
  exception when others then
    perform app.raise_error('HMT_SO_TIEN_SAI', 'Nhập số tiền là số nguyên đồng.');
  end;
  if v_amount is null or v_amount <= 0 then
    perform app.raise_error('HMT_SO_TIEN_SAI', 'Số tiền phiếu thu phải lớn hơn 0.');
  end if;
  -- Học sinh (nếu có) chỉ là ghi chú tham chiếu: phải là con của phụ huynh này.
  if v_student is not null and not exists (select from app.student where id = v_student and parent_id = pa.id) then
    perform app.raise_error('HMT_HOC_SINH_SAI', 'Học sinh không thuộc phụ huynh này.');
  end if;
  v_remaining := app.opening_debt_remaining(pa.id);
  if v_amount > v_remaining then
    perform app.raise_error('HMT_SO_TIEN_VUOT',
      format('Số tiền vượt nợ đầu kỳ còn lại của phụ huynh (còn %s đ).', to_char(v_remaining, 'FM999G999G999G999')));
  end if;
  if v_method is null then
    perform app.raise_error('HMT_THIEU_HINH_THUC', 'Chọn hình thức thanh toán.');
  end if;
  perform app.assert_catalog_code_active('PAYMENT_METHOD', v_method);
  v_paid_on := coalesce(nullif(p_data ->> 'paid_on', '')::date, app.vn_today());
  -- Mig 999: «hôm nay» theo ngày Việt Nam, không theo current_date (UTC): từ 00:00 tới 07:00 ngày VN đã sang mà UTC chưa.
  if v_paid_on > app.vn_today() then
    perform app.raise_error('HMT_NGAY_THU_SAI', 'Ngày thu không được ở tương lai.');
  end if;
  v_collect := coalesce(nullif(p_data ->> 'collect_branch_id', '')::uuid, app.current_branch_id());
  if not exists (select from app.branch where id = v_collect and is_active and not is_office) then
    perform app.raise_error('HMT_CO_SO_SAI', 'Cơ sở thu tiền phải là cơ sở dạy học đang hoạt động.');
  end if;
  v_receiver := coalesce(nullif(p_data ->> 'receiver_id', '')::uuid, auth.uid());
  if not exists (select from app.user_account where id = v_receiver and student_code is null) then
    perform app.raise_error('HMT_NGUOI_NHAN_SAI', 'Người nhận tiền phải là nhân sự.');
  end if;
  select code into v_branch_code from app.branch where id = pa.branch_id;
  v_code := app.issue_document_number('PT', v_branch_code);
  insert into app.receipt (code, order_id, is_opening_debt, opening_debt_student_id, parent_id, branch_id, collect_branch_id, receiver_id, amount,
                           payment_method_code, txn_ref, paid_on, note)
  values (v_code, null, true, v_student, pa.id, pa.branch_id, v_collect, v_receiver, v_amount, v_method,
          nullif(btrim(coalesce(p_data ->> 'txn_ref', '')), ''), v_paid_on, nullif(btrim(coalesce(p_data ->> 'note', '')), ''))
  returning id into v_id;
  perform app.receipt_add_event(v_id, 'TAO', null, 'NHAP', 'Thu nợ đầu kỳ');
  return jsonb_build_object('id', v_id, 'code', v_code, 'remaining_after', v_remaining - v_amount);
end;
$$;

-- app.save_opening_debt_receipt(phiếu, dữ liệu): sửa phiếu thu nợ đầu kỳ ở trạng thái Nháp (người lập). Gọi từ save_receipt. Cùng luật tạo (R-V2-15): số tiền > 0 và không vượt nợ còn lại (trừ chính phiếu), hình thức, ngày thu, cơ sở thu, người nhận.
create or replace function app.save_opening_debt_receipt(p_id uuid, p_data jsonb)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  r app.receipt;
  v_amount bigint;
  v_method text := nullif(btrim(coalesce(p_data ->> 'payment_method_code', '')), '');
  v_paid_on date;
  v_collect uuid;
  v_receiver uuid;
  v_remaining bigint;
begin
  select * into r from app.receipt where id = p_id for update;
  if r.id is null or not r.is_opening_debt then
    perform app.raise_error('HMT_KHONG_TIM_THAY', 'Không tìm thấy phiếu thu nợ đầu kỳ.');
  end if;
  perform app.assert_can('RECEIPT', 'TAO', r.branch_id);
  perform app.require_feature('BAN_HANG', r.branch_id);
  if not app.get_setting_bool('opening_debt_receipt_enabled', r.branch_id) then
    perform app.raise_error('HMT_TINH_NANG_TAT', 'Thu nợ đầu kỳ chưa được bật cho cơ sở này.');
  end if;
  if r.created_by is distinct from auth.uid() then
    perform app.raise_error('HMT_KHONG_PHAI_NGUOI_LAP', 'Chỉ người lập mới sửa được phiếu thu của mình.');
  end if;
  if r.status_code <> 'NHAP' then
    perform app.raise_error('HMT_SAI_TRANG_THAI', 'Chỉ sửa được phiếu thu Nháp.');
  end if;
  begin
    v_amount := (p_data ->> 'amount')::bigint;
  exception when others then
    perform app.raise_error('HMT_SO_TIEN_SAI', 'Nhập số tiền là số nguyên đồng.');
  end;
  if v_amount is null or v_amount <= 0 then
    perform app.raise_error('HMT_SO_TIEN_SAI', 'Số tiền phiếu thu phải lớn hơn 0.');
  end if;
  v_remaining := app.opening_debt_remaining(r.parent_id, r.id);
  if v_amount > v_remaining then
    perform app.raise_error('HMT_SO_TIEN_VUOT',
      format('Số tiền vượt nợ đầu kỳ còn lại của phụ huynh (còn %s đ).', to_char(v_remaining, 'FM999G999G999G999')));
  end if;
  if v_method is null then
    perform app.raise_error('HMT_THIEU_HINH_THUC', 'Chọn hình thức thanh toán.');
  end if;
  perform app.assert_catalog_code_active('PAYMENT_METHOD', v_method);
  v_paid_on := coalesce(nullif(p_data ->> 'paid_on', '')::date, r.paid_on);
  -- Mig 999: «tương lai» so với ngày Việt Nam, không so current_date (UTC).
  if v_paid_on > app.vn_today() then
    perform app.raise_error('HMT_NGAY_THU_SAI', 'Ngày thu không được ở tương lai.');
  end if;
  v_collect := coalesce(nullif(p_data ->> 'collect_branch_id', '')::uuid, r.collect_branch_id);
  if not exists (select from app.branch where id = v_collect and is_active and not is_office) then
    perform app.raise_error('HMT_CO_SO_SAI', 'Cơ sở thu tiền phải là cơ sở dạy học đang hoạt động.');
  end if;
  v_receiver := coalesce(nullif(p_data ->> 'receiver_id', '')::uuid, r.receiver_id);
  if not exists (select from app.user_account where id = v_receiver and student_code is null) then
    perform app.raise_error('HMT_NGUOI_NHAN_SAI', 'Người nhận tiền phải là nhân sự.');
  end if;
  update app.receipt set amount = v_amount, payment_method_code = v_method, txn_ref = nullif(btrim(coalesce(p_data ->> 'txn_ref', '')), ''),
         paid_on = v_paid_on, collect_branch_id = v_collect, receiver_id = v_receiver, note = nullif(btrim(coalesce(p_data ->> 'note', '')), '')
   where id = p_id;
  perform app.receipt_add_event(p_id, 'SUA', 'NHAP', 'NHAP');
  return jsonb_build_object('id', p_id, 'warnings', '[]'::jsonb);
end;
$$;

select set_config('hmt.migration', '', false);
