-- Mig 1107 (Chat 13:19 25/12 cấp số, mức CAO: nạp dữ liệu).
-- Lỗi (Migrate 13:14): hai lượt nạp CS4 chạy song song tạo 4 lớp trùng mã cũ. Hàm nạp lớp đã trả TRUNG khi mã cũ có sẵn
--   (app.import_one_class, «select code ... where legacy_ref = v_legacy»), nhưng hai giao dịch cùng kiểm trước khi bên kia ghi nên cùng tạo.
-- Luật:
--   K1 Lượt nạp GHI (p_commit = true) giữ khoá theo loại + cơ sở (pg_advisory_xact_lock) cho tới hết giao dịch. Lượt thứ hai cùng loại,
--      cùng cơ sở phải chờ lượt đầu xong, rồi mới kiểm mã cũ: thấy bản ghi lượt đầu đã tạo nên trả TRUNG (lớp, học sinh, phụ huynh, ghi danh).
--   K2 Cơ sở lấy từ cột co_so của các dòng (chữ hoa, bỏ khoảng trắng); dòng không có co_so dùng khoá chung của loại. Khoá theo thứ tự
--      tăng dần để hai lượt nhiều cơ sở không khoá chéo nhau.
--   K3 Xem trước (p_commit = false) không khoá: không ghi gì còn lại.
--   Chờ khoá vẫn tính vào giới hạn thời gian câu lệnh: lượt thứ hai có thể báo hết giờ thay vì tạo trùng; gọi lại sau là TRUNG.
-- Làm gì: định nghĩa lại hai hàm cổng app.import_records, app.import_training_records (bản mig 1082, không mig nào sau sửa), chỉ thêm
--   một lời gọi app.import_lock trước khi gọi bản *_core. Đường nạp theo lô (app.import_run_batch) cũng gọi hai hàm cổng này.
-- Chỉ mục: không thêm.
select set_config('hmt.migration', 'on', false);

-- K1, K2, K3
create or replace function app.import_lock(p_kind text, p_rows jsonb, p_commit boolean)
returns void
language plpgsql
set search_path = ''
as $$
declare
  v_branch text;
begin
  if not coalesce(p_commit, false) or jsonb_typeof(p_rows) <> 'array' then
    return;
  end if;
  for v_branch in
    select distinct upper(regexp_replace(coalesce(r ->> 'co_so', ''), '\s', '', 'g')) b
      from jsonb_array_elements(p_rows) r
     order by b
  loop
    perform pg_advisory_xact_lock(hashtextextended('hmt_import:' || upper(p_kind) || ':' || v_branch, 0));
  end loop;
end;
$$;
comment on function app.import_lock(text, jsonb, boolean) is
  'Mig 1107: khoá lượt nạp ghi theo loại + cơ sở tới hết giao dịch, chặn hai lượt nạp song song tạo trùng mã cũ.';
-- Hai hàm cổng chạy quyền người gọi (security invoker) nên vai authenticated cần quyền gọi. Hàm chỉ lấy khoá tư vấn, không đọc, ghi bảng;
-- quyền nạp vẫn kiểm trong bản *_core (chỉ Quản trị).
revoke execute on function app.import_lock(text, jsonb, boolean) from public, anon;
grant execute on function app.import_lock(text, jsonb, boolean) to authenticated;

create or replace function app.import_records(p_kind text, p_rows jsonb, p_commit boolean default false, p_file_name text default null)
returns jsonb
language plpgsql
security invoker
set search_path = ''
as $$
declare
  v_old text := current_setting('hmt.import_gate', true);
  v jsonb;
begin
  perform set_config('hmt.import_gate', 'on', true);
  -- Mig 1107: lượt nạp ghi giữ khoá loại + cơ sở trước khi kiểm mã cũ.
  perform app.import_lock(p_kind, p_rows, p_commit);
  v := app.import_records_core(p_kind, p_rows, p_commit, p_file_name);
  -- Trả cờ về giá trị cũ: không để dính sang lệnh sau trong cùng giao dịch.
  perform set_config('hmt.import_gate', coalesce(v_old, ''), true);
  return v;
end;
$$;

create or replace function app.import_training_records(p_kind text, p_rows jsonb, p_commit boolean default false, p_file_name text default null)
returns jsonb
language plpgsql
security invoker
set search_path = ''
as $$
declare
  v_old text := current_setting('hmt.import_gate', true);
  v jsonb;
begin
  perform set_config('hmt.import_gate', 'on', true);
  -- Mig 1107: lượt nạp ghi giữ khoá loại + cơ sở trước khi kiểm mã cũ.
  perform app.import_lock(p_kind, p_rows, p_commit);
  v := app.import_training_records_core(p_kind, p_rows, p_commit, p_file_name);
  -- Trả cờ về giá trị cũ: không để dính sang lệnh sau trong cùng giao dịch.
  perform set_config('hmt.import_gate', coalesce(v_old, ''), true);
  return v;
end;
$$;

select set_config('hmt.migration', '', false);
