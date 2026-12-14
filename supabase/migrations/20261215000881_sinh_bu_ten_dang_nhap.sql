-- Migration 881 (thẻ C-1512-TEN-DANG-NHAP, việc 1; anh Trường chốt 15/12 giữ quy tắc R-V2-08): sinh bù tên đăng nhập cho tài khoản nhân sự còn trống,
-- và sửa lỗi chống trùng của app.suggest_username.
-- Vì sao: hàm nạp dữ liệu tìm người phụ trách theo tên đăng nhập (username); tài khoản trống thì mọi dòng gán cho người đó đều trượt.
-- Lỗi sửa: app.suggest_username (migration 64) chỉ tránh trùng với cột login_name (email), KHÔNG tránh trùng với cột username, nên gợi ý có thể trùng tên đã có.
-- Làm gì: (1) sửa suggest_username tránh trùng cả username lẫn login_name; (2) app.backfill_missing_usernames() sinh bù, chạy MỘT lần ngay trong migration;
-- (3) app.list_accounts_missing_username() cho Admin xem tài khoản còn trống (họ tên không có chữ để sinh) để đặt tay ở QT-03.
-- Không đụng tài khoản học sinh, phụ huynh (đăng nhập bằng mã HS, PH) và tài khoản đã có tên đăng nhập.

select set_config('hmt.migration', 'on', false);

-- 1. app.suggest_username: thân migration 64, sửa điều kiện trùng. Trùng thì thêm số tăng dần (annv1, annv2).
create or replace function app.suggest_username(p_full_name text)
returns text
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_words text[];
  v_base text;
  v_name text;
  v_n integer := 0;
begin
  -- Luật: bỏ dấu, chữ thường, chỉ giữ chữ cái a-z và khoảng trắng.
  v_words := regexp_split_to_array(btrim(regexp_replace(app.fold_text(p_full_name), '[^a-z ]', '', 'g')), '\s+');
  if v_words is null or v_words[1] is null or v_words[1] = '' then
    perform app.raise_error('HMT_THIEU_TEN', 'Họ tên không có chữ nào để tạo tên đăng nhập.');
  end if;

  -- Luật: tên (từ cuối) + chữ cái đầu của họ và tên đệm theo thứ tự.
  v_base := v_words[cardinality(v_words)] || coalesce((
    select string_agg(left(w, 1), '' order by ord)
      from unnest(v_words[1:cardinality(v_words) - 1]) with ordinality as t(w, ord)), '');

  -- Luật (sửa 881): trùng với tên đăng nhập (username) hoặc email đăng nhập (login_name) đã có thì thêm số tăng dần.
  v_name := v_base;
  while exists (select from app.user_account where lower(username) = v_name or login_name = v_name) loop
    v_n := v_n + 1;
    v_name := v_base || v_n;
  end loop;
  return v_name;
end;
$$;

-- 2. app.backfill_missing_usernames() -> integer: sinh bù tên đăng nhập cho tài khoản nhân sự (không phải học sinh, phụ huynh) còn trống.
-- Ai gọi: chỉ migration này (không mở cho ai). Kết quả: số tài khoản đã sinh bù.
-- Luật: duyệt theo thứ tự tạo rồi id, mỗi tài khoản một lệnh sửa nên hai người trùng tên trong CÙNG lượt chạy ra hai tên khác nhau (annv1, annv2).
-- Luật: họ tên không có chữ, hoặc tên sinh ra không đúng dạng tên đăng nhập (a-z đầu, 2 đến 40 ký tự) thì BỎ QUA, không sinh tên rác; Admin xem danh sách bỏ qua bằng hàm 3.
create or replace function app.backfill_missing_usernames()
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_row record;
  v_name text;
  v_done integer := 0;
begin
  for v_row in
    select a.id, a.display_name from app.user_account a
     where a.username is null and a.student_code is null and a.parent_code is null
     order by a.created_at, a.id
  loop
    begin
      v_name := app.suggest_username(v_row.display_name);
    exception when others then
      continue; -- họ tên không có chữ: bỏ qua
    end;
    if v_name !~ '^[a-z][a-z0-9._-]{1,39}$' then
      continue;
    end if;
    update app.user_account set username = v_name where id = v_row.id;
    v_done := v_done + 1;
  end loop;
  return v_done;
end;
$$;
revoke execute on function app.backfill_missing_usernames() from public, anon, authenticated, service_role;

-- 3. app.list_accounts_missing_username() -> jsonb: tài khoản nhân sự còn trống tên đăng nhập. Ai gọi: Admin (đặt tay ở QT-03 «Đặt tên đăng nhập»).
-- Kết quả: [{id, display_name, staff_code, branch_code, is_locked}], tối đa theo list_page_size_max. Không chứa email.
create or replace function app.list_accounts_missing_username()
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  perform app.assert_account_admin();
  return coalesce((
    select jsonb_agg(jsonb_build_object('id', t.id, 'display_name', t.display_name, 'staff_code', t.staff_code,
                                        'branch_code', t.branch_code, 'is_locked', t.is_locked) order by t.display_name, t.id)
      from (select a.id, a.display_name, a.staff_code, b.code as branch_code, a.is_locked
              from app.user_account a left join app.branch b on b.id = a.branch_id
             where a.username is null and a.student_code is null and a.parent_code is null
             order by a.display_name, a.id
             limit app.get_setting_int('list_page_size_max')) t), '[]'::jsonb);
end;
$$;
revoke execute on function app.list_accounts_missing_username() from public, anon;
grant execute on function app.list_accounts_missing_username() to authenticated;

-- 4. Chạy một lần.
select app.backfill_missing_usernames();
