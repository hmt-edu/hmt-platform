-- Mig 1085 (Chat 10:22 24/12, anh cho phép dọn CS4 staging tới 23:59 24/12; rủi ro CAO: công cụ xoá dữ liệu staging).
-- Lỗi: xem trước dọn CS4 (run 51499087206) vướng khoá ngoại enrollment_student_id_fkey: 10 ghi danh ở cơ sở NGOÀI danh sách (CS1, CS2) trỏ tới
--   học sinh CS4 (em có mã ở hai cơ sở thật). Công cụ chỉ xoá trong phạm vi nên cả lượt bị chặn, không dọn được CS4 mà không đụng CS1, CS2.
-- Luật mới (Chat 10:22): học sinh thuộc cơ sở đang dọn mà còn ghi danh ở cơ sở NGOÀI danh sách thì GIỮ hồ sơ học sinh đó và phụ huynh của em
--   (cột student.parent_id và enrollment.parent_id của các ghi danh ngoài danh sách). Mọi dòng khác của cơ sở (ghi danh, đơn, lớp, cơ hội, ghi chú…)
--   vẫn xoá như cũ. Không đụng dòng nào của cơ sở ngoài danh sách.
-- Xem trước thêm 'kept_students', 'kept_parents' (số hồ sơ giữ lại) để Ra soát đối trước khi chạy thật. Chạy thật ghi cùng hai số vào biên bản.
-- Làm gì: định nghĩa lại app.purge_pred_set (bản mig 962, không mig nào vá sau) với hai nhánh giữ lại cho app.student, app.parent; thêm
--   app.purge_kept_counts; định nghĩa lại app.purge_branches_preview, app.purge_branches_run (bản mig 962) để trả thêm hai số. Luật cũ giữ nguyên:
--   chỉ STAGING, CS9 cấm dọn, xem trước đạt trong 30 phút, mã xác nhận, bảng chưa phân loại thì chặn, biên bản chỉ thêm.
-- SQL động bắt buộc (Quy ước SQL mục 6), như mig 853, 962. Chỉ mục: không thêm (enrollment(student_id), enrollment(parent_id),
--   enrollment(branch_id, …), student(parent_id) có sẵn; công cụ chạy tay vài lần trên staging).
-- ---------------------------------------------------------------------------
-- Học sinh giữ lại: thuộc danh sách cơ sở và còn ghi danh ở cơ sở ngoài danh sách. Phụ huynh giữ lại: phụ huynh thuộc danh sách của các em đó,
-- hoặc phụ huynh thuộc danh sách mà ghi danh ngoài danh sách trỏ tới. Trả điều kiện SQL (dùng trong purge_pred_set). Nội bộ.
-- ---------------------------------------------------------------------------
create or replace function app.purge_kept_student_sql(p_branches uuid[])
returns text
language sql
immutable
security definer
set search_path = ''
as $$
  select format('(select s.id from app.student s join app.enrollment e on e.student_id = s.id'
                ' where s.branch_id = any (%1$L::uuid[]) and not (e.branch_id = any (%1$L::uuid[])))', p_branches);
$$;
revoke all on function app.purge_kept_student_sql(uuid[]) from public, anon, authenticated, service_role;

create or replace function app.purge_kept_parent_sql(p_branches uuid[])
returns text
language sql
immutable
security definer
set search_path = ''
as $$
  select format('(select s.parent_id from app.student s where s.id in %2$s'
                ' union select e.parent_id from app.enrollment e join app.parent p on p.id = e.parent_id'
                ' where p.branch_id = any (%1$L::uuid[]) and not (e.branch_id = any (%1$L::uuid[])))',
                p_branches, app.purge_kept_student_sql(p_branches));
$$;
revoke all on function app.purge_kept_parent_sql(uuid[]) from public, anon, authenticated, service_role;

-- ---------------------------------------------------------------------------
-- app.purge_pred_set: như mig 962, thêm hai nhánh giữ lại (học sinh, phụ huynh). Bảng con của học sinh, phụ huynh (không có branch_id) đi theo
-- điều kiện của bảng cha nên cũng giữ theo. Nội bộ.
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

  -- Luật mig 1085: học sinh còn ghi danh ở cơ sở ngoài danh sách thì giữ hồ sơ.
  if p_table = 'app.student'::regclass then
    return format('(branch_id = any (%L::uuid[]) and id not in %s)', p_branches, app.purge_kept_student_sql(p_branches));
  end if;
  -- Luật mig 1085: phụ huynh của em giữ lại, hoặc phụ huynh mà ghi danh ngoài danh sách trỏ tới, thì giữ hồ sơ.
  if p_table = 'app.parent'::regclass then
    return format('(branch_id = any (%L::uuid[]) and id not in (select k.parent_id from %s k(parent_id) where k.parent_id is not null))',
                  p_branches, app.purge_kept_parent_sql(p_branches));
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

-- Số hồ sơ giữ lại của danh sách cơ sở (không xoá gì). Nội bộ.
create or replace function app.purge_kept_counts(p_branches uuid[], out kept_students bigint, out kept_parents bigint)
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  execute format('select count(distinct x) from %s k(x)', app.purge_kept_student_sql(p_branches)) into kept_students;
  execute format('select count(distinct x) from %s k(x) where x is not null', app.purge_kept_parent_sql(p_branches)) into kept_parents;
end;
$$;
revoke all on function app.purge_kept_counts(uuid[]) from public, anon, authenticated, service_role;

-- ---------------------------------------------------------------------------
-- app.purge_branches_preview: như mig 962, kết quả thêm kept_students, kept_parents. Lỗi giữ nguyên.
-- ---------------------------------------------------------------------------
create or replace function app.purge_branches_preview(p_codes text, p_by text)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_list record;
  v_kept record;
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
  -- Luật mig 1085: báo số hồ sơ giữ lại (học sinh còn ghi danh ở cơ sở ngoài danh sách, phụ huynh của các em đó).
  select * into v_kept from app.purge_kept_counts(v_list.ids);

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
                                 'kept_students', v_kept.kept_students, 'kept_parents', v_kept.kept_parents,
                                 'delete_check', v_check, 'blocker', v_blocker, 'unclassified', v_unclassified, 'confirm_code', v_code);
  insert into app.purge_log (kind, branch_id, branch_ids, confirm_code, requested_by, ok, total_rows, result)
  values ('XEM_TRUOC', case when cardinality(v_list.ids) = 1 then v_list.ids[1] end, v_list.ids, v_code, btrim(p_by),
          v_check = 'OK' and jsonb_array_length(v_unclassified) = 0, v_total, v_result);
  return v_result;
end;
$$;
revoke all on function app.purge_branches_preview(text, text) from public, anon, authenticated, service_role;

-- ---------------------------------------------------------------------------
-- app.purge_branches_run: như mig 962, biên bản thêm kept_students, kept_parents (đếm trước khi xoá). Luật, lỗi giữ nguyên.
-- ---------------------------------------------------------------------------
create or replace function app.purge_branches_run(p_codes text, p_confirm text, p_by text)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_list record;
  v_kept record;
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

  select * into v_kept from app.purge_kept_counts(v_list.ids);
  v_deleted := app.purge_delete_all_set(v_list.ids);
  select coalesce(sum((e ->> 'rows')::bigint), 0) into v_total from jsonb_array_elements(v_deleted) e;
  v_result := jsonb_build_object('branch', v_list.label, 'branches', to_jsonb(v_list.codes), 'tables', v_deleted, 'total_rows', v_total,
                                 'kept_students', v_kept.kept_students, 'kept_parents', v_kept.kept_parents, 'preview_id', v_prev.id);
  insert into app.purge_log (kind, branch_id, branch_ids, confirm_code, requested_by, ok, total_rows, result)
  values ('CHAY_THAT', case when cardinality(v_list.ids) = 1 then v_list.ids[1] end, v_list.ids, p_confirm, btrim(p_by), true, v_total, v_result);
  return v_result;
end;
$$;
revoke all on function app.purge_branches_run(text, text, text) from public, anon, authenticated, service_role;

