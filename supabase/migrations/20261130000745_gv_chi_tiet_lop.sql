-- Migration 745 (Code A, 30/11/2026, thẻ A-30-15): hàm đọc cho Chi tiết lớp của cổng Giáo viên (BA Cổng Giáo viên 29/11 mục 8).
-- MỘT nơi định nghĩa số liệu: app.session_student_facts và app.session_review_facts nhận DANH SÁCH BUỔI, trả dòng thô; nơi gọi tự gộp
-- (cộng tử, mẫu rồi mới chia). Công thức giống migration 738 (báo cáo «Lớp học», «Học sinh»); báo cáo sẽ chuyển sang gọi hai hàm này ở PR sau.
-- Luật: R-GV-26 (chuyên cần), R-GV-12 (BTVN), R-GV-01..04 (nhận xét), R-GV-08, R-GV-09, R-GV-13 (quyền, dữ liệu giáo viên được xem),
-- R-GV-22 (lời nhắn đã gửi theo cờ Đã xuất phiếu).
-- Phạm vi buổi của hồ sơ lớp: buổi Đã chốt hoặc Done của lớp (mọi giáo viên), ngày ≤ hôm nay, lọc thêm theo khoảng ngày nếu có.

-- ---------------------------------------------------------------------------
-- 1. Hai tham số mũi tên xu hướng (QT-09, nhóm «SLA giáo viên», ghi đè theo cơ sở). Tách khỏi teacher_attention_review_drop.
-- ---------------------------------------------------------------------------
select set_config('hmt.migration', 'on', false);
insert into app.setting_def (key, name, value_type, unit, min_value, max_value, value, allow_branch_override, module, legacy_ref, description)
values
  ('teacher_trend_review_window', 'Xu hướng nhận xét: số buổi so sánh', 'INT', 'buổi', 1, 12, '4', true, 'SLA_GIAO_VIEN', null,
   'Ở Chi tiết lớp của giáo viên: điểm nhận xét buổi gần nhất được so với trung bình của bấy nhiêu buổi có nhận xét ngay trước đó.'),
  ('teacher_trend_review_delta', 'Xu hướng nhận xét: mức chênh để hiện tăng hoặc giảm', 'NUMERIC', 'mức', 0.1, 4, '0.5', true, 'SLA_GIAO_VIEN', null,
   'Chênh lệch từ mức này trở lên thì mũi tên hiện tăng hoặc giảm, nhỏ hơn thì hiện đi ngang.')
on conflict (key) do nothing;
select set_config('hmt.migration', '', false);

-- ---------------------------------------------------------------------------
-- 2. Hai hàm số liệu thô (nội bộ, không cấp cho người dùng; hàm gọi phải tự kiểm quyền).
-- ---------------------------------------------------------------------------
-- Mỗi (buổi, em còn trong danh sách buổi). marked, present: chuyên cần (R-GV-26), học thử luôn false.
-- homework_status, homework_score: bài GIAO ở buổi này (R-GV-12); null nếu chưa có kết quả. Em đã bị loại khỏi danh sách buổi không có dòng.
create or replace function app.session_student_facts(p_session_ids uuid[])
returns table (session_id uuid, student_id uuid, is_trial boolean, marked boolean, present boolean, homework_status text, homework_score numeric)
language sql
stable
security definer
set search_path = ''
as $$
  select sa.session_id, sa.student_id, sa.is_trial,
         not sa.is_trial and sa.teacher_status_code is not null,
         not sa.is_trial and coalesce(sa.teacher_status_code in ('CO_MAT', 'DI_MUON'), false),
         h.status_code, h.score::numeric
    from app.session_attendance sa
    left join app.homework_result h on h.session_id = sa.session_id and h.student_id = sa.student_id
   where sa.session_id = any (p_session_ids) and sa.is_active;
$$;

-- Mỗi ô điểm nhận xét được tính: ô Đã đánh giá, tiêu chí đang bật, em còn trong danh sách và đang có mặt (R-GV-04).
create or replace function app.session_review_facts(p_session_ids uuid[])
returns table (session_id uuid, student_id uuid, group_code text, score numeric)
language sql
stable
security definer
set search_path = ''
as $$
  select rc.session_id, sa.student_id, rc.group_code, sc.score::numeric
    from app.session_review_criterion rc
    join app.session_review_score sc on sc.session_criterion_id = rc.id and sc.state = 'DA_DANH_GIA'
    join app.session_attendance sa on sa.id = sc.attendance_id and sa.is_active and sa.teacher_status_code in ('CO_MAT', 'DI_MUON')
   where rc.session_id = any (p_session_ids) and rc.enabled;
$$;
revoke execute on function app.session_student_facts(uuid[]) from public, anon, authenticated;
revoke execute on function app.session_review_facts(uuid[]) from public, anon, authenticated;

-- Quyền chung của hồ sơ lớp (như app.teacher_class_overview). Lớp không tồn tại và lớp của người khác trả cùng một lỗi.
create or replace function app.assert_teacher_class_access(p_class_id uuid)
returns void
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  if app.permission_scope('CLASS', 'XEM') is null
     or not exists (select from app.class c where c.id = p_class_id)
     or not app.is_assigned_to_class(p_class_id) then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền xem lớp này hoặc lớp không tồn tại.');
  end if;
end;
$$;

-- Buổi thuộc phạm vi hồ sơ lớp.
create or replace function app.teacher_class_scope_sessions(p_class_id uuid, p_from date default null, p_to date default null)
returns uuid[]
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce(array_agg(s.id), '{}')
    from app.class_session s
   where s.class_id = p_class_id and s.status_code in ('DA_CHOT', 'DONE')
     and (p_from is null or s.session_date >= p_from)
     and s.session_date <= least(coalesce(p_to, (now() at time zone 'Asia/Ho_Chi_Minh')::date), (now() at time zone 'Asia/Ho_Chi_Minh')::date);
$$;
revoke execute on function app.assert_teacher_class_access(uuid) from public, anon, authenticated;
revoke execute on function app.teacher_class_scope_sessions(uuid, date, date) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- 3. app.teacher_class_student_stats(lớp, từ ngày, đến ngày)
-- → {class{attendance{present,total,rate}, homework{required,done,rate,avg_score}, review_avg},
--    rows[{student_id, attendance, homework, review_avg, trend ('TANG'|'GIAM'|'NGANG'|null), attention[{code,text}]}]}.
-- rows: em đang xếp lớp. Số cả lớp (class) cùng công thức, tính trên mọi dòng của các buổi trong phạm vi, kể cả em đã rời lớp.
-- trend so các buổi trong phạm vi lọc. attention như «Học sinh cần chú ý», tính đến hôm nay (không theo khoảng lọc).
-- ---------------------------------------------------------------------------
create or replace function app.teacher_class_student_stats(p_class_id uuid, p_from date default null, p_to date default null)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_ids uuid[];
  v_branch uuid;
  v_window integer;
  v_delta numeric;
begin
  perform app.assert_teacher_class_access(p_class_id);
  v_ids := app.teacher_class_scope_sessions(p_class_id, p_from, p_to);
  v_branch := (select c.branch_id from app.class c where c.id = p_class_id);
  v_window := app.get_setting_int('teacher_trend_review_window', v_branch)::integer;
  v_delta := app.get_setting_numeric('teacher_trend_review_delta', v_branch);
  return (
    with f as materialized (select * from app.session_student_facts(v_ids)),
    v as materialized (select * from app.session_review_facts(v_ids)),
    roster as (
      select distinct e.student_id from app.enrollment_class ec join app.enrollment e on e.id = ec.enrollment_id
       where ec.class_id = p_class_id and ec.end_date is null
    ), agg as (
      -- grouping sets: một dòng cho từng em và một dòng cả lớp, để hai bên không lệch công thức.
      select f.student_id, grouping(f.student_id) = 1 as is_class,
             count(*) filter (where f.present) as present,
             count(*) filter (where f.marked) as marked,
             count(*) filter (where f.homework_status in ('DA_CHAM', 'LAM_CHUA_XONG', 'KHONG_LAM')) as required,
             count(*) filter (where f.homework_status in ('DA_CHAM', 'LAM_CHUA_XONG')) as done,
             avg(f.homework_score) filter (where f.homework_status in ('DA_CHAM', 'LAM_CHUA_XONG')) as hw_avg
        from f group by grouping sets ((f.student_id), ())
    ), per as (
      select v.student_id, v.session_id, avg(v.score) as avg_score from v group by v.student_id, v.session_id
    ), ranked as (
      select per.student_id, per.avg_score,
             row_number() over (partition by per.student_id order by s.session_date desc, s.start_time desc, s.id) as rn
        from per join app.class_session s on s.id = per.session_id
    ), tr as (
      select r.student_id,
             max(r.avg_score) filter (where r.rn = 1) - avg(r.avg_score) filter (where r.rn > 1) as diff
        from ranked r where r.rn <= v_window + 1 group by r.student_id
    ), line as (
      select k.student_id, k.is_class,
             jsonb_build_object('present', coalesce(a.present, 0), 'total', coalesce(a.marked, 0),
                                'rate', round(100.0 * a.present / nullif(a.marked, 0), 1)) as attendance, -- allow-number: phần trăm
             jsonb_build_object('required', coalesce(a.required, 0), 'done', coalesce(a.done, 0),
                                'rate', round(100.0 * a.done / nullif(a.required, 0), 1), -- allow-number: phần trăm
                                'avg_score', round(a.hw_avg, 2)) as homework -- allow-number: làm tròn 2 chữ số thập phân của điểm
        from (select roster.student_id, false as is_class from roster union all select null, true) k
        left join agg a on a.is_class = k.is_class and a.student_id is not distinct from k.student_id
    )
    select jsonb_build_object(
      'class', (select jsonb_build_object('attendance', l.attendance, 'homework', l.homework,
                         'review_avg', (select round(avg(v.score), 2) from v)) -- allow-number: làm tròn điểm
                  from line l where l.is_class),
      'rows', coalesce((select jsonb_agg(jsonb_build_object(
                  'student_id', l.student_id, 'attendance', l.attendance, 'homework', l.homework,
                  'review_avg', (select round(avg(v.score), 2) from v where v.student_id = l.student_id), -- allow-number: làm tròn điểm
                  'trend', (select case when t.diff is null then null when t.diff >= v_delta then 'TANG'
                                        when t.diff <= -v_delta then 'GIAM' else 'NGANG' end
                              from tr t where t.student_id = l.student_id),
                  'attention', app.student_attention(l.student_id, p_class_id))
                  order by st.full_name, st.id)
                from line l join app.student st on st.id = l.student_id where not l.is_class), '[]'::jsonb)));
end;
$$;

-- ---------------------------------------------------------------------------
-- 4. app.teacher_class_homework(lớp, số dòng, bỏ qua, từ ngày, đến ngày): từng buổi GIAO bài, mới trước.
-- → {total, rows[{session_id, session_no, session_date, homework_text, required, done, rate, avg_score, late_pending}]}.
-- «Buổi có bài»: có nội dung BTVN hoặc đã có kết quả. late_pending: bài Nộp sau chưa cập nhật (R-GV-12).
-- ---------------------------------------------------------------------------
create or replace function app.teacher_class_homework(p_class_id uuid, p_limit integer default null, p_offset integer default 0,
                                                      p_from date default null, p_to date default null)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_limit integer;
  v_ids uuid[];
begin
  perform app.assert_teacher_class_access(p_class_id);
  v_limit := least(greatest(coalesce(p_limit, app.get_setting_int('list_page_size_default')), 1), app.get_setting_int('list_page_size_max'));
  v_ids := app.teacher_class_scope_sessions(p_class_id, p_from, p_to);
  return (
    with f as materialized (select * from app.session_student_facts(v_ids)),
    hw as (
      select s.id, s.session_no, s.session_date, s.start_time, nullif(btrim(sc.homework_text), '') as homework_text
        from app.class_session s
        left join app.session_content sc on sc.session_id = s.id
       where s.id = any (v_ids)
         and (nullif(btrim(sc.homework_text), '') is not null
              or exists (select from f where f.session_id = s.id and f.homework_status is not null))
    ), page as (
      select * from hw order by hw.session_date desc, hw.start_time desc, hw.id
       limit v_limit offset greatest(coalesce(p_offset, 0), 0)
    ), agg as (
      select f.session_id,
             count(*) filter (where f.homework_status in ('DA_CHAM', 'LAM_CHUA_XONG', 'KHONG_LAM')) as required,
             count(*) filter (where f.homework_status in ('DA_CHAM', 'LAM_CHUA_XONG')) as done,
             avg(f.homework_score) filter (where f.homework_status in ('DA_CHAM', 'LAM_CHUA_XONG')) as avg_score,
             count(*) filter (where f.homework_status = 'NOP_SAU') as late_pending
        from f group by f.session_id
    )
    select jsonb_build_object(
      'total', (select count(*) from hw),
      'rows', coalesce((select jsonb_agg(jsonb_build_object(
                  'session_id', p.id, 'session_no', p.session_no, 'session_date', p.session_date, 'homework_text', p.homework_text,
                  'required', coalesce(a.required, 0), 'done', coalesce(a.done, 0),
                  'rate', round(100.0 * a.done / nullif(a.required, 0), 1), -- allow-number: phần trăm
                  'avg_score', round(a.avg_score, 2), -- allow-number: làm tròn 2 chữ số thập phân của điểm
                  'late_pending', coalesce(a.late_pending, 0))
                  order by p.session_date desc, p.start_time desc, p.id)
                from page p left join agg a on a.session_id = p.id), '[]'::jsonb)));
end;
$$;

-- ---------------------------------------------------------------------------
-- 5. app.teacher_class_review_trend(lớp, số buổi, từ ngày, đến ngày): đường điểm 3 nhóm của cả lớp, các buổi gần nhất, cũ trước.
-- → {rows[{session_id, session_no, session_date, THAI_DO, TIEP_THU, VAN_DUNG}]}. Buổi chưa có điểm: ba giá trị null.
-- ---------------------------------------------------------------------------
create or replace function app.teacher_class_review_trend(p_class_id uuid, p_limit integer default null, p_from date default null, p_to date default null)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_limit integer;
  v_ids uuid[];
begin
  perform app.assert_teacher_class_access(p_class_id);
  v_limit := least(greatest(coalesce(p_limit, app.get_setting_int('list_page_size_default')), 1), app.get_setting_int('list_page_size_max'));
  v_ids := app.teacher_class_scope_sessions(p_class_id, p_from, p_to);
  return (
    with page as (
      select s.id, s.session_no, s.session_date, s.start_time from app.class_session s
       where s.id = any (v_ids) order by s.session_date desc, s.start_time desc, s.id limit v_limit
    ), g as (
      select v.session_id, v.group_code, round(avg(v.score), 2) as avg_score -- allow-number: làm tròn điểm
        from app.session_review_facts((select coalesce(array_agg(page.id), '{}') from page)) v
       group by v.session_id, v.group_code
    )
    select jsonb_build_object('rows', coalesce((select jsonb_agg(jsonb_build_object(
                  'session_id', p.id, 'session_no', p.session_no, 'session_date', p.session_date,
                  'THAI_DO', (select g.avg_score from g where g.session_id = p.id and g.group_code = 'THAI_DO'),
                  'TIEP_THU', (select g.avg_score from g where g.session_id = p.id and g.group_code = 'TIEP_THU'),
                  'VAN_DUNG', (select g.avg_score from g where g.session_id = p.id and g.group_code = 'VAN_DUNG'))
                  order by p.session_date, p.start_time, p.id) from page p), '[]'::jsonb)));
end;
$$;

-- ---------------------------------------------------------------------------
-- 6. app.teacher_my_classes(gồm lớp đã kết thúc, số dòng, bỏ qua): danh sách lớp của tôi.
-- → {total, rows[{class_id, class_code, subject_name, grade_name, branch_name, slots[{weekday,start_time,end_time}], done_sessions,
--    total_sessions, student_count, attendance{present,total,rate}, my_role, state}]}.
-- state: CHUA_KHAI_GIANG (chưa tới ngày khai giảng), DANG_HOC, DA_KET_THUC (lớp Đã đóng). Lớp Huỷ, Từ chối không hiện.
-- my_role: theo khung giờ đang dùng của lớp (giáo viên, trợ giảng); chỉ có ở từng buổi thì DAY_THAY hoặc TRO_GIANG theo cột của buổi.
-- ---------------------------------------------------------------------------
create or replace function app.teacher_my_classes(p_include_ended boolean default false, p_limit integer default null, p_offset integer default 0)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_uid uuid := (select auth.uid());
  v_limit integer;
  v_today date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
begin
  if app.permission_scope('CLASS', 'XEM') is null then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền xem lớp.');
  end if;
  v_limit := least(greatest(coalesce(p_limit, app.get_setting_int('list_page_size_default')), 1), app.get_setting_int('list_page_size_max'));
  return (
    with mine as (
      select sl.class_id from app.class_slot sl where sl.is_active and (sl.teacher_id = v_uid or sl.assistant_id = v_uid)
      union
      select s.class_id from app.class_session s where s.teacher_id = v_uid or s.assistant_id = v_uid
    ), k as (
      select c.*, case when c.status_code = 'DA_DONG' then 'DA_KET_THUC'
                       when c.start_date > v_today then 'CHUA_KHAI_GIANG' else 'DANG_HOC' end as state
        from mine join app.class c on c.id = mine.class_id
       where c.status_code not in ('HUY', 'TU_CHOI')
    ), f as (
      select * from k where coalesce(p_include_ended, false) or k.state <> 'DA_KET_THUC'
    ), page as (
      select * from f order by f.code, f.id limit v_limit offset greatest(coalesce(p_offset, 0), 0)
    )
    select jsonb_build_object(
      'total', (select count(*) from f),
      'rows', coalesce((select jsonb_agg(jsonb_build_object(
                  'class_id', p.id, 'class_code', p.code,
                  'subject_name', (select ci.name from app.catalog_item ci where ci.catalog_code = 'SUBJECT' and ci.code = p.subject_code),
                  'grade_name', (select ci.name from app.catalog_item ci where ci.catalog_code = 'GRADE' and ci.code = p.grade_code),
                  'branch_name', (select b.name from app.branch b where b.id = p.branch_id),
                  'slots', coalesce((select jsonb_agg(jsonb_build_object('weekday', sl.weekday, 'start_time', sl.start_time, 'end_time', sl.end_time)
                                       order by sl.weekday, sl.start_time)
                                       from app.class_slot sl where sl.class_id = p.id and sl.is_active), '[]'::jsonb),
                  'done_sessions', (select count(*) from app.class_session s where s.class_id = p.id and s.status_code = 'DONE'),
                  'total_sessions', p.total_sessions,
                  'student_count', (select count(distinct e.student_id) from app.enrollment_class ec
                                      join app.enrollment e on e.id = ec.enrollment_id where ec.class_id = p.id and ec.end_date is null),
                  'attendance', (select jsonb_build_object('present', count(*) filter (where x.present), 'total', count(*) filter (where x.marked),
                                   'rate', round(100.0 * count(*) filter (where x.present) / nullif(count(*) filter (where x.marked), 0), 1)) -- allow-number: phần trăm
                                   from app.session_student_facts(app.teacher_class_scope_sessions(p.id)) x),
                  'my_role', case
                     when exists (select from app.class_slot sl where sl.class_id = p.id and sl.is_active and sl.teacher_id = v_uid) then 'GIAO_VIEN'
                     when exists (select from app.class_slot sl where sl.class_id = p.id and sl.is_active and sl.assistant_id = v_uid) then 'TRO_GIANG'
                     when exists (select from app.class_session s where s.class_id = p.id and s.teacher_id = v_uid) then 'DAY_THAY'
                     else 'TRO_GIANG' end,
                  'state', p.state)
                  order by p.code, p.id) from page p), '[]'::jsonb)));
end;
$$;

revoke execute on function app.teacher_class_student_stats(uuid, date, date) from public, anon, authenticated;
grant execute on function app.teacher_class_student_stats(uuid, date, date) to authenticated;
revoke execute on function app.teacher_class_homework(uuid, integer, integer, date, date) from public, anon, authenticated;
grant execute on function app.teacher_class_homework(uuid, integer, integer, date, date) to authenticated;
revoke execute on function app.teacher_class_review_trend(uuid, integer, date, date) from public, anon, authenticated;
grant execute on function app.teacher_class_review_trend(uuid, integer, date, date) to authenticated;
revoke execute on function app.teacher_my_classes(boolean, integer, integer) from public, anon, authenticated;
grant execute on function app.teacher_my_classes(boolean, integer, integer) to authenticated;

-- ---------------------------------------------------------------------------
-- 7. app.teacher_class_overview: chỉ THÊM grade_name, branch_name, curriculum_ref vào «class».
-- 8. app.teacher_student_profile: mỗi buổi THÊM exported_at và parent_message (chỉ khi đã xuất phiếu, R-GV-22).
-- Thân hai hàm chép nguyên từ bản duy nhất (127, 137), khoá cũ giữ nguyên.
-- ---------------------------------------------------------------------------
create or replace function app.teacher_class_overview(p_class_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  c app.class;
  v_hours integer;
  v_result jsonb;
begin
  select * into c from app.class where id = p_class_id;
  -- Luật R-GV-08: chỉ lớp được phân công cho người gọi (lớp không tồn tại cũng trả cùng một lỗi, không lộ lớp của người khác).
  if c.id is null or app.permission_scope('CLASS', 'XEM') is null or not app.is_assigned_to_class(c.id) then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền xem lớp này hoặc lớp không tồn tại.');
  end if;
  v_hours := app.get_setting_int('teacher_session_complete_hours', c.branch_id)::integer;
  select jsonb_build_object(
    'class', jsonb_build_object(
      'id', c.id, 'code', c.code, 'total_sessions', c.total_sessions, 'curriculum_ref', c.curriculum_ref,
      'grade_name', (select ci.name from app.catalog_item ci where ci.catalog_code = 'GRADE' and ci.code = c.grade_code),
      'branch_name', (select b.name from app.branch b where b.id = c.branch_id),
      'subject_name', (select ci.name from app.catalog_item ci where ci.catalog_code = 'SUBJECT' and ci.code = c.subject_code),
      'class_type_name', (select ci.name from app.catalog_item ci where ci.catalog_code = 'CLASS_TYPE' and ci.code = c.class_type_code),
      'level_name', (select ci.name from app.catalog_item ci where ci.catalog_code = 'LEVEL' and ci.code = c.level_code)),
    -- Luật R-GV-13: chỉ tên giáo viên, trợ giảng, phòng; không có thông tin phụ huynh.
    'slots', coalesce((select jsonb_agg(jsonb_build_object(
                'weekday', sl.weekday, 'start_time', sl.start_time, 'end_time', sl.end_time,
                'room_name', (select r.name from app.room r where r.id = sl.room_id),
                'teacher_name', app.staff_display_name(sl.teacher_id), 'assistant_name', app.staff_display_name(sl.assistant_id))
                order by sl.weekday, sl.start_time)
                from app.class_slot sl where sl.class_id = c.id and sl.is_active), '[]'::jsonb),
    -- Luật R-GV-13: học sinh chỉ gồm tên, mã, điểm danh, điểm tiêu chí.
    'students', coalesce((select jsonb_agg(jsonb_build_object(
                'student_id', st.id, 'student_code', st.code, 'full_name', st.full_name,
                'attendance_marked', (select count(*) from app.session_attendance sa
                                       where sa.class_id = c.id and sa.student_id = st.id and sa.is_active and sa.teacher_status_code is not null),
                'attendance_present', (select count(*) from app.session_attendance sa
                                        where sa.class_id = c.id and sa.student_id = st.id and sa.is_active and sa.teacher_status_code in ('CO_MAT', 'DI_MUON')),
                -- Luật R-GV-02, R-GV-03, R-GV-04: chỉ điểm Đã đánh giá, tiêu chí đang bật, em có mặt; không làm tròn.
                'avg_score', (select avg(sc.score)::numeric
                                from app.session_review_score sc
                                join app.session_review_criterion rc on rc.id = sc.session_criterion_id
                                join app.session_attendance sa on sa.id = sc.attendance_id
                               where sa.class_id = c.id and sa.student_id = st.id and rc.enabled and sc.state = 'DA_DANH_GIA'
                                 and sa.is_active and sa.teacher_status_code in ('CO_MAT', 'DI_MUON')))
                order by st.full_name, st.id)
                from (select distinct e.student_id from app.enrollment_class ec join app.enrollment e on e.id = ec.enrollment_id
                       where ec.class_id = c.id and ec.end_date is null) x
                join app.student st on st.id = x.student_id), '[]'::jsonb),
    'sessions', coalesce((select jsonb_agg(jsonb_build_object(
                'id', y.id, 'session_no', y.session_no, 'session_date', y.session_date, 'start_time', y.start_time, 'end_time', y.end_time,
                'status_code', y.status_code, 'type_code', y.type_code,
                'type_name', (select ci.name from app.catalog_item ci where ci.catalog_code = 'SESSION_TYPE' and ci.code = y.type_code),
                'deadline_at', y.deadline_at,
                -- Buổi DONE: null (không dùng updated_at). Chỉ buổi chưa Done mà quá hạn mới có nhãn.
                'timeliness', case when y.status_code in ('NHAP', 'DA_CHOT') and y.deadline_at < now() then 'TRE_HAN' else null end,
                'homework_text', (select sc2.homework_text from app.session_content sc2 where sc2.session_id = y.id))
                order by y.session_date desc, y.start_time desc)
                from (select s.*, app.session_ends_at(s.id) + make_interval(hours => v_hours) as deadline_at
                        from app.class_session s where s.class_id = c.id and s.status_code <> 'DA_THAY'
                       order by s.session_date desc, s.start_time desc limit 100) y), '[]'::jsonb)) -- allow-number: tối đa 100 buổi hiện trên màn lớp (như hồ sơ lớp)
    into v_result;
  return v_result;
end;
$$;

create or replace function app.teacher_student_profile(p_class_id uuid, p_student_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  c app.class;
  st app.student;
begin
  select * into c from app.class where id = p_class_id;
  select * into st from app.student where id = p_student_id;
  -- Luật R-GV-08, R-GV-13: chỉ lớp được phân công cho người gọi, và em phải có mặt trong lớp đó.
  if c.id is null or st.id is null
     or app.permission_scope('CLASS', 'XEM') is null
     or not app.is_assigned_to_class(c.id)
     or not (exists (select from app.session_attendance sa where sa.class_id = c.id and sa.student_id = st.id)
             or exists (select from app.enrollment_class ec join app.enrollment e on e.id = ec.enrollment_id
                         where ec.class_id = c.id and e.student_id = st.id)) then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền xem học sinh này hoặc học sinh không thuộc lớp của bạn.');
  end if;
  return jsonb_build_object(
    -- Luật R-GV-13: chỉ tên, mã học sinh; không có số điện thoại, học phí, phụ huynh.
    'student', jsonb_build_object('id', st.id, 'code', st.code, 'full_name', st.full_name),
    'class', jsonb_build_object('id', c.id, 'code', c.code,
              'subject_name', (select ci.name from app.catalog_item ci where ci.catalog_code = 'SUBJECT' and ci.code = c.subject_code)),
    'branch_name', (select b.name from app.branch b where b.id = c.branch_id),
    'summary', jsonb_build_object(
      'marked', (select count(*) from app.session_attendance sa
                  where sa.class_id = c.id and sa.student_id = st.id and sa.is_active and sa.teacher_status_code is not null),
      'present', (select count(*) from app.session_attendance sa
                   where sa.class_id = c.id and sa.student_id = st.id and sa.is_active and sa.teacher_status_code in ('CO_MAT', 'DI_MUON')),
      -- Luật R-GV-04: chỉ điểm Đã đánh giá, tiêu chí đang bật, em có mặt; không làm tròn.
      'avg_score', (select avg(sc.score)::numeric
                      from app.session_review_score sc
                      join app.session_review_criterion rc on rc.id = sc.session_criterion_id
                      join app.session_attendance sa on sa.id = sc.attendance_id
                     where sa.class_id = c.id and sa.student_id = st.id and rc.enabled and sc.state = 'DA_DANH_GIA'
                       and sa.is_active and sa.teacher_status_code in ('CO_MAT', 'DI_MUON'))),
    'sessions', coalesce((
      select jsonb_agg(row_json order by session_date desc, start_time desc)
        from (
          select s.session_date, s.start_time,
                 jsonb_build_object(
                   'session_id', s.id, 'session_no', s.session_no, 'session_date', s.session_date, 'status_code', s.status_code,
                   'attendance_code', sa.teacher_status_code,
                   'attendance_name', (select ci.name from app.catalog_item ci
                                        where ci.catalog_code = 'ATTENDANCE_STATUS' and ci.code = sa.teacher_status_code),
                   -- Chỉ em có mặt mới có điểm tiêu chí (R-GV-04): em vắng không chấm.
                   'criteria', case when sa.teacher_status_code in ('CO_MAT', 'DI_MUON') then coalesce((
                                 select jsonb_agg(jsonb_build_object('name', rc.name, 'state', sc.state, 'score', sc.score) order by rc.sort_order, rc.id)
                                   from app.session_review_criterion rc
                                   left join app.session_review_score sc on sc.session_criterion_id = rc.id and sc.attendance_id = sa.id
                                  where rc.session_id = s.id and rc.enabled), '[]'::jsonb)
                                else '[]'::jsonb end,
                   -- Luật R-GV-22: «lời nhắn đã gửi» chỉ khi em đã được xuất phiếu. Cờ không chụp nội dung nên đây là bản hiện tại.
                   'exported_at', (select r.exported_at from app.session_student_review r where r.attendance_id = sa.id and r.exported),
                   'parent_message', (select r.teacher_comment from app.session_student_review r where r.attendance_id = sa.id and r.exported),
                   -- Luật R-GV-11: trạng thái BTVN của bài giao ở buổi này (có thể chưa chấm).
                   'homework', (select jsonb_build_object('status_code', hr.status_code, 'score', hr.score,
                                  'status_name', (select ci.name from app.catalog_item ci
                                                   where ci.catalog_code = 'HOMEWORK_STATUS' and ci.code = hr.status_code))
                                  from app.homework_result hr where hr.session_id = s.id and hr.student_id = st.id)
                 ) as row_json
            from app.session_attendance sa
            join app.class_session s on s.id = sa.session_id
           where sa.class_id = c.id and sa.student_id = st.id and sa.is_active
             and s.status_code not in ('HUY_CO_PHI', 'HUY_KHONG_PHI', 'DA_THAY')
           order by s.session_date desc, s.start_time desc
           limit 50 -- allow-number: trần số buổi hiện trên một trang hồ sơ (hiển thị, không phải luật nghiệp vụ)
        ) x), '[]'::jsonb));
end;
$$;
