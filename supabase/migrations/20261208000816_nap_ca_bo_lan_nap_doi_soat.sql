-- Code C (08/12/2026, KHO 3.6a + 3.6b, migration 816): phần DB của «Nạp cả bộ» và đối soát tự động với tab DOI_SOAT.
-- 3.6a: app.import_run (một lần nạp cả bộ một file nhiều tab), thứ tự tab cố định, nạp từng lô qua app.import_run_batch (cắt lô theo
--       import_max_rows ở trình duyệt), tiếp tục lần nạp dở, báo cáo chung và danh sách dòng sai theo lần nạp.
-- 3.6b: app.import_reconcile so số của tab DOI_SOAT (co_so, chi_so, gia_tri, don_vi) với số hệ thống, ra Khớp/Lệch theo cơ sở.
-- Màn «Nạp cả bộ» (3.6c) chờ khung Design; luồng nạp từng loại hiện có không đổi.
select set_config('hmt.migration', 'on', false);

-- ---------------------------------------------------------------------------
-- 1. Bảng lần nạp cả bộ
-- ---------------------------------------------------------------------------
create table app.import_run (
  id uuid primary key default gen_random_uuid(),
  importer_id uuid not null references app.user_account (id),
  file_name text not null check (length(file_name) between 1 and 200), -- allow-number: độ dài tên file như import_log
  status text not null default 'DANG_CHAY' check (status in ('DANG_CHAY', 'XONG')),
  -- Số dòng mỗi tab của file: {"PHU_HUYNH": 120, ...}; tab không có thì 0.
  totals jsonb not null,
  -- Tiến độ mỗi tab: {"PHU_HUYNH": {"done": 100, "imported": 90, "duplicates": 5, "errors": 3, "deferred": 2}, ...}.
  progress jsonb not null default '{}'::jsonb,
  -- Kết quả đối soát lần gần nhất với tab DOI_SOAT (app.import_reconcile).
  reconcile jsonb,
  finished_at timestamptz,
  created_at timestamptz not null default now(),
  created_by uuid,
  updated_at timestamptz not null default now(),
  updated_by uuid
);
comment on table app.import_run is 'Một lần «Nạp cả bộ» một file nhiều tab (migration 816). Chỉ số liệu, không có họ tên, SĐT.';
-- Tìm lần nạp dở để tiếp tục (danh sách «Tiếp tục lần nạp dở»), mới nhất trước.
create index import_run_status_idx on app.import_run (status, created_at desc);
-- Khoá ngoại tới người nạp.
create index import_run_importer_idx on app.import_run (importer_id, created_at desc);
select app.apply_standard('app.import_run');
alter table app.import_run enable row level security;
revoke all on app.import_run from public, anon, authenticated;
grant select on app.import_run to authenticated;
-- Chỉ Admin xem (như app.import_log); chỉ hàm nạp (security definer) ghi.
create policy import_run_read on app.import_run for select to authenticated
  using ((select app.has_permission('ADMIN', 'XEM')));

alter table app.import_log add column run_id uuid references app.import_run (id);
comment on column app.import_log.run_id is 'Lần nạp cả bộ chứa lô này (migration 816); trống khi nạp từng loại.';
-- Khoá ngoại; gom các lô của một lần nạp cho báo cáo chung.
create index import_log_run_idx on app.import_log (run_id, created_at) where run_id is not null;

-- ---------------------------------------------------------------------------
-- 2. Thứ tự tab (luật lõi: loại sau phụ thuộc loại trước)
-- ---------------------------------------------------------------------------
-- Người dùng → Lớp (giáo viên) → Phụ huynh → Học sinh → Ghi danh (học sinh, lớp) → Số dư (học sinh) → Cơ hội → Phiếu test (cơ hội, học sinh).
-- Buổi học, Điểm danh chỉ đối chiếu, không nạp trong cả bộ (báo cáo 3.1 mục 4).
create or replace function app.import_run_order()
returns text[]
language sql
immutable
set search_path = ''
as $$
  select array['NGUOI_DUNG', 'LOP', 'PHU_HUYNH', 'HOC_SINH', 'GHI_DANH', 'SO_DU', 'CO_HOI', 'PHIEU_TEST'];
$$;

-- ---------------------------------------------------------------------------
-- 3. Mở hoặc tiếp tục lần nạp
-- ---------------------------------------------------------------------------
-- Làm gì: mở lần nạp cả bộ; cùng người nạp đã có lần DANG_CHAY cùng tên file, cùng số dòng mỗi tab thì trả lần đó (tiếp tục lần dở).
-- Ai gọi: Admin (ADMIN·TAO). Đầu vào: tên file, số dòng mỗi tab. Kết quả: {id, resumed, totals, progress}.
-- Luật: chỉ các loại trong app.import_run_order(); số dòng là số nguyên không âm; tab thiếu coi là 0.
create or replace function app.import_run_open(p_file_name text, p_totals jsonb)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_totals jsonb := '{}'::jsonb;
  v_kind text;
  v_n text;
  r app.import_run;
begin
  if not app.has_permission('ADMIN', 'TAO') then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Chỉ quản trị viên nạp dữ liệu.');
  end if;
  if nullif(btrim(coalesce(p_file_name, '')), '') is null then
    perform app.raise_error('HMT_NAP_THIEU_COT', 'Thiếu tên file.');
  end if;
  if jsonb_typeof(p_totals) is distinct from 'object' then
    perform app.raise_error('HMT_DONG_SAI', 'Số dòng mỗi tab không đúng định dạng.');
  end if;
  -- Luật: chỉ loại có trong thứ tự cố định, số dòng nguyên không âm.
  for v_kind, v_n in select key, value #>> '{}' from jsonb_each(p_totals) loop
    if not (v_kind = any (app.import_run_order())) then
      perform app.raise_error('HMT_NAP_LOAI_SAI', format('Loại dữ liệu %s không nạp trong cả bộ.', v_kind));
    end if;
    if v_n !~ '^[0-9]+$' then
      perform app.raise_error('HMT_NAP_SO_SAI', format('Số dòng của tab %s phải là số nguyên không âm.', v_kind));
    end if;
  end loop;
  select jsonb_object_agg(k, coalesce((p_totals ->> k)::integer, 0)) into v_totals from unnest(app.import_run_order()) k;
  select * into r from app.import_run
   where status = 'DANG_CHAY' and importer_id = auth.uid() and file_name = left(btrim(p_file_name), 200) and totals = v_totals -- allow-number: độ dài tên file
   order by created_at desc limit 1;
  if r.id is not null then
    return jsonb_build_object('id', r.id, 'resumed', true, 'totals', r.totals, 'progress', r.progress);
  end if;
  insert into app.import_run (importer_id, file_name, totals)
  values (auth.uid(), left(btrim(p_file_name), 200), v_totals) -- allow-number: độ dài tên file
  returning * into r;
  return jsonb_build_object('id', r.id, 'resumed', false, 'totals', r.totals, 'progress', r.progress);
end;
$$;

-- Số dòng đã xong của một tab trong lần nạp (nội bộ).
create or replace function app.import_run_done(p_run app.import_run, p_kind text)
returns integer
language sql
immutable
set search_path = ''
as $$
  select coalesce((p_run.progress -> p_kind ->> 'done')::integer, 0);
$$;

-- Kiểm lần nạp trước khi ghi một lô (nội bộ). Luật: lần nạp đang chạy; loại trong thứ tự; mọi tab đứng trước đã xong (thứ tự cố định);
-- lô bắt đầu đúng ở dòng đã xong (tiếp tục lần dở không nạp trùng, không bỏ sót); không vượt số dòng của tab. Kết quả: dòng lần nạp (khoá).
create or replace function app.import_run_check_batch(p_run_id uuid, p_kind text, p_offset integer, p_count integer)
returns app.import_run
language plpgsql
security definer
set search_path = ''
as $$
declare
  r app.import_run;
  v_prev text;
begin
  select * into r from app.import_run where id = p_run_id for update;
  if r.id is null or r.status <> 'DANG_CHAY' then
    perform app.raise_error('HMT_NAP_LAN_NAP_DONG', 'Lần nạp không có hoặc đã xong. Mở lần nạp mới.');
  end if;
  if not (p_kind = any (app.import_run_order())) then
    perform app.raise_error('HMT_NAP_LOAI_SAI', format('Loại dữ liệu %s không nạp trong cả bộ.', p_kind));
  end if;
  foreach v_prev in array (app.import_run_order())[1:array_position(app.import_run_order(), p_kind) - 1] loop
    if app.import_run_done(r, v_prev) < coalesce((r.totals ->> v_prev)::integer, 0) then
      perform app.raise_error('HMT_NAP_SAI_THU_TU', format('Nạp xong tab %s trước (thứ tự cố định).', v_prev));
    end if;
  end loop;
  if p_offset is distinct from app.import_run_done(r, p_kind) then
    perform app.raise_error('HMT_NAP_LO_SAI', format('Lô phải bắt đầu ở dòng thứ %s của tab %s (đã nạp xong %s dòng).',
                                                    app.import_run_done(r, p_kind) + 1, p_kind, app.import_run_done(r, p_kind)));
  end if;
  if p_count < 1 or p_offset + p_count > coalesce((r.totals ->> p_kind)::integer, 0) then
    perform app.raise_error('HMT_NAP_LO_SAI', format('Lô vượt số dòng của tab %s.', p_kind));
  end if;
  return r;
end;
$$;

-- Cộng kết quả một lô vào tiến độ tab (nội bộ).
create or replace function app.import_run_add(p_run_id uuid, p_kind text, p_count integer, p_result jsonb)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_old jsonb;
  v_new jsonb;
begin
  select coalesce(progress -> p_kind, '{}'::jsonb) into v_old from app.import_run where id = p_run_id;
  v_new := jsonb_build_object(
    'done', coalesce((v_old ->> 'done')::integer, 0) + p_count,
    'imported', coalesce((v_old ->> 'imported')::integer, 0) + coalesce((p_result ->> 'imported')::integer, 0),
    'duplicates', coalesce((v_old ->> 'duplicates')::integer, 0) + coalesce((p_result ->> 'duplicates')::integer, 0),
    'errors', coalesce((v_old ->> 'errors')::integer, 0) + coalesce((p_result ->> 'errors')::integer, 0),
    'deferred', coalesce((v_old ->> 'deferred')::integer, 0) + coalesce((p_result ->> 'deferred')::integer, 0));
  update app.import_run set progress = progress || jsonb_build_object(p_kind, v_new) where id = p_run_id;
  return v_new;
end;
$$;

-- ---------------------------------------------------------------------------
-- 4. Nạp một lô trong lần nạp
-- ---------------------------------------------------------------------------
-- Làm gì: nạp thật một lô (tối đa import_max_rows dòng) của một tab, ghi lô vào lần nạp, cộng tiến độ. Mỗi lô một giao dịch, dưới hạn 8 giây.
-- Ai gọi: Admin (hàm nạp bên trong kiểm quyền). Đầu vào: lần nạp, loại, vị trí dòng đầu của lô (0 là dòng đầu tab), các dòng.
-- Kết quả: kết quả của hàm nạp theo loại, thêm 'progress' (tiến độ tab sau lô). Người dùng nạp qua Edge import-users rồi gọi import_run_mark.
create or replace function app.import_run_batch(p_run_id uuid, p_kind text, p_offset integer, p_rows jsonb)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  r app.import_run;
  v_count integer := case when jsonb_typeof(p_rows) = 'array' then jsonb_array_length(p_rows) else 0 end;
  v_result jsonb;
begin
  if not app.has_permission('ADMIN', 'TAO') then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Chỉ quản trị viên nạp dữ liệu.');
  end if;
  if p_kind = 'NGUOI_DUNG' then
    perform app.raise_error('HMT_NAP_LOAI_SAI', 'Người dùng nạp qua bước tạo tài khoản riêng, không nạp theo lô ở đây.');
  end if;
  r := app.import_run_check_batch(p_run_id, p_kind, p_offset, v_count);
  -- Gắn lần nạp cho nhật ký của lô (app.import_write_log đọc trong cùng giao dịch).
  perform set_config('hmt.import_run', r.id::text, true);
  if p_kind in ('PHU_HUYNH', 'HOC_SINH', 'CO_HOI') then
    v_result := app.import_records(p_kind, p_rows, true, r.file_name);
  else
    v_result := app.import_training_records(p_kind, p_rows, true, r.file_name);
  end if;
  perform set_config('hmt.import_run', '', true);
  return v_result || jsonb_build_object('progress', app.import_run_add(r.id, p_kind, v_count, v_result));
end;
$$;

-- Ghi tiến độ tab Người dùng sau khi Edge import-users chạy xong một lô. Ai gọi: Admin. Luật như import_run_batch (thứ tự, vị trí lô).
create or replace function app.import_run_mark(p_run_id uuid, p_kind text, p_offset integer, p_count integer, p_result jsonb)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  r app.import_run;
begin
  if not app.has_permission('ADMIN', 'TAO') then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Chỉ quản trị viên nạp dữ liệu.');
  end if;
  if p_kind <> 'NGUOI_DUNG' then
    perform app.raise_error('HMT_NAP_LOAI_SAI', 'Chỉ tab Người dùng ghi tiến độ bằng hàm này; loại khác nạp qua import_run_batch.');
  end if;
  r := app.import_run_check_batch(p_run_id, p_kind, p_offset, p_count);
  return app.import_run_add(r.id, p_kind, p_count, coalesce(p_result, '{}'::jsonb));
end;
$$;

-- Đóng lần nạp. Ai gọi: Admin. Luật: mọi tab đã nạp hết số dòng. Kết quả: báo cáo chung.
create or replace function app.import_run_finish(p_run_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  r app.import_run;
  v_kind text;
begin
  if not app.has_permission('ADMIN', 'TAO') then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Chỉ quản trị viên nạp dữ liệu.');
  end if;
  select * into r from app.import_run where id = p_run_id for update;
  if r.id is null or r.status <> 'DANG_CHAY' then
    perform app.raise_error('HMT_NAP_LAN_NAP_DONG', 'Lần nạp không có hoặc đã xong.');
  end if;
  foreach v_kind in array app.import_run_order() loop
    if app.import_run_done(r, v_kind) < coalesce((r.totals ->> v_kind)::integer, 0) then
      perform app.raise_error('HMT_NAP_CHUA_XONG', format('Tab %s chưa nạp hết. Tiếp tục lần nạp trước khi đóng.', v_kind));
    end if;
  end loop;
  update app.import_run set status = 'XONG', finished_at = now() where id = p_run_id;
  return app.import_run_report(p_run_id);
end;
$$;

-- ---------------------------------------------------------------------------
-- 5. Báo cáo chung, danh sách dòng sai, lần nạp dở
-- ---------------------------------------------------------------------------
-- Báo cáo chung của một lần nạp: mỗi tab số dòng, đã xong, Hợp lệ, Trùng, Lỗi, Hoãn; đối soát gần nhất. Ai gọi: Admin (ADMIN·XEM).
create or replace function app.import_run_report(p_run_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  r app.import_run;
begin
  if not app.has_permission('ADMIN', 'XEM') then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Chỉ quản trị viên xem lần nạp.');
  end if;
  select * into r from app.import_run where id = p_run_id;
  if r.id is null then
    perform app.raise_error('HMT_KHONG_TIM_THAY', 'Không tìm thấy lần nạp.');
  end if;
  return jsonb_build_object('id', r.id, 'file_name', r.file_name, 'status', r.status, 'created_at', r.created_at, 'finished_at', r.finished_at,
    'reconcile', r.reconcile,
    'tabs', (select jsonb_agg(jsonb_build_object('kind', k, 'total', coalesce((r.totals ->> k)::integer, 0))
                              || coalesce(r.progress -> k, '{"done":0,"imported":0,"duplicates":0,"errors":0,"deferred":0}'::jsonb) order by o)
               from unnest(app.import_run_order()) with ordinality u (k, o)));
end;
$$;

-- Dòng Lỗi, Hoãn của một lần nạp (để tải danh sách sai). Phân trang ở máy chủ: mặc định, tối đa theo tham số danh sách.
-- Ai gọi: Admin (ADMIN·XEM). Kết quả: {total, rows: [{kind, row, ref, status, error_code, column, message}]}.
create or replace function app.import_run_problems(p_run_id uuid, p_limit integer default null, p_offset integer default 0)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_limit integer := least(greatest(coalesce(p_limit, app.get_setting_int('list_page_size_default')), 1), app.get_setting_int('list_page_size_max'));
begin
  if not app.has_permission('ADMIN', 'XEM') then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Chỉ quản trị viên xem lần nạp.');
  end if;
  return jsonb_build_object(
    'total', (select count(*) from app.import_row_result x join app.import_log l on l.id = x.import_log_id where l.run_id = p_run_id),
    'rows', coalesce((select jsonb_agg(jsonb_build_object('kind', y.kind, 'row', y.row_no, 'ref', y.legacy_ref, 'status', y.status,
                                                          'error_code', y.error_code, 'column', y.column_name, 'message', y.message)
                                       order by y.o, y.row_no)
                        from (select x.*, array_position(app.import_run_order(), x.kind) o
                                from app.import_row_result x join app.import_log l on l.id = x.import_log_id
                               where l.run_id = p_run_id
                               order by array_position(app.import_run_order(), x.kind), x.row_no
                               limit v_limit offset greatest(coalesce(p_offset, 0), 0)) y), '[]'::jsonb));
end;
$$;

-- Các lần nạp dở (Đang chạy), mới nhất trước, tối đa theo tham số danh sách. Ai gọi: Admin (ADMIN·XEM). Cho nút «Tiếp tục lần nạp dở».
create or replace function app.import_runs_open()
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  if not app.has_permission('ADMIN', 'XEM') then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Chỉ quản trị viên xem lần nạp.');
  end if;
  return coalesce((select jsonb_agg(jsonb_build_object('id', x.id, 'file_name', x.file_name, 'created_at', x.created_at,
                                                       'totals', x.totals, 'progress', x.progress) order by x.created_at desc)
                     from (select * from app.import_run where status = 'DANG_CHAY' order by created_at desc
                            limit app.get_setting_int('list_page_size_default')) x), '[]'::jsonb);
end;
$$;

-- ---------------------------------------------------------------------------
-- 6. Nhật ký lô ghi lần nạp (thay bản 811: thêm run_id từ hmt.import_run)
-- ---------------------------------------------------------------------------
create or replace function app.import_write_log(p_kind text, p_file_name text, p_final jsonb)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_log uuid;
begin
  insert into app.import_log (kind, importer_id, file_name, rows_total, imported_count, duplicate_count, error_count, deferred_count, run_id)
  values (p_kind, auth.uid(), left(nullif(btrim(coalesce(p_file_name, '')), ''), 200), -- allow-number: độ dài tối đa tên file ghi nhật ký
          (p_final ->> 'total')::integer, (p_final ->> 'imported')::integer, (p_final ->> 'duplicates')::integer,
          (p_final ->> 'errors')::integer, (p_final ->> 'deferred')::integer,
          -- Mig 816: lô của lần nạp cả bộ (import_run_batch đặt trong cùng giao dịch); nạp từng loại thì trống.
          nullif(current_setting('hmt.import_run', true), '')::uuid)
  returning id into v_log;
  insert into app.import_row_result (import_log_id, kind, row_no, legacy_ref, status, error_code, column_name, message)
  select v_log, p_kind, (r ->> 'row')::integer, r ->> 'ref', r ->> 'status', r ->> 'error_code', r ->> 'column', r ->> 'message'
    from jsonb_array_elements(p_final -> 'rows') r
   where r ->> 'status' in ('LOI', 'HOAN');
  return p_final;
end;
$$;

-- ---------------------------------------------------------------------------
-- 7. Đối soát với tab DOI_SOAT (3.6b)
-- ---------------------------------------------------------------------------
-- Số hệ thống của một chỉ số ở một cơ sở (nội bộ). Dùng báo cáo đối soát sau nạp (mig 153, 218) và đếm phiếu test có mã cũ.
-- Kết quả: {value, unit}; chỉ số không có thì null.
create or replace function app.import_reconcile_value(p_report jsonb, p_branch_id uuid, p_metric text)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select case
    when p_metric = 'so_phu_huynh' then jsonb_build_object('value', p_report -> 'parents', 'unit', 'ban_ghi')
    when p_metric = 'so_hoc_sinh' then jsonb_build_object('value', p_report -> 'students', 'unit', 'ban_ghi')
    when p_metric = 'so_lop' then jsonb_build_object('value', p_report -> 'classes', 'unit', 'ban_ghi')
    when p_metric = 'so_ghi_danh_dang_hoc' then jsonb_build_object('value', p_report -> 'enrollments_active', 'unit', 'ban_ghi')
    when p_metric = 'tong_gio_con_lai' then jsonb_build_object('value', p_report -> 'hours_left', 'unit', 'gio')
    when p_metric = 'tong_cong_no_dong' then jsonb_build_object('value', p_report -> 'debt_total_vnd', 'unit', 'dong')
    when p_metric = 'tong_thu_thua_dong' then jsonb_build_object('value', p_report -> 'credit_total_vnd', 'unit', 'dong')
    when p_metric = 'so_co_hoi' then jsonb_build_object('value', p_report -> 'opportunities_total', 'unit', 'ban_ghi')
    when p_metric ~ '^so_co_hoi_L[1-8]$' then
      jsonb_build_object('value', coalesce(p_report -> 'opportunities_by_stage' -> substr(p_metric, length('so_co_hoi_') + 1), '0'::jsonb), 'unit', 'ban_ghi')
    when p_metric = 'so_phieu_test' then
      jsonb_build_object('value', (select count(*) from app.student_test t where t.legacy_ref is not null and t.branch_id = p_branch_id), 'unit', 'ban_ghi')
  end;
$$;

-- Làm gì: so từng dòng của tab DOI_SOAT (co_so, chi_so, gia_tri, don_vi) với số hệ thống; có lần nạp thì lưu kết quả vào lần nạp.
-- Ai gọi: Admin (ADMIN·TAO, như báo cáo đối soát sau nạp). Kết quả: {matched, mismatched, invalid, rows: [{co_so, chi_so, don_vi, file, system,
-- diff, result: KHOP | LECH | SAI}]}.
-- Luật: cơ sở là mã cơ sở có thật; chỉ số trong danh sách docs/nghiep-vu/nap-du-lieu.md; đơn vị đúng của chỉ số (ban_ghi, gio, dong);
-- giờ khớp khi lệch không quá 0,01 giờ (làm tròn), số đếm và tiền phải bằng nhau.
create or replace function app.import_reconcile(p_rows jsonb, p_run_id uuid default null)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  x jsonb;
  v_branch uuid;
  v_sys jsonb;
  v_file numeric;
  v_res text;
  v_out jsonb := '[]'::jsonb;
  v_reports jsonb := '{}'::jsonb;
  v_code text;
  v_result jsonb;
begin
  if not app.has_permission('ADMIN', 'TAO') then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Chỉ quản trị viên đối soát dữ liệu nạp.');
  end if;
  if jsonb_typeof(p_rows) is distinct from 'array' then
    perform app.raise_error('HMT_DONG_SAI', 'Tab DOI_SOAT không đúng định dạng.');
  end if;
  for x in select value from jsonb_array_elements(p_rows) loop
    v_code := upper(btrim(coalesce(x ->> 'co_so', '')));
    select id into v_branch from app.branch where code = v_code;
    v_sys := null;
    if v_branch is not null then
      if not v_reports ? v_code then
        v_reports := v_reports || jsonb_build_object(v_code, app.import_reconciliation_report(v_code));
      end if;
      v_sys := app.import_reconcile_value(v_reports -> v_code, v_branch, btrim(coalesce(x ->> 'chi_so', '')));
    end if;
    v_file := case when replace(btrim(coalesce(x ->> 'gia_tri', '')), ',', '.') ~ '^-?[0-9]+(\.[0-9]+)?$'
                   then replace(btrim(x ->> 'gia_tri'), ',', '.')::numeric end;
    v_res := case
      when v_sys is null or v_file is null or btrim(coalesce(x ->> 'don_vi', '')) <> v_sys ->> 'unit' then 'SAI'
      when v_sys ->> 'unit' = 'gio' and abs(v_file - (v_sys ->> 'value')::numeric) <= 0.01 then 'KHOP' -- allow-number: sai số làm tròn của giờ học
      when v_file = (v_sys ->> 'value')::numeric then 'KHOP'
      else 'LECH' end;
    v_out := v_out || jsonb_build_object('co_so', v_code, 'chi_so', x ->> 'chi_so', 'don_vi', x ->> 'don_vi', 'file', v_file,
      'system', (v_sys ->> 'value')::numeric, 'diff', case when v_res <> 'SAI' then (v_sys ->> 'value')::numeric - v_file end, 'result', v_res);
  end loop;
  v_result := jsonb_build_object(
    'matched', (select count(*) from jsonb_array_elements(v_out) r where r ->> 'result' = 'KHOP'),
    'mismatched', (select count(*) from jsonb_array_elements(v_out) r where r ->> 'result' = 'LECH'),
    'invalid', (select count(*) from jsonb_array_elements(v_out) r where r ->> 'result' = 'SAI'),
    'checked_at', now(), 'rows', v_out);
  if p_run_id is not null then
    update app.import_run set reconcile = v_result where id = p_run_id;
  end if;
  return v_result;
end;
$$;

revoke execute on function app.import_run_done(app.import_run, text), app.import_run_check_batch(uuid, text, integer, integer),
  app.import_run_add(uuid, text, integer, jsonb), app.import_reconcile_value(jsonb, uuid, text) from public, anon, authenticated;
revoke execute on function app.import_run_open(text, jsonb), app.import_run_batch(uuid, text, integer, jsonb),
  app.import_run_mark(uuid, text, integer, integer, jsonb), app.import_run_finish(uuid), app.import_run_report(uuid),
  app.import_run_problems(uuid, integer, integer), app.import_runs_open(), app.import_reconcile(jsonb, uuid), app.import_run_order()
  from public, anon;
grant execute on function app.import_run_open(text, jsonb), app.import_run_batch(uuid, text, integer, jsonb),
  app.import_run_mark(uuid, text, integer, integer, jsonb), app.import_run_finish(uuid), app.import_run_report(uuid),
  app.import_run_problems(uuid, integer, integer), app.import_runs_open(), app.import_reconcile(jsonb, uuid), app.import_run_order()
  to authenticated;

select set_config('hmt.migration', '', false);
