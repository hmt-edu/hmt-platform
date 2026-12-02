-- G-DON-KHO PR3, migration 786: mật khẩu dùng chung giữa lịch dọn kho (pg_cron → app.file_cleanup_tick) và Edge Function file-cleanup.
-- Vì sao: Function chạy không cần đăng nhập (verify_jwt tắt như login-warm), ai biết địa chỉ cũng gọi được; Function chỉ cho phép khi header
-- x-file-cleanup-token khớp secret FILE_CLEANUP_TOKEN (so sánh hằng thời gian, sai hoặc thiếu → 401). Token KHÔNG để ở setting_def (Admin đọc được qua
-- màn Cài đặt): để ở bảng riêng KHÔNG cấp quyền cho ai (kể cả service_role, authenticated); chỉ hàm tick (chủ hàm) đọc để gửi đi.
-- Đặt token: app.file_cleanup_set_token(text) chỉ do chủ cơ sở dữ liệu (hmt-deploy) gọi; không ai khác có quyền chạy. Chưa đặt token thì tick KHÔNG gọi gì.
-- Chỉ thêm: 1 bảng, 1 hàm đặt token; thay thân app.file_cleanup_tick (thêm bước kiểm token và gửi header). Không đổi dữ liệu cũ.

create table app.file_cleanup_secret (
  id boolean primary key default true check (id),
  token text not null check (length(token) >= 32), -- allow-number: độ dài tối thiểu mật khẩu (ký tự)
  set_at timestamptz not null default now()
);
comment on table app.file_cleanup_secret is 'Mật khẩu dùng chung với Function file-cleanup (một dòng). Không cấp quyền cho vai trò nào; chỉ app.file_cleanup_tick (chủ hàm) đọc.';
alter table app.file_cleanup_secret enable row level security;
revoke all on app.file_cleanup_secret from public, anon, authenticated, service_role;

-- Đặt hoặc đổi token. Ai gọi: chủ cơ sở dữ liệu (hmt-deploy). Cùng giá trị phải dán vào secret FILE_CLEANUP_TOKEN của Function.
create function app.file_cleanup_set_token(p_token text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if p_token is null or length(p_token) < 32 then -- allow-number: độ dài tối thiểu mật khẩu (ký tự)
    raise exception 'Mật khẩu quá ngắn.' using errcode = 'P0001', hint = 'HMT_TOKEN_NGAN';
  end if;
  insert into app.file_cleanup_secret (id, token, set_at) values (true, p_token, now())
  on conflict (id) do update set token = excluded.token, set_at = now();
end;
$$;
revoke execute on function app.file_cleanup_set_token(text) from public, anon, authenticated, service_role;

-- Lịch gọi Function (thay thân của 783). Kết quả (chữ): 'TAT', 'DIA_CHI_SAI', 'CHUA_CO_TOKEN', 'DA_GOI'.
create or replace function app.file_cleanup_tick()
returns text
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_url text := btrim(coalesce(app.get_setting('file_cleanup_url'), ''));
  v_token text;
begin
  -- Luật: chưa điền địa chỉ (TAT hoặc rỗng) thì tắt, không gọi gì.
  if v_url = '' or upper(v_url) = 'TAT' then
    return 'TAT';
  end if;
  -- Luật: chỉ gọi đúng địa chỉ Function file-cleanup của dự án, không có tham số kèm theo.
  if v_url !~ '^https?://[^/?#[:space:]]+/functions/v1/file-cleanup$' then
    return 'DIA_CHI_SAI';
  end if;
  -- Luật: chưa đặt mật khẩu thì không gọi (Function cũng từ chối khi thiếu).
  select token into v_token from app.file_cleanup_secret where id;
  if v_token is null then
    return 'CHUA_CO_TOKEN';
  end if;
  perform net.http_post(url := v_url, body := '{}'::jsonb,
                        headers := jsonb_build_object('Content-Type', 'application/json', 'x-file-cleanup-token', v_token),
                        timeout_milliseconds := 10000); -- allow-number: hạn chờ kỹ thuật của yêu cầu (mili giây); Function tự chạy tiếp
  return 'DA_GOI';
end;
$$;
