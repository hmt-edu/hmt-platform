-- Migration 880 (thẻ C-1512-MAT-KHAU-APPS-SCRIPT, bước 1; Chat duyệt 02:44 15/12): hàng chờ gửi thư cấp tài khoản cho NHÂN VIÊN, GIÁO VIÊN, TRỢ GIẢNG.
-- Thư chứa LIÊN KẾT đặt mật khẩu (Supabase generateLink), gửi qua Apps Script riêng của HMT. Học sinh, phụ huynh KHÔNG có email thật nên không vào hàng chờ này.
-- Hàng chờ KHÔNG lưu liên kết (liên kết sinh ngay lúc gửi, nên không có bí mật nào nằm trong DB) và KHÔNG lưu mật khẩu. Chỉ lưu: ai, loại, trạng thái, số lần thử, mã lỗi ngắn.
-- Gửi dần theo hạn mức Apps Script: pg_cron mỗi 10 phút gọi app.email_outbox_tick(), hàm này gọi Edge Function send-account-link bằng pg_net
-- (cùng kiểu app.file_cleanup_tick, migration 783/786): mặc định TẮT (email_outbox_url = TAT), chưa đặt mật khẩu dùng chung thì không gọi.
-- Bảng không gắn nhật ký chuẩn (mỗi lần thử sẽ ghi một dòng nhật ký, phình DB gói Free); người tạo yêu cầu có ở created_by, lúc gửi ở sent_at, như login_event.

select set_config('hmt.migration', 'on', false);
create extension if not exists pg_cron;

insert into app.setting_def
  (key, name, value_type, unit, min_value, max_value, value, allow_branch_override, module, description)
values
  ('email_outbox_url', 'Địa chỉ Function gửi thư cấp tài khoản', 'TEXT', null, null, null, 'TAT', false, 'ADMIN',
   'TAT là TẮT (mặc định). Điền đúng địa chỉ dạng https://<mã dự án>.supabase.co/functions/v1/send-account-link (phải kết thúc bằng /functions/v1/send-account-link). Lịch 10 phút một lần gọi Function này để gửi thư đang chờ.'),
  ('email_outbox_batch', 'Số thư gửi tối đa mỗi lần chạy', 'INT', 'thư', 1, 50, '20', false, 'ADMIN',
   'Mỗi lần chạy (10 phút một lần) gửi tối đa chừng này thư; còn lại gửi ở lần sau, để nằm trong hạn mức gửi thư của Apps Script.'),
  ('email_outbox_max_attempts', 'Số lần thử gửi thư tối đa', 'INT', 'lần', 1, 20, '5', false, 'ADMIN',
   'Gửi lỗi thì thử lại tăng dần; quá số lần này thì dừng ở trạng thái Lỗi để Admin bấm Gửi lại.'),
  ('email_outbox_retry_minutes', 'Chờ giữa các lần thử gửi thư lại', 'INT', 'phút', 1, 1440, '30', false, 'ADMIN',
   'Lần thử thứ n chờ n lần số phút này (30, 60, 90...). Hết hạn mức ngày của Apps Script thì Function báo riêng và chờ sang ngày sau.');

-- Mật khẩu dùng chung giữa lịch (app.email_outbox_tick) và Function send-account-link: bảng riêng không cấp quyền cho ai, như migration 786.
create table app.email_outbox_secret (
  id boolean primary key default true check (id),
  token text not null check (length(token) >= 32), -- allow-number: độ dài tối thiểu mật khẩu (ký tự)
  set_at timestamptz not null default now()
);
comment on table app.email_outbox_secret is 'Mật khẩu dùng chung với Function send-account-link (một dòng). Không cấp quyền cho vai trò nào; chỉ app.email_outbox_tick (chủ hàm) đọc.';
alter table app.email_outbox_secret enable row level security;
revoke all on app.email_outbox_secret from public, anon, authenticated, service_role;

-- app.email_outbox_set_token(text): đặt hoặc đổi mật khẩu dùng chung. Ai gọi: chủ cơ sở dữ liệu (hmt-deploy). Cùng giá trị dán vào secret EMAIL_OUTBOX_TOKEN của Function.
create function app.email_outbox_set_token(p_token text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if p_token is null or length(p_token) < 32 then -- allow-number: độ dài tối thiểu mật khẩu (ký tự)
    raise exception 'Mật khẩu quá ngắn.' using errcode = 'P0001', hint = 'HMT_TOKEN_NGAN';
  end if;
  insert into app.email_outbox_secret (id, token, set_at) values (true, p_token, now())
  on conflict (id) do update set token = excluded.token, set_at = now();
end;
$$;
revoke execute on function app.email_outbox_set_token(text) from public, anon, authenticated, service_role;

-- Hàng chờ.
create table app.email_outbox (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references app.user_account (id),
  kind text not null check (kind in ('MOI', 'DAT_LAI')),
  status text not null default 'CHO' check (status in ('CHO', 'DANG_GUI', 'DA_GUI', 'LOI')),
  attempts integer not null default 0 check (attempts >= 0),
  next_attempt_at timestamptz not null default now(),
  last_error text check (length(last_error) <= 40), -- allow-number: mã lỗi ngắn, không chứa dữ liệu cá nhân
  sent_at timestamptz,
  created_at timestamptz not null default now(),
  created_by uuid,
  updated_at timestamptz not null default now(),
  updated_by uuid
);
comment on table app.email_outbox is 'Hàng chờ gửi thư cấp tài khoản (liên kết đặt mật khẩu) cho nhân viên. Không lưu liên kết, không lưu mật khẩu, không lưu địa chỉ email (đọc từ tài khoản lúc gửi).';
-- Chỉ mục: (1) hàm lấy việc tìm theo trạng thái và giờ thử tiếp; (2) màn Người dùng xem thư của một người; (3) mỗi người chỉ một thư đang chờ/đang gửi.
create index email_outbox_due_idx on app.email_outbox (next_attempt_at) where status in ('CHO', 'LOI', 'DANG_GUI');
create index email_outbox_user_idx on app.email_outbox (user_id, created_at desc);
create unique index email_outbox_open_uq on app.email_outbox (user_id) where status in ('CHO', 'DANG_GUI');
alter table app.email_outbox enable row level security;
-- Khuôn chuẩn (CLAUDE.md, bảng nghiệp vụ): điền created_by/updated_by, ghi audit_log (ai xếp thư cho ai), chặn xoá cứng. Bài kiểm 430 bắt buộc.
select app.apply_standard('app.email_outbox');
-- Admin xem được trạng thái gửi (màn QT-03, QT-18); không ai ghi trực tiếp, chỉ qua hàm.
create policy email_outbox_read on app.email_outbox for select to authenticated
  using ((select app.current_user_ready()) and (select app.has_permission('ADMIN', 'XEM')));
revoke all on app.email_outbox from public, anon, authenticated, service_role;
grant select on app.email_outbox to authenticated;

-- ---------------------------------------------------------------------------
-- app.queue_account_email(user_id, loại) -> uuid: xếp một thư cấp tài khoản vào hàng chờ.
-- Ai gọi: Admin (Edge Function admin-users, import-users, nút Gửi lại). Loại: MOI (tài khoản mới), DAT_LAI (Đặt lại mật khẩu).
-- Luật: chỉ tài khoản có email thật (nhân viên, giáo viên, trợ giảng); học sinh, phụ huynh bị từ chối (HMT_EMAIL_KHONG_GUI_DUOC).
-- Luật: mỗi người một thư đang chờ; bấm lại khi còn chờ thì đặt lại lịch gửi ngay, không tạo thư thứ hai; đang gửi dở thì giữ nguyên;
-- thư cũ đang Lỗi còn lượt thử thì bị huỷ lượt thử khi tạo thư mới.
-- ---------------------------------------------------------------------------
create or replace function app.queue_account_email(p_user_id uuid, p_kind text)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_account app.user_account;
  v_id uuid;
begin
  perform app.assert_account_admin();
  if p_kind not in ('MOI', 'DAT_LAI') then
    perform app.raise_error('HMT_YEU_CAU_SAI', 'Loại thư không hợp lệ.');
  end if;
  select * into v_account from app.user_account where id = p_user_id;
  if v_account.id is null then
    perform app.raise_error('HMT_KHONG_TIM_THAY', 'Không tìm thấy người dùng.');
  end if;
  -- Luật: học sinh, phụ huynh dùng địa chỉ nội bộ, không nhận thư.
  if v_account.student_code is not null or v_account.parent_code is not null or v_account.login_name !~ '^[^@]+@[^@]+$'
     or v_account.login_name ~* '@(hocsinh|phuhuynh)\.hoamatoan\.edu\.vn$' then
    perform app.raise_error('HMT_EMAIL_KHONG_GUI_DUOC', 'Tài khoản này không có email thật nên không gửi thư được.');
  end if;
  -- Luật (Ra soát 04:24, Chat chốt 04:30): công tắc gửi thư TẮT (email_outbox_url = TAT hoặc rỗng) thì KHÔNG xếp thư, nếu không màn báo «đã xếp thư» mà
  -- không thư nào đi và người dùng không vào được. Từ chối bằng mã riêng để Edge/giao diện không đổi mật khẩu hay hứa việc không xảy ra.
  if btrim(coalesce(app.get_setting('email_outbox_url'), '')) = '' or upper(btrim(app.get_setting('email_outbox_url'))) = 'TAT' then
    perform app.raise_error('HMT_THU_DANG_TAT', 'Chưa bật gửi thư cấp tài khoản, liên hệ Admin hệ thống.');
  end if;
  -- Luật (Ra soát #1400): Gửi lại thì HUỶ lượt thử còn lại của thư cũ đang Lỗi (next_attempt_at = vô hạn), nếu không thư cũ tự thử lại và thành hai thư,
  -- liên kết của thư trước bị liên kết mới vô hiệu. Thư cũ giữ làm lịch sử.
  update app.email_outbox set next_attempt_at = 'infinity', updated_at = now()
   where user_id = p_user_id and status = 'LOI' and next_attempt_at <> 'infinity';
  insert into app.email_outbox (user_id, kind, created_by) values (p_user_id, p_kind, auth.uid())
  on conflict (user_id) where status in ('CHO', 'DANG_GUI')
  do update set kind = excluded.kind, next_attempt_at = now(), attempts = 0, last_error = null, updated_at = now()
     where app.email_outbox.status = 'CHO'
  returning id into v_id;
  -- Đang gửi dở (DANG_GUI): không đổi gì, trả dòng hiện có.
  if v_id is null then
    select id into v_id from app.email_outbox where user_id = p_user_id and status = 'DANG_GUI';
  end if;
  return v_id;
end;
$$;
revoke execute on function app.queue_account_email(uuid, text) from public, anon;
grant execute on function app.queue_account_email(uuid, text) to authenticated;

-- ---------------------------------------------------------------------------
-- app.claim_email_outbox() -> jsonb: lấy các thư đến hạn để gửi, đánh dấu đang gửi.
-- Ai gọi: chỉ Edge Function send-account-link (service_role). Đến hạn: CHO, hoặc LOI còn lượt thử, hoặc DANG_GUI kẹt quá 15 phút (Function chết giữa chừng).
-- Kết quả: mảng {id, user_id, email, name, kind}. Số thư mỗi lần theo email_outbox_batch. Khoá dòng, bỏ qua dòng đang bị lấy (hai lần chạy chồng nhau không gửi trùng).
-- ---------------------------------------------------------------------------
create or replace function app.claim_email_outbox()
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_batch integer := app.get_setting_int('email_outbox_batch');
  v_max integer := app.get_setting_int('email_outbox_max_attempts');
  v_result jsonb;
begin
  with due as (
    select o.id from app.email_outbox o
     where o.next_attempt_at <= now()
       and (o.status = 'CHO'
            or (o.status = 'LOI' and o.attempts < v_max)
            or (o.status = 'DANG_GUI' and o.updated_at < now() - interval '15 minutes')) -- allow-number: thời gian coi là kẹt
     order by o.next_attempt_at
     limit v_batch
       for update skip locked),
  taken as (
    update app.email_outbox o set status = 'DANG_GUI', attempts = o.attempts + 1, updated_at = now()
      from due where o.id = due.id
    returning o.id, o.user_id, o.kind)
  select coalesce(jsonb_agg(jsonb_build_object('id', t.id, 'user_id', t.user_id, 'email', a.login_name,
                                               'name', a.display_name, 'kind', t.kind)), '[]'::jsonb)
    into v_result
    from taken t join app.user_account a on a.id = t.user_id;
  return v_result;
end;
$$;
revoke execute on function app.claim_email_outbox() from public, anon, authenticated;
grant execute on function app.claim_email_outbox() to service_role;

-- ---------------------------------------------------------------------------
-- app.finish_email_outbox(id, thành công, mã lỗi, chờ phút) : ghi kết quả một lần gửi.
-- Ai gọi: chỉ Edge Function send-account-link (service_role). Thành công: DA_GUI + sent_at. Lỗi: LOI, lần thử sau = lần thử thứ n nhân email_outbox_retry_minutes
-- (hoặc p_retry_minutes khi Function biết cần chờ lâu hơn); quá email_outbox_max_attempts thì dừng hẳn (chờ Admin bấm Gửi lại).
-- Riêng mã QUOTA (hết hạn mức ngày): trả lại lượt thử, chờ p_retry_minutes, không bao giờ dừng hẳn.
-- ---------------------------------------------------------------------------
create or replace function app.finish_email_outbox(p_id uuid, p_ok boolean, p_error text default null, p_retry_minutes integer default null)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_row app.email_outbox;
  v_wait integer;
begin
  select * into v_row from app.email_outbox where id = p_id for update;
  if v_row.id is null then
    perform app.raise_error('HMT_KHONG_TIM_THAY', 'Không có thư này.');
  end if;
  if p_ok then
    update app.email_outbox set status = 'DA_GUI', sent_at = now(), last_error = null, updated_at = now() where id = p_id;
    return;
  end if;
  v_wait := coalesce(p_retry_minutes, v_row.attempts * app.get_setting_int('email_outbox_retry_minutes'));
  -- Luật (Ra soát #1404): hoãn vì hết hạn mức ngày (QUOTA) KHÔNG phải lỗi của thư: trả lại lượt thử vừa lấy và không bao giờ dừng hẳn,
  -- nếu không lô nạp lớn hơn hạn mức Apps Script sẽ cạn lượt sau vài ngày mà chưa ai gửi được.
  if p_error = 'QUOTA' then
    update app.email_outbox
       set status = 'LOI', last_error = 'QUOTA', attempts = greatest(attempts - 1, 0),
           next_attempt_at = now() + make_interval(mins => v_wait), updated_at = now()
     where id = p_id;
    return;
  end if;
  update app.email_outbox
     set status = 'LOI', last_error = left(coalesce(nullif(btrim(p_error), ''), 'LOI'), 40), -- allow-number: độ dài mã lỗi tối đa
         next_attempt_at = case when v_row.attempts >= app.get_setting_int('email_outbox_max_attempts') then 'infinity'::timestamptz
                                else now() + make_interval(mins => v_wait) end,
         updated_at = now()
   where id = p_id;
end;
$$;
revoke execute on function app.finish_email_outbox(uuid, boolean, text, integer) from public, anon, authenticated;
grant execute on function app.finish_email_outbox(uuid, boolean, text, integer) to service_role;

-- ---------------------------------------------------------------------------
-- app.email_outbox_tick() -> text: lịch gọi Function. Ai gọi: pg_cron (postgres), không ai khác.
-- Kết quả (chữ): 'TAT', 'DIA_CHI_SAI', 'CHUA_CO_TOKEN', 'KHONG_CO_VIEC', 'DA_GOI'. Không gọi khi không có thư đến hạn (tiết kiệm lượt gọi Function).
-- ---------------------------------------------------------------------------
create or replace function app.email_outbox_tick()
returns text
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_url text := btrim(coalesce(app.get_setting('email_outbox_url'), ''));
  v_token text;
begin
  -- Luật: chưa điền địa chỉ (TAT hoặc rỗng) thì tắt, không gọi gì.
  if v_url = '' or upper(v_url) = 'TAT' then
    return 'TAT';
  end if;
  -- Luật: chỉ gọi đúng địa chỉ Function send-account-link của dự án, không có tham số kèm theo.
  if v_url !~ '^https?://[^/?#[:space:]]+/functions/v1/send-account-link$' then
    return 'DIA_CHI_SAI';
  end if;
  select token into v_token from app.email_outbox_secret where id;
  if v_token is null then
    return 'CHUA_CO_TOKEN';
  end if;
  if not exists (select from app.email_outbox o
                  where o.next_attempt_at <= now() and o.status in ('CHO', 'LOI', 'DANG_GUI')
                    and (o.status <> 'LOI' or o.attempts < app.get_setting_int('email_outbox_max_attempts'))) then
    return 'KHONG_CO_VIEC';
  end if;
  perform net.http_post(url := v_url, body := '{}'::jsonb,
                        headers := jsonb_build_object('Content-Type', 'application/json', 'x-email-outbox-token', v_token),
                        timeout_milliseconds := 10000); -- allow-number: hạn chờ kỹ thuật của yêu cầu (mili giây); Function tự chạy tiếp
  return 'DA_GOI';
end;
$$;
revoke execute on function app.email_outbox_tick() from public, anon, authenticated, service_role;

select cron.schedule('hmt-email-outbox', '*/10 * * * *', 'select app.email_outbox_tick()');
