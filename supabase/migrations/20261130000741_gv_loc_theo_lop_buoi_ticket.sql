-- A-30-14 (X2a, BA Cổng Giáo viên 29/11 mục 8): lọc theo lớp cho smart button «Buổi học» và «Yêu cầu» của Chi tiết lớp.
-- Thêm tham số p_class_id (mặc định null = như cũ) vào hai hàm đọc của cổng giáo viên. Đổi chữ ký nên bỏ hàm cũ rồi tạo lại và cấp lại quyền.
-- Thân hàm chép nguyên bản mới nhất (teacher_my_sessions: 20261129000724; teacher_class_tickets: 20261126000678), chỉ thêm điều kiện lọc.
-- Không thêm chỉ mục: đã có class_session_class_idx, class_session_teacher_idx, class_session_assistant_idx, ticket_class_idx.

drop function app.teacher_my_sessions(text, date, date, integer, integer, text[]);

-- app.teacher_my_sessions(chế độ, từ ngày, đến ngày, số dòng, bỏ qua, mã nhãn, lớp) -> {total, rows}
-- Làm gì: buổi mà người đang đăng nhập là giáo viên hoặc trợ giảng, kèm nhãn và tiến độ. Ai được gọi: tài khoản có Điểm danh · Xem.
-- Đầu vào mới: p_class_id để null thì mọi lớp; có giá trị thì chỉ buổi của mình thuộc lớp đó (lớp không có buổi của mình: 0 dòng).
-- Luật: R-GV-08 (chỉ buổi của mình), R-GV-15 (nhãn).
create or replace function app.teacher_my_sessions(p_mode text default 'NGAY', p_from date default null, p_to date default null,
                                                   p_limit integer default 50, p_offset integer default 0,
                                                   p_labels text[] default null,
                                                   p_class_id uuid default null)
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
             when 'NGAY' then s.session_date between v_from and v_to and s.status_code in ('NHAP', 'DA_CHOT', 'DONE')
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
           'room_name', (select r.name from app.room r where r.id = coalesce(p.room_id, (select sl.room_id from app.class_slot sl where sl.id = p.slot_id))),
           'level_code', c.level_code,
           'level_name', (select ci.name from app.catalog_item ci where ci.catalog_code = 'LEVEL' and ci.code = c.level_code),
           'class_type_code', c.class_type_code,
           'class_type_name', (select ci.name from app.catalog_item ci where ci.catalog_code = 'CLASS_TYPE' and ci.code = c.class_type_code),
           'session_type_name', (select ci.name from app.catalog_item ci where ci.catalog_code = 'SESSION_TYPE' and ci.code = p.type_code),
           'my_role', case when p.teacher_id = auth.uid() then 'GIAO_VIEN' else 'TRO_GIANG' end,
           'has_content', app.session_has_content(p.id),
           'deadline_at', app.session_ends_at(p.id) + make_interval(hours => app.get_setting_int('teacher_session_complete_hours', p.branch_id)::integer),
           'pending_reason', case when p.status_code = 'DONE' then null else app.session_pending_reason(p.id) end,
           -- B-29-01: nhãn và tiến độ (app.session_labels, cùng hàm với CRM).
           'labels', p.lb -> 'labels', 'progress', p.lb -> 'progress')
           order by p.session_date, p.start_time, p.id), '[]'::jsonb)
    into v_total, v_rows
    from page p join app.class c on c.id = p.class_id;
  return jsonb_build_object('total', v_total, 'rows', v_rows);
end;
$$;

revoke execute on function app.teacher_my_sessions(text, date, date, integer, integer, text[], uuid) from public, anon, authenticated;
grant execute on function app.teacher_my_sessions(text, date, date, integer, integer, text[], uuid) to authenticated;

drop function app.teacher_class_tickets(integer, integer);

-- app.teacher_class_tickets(giới hạn, vị trí, lớp) -> {total, rows}
-- Làm gì: ticket của lớp mình được phân công và ticket mình tạo. Ai được gọi: giáo viên, trợ giảng, Admin (đủ hai bước).
-- Đầu vào mới: p_class_id để null thì như cũ; có giá trị thì chỉ ticket gắn lớp đó, trong đúng phạm vi cũ.
-- Luật: R-CS-10, AS-09.
create or replace function app.teacher_class_tickets(p_limit integer default null, p_offset integer default 0, p_class_id uuid default null)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_limit integer := least(greatest(coalesce(p_limit, app.get_setting_int('list_page_size_default')), 1), app.get_setting_int('list_page_size_max'));
  v_offset integer := greatest(coalesce(p_offset, 0), 0);
  v_total bigint;
  v_rows jsonb;
begin
  if not app.has_role_or_admin(array['TEACHER', 'TA']) then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Chỉ giáo viên, trợ giảng xem được ticket lớp mình.');
  end if;
  perform app.require_feature('AFTERSALE', app.current_branch_id());
  with f as (
    select t from app.ticket t
     -- Admin: mọi ticket gắn lớp hoặc do giáo viên báo, ở mọi cơ sở; giáo viên, trợ giảng như cũ.
     -- A-30-14 (BA Cổng GV mục 8, AS-09): lọc theo lớp. Chỉ thu hẹp trong phạm vi sẵn có ở điều kiện dưới (R-CS-10).
     where (p_class_id is null or t.class_id = p_class_id)
       and case when (select app.has_role_or_admin('{}')) then t.class_id is not null or t.ticket_type = 'GV'
                else t.branch_id = app.current_branch_id()
                     and (t.created_by = (select auth.uid()) or (t.class_id is not null and app.is_assigned_to_class(t.class_id))) end
  ), page as (
    select * from f order by (t).created_at desc, (t).id limit v_limit offset v_offset
  )
  select (select count(*) from f),
         coalesce(jsonb_agg(app.ticket_row(p.t)
           || jsonb_build_object('class_code', (select k.code from app.class k where k.id = (p.t).class_id),
                                 'student_name', (select s.full_name from app.student s where s.id = (p.t).student_id))
           order by (p.t).created_at desc, (p.t).id), '[]'::jsonb)
    into v_total, v_rows
    from page p;
  return jsonb_build_object('total', v_total, 'rows', v_rows);
end;
$$;

revoke execute on function app.teacher_class_tickets(integer, integer, uuid) from public, anon, authenticated;
grant execute on function app.teacher_class_tickets(integer, integer, uuid) to authenticated;
