-- Migration 760 (Code B, 30/11/2026, B-30-22, Chat cấp số 19:35): DB cho Code E dựng Kanban Lịch dạy (GV2-03, cột «Huỷ») và khối
-- «Tuần này» của Trang chủ giáo viên (GV2-04).
-- Luật: R-GV-08 (chỉ buổi của chính mình: giáo viên hoặc trợ giảng), R-GV-13 (không tiền, SĐT, phụ huynh), R-GV-14 (giờ dạy do máy chủ tính:
--   app.session_hours), dấu Đúng/Trễ hạn chụp lúc Done (class_session.completion_late, migration 135; cùng luật app.teacher_report_summary).
-- Làm gì:
--   1. app.teacher_my_sessions: thêm tham số p_include_cancelled (mặc định false = như cũ). Có bật thì chế độ NGAY trả thêm buổi Huỷ có phí,
--      Huỷ không phí; buổi Huỷ không có hạn hoàn tất, việc còn thiếu. Thêm status_name. Đổi chữ ký nên bỏ hàm cũ, tạo lại, cấp lại quyền;
--      giao diện gọi bằng tham số có tên nên lời gọi cũ vẫn chạy.
--   2. app.teacher_week_summary(ngày): tuần (thứ Hai đến Chủ nhật, giờ Việt Nam) chứa ngày đó: buổi đã dạy/tổng, giờ đã dạy/tổng,
--      buổi đúng hạn tuần này và tuần trước.
-- Chỉ mục: không thêm. Hai hàm lọc buổi theo người dạy (class_session_teacher_idx, class_session_assistant_idx) và ngày; EXPLAIN trong mô tả PR.

drop function app.teacher_my_sessions(text, date, date, integer, integer, text[], uuid);

-- app.teacher_my_sessions(chế độ, từ ngày, đến ngày, số dòng, bỏ qua, mã nhãn, lớp, gồm buổi Huỷ) -> {total, rows}
-- Thân hàm chép nguyên bản 20261130000741 (A-30-14), chỉ thêm các đoạn ghi «760».
create or replace function app.teacher_my_sessions(p_mode text default 'NGAY', p_from date default null, p_to date default null,
                                                   p_limit integer default 50, p_offset integer default 0,
                                                   p_labels text[] default null,
                                                   p_class_id uuid default null,
                                                   p_include_cancelled boolean default false)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_limit integer := least(greatest(coalesce(p_limit, 50), 1), 100); -- allow-number: trần phân trang theo quy ước hiệu năng
  v_offset integer := greatest(coalesce(p_offset, 0), 0);
  v_from date := coalesce(p_from, (now() at time zone 'Asia/Ho_Chi_Minh')::date);
  v_to date := coalesce(p_to, coalesce(p_from, (now() at time zone 'Asia/Ho_Chi_Minh')::date));
  v_total bigint;
  v_rows jsonb;
begin
  if app.permission_scope('ATTENDANCE', 'XEM') is null then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền xem buổi dạy.');
  end if;
  if p_mode not in ('NGAY', 'CAN_LAM') then
    perform app.raise_error('HMT_THAM_SO_SAI', 'Chế độ xem buổi không hợp lệ.');
  end if;
  with mine as (
    select s.* from app.class_session s
     where auth.uid() in (s.teacher_id, s.assistant_id)
       -- A-30-14 (BA Cổng GV mục 8): lọc theo lớp. Chỉ thu hẹp trong buổi của chính mình, không mở thêm quyền (R-GV-08).
       and (p_class_id is null or s.class_id = p_class_id)
       and s.status_code <> 'DA_THAY'
       and case p_mode
             -- 760: p_include_cancelled thì thêm buổi Huỷ (có phí, không phí) cho cột «Huỷ» của Kanban GV2-03. Mặc định như cũ.
             when 'NGAY' then s.session_date between v_from and v_to
                          and (s.status_code in ('NHAP', 'DA_CHOT', 'DONE')
                               or (p_include_cancelled and s.status_code in ('HUY_CO_PHI', 'HUY_KHONG_PHI')))
             else s.status_code in ('NHAP', 'DA_CHOT') and app.session_ends_at(s.id) <= now()
           end
       -- B-29-01: lọc theo nhãn (có bất kỳ nhãn nào trong mảng). Chỉ tính nhãn cho mọi dòng khi có lọc.
       and (coalesce(cardinality(p_labels), 0) = 0 or (app.session_labels(s) -> 'codes') ?| p_labels)
  ), page as (
    select m.*, app.session_labels(m::app.class_session) as lb from (select * from mine order by session_date, start_time, id limit v_limit offset v_offset) m
  )
  select (select count(*) from mine),
         coalesce(jsonb_agg(jsonb_build_object(
           'session_id', p.id, 'class_id', p.class_id, 'class_code', c.code,
           'subject_name', (select ci.name from app.catalog_item ci where ci.catalog_code = 'SUBJECT' and ci.code = c.subject_code),
           'session_no', p.session_no, 'session_date', p.session_date, 'start_time', p.start_time, 'end_time', p.end_time,
           'type_code', p.type_code, 'status_code', p.status_code,
           'status_name', (select ci.name from app.catalog_item ci where ci.catalog_code = 'SESSION_STATUS' and ci.code = p.status_code),
           'room_name', (select r.name from app.room r where r.id = coalesce(p.room_id, (select sl.room_id from app.class_slot sl where sl.id = p.slot_id))),
           'level_code', c.level_code,
           'level_name', (select ci.name from app.catalog_item ci where ci.catalog_code = 'LEVEL' and ci.code = c.level_code),
           'class_type_code', c.class_type_code,
           'class_type_name', (select ci.name from app.catalog_item ci where ci.catalog_code = 'CLASS_TYPE' and ci.code = c.class_type_code),
           'session_type_name', (select ci.name from app.catalog_item ci where ci.catalog_code = 'SESSION_TYPE' and ci.code = p.type_code),
           'my_role', case when p.teacher_id = auth.uid() then 'GIAO_VIEN' else 'TRO_GIANG' end,
           'has_content', app.session_has_content(p.id),
           -- 760: buổi Huỷ không có hạn hoàn tất, không có việc còn thiếu.
           'deadline_at', case when p.status_code in ('HUY_CO_PHI', 'HUY_KHONG_PHI') then null
                               else app.session_ends_at(p.id) + make_interval(hours => app.get_setting_int('teacher_session_complete_hours', p.branch_id)::integer) end,
           'pending_reason', case when p.status_code in ('DONE', 'HUY_CO_PHI', 'HUY_KHONG_PHI') then null else app.session_pending_reason(p.id) end,
           -- B-29-01: nhãn và tiến độ (app.session_labels, cùng hàm với CRM).
           'labels', p.lb -> 'labels', 'progress', p.lb -> 'progress')
           order by p.session_date, p.start_time, p.id), '[]'::jsonb)
    into v_total, v_rows
    from page p join app.class c on c.id = p.class_id;
  return jsonb_build_object('total', v_total, 'rows', v_rows);
end;
$$;
revoke execute on function app.teacher_my_sessions(text, date, date, integer, integer, text[], uuid, boolean) from public, anon, authenticated;
grant execute on function app.teacher_my_sessions(text, date, date, integer, integer, text[], uuid, boolean) to authenticated;

-- app.teacher_on_time_counts(dấu trễ của các buổi Done) -> {done, on_time, late, unstamped, rate}. Hàm trong (không cấp cho người dùng).
create or replace function app.teacher_on_time_counts(p_late boolean[])
returns jsonb
language sql
immutable
set search_path = ''
as $$
  select jsonb_build_object(
    'done', count(*),
    'on_time', count(*) filter (where l is false),
    'late', count(*) filter (where l),
    'unstamped', count(*) filter (where l is null),
    'rate', round(100.0 * count(*) filter (where l is false) / nullif(count(*), 0), 1)) -- allow-number: phần trăm một chữ số thập phân
    from unnest(p_late) as l;
$$;
revoke execute on function app.teacher_on_time_counts(boolean[]) from public, anon, authenticated;

-- app.teacher_week_summary(ngày) -> {week_start, week_end,
--   sessions{done, total}, hours{done, total},
--   on_time{this_week{done, on_time, late, unstamped, rate}, last_week{done, on_time, late, unstamped, rate}}}
-- Ai gọi: người có Điểm danh · Xem (app.assert_teacher_report_access); chỉ buổi người gọi là giáo viên hoặc trợ giảng (R-GV-08).
-- Đầu vào: ngày bất kỳ trong tuần (mặc định hôm nay giờ Việt Nam). Tuần từ thứ Hai.
-- Luật đếm:
--   - total: buổi Nháp, Đã chốt, Done trong tuần (không tính Huỷ, buổi bị thay DA_THAY); done: buổi Done.
--   - hours: app.session_hours (R-GV-14) của buổi Done / của mọi buổi trên.
--   - on_time: buổi Done trong tuần; on_time = dấu Đúng hạn, late = Trễ hạn, unstamped = buổi cũ chưa có dấu (không coi là đúng hạn).
--     rate = on_time / done × 100 (một chữ số thập phân), null khi chưa có buổi Done.
-- Lỗi: HMT_KHONG_CO_QUYEN.
create or replace function app.teacher_week_summary(p_date date default null)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_start date := date_trunc('week', coalesce(p_date, (now() at time zone 'Asia/Ho_Chi_Minh')::date))::date;
  v_end date := v_start + 6; -- allow-number: tuần bảy ngày, thứ Hai đến Chủ nhật
begin
  perform app.assert_teacher_report_access();
  return (
    with mine as materialized (
      select s.id, s.session_date, s.status_code, s.completion_late
        from app.class_session s
       where (s.teacher_id = (select auth.uid()) or s.assistant_id = (select auth.uid()))
         and s.session_date between v_start - 7 and v_end -- allow-number: thêm tuần trước cho ô đúng hạn
         and s.status_code in ('NHAP', 'DA_CHOT', 'DONE')
    ), cur as (select * from mine where session_date >= v_start),
    prev as (select * from mine where session_date < v_start and status_code = 'DONE'),
    cur_done as (select * from cur where status_code = 'DONE')
    select jsonb_build_object(
      'week_start', v_start, 'week_end', v_end,
      'sessions', jsonb_build_object('done', (select count(*) from cur_done), 'total', (select count(*) from cur)),
      'hours', jsonb_build_object('done', coalesce((select sum(app.session_hours(d.id)) from cur_done d), 0),
                                  'total', coalesce((select sum(app.session_hours(c.id)) from cur c), 0)),
      'on_time', jsonb_build_object('this_week', app.teacher_on_time_counts(array(select d.completion_late from cur_done d)),
                                    'last_week', app.teacher_on_time_counts(array(select p.completion_late from prev p)))));
end;
$$;
revoke execute on function app.teacher_week_summary(date) from public, anon, authenticated;
grant execute on function app.teacher_week_summary(date) to authenticated;
