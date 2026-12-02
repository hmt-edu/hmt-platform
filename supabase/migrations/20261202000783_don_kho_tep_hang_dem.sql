-- G-DON-KHO (Chat 02/12): việc dọn kho tệp hằng đêm, hạng 3 (tệp quá hạn giữ delete_after; luật dọn hạng 1, 2 theo học sinh chưa vào đây).
-- Thiết kế (Chat duyệt 08:30 02/12): pg_cron 20:00 UTC (03:00 giờ Việt Nam) gọi app.file_cleanup_tick(); hàm này chỉ gọi Edge Function file-cleanup bằng pg_net
-- (mẫu login-warm, mig 301; khoá kho tệp chỉ có ở Function). Function hỏi file_cleanup_begin (chọn tệp, ghi sổ), xoá từng tệp ở kho, báo file_cleanup_mark, kết thúc file_cleanup_finish.
-- MẶC ĐỊNH CHẠY THỬ: file_cleanup_dry_run = true (mig 664): chỉ ghi sổ «sẽ xoá N tệp», KHÔNG đổi trạng thái, KHÔNG xoá gì. Bật xoá thật là việc của Admin sau này, không bật ở đây.
-- MẶC ĐỊNH TẮT: file_cleanup_url = TAT thì lịch không gọi gì. Chỉ thêm: bảng sổ mới, 2 tham số, 4 hàm, 1 lịch. Không đổi bảng, quyền, dữ liệu cũ.
-- Tệp tìm thấy: DANG_DUNG có delete_after trước hôm nay (giờ VN), và CHO_TAI tạo quá 1 giờ (tải dở, kế hoạch luu-tru-tep-drive §3). Mỗi lần tối đa file_cleanup_batch tệp.
-- Tệp xoá lỗi thì ghi sổ, giữ nguyên trạng thái, đêm sau thử lại; không chặn tệp khác. Chạy lại không xoá trùng (tệp đã DA_XOA không được chọn nữa).

create extension if not exists pg_net with schema extensions;
create extension if not exists pg_cron;
select set_config('hmt.migration', 'on', false);

insert into app.setting_def
  (key, name, value_type, unit, min_value, max_value, value, allow_branch_override, module, legacy_ref, description)
values
  ('file_cleanup_url', 'Địa chỉ Function dọn kho tệp', 'TEXT', null, null, null, 'TAT', false, 'HOC_TAP', 'G-DON-KHO',
   'TAT là TẮT lịch dọn (mặc định). Điền đúng địa chỉ dạng https://<mã dự án>.supabase.co/functions/v1/file-cleanup (phải kết thúc bằng /functions/v1/file-cleanup). Lịch 03:00 giờ Việt Nam gọi Function này; việc dọn còn tuỳ tham số «Việc dọn tệp chỉ chạy thử».'),
  ('file_cleanup_batch', 'Số tệp dọn tối đa mỗi lần', 'INT', 'tệp', 1, 1000, '200', false, 'HOC_TAP', 'G-DON-KHO',
   'Mỗi đêm dọn tối đa chừng này tệp; tệp còn lại dọn đêm sau.');

-- Sổ mỗi lần chạy: số tệp, dung lượng, lỗi. KHÔNG ghi tên tệp, tên học sinh hay nội dung. Không có created_by: ghi bởi hàm hệ thống (như login_event).
create table app.file_cleanup_run (
  id uuid primary key default gen_random_uuid(),
  started_at timestamptz not null default now(),
  finished_at timestamptz,
  dry_run boolean not null,
  found_count integer not null check (found_count >= 0),
  found_bytes bigint not null check (found_bytes >= 0),
  deleted_count integer not null default 0 check (deleted_count >= 0),
  deleted_bytes bigint not null default 0 check (deleted_bytes >= 0),
  error_count integer not null default 0 check (error_count >= 0),
  error_codes jsonb not null default '{}'::jsonb -- mã lỗi tóm tắt (HMT_*) và số lần
);
comment on table app.file_cleanup_run is 'Sổ việc dọn kho tệp: mỗi lần chạy một dòng (số tệp tìm thấy, đã xoá, lỗi, dung lượng). Chỉ Admin đọc; chỉ hàm file_cleanup_* ghi.';
create index file_cleanup_run_started_idx on app.file_cleanup_run (started_at desc);
alter table app.file_cleanup_run enable row level security;
revoke all on app.file_cleanup_run from public, anon, authenticated, service_role;
grant select on app.file_cleanup_run to authenticated;
create policy file_cleanup_run_read on app.file_cleanup_run for select to authenticated using ((select app.has_permission('ADMIN', 'XEM')));

-- Lịch gọi Function. Ai gọi: pg_cron (postgres), không ai khác. Kết quả (chữ): 'TAT', 'DIA_CHI_SAI', 'DA_GOI'.
create function app.file_cleanup_tick()
returns text
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_url text := btrim(coalesce(app.get_setting('file_cleanup_url'), ''));
begin
  -- Luật: chưa điền địa chỉ (TAT hoặc rỗng) thì tắt, không gọi gì.
  if v_url = '' or upper(v_url) = 'TAT' then
    return 'TAT';
  end if;
  -- Luật: chỉ gọi đúng địa chỉ Function file-cleanup của dự án, không có tham số kèm theo.
  if v_url !~ '^https?://[^/?#[:space:]]+/functions/v1/file-cleanup$' then
    return 'DIA_CHI_SAI';
  end if;
  perform net.http_post(url := v_url, body := '{}'::jsonb, headers := '{"Content-Type": "application/json"}'::jsonb,
                        timeout_milliseconds := 10000); -- allow-number: hạn chờ kỹ thuật của yêu cầu (mili giây); Function tự chạy tiếp
  return 'DA_GOI';
end;
$$;

-- Bắt đầu một lần dọn. Ai gọi: Function file-cleanup (service_role). Trả jsonb:
--   {skipped: 'VUA_CHAY'} nếu có lần chạy trong 10 phút qua (chặn gọi dồn, kể cả gọi nhầm);
--   {run_id, dry_run: true, found, files: []} khi chạy thử: chỉ ghi sổ, không đổi gì;
--   {run_id, dry_run: false, found, files: [{id, storage_key, thumb_storage_key, size_bytes}]} khi dọn thật.
create function app.file_cleanup_begin()
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_today date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
  v_dry boolean := app.get_setting_bool('file_cleanup_dry_run');
  v_batch integer := app.get_setting_int('file_cleanup_batch');
  v_run uuid;
  v_files jsonb;
  v_found integer;
  v_bytes bigint;
begin
  perform pg_advisory_xact_lock(hashtext('hmt-file-cleanup')); -- hai lần gọi cùng lúc thì lần sau chờ rồi thấy sổ của lần trước
  if exists (select from app.file_cleanup_run where started_at > now() - interval '10 minutes') then -- allow-number: chặn gọi dồn trong 10 phút
    return jsonb_build_object('skipped', 'VUA_CHAY');
  end if;
  select coalesce(jsonb_agg(jsonb_build_object('id', p.id, 'storage_key', p.storage_key, 'thumb_storage_key', p.thumb_storage_key,
                                              'size_bytes', p.size_bytes) order by p.created_at), '[]'::jsonb),
         count(*)::integer, coalesce(sum(p.size_bytes), 0)::bigint
    into v_files, v_found, v_bytes
    from (select f.id, f.storage_key, f.thumb_storage_key, f.size_bytes, f.created_at
            from app.stored_file f
           where (f.status = 'DANG_DUNG' and f.delete_after < v_today)
              or (f.status = 'CHO_TAI' and f.created_at < now() - interval '1 hour') -- allow-number: tệp tải dở quá 1 giờ
           order by f.created_at
           limit v_batch) p;
  insert into app.file_cleanup_run (dry_run, found_count, found_bytes, finished_at)
  values (v_dry, v_found, v_bytes, case when v_dry then now() end)
  returning id into v_run;
  return jsonb_build_object('run_id', v_run, 'dry_run', v_dry, 'found', v_found,
                            'files', case when v_dry then '[]'::jsonb else v_files end);
end;
$$;

-- Một tệp đã xử lý. Ai gọi: Function (service_role). Thành công: đánh DA_XOA + cleaned_at (chỉ khi còn DANG_DUNG hoặc CHO_TAI, nên gọi lại không đếm trùng).
-- Lỗi: ghi mã tóm tắt vào sổ, giữ nguyên tệp để đêm sau thử lại. Mã lỗi lạ đổi thành HMT_LOI (không ghi chữ tự do vào sổ).
create function app.file_cleanup_mark(p_run uuid, p_file uuid, p_ok boolean, p_error text default null)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_code text := case when p_error ~ '^HMT_[A-Z0-9_]{1,60}$' then p_error else 'HMT_LOI' end;
  v_size bigint;
begin
  if not exists (select from app.file_cleanup_run where id = p_run and finished_at is null and not dry_run) then
    perform app.raise_error('HMT_LAN_DON_KHONG_HOP_LE', 'Lần dọn này không có, đã kết thúc hoặc chỉ chạy thử.');
  end if;
  if p_ok then
    update app.stored_file set status = 'DA_XOA', cleaned_at = now()
     where id = p_file and status in ('DANG_DUNG', 'CHO_TAI')
    returning size_bytes into v_size;
    if v_size is not null then
      update app.file_cleanup_run set deleted_count = deleted_count + 1, deleted_bytes = deleted_bytes + v_size where id = p_run;
    end if;
  else
    update app.file_cleanup_run
       set error_count = error_count + 1,
           error_codes = jsonb_set(error_codes, array[v_code], to_jsonb(coalesce((error_codes ->> v_code)::integer, 0) + 1))
     where id = p_run;
  end if;
end;
$$;

-- Kết thúc lần dọn. Ai gọi: Function (service_role). Gọi lại không đổi gì.
create function app.file_cleanup_finish(p_run uuid)
returns void
language sql
security definer
set search_path = ''
as $$
  update app.file_cleanup_run set finished_at = now() where id = p_run and finished_at is null;
$$;

revoke execute on function app.file_cleanup_tick(), app.file_cleanup_begin(), app.file_cleanup_mark(uuid, uuid, boolean, text),
  app.file_cleanup_finish(uuid) from public, anon, authenticated;
grant execute on function app.file_cleanup_begin(), app.file_cleanup_mark(uuid, uuid, boolean, text), app.file_cleanup_finish(uuid) to service_role;
grant usage on schema app to service_role;

select set_config('hmt.migration', '', false);

-- Lịch: 20:00 UTC mỗi ngày (03:00 giờ Việt Nam). Hàm tự bỏ qua khi file_cleanup_url còn TAT.
select cron.schedule('hmt-file-cleanup', '0 20 * * *', 'select app.file_cleanup_tick()');
