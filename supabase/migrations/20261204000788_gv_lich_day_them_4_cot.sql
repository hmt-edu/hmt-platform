-- Migration 788 (Code D, 04/12/2026, D-1204-02, anh duyệt 12:00): app.teacher_my_sessions trả thêm 4 trường cho cột Giáo viên, Cơ sở,
-- Hình thức, Loại lớp của màn Lịch dạy /gv (GV2-03).
-- Luật: R-GV-08 (chỉ buổi của chính mình, không đổi), R-GV-13 (không tiền, SĐT, phụ huynh: chỉ tên hiển thị giáo viên, tên cơ sở, danh mục).
-- Làm gì: CHỈ THÊM trường đọc vào mỗi dòng; không đổi chữ ký, phạm vi, quyền, thứ tự, phân trang. Thân hàm chép nguyên bản 760.
--   teacher_name   = tên hiển thị người dạy chính của buổi (app.staff_display_name).
--   branch_id / branch_name = cơ sở của buổi (app.branch), tên đọc từ bảng cơ sở.
--   delivery_mode_code / delivery_mode_name = hình thức học của lớp (app.class.delivery_mode_code, danh mục CLASS_DELIVERY).
--   Loại lớp: đã có class_type_code / class_type_name (CLASS_TYPE), không thêm.
-- Chỉ mục: không thêm. Chỉ tra thêm theo khoá chính (branch, user_account) và danh mục cho tối đa 100 dòng của trang.

-- app.teacher_my_sessions(chế độ, từ ngày, đến ngày, số dòng, bỏ qua, mã nhãn, lớp, gồm buổi Huỷ) -> {total, rows}
-- Thân hàm chép nguyên bản 760, chỉ thêm các đoạn ghi «788».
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
           -- 788: Giáo viên, Cơ sở, Hình thức học cho cột bảng Lịch dạy.
           'teacher_name', app.staff_display_name(p.teacher_id),
           'branch_id', p.branch_id,
           'branch_name', (select b.name from app.branch b where b.id = p.branch_id),
           'delivery_mode_code', c.delivery_mode_code,
           'delivery_mode_name', (select ci.name from app.catalog_item ci where ci.catalog_code = 'CLASS_DELIVERY' and ci.code = c.delivery_mode_code),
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
