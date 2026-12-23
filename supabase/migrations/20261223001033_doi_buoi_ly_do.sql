-- Migration 1033 (Code E, 23/12/2026; Chat 12:09, Soi UX Đào tạo dòng 115, BUOI-05): hộp Dời buổi có ô Lý do.
-- app.move_session nhận thêm p_reason (KHÔNG bắt buộc: chưa có luật bắt buộc, Chat 12:09). Có lý do thì ghi một dòng vào nhật ký
-- của buổi (app.note, CLASS_SESSION, ghi chú hệ thống qua app.add_system_note), kèm ngày giờ cũ và mới để người sau biết vì sao dời.
-- Không có lý do thì như cũ (không ghi thêm dòng nào, trigger audit_log vẫn ghi trường đổi).
-- Đổi chữ ký hàm (thêm tham số) nên phải drop bản cũ: để hai bản cùng tên thì PostgREST báo trùng khi gọi theo tên tham số.
-- Thân chép nguyên bản mig 944 (bản mới nhất, không bản vá động nào sau 944), chỉ thêm đoạn «Luật mig 1033».
-- Chỉ mục: không thêm (app.note đã có chỉ mục theo entity_type, entity_id từ mig 007).

select set_config('hmt.migration', 'on', false);

drop function app.move_session(uuid, date, time, time, uuid);

create function app.move_session(p_session_id uuid, p_date date, p_start time, p_end time, p_room_id uuid default null,
                                 p_reason text default null)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  s app.class_session;
  v_warn text;
  v_reason text := nullif(btrim(p_reason), '');
begin
  s := app.assert_session_access(p_session_id, 'SESSION', 'SUA', true);
  if s.status_code not in ('NHAP', 'DA_CHOT') then
    perform app.raise_error('HMT_BUOI_KHONG_SUA_DUOC', 'Chỉ dời buổi chưa Done và chưa huỷ.');
  end if;
  if p_date is null or p_start is null or p_end is null or p_end <= p_start then
    perform app.raise_error('HMT_BUOI_GIO_SAI', 'Cần ngày, giờ bắt đầu và giờ kết thúc sau giờ bắt đầu.');
  end if;
  -- Luật mig 944 (1): không dời sang ngày đã qua.
  if app.session_move_is_past(s.session_date, p_date) then
    perform app.raise_error('HMT_BUOI_NGAY_DA_QUA',
      format('Không dời buổi sang ngày đã qua (%s). Chọn ngày từ hôm nay trở đi.', to_char(p_date, 'DD/MM/YYYY')));
  end if;
  update app.class_session set session_date = p_date, start_time = p_start, end_time = p_end,
         room_id = coalesce(p_room_id, room_id), is_manual = true where id = s.id;
  perform app.renumber_class_sessions(s.class_id);
  -- Luật mig 1033: có lý do thì ghi vào nhật ký buổi (ngày giờ cũ → mới, lý do). Lý do không bắt buộc.
  if v_reason is not null then
    perform app.add_system_note('CLASS_SESSION', s.id,
      format('Dời buổi từ %s %s–%s sang %s %s–%s. Lý do: %s',
             to_char(s.session_date, 'DD/MM/YYYY'), to_char(s.start_time, 'HH24:MI'), to_char(s.end_time, 'HH24:MI'),
             to_char(p_date, 'DD/MM/YYYY'), to_char(p_start, 'HH24:MI'), to_char(p_end, 'HH24:MI'), v_reason));
  end if;
  -- Luật mig 944 (2): trước ngày khai giảng chỉ cảnh báo.
  v_warn := app.session_move_before_start_warning(s.class_id, p_date);
  return jsonb_build_object('warnings',
    coalesce(app.class_clash_warnings(s.class_id), '[]'::jsonb) || case when v_warn is null then '[]'::jsonb else jsonb_build_array(v_warn) end);
end;
$$;

revoke execute on function app.move_session(uuid, date, time, time, uuid, text) from public, anon;
grant execute on function app.move_session(uuid, date, time, time, uuid, text) to authenticated;

select set_config('hmt.migration', '', false);
