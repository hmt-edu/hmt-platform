-- Migration 943 (lỗi Soi UX 22/12 dao-tao.csv LOP-02 Huỷ lớp; Chat chọn hướng B lúc 14:00).
-- Lỗi: huỷ lớp làm mọi buổi chưa Done thành «Huỷ · Được tạo lại» (HUY_KHONG_PHI, R-BUOI-06: trung tâm huỷ, xếp buổi bù), trong khi lớp đã huỷ
-- thì không buổi nào được tạo lại.
-- Hướng B: giữ mã HUY_KHONG_PHI cho mọi logic (không tính phí, đếm là buổi huỷ; khoảng 22 file mig liệt kê cặp mã huỷ nên không thêm mã mới),
-- thêm cờ class_session.cancelled_with_class:
--   (1) cột cờ + dữ liệu cũ: buổi HUY_KHONG_PHI của lớp đang Huỷ;
--   (2) app.transition_class (bản mig 689): huỷ lớp bật cờ; huỷ lớp bắt buộc lý do (HMT_LOP_CAN_LY_DO);
--   (3) app.session_status_display_name: tên hiện «Huỷ · Theo lớp» khi có cờ; app.session_list (bản mig 865), app.session_record (bản mig 751) dùng tên này
--       và trả thêm cancelled_with_class;
--   (4) app.class_cancel_preview(lớp): số buổi sắp huỷ, số học sinh đang xếp lớp, để hộp Huỷ lớp nêu hậu quả.
-- Không đổi: Group By theo tình trạng (app.session_group_counts) vẫn gom theo mã; cổng Giáo viên chỉ hiện «Huỷ» (bỏ sub-stage, Chat 08/12).
-- Chỉ mục: không thêm (cờ chỉ đọc kèm dòng đã lọc theo chỉ mục cũ).

select set_config('hmt.migration', 'on', false);

-- (1) Cột cờ.
alter table app.class_session add column cancelled_with_class boolean not null default false;
comment on column app.class_session.cancelled_with_class is 'Buổi bị huỷ vì cả lớp bị huỷ (mig 943): không tạo lại. Trạng thái vẫn HUY_KHONG_PHI.';
-- Dữ liệu cũ: buổi Huỷ không tính phí của lớp đang Huỷ (đã huỷ theo lớp trước mig này). Buổi huỷ lẻ trước khi huỷ lớp cũng bị gắn: không
-- phân biệt được bằng dữ liệu, chấp nhận (lớp đã huỷ thì không còn buổi nào được tạo lại).
update app.class_session s set cancelled_with_class = true
  from app.class c
 where c.id = s.class_id and c.status_code = 'HUY' and s.status_code = 'HUY_KHONG_PHI';

-- (3) Tên tình trạng hiện ra: buổi huỷ theo lớp thì «Huỷ · Theo lớp», còn lại tên danh mục.
create or replace function app.session_status_display_name(p_catalog_name text, p_cancelled_with_class boolean)
returns text
language sql
immutable
set search_path = ''
as $$
  select case when p_cancelled_with_class then 'Huỷ · Theo lớp' else p_catalog_name end
$$;

-- (4) Xem trước hậu quả huỷ lớp. Ai gọi: người có quyền Lớp · Xem ở cơ sở của lớp. Kết quả {sessions, students}.
create or replace function app.class_cancel_preview(p_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  c app.class;
begin
  select * into c from app.class where id = p_id;
  if c.id is null then
    perform app.raise_error('HMT_KHONG_TIM_THAY', 'Không tìm thấy lớp.');
  end if;
  perform app.assert_can('CLASS', 'XEM', c.branch_id);
  return jsonb_build_object(
    'sessions', (select count(*) from app.class_session s where s.class_id = p_id and s.status_code in ('NHAP', 'DA_CHOT')),
    'students', (select count(distinct ec.enrollment_id) from app.enrollment_class ec where ec.class_id = p_id and ec.end_date is null));
end;
$$;

-- (2)
create or replace function app.transition_class(p_id uuid, p_to text, p_note text default null)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  c app.class;
  v_event text;
  v_created integer := 0;
  v_names text[];
begin
  select * into c from app.class where id = p_id for update;
  if c.id is null then
    perform app.raise_error('HMT_KHONG_TIM_THAY', 'Không tìm thấy lớp.');
  end if;
  -- Luật R-LOP-01: đường đi hợp lệ.
  if not ((c.status_code = 'NHAP' and p_to in ('DA_TRINH', 'HUY'))
       or (c.status_code = 'DA_TRINH' and p_to in ('DA_XAC_NHAN', 'TU_CHOI', 'NHAP', 'HUY'))
       or (c.status_code = 'DA_XAC_NHAN' and p_to in ('DA_DUYET', 'TU_CHOI', 'NHAP', 'HUY'))
       or (c.status_code = 'DA_DUYET' and p_to in ('DA_DONG', 'HUY'))
       or (c.status_code = 'TU_CHOI' and p_to in ('NHAP', 'HUY'))) then
    perform app.raise_error('HMT_LOP_CHUYEN_SAI', format('Lớp đang ở "%s" không chuyển được sang "%s".',
      (select name from app.catalog_item where catalog_code = 'CLASS_STATUS' and code = c.status_code),
      (select name from app.catalog_item where catalog_code = 'CLASS_STATUS' and code = p_to)));
  end if;

  -- Quyền theo từng đường đi (R-LOP-02).
  if p_to = 'DA_TRINH' or (c.status_code = 'TU_CHOI' and p_to = 'NHAP') or (c.status_code = 'NHAP' and p_to = 'HUY') then
    perform app.assert_can('CLASS', 'SUA', c.branch_id);
  elsif p_to = 'NHAP' then
    -- Đưa về Nháp từ Đã trình, Đã xác nhận: người trình hoặc quản lý cơ sở đều bấm được.
    if c.submitted_by is distinct from auth.uid() then
      perform app.assert_can('CLASS', 'DUYET', c.branch_id);
    else
      perform app.assert_can('CLASS', 'SUA', c.branch_id);
    end if;
  elsif p_to = 'HUY' then
    perform app.assert_can('CLASS', 'HUY', c.branch_id);
  else
    perform app.assert_can('CLASS', 'DUYET', c.branch_id);
  end if;

  -- Luật R-LOP-03: trình lớp bắt buộc có thời khoá biểu.
  if p_to = 'DA_TRINH' and not exists (select from app.class_slot where class_id = p_id and is_active) then
    perform app.raise_error('HMT_LOP_THIEU_THOI_KHOA_BIEU', 'Trình lớp cần có thời khoá biểu (ít nhất một khung giờ).');
  end if;
  -- Luật R-LOP-07: trình lớp chung phải có khung chương trình (sau tham số, xem app.assert_class_curriculum).
  if p_to = 'DA_TRINH' then
    perform app.assert_class_curriculum(p_id);
  end if;
  -- Từ chối bắt buộc nêu lý do.
  if p_to = 'TU_CHOI' and btrim(coalesce(p_note, '')) = '' then
    perform app.raise_error('HMT_LOP_CAN_LY_DO', 'Từ chối lớp cần ghi lý do.');
  end if;
  -- Luật mig 943 (Soi UX 22/12): huỷ lớp không hoàn tác được, bắt buộc nêu lý do.
  if p_to = 'HUY' and btrim(coalesce(p_note, '')) = '' then
    perform app.raise_error('HMT_LOP_CAN_LY_DO', 'Huỷ lớp cần ghi lý do.');
  end if;
  -- Luật R-LOP-04: đóng lớp bị chặn nếu còn học sinh còn giờ (liệt kê tên).
  if p_to = 'DA_DONG' then
    v_names := app.class_students_with_hours(p_id);
    if coalesce(array_length(v_names, 1), 0) > 0 then
      perform app.raise_error('HMT_LOP_CON_HOC_SINH_CON_GIO', 'Không đóng được lớp, còn học sinh còn giờ: ' || array_to_string(v_names, ', ') || '.');
    end if;
  end if;
  -- Luật R-LOP-04: huỷ lớp bị chặn nếu đã có buổi Done.
  if p_to = 'HUY' and exists (select from app.class_session where class_id = p_id and status_code = 'DONE') then
    perform app.raise_error('HMT_LOP_DA_CO_BUOI_DONE', 'Không huỷ được lớp đã có buổi Done.');
  end if;

  update app.class set status_code = p_to,
         submitted_by = case when p_to = 'DA_TRINH' then auth.uid() when p_to = 'NHAP' then null else submitted_by end
   where id = p_id;

  -- Luật R-LOP-03: duyệt xong thì tự sinh buổi từ thời khoá biểu.
  if p_to = 'DA_DUYET' then
    v_created := app.generate_class_sessions(p_id, c.start_date);
  end if;
  -- Huỷ lớp: các buổi chưa Done chuyển Huỷ không tính phí, đánh dấu «huỷ theo lớp» (mig 943: không tạo lại, nhãn «Huỷ · Theo lớp»).
  if p_to = 'HUY' then
    update app.class_session set status_code = 'HUY_KHONG_PHI', cancelled_with_class = true
     where class_id = p_id and status_code in ('NHAP', 'DA_CHOT');
  end if;

  v_event := case p_to when 'DA_TRINH' then 'TRINH' when 'DA_XAC_NHAN' then 'XAC_NHAN' when 'DA_DUYET' then 'DUYET'
                       when 'TU_CHOI' then 'TU_CHOI' when 'NHAP' then 'VE_NHAP' when 'DA_DONG' then 'DONG' else 'HUY' end;
  perform app.class_add_event(p_id, v_event, c.status_code, p_to, p_note);
  return jsonb_build_object('to', p_to, 'sessions_created', v_created,
                            'warnings', case when p_to = 'DA_DUYET' then app.class_clash_warnings(p_id) else '[]'::jsonb end);
end;
$$;

-- (3) Danh sách buổi BUOI-01 (bản mig 865, thành viên nhiều cơ sở), chỉ đổi tên tình trạng và thêm cờ.
CREATE OR REPLACE FUNCTION app.session_list(p_filters jsonb DEFAULT '{}'::jsonb, p_sort text DEFAULT 'time_asc'::text, p_limit integer DEFAULT NULL::integer, p_offset integer DEFAULT 0)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_scope text := app.session_read_scope();
  v_my_branch uuid := app.current_branch_id();
  v_my_branches uuid[] := (select app.my_branch_ids());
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
       and (v_scope = 'TOAN_HE_THONG' or (cardinality(v_my_branches) = 1 and s.branch_id = v_my_branches[1] or cardinality(v_my_branches) > 1 and s.branch_id = any (v_my_branches)))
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
                      'status_code', p.status_code, 'status_name', app.session_status_display_name(st.name, p.cancelled_with_class),
                      -- Mig 943: buổi huỷ theo lớp (không tạo lại).
                      'cancelled_with_class', p.cancelled_with_class,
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
$function$;

-- (3) Bản ghi buổi BUOI-02 (bản mig 751), chỉ đổi tên tình trạng và thêm cờ.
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
           'id', s.id, 'status_code', s.status_code, 'status_name', app.session_status_display_name(st.name, s.cancelled_with_class),
           'cancelled_with_class', s.cancelled_with_class, 'type_code', s.type_code, 'type_name', ty.name, 'session_no', s.session_no,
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

revoke execute on function app.session_status_display_name(text, boolean), app.class_cancel_preview(uuid) from public, anon;
grant execute on function app.class_cancel_preview(uuid) to authenticated;

select set_config('hmt.migration', '', false);
