-- Migration 739 (Code C, 30/11/2026, thẻ C-30-09): «Học sinh cần chú ý» và phần Học sinh của GV2-07 «Báo cáo của tôi».
-- Nguồn: BA Cổng Giáo viên 29/11 mục 5 (Trang chủ) và mục 10 (Báo cáo); Chat OK tên và giá trị bốn tham số 09:05.
-- Bốn tham số mới ở QT-09, nhóm «SLA giáo viên», có ghi đè theo cơ sở:
--   teacher_attention_absent_streak 2: vắng bấy nhiêu buổi liên tiếp (gần nhất) thì cần chú ý.
--   teacher_attention_homework_missed 2: trong cửa sổ bài gần nhất có bấy nhiêu bài «Không làm» thì cần chú ý.
--   teacher_attention_review_drop 1: điểm nhận xét TB buổi gần nhất thấp hơn TB các buổi trước bấy nhiêu mức thì cần chú ý.
--   teacher_attention_review_window 4: số buổi (hoặc số bài BTVN) trước đó dùng để so.
-- app.student_attention(em, lớp, tính đến ngày): nội bộ, trả danh sách lý do [{code, text}]; dùng chung cho Trang chủ và Báo cáo.
-- app.teacher_report_students(tháng, lớp, môn, chỉ em cần chú ý, số dòng, bỏ qua): từng em trong các buổi của tôi trong tháng.
-- ---------------------------------------------------------------------------
select set_config('hmt.migration', 'on', false);
insert into app.setting_def (key, name, value_type, unit, min_value, max_value, value, allow_branch_override, module, legacy_ref, description)
values
  ('teacher_attention_absent_streak', 'Cần chú ý: số buổi vắng liên tiếp', 'INT', 'buổi', 1, 10, '2', true, 'SLA_GIAO_VIEN', null,
   'Học sinh vắng (có phép hoặc không phép) bấy nhiêu buổi liên tiếp gần nhất của lớp thì hiện ở «Học sinh cần chú ý».'),
  ('teacher_attention_homework_missed', 'Cần chú ý: số lần không làm BTVN', 'INT', 'lần', 1, 10, '2', true, 'SLA_GIAO_VIEN', null,
   'Trong các bài BTVN gần nhất của lớp (số bài theo tham số «Cần chú ý: số buổi so sánh»), học sinh có bấy nhiêu bài «Không làm» thì hiện ở «Học sinh cần chú ý».'),
  ('teacher_attention_review_drop', 'Cần chú ý: mức giảm điểm nhận xét', 'INT', 'mức', 1, 4, '1', true, 'SLA_GIAO_VIEN', null,
   'Điểm nhận xét trung bình buổi gần nhất thấp hơn trung bình các buổi trước đó bấy nhiêu mức trở lên thì hiện ở «Học sinh cần chú ý».'),
  ('teacher_attention_review_window', 'Cần chú ý: số buổi so sánh', 'INT', 'buổi', 1, 12, '4', true, 'SLA_GIAO_VIEN', null,
   'Số buổi trước buổi gần nhất dùng để tính điểm nhận xét trung bình khi so; cũng là số bài BTVN gần nhất khi đếm bài «Không làm».')
on conflict (key) do nothing;
select set_config('hmt.migration', '', false);

-- ---------------------------------------------------------------------------
-- app.student_attention: lý do cần chú ý của một em trong một lớp, tính trên các buổi Đã chốt hoặc Done có ngày ≤ p_until (mặc định hôm nay).
-- Chỉ đọc, nội bộ (không cấp cho người dùng): hàm gọi phải tự kiểm quyền xem em và lớp.
--   VANG_LIEN_TIEP: teacher_attention_absent_streak buổi đã điểm danh gần nhất đều vắng.
--   BO_BTVN: trong teacher_attention_review_window bài BTVN gần nhất (bỏ Không áp dụng, Nộp sau chưa cập nhật) có ≥ teacher_attention_homework_missed bài Không làm.
--   NHAN_XET_GIAM: TB điểm nhận xét (ô Đã đánh giá, buổi em có mặt) buổi gần nhất có nhận xét thấp hơn TB của teacher_attention_review_window buổi có nhận xét
--                  trước đó ≥ teacher_attention_review_drop mức. Cần ít nhất một buổi trước để so.
-- ---------------------------------------------------------------------------
create or replace function app.student_attention(p_student_id uuid, p_class_id uuid, p_until date default null)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_branch uuid := (select c.branch_id from app.class c where c.id = p_class_id);
  v_until date := coalesce(p_until, (now() at time zone 'Asia/Ho_Chi_Minh')::date);
  v_streak integer := app.get_setting_int('teacher_attention_absent_streak', v_branch)::integer;
  v_missed integer := app.get_setting_int('teacher_attention_homework_missed', v_branch)::integer;
  v_drop integer := app.get_setting_int('teacher_attention_review_drop', v_branch)::integer;
  v_window integer := app.get_setting_int('teacher_attention_review_window', v_branch)::integer;
  v_out jsonb := '[]'::jsonb;
  v_absent integer;
  v_seen integer;
  v_not_done integer;
  v_last numeric;
  v_prev numeric;
begin
  -- Vắng liên tiếp: các buổi đã điểm danh gần nhất.
  select count(*), count(*) filter (where x.teacher_status_code in ('VANG_CO_PHEP', 'VANG_KHONG_PHEP'))
    into v_seen, v_absent
    from (select sa.teacher_status_code
            from app.class_session s
            join app.session_attendance sa on sa.session_id = s.id and sa.student_id = p_student_id and sa.is_active
           where s.class_id = p_class_id and s.status_code in ('DA_CHOT', 'DONE') and s.session_date <= v_until
             and sa.teacher_status_code is not null
           order by s.session_date desc, s.start_time desc
           limit v_streak) x;
  if v_seen = v_streak and v_absent = v_streak then
    v_out := v_out || jsonb_build_object('code', 'VANG_LIEN_TIEP', 'text', format('Vắng %s buổi liên tiếp', v_streak));
  end if;

  -- Bỏ BTVN: các bài gần nhất có trạng thái cuối (R-GV-12: Không áp dụng không tính, Nộp sau chưa tính).
  select count(*) filter (where x.status_code = 'KHONG_LAM')
    into v_not_done
    from (select h.status_code
            from app.homework_result h
            join app.class_session s on s.id = h.session_id
           where s.class_id = p_class_id and h.student_id = p_student_id and s.session_date <= v_until
             and h.status_code in ('DA_CHAM', 'LAM_CHUA_XONG', 'KHONG_LAM')
           order by s.session_date desc, s.start_time desc
           limit v_window) x;
  if v_not_done >= v_missed then
    v_out := v_out || jsonb_build_object('code', 'BO_BTVN', 'text', format('Không làm BTVN %s lần', v_not_done));
  end if;

  -- Nhận xét giảm: TB từng buổi có nhận xét, buổi gần nhất so với TB các buổi trước.
  with per as (
    select s.session_date, s.start_time, avg(sc.score) as avg_score
      from app.class_session s
      join app.session_attendance sa on sa.session_id = s.id and sa.student_id = p_student_id and sa.is_active
                                    and sa.teacher_status_code in ('CO_MAT', 'DI_MUON')
      join app.session_review_score sc on sc.attendance_id = sa.id and sc.state = 'DA_DANH_GIA'
      join app.session_review_criterion rc on rc.id = sc.session_criterion_id and rc.enabled
     where s.class_id = p_class_id and s.status_code in ('DA_CHOT', 'DONE') and s.session_date <= v_until
     group by s.id, s.session_date, s.start_time
     order by s.session_date desc, s.start_time desc
     limit v_window + 1
  ), ranked as (
    select per.avg_score, row_number() over (order by per.session_date desc, per.start_time desc) as rn from per
  )
  select (select r.avg_score from ranked r where r.rn = 1), (select avg(r.avg_score) from ranked r where r.rn > 1)
    into v_last, v_prev;
  if v_last is not null and v_prev is not null and v_prev - v_last >= v_drop then
    v_out := v_out || jsonb_build_object('code', 'NHAN_XET_GIAM', 'text', format('Điểm nhận xét giảm %s mức', trim_scale(round(v_prev - v_last, 1))));
  end if;
  return v_out;
end;
$$;
revoke execute on function app.student_attention(uuid, uuid, date) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- app.teacher_report_students: từng (em, lớp) có dòng điểm danh còn hiệu lực trong các buổi Done của tôi trong tháng (không tính học thử).
-- → {month, total, rows[{student_id, student_code, full_name, class_id, class_code, sessions,
--    attendance{present, total, rate}, homework{required, done, rate, avg_score}, review_avg, review_avg_prev, attention[{code, text}]}]}.
-- review_avg: TB điểm nhận xét các buổi của tôi trong tháng; review_avg_prev: như vậy cho tháng trước (để hiện tiến bộ).
-- attention: tính đến cuối tháng (hoặc hôm nay nếu tháng chưa hết). p_attention_only = true: chỉ em có lý do.
-- Xếp: em cần chú ý trước, rồi tên, mã lớp. Số dòng mặc định list_page_size_default, tối đa list_page_size_max.
-- ---------------------------------------------------------------------------
create or replace function app.teacher_report_students(p_month date default null, p_class_id uuid default null, p_subject_code text default null,
                                                       p_attention_only boolean default false, p_limit integer default null, p_offset integer default 0)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_limit integer := least(greatest(coalesce(p_limit, app.get_setting_int('list_page_size_default')), 1), app.get_setting_int('list_page_size_max'));
  v_first date := date_trunc('month', coalesce(p_month, (now() at time zone 'Asia/Ho_Chi_Minh')::date))::date;
  v_until date := least((v_first + interval '1 month')::date - 1, (now() at time zone 'Asia/Ho_Chi_Minh')::date);
begin
  perform app.assert_teacher_report_access();
  return (
    with r as materialized (select * from app.teacher_report_rows(v_first, p_class_id, p_subject_code)),
    rp as materialized (select * from app.teacher_report_rows((v_first - interval '1 month')::date, p_class_id, p_subject_code)),
    att as (
      select sa.student_id, r.class_id, count(*) as sessions,
             count(*) filter (where sa.teacher_status_code in ('CO_MAT', 'DI_MUON')) as present,
             count(*) filter (where sa.teacher_status_code is not null) as marked
        from r join app.session_attendance sa on sa.session_id = r.session_id and sa.is_active and not sa.is_trial
       group by sa.student_id, r.class_id
    ), base as materialized (
      select a.*, app.student_attention(a.student_id, a.class_id, v_until) as attention from att a
    ), f as materialized (
      select * from base where not coalesce(p_attention_only, false) or jsonb_array_length(base.attention) > 0
    ), page as (
      select f.*, st.code as student_code, st.full_name, c.code as class_code
        from f join app.student st on st.id = f.student_id join app.class c on c.id = f.class_id
       order by (jsonb_array_length(f.attention) > 0) desc, st.full_name, c.code, f.student_id
       limit v_limit offset greatest(coalesce(p_offset, 0), 0)
    ), hw as (
      select h.student_id, r.class_id,
             count(*) filter (where h.status_code in ('DA_CHAM', 'LAM_CHUA_XONG', 'KHONG_LAM')) as required,
             count(*) filter (where h.status_code in ('DA_CHAM', 'LAM_CHUA_XONG')) as done,
             avg(h.score) filter (where h.status_code in ('DA_CHAM', 'LAM_CHUA_XONG')) as avg_score
        from r join app.homework_result h on h.session_id = r.session_id
        join app.session_attendance sa on sa.session_id = h.session_id and sa.student_id = h.student_id and sa.is_active
       where (h.student_id, r.class_id) in (select page.student_id, page.class_id from page)
       group by h.student_id, r.class_id
    ), rv as (
      select sa.student_id, x.class_id, x.prev, avg(sc.score) as avg_score
        from (select r.session_id, r.class_id, false as prev from r union all select rp.session_id, rp.class_id, true from rp) x
        join app.session_attendance sa on sa.session_id = x.session_id and sa.is_active and sa.teacher_status_code in ('CO_MAT', 'DI_MUON')
        join app.session_review_score sc on sc.attendance_id = sa.id and sc.state = 'DA_DANH_GIA'
        join app.session_review_criterion rc on rc.id = sc.session_criterion_id and rc.enabled
       where (sa.student_id, x.class_id) in (select page.student_id, page.class_id from page)
       group by sa.student_id, x.class_id, x.prev
    )
    select jsonb_build_object(
      'month', v_first,
      'total', (select count(*) from f),
      'rows', coalesce((select jsonb_agg(jsonb_build_object(
                  'student_id', p.student_id, 'student_code', p.student_code, 'full_name', p.full_name,
                  'class_id', p.class_id, 'class_code', p.class_code, 'sessions', p.sessions,
                  'attendance', jsonb_build_object('present', p.present, 'total', p.marked,
                                                   'rate', round(100.0 * p.present / nullif(p.marked, 0), 1)), -- allow-number: phần trăm
                  'homework', jsonb_build_object('required', coalesce(h.required, 0), 'done', coalesce(h.done, 0),
                                                 'rate', round(100.0 * h.done / nullif(h.required, 0), 1), -- allow-number: phần trăm
                                                 'avg_score', round(h.avg_score, 2)), -- allow-number: làm tròn 2 chữ số thập phân của điểm
                  'review_avg', (select round(v.avg_score, 2) from rv v where v.student_id = p.student_id and v.class_id = p.class_id and not v.prev), -- allow-number: làm tròn điểm
                  'review_avg_prev', (select round(v.avg_score, 2) from rv v where v.student_id = p.student_id and v.class_id = p.class_id and v.prev), -- allow-number: làm tròn điểm
                  'attention', p.attention)
                  order by (jsonb_array_length(p.attention) > 0) desc, p.full_name, p.class_code, p.student_id)
                from page p left join hw h on h.student_id = p.student_id and h.class_id = p.class_id), '[]'::jsonb)));
end;
$$;
revoke execute on function app.teacher_report_students(date, uuid, text, boolean, integer, integer) from public, anon, authenticated;
grant execute on function app.teacher_report_students(date, uuid, text, boolean, integer, integer) to authenticated;
comment on function app.teacher_report_students(date, uuid, text, boolean, integer, integer) is
  'GV2-07: từng em trong các buổi Done của người gọi (chuyên cần, BTVN R-GV-12, nhận xét tháng này và tháng trước, lý do cần chú ý).';
comment on function app.student_attention(uuid, uuid, date) is 'Lý do «Học sinh cần chú ý» của một em trong một lớp (BA Cổng GV mục 5). Nội bộ, người gọi tự kiểm quyền.';
