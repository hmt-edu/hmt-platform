-- Migration 841 (Code E, 13/12/2026, nhóm hàm 2 cổng Giáo viên, PR-DB-2, Chat duyệt 21:24): số liệu cho Hồ sơ học sinh (GV13).
-- Thêm: tham số student_compare_tolerance; hàm app.student_period_rates, app.assert_teacher_student_access (nội bộ);
-- app.student_criteria_compare («So sánh với lớp»), app.teacher_student_activity («Hoạt động gần đây»).
-- Sửa (create or replace, Chat duyệt): app.teacher_student_dashboard thêm khoá 'compare' (khoảng liền trước); KHÔNG đổi, bớt khoá cũ.
-- Luật: R-GV-04 (em vắng không có điểm), R-GV-08, R-GV-09 (chỉ lớp mình), R-GV-12 (BTVN), R-GV-13 (em phải thuộc lớp; không SĐT, phụ huynh,
-- không tên em khác), R-GV-26 (chuyên cần), R-V2-19 (nhận xét thang 1–5, bộ tiêu chí hiện hành).
-- Chỉ mục: không thêm (đọc theo session_id / attendance_id / student_id đã có chỉ mục của bảng nguồn); EXPLAIN dán ở PR.

select set_config('hmt.migration', 'on', false);
insert into app.setting_def (key, name, value_type, unit, min_value, max_value, value, allow_branch_override, module, legacy_ref, description)
values
  ('student_compare_tolerance', 'So sánh với lớp: mức chênh coi là tương đương', 'NUMERIC', 'điểm', 0, 2, '0.2', true, 'SLA_GIAO_VIEN', null,
   'Ở Hồ sơ học sinh của giáo viên: điểm của em chênh điểm trung bình lớp không quá mức này thì hiện «Tương đương», hơn thì «Cao hơn lớp», kém thì «Thấp hơn lớp».')
on conflict (key) do nothing;
select set_config('hmt.migration', '', false);

-- Quyền xem một em của lớp (R-GV-08, R-GV-09, R-GV-13): giáo viên được phân công lớp, và em từng thuộc lớp. Cùng một mã lỗi cho mọi trường hợp.
create or replace function app.assert_teacher_student_access(p_class_id uuid, p_student_id uuid)
returns void
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  perform app.assert_teacher_class_access(p_class_id);
  if not (exists (select from app.session_attendance sa where sa.class_id = p_class_id and sa.student_id = p_student_id)
          or exists (select from app.enrollment_class ec join app.enrollment e on e.id = ec.enrollment_id
                      where ec.class_id = p_class_id and e.student_id = p_student_id)) then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền xem học sinh này hoặc học sinh không thuộc lớp của bạn.');
  end if;
end;
$$;
revoke execute on function app.assert_teacher_student_access(uuid, uuid) from public, anon, authenticated;

-- Ba tỷ lệ của một em trên danh sách buổi: chuyên cần (R-GV-26), hoàn thành BTVN (R-GV-12), điểm nhận xét trung bình (R-GV-04). Không có số thì null.
create or replace function app.student_period_rates(p_student_id uuid, p_ids uuid[])
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  with f as (select * from app.session_student_facts(p_ids) x where x.student_id = p_student_id),
  v as (select * from app.session_review_facts(p_ids) x where x.student_id = p_student_id)
  select jsonb_build_object(
    'attendance_rate', (select round(100.0 * count(*) filter (where f.present) / nullif(count(*) filter (where f.marked), 0), 1) from f), -- allow-number: phần trăm
    'homework_rate', (select round(100.0 * count(*) filter (where f.homework_status in ('DA_CHAM', 'LAM_CHUA_XONG')) -- allow-number: phần trăm
                                   / nullif(count(*) filter (where f.homework_status in ('DA_CHAM', 'LAM_CHUA_XONG', 'KHONG_LAM')), 0), 1) from f), -- allow-number: phần trăm
    'review_avg', (select round(avg(v.score), 2) from v)); -- allow-number: làm tròn điểm
$$;
revoke execute on function app.student_period_rates(uuid, uuid[]) from public, anon, authenticated;

-- app.teacher_student_dashboard: bản 756 + khoá 'compare' = {prev_from, prev_to, current{attendance_rate, homework_rate, review_avg}, prev{...}}
-- hoặc null khi không có đủ từ ngày, đến ngày. Hết phần khác giữ nguyên.
create or replace function app.teacher_student_dashboard(p_class_id uuid, p_student_id uuid, p_from date default null, p_to date default null)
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
  v_prev_ids uuid[];
  v_len integer;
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
  v_branch := (select c.branch_id from app.class c where c.id = p_class_id);
  v_window := app.get_setting_int('teacher_trend_review_window', v_branch)::integer;
  v_delta := app.get_setting_numeric('teacher_trend_review_delta', v_branch);
  -- 841: khoảng liền trước cùng độ dài, chỉ khi có đủ từ ngày và đến ngày (không có thì không so sánh, compare = null).
  if p_from is not null and p_to is not null then
    v_len := p_to - p_from + 1;
    v_prev_ids := app.teacher_class_scope_sessions(p_class_id, p_from - v_len, p_from - 1);
  end if;
  return jsonb_build_object(
    'attendance_counts', app.student_attendance_counts(p_student_id, v_ids),
    -- Chuỗi vắng tính trên toàn khoá, không theo khoảng lọc.
    'absent_streak', app.student_absent_streak(p_student_id, app.teacher_class_scope_sessions(p_class_id)),
    'review_change', app.student_review_change(p_student_id, v_ids, v_window, v_delta),
    'sessions', app.student_session_series(p_student_id, v_ids),
    'criteria', app.student_criteria_averages(p_student_id, v_ids),
    'exams', app.student_exams(p_student_id, v_ids),
    'messages', app.student_exported_messages(p_class_id, p_student_id, v_ids),
    -- 841: so với khoảng liền trước (mũi tên ở 3 thẻ đầu GV13). Khoá cũ giữ nguyên.
    'compare', case when v_prev_ids is null then null else jsonb_build_object(
      'prev_from', p_from - v_len, 'prev_to', p_from - 1,
      'current', app.student_period_rates(p_student_id, v_ids),
      'prev', app.student_period_rates(p_student_id, v_prev_ids)) end);
end;
$$;
revoke execute on function app.teacher_student_dashboard(uuid, uuid, date, date) from public, anon, authenticated;
grant execute on function app.teacher_student_dashboard(uuid, uuid, date, date) to authenticated;

-- ---------------------------------------------------------------------------
-- app.student_criteria_compare(lớp, em, từ ngày, đến ngày) → jsonb
--   [{criterion_id, name, group_code, sort_order, own_avg, class_avg, band}]   band = CAO_HON | TUONG_DUONG | THAP_HON | null
-- Làm gì: điểm của em và điểm trung bình lớp theo từng tiêu chí CỦA BỘ ĐANG DÙNG, để vẽ khối «So sánh với lớp (9 tiêu chí)».
-- Bộ đang dùng = các tiêu chí của phiếu buổi GẦN NHẤT trong phạm vi đã có điểm nhận xét (R-V2-19); tiêu chí cũ không còn trong bộ thì không hiện.
-- Ai gọi: giáo viên, trợ giảng được phân công lớp; em phải thuộc lớp (app.assert_teacher_student_access).
-- band: so own_avg với class_avg theo tham số student_compare_tolerance; thiếu điểm của em hoặc của lớp thì null.
-- ---------------------------------------------------------------------------
create or replace function app.student_criteria_compare(p_class_id uuid, p_student_id uuid, p_from date default null, p_to date default null)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_ids uuid[];
  v_tol numeric;
begin
  perform app.assert_teacher_student_access(p_class_id, p_student_id);
  v_ids := app.teacher_class_scope_sessions(p_class_id, p_from, p_to);
  v_tol := app.get_setting_numeric('student_compare_tolerance', (select c.branch_id from app.class c where c.id = p_class_id));
  return (
    with cell as (
      select rc.criterion_id, rc.group_code, rc.name, rc.sort_order, rc.session_id, sa.student_id, sc.score, s.session_date, s.start_time
        from app.session_review_criterion rc
        join app.class_session s on s.id = rc.session_id
        join app.session_review_score sc on sc.session_criterion_id = rc.id and sc.state = 'DA_DANH_GIA'
        join app.session_attendance sa on sa.id = sc.attendance_id and sa.is_active and sa.teacher_status_code in ('CO_MAT', 'DI_MUON')
       where rc.session_id = any (v_ids) and rc.enabled
    ), cur as (
      -- Phiếu của buổi gần nhất có điểm: tiêu chí của buổi này là bộ đang dùng.
      select c.criterion_id from cell c
       where c.session_id = (select c2.session_id from cell c2 order by c2.session_date desc, c2.start_time desc, c2.session_id limit 1)
       group by c.criterion_id
    ), crit as (
      select c.criterion_id,
             (array_agg(c.group_code order by c.session_date desc, c.start_time desc))[1] as group_code,
             (array_agg(c.name order by c.session_date desc, c.start_time desc))[1] as name,
             (array_agg(c.sort_order order by c.session_date desc, c.start_time desc))[1] as sort_order,
             round(avg(c.score) filter (where c.student_id = p_student_id), 2) as own_avg, -- allow-number: làm tròn điểm
             round(avg(c.score), 2) as class_avg -- allow-number: làm tròn điểm
        from cell c where c.criterion_id in (select cur.criterion_id from cur) group by c.criterion_id
    )
    select coalesce(jsonb_agg(jsonb_build_object('criterion_id', k.criterion_id, 'name', k.name, 'group_code', k.group_code,
             'sort_order', k.sort_order, 'own_avg', k.own_avg, 'class_avg', k.class_avg,
             'band', case when k.own_avg is null or k.class_avg is null then null
                          when k.own_avg - k.class_avg > v_tol then 'CAO_HON'
                          when k.class_avg - k.own_avg > v_tol then 'THAP_HON'
                          else 'TUONG_DUONG' end)
           order by k.sort_order, k.name, k.criterion_id), '[]'::jsonb)
      from crit k);
end;
$$;
revoke execute on function app.student_criteria_compare(uuid, uuid, date, date) from public, anon;
grant execute on function app.student_criteria_compare(uuid, uuid, date, date) to authenticated;

-- ---------------------------------------------------------------------------
-- app.teacher_student_activity(lớp, em, số dòng) → jsonb
--   [{kind, session_id, session_no, session_date, code, score}]  mới trước.  kind: NHAN_XET | BTVN | KIEM_TRA | DIEM_DANH
-- Làm gì: các sự kiện gần đây của MỘT em trong lớp, gộp từ điểm danh (code = trạng thái), BTVN đã chấm (code = trạng thái, score = điểm),
--   điểm kiểm tra đã chấm (score = tổng điểm), nhận xét (score = điểm trung bình các ô đã đánh giá). Chỉ buổi Đã chốt/Done đã qua.
-- Ai gọi: như app.student_criteria_compare. Chữ hiển thị do giao diện ghép từ kind, code, score (tránh dựng chữ và số thập phân ở DB).
-- Luật: R-GV-04, R-GV-12, R-GV-13 (không tên phụ huynh, không điểm của em khác). Số dòng mặc định 10, tối đa theo cài đặt phân trang.
-- ---------------------------------------------------------------------------
create or replace function app.teacher_student_activity(p_class_id uuid, p_student_id uuid, p_limit integer default 10)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_ids uuid[];
  v_limit integer;
begin
  perform app.assert_teacher_student_access(p_class_id, p_student_id);
  v_limit := least(greatest(coalesce(p_limit, 10), 1), app.get_setting_int('list_page_size_max')); -- allow-number: mặc định 10 dòng như khung GV13
  v_ids := app.teacher_class_scope_sessions(p_class_id);
  return (
    with ev as (
      select 'DIEM_DANH' as kind, sa.session_id, sa.teacher_status_code as code, null::numeric as score
        from app.session_attendance sa
       where sa.session_id = any (v_ids) and sa.student_id = p_student_id and sa.is_active and not sa.is_trial and sa.teacher_status_code is not null
      union all
      select 'BTVN', h.session_id, h.status_code, h.score::numeric
        from app.homework_result h
       where h.session_id = any (v_ids) and h.student_id = p_student_id and h.status_code in ('DA_CHAM', 'LAM_CHUA_XONG', 'KHONG_LAM')
      union all
      select 'KIEM_TRA', g.session_id, null, g.total_score
        from (select s.id as session_id, x.total_score
                from unnest(v_ids) s (id)
                cross join lateral (select e.total_score from app.session_exam_graded(s.id) e where e.student_id = p_student_id and not e.is_trial) x) g
      union all
      select 'NHAN_XET', v.session_id, null, round(avg(v.score), 2) -- allow-number: làm tròn điểm
        from app.session_review_facts(v_ids) v where v.student_id = p_student_id group by v.session_id
    ), top as (
      select ev.*, s.session_no, s.session_date, s.start_time
        from ev join app.class_session s on s.id = ev.session_id
       order by s.session_date desc, s.start_time desc, ev.kind, ev.session_id limit v_limit
    )
    select coalesce(jsonb_agg(jsonb_build_object('kind', t.kind, 'session_id', t.session_id, 'session_no', t.session_no,
             'session_date', t.session_date, 'code', t.code, 'score', t.score)
           order by t.session_date desc, t.start_time desc, t.kind, t.session_id), '[]'::jsonb)
      from top t);
end;
$$;
revoke execute on function app.teacher_student_activity(uuid, uuid, integer) from public, anon;
grant execute on function app.teacher_student_activity(uuid, uuid, integer) to authenticated;
