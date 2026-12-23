-- Mig 986 (Soi UX 22/12, kiểm staging #1658; Chat cấp số 22:26): dòng nhập lô vừa lỗi vừa trùng SĐT thì báo cả hai.
-- Trước đây dòng lỗi (thiếu nguồn, SĐT sai…) chỉ nêu lỗi, người nhập sửa xong mới biết dòng đó trùng SĐT và vẫn không vào.
-- app.import_leads: chép nguyên định nghĩa của migration 711 (bản mới nhất trên main 22/12), chỉ đổi nhánh LOI:
--   tra thêm SĐT trùng; có thì câu báo nối «Cũng trùng SĐT với <mã>.» và trả thêm khoá 'duplicate' (true/false). Trạng thái vẫn LOI, đếm vào errors.

select set_config('hmt.migration', 'on', false);

create or replace function app.import_leads(
  p_rows jsonb, p_commit boolean default false, p_defaults jsonb default '{}'::jsonb, p_file_name text default null)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_max integer := app.get_setting_int('lead_import_max_rows');
  v_branch uuid := coalesce(nullif(p_defaults ->> 'branch_id', '')::uuid, app.current_branch_id());
  v_defaults jsonb;
  v_total integer;
  v_result jsonb := '[]'::jsonb;
  v_ok integer := 0;
  v_dup integer := 0;
  v_err integer := 0;
  v_i integer := 0;
  v_rown integer;
  v_row jsonb;
  v_hint text;
  v_msg text;
  v_created jsonb;
  v_exist text;
  v_detail text;
  v_final jsonb;
  v_batch uuid := gen_random_uuid();
  v_ids uuid[] := '{}';
begin
  if jsonb_typeof(p_rows) is distinct from 'array' or jsonb_array_length(p_rows) = 0 then
    perform app.raise_error('HMT_THIEU_THONG_TIN', 'Chưa có dòng nào để nhập.');
  end if;
  -- Luật: quyền tạo lead ở cơ sở nhập (CSKH cũng nhập được).
  perform app.assert_can('LEAD', 'TAO', v_branch);
  v_total := jsonb_array_length(p_rows);
  -- Luật: tối đa lead_import_max_rows hàng mỗi lần, quá thì chặn cả lô.
  if v_total > v_max then
    perform app.raise_error('HMT_QUA_NHIEU_DONG', format('File có %s dòng, tối đa %s dòng mỗi lần nhập.', v_total, v_max));
  end if;
  v_defaults := p_defaults || jsonb_build_object('branch_id', v_branch,
                                                 'owner_id', coalesce(nullif(p_defaults ->> 'owner_id', ''), auth.uid()::text));

  -- Xem trước và nhập dùng chung một đường mã: xem trước chạy hết rồi hoàn tác (ném lỗi mang kết quả ra ngoài).
  begin
    for v_row in select value from jsonb_array_elements(p_rows) loop
      v_i := v_i + 1;
      -- Số dòng báo lỗi: số dòng trong file nếu có, không thì thứ tự trong lô.
      v_rown := case when (v_row ->> 'row') ~ '^[0-9]{1,9}$' then (v_row ->> 'row')::integer else v_i end;
      begin
        v_created := app.import_one_lead(v_row, v_defaults);
        v_ok := v_ok + 1;
        v_ids := v_ids || (v_created ->> 'id')::uuid;
        v_result := v_result || jsonb_build_object('row', v_rown, 'status', 'HOP_LE',
                                                   'code', v_created ->> 'code', 'message', null);
      exception when others then
        get stacked diagnostics v_hint = pg_exception_hint, v_msg = message_text;
        if v_hint = 'HMT_SDT_TRUNG' then
          -- Dòng trùng SĐT: nêu mã bản có sẵn (lead hoặc phụ huynh, kể cả dòng trước trong file).
          select d.code into v_exist from app.find_duplicate_contacts(v_row ->> 'parent_phone') d order by d.kind, d.code limit 1;
          v_dup := v_dup + 1;
          v_result := v_result || jsonb_build_object('row', v_rown, 'status', 'TRUNG',
                                                     'code', v_exist, 'message', format('Trùng với %s', coalesce(v_exist, 'hồ sơ có sẵn')));
        else
          v_err := v_err + 1;
          -- Luật (mig 986): dòng lỗi mà SĐT cũng trùng hồ sơ có sẵn (kể cả dòng trước trong file) thì báo cả hai.
          -- Hồ sơ ngoài phạm vi không lộ mã (E67): chỉ ghi «hồ sơ có sẵn».
          v_exist := null;
          select coalesce(d.code, 'hồ sơ có sẵn') into v_exist from app.find_duplicate_contacts(v_row ->> 'parent_phone') d order by d.kind, d.code limit 1;
          v_result := v_result || jsonb_build_object('row', v_rown, 'status', 'LOI', 'code', null,
                                                     'duplicate', v_exist is not null,
                                                     'message', case when v_exist is null then v_msg
                                                                     else format('%s Cũng trùng SĐT với %s.', v_msg, v_exist) end);
        end if;
      end;
    end loop;
    v_final := jsonb_build_object('mode', case when p_commit then 'NHAP' else 'XEM_TRUOC' end, 'total', v_total,
                                  'imported', v_ok, 'duplicates', v_dup, 'errors', v_err, 'rows', v_result);
    if not p_commit then
      raise exception using errcode = 'HMT01', message = 'Xem trước nhập lô (hoàn tác)', detail = v_final::text;
    end if;
  exception when sqlstate 'HMT01' then
    get stacked diagnostics v_detail = pg_exception_detail;
    v_final := v_detail::jsonb;
  end;

  -- Nhập thật: ghi nhật ký một dòng cho cả lô (cùng giao dịch với các lead đã nhập).
  if p_commit then
    insert into app.lead_import_log (id, importer_id, branch_id, file_name, rows_total, imported_count, duplicate_count, error_count)
    values (v_batch, auth.uid(), v_branch, nullif(btrim(coalesce(p_file_name, '')), ''), v_total, v_ok, v_dup, v_err);
    -- Luật: lead vừa tạo ghi lại mã lần nhập (B4), cùng giao dịch.
    update app.lead set import_batch_id = v_batch where id = any (v_ids);
  end if;
  return v_final;
end;
$$;

select set_config('hmt.migration', '', false);
