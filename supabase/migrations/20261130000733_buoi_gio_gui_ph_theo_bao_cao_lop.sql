-- Migration 733 (Code B, 30/11/2026, B-30-02): giờ gửi phụ huynh của buổi (class_session.parent_sent_at, mig 722) lấy theo cờ MỨC BUỔI
-- «Đã xuất báo cáo lớp» (mig 731): lần xuất đầu tiên. Trước đây ghi khi mọi em có mặt có cờ Đã xuất từng em; cờ từng em nay chỉ để theo dõi.
-- Thân app.stamp_session_tasks chép từ migration 722, chỉ đổi đoạn parent_sent_at. Buổi cũ không suy ngược.
-- Trigger mới: app.mark_class_report_exported thêm dòng đầu vào app.session_class_report thì ghi giờ (dùng lại app.tg_stamp_session_tasks).

create or replace function app.stamp_session_tasks(p_session_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  s app.class_session;
  p jsonb;
begin
  select * into s from app.class_session where id = p_session_id;
  if s.id is null or s.status_code not in ('DA_CHOT', 'DONE') then
    return;
  end if;
  if s.attendance_done_at is not null and s.review_done_at is not null and s.parent_sent_at is not null
     and (s.homework_done_at is not null or s.status_code = 'DONE') then
    return;
  end if;
  p := app.session_progress(s);
  update app.class_session
     set -- Luật: điểm danh xong khi mọi dòng đang hiệu lực có ô giáo viên.
         attendance_done_at = case when attendance_done_at is null and (p ->> 'attendance_total')::integer > 0
                                        and (p ->> 'attendance_done')::integer = (p ->> 'attendance_total')::integer
                                   then now() else attendance_done_at end,
         -- Luật: nhận xét xong khi mọi em có mặt, đi muộn đã đủ (có ít nhất một em).
         review_done_at = case when review_done_at is null and (p ->> 'review_total')::integer > 0
                                    and (p ->> 'review_done')::integer = (p ->> 'review_total')::integer
                               then now() else review_done_at end,
         -- Luật: chấm BTVN buổi trước xong khi buổi trước có giao và đủ mọi em có mặt.
         homework_done_at = case when homework_done_at is null and (p ->> 'homework_total')::integer > 0
                                      and (p ->> 'homework_done')::integer = (p ->> 'homework_total')::integer
                                 then now() else homework_done_at end,
         -- Luật (B-30-02): gửi phụ huynh xong = lần đầu xuất báo cáo lớp của buổi (cờ mức buổi, mig 731); cờ từng em không tính.
         parent_sent_at = coalesce(parent_sent_at, (select min(x.exported_at) from app.session_class_report_export x where x.session_id = s.id))
   where id = s.id
     and (attendance_done_at is null or review_done_at is null or homework_done_at is null or parent_sent_at is null);
end;
$$;

select set_config('hmt.migration', 'on', false);
comment on column app.class_session.parent_sent_at is 'Lần đầu xuất báo cáo lớp của buổi (cờ mức buổi app.session_class_report; hệ thống ghi một lần).';
select set_config('hmt.migration', '', false);

create trigger session_class_report_stamp_ins after insert on app.session_class_report
  referencing new table as new_rows for each statement execute function app.tg_stamp_session_tasks();
