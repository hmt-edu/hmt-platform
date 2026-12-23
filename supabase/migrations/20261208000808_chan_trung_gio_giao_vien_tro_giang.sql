-- Migration 808 (KHO 2.2, anh chốt 08/12/2026 14:30): giáo viên VÀ trợ giảng không được có hai buổi chồng giờ.
-- Thay «chỉ cảnh báo» của R-LOP-08 (23/10) bằng CHẶN ở mọi chỗ sinh hoặc đổi buổi. Cách làm: MỘT hàm kiểm dùng chung
-- (app.session_staff_clash) và trigger trên app.class_session gọi hàm đó, nên mọi đường ghi buổi đều qua: lưu thời khoá biểu
-- và duyệt lớp (sinh lịch), sinh lại lịch, duyệt học bù, bổ trợ, củng cố, kiểm tra, đổi giáo viên hoặc dạy thay một buổi,
-- dời buổi, đổi lịch qua phiếu, buổi thêm cuối lịch khi trung tâm huỷ.
-- Luật:
--   * Trùng = hai buổi còn sống (Nháp, Chốt lịch, Hoàn thành) cùng ngày, giờ giao nhau (chạm đầu mút không tính), có chung một người
--     ở vai giáo viên hoặc trợ giảng (giáo viên buổi này là trợ giảng buổi kia cũng tính). Buổi huỷ, buổi đã thay không tính.
--   * Lớp luân phiên Đại/Hình (R-LOP-13) không trùng: hai lớp xen kẽ tuần nên không có buổi thật cùng ngày (kiểm ở cấp buổi thật).
--   * Không tự sửa dữ liệu cũ: chỉ kiểm khi thêm buổi, hoặc khi đổi ngày, giờ, giáo viên, trợ giảng của buổi, hoặc buổi sống lại.
--     Chuyển trạng thái giữa Nháp, Chốt lịch, Hoàn thành (tự chốt, tự hoàn thành) không kiểm, nên buổi trùng có sẵn vẫn chạy tiếp.
-- Trùng phòng vẫn chỉ cảnh báo (R-LOP-08 giữ nguyên phần phòng).
-- Hiệu năng: tra theo chỉ mục có sẵn class_session_teacher_idx (teacher_id, session_date) và class_session_assistant_idx
-- (assistant_id, session_date); không thêm chỉ mục.

-- Nhãn vận hành của buổi (chốt Chat 08/12/2026, Ra soát #1212): buổi thêm cuối lịch khi trung tâm huỷ mà người dạy bị trùng giờ thì
-- thêm KHÔNG có người đó và ghi «Cần xếp giáo viên (trùng giờ khi thêm buổi bù)». Chỉ để hiện, không lọc nên không cần chỉ mục.
alter table app.class_session add column staff_note text;
comment on column app.class_session.staff_note is 'Nhãn vận hành: buổi thêm cuối lịch bị bỏ người dạy vì trùng giờ, cần xếp lại (R-LOP-08, 08/12/2026).';

-- app.person_session_clash(người, ngày, giờ đầu, giờ cuối, buổi bỏ qua): buổi đầu tiên còn sống mà người này đang dạy (GV hoặc TG)
-- chồng giờ khung đã cho, hoặc NULL. Ai gọi: các hàm nội bộ bên dưới (không cấp cho người dùng).
-- Kết quả jsonb: role (vai của người ở buổi kia: «Giáo viên» / «Trợ giảng»), name (tên người, có thể rỗng), class_code,
-- line («<mã lớp> · Buổi n ngày dd/mm/yyyy, hh:mm–hh:mm»).
create or replace function app.person_session_clash(p_person uuid, p_date date, p_start time, p_end time, p_exclude uuid)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  -- Luật trùng giờ người dạy (R-LOP-08, 08/12): buổi khác còn sống, cùng ngày, giờ giao nhau (chạm mép không tính), người ở vai GV hoặc TG.
  select jsonb_build_object(
           'role', case when b.teacher_id = p_person then 'Giáo viên' else 'Trợ giảng' end,
           'name', coalesce(nullif(btrim(u.display_name), ''), ''),
           'class_code', c.code,
           'line', format('%s · %s ngày %s, %s–%s', c.code,
                          case when b.session_no is null then coalesce(ty.name, 'buổi khác') else 'Buổi ' || b.session_no end,
                          to_char(b.session_date, 'DD/MM/YYYY'), to_char(b.start_time, 'HH24:MI'), to_char(b.end_time, 'HH24:MI')))
    from app.class_session b
    join app.class c on c.id = b.class_id
    left join app.user_account u on u.id = p_person
    left join app.catalog_item ty on ty.catalog_code = 'SESSION_TYPE' and ty.code = b.type_code
   where p_person is not null
     and b.session_date = p_date and b.id is distinct from p_exclude
     and (b.teacher_id = p_person or b.assistant_id = p_person)
     and b.start_time < p_end and p_start < b.end_time
     and b.status_code in ('NHAP', 'DA_CHOT', 'DONE')
   order by b.start_time, c.code
   limit 1
$$;

revoke all on function app.person_session_clash(uuid, date, time, time, uuid) from public, anon, authenticated;

-- app.session_staff_clash(buổi): câu báo buổi đầu tiên chồng giờ với người dạy của buổi đã cho, hoặc NULL nếu không trùng.
-- Ai gọi: trigger bên dưới (nội bộ, không cấp cho người dùng). Đầu vào: id buổi. Kết quả: câu tiếng Việt nêu người, lớp, buổi, ngày, giờ.
-- Xét giáo viên trước, rồi trợ giảng. Người chưa có tên thì câu bỏ phần tên (không để hai dấu cách).
create or replace function app.session_staff_clash(p_session_id uuid)
returns text
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  s app.class_session;
  v jsonb;
begin
  select * into s from app.class_session where id = p_session_id;
  -- Buổi không còn sống (huỷ, đã thay) hoặc chưa có người dạy thì không kiểm.
  if s.id is null or s.status_code not in ('NHAP', 'DA_CHOT', 'DONE') or (s.teacher_id is null and s.assistant_id is null) then
    return null;
  end if;
  v := coalesce(app.person_session_clash(s.teacher_id, s.session_date, s.start_time, s.end_time, s.id),
                app.person_session_clash(s.assistant_id, s.session_date, s.start_time, s.end_time, s.id));
  if v is null then
    return null;
  end if;
  return concat_ws(' ', v ->> 'role', nullif(v ->> 'name', '')) || ' đã có buổi ' || (v ->> 'line')
         || '. Một người không được dạy hai buổi chồng giờ.';
end;
$$;

revoke all on function app.session_staff_clash(uuid) from public, anon, authenticated;

-- app.assert_no_session_staff_clash(): trigger AFTER (chạy cuối câu lệnh nên thấy đủ các buổi vừa sinh cùng lúc). Trùng thì chặn
-- bằng lỗi HMT_TRUNG_GIO_NGUOI_DAY, cả giao dịch lùi lại (không buổi nào được ghi).
create or replace function app.assert_no_session_staff_clash()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_msg text;
begin
  v_msg := app.session_staff_clash(new.id);
  if v_msg is not null then
    perform app.raise_error('HMT_TRUNG_GIO_NGUOI_DAY', v_msg);
  end if;
  return null;
end;
$$;

revoke all on function app.assert_no_session_staff_clash() from public, anon, authenticated;

-- Thêm buổi còn sống.
create trigger class_session_staff_clash_ins
  after insert on app.class_session
  for each row
  when (new.status_code in ('NHAP', 'DA_CHOT', 'DONE') and (new.teacher_id is not null or new.assistant_id is not null))
  execute function app.assert_no_session_staff_clash();

-- Đổi ngày, giờ, người dạy của buổi còn sống, hoặc buổi sống lại. Đổi trạng thái giữa các trạng thái sống thì không kiểm.
create trigger class_session_staff_clash_upd
  after update of session_date, start_time, end_time, teacher_id, assistant_id, status_code on app.class_session
  for each row
  when (new.status_code in ('NHAP', 'DA_CHOT', 'DONE') and (new.teacher_id is not null or new.assistant_id is not null)
        and ((new.session_date, new.start_time, new.end_time) is distinct from (old.session_date, old.start_time, old.end_time)
             or new.teacher_id is distinct from old.teacher_id
             or new.assistant_id is distinct from old.assistant_id
             or old.status_code not in ('NHAP', 'DA_CHOT', 'DONE')))
  execute function app.assert_no_session_staff_clash();

-- app.staff_drop_note(bỏ GV, bỏ TG): nhãn vận hành khi buổi thêm cuối lịch phải bỏ người dạy vì trùng giờ, hoặc NULL.
create or replace function app.staff_drop_note(p_drop_teacher boolean, p_drop_assistant boolean)
returns text
language sql
immutable
set search_path = ''
as $$
  select case when p_drop_teacher or p_drop_assistant then
           'Cần xếp ' || concat_ws(', ', case when p_drop_teacher then 'giáo viên' end, case when p_drop_assistant then 'trợ giảng' end)
           || ' (trùng giờ khi thêm buổi bù)'
         end
$$;

revoke all on function app.staff_drop_note(boolean, boolean) from public, anon, authenticated;

-- app.cancel_session: giữ nguyên bản mig 630 (A-23-21), chỉ đổi phần tự thêm buổi cuối lịch (chốt Chat 08/12/2026 theo Ra soát #1212):
-- người dạy (GV, TG xét riêng từng người) đã có buổi chồng giờ buổi thêm thì buổi VẪN được thêm (Nháp) nhưng không có người đó, kèm
-- nhãn staff_note «Cần xếp …»; vận hành xếp người sau. Nhờ vậy «trung tâm huỷ» không bị luật 808 lùi lại.
create or replace function app.cancel_session(p_session_id uuid, p_kind text, p_reason_code text, p_note text default null)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  s app.class_session;
  c app.class;
  v_requires_note boolean;
  v_center boolean;
  v_kind text;
  v_slots jsonb;
  v_made uuid;
  n record;
  v_teacher uuid;
  v_assistant uuid;
begin
  s := app.assert_session_access(p_session_id, 'SESSION', 'SUA', true);
  select * into c from app.class where id = s.class_id;
  perform app.require_feature('VAN_HANH_LOP', s.branch_id);
  -- Luật R-BUOI-09: huỷ được tới khi Done.
  if s.status_code not in ('NHAP', 'DA_CHOT') then
    perform app.raise_error('HMT_BUOI_KHONG_HUY_DUOC', 'Chỉ huỷ được buổi chưa Done và chưa huỷ. Buổi đã Done sai thì sửa điểm danh kèm lý do.');
  end if;
  perform app.assert_catalog_code_active('SESSION_CANCEL_REASON', p_reason_code);
  select requires_note into v_requires_note from app.catalog_item where catalog_code = 'SESSION_CANCEL_REASON' and code = p_reason_code;
  if v_requires_note and btrim(coalesce(p_note, '')) = '' then
    perform app.raise_error('HMT_CAN_GHI_CHU', 'Lý do "Khác" cần ghi chú.');
  end if;
  v_center := p_reason_code like 'TT\_%';
  if v_center then
    -- Luật R-BUOI-06: trung tâm huỷ thì không tính phí.
    v_kind := 'HUY_KHONG_PHI';
  else
    -- Luật R-BUOI-07: học sinh huỷ chỉ áp lớp riêng; người huỷ tự chọn có/không tính phí.
    if c.class_type_code <> 'LR' then
      perform app.raise_error('HMT_HUY_BUOI_HS_CHI_LOP_RIENG', 'Lý do của học sinh chỉ dùng cho lớp riêng. Lớp chung huỷ vì lý do của trung tâm.');
    end if;
    if p_kind is null or p_kind not in ('HUY_CO_PHI', 'HUY_KHONG_PHI') then
      perform app.raise_error('HMT_HUY_BUOI_CAN_CHON_KIEU', 'Chọn huỷ có tính phí hoặc không tính phí.');
    end if;
    v_kind := p_kind;
  end if;
  -- Huỷ có tính phí: cần danh sách để trừ giờ; buổi Nháp thì chốt trước.
  if v_kind = 'HUY_CO_PHI' then
    if s.status_code = 'NHAP' then
      perform app.build_session_roster(s.id);
    end if;
    perform app.deduct_session_hours(s.id);
  end if;
  update app.session_attendance set is_active = false where session_id = s.id and is_active;
  -- Lưu lý do và ghi chú huỷ (BUOI-04: BUOI-01, BUOI-02 hiện lại lý do).
  update app.class_session set status_code = v_kind, cancel_reason_code = p_reason_code, cancel_note = nullif(btrim(coalesce(p_note, '')), '') where id = s.id;

  -- Luật R-BUOI-06: trung tâm huỷ thì tự thêm một buổi vào cuối lịch, đánh lại số buổi.
  -- A-23-21 (G18): buổi học bù, bổ trợ không đánh số nên huỷ không đẩy lịch lớp, không thêm buổi Chính.
  if v_center and app.session_type_numbered(s.type_code) then
    select coalesce(jsonb_agg(jsonb_build_object('start_time', sl.start_time, 'end_time', sl.end_time, 'repeat_weeks', sl.repeat_weeks,
                                                 'first_date', sl.first_date, 'id', sl.id)), '[]'::jsonb)
      into v_slots from app.class_slot sl where sl.class_id = c.id and sl.is_active;
    select x.session_date, x.start_time, x.end_time, sl.id as slot_id, sl.teacher_id, sl.assistant_id, sl.room_id
      into n
      from app.compute_class_schedule(c.branch_id,
             (select max(session_date) from app.class_session where class_id = c.id and status_code in ('NHAP', 'DA_CHOT', 'DONE', 'HUY_CO_PHI')) + 1,
             1, v_slots) x
      join app.class_slot sl on sl.id = (v_slots -> x.slot_no ->> 'id')::uuid
     limit 1;
    if n.session_date is not null then
      -- Luật R-LOP-08 (08/12): người dạy (xét riêng GV, TG) đã có buổi chồng giờ thì buổi thêm không có người đó, ghi nhãn cần xếp.
      v_teacher := case when app.person_session_clash(n.teacher_id, n.session_date, n.start_time, n.end_time, null) is null
                        then n.teacher_id end;
      v_assistant := case when app.person_session_clash(n.assistant_id, n.session_date, n.start_time, n.end_time, null) is null
                          then n.assistant_id end;
      insert into app.class_session (class_id, branch_id, slot_id, session_date, start_time, end_time, teacher_id, assistant_id, room_id, staff_note)
      values (c.id, c.branch_id, n.slot_id, n.session_date, n.start_time, n.end_time, v_teacher, v_assistant, n.room_id,
              app.staff_drop_note(n.teacher_id is not null and v_teacher is null, n.assistant_id is not null and v_assistant is null))
      returning id into v_made;
    end if;
    perform app.renumber_class_sessions(c.id);
    update app.class set expected_end_date = (select max(session_date) from app.class_session
                                               where class_id = c.id and status_code in ('NHAP', 'DA_CHOT', 'DONE', 'HUY_CO_PHI'))
     where id = c.id;
  end if;
  return jsonb_build_object('status', v_kind, 'added_session_id', v_made);
end;
$$;

-- app.session_cancel_preview: giữ nguyên bản mig 630, thêm staff_clash (mảng câu cảnh báo, chốt Chat 08/12/2026): người dạy của buổi
-- sẽ thêm cuối lịch đã có buổi chồng giờ thì báo trước (vàng, không chặn), buổi vẫn được thêm, chưa có người đó.
create or replace function app.session_cancel_preview(p_session_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  s app.class_session;
  v_slots jsonb;
  n record;
  v_no integer;
  v_clash jsonb := '[]'::jsonb;
  r record;
  v jsonb;
begin
  s := app.assert_session_access(p_session_id, 'SESSION', 'SUA', true);
  -- A-23-21: học bù, bổ trợ huỷ không thêm buổi cuối lịch: không có xem trước.
  if not app.session_type_numbered(s.type_code) then
    return jsonb_build_object('added_session_no', null, 'added_date', null, 'staff_clash', '[]'::jsonb);
  end if;
  -- Luật R-BUOI-06: buổi thêm vào cuối lịch, theo các khung giờ đang dùng, sau buổi cuối đang sống.
  select coalesce(jsonb_agg(jsonb_build_object('start_time', sl.start_time, 'end_time', sl.end_time, 'repeat_weeks', sl.repeat_weeks,
                                               'first_date', sl.first_date, 'id', sl.id)), '[]'::jsonb)
    into v_slots from app.class_slot sl where sl.class_id = s.class_id and sl.is_active;
  select x.session_date, x.start_time, x.end_time, sl.teacher_id, sl.assistant_id
    into n
    from app.compute_class_schedule(s.branch_id,
           (select max(session_date) from app.class_session where class_id = s.class_id and status_code in ('NHAP', 'DA_CHOT', 'DONE', 'HUY_CO_PHI')) + 1,
           1, v_slots) x
    join app.class_slot sl on sl.id = (v_slots -> x.slot_no ->> 'id')::uuid
   limit 1;
  -- Sau khi huỷ buổi này (không tính phí) buổi thêm là buổi cuối: số buổi = số buổi đang sống (không kể buổi này) + 1.
  select count(*) + 1 into v_no from app.class_session
   where class_id = s.class_id and status_code in ('NHAP', 'DA_CHOT', 'DONE', 'HUY_CO_PHI') and id <> s.id
     and app.session_type_numbered(type_code);
  -- Luật R-LOP-08 (08/12): báo trước người dạy bị trùng giờ ở buổi sẽ thêm (buổi đang huỷ không còn tính).
  if n.session_date is not null then
    for r in select * from (values (n.teacher_id, 'giáo viên', 1), (n.assistant_id, 'trợ giảng', 2)) t (person, label, ord) order by ord loop -- allow-number: thứ tự hiện (giáo viên trước, trợ giảng sau)
      v := app.person_session_clash(r.person, n.session_date, n.start_time, n.end_time, s.id);
      if v is not null then
        v_clash := v_clash || to_jsonb(format('Buổi %s · %s: %s đã có lớp %s giờ này. Buổi sẽ được thêm, chưa có %s, vận hành xếp sau.',
                                              v_no, to_char(n.session_date, 'DD/MM'),
                                              concat_ws(' ', r.label, nullif(v ->> 'name', '')), v ->> 'class_code', r.label));
      end if;
    end loop;
  end if;
  return jsonb_build_object('added_session_no', case when n.session_date is null then null else v_no end, 'added_date', n.session_date,
                            'staff_clash', v_clash);
end;
$$;
