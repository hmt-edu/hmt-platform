-- Migration 752 (Code A, 30/11/2026, thẻ A-30-23): xu hướng điểm nhận xét theo canvas Cổng Giáo viên v2 (GHI_CHU_CHO_CODE mục 2,
-- anh Trường chốt): TB N buổi gần nhất so với TB N buổi trước đó, N mặc định 5; trả thêm mức chênh. Thay cách của migration 745
-- (buổi gần nhất so với TB các buổi trước). Dùng chung cho tab Học sinh và hồ sơ học sinh. Luật: R-GV-26, R-GV-02..04, R-GV-08.

-- ---------------------------------------------------------------------------
-- 1. Tham số: N = 5; ngưỡng 0,1 (mức chênh làm tròn một chữ số; canvas hiện «Tăng 0,1»). Chỉ đổi giá trị còn đúng mặc định cũ,
-- không đè giá trị Admin đã sửa.
-- ---------------------------------------------------------------------------
select set_config('hmt.migration', 'on', false);
update app.setting_def set value = '5' where key = 'teacher_trend_review_window' and value = '4';
update app.setting_def set value = '0.1' where key = 'teacher_trend_review_delta' and value = '0.5';
update app.setting_def set name = 'Xu hướng nhận xét: số buổi mỗi đợt so sánh',
  description = 'Điểm nhận xét trung bình của bấy nhiêu buổi gần nhất được so với bấy nhiêu buổi ngay trước đó (chỉ tính buổi em có điểm).'
 where key = 'teacher_trend_review_window';
update app.setting_def set description = 'Mức chênh (làm tròn một chữ số thập phân) từ mức này trở lên thì hiện tăng hoặc giảm, nhỏ hơn thì giữ nguyên.'
 where key = 'teacher_trend_review_delta';
select set_config('hmt.migration', '', false);

-- ---------------------------------------------------------------------------
-- 2. app.review_trend_of(điểm TB từng buổi, MỚI NHẤT TRƯỚC; N; ngưỡng): một nơi định nghĩa phép so.
-- diff = TB buổi 1..N trừ TB buổi N+1..2N (đợt trước có ít hơn N buổi thì lấy số buổi đang có), làm tròn một chữ số.
-- Không có buổi nào ở đợt trước thì trend và diff đều null. Hàm nội bộ.
-- ---------------------------------------------------------------------------
create or replace function app.review_trend_of(p_scores numeric[], p_window integer, p_delta numeric)
returns table (trend text, diff numeric)
language sql
immutable
set search_path = ''
as $$
  with d as (
    select round(avg(x.score) filter (where x.n <= p_window)
                 - avg(x.score) filter (where x.n > p_window and x.n <= 2 * p_window), 1) as diff -- allow-number: hai đợt bằng nhau; một chữ số thập phân
      from unnest(p_scores) with ordinality as x (score, n)
  )
  select case when d.diff is null then null when d.diff >= p_delta then 'TANG' when d.diff <= -p_delta then 'GIAM' else 'NGANG' end, d.diff
    from d;
$$;

-- app.session_review_trend(các buổi, N, ngưỡng): xu hướng của từng em trên các buổi đưa vào. Điểm một buổi = TB các ô được tính
-- (app.session_review_facts); buổi em không có ô được tính thì bỏ qua. Hàm nội bộ, hàm gọi phải tự kiểm quyền.
create or replace function app.session_review_trend(p_session_ids uuid[], p_window integer, p_delta numeric)
returns table (student_id uuid, trend text, diff numeric)
language sql
stable
security definer
set search_path = ''
as $$
  with per as (
    select v.student_id, v.session_id, avg(v.score) as score
      from app.session_review_facts(p_session_ids) v group by v.student_id, v.session_id
  ), seq as (
    select per.student_id, array_agg(per.score order by s.session_date desc, s.start_time desc, s.id) as scores
      from per join app.class_session s on s.id = per.session_id group by per.student_id
  )
  select seq.student_id, t.trend, t.diff from seq cross join lateral app.review_trend_of(seq.scores, p_window, p_delta) t;
$$;
revoke execute on function app.review_trend_of(numeric[], integer, numeric) from public, anon, authenticated;
revoke execute on function app.session_review_trend(uuid[], integer, numeric) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- 3. app.teacher_class_student_stats: thân chép từ migration 745, chỉ đổi phần xu hướng (gọi hàm trên) và thêm khoá trend_diff.
-- → {class{...}, rows[{student_id, attendance, homework, review_avg, trend ('TANG'|'GIAM'|'NGANG'|null), trend_diff (số có dấu|null),
--    attention[{code,text}]}]}. Chữ ký và quyền giữ nguyên.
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
    ), tr as (
      select * from app.session_review_trend(v_ids, v_window, v_delta)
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
                  'trend', (select t.trend from tr t where t.student_id = l.student_id),
                  'trend_diff', (select t.diff from tr t where t.student_id = l.student_id),
                  'attention', app.student_attention(l.student_id, p_class_id))
                  order by st.full_name, st.id)
                from line l join app.student st on st.id = l.student_id where not l.is_class), '[]'::jsonb)));
end;
$$;
