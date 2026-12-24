-- Mig 1082 (Code D; anh chốt Q-176 10:02 24/12 «CHẶN», luật phòng học 09:53; Chat duyệt cách làm 10:39): CHẶN XẾP PHÒNG SAI.
-- Thay phần phòng của R-LOP-08 (trước đây trùng phòng chỉ cảnh báo). Bốn trường hợp:
--   (a) lớp riêng vào phòng đã đủ số lớp riêng CÙNG LÚC (đỉnh chồng giờ, không đếm cả buổi) → chặn HMT_PHONG_DU_LOP_RIENG;
--   (b) lớp nhóm chung giờ với lớp riêng (hoặc ngược lại) → chặn HMT_PHONG_NHOM_CHUNG_RIENG;
--   (c) hai lớp nhóm cùng phòng chồng giờ → chặn HMT_PHONG_TRUNG_LOP_NHOM;
--   (d) sĩ số đông hơn số chỗ của phòng → chỉ nhắc (không chặn).
--   Thêm (Chat 10:39): phòng cơ sở khai «chỉ lớp nhóm» mà xếp lớp riêng, hoặc «chỉ lớp riêng» mà xếp lớp nhóm → chặn
--   HMT_PHONG_SAI_LOAI_LOP («vì cơ sở đã tự khai»).
-- Cấu hình đọc từ mig 1078 (Code E): app.room.usage_code (NHOM / RIENG / CA_HAI), app.room_private_max(phòng) = số lớp riêng tối đa cùng lúc
--   của phòng (mức phòng, không vượt mức cơ sở; phòng NHOM trả 0); số chỗ app.room.capacity (trống = không nhắc).
-- Làm ở MỘT chỗ: trigger AFTER INSERT/UPDATE trên app.class_session (như trùng người dạy, mig 808, 1058), nên phủ đủ đổi buổi, xếp lịch lớp,
--   sinh buổi tự động, yêu cầu buổi, buổi bù. Chỉ kiểm dòng vừa thêm, vừa đổi phòng, ngày, giờ, hoặc vừa sống lại: dữ liệu cũ đang sai
--   không bị khoá (chỉ báo ở cảnh báo lớp).
-- Bộ nạp không chặn: bỏ qua khi đang chạy migration (hmt.migration = on), một lần nạp theo gói (hmt.import_run, mig 816), hoặc nạp lẻ
--   một tab qua hai hàm cổng import_records, import_training_records (cờ riêng hmt.import_gate, Chat 14:29 chọn cách (a)).
-- Đổi thêm: app.session_move_check (chép mig 944) trả câu chặn hoặc nhắc của luật mới thay danh sách trùng phòng cũ;
--   app.class_clash_warnings (chép mig 100) chỉ đếm cặp buổi vi phạm luật mới: hai lớp riêng chung phòng trong mức không còn báo nhầm.
-- Chỉ mục: thêm class_session (room_id, session_date) cho tra buổi cùng phòng cùng ngày (trigger chạy mỗi lần lưu buổi).
select set_config('hmt.migration', 'on', false);

-- Chỉ mục (lý do): luật phòng tra mọi buổi cùng phòng, cùng ngày ở mỗi lần lưu buổi; một phần vì nhiều buổi chưa có phòng.
create index if not exists class_session_room_date_idx on app.class_session (room_id, session_date) where room_id is not null;

-- ---------------------------------------------------------------------------
-- (1) Luật phòng cho một khung giờ.
-- Ai gọi: trigger bên dưới, app.session_move_check (nội bộ, không cấp cho người dùng).
-- Đầu vào: phòng, ngày, giờ đầu, giờ cuối, lớp sẽ học, buổi bỏ qua (buổi đang sửa).
-- Kết quả: {code, message} của trường hợp bị chặn đầu tiên, hoặc NULL. Buổi so là buổi còn sống (NHAP, DA_CHOT, DONE) cùng phòng, cùng ngày,
--   giờ giao nhau (chạm mép không tính), như luật trùng giờ người dạy.
-- ---------------------------------------------------------------------------
create or replace function app.room_rule_violation(p_room uuid, p_date date, p_start time, p_end time, p_class_id uuid, p_exclude uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_room app.room;
  v_private boolean;
  v_max integer;
  v_peak integer;
  v_other text;
begin
  select * into v_room from app.room where id = p_room;
  if v_room.id is null or p_date is null or p_start is null or p_end is null or p_end <= p_start then
    return null;
  end if;
  select c.class_type_code = 'LR' into v_private from app.class c where c.id = p_class_id;
  v_private := coalesce(v_private, false);

  -- Luật thêm (Chat 10:39): phòng sai loại lớp cơ sở đã khai.
  if (v_room.usage_code = 'NHOM' and v_private) or (v_room.usage_code = 'RIENG' and not v_private) then
    return jsonb_build_object('code', 'HMT_PHONG_SAI_LOAI_LOP',
      'message', format('Phòng %s chỉ dùng cho %s. Chọn phòng khác.', v_room.name,
                        case when v_room.usage_code = 'NHOM' then 'lớp nhóm' else 'lớp riêng' end));
  end if;

  -- Luật (b), (c): buổi lớp nhóm khác chồng giờ trong phòng.
  select c.code into v_other
    from app.class_session b join app.class c on c.id = b.class_id
   where b.room_id = p_room and b.session_date = p_date and b.id is distinct from p_exclude
     and b.start_time < p_end and p_start < b.end_time and b.status_code in ('NHAP', 'DA_CHOT', 'DONE')
     and c.class_type_code <> 'LR'
   order by b.start_time, c.code limit 1;
  if v_other is not null then
    return jsonb_build_object('code', case when v_private then 'HMT_PHONG_NHOM_CHUNG_RIENG' else 'HMT_PHONG_TRUNG_LOP_NHOM' end,
      'message', format('Phòng %s ngày %s, %s–%s đã có lớp nhóm %s. %s', v_room.name, to_char(p_date, 'DD/MM/YYYY'),
                        to_char(p_start, 'HH24:MI'), to_char(p_end, 'HH24:MI'), v_other,
                        case when v_private then 'Lớp riêng không học chung giờ với lớp nhóm trong một phòng.'
                             else 'Hai lớp nhóm không học cùng phòng cùng giờ.' end));
  end if;

  -- Luật (b) chiều ngược lại: lớp nhóm vào phòng đang có lớp riêng.
  if not v_private then
    select c.code into v_other
      from app.class_session b join app.class c on c.id = b.class_id
     where b.room_id = p_room and b.session_date = p_date and b.id is distinct from p_exclude
       and b.start_time < p_end and p_start < b.end_time and b.status_code in ('NHAP', 'DA_CHOT', 'DONE')
       and c.class_type_code = 'LR'
     order by b.start_time, c.code limit 1;
    if v_other is not null then
      return jsonb_build_object('code', 'HMT_PHONG_NHOM_CHUNG_RIENG',
        'message', format('Phòng %s ngày %s, %s–%s đang có lớp riêng %s. Lớp nhóm không học chung giờ với lớp riêng trong một phòng.',
                          v_room.name, to_char(p_date, 'DD/MM/YYYY'), to_char(p_start, 'HH24:MI'), to_char(p_end, 'HH24:MI'), v_other));
    end if;
    return null;
  end if;

  -- Luật (a): đỉnh số lớp riêng cùng lúc trong khung, cộng buổi này, không vượt mức của phòng.
  -- Đỉnh của các khoảng nằm ở một lúc bắt đầu (của khung này hoặc của buổi khác trong khung).
  v_max := app.room_private_max(p_room);
  select coalesce(max(k.n), 0) into v_peak
    from (select t.at, count(*) as n
            from (select p_start as at
                  union
                  select b.start_time from app.class_session b
                   where b.room_id = p_room and b.session_date = p_date and b.id is distinct from p_exclude
                     and b.start_time >= p_start and b.start_time < p_end and b.status_code in ('NHAP', 'DA_CHOT', 'DONE')) t
            join app.class_session b on b.room_id = p_room and b.session_date = p_date and b.id is distinct from p_exclude
                                    and b.start_time <= t.at and t.at < b.end_time and b.status_code in ('NHAP', 'DA_CHOT', 'DONE')
            join app.class c on c.id = b.class_id and c.class_type_code = 'LR'
           group by t.at) k;
  if v_peak + 1 > coalesce(v_max, 0) then
    return jsonb_build_object('code', 'HMT_PHONG_DU_LOP_RIENG',
      'message', format('Phòng %s ngày %s, %s–%s đã có %s lớp riêng cùng lúc, tối đa %s. Chọn phòng hoặc giờ khác.', v_room.name,
                        to_char(p_date, 'DD/MM/YYYY'), to_char(p_start, 'HH24:MI'), to_char(p_end, 'HH24:MI'), v_peak, coalesce(v_max, 0)));
  end if;
  return null;
end;
$$;
revoke all on function app.room_rule_violation(uuid, date, time, time, uuid, uuid) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- (2) Nhắc sĩ số đông hơn số chỗ (luật (d), không chặn).
-- Ai gọi: app.session_move_check. Kết quả: câu nhắc, hoặc NULL khi phòng chưa khai số chỗ hoặc còn đủ chỗ.
-- Sĩ số: học sinh đang xếp lớp (dòng xếp lớp đang mở, ghi danh Đã xếp lớp, Đang học, Bảo lưu), như app.class_seats_left.
-- ---------------------------------------------------------------------------
create or replace function app.room_capacity_note(p_room uuid, p_class_id uuid)
returns text
language sql
stable
security definer
set search_path = ''
as $$
  select format('Lớp có %s học sinh, phòng %s có %s chỗ.', x.n, r.name, r.capacity)
    from app.room r
    cross join lateral (select count(*)::int as n
                          from app.enrollment_class ec join app.enrollment e on e.id = ec.enrollment_id
                         where ec.class_id = p_class_id and ec.end_date is null
                           and e.status_code in ('DA_XEP_LOP', 'DANG_HOC', 'BAO_LUU')) x
   where r.id = p_room and r.capacity is not null and x.n > r.capacity;
$$;
revoke all on function app.room_capacity_note(uuid, uuid) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- (3) Trigger chặn. Ai gọi: trigger class_session_room_rule_ins, _upd. Vi phạm thì lỗi có mã, cả giao dịch lùi lại.
-- Luật: không kiểm khi đang chạy migration hoặc một lần nạp (bộ nạp không chặn; dữ liệu cũ sai chỉ báo).
-- ---------------------------------------------------------------------------
create or replace function app.assert_session_room_rule()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v jsonb;
begin
  if coalesce(current_setting('hmt.migration', true), '') = 'on' or nullif(current_setting('hmt.import_run', true), '') is not null then
    return null;
  end if;
  -- Luật (Chat 14:29): nạp lẻ một tab đi qua hàm cổng (cờ hmt.import_gate chỉ sống trong lúc hàm nạp chạy) thì không chặn phòng.
  if coalesce(current_setting('hmt.import_gate', true), '') = 'on' then
    return null;
  end if;
  v := app.room_rule_violation(new.room_id, new.session_date, new.start_time, new.end_time, new.class_id, new.id);
  if v is not null then
    perform app.raise_error(v ->> 'code', v ->> 'message');
  end if;
  return null;
end;
$$;
revoke all on function app.assert_session_room_rule() from public, anon, authenticated;

create trigger class_session_room_rule_ins
  after insert on app.class_session
  for each row
  when (new.room_id is not null and new.status_code in ('NHAP', 'DA_CHOT', 'DONE'))
  execute function app.assert_session_room_rule();

create trigger class_session_room_rule_upd
  after update of room_id, session_date, start_time, end_time, status_code on app.class_session
  for each row
  when (new.room_id is not null and new.status_code in ('NHAP', 'DA_CHOT', 'DONE')
        and (new.room_id is distinct from old.room_id
             or (new.session_date, new.start_time, new.end_time) is distinct from (old.session_date, old.start_time, old.end_time)
             or old.status_code not in ('NHAP', 'DA_CHOT', 'DONE')))
  execute function app.assert_session_room_rule();

-- ---------------------------------------------------------------------------
-- (4) app.session_move_check: chép mig 944. Chỉ đổi phần phòng: «room_clash» trả câu chặn của luật phòng mới (nếu có) và câu nhắc sĩ số
--   (nếu có), thay danh sách mọi buổi chung phòng (hai lớp riêng chung phòng trong mức không còn báo). Phần giáo viên, ngày giữ nguyên.
-- ---------------------------------------------------------------------------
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
begin
  s := app.assert_session_access(p_session_id, 'SESSION', 'SUA', true);
  v_room := coalesce(p_room_id, s.room_id);
  if p_date is null or p_start is null or p_end is null or p_end <= p_start then
    return jsonb_build_object('room_clash', '[]'::jsonb, 'teacher_clash', '[]'::jsonb, 'past_date', false, 'before_start', null);
  end if;
  -- Luật phòng mig 1082 (Q-176): câu chặn (lưu sẽ bị từ chối) và câu nhắc sĩ số.
  v_rule := app.room_rule_violation(v_room, p_date, p_start, p_end, s.class_id, s.id);
  v_rooms := to_jsonb(array_remove(array[v_rule ->> 'message', app.room_capacity_note(v_room, s.class_id)], null));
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

-- ---------------------------------------------------------------------------
-- (5) app.class_clash_warnings: chép mig 100. Phần phòng chỉ đếm buổi sắp tới của lớp vi phạm luật phòng mới (dữ liệu cũ sai vẫn được báo),
--   không còn đếm mọi buổi chung phòng. Ngày so theo giờ Việt Nam (app.vn_today). Phần giáo viên giữ nguyên.
-- ---------------------------------------------------------------------------
create or replace function app.class_clash_warnings(p_class_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_room integer;
  v_teacher integer;
  v_out jsonb := '[]'::jsonb;
begin
  select count(*) into v_room
    from app.class_session a
   where a.class_id = p_class_id and a.status_code in ('NHAP', 'DA_CHOT') and a.room_id is not null and a.session_date >= app.vn_today()
     and app.room_rule_violation(a.room_id, a.session_date, a.start_time, a.end_time, a.class_id, a.id) is not null;
  select count(*) into v_teacher
    from app.class_session a join app.class_session b
      on b.class_id <> a.class_id and b.session_date = a.session_date and b.teacher_id = a.teacher_id
         and b.start_time < a.end_time and a.start_time < b.end_time
         and b.status_code in ('NHAP', 'DA_CHOT', 'DONE')
   where a.class_id = p_class_id and a.status_code in ('NHAP', 'DA_CHOT') and a.teacher_id is not null and a.session_date >= app.vn_today();
  if v_room > 0 then
    v_out := v_out || to_jsonb(format('Có %s buổi xếp phòng sai luật phòng học.', v_room));
  end if;
  if v_teacher > 0 then
    v_out := v_out || to_jsonb(format('Có %s buổi trùng giáo viên với lớp khác.', v_teacher));
  end if;
  return v_out;
end;
$$;
revoke execute on function app.class_clash_warnings(uuid) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- (6) app.session_request_clash_check: chép mig 642. Chỉ đổi phần phòng như app.session_move_check (luật phòng mới; khi duyệt, buổi sinh ra
--   đi qua trigger chặn). Phần giáo viên giữ nguyên.
-- ---------------------------------------------------------------------------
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
  v_rooms := to_jsonb(array_remove(array[app.room_rule_violation(r.room_id, r.session_date, r.start_time, r.end_time, r.class_id, null) ->> 'message',
                                         app.room_capacity_note(r.room_id, r.class_id)], null));
  return jsonb_build_object('teacher_clash', v_teachers, 'room_clash', v_rooms);
end;
$$;
comment on function app.session_request_clash_check(uuid) is 'G21: cảnh báo trùng giờ giáo viên; phòng theo luật phòng học mig 1082 (duyệt sẽ bị chặn nếu sai luật). Chỉ đọc.';
revoke execute on function app.session_request_clash_check(uuid) from public, anon;
grant execute on function app.session_request_clash_check(uuid) to authenticated;

-- ---------------------------------------------------------------------------
-- (9) Cờ nạp lẻ ở hai hàm cổng (Chat 14:29 24/12, cách (a)).
-- Hộp nạp một tab (useImportData.runImport) gọi thẳng import_records / import_training_records, không qua import_run_batch nên không có
-- hmt.import_run (Code A 14:15). Không chép thân hai hàm dài: đổi tên bản đang chạy thành *_core, hàm cổng cùng tên, cùng chữ ký,
-- cùng mặc định đặt cờ hmt.import_gate = 'on' (chỉ trong giao dịch), gọi bản *_core, rồi TRẢ cờ về giá trị cũ, để lệnh lưu tay sau đó
-- trong cùng giao dịch vẫn bị chặn. Lỗi ở bản *_core thì giao dịch (hoặc điểm lưu của người gọi) lùi lại cả cờ.
-- Cờ chỉ được app.assert_session_room_rule đọc: chỉ nới luật PHÒNG, không nới luật khác.
-- Ghi chú cho người sửa sau: thân nạp nay ở app.import_records_core, app.import_training_records_core (sửa ở đó, không ghi đè hàm cổng).
-- Quyền: hàm cổng security invoker, cấp như cũ; bản *_core giữ quyền cũ (gọi thẳng chỉ mất phần nới phòng, không thêm quyền gì).
-- ---------------------------------------------------------------------------
alter function app.import_records(text, jsonb, boolean, text) rename to import_records_core;
alter function app.import_training_records(text, jsonb, boolean, text) rename to import_training_records_core;

create function app.import_records(p_kind text, p_rows jsonb, p_commit boolean default false, p_file_name text default null)
returns jsonb
language plpgsql
security invoker
set search_path = ''
as $$
declare
  v_old text := current_setting('hmt.import_gate', true);
  v jsonb;
begin
  perform set_config('hmt.import_gate', 'on', true);
  v := app.import_records_core(p_kind, p_rows, p_commit, p_file_name);
  -- Trả cờ về giá trị cũ: không để dính sang lệnh sau trong cùng giao dịch.
  perform set_config('hmt.import_gate', coalesce(v_old, ''), true);
  return v;
end;
$$;
revoke execute on function app.import_records(text, jsonb, boolean, text) from public, anon;
grant execute on function app.import_records(text, jsonb, boolean, text) to authenticated;

create function app.import_training_records(p_kind text, p_rows jsonb, p_commit boolean default false, p_file_name text default null)
returns jsonb
language plpgsql
security invoker
set search_path = ''
as $$
declare
  v_old text := current_setting('hmt.import_gate', true);
  v jsonb;
begin
  perform set_config('hmt.import_gate', 'on', true);
  v := app.import_training_records_core(p_kind, p_rows, p_commit, p_file_name);
  -- Trả cờ về giá trị cũ: không để dính sang lệnh sau trong cùng giao dịch.
  perform set_config('hmt.import_gate', coalesce(v_old, ''), true);
  return v;
end;
$$;
revoke execute on function app.import_training_records(text, jsonb, boolean, text) from public, anon;
grant execute on function app.import_training_records(text, jsonb, boolean, text) to authenticated;

select set_config('hmt.migration', '', false);

