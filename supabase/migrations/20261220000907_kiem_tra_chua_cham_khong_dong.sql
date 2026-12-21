-- Migration 907 (Code E, 20/12/2026, thẻ 10.8, Q-59): buổi Kiểm tra không Hoàn thành khi còn em Đã làm bài mà chưa có điểm.
-- Lỗi: tham số session_done_requires_review đang Tắt (Q-198) nên buổi Kiểm tra điểm danh xong là đủ điều kiện đóng, cả khi thầy cô
--      bấm chuyển bước lẫn khi lịch tự chạy 15 phút; buổi đóng rồi thì thầy cô không chấm được nữa (R-V2-21).
-- Làm gì: điều kiện đóng dùng chung (app.session_teacher_missing) luôn xét điểm của buổi Kiểm tra, không theo tham số. Nhãn «Còn thiếu»
--         và việc nhắc giáo viên cũng nêu điểm còn thiếu. Buổi thường và BTVN buổi trước giữ nguyên Q-198.
-- Không đổi: đóng hàng loạt của quản lý (app.bulk_finish_one, có lý do, gắn cờ Thiếu nhận xét). Không đổi quyền, không thêm bảng, cột, chỉ mục.
-- Luật: Q-59, R-GIO-06, R-V2-20, Q-198.

-- app.session_exam_missing: việc chấm còn thiếu của buổi Kiểm tra. Nội bộ; gọi từ session_review_missing, session_teacher_missing.
-- Đầu vào: dòng buổi. Kết quả: mảng câu tiếng Việt, rỗng khi đã đủ điểm.
create function app.session_exam_missing(p_session app.class_session)
returns text[]
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_n integer;
begin
  -- Luật R-V2-20 (mig 905): chỉ đòi điểm của em Đã làm bài; Kiểm tra bù, Vắng không chặn. Điểm 0 là đã chấm.
  select count(*) into v_n from app.session_attendance sa left join app.exam_score es on es.attendance_id = sa.id
   where sa.session_id = p_session.id and sa.is_active
     and app.exam_work_status(sa.teacher_status_code, es.work_status_code) = 'DA_LAM' and not coalesce(es.graded, false);
  if v_n = 0 then
    return '{}';
  end if;
  if not exists (select from app.session_exam where session_id = p_session.id) then
    return array['Buổi kiểm tra chưa đặt điểm tối đa và cách nhập điểm.'];
  end if;
  return array[format('Giáo viên chưa chấm điểm kiểm tra %s em.', v_n)];
end;
$$;
revoke execute on function app.session_exam_missing(app.class_session) from public, anon, authenticated;

-- app.session_review_missing: chép bản mới nhất (mig 905). Đổi: phần buổi Kiểm tra gọi hàm chung ở trên.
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
    return v_out || app.session_exam_missing(p_session);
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

-- app.session_teacher_missing: chép bản mới nhất (mig 686). Đây là điều kiện chung của nút chốt buổi và lịch tự Hoàn thành.
create or replace function app.session_teacher_missing(p_session_id uuid, p_require_review boolean)
returns text[]
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  s app.class_session;
  v_out text[] := '{}';
  v_n integer;
begin
  select * into s from app.class_session where id = p_session_id;
  -- Luật R-GIO-06: mọi dòng (kể cả học thử) đã có điểm danh của giáo viên.
  select count(*) into v_n from app.session_attendance where session_id = p_session_id and is_active and teacher_status_code is null;
  if v_n > 0 then
    v_out := v_out || format('Giáo viên chưa điểm danh %s em.', v_n);
  end if;
  -- Luật Q-231, R-V2-35: buổi thường cần ít nhất một dòng nội dung; buổi kiểm tra không đòi (Q-252).
  if not app.session_is_exam(s) and not app.session_has_content(p_session_id) then
    v_out := v_out || 'Giáo viên chưa nhập nội dung buổi.'::text;
  end if;
  if p_require_review then
    v_out := v_out || app.session_review_missing(s);
  elsif app.session_is_exam(s) then
    -- Luật Q-59: buổi Kiểm tra luôn đòi đủ điểm, kể cả khi tham số session_done_requires_review Tắt.
    v_out := v_out || app.session_exam_missing(s);
  end if;
  return v_out;
end;
$$;

-- app.session_missing_items: chép bản mới nhất (mig 809). Đổi: nhãn «Còn thiếu» luôn nêu điểm của buổi Kiểm tra.
create or replace function app.session_missing_items(p_session app.class_session, p jsonb)
returns text[]
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_missing text[] := '{}';
  -- Q-198: tham số session_done_requires_review tắt thì không đòi nhận xét, BTVN.
  v_need_review boolean := app.get_setting_bool('session_done_requires_review', p_session.branch_id);
begin
  if p is null then
    return v_missing;
  end if;
  -- Điểm danh: còn em giáo viên chưa tích.
  if (p ->> 'attendance_done')::integer < (p ->> 'attendance_total')::integer then
    v_missing := v_missing || format('Điểm danh %s/%s', p ->> 'attendance_done', p ->> 'attendance_total');
  end if;
  -- Nội dung buổi chưa nhập.
  if not (p ->> 'content_done')::boolean then
    v_missing := v_missing || 'Nội dung'::text;
  end if;
  -- Nhận xét (buổi kiểm tra: Điểm) chưa đủ.
  -- Luật Q-59: buổi Kiểm tra luôn đòi điểm, không theo tham số.
  if (v_need_review or (p ->> 'is_exam')::boolean) and (p ->> 'review_done')::integer < (p ->> 'review_total')::integer then
    v_missing := v_missing || format('%s %s/%s', case when (p ->> 'is_exam')::boolean then 'Điểm' else 'Nhận xét' end,
                                     p ->> 'review_done', p ->> 'review_total');
  end if;
  -- BTVN buổi trước chưa chấm đủ.
  if v_need_review and (p ->> 'homework_done')::integer < (p ->> 'homework_total')::integer then
    v_missing := v_missing || format('BTVN %s/%s', p ->> 'homework_done', p ->> 'homework_total');
  end if;
  return v_missing;
end;
$$;

-- app.session_reminders: chép bản mới nhất (mig 737). Đổi: việc nhắc luôn nêu điểm của buổi Kiểm tra.
create or replace function app.session_reminders(p_session app.class_session)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  s app.class_session := p_session;
  v_now timestamptz := now();
  v_start timestamptz := (s.session_date + s.start_time)::timestamp at time zone 'Asia/Ho_Chi_Minh';
  v_end timestamptz := (s.session_date + s.end_time)::timestamp at time zone 'Asia/Ho_Chi_Minh';
  v_base timestamptz;
  v_deadline timestamptz;
  v_need_review boolean;
  v_missing text[] := '{}';
  v_items jsonb := '[]'::jsonb;
  p jsonb;
begin
  if s.status_code <> 'DA_CHOT' or v_now < v_start then
    return v_items;
  end if;
  p := app.session_progress(s);
  v_base := greatest(v_start, coalesce(s.closed_at, v_start));
  if v_now >= v_base + make_interval(mins => app.get_setting_int('teacher_attendance_remind_minutes', s.branch_id)::integer)
     and (p ->> 'attendance_done')::integer < (p ->> 'attendance_total')::integer then
    v_items := v_items || jsonb_build_object('kind', 'DIEM_DANH',
      'remind_at', v_base + make_interval(mins => app.get_setting_int('teacher_attendance_remind_minutes', s.branch_id)::integer),
      'due_at', v_base + make_interval(mins => app.get_setting_int('teacher_attendance_due_minutes', s.branch_id)::integer),
      'overdue', v_now > v_base + make_interval(mins => app.get_setting_int('teacher_attendance_due_minutes', s.branch_id)::integer),
      'text', format('Điểm danh %s/%s', p ->> 'attendance_done', p ->> 'attendance_total'),
      'count_done', (p ->> 'attendance_done')::integer, 'count_total', (p ->> 'attendance_total')::integer);
  end if;
  v_deadline := v_end + make_interval(hours => app.get_setting_int('teacher_session_complete_hours', s.branch_id)::integer);
  if s.completion_stamped_at is null
     and v_now >= v_deadline - make_interval(hours => app.get_setting_int('teacher_complete_remind_hours', s.branch_id)::integer) then
    v_need_review := app.get_setting_bool('session_done_requires_review', s.branch_id);
    if not (p ->> 'content_done')::boolean then
      v_missing := v_missing || 'Nội dung'::text;
    end if;
    -- Luật Q-59: buổi Kiểm tra luôn đòi điểm, không theo tham số.
    if (v_need_review or (p ->> 'is_exam')::boolean) and (p ->> 'review_done')::integer < (p ->> 'review_total')::integer then
      v_missing := v_missing || format('%s %s/%s', case when (p ->> 'is_exam')::boolean then 'Điểm' else 'Nhận xét' end,
                                       p ->> 'review_done', p ->> 'review_total');
    end if;
    if v_need_review and (p ->> 'homework_done')::integer < (p ->> 'homework_total')::integer then
      v_missing := v_missing || format('BTVN %s/%s', p ->> 'homework_done', p ->> 'homework_total');
    end if;
    if cardinality(v_missing) > 0 then
      v_items := v_items || jsonb_build_object('kind', 'HOAN_TAT',
        'remind_at', v_deadline - make_interval(hours => app.get_setting_int('teacher_complete_remind_hours', s.branch_id)::integer),
        'due_at', v_deadline, 'overdue', v_now > v_deadline,
        'text', 'Còn thiếu: ' || array_to_string(v_missing, ', '));
    end if;
  end if;
  return v_items;
end;
$$;
