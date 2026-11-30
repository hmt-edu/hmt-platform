-- Migration 756 (Code D, 30/11/2026, thẻ D-30-14; Chat cấp số): app.teacher_student_dashboard, số liệu cho Hồ sơ học sinh của cổng Giáo viên (GV2-05).
-- Chỉ đọc, không đổi bảng, không đổi hàm có sẵn. Số liệu do máy chủ tính, giao diện chỉ đặt chữ.
-- Luật: R-GV-26 (chuyên cần), R-GV-12 (BTVN), R-GV-01..04 (nhận xét; em vắng không có điểm), R-V2-20 (điểm kiểm tra tổng hoặc 3 nhóm),
-- R-GV-08, R-GV-09 (chỉ lớp được phân công), R-GV-13 (không số điện thoại, học phí, phụ huynh; 30/11: thấy thứ hạng trong lớp mình, không thấy tên em khác),
-- R-GV-22 (lời nhắn đã gửi theo cờ Đã xuất phiếu).
-- CỐ Ý KHÔNG TRẢ ghi chú và lý do liên hệ của Vận hành (ops_note, contact_reason_code): R-DD-05, R-GV-13.
-- Dùng chung app.session_student_facts, app.session_review_facts, app.teacher_class_scope_sessions (migration 745): buổi Đã chốt hoặc Done, ngày ≤ hôm nay.
-- Ba số tổng (chuyên cần, BTVN, điểm nhận xét TB của em và cả lớp) vẫn lấy ở app.teacher_class_student_stats, không định nghĩa lại ở đây.

-- app.teacher_student_dashboard(lớp, học sinh, từ ngày, đến ngày) → {
--   attendance_counts {<mã trạng thái>: {count, session_nos[]}}  (dòng đã điểm danh, không tính học thử; trong khoảng lọc)
--   absent_streak {count, session_nos[]}   chuỗi buổi vắng liền nhau tính đến buổi đã điểm danh gần nhất, KHÔNG theo khoảng lọc
--   review_change {diff, window}           buổi có nhận xét gần nhất trừ TB các buổi có nhận xét ngay trước đó; diff null nếu chưa đủ
--   sessions[]  cũ trước: {session_id, session_no, session_date, attendance_code, attendance_name,
--                          class_attendance{present,total,rate}, groups{own{THAI_DO,TIEP_THU,VAN_DUNG}, class{...}},
--                          homework{status_code,status_name,score,class_avg}}
--   criteria[]  {group_code, name, sort_order, own_avg, class_avg}
--   exams {summary{count, avg, class_avg, max_score}, distribution{session_id, graded_count, own_bin, bins[]}|null,
--          rows[] cũ trước {session_id, session_no, session_date, scope_text, max_score, entry_mode, max_memory, max_understand, max_apply,
--                           score{total,memory,understand,apply}|null, class_avg, diff, rank, graded_count, comment, attendance_code}}
--   messages[]  mới trước: {session_id, session_no, session_date, exported_at, exported_by_name, is_substitute, parent_message}
-- }
-- Cấu trúc: hàm gọi được là app.teacher_student_dashboard (kiểm quyền); mỗi nhóm số liệu một hàm nội bộ, KHÔNG cấp cho người dùng
-- (không tự kiểm quyền). Tham số p_ids là danh sách buổi đã lọc phạm vi.

-- Đếm theo trạng thái điểm danh của em (dòng đã điểm danh, còn trong danh sách; không tính học thử, R-GV-26) →
-- {<mã trạng thái>: {count, session_nos[] cũ trước}}.
create or replace function app.student_attendance_counts(p_student_id uuid, p_ids uuid[])
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  with c as (
    select sa.teacher_status_code as code, count(*) as n,
           coalesce(jsonb_agg(s.session_no order by s.session_date, s.start_time) filter (where s.session_no is not null), '[]'::jsonb) as nos
      from app.class_session s
      join app.session_attendance sa on sa.session_id = s.id and sa.student_id = p_student_id and sa.is_active
     where s.id = any (p_ids) and sa.teacher_status_code is not null and not sa.is_trial
     group by sa.teacher_status_code
  )
  select coalesce(jsonb_object_agg(c.code, jsonb_build_object('count', c.n, 'session_nos', c.nos)), '{}'::jsonb) from c;
$$;

-- Vắng liên tiếp: đi từ buổi đã điểm danh gần nhất lùi về, dừng ở buổi đầu tiên không vắng. Vắng có phép và không phép đều là vắng.
-- → {count, session_nos[] cũ trước}.
create or replace function app.student_absent_streak(p_student_id uuid, p_ids uuid[])
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  with marked as (
    select s.session_no, s.session_date, s.start_time,
           sa.teacher_status_code in ('VANG_CO_PHEP', 'VANG_KHONG_PHEP') as absent,
           -- Số buổi KHÔNG vắng tính từ buổi mới nhất tới dòng này: còn bằng 0 nghĩa là chuỗi chưa đứt.
           count(*) filter (where sa.teacher_status_code not in ('VANG_CO_PHEP', 'VANG_KHONG_PHEP'))
             over (order by s.session_date desc, s.start_time desc, s.id) as broken
      from app.class_session s
      join app.session_attendance sa on sa.session_id = s.id and sa.student_id = p_student_id and sa.is_active
     where s.id = any (p_ids) and sa.teacher_status_code is not null and not sa.is_trial
  )
  select jsonb_build_object('count', count(*),
           'session_nos', coalesce(jsonb_agg(m.session_no order by m.session_date, m.start_time) filter (where m.session_no is not null), '[]'::jsonb))
    from marked m where m.broken = 0 and m.absent;
$$;

-- Chuỗi theo buổi cho biểu đồ: mỗi buổi em còn trong danh sách, cũ trước. Chuyên cần của lớp (R-GV-26), điểm 3 nhóm của em và
-- của lớp (R-GV-04: em vắng không có điểm), BTVN của bài giao ở buổi (R-GV-12: Không làm không phải điểm 0).
create or replace function app.student_session_series(p_student_id uuid, p_ids uuid[])
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  with f as materialized (select * from app.session_student_facts(p_ids)),
  v as materialized (select * from app.session_review_facts(p_ids)),
  att as (
    select f.session_id, count(*) filter (where f.present) as present, count(*) filter (where f.marked) as total
      from f group by f.session_id
  ),
  grp as (
    select v.session_id, v.group_code,
           round(avg(v.score) filter (where v.student_id = p_student_id), 2) as own_avg, -- allow-number: làm tròn điểm
           round(avg(v.score), 2) as class_avg -- allow-number: làm tròn điểm
      from v group by v.session_id, v.group_code
  ),
  hw as (
    select f.session_id,
           max(f.homework_status) filter (where f.student_id = p_student_id) as status_code,
           max(f.homework_score) filter (where f.student_id = p_student_id) as score,
           round(avg(f.homework_score) filter (where f.homework_status in ('DA_CHAM', 'LAM_CHUA_XONG')), 2) as class_avg -- allow-number: làm tròn điểm
      from f group by f.session_id
  )
  select coalesce(jsonb_agg(jsonb_build_object(
           'session_id', s.id, 'session_no', s.session_no, 'session_date', s.session_date,
           'attendance_code', sa.teacher_status_code,
           'attendance_name', (select ci.name from app.catalog_item ci
                                where ci.catalog_code = 'ATTENDANCE_STATUS' and ci.code = sa.teacher_status_code),
           'class_attendance', (select jsonb_build_object('present', a.present, 'total', a.total,
                                  'rate', round(100.0 * a.present / nullif(a.total, 0), 1)) -- allow-number: phần trăm
                                  from att a where a.session_id = s.id),
           'groups', jsonb_build_object(
              'own', coalesce((select jsonb_object_agg(g.group_code, g.own_avg) from grp g where g.session_id = s.id), '{}'::jsonb),
              'class', coalesce((select jsonb_object_agg(g.group_code, g.class_avg) from grp g where g.session_id = s.id), '{}'::jsonb)),
           'homework', (select jsonb_build_object('status_code', h.status_code, 'score', h.score, 'class_avg', h.class_avg,
                          'status_name', (select ci.name from app.catalog_item ci
                                           where ci.catalog_code = 'HOMEWORK_STATUS' and ci.code = h.status_code))
                          from hw h where h.session_id = s.id))
         order by s.session_date, s.start_time, s.id), '[]'::jsonb)
    from app.class_session s
    join app.session_attendance sa on sa.session_id = s.id and sa.student_id = p_student_id and sa.is_active
   where s.id = any (p_ids);
$$;

-- Mức đổi điểm nhận xét: buổi có nhận xét gần nhất trừ TB các buổi có nhận xét ngay trước đó (cùng cách so với xu hướng ở
-- app.teacher_class_student_stats). → {diff, window}; diff null nếu chưa đủ hai buổi.
create or replace function app.student_review_change(p_student_id uuid, p_ids uuid[], p_window integer)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  with per as (
    select v.session_id, avg(v.score) as avg_score from app.session_review_facts(p_ids) v
     where v.student_id = p_student_id group by v.session_id
  ),
  ranked as (
    select per.avg_score, row_number() over (order by s.session_date desc, s.start_time desc, s.id) as rn
      from per join app.class_session s on s.id = per.session_id
  )
  select jsonb_build_object('window', p_window,
           'diff', round(max(r.avg_score) filter (where r.rn = 1) - avg(r.avg_score) filter (where r.rn > 1), 2)) -- allow-number: làm tròn điểm
    from ranked r where r.rn <= p_window + 1;
$$;

-- Từng tiêu chí, TB của em và của lớp. Cùng điều kiện lọc ô điểm với app.session_review_facts (ô Đã đánh giá, tiêu chí đang bật,
-- em có mặt, R-GV-04); hàm đó không trả mã tiêu chí nên lọc lại ở đây, bài pgTAP 756 đối chiếu hai kết quả.
-- Tên, nhóm, thứ tự theo bản chụp ở buổi gần nhất (Admin sửa được tên tiêu chí).
create or replace function app.student_criteria_averages(p_student_id uuid, p_ids uuid[])
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  with cell as (
    select rc.criterion_id, rc.group_code, rc.name, rc.sort_order, sa.student_id, sc.score, s.session_date, s.start_time
      from app.session_review_criterion rc
      join app.class_session s on s.id = rc.session_id
      join app.session_review_score sc on sc.session_criterion_id = rc.id and sc.state = 'DA_DANH_GIA'
      join app.session_attendance sa on sa.id = sc.attendance_id and sa.is_active and sa.teacher_status_code in ('CO_MAT', 'DI_MUON')
     where rc.session_id = any (p_ids) and rc.enabled
  ),
  crit as (
    select c.criterion_id,
           (array_agg(c.group_code order by c.session_date desc, c.start_time desc))[1] as group_code,
           (array_agg(c.name order by c.session_date desc, c.start_time desc))[1] as name,
           (array_agg(c.sort_order order by c.session_date desc, c.start_time desc))[1] as sort_order,
           round(avg(c.score) filter (where c.student_id = p_student_id), 2) as own_avg, -- allow-number: làm tròn điểm
           round(avg(c.score), 2) as class_avg -- allow-number: làm tròn điểm
      from cell c group by c.criterion_id
  )
  select coalesce(jsonb_agg(jsonb_build_object('group_code', c.group_code, 'name', c.name, 'sort_order', c.sort_order,
                              'own_avg', c.own_avg, 'class_avg', c.class_avg)
                            order by c.sort_order, c.name, c.criterion_id), '[]'::jsonb)
    from crit c;
$$;

-- Điểm kiểm tra được tính của một buổi: em còn trong danh sách, có mặt, đã chấm (R-GV-04; ô trống khác điểm 0, R-V2-20).
create or replace function app.session_exam_graded(p_session_id uuid)
returns table (student_id uuid, is_trial boolean, total_score numeric, memory_score numeric, understand_score numeric, apply_score numeric)
language sql
stable
security definer
set search_path = ''
as $$
  select sa.student_id, sa.is_trial, es.total_score, es.memory_score, es.understand_score, es.apply_score
    from app.exam_score es
    join app.session_attendance sa on sa.id = es.attendance_id and sa.session_id = es.session_id
                                  and sa.is_active and sa.teacher_status_code in ('CO_MAT', 'DI_MUON')
   where es.session_id = p_session_id and es.graded;
$$;

-- Danh sách bài kiểm tra của em, cũ trước. TB lớp và thứ hạng không tính học thử. R-GV-13 (30/11): giáo viên thấy thứ hạng trong lớp
-- mình, KHÔNG thấy tên hay điểm của em khác. Đồng điểm thì đồng hạng.
create or replace function app.student_exam_rows(p_student_id uuid, p_ids uuid[])
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce(jsonb_agg(jsonb_build_object(
           'session_id', s.id, 'session_no', s.session_no, 'session_date', s.session_date, 'scope_text', x.scope_text,
           'max_score', x.max_score, 'entry_mode', x.entry_mode, 'max_memory', x.max_memory,
           'max_understand', x.max_understand, 'max_apply', x.max_apply, 'attendance_code', sa.teacher_status_code,
           'score', case when o.student_id is not null then jsonb_build_object('total', o.total_score, 'memory', o.memory_score,
                           'understand', o.understand_score, 'apply', o.apply_score) end,
           'class_avg', round(k.class_avg, 2), -- allow-number: làm tròn điểm
           'diff', round(o.total_score - k.class_avg, 2), -- allow-number: làm tròn điểm
           'rank', case when o.student_id is not null and not o.is_trial then
                     1 + (select count(*) from app.session_exam_graded(s.id) g where not g.is_trial and g.total_score > o.total_score) end,
           'graded_count', k.graded_count,
           'comment', case when o.student_id is not null then
                        (select r.teacher_comment from app.session_student_review r where r.attendance_id = sa.id) end)
         order by s.session_date, s.start_time, s.id), '[]'::jsonb)
    from app.class_session s
    join app.session_exam x on x.session_id = s.id
    join app.session_attendance sa on sa.session_id = s.id and sa.student_id = p_student_id and sa.is_active
    left join lateral (select * from app.session_exam_graded(s.id) g where g.student_id = p_student_id) o on true
    cross join lateral (select avg(g.total_score) as class_avg, count(*) as graded_count
                          from app.session_exam_graded(s.id) g where not g.is_trial) k
   where s.id = any (p_ids) and s.type_code = 'KIEM_TRA';
$$;

-- Phổ điểm của một bài theo năm khoảng của khung GV2-05 (thang 10): chỉ đếm số em, không trả tên. Không tính học thử.
-- → {session_id, graded_count, own_bin, bins[{low, high, count}]}.
create or replace function app.exam_score_distribution(p_session_id uuid, p_own_total numeric)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  with band (no, low, high) as (
    values (1, null::numeric, 5::numeric), (2, 5, 6.5), (3, 6.5, 8), (4, 8, 9), (5, 9, null) -- allow-number: mốc khoảng phổ điểm theo khung, chỉ để hiển thị
  ),
  g as materialized (select g.total_score from app.session_exam_graded(p_session_id) g where not g.is_trial)
  select jsonb_build_object('session_id', p_session_id, 'graded_count', (select count(*) from g),
    'own_bin', (select b.no from band b where (b.low is null or p_own_total >= b.low) and (b.high is null or p_own_total < b.high)),
    'bins', (select jsonb_agg(jsonb_build_object('low', b.low, 'high', b.high,
                      'count', (select count(*) from g where (b.low is null or g.total_score >= b.low) and (b.high is null or g.total_score < b.high)))
                    order by b.no) from band b));
$$;

-- Khối Bài kiểm tra: {summary, distribution, rows}. Chỉ lấy trung bình khi mọi bài có điểm cùng điểm tối đa (khác thang thì không
-- tự quy đổi). Phổ điểm là của bài gần nhất em có điểm, chỉ khi bài đó thang 10.
create or replace function app.student_exams(p_student_id uuid, p_ids uuid[])
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  with r as materialized (
    select t.x, t.no from jsonb_array_elements(app.student_exam_rows(p_student_id, p_ids)) with ordinality as t (x, no)
  ),
  scored as (select r.x, r.no from r where r.x -> 'score' <> 'null'::jsonb),
  total as (
    select count(*) as n, count(distinct (s.x ->> 'max_score')::numeric) as scales, max((s.x ->> 'max_score')::numeric) as max_score,
           avg((s.x -> 'score' ->> 'total')::numeric) as avg_score, avg((s.x ->> 'class_avg')::numeric) as class_avg
      from scored s
  ),
  latest as (select s.x from scored s order by s.no desc limit 1)
  select jsonb_build_object(
    'summary', (select jsonb_build_object('count', t.n,
                  'avg', case when t.scales = 1 then round(t.avg_score, 2) end, -- allow-number: làm tròn điểm
                  'class_avg', case when t.scales = 1 then round(t.class_avg, 2) end, -- allow-number: làm tròn điểm
                  'max_score', case when t.scales = 1 then t.max_score end) from total t),
    'distribution', (select app.exam_score_distribution((l.x ->> 'session_id')::uuid, (l.x -> 'score' ->> 'total')::numeric)
                       from latest l where (l.x ->> 'max_score')::numeric = 10), -- allow-number: phổ điểm chỉ vẽ cho thang 10 như khung
    'rows', coalesce((select jsonb_agg(r.x order by r.no) from r), '[]'::jsonb));
$$;

-- Lời nhắn đã gửi: chỉ buổi em đã được xuất phiếu (R-GV-22), mới trước. Chỉ trả TÊN người xuất (dòng xuất trước migration 727 không có).
-- «Xuất thay»: người xuất không phải giáo viên, trợ giảng của buổi hay của khung giờ lớp.
create or replace function app.student_exported_messages(p_class_id uuid, p_student_id uuid, p_ids uuid[])
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce(jsonb_agg(jsonb_build_object(
           'session_id', s.id, 'session_no', s.session_no, 'session_date', s.session_date,
           'exported_at', r.exported_at, 'parent_message', r.teacher_comment,
           'exported_by_name', case when r.exported_by is not null then app.staff_display_name(r.exported_by) end,
           'is_substitute', r.exported_by is not null
              and r.exported_by is distinct from s.teacher_id and r.exported_by is distinct from s.assistant_id
              and not exists (select from app.class_slot sl where sl.class_id = p_class_id and sl.is_active
                                and (sl.teacher_id = r.exported_by or sl.assistant_id = r.exported_by)))
         order by s.session_date desc, s.start_time desc, s.id), '[]'::jsonb)
    from app.class_session s
    join app.session_attendance sa on sa.session_id = s.id and sa.student_id = p_student_id and sa.is_active
    join app.session_student_review r on r.attendance_id = sa.id and r.exported
   where s.id = any (p_ids);
$$;

-- app.teacher_student_dashboard(lớp, học sinh, từ ngày, đến ngày) → {
--   attendance_counts {<mã trạng thái>: {count, session_nos[]}}  (dòng đã điểm danh, không tính học thử; trong khoảng lọc)
--   absent_streak {count, session_nos[]}   chuỗi buổi vắng liền nhau tính đến buổi đã điểm danh gần nhất, KHÔNG theo khoảng lọc
--   review_change {diff, window}           buổi có nhận xét gần nhất trừ TB các buổi có nhận xét ngay trước đó; diff null nếu chưa đủ
--   sessions[]  cũ trước: {session_id, session_no, session_date, attendance_code, attendance_name,
--                          class_attendance{present,total,rate}, groups{own{THAI_DO,TIEP_THU,VAN_DUNG}, class{...}},
--                          homework{status_code,status_name,score,class_avg}}
--   criteria[]  {group_code, name, sort_order, own_avg, class_avg}
--   exams {summary{count, avg, class_avg, max_score}, distribution{session_id, graded_count, own_bin, bins[]}|null,
--          rows[] cũ trước {session_id, session_no, session_date, scope_text, max_score, entry_mode, max_memory, max_understand, max_apply,
--                           score{total,memory,understand,apply}|null, class_avg, diff, rank, graded_count, comment, attendance_code}}
--   messages[]  mới trước: {session_id, session_no, session_date, exported_at, exported_by_name, is_substitute, parent_message}
-- }
create or replace function app.teacher_student_dashboard(p_class_id uuid, p_student_id uuid, p_from date default null, p_to date default null)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_ids uuid[];
  v_window integer;
begin
  -- Luật R-GV-08, R-GV-09: chỉ lớp được phân công cho người gọi.
  perform app.assert_teacher_class_access(p_class_id);
  -- Luật R-GV-13: em phải từng thuộc lớp này (cùng điều kiện với app.teacher_student_profile), cùng một mã lỗi để không lộ em ở lớp khác.
  if not (exists (select from app.session_attendance sa where sa.class_id = p_class_id and sa.student_id = p_student_id)
          or exists (select from app.enrollment_class ec join app.enrollment e on e.id = ec.enrollment_id
                      where ec.class_id = p_class_id and e.student_id = p_student_id)) then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền xem học sinh này hoặc học sinh không thuộc lớp của bạn.');
  end if;
  v_ids := app.teacher_class_scope_sessions(p_class_id, p_from, p_to);
  v_window := app.get_setting_int('teacher_trend_review_window', (select c.branch_id from app.class c where c.id = p_class_id))::integer;
  return jsonb_build_object(
    'attendance_counts', app.student_attendance_counts(p_student_id, v_ids),
    -- Chuỗi vắng tính trên toàn khoá, không theo khoảng lọc.
    'absent_streak', app.student_absent_streak(p_student_id, app.teacher_class_scope_sessions(p_class_id)),
    'review_change', app.student_review_change(p_student_id, v_ids, v_window),
    'sessions', app.student_session_series(p_student_id, v_ids),
    'criteria', app.student_criteria_averages(p_student_id, v_ids),
    'exams', app.student_exams(p_student_id, v_ids),
    'messages', app.student_exported_messages(p_class_id, p_student_id, v_ids));
end;
$$;

-- Hàm nội bộ: không cấp cho người dùng (không tự kiểm quyền).
revoke execute on function app.student_attendance_counts(uuid, uuid[]) from public, anon, authenticated;
revoke execute on function app.student_absent_streak(uuid, uuid[]) from public, anon, authenticated;
revoke execute on function app.student_session_series(uuid, uuid[]) from public, anon, authenticated;
revoke execute on function app.student_review_change(uuid, uuid[], integer) from public, anon, authenticated;
revoke execute on function app.student_criteria_averages(uuid, uuid[]) from public, anon, authenticated;
revoke execute on function app.session_exam_graded(uuid) from public, anon, authenticated;
revoke execute on function app.student_exam_rows(uuid, uuid[]) from public, anon, authenticated;
revoke execute on function app.exam_score_distribution(uuid, numeric) from public, anon, authenticated;
revoke execute on function app.student_exams(uuid, uuid[]) from public, anon, authenticated;
revoke execute on function app.student_exported_messages(uuid, uuid, uuid[]) from public, anon, authenticated;
revoke execute on function app.teacher_student_dashboard(uuid, uuid, date, date) from public, anon, authenticated;
grant execute on function app.teacher_student_dashboard(uuid, uuid, date, date) to authenticated;
