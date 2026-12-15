-- Migration 883 (15/12/2026; anh Trường chốt 02:42 và 09:20): tài khoản MỚI của học sinh và phụ huynh đăng nhập bằng
-- «HS» hoặc «PH» + số điện thoại phụ huynh liên hệ chính (HS0968088598, PH0978799916); trùng số thì thêm -2, -3.
-- Mật khẩu ban đầu lấy từ tham số default_password (làm ở Edge admin-users), bắt buộc đổi lần đầu. Đăng nhập bằng mã cũ (HS000123) vẫn chạy.
-- Tài khoản cũ không đổi. Không đổi bảng; chỉ thêm hai hàm và đổi hai hàm kiểm (trả thêm số điện thoại).

-- ---------------------------------------------------------------------------
-- app.admin_check_student_account(mã HS) -> jsonb {display_name, branch_code, phone}
-- Ai gọi: Admin (kiểm trong hàm). Luật: học sinh có thật, chưa có tài khoản, và phụ huynh liên hệ chính (student.parent_id) có số điện thoại hợp lệ
-- (10 số, bắt đầu 0, sau chuẩn hoá +84/84 -> 0). Không có số thì từ chối HMT_THIEU_SDT để Admin bổ sung, KHÔNG bịa số.
-- ---------------------------------------------------------------------------
create or replace function app.admin_check_student_account(p_student_code text)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_student record;
  v_phone text;
begin
  perform app.assert_account_admin();
  select s.full_name, b.code as branch_code, p.phone as parent_phone into v_student
    from app.student s
    join app.branch b on b.id = s.branch_id
    left join app.parent p on p.id = s.parent_id
   where s.code = p_student_code;
  if not found then
    perform app.raise_error('HMT_KHONG_TIM_THAY', format('Không có học sinh mã %s.', p_student_code));
  end if;
  if exists (select from app.user_account where student_code = p_student_code) then
    perform app.raise_error('HMT_TAI_KHOAN_DA_CO', format('Học sinh %s đã có tài khoản. Dùng Đặt lại mật khẩu nếu em quên.', p_student_code));
  end if;
  -- Luật: tên đăng nhập lấy từ số điện thoại phụ huynh liên hệ chính; thiếu hoặc sai số thì không cấp.
  v_phone := app.normalize_phone(v_student.parent_phone);
  if v_phone !~ '^0[0-9]{9}$' then
    perform app.raise_error('HMT_THIEU_SDT', format('Học sinh %s chưa có số điện thoại phụ huynh hợp lệ. Bổ sung số rồi cấp lại.', p_student_code));
  end if;
  return jsonb_build_object('display_name', v_student.full_name, 'branch_code', v_student.branch_code, 'phone', v_phone);
end;
$$;
comment on function app.admin_check_student_account(text) is
  'QT-13: học sinh có thật, chưa có tài khoản, phụ huynh liên hệ chính có số điện thoại hợp lệ; trả tên, cơ sở, số điện thoại. Chỉ Admin.';

-- ---------------------------------------------------------------------------
-- app.admin_check_parent_account(mã PH) -> jsonb {display_name, branch_code, phone}
-- Ai gọi: Admin. Luật như hàm trên, số lấy từ chính phụ huynh.
-- ---------------------------------------------------------------------------
create or replace function app.admin_check_parent_account(p_parent_code text)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_parent record;
  v_phone text;
begin
  perform app.assert_account_admin();
  select p.full_name, b.code as branch_code, p.phone as parent_phone into v_parent
    from app.parent p join app.branch b on b.id = p.branch_id
   where p.code = p_parent_code;
  if not found then
    perform app.raise_error('HMT_KHONG_TIM_THAY', format('Không có phụ huynh mã %s.', p_parent_code));
  end if;
  if exists (select from app.user_account where parent_code = p_parent_code) then
    perform app.raise_error('HMT_TAI_KHOAN_DA_CO', format('Phụ huynh %s đã có tài khoản. Dùng Đặt lại mật khẩu nếu quên.', p_parent_code));
  end if;
  v_phone := app.normalize_phone(v_parent.parent_phone);
  if v_phone !~ '^0[0-9]{9}$' then
    perform app.raise_error('HMT_THIEU_SDT', format('Phụ huynh %s chưa có số điện thoại hợp lệ. Bổ sung số rồi cấp lại.', p_parent_code));
  end if;
  return jsonb_build_object('display_name', v_parent.full_name, 'branch_code', v_parent.branch_code, 'phone', v_phone);
end;
$$;
comment on function app.admin_check_parent_account(text) is
  'QT-17: phụ huynh có thật, chưa có tài khoản, có số điện thoại hợp lệ; trả tên, cơ sở, số điện thoại. Chỉ Admin.';

-- ---------------------------------------------------------------------------
-- app.next_external_login(tiền tố, số điện thoại, miền email nội bộ) -> text
-- Ai gọi: Admin (kiểm trong hàm). Kết quả: tên đăng nhập chưa ai dùng, dạng HS0968088598, rồi HS0968088598-2, HS0968088598-3...
-- Luật: anh chị em cùng số điện thoại vẫn mỗi em một tài khoản (hậu tố thứ tự, anh giao Chat quyết 15/12). So khớp theo login_name đầy đủ (có chỉ mục unique).
-- Hai Admin cùng cấp một lúc có thể nhận cùng tên: tạo tài khoản sau đó trượt do login_name unique, Edge thử lại.
-- ---------------------------------------------------------------------------
create or replace function app.next_external_login(p_prefix text, p_phone text, p_domain text)
returns text
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_prefix text := upper(btrim(p_prefix));
  v_phone text := app.normalize_phone(p_phone);
  v_domain text := lower(btrim(p_domain));
  v_candidate text;
  v_n integer := 1;
begin
  perform app.assert_account_admin();
  if v_prefix not in ('HS', 'PH') or v_phone !~ '^0[0-9]{9}$' or v_domain = '' then
    perform app.raise_error('HMT_YEU_CAU_SAI', 'Tiền tố, số điện thoại hoặc miền email không hợp lệ.');
  end if;
  loop
    v_candidate := v_prefix || v_phone || case when v_n = 1 then '' else '-' || v_n end;
    exit when not exists (select from app.user_account where login_name = lower(v_candidate) || '@' || v_domain);
    v_n := v_n + 1;
    if v_n > 99 then -- allow-number: chặn vòng lặp vô hạn; một số điện thoại không thể có quá 99 em
      perform app.raise_error('HMT_LOI', 'Quá nhiều tài khoản dùng chung số điện thoại này.');
    end if;
  end loop;
  return v_candidate;
end;
$$;
comment on function app.next_external_login(text, text, text) is 'Tên đăng nhập HS/PH kế tiếp theo số điện thoại (hậu tố -2, -3 khi trùng). Chỉ Admin.';
revoke execute on function app.next_external_login(text, text, text) from public, anon;
grant execute on function app.next_external_login(text, text, text) to authenticated;

-- ---------------------------------------------------------------------------
-- app.resolve_external_login(mã) -> text
-- Ai gọi: chỉ Edge login (service_role). Việc: đăng nhập bằng MÃ CŨ (HS000123, PH000123) vẫn chạy song song khi tài khoản đã mang tên đăng nhập mới:
-- trả login_name thật của tài khoản có student_code / parent_code đó; không có thì null (Edge dùng tên người nhập như cũ).
-- ---------------------------------------------------------------------------
create or replace function app.resolve_external_login(p_code text)
returns text
language sql
stable
security definer
set search_path = ''
as $$
  select a.login_name from app.user_account a
   where a.student_code = upper(btrim(p_code)) or a.parent_code = upper(btrim(p_code))
   limit 1;
$$;
comment on function app.resolve_external_login(text) is 'Mã HS/PH cũ -> login_name thật của tài khoản (đăng nhập song song). Chỉ service_role.';
revoke execute on function app.resolve_external_login(text) from public, anon, authenticated;
grant execute on function app.resolve_external_login(text) to service_role;

-- Quyền hai hàm kiểm giữ như cũ (create or replace không đổi quyền); khai lại cho chắc.
revoke execute on function app.admin_check_student_account(text), app.admin_check_parent_account(text) from public, anon;
grant execute on function app.admin_check_student_account(text), app.admin_check_parent_account(text) to authenticated;
