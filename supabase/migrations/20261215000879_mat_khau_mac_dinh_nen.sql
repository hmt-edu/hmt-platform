-- Migration 879 (thẻ C-1512-MAT-KHAU-MAC-DINH, bước 1): nền cho mật khẩu mặc định (anh Trường chốt 15/12: không gửi email, dùng mật khẩu mặc định, bắt đổi lần đầu).
-- Làm hai việc bảo mật TRƯỚC khi có khoá: (a) chỉ Admin đọc được khoá default_password (chính sách, hàm get_setting); (b) nhật ký không bao giờ chép giá trị khoá này.
-- Thêm: tham số temp_password_valid_days (hạn mật khẩu tạm), hàm app.temp_password_expired, chặn ở app.login_precheck và ở hook cấp token (đóng đường gọi thẳng Supabase Auth).
-- Hạn dùng tính từ app.user_temp_password.created_at (đặt lúc cấp hoặc Đặt lại, xoá khi người dùng đổi mật khẩu): không cần cột mới.
-- Giá trị đầu của default_password là CHUỖI GIỮ CHỖ, không phải mật khẩu thật (repo công khai, không để mật khẩu trong migration). Edge Function (bước 2) từ chối cấp tài khoản khi còn chuỗi giữ chỗ.

select set_config('hmt.migration', 'on', false);

-- ---------------------------------------------------------------------------
-- 1. Khai báo hai tham số.
-- ---------------------------------------------------------------------------
insert into app.setting_def
  (key, name, value_type, unit, min_value, max_value, value, allow_branch_override, module, description)
values
  ('default_password', 'Mật khẩu mặc định cho tài khoản mới', 'TEXT', null, null, null, '__CHUA_DAT__', false, 'ADMIN',
   'Chỉ Admin đọc và sửa. Mọi tài khoản mới (tạo lẻ, nạp, phụ huynh, học sinh) và Đặt lại mật khẩu dùng mật khẩu này, bắt đổi ở lần đăng nhập đầu. Giá trị không vào nhật ký. Phải đặt trước khi cấp tài khoản.'),
  ('temp_password_valid_days', 'Hạn dùng mật khẩu tạm (chưa đổi)', 'INT', 'ngày', 1, 90, '7', false, 'ADMIN',
   'Tài khoản chưa đổi mật khẩu tạm sau số ngày này không đăng nhập được; báo liên hệ quản trị viên để đặt lại.');

-- Luật: khi Admin lưu mật khẩu mặc định, kiểm theo chính sách mật khẩu chung (độ dài tối thiểu, bắt chữ và số). Chuỗi giữ chỗ của migration được bỏ qua.
create or replace function app.tg_default_password_rules()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if new.key <> 'default_password' or new.value = '__CHUA_DAT__' or app.is_migration() then
    return new;
  end if;
  if length(new.value) < app.get_setting_int('password_min_length') then
    perform app.raise_error('HMT_MAT_KHAU_YEU', format('Mật khẩu mặc định phải có ít nhất %s ký tự.', app.get_setting_int('password_min_length')));
  end if;
  if app.get_setting_bool('password_require_letter_digit') and (new.value !~ '[[:alpha:]]' or new.value !~ '[0-9]') then
    perform app.raise_error('HMT_MAT_KHAU_YEU', 'Mật khẩu mặc định phải có cả chữ và số.');
  end if;
  return new;
end;
$$;
create trigger setting_def_default_password before insert or update on app.setting_def
  for each row execute function app.tg_default_password_rules();

-- ---------------------------------------------------------------------------
-- 2. Chặn rò (a): chỉ Admin đọc khoá default_password.
-- Chính sách đọc bảng (thân từ migration 469, thêm điều kiện khoá) và hàm get_setting (thân từ migration 470, thêm một luật).
-- Nơi gọi không có phiên (Edge Function dùng service_role, hook, pg_cron) không bị chặn: service_role bỏ qua RLS, get_setting kiểm auth.uid().
-- ---------------------------------------------------------------------------
alter policy setting_def_read on app.setting_def
  using ((select app.current_user_ready())
         and ((select app.is_staff()) or key = 'student_idle_logout_minutes')
         and (key <> 'default_password' or (select app.has_permission('ADMIN', 'XEM'))));

create or replace function app.get_setting(p_key text, p_branch_id uuid default null)
returns text
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_value text;
begin
  -- Luật (D35, R2b, R2c): người không phải nhân viên chỉ đọc vài khoá cổng cần.
  if (select auth.uid()) is not null and not app.is_staff()
     and p_key not in ('student_idle_logout_minutes', 'list_page_size', 'list_page_size_default', 'list_page_size_max',
                       'password_min_length', 'password_require_letter_digit') then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền đọc tham số này.');
  end if;
  -- Luật mới (migration 879): mật khẩu mặc định chỉ Admin đọc; phiên nhân viên khác bị chặn. Không có phiên (máy chủ) vẫn đọc được.
  if p_key = 'default_password' and (select auth.uid()) is not null and not app.has_permission('ADMIN', 'XEM') then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền đọc tham số này.');
  end if;
  if not exists (select from app.setting_def where key = p_key) then
    perform app.raise_error('HMT_CAI_DAT_KHONG_CO', format('Chưa khai báo tham số "%s".', p_key));
  end if;
  select sb.value into v_value
    from app.setting_branch sb
   where sb.setting_key = p_key and sb.branch_id = p_branch_id and sb.is_active;
  if v_value is null then
    select value into v_value from app.setting_def where key = p_key;
  end if;
  return v_value;
end;
$$;

-- ---------------------------------------------------------------------------
-- 3. Chặn rò (b): nhật ký không chép giá trị default_password.
-- app.tg_audit: nguyên thân migration 011, thêm một luật che. Sửa: ghi ["đã đổi","đã đổi"] thay cặp [cũ, mới]. Xoá: che cột value trong dòng cũ.
-- app.list_setting_history đọc old_value/new_value từ nhật ký nên chỉ hiện «đã đổi».
-- ---------------------------------------------------------------------------
create or replace function app.tg_audit()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_table_id smallint := TG_ARGV[0]::smallint;
  v_old jsonb;
  v_new jsonb;
  v_changes jsonb;
  v_secret boolean := false;
begin
  -- Luật bảo mật (879): dòng khoá mật khẩu mặc định không để lộ giá trị vào nhật ký.
  if TG_TABLE_NAME = 'setting_def' and TG_TABLE_SCHEMA = 'app' then
    v_secret := (case when TG_OP = 'DELETE' then old.key else new.key end) = 'default_password';
  end if;

  if TG_OP = 'INSERT' then
    insert into app.audit_log (table_id, record_id, action, actor)
    values (v_table_id, new.id, 'I', app.current_actor());
    return new;
  end if;

  -- Luật: xoá chép cả dòng cũ, kèm lý do xoá (che giá trị nếu là khoá bí mật).
  if TG_OP = 'DELETE' then
    insert into app.audit_log (table_id, record_id, action, changes, actor)
    values (v_table_id, old.id, 'D',
            jsonb_build_object('row', case when v_secret then to_jsonb(old) || jsonb_build_object('value', 'đã che') else to_jsonb(old) end,
                               'reason', nullif(current_setting('hmt.hard_delete_reason', true), '')),
            app.current_actor());
    return old;
  end if;

  v_old := to_jsonb(old) - array['created_at', 'created_by', 'updated_at', 'updated_by'];
  v_new := to_jsonb(new) - array['created_at', 'created_by', 'updated_at', 'updated_by'];
  select jsonb_object_agg(n.key, jsonb_build_array(v_old -> n.key, n.value))
    into v_changes
    from jsonb_each(v_new) as n
   where (v_old -> n.key) is distinct from n.value;

  if v_secret and v_changes ? 'value' then
    v_changes := v_changes || jsonb_build_object('value', jsonb_build_array('đã đổi', 'đã đổi'));
  end if;

  if v_changes is not null then
    insert into app.audit_log (table_id, record_id, action, changes, actor)
    values (v_table_id, new.id, 'U', v_changes, app.current_actor());
  end if;
  return new;
end;
$$;

-- ---------------------------------------------------------------------------
-- 4. Hạn dùng mật khẩu tạm.
-- app.temp_password_expired(user_id) -> boolean: đúng khi tài khoản đang bị bắt đổi mật khẩu lần đầu (cùng điều kiện với app.first_password_change_required,
--   nên tắt bắt đổi của loại tài khoản đó thì hạn cũng không áp) VÀ mật khẩu tạm cấp quá temp_password_valid_days ngày.
-- Ai gọi: hook cấp token và login_precheck (đều chạy bằng quyền chủ); không cấp cho người dùng.
-- Không có dòng mật khẩu tạm (tài khoản cũ, dữ liệu giả) thì không hết hạn.
-- ---------------------------------------------------------------------------
create or replace function app.temp_password_expired(p_user_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select from app.user_account u
      join app.user_temp_password t on t.user_id = u.id
     where u.id = p_user_id
       and app.first_password_change_required(u)
       and t.created_at + make_interval(days => app.get_setting_int('temp_password_valid_days')::integer) < now());
$$;
revoke execute on function app.temp_password_expired(uuid) from public, anon, authenticated;

-- app.login_precheck: thân migration 013, thêm kết quả HET_HAN_MAT_KHAU_TAM sau hai kiểm khoá. Edge login (bước 3) đổi thành câu báo riêng;
-- trước đó giá trị lạ này vẫn an toàn vì hook cấp token từ chối (mục 5).
create or replace function app.login_precheck(p_login_name text)
returns text
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_name text := lower(btrim(p_login_name));
  v_account app.user_account;
  v_failures integer;
  v_last_failure timestamptz;
begin
  select * into v_account from app.user_account where login_name = v_name;

  if v_account.id is not null then
    if v_account.is_locked then
      return 'TAI_KHOAN_KHOA';
    end if;
    if v_account.temp_locked_until is not null and v_account.temp_locked_until > now() then
      return 'KHOA_TAM';
    end if;
    -- Luật mới (879): mật khẩu tạm quá hạn.
    if app.temp_password_expired(v_account.id) then
      return 'HET_HAN_MAT_KHAU_TAM';
    end if;
    return 'OK';
  end if;

  select count(*)::integer, max(at) into v_failures, v_last_failure
    from app.login_event where login_name = v_name and result = 'KHONG_CO_TAI_KHOAN';
  if v_failures >= app.get_setting_int('login_lock_after_failures')
     and v_last_failure + make_interval(mins => app.get_setting_int('login_lock_minutes')::integer) > now() then
    return 'KHOA_TAM';
  end if;
  return 'OK';
end;
$$;

-- ---------------------------------------------------------------------------
-- 5. Hook cấp token: thân migration 473, thêm một luật sau hai luật khoá. Hook chạy cả khi trình duyệt gọi thẳng Supabase Auth (bỏ qua login_precheck),
-- nên đây là chỗ chặn thật; login_precheck chỉ để báo câu rõ ràng. Lần sau viết lại hàm này phải lấy thân từ bản mới nhất (migration này).
-- ---------------------------------------------------------------------------
create or replace function app.custom_access_token_hook(event jsonb)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := (event ->> 'user_id')::uuid;
  v_account app.user_account;
  v_claims jsonb := event -> 'claims';
  v_roles jsonb;
begin
  select * into v_account from app.user_account where id = v_user_id;

  if v_account.id is null then
    return jsonb_build_object('claims', v_claims || jsonb_build_object('hmt_roles', '[]'::jsonb));
  end if;

  -- Luật: tài khoản bị khoá không được cấp token.
  if v_account.is_locked then
    return jsonb_build_object('error', jsonb_build_object(
      'http_code', 403, 'message', 'Tài khoản đã bị khoá. Liên hệ quản trị viên.')); -- allow-number: mã HTTP 403 theo chuẩn hook Supabase
  end if;

  -- Luật: đang khoá tạm (sai mật khẩu nhiều lần) không được cấp token, kể cả khi gọi thẳng Supabase Auth.
  if v_account.temp_locked_until is not null and v_account.temp_locked_until > now() then
    return jsonb_build_object('error', jsonb_build_object(
      'http_code', 429, 'message', 'Đăng nhập tạm thời bị chặn, thử lại sau.')); -- allow-number: mã HTTP 429 theo chuẩn hook Supabase
  end if;

  -- Luật mới (879): mật khẩu tạm quá hạn (chưa đổi sau temp_password_valid_days ngày) không được cấp token, kể cả khi gọi thẳng Supabase Auth hay làm mới phiên.
  if app.temp_password_expired(v_user_id) then
    return jsonb_build_object('error', jsonb_build_object(
      'http_code', 403, 'message', 'Mật khẩu tạm đã hết hạn. Liên hệ quản trị viên để đặt lại mật khẩu.')); -- allow-number: mã HTTP 403 theo chuẩn hook Supabase
  end if;

  select coalesce(jsonb_agg(ur.role_code order by r.sort_order), '[]'::jsonb) into v_roles
    from app.user_role ur join app.role r on r.code = ur.role_code
   where ur.user_id = v_user_id and ur.is_active;

  v_claims := v_claims || jsonb_build_object(
    'hmt_roles', v_roles,
    'hmt_branch_id', v_account.branch_id,
    'hmt_branch_code', (select code from app.branch where id = v_account.branch_id),
    'hmt_must_change_password', app.first_password_change_required(v_account),
    'hmt_name', v_account.display_name,
    'hmt_session_version', v_account.session_version,
    'hmt_portals', (select coalesce(jsonb_agg(distinct p), '[]'::jsonb)
                      from app.user_role ur join app.role r on r.code = ur.role_code, unnest(r.portals) as p
                     where ur.user_id = v_user_id and ur.is_active and not (p = any (r.view_only_portals))),
    'hmt_view_only_portals', (select coalesce(jsonb_agg(distinct p), '[]'::jsonb)
                      from app.user_role ur join app.role r on r.code = ur.role_code, unnest(r.view_only_portals) as p
                     where ur.user_id = v_user_id and ur.is_active
                       and not exists (select from app.user_role ur2 join app.role r2 on r2.code = ur2.role_code
                                        where ur2.user_id = v_user_id and ur2.is_active
                                          and p = any (r2.portals) and not (p = any (r2.view_only_portals)))),
    'hmt_require_mfa', exists (select from app.user_role ur where ur.user_id = v_user_id and ur.is_active and app.mfa_required_for_role(ur.role_code)),
    'hmt_mfa_optional', not app.mfa_enforced()
                        and exists (select from app.user_role ur join app.role r on r.code = ur.role_code
                                     where ur.user_id = v_user_id and ur.is_active and r.require_mfa));
  return jsonb_build_object('claims', v_claims);
end;
$$;
