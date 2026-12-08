-- Code C (08/12/2026, KHO 3.2, migration 811): «Đánh dấu lỗi rồi nạp tiếp» thay luật chặn cả loại R-V2-30 (anh chốt 08/12 16:43, QUYET-DINH-ANH).
-- Luật mới (R-V2-30 sửa): mọi loại nạp (kể cả Ghi danh, Số dư) nạp các dòng hợp lệ, bỏ qua dòng lỗi và đánh dấu lý do; không còn chặn cả loại.
--   Dòng PHỤ THUỘC (cần học sinh, lớp, phụ huynh hoặc cơ hội chưa có) không tính là lỗi của chính nó: trạng thái «Hoãn» (HOAN) kèm lý do trỏ về
--   dòng gốc bị lỗi nếu tra được (bảng app.import_row_result), không thì nhắc tab cần nạp trước. Nạp lại chỉ nạp phần còn thiếu (dòng đã nạp ra Trùng,
--   không ghi đè: đã có từ trước, không đổi).
-- Thay đổi:
--   1. Bảng app.import_row_result: mỗi dòng Lỗi hoặc Hoãn của một lần nạp thật (mã cũ, số dòng, mã lỗi, câu lỗi). KHÔNG lưu họ tên, SĐT: mã cũ chỉ ghi
--      cho loại có mã cũ dạng mã (Phụ huynh, Học sinh, Lớp, Ghi danh, Số dư); Cơ hội, Phiếu test dùng SĐT làm khoá nên không ghi mã cũ.
--   2. Cột app.import_log.deferred_count (số dòng Hoãn).
--   3. Hàm app.import_row_ref, app.import_defer_reason, app.import_classify_error (dùng chung cho hai hàm nạp).
--   4. Viết lại app.import_records và app.import_training_records (bản 584): bỏ chặn cả loại, thêm Hoãn, ghi app.import_row_result khi nạp thật.
select set_config('hmt.migration', 'on', false);

-- ---------------------------------------------------------------------------
-- 1. Kết quả từng dòng Lỗi/Hoãn của lần nạp thật
-- ---------------------------------------------------------------------------
alter table app.import_log add column deferred_count integer not null default 0 check (deferred_count >= 0);
comment on column app.import_log.deferred_count is 'Số dòng Hoãn (thiếu dòng phụ thuộc) của lần nạp (migration 811).';

create table app.import_row_result (
  id uuid primary key default gen_random_uuid(),
  import_log_id uuid not null references app.import_log (id),
  kind text not null check (kind in ('PHU_HUYNH', 'HOC_SINH', 'CO_HOI', 'LOP', 'GHI_DANH', 'BUOI_HOC', 'DIEM_DANH', 'PHIEU_TEST', 'SO_DU')),
  row_no integer not null check (row_no > 0),
  legacy_ref text,
  status text not null check (status in ('LOI', 'HOAN')),
  error_code text,
  column_name text,
  message text,
  created_at timestamptz not null default now(),
  created_by uuid,
  updated_at timestamptz not null default now(),
  updated_by uuid
);
comment on table app.import_row_result is
  'Dòng Lỗi hoặc Hoãn của mỗi lần nạp dữ liệu cũ (migration 811). Chỉ mã cũ dạng mã, số dòng, mã lỗi, câu lỗi; không có họ tên, SĐT.';
-- Tra dòng gốc bị lỗi khi ghi lý do Hoãn cho dòng phụ thuộc: theo loại và mã cũ, mới nhất trước.
create index import_row_result_ref_idx on app.import_row_result (kind, legacy_ref, created_at desc) where legacy_ref is not null;
-- Khoá ngoại tới lần nạp (xem danh sách sai của một lần nạp).
create index import_row_result_log_idx on app.import_row_result (import_log_id, row_no);
select app.apply_standard('app.import_row_result');
alter table app.import_row_result enable row level security;
revoke all on app.import_row_result from public, anon, authenticated;
grant select on app.import_row_result to authenticated;
-- Chỉ Admin xem (như app.import_log); chỉ hàm nạp (security definer) ghi.
create policy import_row_result_read on app.import_row_result for select to authenticated
  using ((select app.has_permission('ADMIN', 'XEM')));

-- ---------------------------------------------------------------------------
-- 2. Mã cũ của một dòng (chỉ loại có mã cũ dạng mã; Cơ hội, Phiếu test khoá theo SĐT nên trả NULL)
-- ---------------------------------------------------------------------------
-- Làm gì: trả mã cũ dùng để ghi app.import_row_result và tra dòng gốc. Ai gọi: hàm nạp (nội bộ).
-- Đầu vào: loại nạp, dòng. Kết quả: mã cũ hoặc NULL. Cách chuẩn hoá giống hàm nạp từng loại (068: import_text; 105, 150, 217: import_txt).
create or replace function app.import_row_ref(p_kind text, p_row jsonb)
returns text
language sql
immutable
set search_path = ''
as $$
  select case
    when jsonb_typeof(p_row) is distinct from 'object' then null
    when p_kind in ('PHU_HUYNH', 'HOC_SINH') then app.import_text(p_row ->> 'ma_cu')
    when p_kind = 'LOP' then app.import_txt(p_row, 'ma_lop_cu')
    when p_kind = 'SO_DU' then app.import_txt(p_row, 'hoc_sinh_ma_cu')
    when p_kind = 'GHI_DANH' then app.import_txt(p_row, 'hoc_sinh_ma_cu') || '|' || app.import_txt(p_row, 'ma_lop_cu')
    else null
  end
$$;

-- ---------------------------------------------------------------------------
-- 3. Lý do Hoãn của dòng phụ thuộc
-- ---------------------------------------------------------------------------
-- Làm gì: mã lỗi «thiếu dòng phụ thuộc» thì trả câu Hoãn, các mã khác trả NULL (dòng là Lỗi). Ai gọi: app.import_classify_error.
-- Đầu vào: loại nạp, mã lỗi, dòng. Kết quả: câu lý do hoặc NULL. Câu KHÔNG chứa họ tên, SĐT, MÃ CŨ (mã cũ có thể mang tên, SĐT; luật nạp):
-- chỉ trỏ tab, số dòng, lần nạp, mã lỗi và câu lỗi gốc. Mã cũ chỉ dùng để tra, giữ ở import_row_result.legacy_ref (chỉ Admin đọc).
-- Luật (R-V2-30 sửa 08/12): thiếu học sinh (Ghi danh, Số dư, Phiếu test, Điểm danh), thiếu lớp (Ghi danh, Buổi học, Điểm danh), thiếu cơ hội
-- (Phiếu test), thiếu phụ huynh (Học sinh) là Hoãn. Có mã cũ của dòng gốc thì trỏ về dòng gốc lỗi gần nhất; không có thì nhắc tab cần nạp trước.
create or replace function app.import_defer_reason(p_kind text, p_code text, p_row jsonb)
returns text
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_dep text;
  v_label text;
  v_ref text;
  r record;
begin
  -- Mã lỗi nào là «thiếu dòng phụ thuộc», phụ thuộc loại nào, mã cũ của dòng gốc lấy ở cột nào.
  if p_code = 'HMT_NAP_HOC_SINH_CHUA_CO' then
    v_dep := 'HOC_SINH'; v_label := 'Học sinh'; v_ref := app.import_txt(p_row, 'hoc_sinh_ma_cu');
  elsif p_code = 'HMT_NAP_LOP_CHUA_CO' then
    v_dep := 'LOP'; v_label := 'Lớp'; v_ref := app.import_txt(p_row, 'ma_lop_cu');
  elsif p_code = 'HMT_NAP_CO_HOI_CHUA_CO' then
    v_dep := 'CO_HOI'; v_label := 'Cơ hội'; v_ref := null; -- khoá theo SĐT: không ghi, không tra
  elsif p_code = 'HMT_PHU_HUYNH_KHONG_KHOP' and p_kind = 'HOC_SINH' then
    v_dep := 'PHU_HUYNH'; v_label := 'Phụ huynh'; v_ref := null; -- khoá theo SĐT: không ghi, không tra
  else
    return null;
  end if;

  -- Có mã cũ: trỏ về dòng gốc bị lỗi (hoặc cũng đang Hoãn) ở lần nạp gần nhất.
  if v_ref is not null then
    select x.row_no, x.error_code, x.message, x.created_at into r from app.import_row_result x
     where x.kind = v_dep and x.legacy_ref = v_ref order by x.created_at desc limit 1;
    if found then
      return format('Hoãn: dòng cần có ở tab %s chưa nạp được (dòng %s, lần nạp %s: %s%s). Sửa dòng đó, nạp lại tab %s rồi nạp lại dòng này.',
                    v_label, r.row_no, to_char(r.created_at at time zone 'Asia/Ho_Chi_Minh', 'DD/MM HH24:MI'),
                    coalesce(r.error_code || ' ', ''), coalesce(r.message, 'không rõ lý do'), v_label);
    end if;
    return format('Hoãn: chưa có %s tương ứng. Nạp tab %s trước rồi nạp lại dòng này.', v_label, v_label);
  end if;
  return format('Hoãn: chưa có %s khớp theo số điện thoại. Nạp tab %s trước (dòng lỗi của tab đó xem ở danh sách sai) rồi nạp lại dòng này.',
                v_label, v_label);
end;
$$;

-- ---------------------------------------------------------------------------
-- 4. Dòng kết quả cho một dòng bị lỗi khi nạp (Lỗi hay Hoãn)
-- ---------------------------------------------------------------------------
-- Làm gì: từ lỗi bắt được của một dòng, dựng dòng kết quả {row, label, status LOI|HOAN, error_code, message, column}. Ai gọi: hai hàm nạp.
-- Luật: chỉ lấy câu lỗi nghiệp vụ của ta (HMT_*, không chứa dữ liệu cá nhân); lỗi lạ chỉ báo mã SQLSTATE (mã lỗi LOI_HE_THONG).
create or replace function app.import_classify_error(
  p_kind text, p_row jsonb, p_rown integer, p_label text, p_hint text, p_msg text, p_state text)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_code text := case when p_hint like 'HMT\_%' then p_hint else 'LOI_HE_THONG' end;
  v_msg text := case when p_hint like 'HMT\_%' then p_msg else format('Không ghi được dòng này (lỗi hệ thống, mã %s).', p_state) end;
  v_reason text := app.import_defer_reason(p_kind, v_code, p_row);
begin
  return jsonb_build_object('row', p_rown, 'label', p_label, 'status', case when v_reason is null then 'LOI' else 'HOAN' end,
                            'code', null, 'error_code', v_code, 'message', coalesce(v_reason, v_msg),
                            'column', case when v_code <> 'LOI_HE_THONG' then app.import_error_column(p_kind, v_code, v_msg) end,
                            'ref', app.import_row_ref(p_kind, p_row));
end;
$$;

-- ---------------------------------------------------------------------------
-- 5. Ghi nhật ký lần nạp thật và các dòng Lỗi/Hoãn
-- ---------------------------------------------------------------------------
-- Làm gì: một dòng app.import_log + mỗi dòng Lỗi/Hoãn một dòng app.import_row_result. Ai gọi: hai hàm nạp, chỉ khi nạp thật.
-- Kết quả: kết quả nạp, bỏ khoá nội bộ «ref» ở từng dòng (giao diện không cần).
create or replace function app.import_write_log(p_kind text, p_file_name text, p_final jsonb)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_log uuid;
begin
  insert into app.import_log (kind, importer_id, file_name, rows_total, imported_count, duplicate_count, error_count, deferred_count)
  values (p_kind, auth.uid(), left(nullif(btrim(coalesce(p_file_name, '')), ''), 200), -- allow-number: độ dài tối đa tên file ghi nhật ký
          (p_final ->> 'total')::integer, (p_final ->> 'imported')::integer, (p_final ->> 'duplicates')::integer,
          (p_final ->> 'errors')::integer, (p_final ->> 'deferred')::integer)
  returning id into v_log;
  insert into app.import_row_result (import_log_id, kind, row_no, legacy_ref, status, error_code, column_name, message)
  select v_log, p_kind, (r ->> 'row')::integer, r ->> 'ref', r ->> 'status', r ->> 'error_code', r ->> 'column', r ->> 'message'
    from jsonb_array_elements(p_final -> 'rows') r
   where r ->> 'status' in ('LOI', 'HOAN');
  return p_final;
end;
$$;

create or replace function app.import_strip_refs(p_final jsonb)
returns jsonb
language sql
immutable
set search_path = ''
as $$
  select jsonb_set(p_final, '{rows}', coalesce((select jsonb_agg(r - 'ref') from jsonb_array_elements(p_final -> 'rows') r), '[]'::jsonb))
$$;

-- ---------------------------------------------------------------------------
-- 6. Nạp nhóm CRM (Phụ huynh, Học sinh, Cơ hội): thay bản 584
-- ---------------------------------------------------------------------------
-- Làm gì: xem trước (p_commit = false, hoàn tác) hoặc nạp thật. Ai gọi: Admin (ADMIN·TAO). Kết quả: số Hợp lệ/Trùng/Lỗi/Hoãn và từng dòng.
-- Luật: R-V2-29, R-V2-30 (sửa 08/12: dòng lỗi bỏ qua, dòng phụ thuộc Hoãn, không chặn cả loại), R-CRM-27; tối đa import_max_rows dòng mỗi lần.
create or replace function app.import_records(
  p_kind text, p_rows jsonb, p_commit boolean default false, p_file_name text default null)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_max integer := app.get_setting_int('import_max_rows');
  v_total integer;
  v_result jsonb := '[]'::jsonb;
  v_ok integer := 0;
  v_def integer := 0;
  v_dup integer := 0;
  v_err integer := 0;
  v_hold integer := 0;
  v_i integer := 0;
  v_rown integer;
  v_row jsonb;
  v_one jsonb;
  v_line jsonb;
  v_initial text;
  v_hint text;
  v_msg text;
  v_state text;
  v_detail text;
  v_final jsonb;
  v_by_stage jsonb := '{}'::jsonb;
  v_miss integer := 0;
  v_att integer := 0;
begin
  -- Luật: chỉ Admin (đã xác thực hai bước) dùng màn Nhập.
  if not app.has_permission('ADMIN', 'TAO') then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Chỉ quản trị viên được nạp dữ liệu cũ.');
  end if;
  if p_kind not in ('PHU_HUYNH', 'HOC_SINH', 'CO_HOI') then
    perform app.raise_error('HMT_LOAI_NAP_SAI', 'Loại dữ liệu nạp không hợp lệ.');
  end if;
  if jsonb_typeof(p_rows) is distinct from 'array' or jsonb_array_length(p_rows) = 0 then
    perform app.raise_error('HMT_THIEU_THONG_TIN', 'Chưa có dòng nào để nạp.');
  end if;
  v_total := jsonb_array_length(p_rows);
  -- Luật: tối đa import_max_rows hàng mỗi lần (hạn 8 giây mỗi lần gọi, mig 216), quá thì chặn cả lô.
  if v_total > v_max then
    perform app.raise_error('HMT_QUA_NHIEU_DONG', format('File có %s dòng, tối đa %s dòng mỗi lần nạp.', v_total, v_max));
  end if;

  -- Xem trước và nạp dùng chung một đường mã: xem trước chạy hết rồi hoàn tác (ném lỗi mang kết quả ra ngoài).
  begin
    for v_row in select value from jsonb_array_elements(p_rows) loop
      v_i := v_i + 1;
      v_rown := case when jsonb_typeof(v_row) = 'object' and (v_row ->> 'row') ~ '^[0-9]{1,9}$' then (v_row ->> 'row')::integer else v_i end;
      v_initial := case when jsonb_typeof(v_row) = 'object' then app.import_initial(coalesce(v_row ->> 'ho_ten', v_row ->> 'ho_ten_ph')) end;
      begin
        v_one := case p_kind when 'PHU_HUYNH' then app.import_one_parent(v_row) when 'HOC_SINH' then app.import_one_student(v_row)
                                else app.import_one_opportunity(v_row) end;
        if v_one ->> 'status' = 'TRUNG' then
          v_dup := v_dup + 1;
        else
          v_ok := v_ok + 1;
          -- Báo cáo nạp Cơ hội (chỉ số lượng).
          if p_kind = 'CO_HOI' then
            v_by_stage := jsonb_set(v_by_stage, array[v_one ->> 'stage'], to_jsonb(coalesce((v_by_stage ->> (v_one ->> 'stage'))::integer, 0) + 1));
            v_miss := v_miss + case when (v_one ->> 'student_missing')::boolean then 1 else 0 end;
            v_att := v_att + case when (v_one ->> 'attached_parent')::boolean then 1 else 0 end;
            v_def := v_def + case when (v_one ->> 'source_type_defaulted')::boolean then 1 else 0 end;
          end if;
        end if;
        v_result := v_result || jsonb_build_object('row', v_rown, 'label', format('Dòng %s (%s.)', v_rown, coalesce(v_initial, '?')),
                                                   'initial', v_initial, 'status', v_one ->> 'status', 'code', v_one ->> 'code',
                                                   'message', v_one ->> 'message', 'warnings', coalesce(v_one -> 'warnings', '[]'::jsonb));
      exception when others then
        get stacked diagnostics v_hint = pg_exception_hint, v_msg = message_text, v_state = returned_sqlstate;
        -- Luật R-V2-30 (sửa 08/12): dòng lỗi bỏ qua, đánh dấu; dòng thiếu phụ thuộc là Hoãn.
        v_line := app.import_classify_error(p_kind, v_row, v_rown, format('Dòng %s (%s.)', v_rown, coalesce(v_initial, '?')), v_hint, v_msg, v_state)
                  || jsonb_build_object('initial', v_initial);
        if v_line ->> 'status' = 'HOAN' then v_hold := v_hold + 1; else v_err := v_err + 1; end if;
        v_result := v_result || v_line;
      end;
    end loop;
    v_final := jsonb_build_object('mode', case when p_commit then 'NHAP' else 'XEM_TRUOC' end, 'kind', p_kind, 'total', v_total,
                                  'imported', v_ok, 'duplicates', v_dup, 'errors', v_err, 'deferred', v_hold, 'rows', v_result)
                  || case when p_kind = 'CO_HOI' then jsonb_build_object('summary', jsonb_build_object(
                       'by_stage', v_by_stage, 'missing_student_info', v_miss, 'attached_parent', v_att,
                       'source_type_defaulted', v_def)) else '{}'::jsonb end;
    if not p_commit then
      raise exception using errcode = 'HMT01', message = 'Xem trước nạp dữ liệu (hoàn tác)', detail = v_final::text;
    end if;
  exception when sqlstate 'HMT01' then
    get stacked diagnostics v_detail = pg_exception_detail;
    v_final := v_detail::jsonb;
  end;

  -- Nạp thật: nhật ký lần nạp + dòng Lỗi/Hoãn (cùng giao dịch với các hồ sơ đã nạp).
  if p_commit then
    perform app.import_write_log(p_kind, p_file_name, v_final);
  end if;
  return app.import_strip_refs(v_final);
end;
$$;

-- ---------------------------------------------------------------------------
-- 7. Nạp nhóm đào tạo (Lớp, Ghi danh, Buổi, Điểm danh, Phiếu test, Số dư): thay bản 584
-- ---------------------------------------------------------------------------
-- Làm gì, ai gọi: như app.import_records. Luật: R-V2-29, R-V2-30 (sửa 08/12: Ghi danh, Số dư KHÔNG còn chặn cả loại), R-V2-31, R-V2-32.
create or replace function app.import_training_records(
  p_kind text, p_rows jsonb, p_commit boolean default false, p_file_name text default null)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_max integer := app.get_setting_int('import_max_rows');
  v_total integer;
  v_result jsonb := '[]'::jsonb;
  v_ok integer := 0;
  v_dup integer := 0;
  v_err integer := 0;
  v_hold integer := 0;
  v_i integer := 0;
  v_rown integer;
  v_row jsonb;
  v_one jsonb;
  v_line jsonb;
  v_hint text;
  v_msg text;
  v_state text;
  v_detail text;
  v_final jsonb;
  v_by_type jsonb := '{}'::jsonb;
  v_no_teacher jsonb := '[]'::jsonb;
begin
  -- Luật: chỉ Admin (đã xác thực hai bước) nạp dữ liệu cũ.
  if not app.has_permission('ADMIN', 'TAO') then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Chỉ quản trị viên được nạp dữ liệu cũ.');
  end if;
  if p_kind not in ('LOP', 'GHI_DANH', 'BUOI_HOC', 'DIEM_DANH', 'PHIEU_TEST', 'SO_DU') then
    perform app.raise_error('HMT_LOAI_NAP_SAI', 'Loại dữ liệu nạp không hợp lệ.');
  end if;
  if jsonb_typeof(p_rows) is distinct from 'array' or jsonb_array_length(p_rows) = 0 then
    perform app.raise_error('HMT_THIEU_THONG_TIN', 'Chưa có dòng nào để nạp.');
  end if;
  v_total := jsonb_array_length(p_rows);
  if v_total > v_max then
    perform app.raise_error('HMT_QUA_NHIEU_DONG', format('File có %s dòng, tối đa %s dòng mỗi lần nạp.', v_total, v_max));
  end if;

  -- Xem trước và nạp dùng chung một đường mã: xem trước chạy hết rồi hoàn tác (ném lỗi mang kết quả ra ngoài).
  begin
    for v_row in select value from jsonb_array_elements(p_rows) loop
      v_i := v_i + 1;
      v_rown := case when jsonb_typeof(v_row) = 'object' and (v_row ->> 'row') ~ '^[0-9]{1,9}$' then (v_row ->> 'row')::integer else v_i end;
      begin
        v_one := case p_kind when 'LOP' then app.import_one_class(v_row) when 'GHI_DANH' then app.import_one_enrollment(v_row)
                             when 'BUOI_HOC' then app.import_one_legacy_session(v_row) when 'PHIEU_TEST' then app.import_one_student_test(v_row)
                             when 'SO_DU' then app.import_one_balance(v_row) else app.import_one_legacy_attendance(v_row) end;
        if v_one ->> 'status' = 'TRUNG' then
          v_dup := v_dup + 1;
        else
          v_ok := v_ok + 1;
          if coalesce((v_one ->> 'no_teacher')::boolean, false) then
            v_no_teacher := v_no_teacher || to_jsonb(v_one ->> 'legacy_ref');
          end if;
        end if;
        v_result := v_result || jsonb_build_object('row', v_rown, 'label', format('Dòng %s', v_rown), 'status', v_one ->> 'status',
                                                   'code', v_one ->> 'code', 'message', v_one ->> 'message',
                                                   'warnings', coalesce(v_one -> 'warnings', '[]'::jsonb));
      exception when others then
        get stacked diagnostics v_hint = pg_exception_hint, v_msg = message_text, v_state = returned_sqlstate;
        -- Luật R-V2-30 (sửa 08/12): dòng lỗi bỏ qua, đánh dấu; dòng thiếu phụ thuộc là Hoãn. Báo cáo theo mã lỗi chỉ đếm dòng Lỗi.
        v_line := app.import_classify_error(p_kind, v_row, v_rown, format('Dòng %s', v_rown), v_hint, v_msg, v_state);
        if v_line ->> 'status' = 'HOAN' then
          v_hold := v_hold + 1;
        else
          v_err := v_err + 1;
          v_by_type := jsonb_set(v_by_type, array[v_line ->> 'error_code'],
                                 coalesce(v_by_type -> (v_line ->> 'error_code'), '[]'::jsonb) || to_jsonb(v_rown));
        end if;
        v_result := v_result || v_line;
      end;
    end loop;
    v_final := jsonb_build_object('mode', case when p_commit then 'NHAP' else 'XEM_TRUOC' end, 'kind', p_kind, 'total', v_total,
                                  'imported', v_ok, 'duplicates', v_dup, 'errors', v_err, 'deferred', v_hold, 'rows', v_result,
                                  'summary', jsonb_build_object('errors_by_type', v_by_type, 'classes_without_teacher', v_no_teacher));
    if not p_commit then
      raise exception using errcode = 'HMT01', message = 'Xem trước nạp dữ liệu (hoàn tác)', detail = v_final::text;
    end if;
  exception when sqlstate 'HMT01' then
    get stacked diagnostics v_detail = pg_exception_detail;
    v_final := v_detail::jsonb;
  end;

  if p_commit then
    perform app.import_write_log(p_kind, p_file_name, v_final);
  end if;
  return app.import_strip_refs(v_final);
end;
$$;

revoke execute on function app.import_row_ref(text, jsonb), app.import_defer_reason(text, text, jsonb),
  app.import_classify_error(text, jsonb, integer, text, text, text, text), app.import_write_log(text, text, jsonb),
  app.import_strip_refs(jsonb) from public, anon, authenticated;
grant execute on function app.import_records(text, jsonb, boolean, text) to authenticated;
grant execute on function app.import_training_records(text, jsonb, boolean, text) to authenticated;

select set_config('hmt.migration', '', false);
