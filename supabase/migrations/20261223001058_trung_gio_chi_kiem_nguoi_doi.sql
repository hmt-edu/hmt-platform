-- Migration 1058 (Chat 16:30 23/12/2026): sửa buổi mà CHỈ đổi trợ giảng thì chỉ kiểm trùng giờ của trợ giảng; CHỈ đổi giáo viên thì chỉ kiểm
-- giáo viên. Đổi ngày, giờ, hoặc buổi sống lại thì kiểm cả hai như mig 808.
-- Lý do: trigger class_session_staff_clash_upd (mig 808) gọi app.session_staff_clash, hàm này luôn kiểm cả giáo viên lẫn trợ giảng. Buổi cũ đã
-- chồng giờ ở người kia (dữ liệu nạp trước 808) thì gắn hay đổi trợ giảng bị chặn vì lỗi của giáo viên, người sửa không gỡ được.
-- Luật R-LOP-08 (anh chốt 08/12/2026: một người không dạy hai buổi chồng giờ) giữ nguyên: người được gắn mới vẫn bị kiểm đủ.
-- Trigger thêm buổi (class_session_staff_clash_ins) và app.session_staff_clash không đổi.

-- app.staff_clash_message(kết quả person_session_clash): câu báo trùng giờ, cùng dạng câu của app.session_staff_clash (mig 808), hoặc NULL.
-- Ai gọi: trigger bên dưới (nội bộ). Người chưa có tên thì câu bỏ phần tên (không để hai dấu cách).
create or replace function app.staff_clash_message(p_clash jsonb)
returns text
language sql
immutable
set search_path = ''
as $$
  select case when p_clash is null then null
              else concat_ws(' ', p_clash ->> 'role', nullif(p_clash ->> 'name', '')) || ' đã có buổi ' || (p_clash ->> 'line')
                   || '. Một người không được dạy hai buổi chồng giờ.'
         end
$$;

revoke all on function app.staff_clash_message(jsonb) from public, anon, authenticated;

-- app.assert_no_session_staff_clash_upd(): trigger AFTER UPDATE trên app.class_session. Trùng thì lỗi HMT_TRUNG_GIO_NGUOI_DAY, cả giao dịch
-- lùi lại. Đầu vào: OLD, NEW của dòng buổi. Ai gọi: trigger class_session_staff_clash_upd.
create or replace function app.assert_no_session_staff_clash_upd()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_all boolean;
  v_clash jsonb;
begin
  -- Luật 1: đổi ngày, giờ, hoặc buổi sống lại (từ Huỷ, Đã thay) thì khung giờ là mới với cả hai người: kiểm cả giáo viên và trợ giảng.
  v_all := (new.session_date, new.start_time, new.end_time) is distinct from (old.session_date, old.start_time, old.end_time)
           or old.status_code not in ('NHAP', 'DA_CHOT', 'DONE');

  -- Luật 2: chỉ đổi giáo viên thì kiểm giáo viên (giáo viên mới không được có buổi chồng giờ).
  if v_all or new.teacher_id is distinct from old.teacher_id then
    v_clash := app.person_session_clash(new.teacher_id, new.session_date, new.start_time, new.end_time, new.id);
  end if;

  -- Luật 3: chỉ đổi trợ giảng thì kiểm trợ giảng; giáo viên không đổi thì trùng cũ của giáo viên không chặn việc gắn trợ giảng.
  if v_clash is null and (v_all or new.assistant_id is distinct from old.assistant_id) then
    v_clash := app.person_session_clash(new.assistant_id, new.session_date, new.start_time, new.end_time, new.id);
  end if;

  if v_clash is not null then
    perform app.raise_error('HMT_TRUNG_GIO_NGUOI_DAY', app.staff_clash_message(v_clash));
  end if;
  return null;
end;
$$;

revoke all on function app.assert_no_session_staff_clash_upd() from public, anon, authenticated;

-- Cùng điều kiện chạy như mig 808 (đổi trạng thái giữa các trạng thái sống thì không kiểm), chỉ đổi hàm được gọi.
drop trigger if exists class_session_staff_clash_upd on app.class_session;
create trigger class_session_staff_clash_upd
  after update of session_date, start_time, end_time, teacher_id, assistant_id, status_code on app.class_session
  for each row
  when (new.status_code in ('NHAP', 'DA_CHOT', 'DONE') and (new.teacher_id is not null or new.assistant_id is not null)
        and ((new.session_date, new.start_time, new.end_time) is distinct from (old.session_date, old.start_time, old.end_time)
             or new.teacher_id is distinct from old.teacher_id
             or new.assistant_id is distinct from old.assistant_id
             or old.status_code not in ('NHAP', 'DA_CHOT', 'DONE')))
  execute function app.assert_no_session_staff_clash_upd();
