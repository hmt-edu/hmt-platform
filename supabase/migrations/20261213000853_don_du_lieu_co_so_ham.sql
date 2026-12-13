-- Mig 853 (Chat duyệt thiết kế 14/12 00:15; rủi ro CAO): hàm «Dọn dữ liệu một cơ sở» (staging). Bảng và phân loại ở mig 852.
-- Luật chung: (1) CHỈ chạy khi app.deployment_env có dòng STAGING (không có dòng = bản chính = chặn, HMT_DON_DU_LIEU_CHI_STAGING);
-- (2) KHÔNG cấp quyền cho giao diện hay API: chỉ chạy qua workflow GitHub «Dọn dữ liệu cơ sở (staging)» bằng chuỗi kết nối DB staging;
-- (3) hai bước: xem trước (đếm từng bảng và chạy thử xoá trong giao dịch con rồi huỷ, để bắt lỗi khoá ngoại) rồi chạy thật với mã xác nhận;
-- (4) biên bản ghi vào app.purge_log (kèm nhật ký thao tác của khung chuẩn); audit_log không bị xoá.
-- SQL động bắt buộc (Quy ước SQL mục 6): tên bảng và điều kiện phạm vi suy ra lúc chạy từ app.purge_scope và khoá ngoại; tên bảng luôn đi qua regclass, giá trị qua %L.

-- ---------------------------------------------------------------------------
-- app.assert_purge_allowed(): chặn khi không phải staging. Nội bộ.
-- ---------------------------------------------------------------------------
create or replace function app.assert_purge_allowed()
returns void
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  if not coalesce((select e.env_code = 'STAGING' from app.deployment_env e), false) then
    perform app.raise_error('HMT_DON_DU_LIEU_CHI_STAGING', 'Công cụ dọn dữ liệu chỉ chạy trên môi trường thử nghiệm (staging).');
  end if;
end;
$$;
revoke all on function app.assert_purge_allowed() from public, anon, authenticated, service_role;

-- ---------------------------------------------------------------------------
-- app.purge_pred(bảng, cơ sở, độ sâu): điều kiện chọn hàng của bảng XOA thuộc cơ sở. Nội bộ.
-- Luật: bảng có cột branch_id thì «branch_id = cơ sở»; bảng không có thì theo khoá ngoại một cột về bảng XOA khác (hoặc nhiều, nối OR);
-- ghi chú và thông báo trỏ lỏng (entity_type, entity_id) qua app.note_target; không suy ra được thì báo lỗi, không đoán.
-- ---------------------------------------------------------------------------
create or replace function app.purge_pred(p_table regclass, p_branch uuid, p_depth integer default 0)
returns text
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  r record;
  v_parts text[] := '{}';
  v_note text;
begin
  if p_depth > 8 then -- allow-number: giới hạn độ sâu đệ quy khoá ngoại
    perform app.raise_error('HMT_DON_DU_LIEU_PHAM_VI_SAU', format('Không xác định được phạm vi của bảng %s (khoá ngoại quá sâu).', p_table));
  end if;

  -- Ghi chú: theo bản ghi mà nó trỏ tới (loại bản ghi nào có bảng XOA thì lấy hàng của cơ sở).
  if p_table = 'app.note'::regclass or p_table = 'app.notification'::regclass then
    select coalesce(string_agg(format('(entity_type = %L and entity_id in (select id from %s where %s))',
                                      t.entity_type, t.table_name, app.purge_pred(t.table_name, p_branch, p_depth + 1)), ' or '), 'false')
      into v_note
      from app.note_target t
      join app.purge_scope s on s.table_name = t.table_name and s.action = 'XOA';
    if p_table = 'app.note'::regclass then
      return '(' || v_note || ')';
    end if;
    -- Thông báo: trỏ trực tiếp bản ghi, hoặc gắn vào ghi chú sẽ bị xoá.
    return format('(%s or note_id in (select id from app.note where %s))', v_note, v_note);
  end if;

  -- Bảng có cột branch_id.
  if exists (select from pg_attribute where attrelid = p_table and attname = 'branch_id' and not attisdropped and attnum > 0) then
    return format('branch_id = %L', p_branch);
  end if;

  -- Bảng con: theo khoá ngoại một cột về bảng XOA khác.
  for r in
    select a.attname as col, c.confrelid::regclass as parent, pa.attname as refcol
      from pg_constraint c
      join pg_attribute a on a.attrelid = c.conrelid and a.attnum = c.conkey[1]
      join pg_attribute pa on pa.attrelid = c.confrelid and pa.attnum = c.confkey[1]
     where c.contype = 'f' and c.conrelid = p_table and array_length(c.conkey, 1) = 1 and c.confrelid <> p_table
       and exists (select from app.purge_scope s where s.table_name = c.confrelid and s.action = 'XOA')
     order by c.conname
  loop
    v_parts := v_parts || format('%I in (select %I from %s where %s)', r.col, r.refcol, r.parent, app.purge_pred(r.parent, p_branch, p_depth + 1));
  end loop;
  if cardinality(v_parts) = 0 then
    perform app.raise_error('HMT_DON_DU_LIEU_THIEU_PHAM_VI', format('Bảng %s không có cột branch_id và không nối được về bảng nào cần xoá: chưa xác định được phạm vi.', p_table));
  end if;
  return '(' || array_to_string(v_parts, ' or ') || ')';
end;
$$;
revoke all on function app.purge_pred(regclass, uuid, integer) from public, anon, authenticated, service_role;

-- ---------------------------------------------------------------------------
-- app.purge_order(): thứ tự xoá: pha 0 trước, trong mỗi pha bảng con trước bảng cha (theo khoá ngoại giữa các bảng XOA). Nội bộ.
-- Vòng khoá ngoại (không có ở schema hiện tại): báo lỗi, không đoán.
-- ---------------------------------------------------------------------------
create or replace function app.purge_order()
returns regclass[]
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_done regclass[] := '{}';
  v_left regclass[];
  v_ready regclass[];
  v_phase smallint;
begin
  foreach v_phase in array array[0, 1]::smallint[] loop
    v_left := array(select s.table_name from app.purge_scope s where s.action = 'XOA' and s.phase = v_phase order by s.table_name::text);
    while cardinality(v_left) > 0 loop
      v_ready := array(
        select t from unnest(v_left) t
         where not exists (select from pg_constraint c
                            where c.contype = 'f' and c.confrelid = t and c.conrelid <> t and c.conrelid = any (v_left)));
      if cardinality(v_ready) = 0 then
        perform app.raise_error('HMT_DON_DU_LIEU_VONG_KHOA_NGOAI', 'Các bảng cần xoá nối vòng bằng khoá ngoại, không xếp được thứ tự xoá.');
      end if;
      v_done := v_done || v_ready;
      v_left := array(select t from unnest(v_left) t where t <> all (v_ready));
    end loop;
  end loop;
  return v_done;
end;
$$;
revoke all on function app.purge_order() from public, anon, authenticated, service_role;

-- ---------------------------------------------------------------------------
-- app.purge_counts(cơ sở): số hàng sẽ xoá của từng bảng (không xoá gì). Nội bộ.
-- ---------------------------------------------------------------------------
create or replace function app.purge_counts(p_branch uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_t regclass;
  v_n bigint;
  v_out jsonb := '[]'::jsonb;
begin
  foreach v_t in array app.purge_order() loop
    execute format('select count(*) from %s where %s', v_t, app.purge_pred(v_t, p_branch)) into v_n;
    v_out := v_out || jsonb_build_array(jsonb_build_object('table', v_t::text, 'rows', v_n));
  end loop;
  return v_out;
end;
$$;
revoke all on function app.purge_counts(uuid) from public, anon, authenticated, service_role;

-- ---------------------------------------------------------------------------
-- app.purge_delete_all(cơ sở): xoá thật mọi bảng XOA của cơ sở, trong giao dịch của người gọi. Nội bộ.
-- Tắt trigger người dùng của từng bảng trong giao dịch này (chặn xoá, nhật ký chỉ thêm của bảng nghiệp vụ; khoá ngoại vẫn kiểm), xoá, bật lại.
-- Trả về mảng {table, rows} đúng thứ tự xoá.
-- ---------------------------------------------------------------------------
create or replace function app.purge_delete_all(p_branch uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_tables regclass[] := app.purge_order();
  v_t regclass;
  v_n bigint;
  v_out jsonb := '[]'::jsonb;
begin
  foreach v_t in array v_tables loop
    execute format('alter table %s disable trigger user', v_t);
  end loop;
  foreach v_t in array v_tables loop
    execute format('with d as (delete from %s where %s returning 1) select count(*) from d', v_t, app.purge_pred(v_t, p_branch)) into v_n;
    v_out := v_out || jsonb_build_array(jsonb_build_object('table', v_t::text, 'rows', v_n));
  end loop;
  foreach v_t in array v_tables loop
    execute format('alter table %s enable trigger user', v_t);
  end loop;
  return v_out;
end;
$$;
revoke all on function app.purge_delete_all(uuid) from public, anon, authenticated, service_role;

-- Mã xác nhận của một cơ sở theo ngày (giờ Việt Nam): DON-<mã cơ sở>-<yyyymmdd>. Nội bộ.
create or replace function app.purge_confirm_code(p_branch_code text)
returns text
language sql
stable
set search_path = ''
as $$
  select 'DON-' || p_branch_code || '-' || to_char((now() at time zone 'Asia/Ho_Chi_Minh')::date, 'YYYYMMDD');
$$;
revoke all on function app.purge_confirm_code(text) from public, anon, authenticated, service_role;

-- Bảng có cột branch_id mà chưa được phân loại trong app.purge_scope (bảng mới sau mig 852). Nội bộ; dùng ở xem trước và kiểm lại khi chạy thật.
create or replace function app.purge_unclassified()
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce(jsonb_agg(c.oid::regclass::text order by c.relname), '[]'::jsonb)
    from pg_class c
   where c.relnamespace = 'app'::regnamespace and c.relkind in ('r', 'p')
     and exists (select from pg_attribute a where a.attrelid = c.oid and a.attname = 'branch_id' and not a.attisdropped)
     and not exists (select from app.purge_scope s where s.table_name = c.oid::regclass);
$$;
revoke all on function app.purge_unclassified() from public, anon, authenticated, service_role;

-- Khi chạy thử vướng khoá ngoại: nói rõ khoá nào, bảng con nào, bao nhiêu dòng NGOÀI phạm vi đang tham chiếu hàng sẽ xoá (không in giá trị khoá). Nội bộ.
create or replace function app.purge_blocker(p_constraint text, p_branch uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  r record;
  v_rows bigint;
  v_child_pred text;
begin
  for r in
    select c.conrelid::regclass as child, c.confrelid::regclass as parent, a.attname as col, pa.attname as refcol
      from pg_constraint c
      join pg_attribute a on a.attrelid = c.conrelid and a.attnum = c.conkey[1]
      join pg_attribute pa on pa.attrelid = c.confrelid and pa.attnum = c.confkey[1]
     where c.conname = p_constraint and c.contype = 'f' and array_length(c.conkey, 1) = 1
       and exists (select from app.purge_scope s where s.table_name = c.confrelid and s.action = 'XOA')
     order by c.conrelid::regclass::text limit 1
  loop
    -- Hàng con tham chiếu cha sẽ xoá; nếu bảng con cũng XOA thì trừ hàng con sẽ bị xoá cùng.
    v_child_pred := case when exists (select from app.purge_scope s where s.table_name = r.child and s.action = 'XOA')
                         then ' and not (' || app.purge_pred(r.child, p_branch) || ')' else '' end;
    execute format('select count(*) from %s where %I in (select %I from %s where %s)%s',
                   r.child, r.col, r.refcol, r.parent, app.purge_pred(r.parent, p_branch), v_child_pred) into v_rows;
    return jsonb_build_object('constraint', p_constraint, 'child_table', r.child::text, 'parent_table', r.parent::text, 'rows_outside_scope', v_rows);
  end loop;
  return jsonb_build_object('constraint', p_constraint);
end;
$$;
revoke all on function app.purge_blocker(text, uuid) from public, anon, authenticated, service_role;

-- ---------------------------------------------------------------------------
-- app.purge_branch_preview(mã cơ sở, người yêu cầu): BƯỚC 1. Đếm hàng sẽ xoá từng bảng, chạy thử xoá trong giao dịch con rồi huỷ (bắt lỗi khoá ngoại,
-- ví dụ cha của cơ sở này còn được cơ sở khác tham chiếu), liệt kê bảng có branch_id chưa phân loại. Ghi biên bản XEM_TRUOC.
-- Ai gọi: workflow staging bằng chuỗi kết nối DB (không mở cho API). Lỗi: HMT_DON_DU_LIEU_CHI_STAGING, HMT_DON_DU_LIEU_CO_SO_SAI.
-- ---------------------------------------------------------------------------
create or replace function app.purge_branch_preview(p_branch_code text, p_by text)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_branch app.branch;
  v_counts jsonb;
  v_total bigint;
  v_check text := 'OK';
  v_hint text;
  v_con text;
  v_blocker jsonb;
  v_unclassified jsonb;
  v_code text;
  v_result jsonb;
begin
  perform app.assert_purge_allowed();
  select * into v_branch from app.branch where code = p_branch_code;
  if v_branch.id is null then
    perform app.raise_error('HMT_DON_DU_LIEU_CO_SO_SAI', 'Không có cơ sở với mã này.');
  end if;
  if coalesce(btrim(p_by), '') = '' then
    perform app.raise_error('HMT_THIEU_THONG_TIN', 'Cần ghi người yêu cầu (mã lượt chạy).');
  end if;

  v_counts := app.purge_counts(v_branch.id);
  select coalesce(sum((e ->> 'rows')::bigint), 0) into v_total from jsonb_array_elements(v_counts) e;

  -- Chạy thử xoá thật trong giao dịch con rồi huỷ: kiểm khoá ngoại mà không để lại thay đổi.
  begin
    perform app.purge_delete_all(v_branch.id);
    raise exception using errcode = 'P0001', message = 'Chạy thử xong (huỷ giao dịch con).', hint = 'HMT_DON_DU_LIEU_CHAY_THU';
  exception when others then
    get stacked diagnostics v_hint = pg_exception_hint, v_con = constraint_name;
    if v_hint is distinct from 'HMT_DON_DU_LIEU_CHAY_THU' then
      v_check := sqlerrm;
      -- Vướng khoá ngoại: nêu khoá, bảng con, số dòng ngoài phạm vi (Agent Migrate dựa vào đây để xử lý).
      if v_con is not null then
        v_blocker := app.purge_blocker(v_con, v_branch.id);
      end if;
    end if;
  end;

  -- Bảng có cột branch_id mà chưa được phân loại (bảng mới sau mig 852): báo; còn bảng như vậy thì lần xem trước KHÔNG đạt, không cho chạy thật.
  v_unclassified := app.purge_unclassified();

  v_code := app.purge_confirm_code(v_branch.code);
  v_result := jsonb_build_object('branch', v_branch.code, 'tables', v_counts, 'total_rows', v_total, 'delete_check', v_check, 'blocker', v_blocker,
                                 'unclassified', v_unclassified, 'confirm_code', v_code);
  insert into app.purge_log (kind, branch_id, confirm_code, requested_by, ok, total_rows, result)
  values ('XEM_TRUOC', v_branch.id, v_code, btrim(p_by), v_check = 'OK' and jsonb_array_length(v_unclassified) = 0, v_total, v_result);
  return v_result;
end;
$$;
revoke all on function app.purge_branch_preview(text, text) from public, anon, authenticated, service_role;

-- ---------------------------------------------------------------------------
-- app.purge_branch_run(mã cơ sở, mã xác nhận, người yêu cầu): BƯỚC 2. Xoá thật dữ liệu nghiệp vụ của cơ sở, một giao dịch (lỗi thì không xoá gì).
-- Luật: đúng mã xác nhận hôm nay; có biên bản XEM_TRUOC của cơ sở trong 30 phút gần nhất và lần đó chạy thử xoá đạt. Ghi biên bản CHAY_THAT.
-- Lỗi: HMT_DON_DU_LIEU_CHI_STAGING, _CO_SO_SAI, _MA_XAC_NHAN, _CHUA_XEM_TRUOC, _CHUA_PHAN_LOAI.
-- ---------------------------------------------------------------------------
create or replace function app.purge_branch_run(p_branch_code text, p_confirm text, p_by text)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_branch app.branch;
  v_prev app.purge_log;
  v_deleted jsonb;
  v_total bigint;
  v_result jsonb;
begin
  perform app.assert_purge_allowed();
  select * into v_branch from app.branch where code = p_branch_code;
  if v_branch.id is null then
    perform app.raise_error('HMT_DON_DU_LIEU_CO_SO_SAI', 'Không có cơ sở với mã này.');
  end if;
  if coalesce(btrim(p_by), '') = '' then
    perform app.raise_error('HMT_THIEU_THONG_TIN', 'Cần ghi người yêu cầu (mã lượt chạy).');
  end if;
  -- Luật: mã xác nhận.
  if p_confirm is distinct from app.purge_confirm_code(v_branch.code) then
    perform app.raise_error('HMT_DON_DU_LIEU_MA_XAC_NHAN', 'Mã xác nhận không đúng.');
  end if;
  -- Luật: phải xem trước trong 30 phút gần nhất và chạy thử đạt.
  select * into v_prev from app.purge_log
   where branch_id = v_branch.id and kind = 'XEM_TRUOC' and created_at > now() - interval '30 minutes' -- allow-number: hạn hiệu lực của lần xem trước
   order by created_at desc limit 1;
  if v_prev.id is null or not v_prev.ok then
    perform app.raise_error('HMT_DON_DU_LIEU_CHUA_XEM_TRUOC', 'Chưa có lần xem trước đạt trong 30 phút gần nhất cho cơ sở này.');
  end if;

  -- Luật: kiểm lại ngay lúc chạy (bảng có thể được thêm giữa hai bước): còn bảng có branch_id chưa phân loại thì chặn.
  if jsonb_array_length(app.purge_unclassified()) > 0 then
    perform app.raise_error('HMT_DON_DU_LIEU_CHUA_PHAN_LOAI', 'Còn bảng có cột branch_id chưa phân loại trong app.purge_scope; phân loại (migration) rồi xem trước lại.');
  end if;

  v_deleted := app.purge_delete_all(v_branch.id);
  select coalesce(sum((e ->> 'rows')::bigint), 0) into v_total from jsonb_array_elements(v_deleted) e;
  v_result := jsonb_build_object('branch', v_branch.code, 'tables', v_deleted, 'total_rows', v_total, 'preview_id', v_prev.id);
  insert into app.purge_log (kind, branch_id, confirm_code, requested_by, ok, total_rows, result)
  values ('CHAY_THAT', v_branch.id, p_confirm, btrim(p_by), true, v_total, v_result);
  return v_result;
end;
$$;
revoke all on function app.purge_branch_run(text, text, text) from public, anon, authenticated, service_role;
