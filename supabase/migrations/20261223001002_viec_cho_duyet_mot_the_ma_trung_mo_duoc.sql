-- Mig 1002 (Soi UX Tuyển sinh 23/12; Chat cấp số 00:49, thêm TS 42 lúc 01:02). Ba hàm, mỗi hàm chép nguyên bản mới nhất, chỉ thêm đoạn ghi «Luật 1002».
-- 1) app.list_my_work (chép mig 972): TS 48 (a). Việc chờ duyệt không gắn phụ huynh gom MỘT thẻ (khoá 'APPROVAL'),
--    thay vì mỗi việc một thẻ cùng tên «Việc chờ duyệt» rải đầu và cuối nhóm. Số đếm theo việc (không theo thẻ) không đổi.
--    TS 48 (b) «chờ duyệt quá 24 giờ lên Làm ngay» là luật mới: KHÔNG làm ở đây (Chat gom hỏi anh Trường).
-- 2) app.import_leads (chép mig 986, PR #1699 chưa gộp; PR này xếp chồng trên #1699): TS 56 (2). Dòng Trùng SĐT trả thêm
--    'dup_id', 'dup_kind' (LEAD/PARENT) để giao diện mở hồ sơ trùng ở tab mới. Hồ sơ ngoài phạm vi: find_duplicate_contacts
--    đã trả id null (E67), nên không lộ gì thêm.
-- 3) app.list_student_tests (chép mig 773): TS 42. Thêm 'parent_phone' cho cột SĐT ở danh sách Phiếu Test
--    (export_student_tests đã có từ mig 902). Không thêm join: app.parent pa đã join sẵn.
-- 4) app.test_grade_suggestion (mới): TS 34, gợi ý Khối ở hộp Tạo phiếu Test từ năm sinh. Dùng lại luật khối mig 950
--    (app.student_grade, đã thu quyền gọi thẳng), không viết luật mới; chỉ đổi số khối ra mã danh mục GRADE (K02..K12).

select set_config('hmt.migration', 'on', false);

create or replace function app.list_my_work(p_filters jsonb DEFAULT '{}'::jsonb, p_limit integer DEFAULT NULL::integer, p_offset integer DEFAULT 0)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_mine boolean := coalesce((p_filters ->> 'mine')::boolean, true);
  v_branch uuid := nullif(p_filters ->> 'branch_id', '')::uuid;
  v_owner uuid := nullif(p_filters ->> 'owner_id', '')::uuid;
  v_my uuid := app.current_branch_id();
  v_my_branches uuid[] := (select app.my_branch_ids());
  v_limit integer := least(greatest(coalesce(p_limit, app.get_setting_int('list_page_size_default')), 1), app.get_setting_int('list_page_size_max'));
  v_offset integer := greatest(coalesce(p_offset, 0), 0);
  v_window integer := app.get_setting_int('work_now_window_hours', v_my);
  v_until timestamptz := (((now() at time zone 'Asia/Ho_Chi_Minh')::date + app.get_setting_int('work_soon_days', v_my)::integer + 1)::timestamp
                          at time zone 'Asia/Ho_Chi_Minh');
  v_result jsonb;
begin
  if auth.uid() is null or not app.current_user_ready() then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền xem việc của tôi.');
  end if;
  with i as materialized (
    select w.*, z.snoozed_until, -- Luật 1002 (Soi UX TS 48): việc chờ duyệt không gắn phụ huynh gom MỘT thẻ «Việc chờ duyệt», không rải nhiều thẻ cùng tên.
           coalesce('P:' || w.parent_id, 'T:' || w.phone,
                    case when w.signal = 'APPROVAL' then 'APPROVAL' else w.signal || ':' || w.entity_id end) as group_key,
           case w.urgency when 'NOW' then 1 when 'TODAY' then 2 else 3 end as rank -- allow-number: thứ tự ba nhóm gấp
      from (
        select * from app.work_appointments(v_mine, v_branch, v_until, v_window)
        union all select * from app.work_tests(v_mine, v_branch, v_until, v_window)
        union all select * from app.work_approvals(v_branch)
        union all select * from app.work_sessions(v_mine, v_branch, v_window)
        union all select * from app.work_absent_today(v_mine, v_branch)
        union all select * from app.work_renewals(v_mine, v_branch)
        union all select * from app.work_tickets_overdue(v_mine, v_branch)
        union all select * from app.work_debts_overdue(v_mine, v_branch)
        union all select * from app.work_tasks_to_execute(v_mine, v_branch)
        union all select * from app.work_holds_due(v_mine, v_branch) -- 972: bảo lưu sắp hết, bản nạp cũ tới hạn
      ) w
      left join lateral (
        select max(sn.snooze_until) as snoozed_until, bool_or(sn.user_id = auth.uid()) as by_me
          from app.work_snooze sn
         where sn.signal = w.signal and sn.entity_id = w.entity_id and sn.snooze_until > now()
      ) z on true
     -- Lọc theo người chỉ ở chế độ cả đội; việc chờ duyệt là của người gọi nên không theo bộ lọc này.
     where (v_mine or v_owner is null or (w.owner_id = v_owner and w.signal <> 'APPROVAL'))
       -- «Để sau»: chỉ ẩn với chính người đã hoãn, ở chế độ của tôi.
       and not (v_mine and coalesce(z.by_me, false))
  ), cards as (
    select i.group_key, min(i.rank) as rank, min(i.due_at) as due_at,
           (array_agg(i.parent_id) filter (where i.parent_id is not null))[1] as parent_id, max(i.phone) as phone
      from i group by i.group_key
  ), page as (
    select * from cards order by rank, due_at nulls last, group_key limit v_limit offset v_offset
  )
  select jsonb_build_object(
           'counts', (select jsonb_build_object('now', count(*) filter (where rank = 1), 'today', count(*) filter (where rank = 2), -- allow-number: thứ tự ba nhóm gấp
                                                'soon', count(*) filter (where rank = 3)) from i), -- allow-number: thứ tự ba nhóm gấp
           'total_cards', (select count(*) from cards),
           'cards', coalesce((
             select jsonb_agg(jsonb_build_object(
                      'group_key', p.group_key, 'parent_id', p.parent_id, 'parent_name', par.full_name, 'phone', coalesce(par.phone, p.phone),
                      'urgency', case p.rank when 1 then 'NOW' when 2 then 'TODAY' else 'SOON' end, -- allow-number: thứ tự ba nhóm gấp
                      'items', (select jsonb_agg(jsonb_build_object(
                                         'signal', x.signal, 'entity_type', x.entity_type, 'entity_id', x.entity_id, 'urgency', x.urgency,
                                         'title', x.title, 'why', x.why, 'due_at', x.due_at, 'action', x.action, 'snoozed_until', x.snoozed_until,
                                         'owner_name', app.staff_display_name(x.owner_id), 'branch_code', b.code)
                                         order by x.rank, x.due_at nulls last, x.signal, x.entity_id)
                                  from i x left join app.branch b on b.id = x.branch_id where x.group_key = p.group_key))
                      order by p.rank, p.due_at nulls last, p.group_key)
               from page p left join app.parent par on par.id = p.parent_id), '[]'::jsonb))
    into v_result;
  return v_result;
end;
$function$;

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
  v_dup_id uuid;
  v_dup_kind text;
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
      v_dup_id := null;
      v_dup_kind := null;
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
          select d.code, d.id, d.kind into v_exist, v_dup_id, v_dup_kind
            from app.find_duplicate_contacts(v_row ->> 'parent_phone') d order by d.kind, d.code limit 1;
          v_dup := v_dup + 1;
          -- Luật 1002 (Soi UX TS 56): trả id và loại hồ sơ trùng để giao diện mở được. Ngoài phạm vi thì id null (E67), không lộ.
          v_result := v_result || jsonb_build_object('row', v_rown, 'status', 'TRUNG',
                                                     'code', v_exist, 'dup_id', v_dup_id, 'dup_kind', case when v_dup_id is not null then v_dup_kind end,
                                                     'message', format('Trùng với %s', coalesce(v_exist, 'hồ sơ có sẵn')));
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

create or replace function app.list_student_tests(
  p_filters jsonb default '{}'::jsonb, p_sort text default 'time_asc',
  p_limit integer default null, p_offset integer default 0)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_scope text := app.permission_scope('STUDENT_TEST', 'XEM');
  v_limit integer := least(greatest(coalesce(p_limit, app.get_setting_int('list_page_size_default')), 1),
                           app.get_setting_int('list_page_size_max'));
  v_offset integer := greatest(coalesce(p_offset, 0), 0);
  v_result jsonb;
begin
  if v_scope is null then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền xem danh sách phiếu kiểm tra.');
  end if;
  with f as materialized (
    select * from app.student_test_filtered(p_filters, v_scope)
  ),
  page as (
    select * from f
     order by case when p_sort = 'time_desc' then f.scheduled_at end desc,
              case when p_sort = 'created_desc' then f.created_at end desc,
              f.scheduled_at asc, f.id
     limit v_limit offset v_offset
  )
  select jsonb_build_object(
           'total', (select count(*) from f),
           'rows', coalesce(jsonb_agg(jsonb_build_object(
             'id', p.id, 'code', p.code, 'opportunity_id', p.opportunity_id, 'opportunity_code', o.code,
             'opportunity_stage_code', o.stage_code, 'opportunity_substage_code', o.substage_code,
             'student_id', p.student_id, 'student_code', s.code, 'student_name', s.full_name,
             'student_birth_year', s.birth_year, 'parent_name', pa.full_name,
             -- Luật 1002 (Soi UX TS 42): SĐT phụ huynh để sale gọi nhắc test ngay từ danh sách.
             'parent_phone', pa.phone,
             'subject_code', p.subject_code, 'grade_code', p.grade_code, 'mode_code', p.mode_code, 'level_code', p.level_code,
             'exam_name', p.exam_name, 'scheduled_at', p.scheduled_at, 'status_code', p.status_code,
             'branch_code', b.code, 'test_branch_code', tb.code, 'created_branch_code', cb.code,
             'room_id', p.room_id, 'room_name', r.name,
             'grader_id', p.grader_id, 'grader_name', app.staff_display_name(p.grader_id),
             'owner_id', p.owner_id, 'owner_name', app.staff_display_name(p.owner_id),
             'created_by_name', app.staff_display_name(p.created_by),
             'score', p.score, 'suggested_level_code', p.suggested_level_code,
             'suggested_framework_code', p.suggested_framework_code,
             'cancel_reason_code', p.cancel_reason_code, 'created_at', p.created_at)
             order by case when p_sort = 'time_desc' then p.scheduled_at end desc,
                      case when p_sort = 'created_desc' then p.created_at end desc,
                      p.scheduled_at asc, p.id), '[]'::jsonb))
    into v_result
    from page p
    join app.opportunity o on o.id = p.opportunity_id
    join app.student s on s.id = p.student_id
    join app.parent pa on pa.id = s.parent_id
    join app.branch b on b.id = p.branch_id
    join app.branch tb on tb.id = p.test_branch_id
    join app.branch cb on cb.id = p.created_branch_id
    left join app.room r on r.id = p.room_id;
  return v_result;
end;
$$;

-- app.test_grade_suggestion: gợi ý mã Khối (danh mục GRADE) cho em có năm sinh p_birth_year ở cơ sở p_branch.
-- Ai gọi: người đã đăng nhập (chỉ tính toán, không đọc bản ghi nào). Luật: mig 950 (khối = năm học − năm sinh − tuổi vào lớp 1 + 1).
-- Kết quả: 'K08'…; null khi không có năm sinh, khối ngoài 1..12, hoặc mã khối không có trong danh mục đang dùng.
create or replace function app.test_grade_suggestion(p_birth_year integer, p_branch uuid)
returns text
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_grade smallint;
  v_code text;
begin
  if auth.uid() is null or not app.current_user_ready() then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền xem gợi ý khối.');
  end if;
  if p_birth_year is null or p_branch is null then
    return null;
  end if;
  v_grade := app.student_grade(p_birth_year, p_branch);
  if v_grade is null then
    return null;
  end if;
  -- Mã khối hai chữ số như mig 920, 950; chỉ trả mã có trong danh mục đang dùng.
  v_code := 'K' || lpad(v_grade::text, 2, '0'); -- allow-number: mã khối hai chữ số
  return (select c.code from app.catalog_item c where c.catalog_code = 'GRADE' and c.code = v_code and c.is_active);
end;
$$;
revoke execute on function app.test_grade_suggestion(integer, uuid) from public, anon;
grant execute on function app.test_grade_suggestion(integer, uuid) to authenticated;
comment on function app.test_grade_suggestion(integer, uuid) is 'Gợi ý mã Khối từ năm sinh cho hộp Tạo phiếu Test (luật mig 950).';


select set_config('hmt.migration', '', false);
