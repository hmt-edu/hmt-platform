-- Migration 737 (Code B, 30/11/2026, B-30-05): «ai cần nhắc» cho chuông nhắc giáo viên (BA Cổng Giáo viên bản 1 mục 3, 4; R-GV-16).
-- Chỉ ĐỌC: chưa có giao diện, chưa gửi thông báo. Đọc hai tham số khai báo ở migration 721 mà chưa có nơi dùng:
-- teacher_attendance_remind_minutes, teacher_complete_remind_hours.
-- (1) app.session_reminders(buổi): các việc cần nhắc của một buổi Đã chốt (nội bộ).
-- (2) app.teacher_reminders(): danh sách gọn theo người (giáo viên, trợ giảng của buổi) cho buổi Đã chốt còn trong cửa sổ nhắc.

-- app.session_reminders(buổi) -> mảng [{kind, remind_at, due_at, overdue, text, ...số đếm}]; rỗng khi chưa tới mốc nhắc hoặc đã đủ.
-- Luật nhắc điểm danh (R-GV-16): từ (giờ bắt đầu, hoặc lúc chốt nếu chốt muộn) + teacher_attendance_remind_minutes mà còn dòng
--   giáo viên chưa tích; quá teacher_attendance_due_minutes thì overdue (cùng mốc với nhãn «Chưa điểm danh», migration 723).
-- Luật nhắc hoàn tất (R-GV-16, R-GV-05, R-GV-10): từ hạn hoàn tất − teacher_complete_remind_hours, buổi chưa đóng dấu mà còn thiếu
--   nội dung, nhận xét hoặc chấm BTVN buổi trước (Q-198: session_done_requires_review tắt thì không đòi nhận xét, BTVN); quá hạn thì overdue.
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
    if v_need_review and (p ->> 'review_done')::integer < (p ->> 'review_total')::integer then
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
revoke execute on function app.session_reminders(app.class_session) from public, anon, authenticated;

-- app.teacher_reminders() -> [{teacher_id, teacher_name, items: [{session_id, class_code, session_date, start_time, kind, remind_at, due_at, overdue, text, ...}]}].
-- Ai gọi: mọi vai có ATTENDANCE·XEM. Giáo viên, trợ giảng (phạm vi Được phân công) chỉ thấy việc của chính mình; vận hành, quản lý cơ sở
-- thấy theo cơ sở; Toàn hệ thống thấy hết. Không có quyền: HMT_KHONG_CO_QUYEN. Người xếp theo tên, việc quá hạn trước rồi theo hạn.
-- Cửa sổ quét (RS-30-04): buổi Đã chốt có ngày từ hôm nay − (ceil(H / 24) + 1) tới hôm nay, H = teacher_session_complete_hours LỚN NHẤT
-- giữa giá trị chung và mọi ghi đè đang bật theo cơ sở (tham số cho 1–72 giờ). Buổi kết thúc muộn nhất 23:59 ngày D có hạn ≤ D + 1 + H giờ,
-- nên mọi buổi còn trong hạn hoàn tất đều được quét; việc quá hạn còn hiện thêm tới hết cửa sổ (sau đó buổi vẫn có nhãn «Quá hạn»).
create or replace function app.teacher_reminders()
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_scope text := app.permission_scope('ATTENDANCE', 'XEM');
  v_today date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
  v_max_hours integer;
  v_days integer;
begin
  if v_scope is null or v_scope not in ('TOAN_HE_THONG', 'CO_SO', 'DUOC_PHAN_CONG') then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền xem việc cần nhắc của giáo viên.');
  end if;
  -- Luật cửa sổ quét: theo hạn hoàn tất lớn nhất, không viết cứng số ngày.
  select max(x.v::integer) into v_max_hours
    from (select d.value as v from app.setting_def d where d.key = 'teacher_session_complete_hours'
          union all
          select b.value from app.setting_branch b where b.setting_key = 'teacher_session_complete_hours' and b.is_active) x;
  v_days := ceil(coalesce(v_max_hours, 0) / 24.0)::integer + 1; -- allow-number: 24 giờ một ngày; +1 ngày cho buổi kết thúc cuối ngày
  return (
    with ses as (
      select s.*, app.session_reminders(s) as r
        from app.class_session s
       where s.status_code = 'DA_CHOT' and s.session_date between v_today - v_days and v_today
         and case v_scope
               when 'TOAN_HE_THONG' then true
               when 'CO_SO' then s.branch_id = app.current_branch_id()
               else auth.uid() in (s.teacher_id, s.assistant_id)
             end
    ), item as (
      select person.id as person_id, x.value || jsonb_build_object('session_id', ses.id, 'class_code', c.code,
               'session_date', ses.session_date, 'start_time', ses.start_time) as item
        from ses
        join app.class c on c.id = ses.class_id
        cross join lateral (values (ses.teacher_id), (ses.assistant_id)) as person (id)
        cross join lateral jsonb_array_elements(ses.r) x
       where jsonb_array_length(ses.r) > 0 and person.id is not null
         and (v_scope <> 'DUOC_PHAN_CONG' or person.id = auth.uid())
    )
    select coalesce(jsonb_agg(jsonb_build_object('teacher_id', g.person_id, 'teacher_name', app.staff_display_name(g.person_id), 'items', g.items)
                              order by app.staff_display_name(g.person_id), g.person_id), '[]'::jsonb)
      from (select person_id, jsonb_agg(item order by (item ->> 'overdue')::boolean desc, (item ->> 'due_at')::timestamptz) as items
              from item group by person_id) g
  );
end;
$$;
revoke execute on function app.teacher_reminders() from public, anon, authenticated;
grant execute on function app.teacher_reminders() to authenticated;
