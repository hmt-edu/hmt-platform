-- Mig 905 (Code E, 20/12/2026; KHO 10.1; Q-58 anh Trường chốt 19:27, 19:53 20/12): tình trạng bài kiểm tra từng em; chấm kiểm tra chỉ còn Điểm tổng.
-- Luật (docs/spec/04: R-V2-20, R-GV-04):
--   1. Tình trạng: Đã làm bài (DA_LAM), Kiểm tra bù (KIEM_TRA_BU), Vắng (VANG). Chưa chọn thì suy từ điểm danh: em vắng là Vắng, còn lại là Đã làm bài.
--      Thầy cô đổi được, kể cả Vắng sang Đã làm bài. Chỉ lưu khi KHÁC mức suy ra, nên đổi điểm danh thì tình trạng đi theo và R-GV-04 giữ nguyên
--      (đổi em đã chấm sang Vắng ở điểm danh: điểm giữ trong dữ liệu nhưng không tính; về Có mặt thì hiện lại).
--   2. Điểm chỉ có ở em Đã làm bài; chọn Kiểm tra bù hoặc Vắng thì bỏ điểm.
--   3. Buổi chấm xong khi không còn em Đã làm bài mà chưa có điểm. Kiểm tra bù, Vắng không chặn.
--   4. Bỏ đường nhập theo 3 nhóm. Cột nhóm và dữ liệu đã chấm giữ nguyên, đọc theo điểm tổng.
-- Quyền không đổi. Không thêm chỉ mục: cột mới chỉ đọc kèm dòng điểm đã tìm theo khoá chính (attendance_id) hoặc exam_score_session_idx.

alter table app.exam_score
  add column work_status_code text constraint exam_score_work_status_check check (work_status_code in ('DA_LAM', 'KIEM_TRA_BU', 'VANG')),
  -- Luật 2: em không làm bài thì không có điểm.
  add constraint exam_score_no_work_no_score check (work_status_code is null or work_status_code = 'DA_LAM' or (not graded and total_score is null));
comment on column app.exam_score.work_status_code is
  'Tình trạng bài kiểm tra do thầy cô chọn: DA_LAM, KIEM_TRA_BU, VANG. Trống = theo điểm danh (app.exam_work_status).';

-- app.exam_work_status(điểm danh, tình trạng đã chọn): tình trạng bài kiểm tra đang có hiệu lực của một em (luật 1). Nội bộ.
-- Em chưa điểm danh và chưa chọn: null (R-GV-04: chưa điểm danh thì chưa chấm).
create function app.exam_work_status(p_attendance_code text, p_work_status_code text)
returns text
language sql
immutable
set search_path = ''
as $$
  select coalesce(p_work_status_code,
                  case when p_attendance_code is null then null
                       when p_attendance_code in ('CO_MAT', 'DI_MUON') then 'DA_LAM'
                       else 'VANG' end);
$$;

-- app.exam_total_of(cấu hình buổi, dòng gửi lên): điểm tổng hợp lệ của một em (luật 4: chỉ nhận total). Nội bộ, thay app.exam_resolve_scores.
create function app.exam_total_of(p_exam app.session_exam, p_entry jsonb)
returns numeric
language plpgsql
immutable
set search_path = ''
as $$
declare
  v_total numeric := nullif(p_entry ->> 'total', '')::numeric;
begin
  if v_total is null then
    perform app.raise_error('HMT_DIEM_KHONG_HOP_LE', 'Cần nhập điểm tổng của em. Nếu màn còn ba ô Nhớ, Hiểu, Vận dụng thì tải lại trang.');
  end if;
  if v_total < 0 or v_total > p_exam.max_score then
    perform app.raise_error('HMT_DIEM_VUOT_TOI_DA', format('Điểm phải từ 0 đến %s.', replace(trim_scale(p_exam.max_score)::text, '.', ',')));
  end if;
  return v_total;
end;
$$;

-- app.set_exam_scores(buổi, [{student_id, total?, status_code?}]): ghi điểm và tình trạng bài kiểm tra. Ai gọi: người được phân công, buổi Chốt lịch
-- (app.assert_review_writable). Kết quả: số em đã xử lý.
--   status_code bỏ trống: giữ tình trạng đang có, phải là Đã làm bài và phải có total (lời gọi cũ).
--   status_code = DA_LAM: có total thì chấm; total gửi null thì về Chưa chấm; không gửi total thì giữ điểm đang có.
--   status_code = KIEM_TRA_BU, VANG: bỏ điểm; gửi kèm total thì chặn.
create or replace function app.set_exam_scores(p_session_id uuid, p_items jsonb)
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
  s app.class_session;
  ex app.session_exam;
  e jsonb;
  sa app.session_attendance;
  v_old app.exam_score;
  v_pick text;
  v_default text;
  v_status text;
  v_total numeric;
  v_n integer := 0;
begin
  s := app.assert_review_writable(p_session_id, true);
  select * into ex from app.session_exam where session_id = p_session_id;
  if ex.session_id is null then
    perform app.raise_error('HMT_KIEM_TRA_CHUA_CAU_HINH', 'Buổi kiểm tra chưa đặt điểm tối đa và cách nhập điểm.');
  end if;
  for e in select * from jsonb_array_elements(coalesce(p_items, '[]'::jsonb)) loop
    select * into sa from app.session_attendance x
     where x.session_id = p_session_id and x.student_id = (e ->> 'student_id')::uuid and x.is_active;
    -- Luật R-GV-04: em chưa điểm danh thì chưa chấm được.
    if sa.id is null or sa.teacher_status_code is null then
      perform app.raise_error('HMT_EM_KHONG_CO_MAT', 'Em chưa được điểm danh trong buổi này nên chưa chấm được.');
    end if;
    select * into v_old from app.exam_score where attendance_id = sa.id for update;
    v_pick := nullif(e ->> 'status_code', '');
    if v_pick is not null and v_pick not in ('DA_LAM', 'KIEM_TRA_BU', 'VANG') then
      perform app.raise_error('HMT_TINH_TRANG_BAI_SAI', 'Tình trạng bài kiểm tra là Đã làm bài, Kiểm tra bù hoặc Vắng.');
    end if;
    v_default := app.exam_work_status(sa.teacher_status_code, null);
    v_status := coalesce(v_pick, app.exam_work_status(sa.teacher_status_code, v_old.work_status_code));

    -- Luật 2: chỉ em Đã làm bài mới có điểm; em vắng không tự nhận 0.
    if v_status <> 'DA_LAM' then
      if v_pick is null or nullif(e ->> 'total', '') is not null then
        perform app.raise_error(case when v_pick is null and v_old.work_status_code is null then 'HMT_EM_KHONG_CO_MAT' else 'HMT_EM_CHUA_LAM_BAI' end,
                                'Em chưa làm bài kiểm tra nên không nhập điểm. Chọn «Đã làm bài» trước.');
      end if;
      v_total := null;
    elsif v_pick is null or nullif(e ->> 'total', '') is not null then
      v_total := app.exam_total_of(ex, e);
    elsif e ? 'total' then
      v_total := null;
    else
      v_total := case when v_old.graded then v_old.total_score end;
    end if;

    -- Luật 1: chỉ lưu tình trạng khi khác mức suy từ điểm danh. Không có gì để lưu thì không tạo dòng.
    v_pick := nullif(v_status, v_default);
    if v_old.attendance_id is not null or v_pick is not null or v_total is not null then
      insert into app.exam_score (attendance_id, session_id, branch_id, total_score, graded, work_status_code)
      values (sa.id, p_session_id, s.branch_id, v_total, v_total is not null, v_pick)
      on conflict (attendance_id) do update
        set total_score = excluded.total_score, graded = excluded.graded, work_status_code = excluded.work_status_code,
            -- Luật 4: điểm 3 nhóm đã chấm giữ khi tổng không đổi; tổng đổi thì ba ô cũ không còn khớp nên bỏ.
            memory_score = case when exam_score.total_score = excluded.total_score then exam_score.memory_score end,
            understand_score = case when exam_score.total_score = excluded.total_score then exam_score.understand_score end,
            apply_score = case when exam_score.total_score = excluded.total_score then exam_score.apply_score end;
    end if;
    v_n := v_n + 1;
  end loop;
  return v_n;
end;
$$;

-- app.correct_exam_score_after_done: chép bản mới nhất (mig 305). Đổi: chỉ nhận điểm tổng; em Kiểm tra bù làm bài sau khi buổi Done thì nhập điểm được và thành Đã làm bài.
create or replace function app.correct_exam_score_after_done(p_session_id uuid, p_student_id uuid, p_entry jsonb, p_reason_code text, p_note text default null)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  s app.class_session;
  ex app.session_exam;
  sa app.session_attendance;
  v_status text;
  v_total numeric;
  v_requires_note boolean;
begin
  select * into s from app.class_session where id = p_session_id;
  if s.id is null then
    perform app.raise_error('HMT_KHONG_TIM_THAY', 'Không tìm thấy buổi học.');
  end if;
  perform app.assert_can('ATTENDANCE', 'DUYET', s.branch_id);
  if s.status_code <> 'DONE' or not app.session_is_exam(s) then
    perform app.raise_error('HMT_BUOI_CHUA_DONE', 'Chỉ sửa điểm sau Done cho buổi kiểm tra đã Done. Buổi chưa Done thì giáo viên sửa.');
  end if;
  perform app.assert_catalog_code_active('HOURS_ADJUST_REASON', p_reason_code);
  select requires_note into v_requires_note from app.catalog_item where catalog_code = 'HOURS_ADJUST_REASON' and code = p_reason_code;
  if v_requires_note and btrim(coalesce(p_note, '')) = '' then
    perform app.raise_error('HMT_CAN_GHI_CHU', 'Lý do "Khác" cần ghi chú.');
  end if;
  select * into ex from app.session_exam where session_id = p_session_id;
  select * into sa from app.session_attendance x where x.session_id = p_session_id and x.student_id = p_student_id and x.is_active;
  -- Luật (mig 905): em Vắng thì không có điểm để sửa; em Kiểm tra bù được nhập điểm sau.
  v_status := app.exam_work_status(sa.teacher_status_code, (select es.work_status_code from app.exam_score es where es.attendance_id = sa.id));
  if sa.id is null or coalesce(v_status, 'VANG') = 'VANG' then
    perform app.raise_error('HMT_EM_KHONG_CO_MAT', 'Chỉ sửa điểm của em đã làm bài hoặc kiểm tra bù.');
  end if;
  v_total := app.exam_total_of(ex, p_entry);
  insert into app.exam_score (attendance_id, session_id, branch_id, total_score, graded, work_status_code,
                              correction_reason_code, correction_note)
  values (sa.id, p_session_id, s.branch_id, v_total, true, nullif('DA_LAM', app.exam_work_status(sa.teacher_status_code, null)),
          p_reason_code, nullif(btrim(p_note), ''))
  on conflict (attendance_id) do update set total_score = excluded.total_score, graded = true, work_status_code = excluded.work_status_code,
         memory_score = case when exam_score.total_score = excluded.total_score then exam_score.memory_score end,
         understand_score = case when exam_score.total_score = excluded.total_score then exam_score.understand_score end,
         apply_score = case when exam_score.total_score = excluded.total_score then exam_score.apply_score end,
         correction_reason_code = excluded.correction_reason_code, correction_note = excluded.correction_note;
end;
$$;

-- Không còn ai gọi: hàm tính điểm theo 3 nhóm.
drop function app.exam_resolve_scores(app.session_exam, jsonb);

-- app.exam_grading_sheet: chép bản mới nhất (mig 306). Đổi: thêm is_trial, exam_status_code, exam_status_by_attendance; điểm chỉ trả khi em Đã làm bài; cách nhập luôn là Điểm tổng (luật 4).
create or replace function app.exam_grading_sheet(p_session_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  s app.class_session;
  c app.class;
begin
  s := app.assert_session_access(p_session_id, 'ATTENDANCE', 'XEM');
  select * into c from app.class where id = s.class_id;
  return jsonb_build_object(
    'session', jsonb_build_object('session_id', s.id, 'status_code', s.status_code, 'type_code', s.type_code, 'review_form', s.review_form, 'session_no', s.session_no,
                                  'session_date', s.session_date, 'start_time', s.start_time, 'end_time', s.end_time, 'class_code', c.code,
                                  'subject_name', (select ci.name from app.catalog_item ci where ci.catalog_code = 'SUBJECT' and ci.code = c.subject_code)),
    'exam', (select jsonb_build_object('scope_text', e.scope_text, 'max_score', e.max_score, 'entry_mode', 'TONG',
                                       'max_memory', 0, 'max_understand', 0, 'max_apply', 0)
               from app.session_exam e where e.session_id = s.id),
    'students', coalesce((
      select jsonb_agg(jsonb_build_object(
               'student_id', sa.student_id, 'full_name', st.full_name, 'is_trial', sa.is_trial, 'attendance_code', sa.teacher_status_code,
               'attendance_name', (select ci.name from app.catalog_item ci where ci.catalog_code = 'ATTENDANCE_STATUS' and ci.code = sa.teacher_status_code),
               -- Luật 1 (mig 905): chưa chọn thì suy từ điểm danh; em chưa điểm danh hiện như Đã làm bài.
               'exam_status_code', coalesce(app.exam_work_status(sa.teacher_status_code, es.work_status_code), 'DA_LAM'),
               'exam_status_by_attendance', es.work_status_code is null,
               'score', case when es.attendance_id is null or app.exam_work_status(sa.teacher_status_code, es.work_status_code) is distinct from 'DA_LAM' then null
                             else jsonb_build_object('total', es.total_score, 'memory', es.memory_score, 'understand', es.understand_score,
                                                     'apply', es.apply_score, 'graded', es.graded) end,
               'comment', sr.teacher_comment, 'improvement', sr.improvement_note)
             order by st.full_name)
        from app.session_attendance sa join app.student st on st.id = sa.student_id
        left join app.exam_score es on es.attendance_id = sa.id
        left join app.session_student_review sr on sr.attendance_id = sa.id
       where sa.session_id = s.id and sa.is_active), '[]'::jsonb));
end;
$$;

-- app.set_student_review_note: chép bản mới nhất (mig 688). Đổi: buổi Kiểm tra ghi nhận xét được cho mọi em đã điểm danh (ví dụ «Hẹn kiểm tra bù buổi 17»); buổi thường giữ nguyên.
create or replace function app.set_student_review_note(p_session_id uuid, p_student_id uuid, p_comment text, p_improvement text default null)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  s app.class_session;
  v_att uuid;
begin
  s := app.assert_session_access(p_session_id, 'ATTENDANCE', 'SUA');
  perform app.assert_teacher_or_proxy(s);
  if s.status_code = 'DONE' then
    perform app.raise_error('HMT_BUOI_DA_DONE', 'Buổi đã Done: giáo viên không sửa nhận xét, điểm. Tạo ticket cho vận hành để sửa kèm lý do.');
  end if;
  select id into v_att from app.session_attendance
   where session_id = p_session_id and student_id = p_student_id and is_active
     and case when app.session_is_exam(s) then teacher_status_code is not null else teacher_status_code in ('CO_MAT', 'DI_MUON') end;
  if v_att is null then
    perform app.raise_error('HMT_EM_KHONG_CO_MAT', 'Chỉ nhận xét em có mặt trong buổi.');
  end if;
  insert into app.session_student_review (attendance_id, session_id, branch_id, teacher_comment, improvement_note)
  values (v_att, p_session_id, s.branch_id, nullif(btrim(p_comment), ''), nullif(btrim(p_improvement), ''))
  on conflict (attendance_id) do update set teacher_comment = excluded.teacher_comment, improvement_note = excluded.improvement_note;
end;
$$;

-- app.session_review_missing: chép bản mới nhất (mig 686). Đổi: buổi Kiểm tra đếm em Đã làm bài chưa có điểm (luật 3).
create or replace function app.session_review_missing(p_session app.class_session)
returns text[]
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_out text[] := '{}';
  v_hw jsonb;
  v_n integer;
begin
  -- Luật Q-272, R-GV-11: chấm BTVN buổi trước (chỉ khi buổi trước có giao).
  v_hw := app.homework_progress(p_session.id);
  if (v_hw ->> 'state') = 'CAN_CHAM' and (v_hw ->> 'done')::integer < (v_hw ->> 'present')::integer then
    v_out := v_out || format('Giáo viên chưa chấm BTVN buổi trước cho %s em.', (v_hw ->> 'present')::integer - (v_hw ->> 'done')::integer);
  end if;
  if app.session_is_exam(p_session) then
    -- Luật R-V2-20 (mig 905): không còn em Đã làm bài mà chưa có điểm; Kiểm tra bù, Vắng không chặn.
    if not exists (select from app.session_exam where session_id = p_session.id) then
      return v_out || 'Buổi kiểm tra chưa đặt điểm tối đa và cách nhập điểm.'::text;
    end if;
    select count(*) into v_n from app.session_attendance sa left join app.exam_score es on es.attendance_id = sa.id
     where sa.session_id = p_session.id and sa.is_active
       and app.exam_work_status(sa.teacher_status_code, es.work_status_code) = 'DA_LAM' and not coalesce(es.graded, false);
    if v_n > 0 then
      v_out := v_out || format('Giáo viên chưa chấm điểm kiểm tra %s em.', v_n);
    end if;
    return v_out;
  end if;
  -- Luật R-V2-19, R-GV-04: mọi em có mặt, đi muộn không còn ô Chưa đánh giá ở tiêu chí đang bật.
  if not exists (select from app.session_review_criterion where session_id = p_session.id and enabled) then
    return v_out || 'Giáo viên chưa mở phần nhận xét của buổi.'::text;
  end if;
  select count(*) into v_n
    from app.session_attendance sa
    join app.session_review_criterion rc on rc.session_id = sa.session_id and rc.enabled
   where sa.session_id = p_session.id and sa.is_active and sa.teacher_status_code in ('CO_MAT', 'DI_MUON')
     and not exists (select from app.session_review_score sc
                      where sc.attendance_id = sa.id and sc.session_criterion_id = rc.id and sc.state <> 'CHUA_DANH_GIA');
  if v_n > 0 then
    v_out := v_out || format('Còn %s ô nhận xét chưa đánh giá.', v_n);
  end if;
  return v_out;
end;
$$;

-- app.session_progress: chép bản mới nhất (mig 892). Đổi: buổi Kiểm tra đếm review theo em Đã làm bài (luật 3); số em đã xuất vẫn theo em có mặt.
create or replace function app.session_progress(p_session app.class_session)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_exam boolean := app.session_is_exam(p_session);
  v_att_total integer;
  v_att_done integer;
  v_present integer;
  v_to_review integer;
  v_reviewed integer;
  v_exported integer;
  v_mismatch integer;
  v_hw jsonb;
  v_report app.session_class_report;
begin
  select count(*),
         count(*) filter (where a.teacher_status_code is not null),
         count(*) filter (where a.present),
         count(*) filter (where a.to_review),
         count(*) filter (where a.to_review and a.reviewed),
         count(*) filter (where a.present and a.exported),
         count(*) filter (where a.teacher_status_code is not null and a.ops_status_code is not null
                            and a.ops_status_code <> a.teacher_status_code)
    into v_att_total, v_att_done, v_present, v_to_review, v_reviewed, v_exported, v_mismatch
    from (
      select sa.teacher_status_code, sa.ops_status_code,
             sa.teacher_status_code in ('CO_MAT', 'DI_MUON') as present,
             -- Luật (mig 905): buổi kiểm tra phải chấm em Đã làm bài; buổi thường phải nhận xét em có mặt, đi muộn.
             case when v_exam then app.exam_work_status(sa.teacher_status_code, (select es.work_status_code from app.exam_score es where es.attendance_id = sa.id)) = 'DA_LAM'
                  else sa.teacher_status_code in ('CO_MAT', 'DI_MUON') end as to_review,
             -- Luật R-V2-20: buổi kiểm tra đủ khi em đã được chấm điểm.
             -- Luật R-V2-19, R-GV-04: buổi thường đủ khi có tiêu chí đang bật và không còn ô Chưa đánh giá.
             case when v_exam then exists (select from app.exam_score es where es.attendance_id = sa.id and es.graded)
                  else exists (select from app.session_review_criterion rc where rc.session_id = sa.session_id and rc.enabled)
                       and not exists (select from app.session_review_criterion rc
                                        where rc.session_id = sa.session_id and rc.enabled
                                          and not exists (select from app.session_review_score sc
                                                           where sc.attendance_id = sa.id and sc.session_criterion_id = rc.id
                                                             and sc.state <> 'CHUA_DANH_GIA')) end as reviewed,
             -- Luật R-V2-38: một cờ Đã xuất cho mỗi em mỗi buổi.
             coalesce((select r.exported from app.session_student_review r where r.attendance_id = sa.id), false) as exported
        from app.session_attendance sa
       where sa.session_id = p_session.id and sa.is_active
    ) a;
  -- Luật R-GV-10, R-GV-11, R-V2-35: chấm BTVN buổi trước chỉ khi buổi trước có giao.
  v_hw := app.homework_progress(p_session.id);
  -- Luật «Báo cáo lớp» (BA Cổng GV 7.5, C-30-05): cờ mức buổi. Hạn gửi tính ở session_labels: hàm này còn được trigger ghi giờ gọi
  -- dưới vai không đọc được tham số.
  select * into v_report from app.session_class_report r where r.session_id = p_session.id;
  return jsonb_build_object(
    'attendance_done', v_att_done, 'attendance_total', v_att_total,
    'content_done', v_exam or app.session_has_content(p_session.id),
    'review_done', v_reviewed, 'review_total', v_to_review, 'is_exam', v_exam,
    'homework_state', v_hw ->> 'state',
    'homework_done', case when v_hw ->> 'state' = 'CAN_CHAM' then (v_hw ->> 'done')::integer else 0 end,
    'homework_total', case when v_hw ->> 'state' = 'CAN_CHAM' then (v_hw ->> 'present')::integer else 0 end,
    'homework_graded', case when v_hw ->> 'state' = 'CAN_CHAM' then (v_hw ->> 'graded')::integer else 0 end,
    'exported_done', v_exported, 'exported_total', v_present,
    'class_report_exported_at', v_report.last_exported_at,
    'class_report_exported_by_name', case when v_report.id is not null then app.staff_display_name(v_report.last_exported_by) end,
    'mismatch', v_mismatch);
end;
$$;

-- app.session_overview_base: chép bản mới nhất (mig 892). Đổi: bước chấm của buổi Kiểm tra tính theo em Đã làm bài (luật 3).
create or replace function app.session_overview_base(p_session_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  s app.class_session;
  c app.class;
  v_total integer;
  v_marked integer;
  v_homework text;
  v_lines jsonb;
  v_scored integer;
  v_exam jsonb;
  v_present integer;
  v_graded integer;
  v_missing jsonb;
  v_hw jsonb;
  v_mode text;
begin
  s := app.assert_session_access(p_session_id, 'ATTENDANCE', 'XEM');
  select * into c from app.class where id = s.class_id;
  select count(*), count(teacher_status_code) into v_total, v_marked
    from app.session_attendance where session_id = s.id and is_active;
  select coalesce(jsonb_agg(l.line_text order by l.sort_order), '[]'::jsonb) into v_lines
    from app.session_content_line l where l.session_id = s.id and l.is_active;
  select homework_text, homework_mode into v_homework, v_mode from app.session_content where session_id = s.id;
  -- Buổi Kiểm tra: phạm vi kiến thức, điểm tối đa, cách nhập điểm do vận hành đặt (set_exam_config); giáo viên chỉ xem. Chưa đặt thì null.
  select jsonb_build_object('scope_text', e.scope_text, 'max_score', e.max_score, 'entry_mode', e.entry_mode,
                            'max_memory', e.max_memory, 'max_understand', e.max_understand, 'max_apply', e.max_apply)
    into v_exam from app.session_exam e where e.session_id = s.id;
  -- Số ô nhận xét đã chấm: màn GV-06 báo "sửa nội dung sau khi đã chấm" (điểm 9 tiêu chí không đổi khi sửa dòng nội dung, Q-245).
  select count(*) into v_scored from app.session_review_score where session_id = s.id and state <> 'CHUA_DANH_GIA';
  -- Bước chấm của GV-04 (R-GV-04, R-V2-20): em có mặt (Có mặt, Đi muộn) đã chấm đủ. Buổi thường: mọi tiêu chí đang bật đều có điểm hoặc trạng thái khác "Chưa đánh giá".
  -- Buổi Kiểm tra: đã chấm điểm. Kèm tên tối đa 10 em còn thiếu (giáo viên được thấy tên em trong lớp mình, R-GV-13).
  with present as (
    select sa.id, st.full_name,
           case when app.session_is_exam(s) then exists (select from app.exam_score es where es.attendance_id = sa.id and es.graded)
                else exists (select from app.session_review_criterion rc where rc.session_id = sa.session_id and rc.enabled)
                     and not exists (select from app.session_review_criterion rc
                                      where rc.session_id = sa.session_id and rc.enabled
                                        and not exists (select from app.session_review_score sc
                                                         where sc.attendance_id = sa.id and sc.session_criterion_id = rc.id and sc.state <> 'CHUA_DANH_GIA')) end as complete
      from app.session_attendance sa join app.student st on st.id = sa.student_id
     where sa.session_id = s.id and sa.is_active
       and case when app.session_is_exam(s)
                then app.exam_work_status(sa.teacher_status_code, (select es.work_status_code from app.exam_score es where es.attendance_id = sa.id)) = 'DA_LAM'
                else sa.teacher_status_code in ('CO_MAT', 'DI_MUON') end
  )
  select count(*), count(*) filter (where complete),
         coalesce((select jsonb_agg(m.full_name) from (select full_name from present where not complete order by full_name limit 10) m), '[]'::jsonb) -- allow-number: tối đa 10 tên em còn thiếu hiện trên màn
    into v_present, v_graded, v_missing from present;
  -- Bước chấm BTVN buổi trước (GV-04, GV-08, R-V2-35, R-GV-11): tiến độ do app.homework_progress tính (DAU_LOP, KHONG_GIAO: bỏ qua, không chặn).
  v_hw := app.homework_progress(s.id);
  return jsonb_build_object(
    'session_id', s.id, 'status_code', s.status_code, 'type_code', s.type_code, 'review_form', s.review_form,
    'type_name', (select ci.name from app.catalog_item ci where ci.catalog_code = 'SESSION_TYPE' and ci.code = s.type_code),
    'class_code', c.code,
    'subject_name', (select ci.name from app.catalog_item ci where ci.catalog_code = 'SUBJECT' and ci.code = c.subject_code),
    'session_no', s.session_no, 'session_date', s.session_date, 'start_time', s.start_time, 'end_time', s.end_time,
    'attendance_total', v_total, 'attendance_marked', v_marked,
    'content_lines', jsonb_array_length(v_lines), 'has_content', app.session_has_content(s.id),
    'lines', v_lines, 'homework_text', v_homework, 'homework_mode', v_mode,
    -- Nhận xét chung cả lớp (BA 7.2), null = chưa viết.
    'class_comment', (select sc.class_comment from app.session_content sc where sc.session_id = s.id), 'review_scored', v_scored, 'exam', v_exam,
    'grading_present', v_present, 'grading_done', v_graded, 'grading_missing', v_missing, 'prev_homework_state', v_hw ->> 'state', 'homework_present', (v_hw ->> 'present')::integer, 'homework_done', (v_hw ->> 'done')::integer, 'homework_graded', (v_hw ->> 'graded')::integer,
    'homework_missing', v_hw -> 'missing', 'prev_session_no', (v_hw ->> 'prev_session_no')::integer,
    -- Số phiên bản để chặn ghi đè (Q-243): giao diện gửi lại giá trị này khi lưu; 0 = chưa có nội dung nào.
    'content_version', coalesce((select sc.version from app.session_content sc where sc.session_id = s.id), 0),
    'deadline_at', app.session_ends_at(s.id) + make_interval(hours => app.get_setting_int('teacher_session_complete_hours', s.branch_id)::integer),
    'pending_reason', case when s.status_code = 'DONE' then null else app.session_pending_reason(s.id) end,
    -- Dấu Đúng hạn/Trễ hạn do hệ thống đóng lúc Done (R-GV-05); buổi chưa Done hoặc Done trước khi có cột thì null.
    'completion', case when s.completion_stamped_at is null then null
                       else jsonb_build_object('late', s.completion_late, 'late_hours', s.completion_late_hours, 'stamped_at', s.completion_stamped_at) end);
end;
$function$;

-- app.session_exam_graded: chép bản mới nhất (mig 756). Đổi: tính bài của em Đã làm bài thay vì em có mặt (trung bình, hạng, phổ điểm, hoạt động học sinh đọc hàm này).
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
                                  and sa.is_active and app.exam_work_status(sa.teacher_status_code, es.work_status_code) = 'DA_LAM'
   where es.session_id = p_session_id and es.graded;
$$;

-- app.student_exam_rows: chép bản mới nhất (mig 756). Thêm exam_status_code để màn hồ sơ phân biệt Kiểm tra bù với Vắng; em chưa có điểm vẫn trả score null, không phải 0.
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
           'exam_status_code', app.exam_work_status(sa.teacher_status_code, (select e.work_status_code from app.exam_score e where e.attendance_id = sa.id)),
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
   where s.id = any (p_ids) and app.session_is_exam(s);
$$;

-- app.teacher_class_score_series: chép bản mới nhất (mig 875). Đổi: trung bình điểm kiểm tra theo em Đã làm bài.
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
      -- Điểm kiểm tra: bài đã chấm của em Đã làm bài (mig 905), còn trong danh sách buổi.
      select es.session_id, round(avg(es.total_score), 2) as v -- allow-number: làm tròn điểm
        from app.exam_score es
        join app.session_attendance sa on sa.id = es.attendance_id and sa.is_active
                                      and app.exam_work_status(sa.teacher_status_code, es.work_status_code) = 'DA_LAM'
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

-- app.parent_message_hint: chép bản mới nhất (mig 305). Đổi: chỉ gợi ý theo điểm của em Đã làm bài.
create or replace function app.parent_message_hint(p_session_id uuid, p_student_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  s app.class_session;
  sa app.session_attendance;
  ex app.session_exam;
  v_kind text;
  v_value numeric;
  v_l4 numeric;
  v_l3 numeric;
  v_l2 numeric;
  v_level smallint;
begin
  s := app.assert_session_access(p_session_id, 'ATTENDANCE', 'XEM');
  select * into sa from app.session_attendance where session_id = p_session_id and student_id = p_student_id and is_active;
  if sa.id is null then
    perform app.raise_error('HMT_EM_KHONG_TRONG_DANH_SACH', 'Em không nằm trong danh sách buổi này.');
  end if;
  if app.session_is_exam(s) then
    v_kind := 'KIEM_TRA';
    select * into ex from app.session_exam where session_id = p_session_id;
    select es.total_score / ex.max_score * 100 into v_value -- allow-number: đổi điểm thành phần trăm
      from app.exam_score es where es.attendance_id = sa.id and es.graded
       and app.exam_work_status(sa.teacher_status_code, es.work_status_code) = 'DA_LAM';
    v_l4 := app.get_setting_numeric('parent_hint_exam_level4', s.branch_id);
    v_l3 := app.get_setting_numeric('parent_hint_exam_level3', s.branch_id);
    v_l2 := app.get_setting_numeric('parent_hint_exam_level2', s.branch_id);
  else
    v_kind := 'THUONG';
    v_value := app.review_average(sa.id);
    v_l4 := app.get_setting_numeric('parent_hint_regular_level4', s.branch_id);
    v_l3 := app.get_setting_numeric('parent_hint_regular_level3', s.branch_id);
    v_l2 := app.get_setting_numeric('parent_hint_regular_level2', s.branch_id);
  end if;
  if v_value is null then
    return jsonb_build_object('kind', v_kind, 'level', null, 'phrases', '[]'::jsonb);
  end if;
  v_level := case when v_value >= v_l4 then 4 when v_value >= v_l3 then 3 when v_value >= v_l2 then 2 else 1 end; -- allow-number: số mức gợi ý cố định 1 đến 4 (R-V2-39)
  return jsonb_build_object('kind', v_kind, 'level', v_level,
    'phrases', coalesce((select jsonb_agg(pp.phrase order by pp.seq) from app.parent_phrase pp where pp.kind = v_kind and pp.level = v_level), '[]'::jsonb));
end;
$$;

-- app.ph_home: chép bản mới nhất (mig 793). Đổi: đếm «nhận xét mới» chỉ em có mặt, khớp app.portal_reviews; em vắng buổi kiểm tra nay có thể có ghi chú của thầy cô nên nếu không lọc, số đếm sẽ lệch danh sách.
create or replace function app.ph_home()
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_today date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
  v_children jsonb := '[]'::jsonb;
  v_attention jsonb := '[]'::jsonb;
  v_ticket jsonb;
  c record;
  v_h jsonb;
  v_last jsonb;
  v_new integer;
begin
  -- Không phải phụ huynh hoặc phiên không còn hiệu lực: không có gì để hiện.
  if (select count(*) from app.portal_parent_ids()) = 0 then
    return jsonb_build_object('children', v_children, 'attention', v_attention);
  end if;

  for c in
    select s.id, s.full_name, s.code
      from app.student s
     where s.id in (select app.portal_student_ids())
       and app.feature_enabled('HOC_TAP', s.branch_id)
     order by s.full_name, s.code
  loop
    -- Giờ còn (cùng công thức ph_hours_orders).
    v_h := app.ph_hours_orders(c.id);
    -- Buổi gần nhất đã Done có điểm danh.
    select jsonb_build_object('date', x.session_date, 'class_code', x.class_code, 'status_name', x.status_name) into v_last
      from (select cs.session_date, cl.code as class_code,
                   (select i.name from app.catalog_item i where i.catalog_code = 'ATTENDANCE_STATUS' and i.code = a.teacher_status_code) as status_name
              from app.session_attendance a
              join app.class_session cs on cs.id = a.session_id and cs.status_code = 'DONE'
              join app.class cl on cl.id = cs.class_id
             where a.student_id = c.id and a.is_active
             order by cs.session_date desc, cs.start_time desc limit 1) x;
    -- Nhận xét mới: nhận xét có nội dung trong 14 ngày gần đây.
    select count(*) into v_new
      from app.session_attendance a
      join app.class_session cs on cs.id = a.session_id and cs.status_code = 'DONE' and cs.session_date >= v_today - 14 -- allow-number: cửa sổ «mới» theo khung PH01
      join app.session_student_review r on r.attendance_id = a.id
     -- Anh Trường chốt 05/12 (D-1205-07): buổi Done là đủ, không cần cờ «đã gửi» (parent_sent_at) nữa; nháp (buổi chưa Done) không đếm.
     where a.student_id = c.id and a.is_active and a.teacher_status_code in ('CO_MAT', 'DI_MUON')
       and nullif(btrim(coalesce(r.teacher_comment, '')), '') is not null;

    v_children := v_children || jsonb_build_object(
      'id', c.id, 'full_name', c.full_name,
      'classes', (select coalesce(jsonb_agg(cl.code order by cl.code), '[]'::jsonb)
                    from app.enrollment e
                    join app.enrollment_class ec on ec.enrollment_id = e.id and ec.end_date is null
                    join app.class cl on cl.id = ec.class_id
                   where e.student_id = c.id and e.status_code in ('DA_XEP_LOP', 'DANG_HOC')),
      'hours_left', v_h -> 'hours_left', 'is_low', v_h -> 'is_low', 'projected_end', v_h -> 'projected_end',
      'last_session', v_last, 'new_reviews', v_new);

    if (v_h ->> 'is_low')::boolean and (v_h ->> 'hours_left')::numeric > 0 then
      v_attention := v_attention || jsonb_build_object('kind', 'GIO_THAP', 'student_id', c.id, 'student_name', c.full_name,
                       'hours_left', v_h -> 'hours_left', 'projected_end', v_h -> 'projected_end');
    end if;
  end loop;

  -- Đề nghị, khiếu nại chưa đóng (bước 1 đến 3), mới cập nhật trước.
  for v_ticket in
    select jsonb_build_object('kind', 'DE_NGHI', 'ticket_id', t.id, 'title', t.title, 'student_id', t.student_id,
             'step', case t.status_code when 'DA_XU_LY' then 3 when 'MOI' then 1 else 2 end, -- allow-number: ba bước đầu của theo dõi 4 bước
             'updated_at', t.updated_at)
      from app.ticket t
     where t.parent_id in (select app.portal_parent_ids()) and t.ticket_type in ('DN', 'KN')
       and t.status_code not in ('DA_DONG', 'DA_HUY')
       and (t.student_id is null or t.student_id in (select app.portal_student_ids()))
     order by t.updated_at desc limit 5 -- allow-number: trần số việc hiện ở trang chủ
  loop
    v_attention := v_attention || v_ticket;
  end loop;

  return jsonb_build_object('children', v_children, 'attention', v_attention);
end;
$$;

-- Hàm nội bộ mới: không ai gọi trực tiếp. Các hàm còn lại giữ nguyên quyền gọi (create or replace không đổi quyền).
revoke execute on function app.exam_work_status(text, text), app.exam_total_of(app.session_exam, jsonb) from public, anon, authenticated;
