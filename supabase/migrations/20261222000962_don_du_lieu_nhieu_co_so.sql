-- Mig 962 (Chat giao 22/12 17:26, anh OK Q-141 17:08; rủi ro CAO): «Dọn dữ liệu cơ sở» (mig 852, 853) nhận DANH SÁCH cơ sở trong MỘT lượt.
-- Lý do: xem trước từng cơ sở CS1, CS2, CS4, CS5 trên staging (22/12) đều vướng khoá ngoại chéo cơ sở (học sinh tiềm năng, học sinh của cơ sở này trỏ
-- tới học sinh, phụ huynh của cơ sở kia), nên dọn riêng từng cơ sở thì không cơ sở nào qua. Dọn cả danh sách trong một giao dịch thì dòng trỏ chéo
-- GIỮA các cơ sở trong danh sách bị xoá cùng; dòng của cơ sở NGOÀI danh sách trỏ vào thì vẫn chặn như cũ (báo khoá, bảng, số dòng; không tự xoá).
-- Luật giữ nguyên của mig 853: chỉ STAGING; không mở cho giao diện/API (chỉ workflow «Dọn dữ liệu cơ sở (staging)»); hai bước xem trước rồi chạy thật
-- với mã xác nhận; lần xem trước đạt trong 30 phút; còn bảng có branch_id chưa phân loại thì chặn; biên bản chỉ thêm.
-- Luật mới: cơ sở nằm trong app.purge_protected_branch (CS9, cơ sở thử của Tester, Chat chốt 22/12) không bao giờ được dọn (HMT_DON_DU_LIEU_CO_SO_CAM).
-- Một cài đặt cho cả hai đường: hàm một cơ sở cũ (purge_pred, purge_counts, purge_delete_all, purge_blocker) nay gọi bản danh sách với mảng một phần tử.
-- SQL động bắt buộc (Quy ước SQL mục 6), như mig 853: tên bảng và điều kiện suy ra lúc chạy; tên bảng qua regclass, giá trị qua %L.

-- ---------------------------------------------------------------------------
-- Cơ sở cấm dọn. Cấu hình của công cụ (giữ khi dọn), không mở cho API.
-- ---------------------------------------------------------------------------
create table app.purge_protected_branch (
  branch_code text primary key,
  note text not null,
  created_at timestamptz not null default now()
);
comment on table app.purge_protected_branch is 'Cơ sở không bao giờ được công cụ dọn dữ liệu (staging) xoá, kể cả khi nằm trong danh sách. Sửa bằng migration.';
alter table app.purge_protected_branch enable row level security;
revoke all on app.purge_protected_branch from public, anon, authenticated, service_role;
insert into app.purge_protected_branch (branch_code, note) values ('CS9', 'Cơ sở thử của Tester trên staging (Chat chốt 22/12/2026)');
insert into app.purge_scope (table_name, action, phase, note)
values ('app.purge_protected_branch'::regclass, 'GIU', 1, 'Giữ (cấu hình công cụ dọn, mig 962)');

-- Biên bản: lượt nhiều cơ sở ghi mảng cơ sở; branch_id chỉ ghi khi lượt có đúng một cơ sở.
alter table app.purge_log alter column branch_id drop not null;
alter table app.purge_log add column branch_ids uuid[];
alter table app.purge_log add constraint purge_log_branch_check check (branch_id is not null or cardinality(branch_ids) > 0);
-- Chỉ mục: «lần xem trước gần nhất của đúng danh sách này» lọc theo mã xác nhận (mã chứa danh sách và ngày) rồi lấy seq lớn nhất.
create index purge_log_confirm_idx on app.purge_log (confirm_code, kind, seq desc);

-- ---------------------------------------------------------------------------
-- app.purge_pred_set(bảng, danh sách cơ sở, độ sâu): như purge_pred của mig 853, phạm vi là «branch_id thuộc danh sách». Nội bộ.
-- ---------------------------------------------------------------------------
create or replace function app.purge_pred_set(p_table regclass, p_branches uuid[], p_depth integer default 0)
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

  -- Ghi chú, thông báo: theo bản ghi mà nó trỏ tới.
  if p_table = 'app.note'::regclass or p_table = 'app.notification'::regclass then
    select coalesce(string_agg(format('(entity_type = %L and entity_id in (select id from %s where %s))',
                                      t.entity_type, t.table_name, app.purge_pred_set(t.table_name, p_branches, p_depth + 1)), ' or '), 'false')
      into v_note
      from app.note_target t
      join app.purge_scope s on s.table_name = t.table_name and s.action = 'XOA';
    if p_table = 'app.note'::regclass then
      return '(' || v_note || ')';
    end if;
    return format('(%s or note_id in (select id from app.note where %s))', v_note, v_note);
  end if;

  -- Bảng có cột branch_id: thuộc một cơ sở trong danh sách.
  if exists (select from pg_attribute where attrelid = p_table and attname = 'branch_id' and not attisdropped and attnum > 0) then
    return format('branch_id = any (%L::uuid[])', p_branches);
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
    v_parts := v_parts || format('%I in (select %I from %s where %s)', r.col, r.refcol, r.parent, app.purge_pred_set(r.parent, p_branches, p_depth + 1));
  end loop;
  if cardinality(v_parts) = 0 then
    perform app.raise_error('HMT_DON_DU_LIEU_THIEU_PHAM_VI', format('Bảng %s không có cột branch_id và không nối được về bảng nào cần xoá: chưa xác định được phạm vi.', p_table));
  end if;
  return '(' || array_to_string(v_parts, ' or ') || ')';
end;
$$;
revoke all on function app.purge_pred_set(regclass, uuid[], integer) from public, anon, authenticated, service_role;

-- Số hàng sẽ xoá từng bảng của danh sách cơ sở (không xoá gì). Nội bộ.
create or replace function app.purge_counts_set(p_branches uuid[])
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
    execute format('select count(*) from %s where %s', v_t, app.purge_pred_set(v_t, p_branches)) into v_n;
    v_out := v_out || jsonb_build_array(jsonb_build_object('table', v_t::text, 'rows', v_n));
  end loop;
  return v_out;
end;
$$;
revoke all on function app.purge_counts_set(uuid[]) from public, anon, authenticated, service_role;

-- Xoá thật mọi bảng XOA của danh sách cơ sở, trong giao dịch của người gọi (như purge_delete_all mig 853). Nội bộ.
create or replace function app.purge_delete_all_set(p_branches uuid[])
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
    execute format('with d as (delete from %s where %s returning 1) select count(*) from d', v_t, app.purge_pred_set(v_t, p_branches)) into v_n;
    v_out := v_out || jsonb_build_array(jsonb_build_object('table', v_t::text, 'rows', v_n));
  end loop;
  foreach v_t in array v_tables loop
    execute format('alter table %s enable trigger user', v_t);
  end loop;
  return v_out;
end;
$$;
revoke all on function app.purge_delete_all_set(uuid[]) from public, anon, authenticated, service_role;

-- Vướng khoá ngoại: khoá nào, bảng con nào, bao nhiêu dòng NGOÀI danh sách đang tham chiếu hàng sẽ xoá. Nội bộ.
create or replace function app.purge_blocker_set(p_constraint text, p_branches uuid[])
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
    v_child_pred := case when exists (select from app.purge_scope s where s.table_name = r.child and s.action = 'XOA')
                         then ' and not (' || app.purge_pred_set(r.child, p_branches) || ')' else '' end;
    execute format('select count(*) from %s where %I in (select %I from %s where %s)%s',
                   r.child, r.col, r.refcol, r.parent, app.purge_pred_set(r.parent, p_branches), v_child_pred) into v_rows;
    return jsonb_build_object('constraint', p_constraint, 'child_table', r.child::text, 'parent_table', r.parent::text, 'rows_outside_scope', v_rows);
  end loop;
  return jsonb_build_object('constraint', p_constraint);
end;
$$;
revoke all on function app.purge_blocker_set(text, uuid[]) from public, anon, authenticated, service_role;

-- Hàm một cơ sở của mig 853: nay gọi bản danh sách (một cài đặt, không lệch nhau). Chữ ký, kết quả giữ nguyên.
create or replace function app.purge_pred(p_table regclass, p_branch uuid, p_depth integer default 0)
returns text language sql stable security definer set search_path = ''
as $$ select app.purge_pred_set(p_table, array[p_branch], p_depth); $$;
revoke all on function app.purge_pred(regclass, uuid, integer) from public, anon, authenticated, service_role;
create or replace function app.purge_counts(p_branch uuid)
returns jsonb language sql stable security definer set search_path = ''
as $$ select app.purge_counts_set(array[p_branch]); $$;
revoke all on function app.purge_counts(uuid) from public, anon, authenticated, service_role;
create or replace function app.purge_delete_all(p_branch uuid)
returns jsonb language sql security definer set search_path = ''
as $$ select app.purge_delete_all_set(array[p_branch]); $$;
revoke all on function app.purge_delete_all(uuid) from public, anon, authenticated, service_role;
create or replace function app.purge_blocker(p_constraint text, p_branch uuid)
returns jsonb language sql stable security definer set search_path = ''
as $$ select app.purge_blocker_set(p_constraint, array[p_branch]); $$;
revoke all on function app.purge_blocker(text, uuid) from public, anon, authenticated, service_role;

-- ---------------------------------------------------------------------------
-- app.purge_branch_list(chuỗi mã cơ sở): đọc danh sách «CS1,CS2,CS4,CS5» (dấu phẩy, bỏ khoảng trắng, bỏ trùng), sắp theo mã. Nội bộ.
-- Kết quả: ids (uuid[] cùng thứ tự), codes (text[]), label («CS1-CS2-CS4-CS5», dùng trong mã xác nhận).
-- Luật: danh sách rỗng hoặc có mã không tồn tại → HMT_DON_DU_LIEU_CO_SO_SAI; có cơ sở cấm dọn (CS9) → HMT_DON_DU_LIEU_CO_SO_CAM, cả lượt bị chặn.
-- ---------------------------------------------------------------------------
create or replace function app.purge_branch_list(p_codes text, out ids uuid[], out codes text[], out label text)
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_in text[];
  v_bad text;
begin
  v_in := array(select distinct btrim(x) from unnest(string_to_array(coalesce(p_codes, ''), ',')) x where btrim(x) <> '' order by 1);
  if cardinality(v_in) = 0 then
    perform app.raise_error('HMT_DON_DU_LIEU_CO_SO_SAI', 'Cần ít nhất một mã cơ sở (cách nhau bằng dấu phẩy).');
  end if;

  -- Luật: cơ sở cấm dọn không được nằm trong danh sách.
  select string_agg(c, ', ' order by c) into v_bad from unnest(v_in) c where c in (select p.branch_code from app.purge_protected_branch p);
  if v_bad is not null then
    perform app.raise_error('HMT_DON_DU_LIEU_CO_SO_CAM', format('Cơ sở %s không bao giờ được dọn: bỏ khỏi danh sách.', v_bad));
  end if;

  -- Luật: mọi mã phải là cơ sở có thật.
  select string_agg(c, ', ' order by c) into v_bad from unnest(v_in) c where not exists (select from app.branch b where b.code = c);
  if v_bad is not null then
    perform app.raise_error('HMT_DON_DU_LIEU_CO_SO_SAI', format('Không có cơ sở với mã: %s.', v_bad));
  end if;

  select array_agg(b.id order by b.code), array_agg(b.code order by b.code) into ids, codes from app.branch b where b.code = any (v_in);
  label := array_to_string(codes, '-');
end;
$$;
revoke all on function app.purge_branch_list(text) from public, anon, authenticated, service_role;

-- ---------------------------------------------------------------------------
-- app.purge_branches_preview(danh sách mã, người yêu cầu): BƯỚC 1 cho cả danh sách, như purge_branch_preview mig 853.
-- Ai gọi: workflow staging bằng chuỗi kết nối DB. Kết quả: số dòng từng bảng, chạy thử xoá, vướng khoá ngoại, bảng chưa phân loại, mã xác nhận
-- DON-<mã nối bằng gạch>-<yyyymmdd>. Lỗi: HMT_DON_DU_LIEU_CHI_STAGING, _CO_SO_SAI, _CO_SO_CAM, HMT_THIEU_THONG_TIN.
-- ---------------------------------------------------------------------------
create or replace function app.purge_branches_preview(p_codes text, p_by text)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_list record;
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
  select * into v_list from app.purge_branch_list(p_codes);
  if coalesce(btrim(p_by), '') = '' then
    perform app.raise_error('HMT_THIEU_THONG_TIN', 'Cần ghi người yêu cầu (mã lượt chạy).');
  end if;

  v_counts := app.purge_counts_set(v_list.ids);
  select coalesce(sum((e ->> 'rows')::bigint), 0) into v_total from jsonb_array_elements(v_counts) e;

  -- Chạy thử xoá cả danh sách trong giao dịch con rồi huỷ.
  begin
    perform app.purge_delete_all_set(v_list.ids);
    raise exception using errcode = 'P0001', message = 'Chạy thử xong (huỷ giao dịch con).', hint = 'HMT_DON_DU_LIEU_CHAY_THU';
  exception when others then
    get stacked diagnostics v_hint = pg_exception_hint, v_con = constraint_name;
    if v_hint is distinct from 'HMT_DON_DU_LIEU_CHAY_THU' then
      v_check := sqlerrm;
      if v_con is not null then
        v_blocker := app.purge_blocker_set(v_con, v_list.ids);
      end if;
    end if;
  end;

  v_unclassified := app.purge_unclassified();
  v_code := app.purge_confirm_code(v_list.label);
  v_result := jsonb_build_object('branch', v_list.label, 'branches', to_jsonb(v_list.codes), 'tables', v_counts, 'total_rows', v_total,
                                 'delete_check', v_check, 'blocker', v_blocker, 'unclassified', v_unclassified, 'confirm_code', v_code);
  insert into app.purge_log (kind, branch_id, branch_ids, confirm_code, requested_by, ok, total_rows, result)
  values ('XEM_TRUOC', case when cardinality(v_list.ids) = 1 then v_list.ids[1] end, v_list.ids, v_code, btrim(p_by),
          v_check = 'OK' and jsonb_array_length(v_unclassified) = 0, v_total, v_result);
  return v_result;
end;
$$;
revoke all on function app.purge_branches_preview(text, text) from public, anon, authenticated, service_role;

-- ---------------------------------------------------------------------------
-- app.purge_branches_run(danh sách mã, mã xác nhận, người yêu cầu): BƯỚC 2, xoá thật cả danh sách trong MỘT giao dịch (lỗi thì không xoá gì).
-- Luật: đúng mã xác nhận hôm nay của đúng danh sách; có lần xem trước đạt của ĐÚNG danh sách đó trong 30 phút (lần gần nhất); không còn bảng chưa
-- phân loại. Lỗi: HMT_DON_DU_LIEU_CHI_STAGING, _CO_SO_SAI, _CO_SO_CAM, _MA_XAC_NHAN, _CHUA_XEM_TRUOC, _CHUA_PHAN_LOAI, HMT_THIEU_THONG_TIN.
-- ---------------------------------------------------------------------------
create or replace function app.purge_branches_run(p_codes text, p_confirm text, p_by text)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_list record;
  v_prev app.purge_log;
  v_deleted jsonb;
  v_total bigint;
  v_result jsonb;
begin
  perform app.assert_purge_allowed();
  select * into v_list from app.purge_branch_list(p_codes);
  if coalesce(btrim(p_by), '') = '' then
    perform app.raise_error('HMT_THIEU_THONG_TIN', 'Cần ghi người yêu cầu (mã lượt chạy).');
  end if;
  -- Luật: mã xác nhận của đúng danh sách, hôm nay.
  if p_confirm is distinct from app.purge_confirm_code(v_list.label) then
    perform app.raise_error('HMT_DON_DU_LIEU_MA_XAC_NHAN', 'Mã xác nhận không đúng.');
  end if;
  -- Luật: lần xem trước gần nhất của đúng danh sách này, trong 30 phút, phải đạt.
  select * into v_prev from app.purge_log
   where kind = 'XEM_TRUOC' and confirm_code = p_confirm and branch_ids = v_list.ids
     and created_at > now() - interval '30 minutes' -- allow-number: hạn hiệu lực của lần xem trước (như mig 853)
   order by seq desc limit 1;
  if v_prev.id is null or not v_prev.ok then
    perform app.raise_error('HMT_DON_DU_LIEU_CHUA_XEM_TRUOC', 'Chưa có lần xem trước đạt trong 30 phút gần nhất cho đúng danh sách cơ sở này.');
  end if;
  -- Luật: kiểm lại bảng chưa phân loại ngay lúc chạy.
  if jsonb_array_length(app.purge_unclassified()) > 0 then
    perform app.raise_error('HMT_DON_DU_LIEU_CHUA_PHAN_LOAI', 'Còn bảng có cột branch_id chưa phân loại trong app.purge_scope; phân loại (migration) rồi xem trước lại.');
  end if;

  v_deleted := app.purge_delete_all_set(v_list.ids);
  select coalesce(sum((e ->> 'rows')::bigint), 0) into v_total from jsonb_array_elements(v_deleted) e;
  v_result := jsonb_build_object('branch', v_list.label, 'branches', to_jsonb(v_list.codes), 'tables', v_deleted, 'total_rows', v_total,
                                 'preview_id', v_prev.id);
  insert into app.purge_log (kind, branch_id, branch_ids, confirm_code, requested_by, ok, total_rows, result)
  values ('CHAY_THAT', case when cardinality(v_list.ids) = 1 then v_list.ids[1] end, v_list.ids, p_confirm, btrim(p_by), true, v_total, v_result);
  return v_result;
end;
$$;
revoke all on function app.purge_branches_run(text, text, text) from public, anon, authenticated, service_role;

-- Ra soát 17:37 (TB): hàm một cơ sở cũ của mig 853 nay đi qua bản danh sách, nên cũng chặn cơ sở cấm dọn (CS9) dù ai gọi thẳng bằng chuỗi DB.
-- Chữ ký giữ nguyên; mã xác nhận một cơ sở vẫn là DON-<mã>-<yyyymmdd>.
create or replace function app.purge_branch_preview(p_branch_code text, p_by text)
returns jsonb language sql security definer set search_path = ''
as $$ select app.purge_branches_preview(p_branch_code, p_by); $$;
revoke all on function app.purge_branch_preview(text, text) from public, anon, authenticated, service_role;
create or replace function app.purge_branch_run(p_branch_code text, p_confirm text, p_by text)
returns jsonb language sql security definer set search_path = ''
as $$ select app.purge_branches_run(p_branch_code, p_confirm, p_by); $$;
revoke all on function app.purge_branch_run(text, text, text) from public, anon, authenticated, service_role;
