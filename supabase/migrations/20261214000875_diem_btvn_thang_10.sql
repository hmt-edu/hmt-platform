-- Điểm BTVN thang 10, có nửa điểm (Code C, 14/12/2026, Chat giao 11:20; anh chốt 11:03, 11:08, 11:36). Thay thang 1–5 của R-GV-11.
-- Luật: R-GV-11 (sửa), R-GV-12 (Không làm là trạng thái riêng, không phải điểm 0), R-GV-13.
-- Làm gì:
--   1. Hai tham số Cài đặt: homework_max_score (điểm tối đa, 10) và homework_score_step (bước điểm, 0,5). Điểm hợp lệ: lớn hơn 0, không quá tối đa, chia hết cho bước.
--   2. app.homework_result.score: smallint 1–5 → numeric(3,1) lớn hơn 0 (tối đa và bước kiểm trong hàm theo tham số, không viết cứng trong bảng).
--   3. Dữ liệu cũ: QUY ĐỔI một lần ×2 (1→2 … 5→10); điểm gốc giữ ở cột chỉ đọc score_legacy (1–5). Lần cập nhật này được nhật ký thao tác ghi lại.
--      Điểm nhận xét tiêu chí (1–5) KHÔNG đổi.
--   4. Bốn hàm đổi: app.assert_homework_entry (kiểm theo tham số), app.save_homework_grading, app.update_late_homework, app.lms_save_grade
--      (nhận điểm numeric; lấy thân hàm từ bản mới nhất trong cơ sở dữ liệu, chỉ đổi kiểu điểm).
--   5b. app.teacher_class_score_series (mig 830): thang BTVN trả từ tham số homework_max_score thay số 5 viết cứng (chép bản mới nhất, chỉ đổi một dòng).
--   5. View report.homework_summary dựng lại (cột score đổi kiểu); nội dung giữ nguyên.
-- Chỉ mục: không cần (cột điểm không dùng để lọc).

-- Khai báo tham số chỉ qua migration (cổng bảo vệ app.setting_def).
select set_config('hmt.migration', 'on', false);
insert into app.setting_def (key, name, value_type, unit, min_value, max_value, value, allow_branch_override, module, legacy_ref, description)
values
  ('homework_max_score', 'Điểm tối đa của BTVN', 'NUMERIC', 'điểm', 1, 100, '10', false, 'CONG_GIAO_VIEN', null,
   'Thang điểm BTVN: giáo viên chấm từ một bước điểm đến mức này (R-GV-11). Đổi thang thì điểm đã chấm không tự đổi.'),
  ('homework_score_step', 'Bước điểm BTVN', 'NUMERIC', 'điểm', 0.1, 1, '0.5', false, 'CONG_GIAO_VIEN', null,
   'Điểm BTVN là bội số của bước này (0,5 = có nửa điểm); điểm nhỏ nhất cũng bằng bước (R-GV-11, R-GV-12).')
on conflict (key) do nothing;
select set_config('hmt.migration', '', false);

-- Cột điểm: bỏ view phụ thuộc, bỏ ràng buộc 1–5, quy đổi, đổi kiểu.
drop view report.homework_summary;
alter table app.homework_result drop constraint homework_result_score_check;
alter table app.homework_result add column score_legacy smallint check (score_legacy is null or score_legacy between 1 and 5);
comment on column app.homework_result.score_legacy is 'Điểm gốc theo thang 1–5 trước khi đổi sang thang 10 (14/12/2026); chỉ đọc, để đối chiếu. Null với bài chấm sau đổi.'; -- allow-number: thang 1–5 cũ
update app.homework_result set score_legacy = score, score = score * 2 where score is not null; -- allow-number: quy đổi thang 5 sang thang 10 một lần
alter table app.homework_result alter column score type numeric(3, 1);
alter table app.homework_result add constraint homework_result_score_check check (score is null or score > 0);
comment on column app.homework_result.score is 'Điểm BTVN thang 10 (tham số homework_max_score), bước homework_score_step (R-GV-11, sửa 14/12/2026). Tối đa và bước kiểm trong app.assert_homework_entry.';

create view report.homework_summary with (security_invoker = true) as
select h.branch_id,
       s.class_id,
       s.teacher_id,
       h.student_id,
       (s.session_date - extract(day from s.session_date)::integer + 1) as month_start,
       count(*) filter (where h.status_code in ('DA_CHAM', 'LAM_CHUA_XONG', 'KHONG_LAM')) as required_count,
       count(*) filter (where h.status_code in ('DA_CHAM', 'LAM_CHUA_XONG')) as done_count,
       count(*) filter (where h.status_code = 'KHONG_LAM') as not_done_count,
       count(*) filter (where h.status_code = 'NOP_SAU') as late_pending_count,
       count(*) filter (where h.status_code = 'KHONG_AP_DUNG') as not_applicable_count,
       coalesce(sum(h.score) filter (where h.status_code in ('DA_CHAM', 'LAM_CHUA_XONG')), 0) as score_sum,
       count(h.score) filter (where h.status_code in ('DA_CHAM', 'LAM_CHUA_XONG')) as score_count,
       round(100.0 * count(*) filter (where h.status_code in ('DA_CHAM', 'LAM_CHUA_XONG'))::numeric
             / nullif(count(*) filter (where h.status_code in ('DA_CHAM', 'LAM_CHUA_XONG', 'KHONG_LAM')), 0)::numeric, 1) as completion_rate_percent, -- allow-number: làm tròn 1 chữ số thập phân của tỉ lệ
       round(avg(h.score) filter (where h.status_code in ('DA_CHAM', 'LAM_CHUA_XONG')), 2) as avg_score -- allow-number: làm tròn 2 chữ số thập phân của điểm
  from app.homework_result h
  join app.class_session s on s.id = h.session_id
 group by h.branch_id, s.class_id, s.teacher_id, h.student_id, (s.session_date - extract(day from s.session_date)::integer + 1);
comment on view report.homework_summary is 'BC-07 (R-GV-12): số bài phải làm, đã làm, không làm, nộp sau chờ, điểm trung bình tách riêng tỉ lệ làm bài. Gộp tiếp bằng cách cộng các cột đếm. Điểm thang 10 từ 14/12/2026.';
revoke all on report.homework_summary from public, anon, authenticated;
grant select on report.homework_summary to authenticated;

-- app.assert_homework_entry(trạng thái, điểm): kiểm trạng thái BTVN hợp lệ và điểm đúng thang, đúng bước. Nội bộ.
-- Luật R-GV-11 (14/12): Đã chấm và Làm chưa xong có điểm từ một bước đến tối đa, là bội số của bước; trạng thái khác không có điểm.
drop function app.assert_homework_entry(text, integer);
create or replace function app.assert_homework_entry(p_status text, p_score numeric)
returns void
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_max numeric := app.get_setting_numeric('homework_max_score');
  v_step numeric := app.get_setting_numeric('homework_score_step');
begin
  perform app.assert_catalog_code_active('HOMEWORK_STATUS', p_status);
  if p_status in ('DA_CHAM', 'LAM_CHUA_XONG') and (
       p_score is null or p_score <= 0 or p_score > v_max or p_score / v_step <> round(p_score / v_step)) then
    perform app.raise_error('HMT_DIEM_KHONG_HOP_LE',
      format('Điểm BTVN phải từ %s đến %s, mỗi bước %s.', trim_scale(v_step), trim_scale(v_max), trim_scale(v_step)));
  end if;
end;
$$;
revoke all on function app.assert_homework_entry(text, numeric) from public, anon, authenticated;

-- app.update_late_homework: chép bản mới nhất, điểm đổi sang numeric.
drop function app.update_late_homework(uuid, uuid, text, integer, text, integer);
create or replace function app.update_late_homework(p_assigned_session_id uuid, p_student_id uuid, p_status_code text, p_score numeric DEFAULT NULL::numeric, p_note text DEFAULT NULL::text, p_expected_version integer DEFAULT NULL::integer)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  s app.class_session;
  v_current integer;
  v_cur_status text;
  v_score numeric := p_score;
begin
  s := app.assert_session_access(p_assigned_session_id, 'ATTENDANCE', 'SUA');
  if not exists (select from app.session_content where session_id = s.id and homework_text is not null) then
    perform app.raise_error('HMT_KHONG_CO_BTVN_DE_CHAM', 'Buổi này không giao BTVN.');
  end if;
  perform app.assert_homework_entry(p_status_code, v_score);
  if p_status_code not in ('DA_CHAM', 'LAM_CHUA_XONG') then
    v_score := null;
  end if;
  select version, status_code into v_current, v_cur_status from app.homework_result where session_id = s.id and student_id = p_student_id for update;
  if v_cur_status is null then
    -- Chưa có dòng: chỉ em có mặt ở buổi giao bài mới có bài (R-GV-11).
    if not exists (select from app.session_attendance sa
                    where sa.session_id = s.id and sa.student_id = p_student_id and sa.is_active and sa.teacher_status_code in ('CO_MAT', 'DI_MUON')) then
      perform app.raise_error('HMT_EM_KHONG_CO_MAT', 'Em không có mặt ở buổi giao bài nên không có bài để cập nhật.');
    end if;
  elsif v_cur_status <> 'NOP_SAU' then
    perform app.raise_error('HMT_BTVN_DA_CHAM', 'Chỉ cập nhật được bài đang ở trạng thái Nộp sau.');
  end if;
  if p_expected_version is not null and p_expected_version is distinct from coalesce(v_current, 0) then
    perform app.raise_error('HMT_XUNG_DOT', 'Ô này vừa được người khác sửa, tải lại để xem.');
  end if;
  insert into app.homework_result (session_id, branch_id, student_id, status_code, score, note)
  values (s.id, s.branch_id, p_student_id, p_status_code, v_score, nullif(btrim(p_note), ''))
  on conflict (session_id, student_id) do update
    set status_code = excluded.status_code, score = excluded.score, note = excluded.note, version = app.homework_result.version + 1;
end;
$function$;
revoke all on function app.update_late_homework(uuid, uuid, text, numeric, text, integer) from public, anon;
grant execute on function app.update_late_homework(uuid, uuid, text, numeric, text, integer) to authenticated;

-- app.lms_save_grade: chép bản mới nhất, điểm đổi sang numeric.
drop function app.lms_save_grade(uuid, uuid, text, integer, text, integer);
create or replace function app.lms_save_grade(p_assignment_id uuid, p_student_id uuid, p_status text, p_score numeric, p_note text DEFAULT NULL::text, p_version integer DEFAULT NULL::integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  a app.lms_assignment;
  m app.lms_submission;
  v_score numeric := p_score;
  v_current integer;
  v_submitted boolean;
  v_absent boolean;
  v_new integer;
begin
  a := app.lms_assert_assignment(p_assignment_id, 'SUA');
  if a.status = 'DA_GO' then
    perform app.raise_error('HMT_LMS_DA_GO', 'Bài này đã gỡ, không chấm được.');
  end if;
  if not exists (select from app.lms_assignment_target t where t.assignment_id = a.id and t.student_id = p_student_id) then
    perform app.raise_error('HMT_LMS_EM_KHONG_NHAN_BAI', 'Em này không nhận bài giao này.');
  end if;
  -- Luật R-GV-11: trạng thái hợp lệ, điểm đúng thang và bước (tham số homework_max_score, homework_score_step) đúng trạng thái.
  perform app.assert_homework_entry(p_status, p_score);
  -- Luật Q5: trạng thái không có điểm thì bỏ điểm đã chọn.
  if p_status not in ('DA_CHAM', 'LAM_CHUA_XONG') then
    v_score := null;
  end if;
  select * into m from app.lms_submission where assignment_id = a.id and student_id = p_student_id for update;
  v_submitted := m.submitted_at is not null;
  v_absent := app.lms_student_absent(a.session_id, p_student_id);
  -- Luật R-LMS-02, Q6: em chưa nộp thì không có gì để chấm điểm.
  if not v_submitted and p_status in ('DA_CHAM', 'LAM_CHUA_XONG') then
    perform app.raise_error('HMT_LMS_CHUA_NOP_BAI', 'Em chưa nộp bài: chỉ chọn được Nộp sau hoặc Không làm.');
  end if;
  if not v_submitted and p_status = 'KHONG_AP_DUNG' and not v_absent then
    perform app.raise_error('HMT_LMS_CHUA_NOP_BAI', 'Em có mặt buổi giao bài mà chưa nộp: chỉ chọn được Nộp sau hoặc Không làm.');
  end if;
  -- Luật Q-243: dòng BTVN đã bị người khác sửa kể từ lúc mở màn thì từ chối, không ghi đè lặng lẽ.
  select version into v_current from app.homework_result where session_id = a.session_id and student_id = p_student_id for update;
  if p_version is not null and p_version is distinct from coalesce(v_current, 0) then
    perform app.raise_error('HMT_XUNG_DOT', 'Em này vừa được người khác chấm, tải lại để xem.');
  end if;
  insert into app.homework_result (session_id, branch_id, student_id, status_code, score, note)
  values (a.session_id, a.branch_id, p_student_id, p_status, v_score, nullif(btrim(p_note), ''))
  on conflict (session_id, student_id) do update
    set status_code = excluded.status_code, score = excluded.score, note = excluded.note, version = app.homework_result.version + 1
  returning version into v_new;
  -- Luật R-LMS-03: chấm xong thì đóng dấu (khoá bài nộp); «Nộp sau» còn chờ nên chưa đóng dấu.
  insert into app.lms_submission (assignment_id, student_id, graded_at)
  values (a.id, p_student_id, case when p_status = 'NOP_SAU' then null else now() end)
  on conflict (assignment_id, student_id) do update
    set graded_at = case when p_status = 'NOP_SAU' then null else now() end, version = app.lms_submission.version + 1;
  return jsonb_build_object('version', v_new);
end;
$function$;
revoke all on function app.lms_save_grade(uuid, uuid, text, numeric, text, integer) from public, anon;
grant execute on function app.lms_save_grade(uuid, uuid, text, numeric, text, integer) to authenticated;

-- app.save_homework_grading: chép bản mới nhất, điểm đổi sang numeric (chữ ký không đổi).
create or replace function app.save_homework_grading(p_session_id uuid, p_items jsonb, p_complete boolean DEFAULT true)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  s app.class_session;
  v_hw jsonb;
  e jsonb;
  v_student uuid;
  v_status text;
  v_score numeric;
  v_prev uuid;
  v_current integer;
  v_expected integer;
  v_n integer := 0;
begin
  s := app.assert_session_access(p_session_id, 'ATTENDANCE', 'SUA');
  perform app.assert_teacher_or_proxy(s);
  if s.status_code = 'DONE' then
    perform app.raise_error('HMT_BUOI_DA_DONE', 'Buổi đã Done: giáo viên không sửa nữa. Bài Nộp sau thì cập nhật ở Cần làm.');
  end if;
  if s.status_code <> 'DA_CHOT' then
    perform app.raise_error('HMT_BUOI_CHUA_CHOT', 'Buổi chưa chốt danh sách nên chưa chấm được.');
  end if;
  v_hw := app.homework_progress(s.id);
  if (v_hw ->> 'state') <> 'CAN_CHAM' then
    perform app.raise_error('HMT_KHONG_CO_BTVN_DE_CHAM', 'Buổi trước không giao BTVN (hoặc đây là buổi đầu của lớp) nên không có gì để chấm.');
  end if;
  v_prev := (v_hw ->> 'prev_session_id')::uuid;
  for e in select * from jsonb_array_elements(coalesce(p_items, '[]'::jsonb)) loop
    v_student := (e ->> 'student_id')::uuid;
    v_status := e ->> 'status_code';
    v_score := nullif(e ->> 'score', '')::numeric;
    v_expected := nullif(e ->> 'expected_version', '')::integer;
    perform app.assert_homework_entry(v_status, v_score);
    if v_status not in ('DA_CHAM', 'LAM_CHUA_XONG') then
      v_score := null;
    end if;
    if not exists (select from app.session_attendance sa
                    where sa.session_id = s.id and sa.student_id = v_student and sa.is_active and sa.teacher_status_code in ('CO_MAT', 'DI_MUON')) then
      perform app.raise_error('HMT_EM_KHONG_CO_MAT', 'Chỉ chấm BTVN cho em có mặt trong buổi này.');
    end if;
    select version into v_current from app.homework_result where session_id = v_prev and student_id = v_student for update;
    -- Luật Q-243: dòng đã bị người khác sửa kể từ lúc mở màn thì từ chối, không ghi đè lặng lẽ.
    if v_expected is not null and v_expected is distinct from coalesce(v_current, 0) then
      perform app.raise_error('HMT_XUNG_DOT', 'Ô này vừa được người khác sửa, tải lại để xem.');
    end if;
    insert into app.homework_result (session_id, branch_id, student_id, status_code, score, note, graded_session_id)
    values (v_prev, s.branch_id, v_student, v_status, v_score, nullif(btrim(e ->> 'note'), ''), s.id)
    on conflict (session_id, student_id) do update
      set status_code = excluded.status_code, score = excluded.score, note = excluded.note, graded_session_id = excluded.graded_session_id,
          version = app.homework_result.version + 1;
    v_n := v_n + 1;
  end loop;
  -- A-23-12: bước giáo viên vừa lưu có thể là bước cuối; đủ bốn bước và buổi đã kết thúc thì Done ngay (QĐ-Đ21, anh chốt 23/11).
  -- Chat 09/12 03:14: tự lưu gửi p_complete = false, không chốt buổi giữa lúc giáo viên còn chấm.
  if p_complete then
    perform app.complete_session_if_ready(p_session_id);
  end if;
  return v_n;
end;
$function$;

-- app.lms_save_grades: chấm nhiều em một lần, điểm đổi sang numeric (gọi app.lms_save_grade bản mới).
create or replace function app.lms_save_grades(p_assignment_id uuid, p_items jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  it jsonb;
  v_n integer := 0;
  v_name text;
  v_msg text;
  v_hint text;
begin
  if p_items is null or jsonb_typeof(p_items) <> 'array' or jsonb_array_length(p_items) = 0 then
    perform app.raise_error('HMT_THAM_SO_SAI', 'Chưa có dòng nào để lưu.');
  end if;
  -- Quyền Sửa kiểm một lần ở đầu để lỗi quyền không bị gắn tên em.
  perform app.lms_assert_assignment(p_assignment_id, 'SUA');
  for it in select * from jsonb_array_elements(p_items) loop
    begin
      perform app.lms_save_grade(
        p_assignment_id, (it ->> 'student_id')::uuid, it ->> 'status_code', (it ->> 'score')::numeric,
        it ->> 'note', (it ->> 'expected_version')::integer);
      v_n := v_n + 1;
    exception when sqlstate 'P0001' then
      get stacked diagnostics v_msg = message_text, v_hint = pg_exception_hint;
      select full_name into v_name from app.student where id = (it ->> 'student_id')::uuid;
      perform app.raise_error(coalesce(v_hint, 'HMT_THAM_SO_SAI'), coalesce(v_name, 'Một em') || ': ' || v_msg);
    end;
  end loop;
  return jsonb_build_object('saved', v_n);
end;
$function$;

-- app.teacher_class_score_series: xem mục 5b ở đầu tệp.
CREATE OR REPLACE FUNCTION app.teacher_class_score_series(p_class_id uuid, p_limit integer DEFAULT NULL::integer, p_from date DEFAULT NULL::date, p_to date DEFAULT NULL::date)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_limit integer;
  v_ids uuid[];
begin
  perform app.assert_teacher_class_access(p_class_id);
  v_limit := least(greatest(coalesce(p_limit, app.get_setting_int('list_page_size_default')), 1), app.get_setting_int('list_page_size_max'));
  v_ids := app.teacher_class_scope_sessions(p_class_id, p_from, p_to);
  return (
    with page as (
      select s.id, s.session_no, s.session_date, s.start_time, s.type_code from app.class_session s
       where s.id = any (v_ids) order by s.session_date desc, s.start_time desc, s.id limit v_limit
    ), pids as (select coalesce(array_agg(page.id), '{}') as ids from page),
    hw as (
      -- Điểm BTVN: chỉ bài đã có điểm (đã chấm, làm chưa xong).
      select f.session_id, round(avg(f.homework_score), 2) as v -- allow-number: làm tròn điểm
        from app.session_student_facts((select ids from pids)) f
       where f.homework_score is not null group by f.session_id
    ), g as (
      select v.session_id, v.group_code, round(avg(v.score), 2) as v -- allow-number: làm tròn điểm
        from app.session_review_facts((select ids from pids)) v group by v.session_id, v.group_code
    ), ex as (
      -- Điểm kiểm tra: bài đã chấm của em có mặt, còn trong danh sách buổi.
      select es.session_id, round(avg(es.total_score), 2) as v -- allow-number: làm tròn điểm
        from app.exam_score es
        join app.session_attendance sa on sa.id = es.attendance_id and sa.is_active and sa.teacher_status_code in ('CO_MAT', 'DI_MUON')
       where es.session_id in (select page.id from page) and es.graded group by es.session_id
    )
    select jsonb_build_object(
      'scale', jsonb_build_object('review_max', 5, 'homework_max', app.get_setting_numeric('homework_max_score')), -- allow-number: thang nhận xét 1–5 cố định (R-V2-19); thang BTVN theo tham số (R-GV-11)
      'rows', coalesce((select jsonb_agg(jsonb_build_object(
                  'session_id', p.id, 'session_no', p.session_no, 'session_date', p.session_date, 'type_code', p.type_code,
                  'homework_avg', (select hw.v from hw where hw.session_id = p.id),
                  'test_avg', (select ex.v from ex where ex.session_id = p.id),
                  'test_max', (select se.max_score from app.session_exam se where se.session_id = p.id),
                  'THAI_DO', (select g.v from g where g.session_id = p.id and g.group_code = 'THAI_DO'),
                  'TIEP_THU', (select g.v from g where g.session_id = p.id and g.group_code = 'TIEP_THU'),
                  'VAN_DUNG', (select g.v from g where g.session_id = p.id and g.group_code = 'VAN_DUNG'))
                  order by p.session_date, p.start_time, p.id) from page p), '[]'::jsonb)));
end;
$function$;
