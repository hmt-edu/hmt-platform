-- Migration 751 (Code B, 30/11/2026, B-30-15 phần 3, Chat cấp số 12:42): dữ liệu cho GV2-08 CRM (canvas GV2 v7, GHI_CHU mục 5). Chỉ thêm khoá, không đổi quyền.
-- (1) app.session_list (BUOI-01): mỗi dòng thêm complete_due_at (cột «Hạn hoàn tất»). Thân hàm chép từ migration 724, chỉ thêm khoá đó.
-- (2) app.session_record (BUOI-02): thêm complete_due_at (Đã chốt và Done), labels, progress (app.session_labels) cho khối «Báo cáo lớp và phiếu từng em»
--     và smart button «Phiếu từng em x/y», «Báo cáo lớp». Thân hàm chép từ migration 308, chỉ thêm các khoá đó. Kiểm quyền giữ nguyên (assert_session_access).
-- Không cần tách app.session_progress: hàm đó còn được trigger gọi dưới vai không đọc được tham số (xem migration 732), nên hạn tính ở hàm đọc.
-- Chỉ mục: không thêm; hạn chỉ tính trên trang đang hiện (đã phân trang). Chữ ký và GRANT giữ nguyên (create or replace).

create or replace function app.session_list(
  p_filters jsonb default '{}'::jsonb, p_sort text default 'time_asc', p_limit integer default null, p_offset integer default 0)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_scope text := app.session_read_scope();
  v_my_branch uuid := app.current_branch_id();
  v_limit integer := least(greatest(coalesce(p_limit, app.get_setting_int('list_page_size_default')), 1), app.get_setting_int('list_page_size_max'));
  v_offset integer := greatest(coalesce(p_offset, 0), 0);
  v_from date := nullif(p_filters ->> 'date_from', '')::date;
  v_to date := nullif(p_filters ->> 'date_to', '')::date;
  v_class uuid := nullif(p_filters ->> 'class_id', '')::uuid;
  v_teacher uuid := nullif(p_filters ->> 'teacher_id', '')::uuid;
  v_branch uuid := nullif(p_filters ->> 'branch_id', '')::uuid;
  v_status text[] := array(select jsonb_array_elements_text(coalesce(p_filters -> 'status', '[]'::jsonb)));
  v_q text := app.fold_text(nullif(btrim(coalesce(p_filters ->> 'q', '')), ''));
  v_desc boolean := p_sort = 'time_desc';
  -- E65: loại buổi (mảng mã) và «chưa có giáo viên», dùng khi mở nhóm Group By.
  v_type text[] := array(select jsonb_array_elements_text(coalesce(p_filters -> 'type_code', '[]'::jsonb)));
  v_no_teacher boolean := coalesce((p_filters ->> 'no_teacher')::boolean, false);
  -- B-29-01: lọc theo nhãn (mảng mã, có bất kỳ nhãn nào thì khớp; hợp đồng D-29-01).
  v_labels text[] := array(select jsonb_array_elements_text(coalesce(p_filters -> 'labels', '[]'::jsonb)));
  v_result jsonb;
begin
  with f as not materialized (
    select s.*
      from app.class_session s
      join app.class c on c.id = s.class_id
     where s.status_code <> 'DA_THAY'
       -- Luật phạm vi: không phải toàn hệ thống thì chỉ thấy cơ sở của mình.
       and (v_scope = 'TOAN_HE_THONG' or s.branch_id = v_my_branch)
       and (v_branch is null or s.branch_id = v_branch)
       and (v_from is null or s.session_date >= v_from)
       and (v_to is null or s.session_date <= v_to)
       and (v_class is null or s.class_id = v_class)
       and (v_teacher is null or s.teacher_id = v_teacher)
       and (cardinality(v_status) = 0 or s.status_code = any (v_status))
       and (cardinality(v_type) = 0 or s.type_code = any (v_type))
       and (not v_no_teacher or s.teacher_id is null)
       and (v_q is null or c.search_text like '%' || v_q || '%')
       and (cardinality(v_labels) = 0 or (app.session_labels(s) -> 'codes') ?| v_labels)
  ), page as (
    select * from f
     order by case when v_desc then null else f.session_date end asc, case when v_desc then null else f.start_time end asc,
              case when v_desc then f.session_date end desc, case when v_desc then f.start_time end desc, f.id
     limit v_limit offset v_offset
  )
  select jsonb_build_object(
           'total', (select count(*) from f),
           'rows', coalesce((
             select jsonb_agg(jsonb_build_object(
                      'id', p.id, 'session_date', p.session_date, 'start_time', to_char(p.start_time, 'HH24:MI'), 'end_time', to_char(p.end_time, 'HH24:MI'),
                      'class_id', c.id, 'class_code', c.code, 'subject_name', sub.name, 'branch_code', b.code, 'session_no', p.session_no,
                      'type_code', p.type_code, 'type_name', ty.name, 'teacher_name', t.display_name, 'room_name', r.name,
                      'status_code', p.status_code, 'status_name', st.name,
                      'note', case when p.status_code = 'DA_CHOT' then app.session_pending_reason(p.id)
                                 when p.status_code in ('HUY_CO_PHI', 'HUY_KHONG_PHI') then
                                   (select ci.name || coalesce(' · ' || p.cancel_note, '') from app.catalog_item ci
                                     where ci.catalog_code = 'SESSION_CANCEL_REASON' and ci.code = p.cancel_reason_code) end,
                      -- B-29-01: nhãn và tiến độ (app.session_labels, cùng hàm với cổng Giáo viên).
                      'labels', lb.v -> 'labels', 'progress', lb.v -> 'progress',
                      -- B-30-15 (GV2-08 cột «Hạn hoàn tất»): giờ kết thúc + teacher_session_complete_hours của cơ sở buổi; chỉ buổi Đã chốt, Done.
                      'complete_due_at', case when p.status_code in ('DA_CHOT', 'DONE') then
                                           ((p.session_date + p.end_time)::timestamp at time zone 'Asia/Ho_Chi_Minh')
                                           + make_interval(hours => app.get_setting_int('teacher_session_complete_hours', p.branch_id)::integer) end)
                    order by case when v_desc then null else p.session_date end asc, case when v_desc then null else p.start_time end asc,
                             case when v_desc then p.session_date end desc, case when v_desc then p.start_time end desc, p.id)
               from page p
               join app.class c on c.id = p.class_id
               join app.branch b on b.id = p.branch_id
               join app.catalog_item sub on sub.catalog_code = c.subject_catalog and sub.code = c.subject_code
               join app.catalog_item ty on ty.catalog_code = p.type_catalog and ty.code = p.type_code
               join app.catalog_item st on st.catalog_code = p.status_catalog and st.code = p.status_code
               left join app.user_account t on t.id = p.teacher_id
               left join app.room r on r.id = p.room_id
               cross join lateral (select app.session_labels(p::app.class_session) as v) lb), '[]'::jsonb))
    into v_result;
  return v_result;
end;
$$;

create or replace function app.session_record(p_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  s app.class_session;
  v_session jsonb;
  v_hours integer;
  v_labels jsonb;
begin
  -- Luật phạm vi: thao tác của vận hành (giáo viên không mở bản ghi này).
  s := app.assert_session_access(p_id, 'SESSION', 'XEM', true);
  v_hours := app.get_setting_int('teacher_session_complete_hours', s.branch_id);
  v_labels := app.session_labels(s);

  select jsonb_build_object(
           'id', s.id, 'status_code', s.status_code, 'status_name', st.name, 'type_code', s.type_code, 'type_name', ty.name, 'session_no', s.session_no,
           'session_date', s.session_date, 'start_time', to_char(s.start_time, 'HH24:MI'), 'end_time', to_char(s.end_time, 'HH24:MI'),
           'class_id', c.id, 'class_code', c.code, 'class_type_code', c.class_type_code, 'subject_name', sub.name, 'branch_code', b.code, 'branch_name', b.name,
           'teacher_name', t.display_name, 'assistant_name', ta.display_name, 'room_name', r.name, 'start_lesson', c.start_lesson,
           'cancel_reason_code', s.cancel_reason_code, 'cancel_reason_name', cr.name, 'cancel_note', s.cancel_note,
           -- BUOI-13: mã cơ sở và người dạy hiện tại để hộp Đổi giáo viên chọn đúng danh sách của cơ sở và chọn sẵn người đang dạy.
           'branch_id', s.branch_id, 'teacher_id', s.teacher_id, 'assistant_id', s.assistant_id)
    into v_session
    from app.class c
    join app.branch b on b.id = s.branch_id
    join app.catalog_item sub on sub.catalog_code = c.subject_catalog and sub.code = c.subject_code
    join app.catalog_item ty on ty.catalog_code = s.type_catalog and ty.code = s.type_code
    join app.catalog_item st on st.catalog_code = s.status_catalog and st.code = s.status_code
    left join app.user_account t on t.id = s.teacher_id
    left join app.user_account ta on ta.id = s.assistant_id
    left join app.room r on r.id = s.room_id
    left join app.catalog_item cr on cr.catalog_code = s.cancel_reason_catalog and cr.code = s.cancel_reason_code
   where c.id = s.class_id;

  return jsonb_build_object(
    'session', v_session,
    'pending_reason', case when s.status_code = 'DA_CHOT' then app.session_pending_reason(s.id) end,
    'complete_deadline', case when s.status_code = 'DA_CHOT' then app.session_ends_at(s.id) + make_interval(hours => v_hours) end,
    'listed', s.status_code in ('DA_CHOT', 'DONE'),
    -- B-30-15 (GV2-08 chi tiết buổi): hạn hoàn tất cho cả buổi Đã chốt và Done (complete_deadline cũ chỉ Đã chốt, giữ nguyên).
    'complete_due_at', case when s.status_code in ('DA_CHOT', 'DONE') then app.session_ends_at(s.id) + make_interval(hours => v_hours) end,
    -- B-30-15: nhãn và tiến độ cùng hàm với danh sách và cổng Giáo viên (app.session_labels): Báo cáo lớp, Phiếu từng em, Người xuất gần nhất,
    -- hạn xuất báo cáo lớp (progress.class_report_due_at).
    'labels', v_labels -> 'labels',
    'progress', v_labels -> 'progress',
    -- Luật R-DD-02: hai cột; ô của giáo viên quyết định trạng thái chính thức, cột vận hành chỉ để đối chiếu.
    'students', coalesce((
      select jsonb_agg(jsonb_build_object(
               'student_id', st2.id, 'student_code', st2.code, 'full_name', st2.full_name, 'is_trial', sa.is_trial,
               'enrollment_code', e.code, 'ops_status_code', sa.ops_status_code, 'ops_status_name', os.name,
               'teacher_status_code', sa.teacher_status_code, 'teacher_status_name', ts.name,
               'mismatch', sa.ops_status_code is not null and sa.teacher_status_code is not null and sa.ops_status_code <> sa.teacher_status_code,
               -- BUOI-02 (canvas 9933): cột «Giờ trừ» = giờ đã trừ của em cho buổi này (dòng TRU_BUOI trong sổ giờ; rỗng khi buổi chưa Done hoặc không trừ giờ).
               'hours_deducted', (select -sum(hl.hours) from app.hour_ledger hl where hl.session_id = s.id and hl.enrollment_id = sa.enrollment_id and hl.entry_type = 'TRU_BUOI'))
             order by st2.full_name, st2.id)
        from app.session_attendance sa
        join app.student st2 on st2.id = sa.student_id
        left join app.enrollment e on e.id = sa.enrollment_id
        left join app.catalog_item os on os.catalog_code = sa.ops_status_catalog and os.code = sa.ops_status_code
        left join app.catalog_item ts on ts.catalog_code = sa.teacher_status_catalog and ts.code = sa.teacher_status_code
       where sa.session_id = s.id and sa.is_active), '[]'::jsonb),
    -- Luật R-GIO-02: em không vào danh sách kèm lý do (chưa tới ngày vào lớp, bảo lưu, kết thúc, hết giờ).
    'excluded', coalesce((
      select jsonb_agg(jsonb_build_object('student_id', st2.id, 'student_code', st2.code, 'full_name', st2.full_name, 'reason_code', sa.excluded_reason)
             order by st2.full_name, st2.id)
        from app.session_attendance sa join app.student st2 on st2.id = sa.student_id
       where sa.session_id = s.id and not sa.is_active and sa.excluded_reason is not null), '[]'::jsonb),
    'reviews', coalesce((
      select jsonb_agg(jsonb_build_object('student_id', st2.id, 'full_name', st2.full_name, 'comment', rv.teacher_comment, 'teacher_status_code', sa.teacher_status_code)
             order by st2.full_name, st2.id)
        from app.session_attendance sa
        join app.student st2 on st2.id = sa.student_id
        left join app.session_student_review rv on rv.attendance_id = sa.id
       where sa.session_id = s.id and sa.is_active), '[]'::jsonb));
end;
$$;
