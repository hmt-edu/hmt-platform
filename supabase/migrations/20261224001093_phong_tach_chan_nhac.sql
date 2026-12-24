-- Mig 1093 (Chat 16:41 24/12, dòng Soi UX moi-tester-1607; nối mig 1082, Q-176): phòng tách CHẶN và NHẮC, lịch tuần theo luật phòng mới.
--   (1) app.session_move_check, app.session_request_clash_check: thêm room_block (câu chặn của luật phòng, lưu hoặc duyệt sẽ bị từ chối)
--       và room_note (câu nhắc sĩ số vượt số chỗ, không chặn). room_clash giữ nguyên là gộp cả hai (giao diện cũ, bài kiểm cũ vẫn chạy).
--       Giao diện Dời buổi, Duyệt yêu cầu buổi khoá nút sớm khi room_block có câu.
--   (2) app.week_sessions: cờ room_clash tính bằng app.room_rule_violation (luật đang chặn khi lưu), thay cờ «chung phòng chồng giờ» cũ;
--       hai lớp riêng chung phòng trong mức không còn bị tô. Buổi Done không tô (đã học xong, như class_clash_warnings). Cờ trùng giáo viên giữ nguyên.
--       Luật phòng không miễn lớp luân phiên cùng nhóm (trigger mig 1082 cũng không miễn), nên lịch tô đúng những gì sẽ bị chặn.
-- Thân hàm: session_move_check, session_request_clash_check chép bản mig 1082 (không migration nào sau 1082 đổi hai hàm);
--   week_sessions chép bản mig 865 (bản xuất bằng pg_get_functiondef; không migration nào sau 865 đổi hàm này). Chỉ đổi các dòng ghi «Mig 1093».
-- Hiệu năng: room_rule_violation tra buổi cùng phòng cùng ngày qua chỉ mục class_session_room_date_idx (mig 1082); lịch tuần tối đa 14 ngày một cơ sở.
--   Không thêm bảng, không thêm chỉ mục. Quyền giữ nguyên (create or replace giữ grant).
select set_config('hmt.migration', 'on', false);

-- (1a) app.session_move_check: chép mig 1082, thêm room_block, room_note.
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
  v_rule jsonb;
  v_block jsonb;
  v_note jsonb;
begin
  s := app.assert_session_access(p_session_id, 'SESSION', 'SUA', true);
  v_room := coalesce(p_room_id, s.room_id);
  if p_date is null or p_start is null or p_end is null or p_end <= p_start then
    return jsonb_build_object('room_clash', '[]'::jsonb, 'room_block', '[]'::jsonb, 'room_note', '[]'::jsonb,
                              'teacher_clash', '[]'::jsonb, 'past_date', false, 'before_start', null);
  end if;
  -- Luật phòng mig 1082 (Q-176): câu chặn (lưu sẽ bị từ chối) và câu nhắc sĩ số.
  v_rule := app.room_rule_violation(v_room, p_date, p_start, p_end, s.class_id, s.id);
  -- Mig 1093: tách câu CHẶN (room_block, lưu sẽ bị từ chối) và câu NHẮC sĩ số (room_note, không chặn) để giao diện khoá nút sớm.
  v_block := to_jsonb(array_remove(array[v_rule ->> 'message'], null));
  v_note := to_jsonb(array_remove(array[app.room_capacity_note(v_room, s.class_id)], null));
  v_rooms := v_block || v_note;
  select coalesce(jsonb_agg(format('Giáo viên %s đã có buổi %s · Buổi %s ngày %s %s–%s', coalesce(t.display_name, ''), c.code, coalesce(b.session_no::text, '—'),
           to_char(b.session_date, 'DD/MM/YYYY'), to_char(b.start_time, 'HH24:MI'), to_char(b.end_time, 'HH24:MI'))), '[]'::jsonb)
    into v_teachers
    from app.class_session b join app.class c on c.id = b.class_id left join app.user_account t on t.id = b.teacher_id
   where s.teacher_id is not null and b.teacher_id = s.teacher_id and b.id <> s.id and b.session_date = p_date
     and b.start_time < p_end and p_start < b.end_time and b.status_code in ('NHAP', 'DA_CHOT', 'DONE');
  -- Luật mig 944: báo trước ngày đã qua (bị chặn khi lưu) và ngày trước khai giảng (chỉ cảnh báo).
  return jsonb_build_object('room_clash', v_rooms, 'room_block', v_block, 'room_note', v_note, 'teacher_clash', v_teachers,
                            'past_date', app.session_move_is_past(s.session_date, p_date),
                            'before_start', app.session_move_before_start_warning(s.class_id, p_date));
end;
$$;

-- (1b) app.session_request_clash_check: chép mig 1082, thêm room_block, room_note.
create or replace function app.session_request_clash_check(p_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  r app.session_request;
  v_teacher uuid;
  v_teachers jsonb;
  v_rooms jsonb;
  v_block jsonb;
  v_note jsonb;
begin
  select * into r from app.session_request where id = p_id;
  if r.id is null then
    perform app.raise_error('HMT_KHONG_TIM_THAY', 'Không tìm thấy yêu cầu buổi.');
  end if;
  perform app.assert_can('SESSION', 'DUYET', r.branch_id);
  if r.kind in ('BO_TRO', 'HOC_BU') then
    v_teacher := coalesce(r.teacher_id, (select sl.teacher_id from app.class_slot sl where sl.class_id = r.class_id and sl.is_active order by sl.weekday, sl.start_time limit 1));
  else
    select sl.teacher_id into v_teacher
      from app.class_slot sl
     where sl.class_id = r.class_id and sl.is_active
     order by (sl.weekday = extract(isodow from r.session_date)::integer) desc, sl.weekday, sl.start_time
     limit 1;
  end if;
  select coalesce(jsonb_agg(format('Giáo viên %s đã có buổi %s · %s ngày %s %s–%s', coalesce(t.display_name, ''), c.code,
           case when b.session_no is null then coalesce(ty.name, 'buổi khác') else 'Buổi ' || b.session_no end,
           to_char(b.session_date, 'DD/MM/YYYY'), to_char(b.start_time, 'HH24:MI'), to_char(b.end_time, 'HH24:MI'))
           order by b.start_time), '[]'::jsonb)
    into v_teachers
    from app.class_session b join app.class c on c.id = b.class_id
    left join app.user_account t on t.id = b.teacher_id
    left join app.catalog_item ty on ty.catalog_code = 'SESSION_TYPE' and ty.code = b.type_code
   where v_teacher is not null and b.teacher_id = v_teacher and b.session_date = r.session_date
     and b.start_time < r.end_time and r.start_time < b.end_time and b.status_code in ('NHAP', 'DA_CHOT', 'DONE');
  -- Mig 1082 (Q-176): phòng theo luật phòng mới (câu chặn khi duyệt sẽ bị từ chối, và câu nhắc sĩ số), thay danh sách mọi buổi chung phòng.
  -- Mig 1093: tách câu CHẶN (room_block: duyệt sẽ bị từ chối) và câu NHẮC sĩ số (room_note: không chặn); room_clash giữ là gộp cả hai.
  v_block := to_jsonb(array_remove(array[app.room_rule_violation(r.room_id, r.session_date, r.start_time, r.end_time, r.class_id, null) ->> 'message'], null));
  v_note := to_jsonb(array_remove(array[app.room_capacity_note(r.room_id, r.class_id)], null));
  v_rooms := v_block || v_note;
  return jsonb_build_object('teacher_clash', v_teachers, 'room_clash', v_rooms, 'room_block', v_block, 'room_note', v_note);
end;
$$;

-- (2) app.week_sessions: chép mig 865 (pg_get_functiondef), cờ room_clash theo luật phòng mig 1082.
CREATE OR REPLACE FUNCTION app.week_sessions(p_branch_id uuid, p_from date, p_to date)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
-- Mig 1093: room_clash = buổi chưa Done vi phạm luật phòng học (app.room_rule_violation), như lúc lưu sẽ bị chặn.
declare
  v_scope text := app.permission_scope('CLASS', 'XEM');
begin
  if v_scope is null
     or (v_scope = 'CO_SO' and not app.in_my_branches(p_branch_id))
     or (v_scope = 'DUOC_PHAN_CONG') then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền xem lịch tuần của cơ sở này.');
  end if;
  if p_to < p_from or p_to - p_from > 13 then -- allow-number: tối đa 14 ngày một lần xem lịch tuần
    perform app.raise_error('HMT_THAM_SO_SAI', 'Khoảng ngày xem lịch không hợp lệ (tối đa 14 ngày).');
  end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object(
             'session_id', s.id, 'class_id', c.id, 'class_code', c.code, 'group_id', c.group_id,
             'session_date', s.session_date, 'start_time', s.start_time, 'end_time', s.end_time,
             'status_code', s.status_code, 'type_code', s.type_code,
             'teacher_name', app.staff_display_name(s.teacher_id), 'assistant_name', app.staff_display_name(s.assistant_id),
             'room_id', s.room_id, 'room_name', (select r.name from app.room r where r.id = s.room_id),
             'room_clash', s.room_id is not null and s.status_code in ('NHAP', 'DA_CHOT')
                            and app.room_rule_violation(s.room_id, s.session_date, s.start_time, s.end_time, s.class_id, s.id) is not null,
             'teacher_clash', s.teacher_id is not null and exists (
                select from app.class_session o
                 where o.id <> s.id and o.teacher_id = s.teacher_id and o.session_date = s.session_date and o.status_code in ('NHAP', 'DA_CHOT', 'DONE')
                   and o.start_time < s.end_time and o.end_time > s.start_time
                   and not (o.class_id in (select c2.id from app.class c2 where c2.group_id is not null and c2.group_id = c.group_id))))
           order by s.session_date, s.start_time, c.code)
      from app.class_session s join app.class c on c.id = s.class_id
     where s.branch_id = p_branch_id and s.session_date between p_from and p_to and s.status_code in ('NHAP', 'DA_CHOT', 'DONE')), '[]'::jsonb);
end;
$function$;

select set_config('hmt.migration', '', false);
