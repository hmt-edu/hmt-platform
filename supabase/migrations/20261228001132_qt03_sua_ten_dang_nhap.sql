-- Migration 1132 (KHO-VIEC 14/12 mục 9, Chat giao 19:58 28/12; anh Trường chốt 15/12 02:45 lỗi 2 «QT-03 không có chỗ đặt hoặc sửa tên đăng nhập»):
-- Quản trị đặt và sửa tên đăng nhập của tài khoản nhân sự ở QT-03, cùng khuôn, cùng quyền với Sửa email.
-- Vì sao: hàm nạp dữ liệu tìm người phụ trách theo tên đăng nhập; tài khoản trống hoặc sai tên thì mọi dòng gán cho người đó trượt,
-- mà trước đây chỉ đặt được MỘT lần bằng SQL (app.admin_set_username, mig 074).
-- Làm gì: (1) trigger app.tg_user_account_fixed cho đổi tên đăng nhập đã có CHỈ khi đi qua hàm Sửa tên đăng nhập (cờ cục bộ trong giao dịch,
-- như cờ Sửa email); sửa tay bằng UPDATE vẫn bị chặn; (2) hàm app.admin_change_username.
-- Luật R-V2-08 (docs/spec/04) ghi «không đổi được»: anh chốt 15/12 02:45 giữ cách sinh tên nhưng phải có chỗ đặt hoặc sửa ở QT-03;
-- hiểu là người dùng không tự đổi, chỉ Quản trị sửa, có nhật ký. Ghi chỗ vênh trong PR.
-- Không đổi mật khẩu, không thu hồi phiên (đăng nhập vẫn bằng email, tên đăng nhập không nằm trong phiên).
-- Không cần chỉ mục mới: kiểm trùng dùng chỉ mục duy nhất user_account_username_uidx (lower(username)) của mig 074.
select set_config('hmt.migration', 'on', false);

-- 1. Trigger: thân mig 074, chỉ thêm điều kiện cờ hmt.username_change cho luật «không đổi tên đăng nhập đã đặt».
create or replace function app.tg_user_account_fixed()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if new.login_name is distinct from old.login_name and coalesce(current_setting('hmt.email_change', true), '') <> 'on' then
    perform app.raise_error('HMT_MA_KHONG_DOI_DUOC', 'Không đổi tên đăng nhập của tài khoản.');
  end if;
  -- Luật: tên đăng nhập đã có chỉ đổi qua hàm app.admin_change_username (Quản trị, có nhật ký); sửa tay thì chặn.
  if new.username is distinct from old.username and old.username is not null
     and coalesce(current_setting('hmt.username_change', true), '') <> 'on' then
    perform app.raise_error('HMT_TEN_DANG_NHAP_KHONG_DOI', 'Không đổi tên đăng nhập đã đặt.');
  end if;
  if new.staff_code is distinct from old.staff_code and old.staff_code is not null then
    perform app.raise_error('HMT_MA_KHONG_DOI_DUOC', 'Không đổi mã nhân viên, giáo viên đã cấp.');
  end if;
  if new.student_code is distinct from old.student_code and old.student_code is not null then
    perform app.raise_error('HMT_MA_KHONG_DOI_DUOC', 'Không đổi mã học sinh đã cấp.');
  end if;
  -- Luật: khoá thì ghi lúc khoá; mở khoá thì xoá thông tin khoá.
  if new.is_locked and not old.is_locked then
    new.locked_at := now();
    new.locked_by := app.current_actor();
  elsif not new.is_locked and old.is_locked then
    new.locked_at := null;
    new.locked_by := null;
    new.lock_reason := null;
  end if;
  return new;
end;
$$;

-- 2. app.admin_change_username(tài khoản, tên mới): đặt (khi trống) hoặc sửa tên đăng nhập của tài khoản nhân sự.
-- Ai gọi: Quản trị (app.assert_account_admin, như Sửa email). Kết quả: tên đăng nhập cũ (null nếu trước đó trống).
-- Luật:
--   a) không tự sửa tên đăng nhập của mình (như Sửa email: nhờ Quản trị khác);
--   b) chỉ tài khoản nhân sự: chặn học sinh (student_code) và phụ huynh (parent_code), họ đăng nhập bằng mã, không dùng cột này;
--   c) tên mới viết thường, bỏ khoảng trắng hai đầu; đúng dạng R-V2-08 (chữ thường không dấu, số, chấm, gạch; bắt đầu bằng chữ; 2 đến 40 ký tự),
--      nên dấu cách ở giữa và ký tự lạ bị chặn;
--   d) không trùng tài khoản khác, không phân biệt hoa thường;
--   e) tên mới khác tên hiện tại;
--   f) không đổi mật khẩu, không thu hồi phiên; nhật ký: trigger audit của user_account ghi tên cũ, tên mới, người sửa, thời điểm.
create or replace function app.admin_change_username(p_user_id uuid, p_new_username text)
returns text
language plpgsql
security definer
set search_path = ''
as $$
declare
  a app.user_account;
  v_new text := lower(btrim(coalesce(p_new_username, '')));
begin
  perform app.assert_account_admin();
  -- Luật a: không tự sửa của mình.
  if p_user_id = auth.uid() then
    perform app.raise_error('HMT_KHONG_TU_DOI_TEN_DANG_NHAP', 'Quản trị không tự sửa tên đăng nhập của mình ở đây; nhờ Quản trị khác.');
  end if;
  -- Luật b: chỉ tài khoản nhân sự.
  select * into a from app.user_account where id = p_user_id and student_code is null and parent_code is null;
  if a.id is null then
    perform app.raise_error('HMT_KHONG_TIM_THAY', 'Không tìm thấy tài khoản nhân sự.');
  end if;
  -- Luật e: trùng tên hiện tại thì không có gì để lưu.
  if v_new = a.username then
    perform app.raise_error('HMT_KHONG_THAY_DOI', 'Tên đăng nhập mới trùng tên hiện tại.');
  end if;
  -- Luật c, d: đúng dạng, không trùng (không phân biệt hoa thường).
  perform app.assert_username_ok(v_new);
  -- Luật f: chỉ đổi cột username, qua cờ cục bộ của giao dịch.
  perform set_config('hmt.username_change', 'on', true);
  update app.user_account set username = v_new where id = p_user_id;
  perform set_config('hmt.username_change', '', true);
  return a.username;
end;
$$;
revoke execute on function app.admin_change_username(uuid, text) from public, anon;
grant execute on function app.admin_change_username(uuid, text) to authenticated;
comment on function app.admin_change_username(uuid, text) is
  'QT-03 Sửa tên đăng nhập (mig 1132): Quản trị đặt hoặc sửa tên đăng nhập của nhân sự khác; kiểm dạng, trùng không phân biệt hoa thường; không đổi mật khẩu, không thu hồi phiên; có nhật ký.';

select set_config('hmt.migration', '', false);
