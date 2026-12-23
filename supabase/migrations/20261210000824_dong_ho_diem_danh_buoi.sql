-- Migration 824 (Chat cấp 10/12/2026, KHO ĐỢT 5 việc 5.1): trạng thái và số giây còn lại của việc điểm danh một buổi,
-- cho màn «Buổi dạy» mới của cổng Giáo viên. Giờ tính ở máy chủ, giao diện chỉ hiển thị và đếm lùi.
-- Không bảng, không tham số mới: dùng teacher_attendance_due_minutes, teacher_attendance_remind_minutes (mig 721, ghi đè theo cơ sở).
-- Chỉ mục: không thêm (đọc class_session theo khoá chính; đếm điểm danh qua app.session_progress như nhãn buổi).

-- app.session_attendance_clock(buổi) -> {state, server_now, start_at, due_at, seconds_left, attendance_done, attendance_total}
-- Làm gì: trả trạng thái đồng hồ điểm danh của buổi.
-- Ai gọi: người có Điểm danh · Xem trên buổi (app.assert_session_access: giáo viên, trợ giảng của buổi; vai trò theo cơ sở, toàn hệ thống).
-- state:
--   CHUA_DEN_GIO  chưa tới giờ bắt đầu; seconds_left = số giây tới giờ học.
--   DEN_GIO       đã tới giờ, chưa tới mốc nhắc; seconds_left = số giây tới hạn điểm danh.
--   SAP_HET_HAN   từ mốc nhắc tới hạn; seconds_left như trên.
--   QUA_HAN       quá hạn mà còn em chưa tích («Quá hạn điểm danh», khác hạn hoàn tất buổi); seconds_left = 0.
--   DA_DIEM_DANH  đã chốt và không còn em chưa tích; không đếm.
--   CHUA_CHOT_DS  tới giờ mà buổi còn Nháp; không đồng hồ (R-GV-17).
--   null          buổi Hoàn thành, Huỷ, Đã thay.
-- Luật: R-GV-16 (hạn tính từ giờ bắt đầu, hoặc từ lúc chốt danh sách nếu chốt muộn; cùng mốc với nhãn «Chưa điểm danh» và app.session_reminders).
create or replace function app.session_attendance_clock(p_session_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  s app.class_session;
  v_now timestamptz := now();
  v_start timestamptz;
  v_base timestamptz;
  v_remind timestamptz;
  v_due timestamptz;
  v_state text;
  v_left bigint;
  v_done integer;
  v_total integer;
  p jsonb;
begin
  -- Quyền: Điểm danh · Xem trên đúng buổi này.
  s := app.assert_session_access(p_session_id, 'ATTENDANCE', 'XEM');
  v_start := (s.session_date + s.start_time)::timestamp at time zone 'Asia/Ho_Chi_Minh';

  -- Luật: buổi Hoàn thành, Huỷ, Đã thay không có đồng hồ.
  if s.status_code not in ('NHAP', 'DA_CHOT') then
    return jsonb_build_object('state', null, 'server_now', v_now, 'start_at', v_start, 'due_at', null, 'seconds_left', null,
                              'attendance_done', null, 'attendance_total', null);
  end if;

  if s.status_code = 'NHAP' then
    -- Luật R-GV-17: buổi còn Nháp chưa có danh sách; tới giờ thì «Chưa chốt danh sách», không đếm hạn.
    v_state := case when v_now < v_start then 'CHUA_DEN_GIO' else 'CHUA_CHOT_DS' end;
  else
    p := app.session_progress(s);
    v_done := (p ->> 'attendance_done')::integer;
    v_total := (p ->> 'attendance_total')::integer;
    -- Mốc R-GV-16: chốt muộn thì tính từ lúc chốt.
    v_base := greatest(v_start, coalesce(s.closed_at, v_start));
    v_remind := v_base + make_interval(mins => app.get_setting_int('teacher_attendance_remind_minutes', s.branch_id)::integer);
    v_due := v_base + make_interval(mins => app.get_setting_int('teacher_attendance_due_minutes', s.branch_id)::integer);
    v_state := case
      when v_done >= v_total then 'DA_DIEM_DANH'  -- không còn em chưa tích: thôi đếm
      when v_now < v_start then 'CHUA_DEN_GIO'
      when v_now > v_due then 'QUA_HAN'
      when v_now >= v_remind then 'SAP_HET_HAN'
      else 'DEN_GIO'
    end;
  end if;

  v_left := case v_state
    when 'CHUA_DEN_GIO' then ceil(extract(epoch from v_start - v_now))
    when 'DEN_GIO' then ceil(extract(epoch from v_due - v_now))
    when 'SAP_HET_HAN' then ceil(extract(epoch from v_due - v_now))
    when 'QUA_HAN' then 0
  end;
  return jsonb_build_object('state', v_state, 'server_now', v_now, 'start_at', v_start, 'due_at', v_due, 'seconds_left', v_left,
                            'attendance_done', v_done, 'attendance_total', v_total);
end;
$$;

revoke execute on function app.session_attendance_clock(uuid) from public, anon;
grant execute on function app.session_attendance_clock(uuid) to authenticated;
