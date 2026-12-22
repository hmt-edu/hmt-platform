-- Migration 944 (lỗi Soi UX 22/12, dao-tao.csv BUOI-05; Chat chọn hướng 14:00): Dời buổi (BUOI-05) nhận cả ngày đã qua, không báo gì.
-- Luật mới:
--   (1) app.move_session CHẶN dời sang ngày trước hôm nay theo giờ Việt Nam (HMT_BUOI_NGAY_DA_QUA). Giữ nguyên ngày cũ (chỉ đổi giờ, phòng
--       của một buổi đã qua mà chưa Done) thì vẫn được: không đổi ngày thì không phải «dời về quá khứ».
--   (2) Ngày dời trước ngày khai giảng của lớp: CHỈ CẢNH BÁO (Chat 14:00), thêm vào mảng warnings của kết quả.
--   (3) app.session_move_check trả thêm past_date (true khi ngày chọn bị chặn theo luật 1) và before_start (câu cảnh báo luật 2 hoặc null),
--       để hộp Dời buổi khoá nút và báo trước khi bấm.
-- Không đổi: phiếu Đổi lịch đã duyệt (app.apply_session_move, mig 429) không chặn ngày đã qua (duyệt trễ vẫn áp được, Chat 14:00).
-- Thân hàm chép nguyên bản mới nhất (move_session mig 102, session_move_check mig 123), chỉ thêm các đoạn ghi «Luật mig 944».

select set_config('hmt.migration', 'on', false);

-- Câu cảnh báo khi ngày dời trước ngày khai giảng của lớp; không trước thì null. Hàm con nội bộ, dùng chung cho hai hàm dưới.
create or replace function app.session_move_before_start_warning(p_class_id uuid, p_date date)
returns text
language sql
stable
set search_path = ''
as $$
  select format('Ngày %s trước ngày khai giảng của lớp (%s). Chỉ cảnh báo, vẫn lưu được.',
                to_char(p_date, 'DD/MM/YYYY'), to_char(c.start_date, 'DD/MM/YYYY'))
    from app.class c where c.id = p_class_id and p_date < c.start_date
$$;

-- Ngày chọn có bị chặn vì đã qua không: đổi sang ngày khác ngày cũ và trước hôm nay (giờ Việt Nam).
create or replace function app.session_move_is_past(p_old date, p_new date)
returns boolean
language sql
stable
set search_path = ''
as $$
  select p_new is distinct from p_old and p_new < (now() at time zone 'Asia/Ho_Chi_Minh')::date
$$;

create or replace function app.move_session(p_session_id uuid, p_date date, p_start time, p_end time, p_room_id uuid default null)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  s app.class_session;
  v_warn text;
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
  -- Luật mig 944 (2): trước ngày khai giảng chỉ cảnh báo.
  v_warn := app.session_move_before_start_warning(s.class_id, p_date);
  return jsonb_build_object('warnings',
    coalesce(app.class_clash_warnings(s.class_id), '[]'::jsonb) || case when v_warn is null then '[]'::jsonb else jsonb_build_array(v_warn) end);
end;
$$;

create or replace function app.session_move_check(p_session_id uuid, p_date date, p_start time, p_end time, p_room_id uuid default null)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  s app.class_session;
  v_room uuid;
  v_rooms jsonb;
  v_teachers jsonb;
begin
  s := app.assert_session_access(p_session_id, 'SESSION', 'SUA', true);
  v_room := coalesce(p_room_id, s.room_id);
  if p_date is null or p_start is null or p_end is null or p_end <= p_start then
    return jsonb_build_object('room_clash', '[]'::jsonb, 'teacher_clash', '[]'::jsonb, 'past_date', false, 'before_start', null);
  end if;
  -- Luật R-LOP-08: trùng phòng cùng ngày, giờ giao nhau với buổi còn sống của lớp khác (hoặc buổi khác của cùng lớp).
  select coalesce(jsonb_agg(format('%s ngày %s %s–%s đã có buổi %s · Buổi %s', r.code, to_char(b.session_date, 'DD/MM/YYYY'),
           to_char(b.start_time, 'HH24:MI'), to_char(b.end_time, 'HH24:MI'), c.code, coalesce(b.session_no::text, '—'))), '[]'::jsonb)
    into v_rooms
    from app.class_session b join app.class c on c.id = b.class_id join app.room r on r.id = b.room_id
   where v_room is not null and b.room_id = v_room and b.id <> s.id and b.session_date = p_date
     and b.start_time < p_end and p_start < b.end_time and b.status_code in ('NHAP', 'DA_CHOT', 'DONE');
  select coalesce(jsonb_agg(format('Giáo viên %s đã có buổi %s · Buổi %s ngày %s %s–%s', coalesce(t.display_name, ''), c.code, coalesce(b.session_no::text, '—'),
           to_char(b.session_date, 'DD/MM/YYYY'), to_char(b.start_time, 'HH24:MI'), to_char(b.end_time, 'HH24:MI'))), '[]'::jsonb)
    into v_teachers
    from app.class_session b join app.class c on c.id = b.class_id left join app.user_account t on t.id = b.teacher_id
   where s.teacher_id is not null and b.teacher_id = s.teacher_id and b.id <> s.id and b.session_date = p_date
     and b.start_time < p_end and p_start < b.end_time and b.status_code in ('NHAP', 'DA_CHOT', 'DONE');
  -- Luật mig 944: báo trước ngày đã qua (bị chặn khi lưu) và ngày trước khai giảng (chỉ cảnh báo).
  return jsonb_build_object('room_clash', v_rooms, 'teacher_clash', v_teachers,
                            'past_date', app.session_move_is_past(s.session_date, p_date),
                            'before_start', app.session_move_before_start_warning(s.class_id, p_date));
end;
$$;

revoke execute on function app.session_move_before_start_warning(uuid, date), app.session_move_is_past(date, date) from public, anon, authenticated;

select set_config('hmt.migration', '', false);
