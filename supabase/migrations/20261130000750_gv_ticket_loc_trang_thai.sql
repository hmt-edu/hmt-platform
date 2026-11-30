-- Migration 750 (Code C, 30/11/2026, thẻ C-30-18 phần GV2-06 b + a; Chat chốt 12:20): bảng và Kanban «Hỗ trợ» ở cổng Giáo viên
-- (khung GV2-06_bang_ticket, GV2-06_kanban_ticket).
-- b) Chip lọc «Đang mở», «Chờ thông tin», «Đã xử lý, chờ xác nhận» lọc ở máy chủ (tham số p_filter); đếm theo 7 trạng thái ở máy chủ
--    (status_counts, cho Kanban và số trên chip), không tải cả danh sách về trình duyệt.
-- a) Mỗi dòng thêm nature_code (tính chất gắn theo nhóm con: Cần hỗ trợ, Phản ánh), session (buổi của yêu cầu Sửa sau Done,
--    session_edit_request; ô Buổi chung cho mọi ticket làm ở phần d) và can_open (người gọi mở được trang chi tiết: người tạo,
--    người được giao, Admin; ticket người khác tạo trên lớp mình chỉ xem tóm tắt, R-GV-25).
-- Phạm vi dòng giữ nguyên migration 741 (R-CS-10, AS-09); chỉ thu hẹp thêm theo trạng thái.
drop function app.teacher_class_tickets(integer, integer, uuid);

-- Nhóm trạng thái của từng chip (khung GV2-06). Mã chip là mã kỹ thuật, chữ hiện lấy từ khung ở giao diện.
create or replace function app.teacher_ticket_filter_statuses(p_filter text)
returns text[]
language sql
immutable
set search_path = ''
as $$
  select case p_filter
           when 'DANG_MO' then array['MOI', 'DA_GIAO', 'DANG_XU_LY', 'CHO_THONG_TIN']
           when 'CHO_THONG_TIN' then array['CHO_THONG_TIN']
           when 'CHO_XAC_NHAN' then array['DA_XU_LY']
         end;
$$;
revoke execute on function app.teacher_ticket_filter_statuses(text) from public, anon, authenticated;

-- Buổi của ticket để hiện ở danh sách, chi tiết: {session_id, session_no, session_date} hoặc null. Nội bộ. Hiện lấy buổi của yêu cầu
-- Sửa sau Done (session_edit_request); migration sau thêm ô Buổi cho mọi ticket thì chỉ định nghĩa lại hàm này.
create or replace function app.ticket_session_json(p_ticket_id uuid)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select jsonb_build_object('session_id', cs.id, 'session_no', cs.session_no, 'session_date', cs.session_date)
    from app.session_edit_request r join app.class_session cs on cs.id = r.session_id
   where r.ticket_id = p_ticket_id
   order by r.created_at
   limit 1;
$$;
revoke execute on function app.ticket_session_json(uuid) from public, anon, authenticated;

-- app.teacher_class_tickets(giới hạn, vị trí, lớp, chip) -> {total, rows, status_counts{trạng thái: số}}
-- Ai được gọi: giáo viên, trợ giảng, Admin (đủ hai bước), như migration 741.
-- Đầu vào: p_filter null = mọi trạng thái; 'DANG_MO' | 'CHO_THONG_TIN' | 'CHO_XAC_NHAN'; mã khác báo lỗi.
-- total và rows theo chip; status_counts đếm cả phạm vi (sau lọc lớp, trước lọc chip) để Kanban và chip hiện số.
create or replace function app.teacher_class_tickets(p_limit integer default null, p_offset integer default 0, p_class_id uuid default null,
                                                     p_filter text default null)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_limit integer := least(greatest(coalesce(p_limit, app.get_setting_int('list_page_size_default')), 1), app.get_setting_int('list_page_size_max'));
  v_offset integer := greatest(coalesce(p_offset, 0), 0);
  v_statuses text[] := app.teacher_ticket_filter_statuses(p_filter);
  v_admin boolean;
  v_me uuid := (select auth.uid());
  v_total bigint;
  v_rows jsonb;
  v_counts jsonb;
begin
  if not app.has_role_or_admin(array['TEACHER', 'TA']) then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Chỉ giáo viên, trợ giảng xem được ticket lớp mình.');
  end if;
  perform app.require_feature('AFTERSALE', app.current_branch_id());
  if p_filter is not null and v_statuses is null then
    perform app.raise_error('HMT_THIEU_THONG_TIN', 'Bộ lọc trạng thái không có.');
  end if;
  v_admin := app.has_role_or_admin('{}');
  with scope as materialized (
    select t from app.ticket t
     -- Phạm vi như migration 741: Admin mọi ticket gắn lớp hoặc do giáo viên báo; giáo viên, trợ giảng ticket mình tạo và ticket lớp mình.
     where (p_class_id is null or t.class_id = p_class_id)
       and case when v_admin then t.class_id is not null or t.ticket_type = 'GV'
                else t.branch_id = app.current_branch_id()
                     and (t.created_by = v_me or (t.class_id is not null and app.is_assigned_to_class(t.class_id))) end
  ), f as (
    -- Luật khung GV2-06: chip lọc theo nhóm trạng thái.
    select s.t from scope s where v_statuses is null or (s.t).status_code = any (v_statuses)
  ), page as (
    select * from f order by (t).created_at desc, (t).id limit v_limit offset v_offset
  )
  select (select count(*) from f),
         coalesce(jsonb_agg(app.ticket_row(p.t)
           || jsonb_build_object(
                'class_code', (select k.code from app.class k where k.id = (p.t).class_id),
                'student_name', (select s.full_name from app.student s where s.id = (p.t).student_id),
                'nature_code', (select c.nature_code from app.ticket_category c where c.code = (p.t).category_code),
                'session', app.ticket_session_json((p.t).id),
                -- R-GV-25: chỉ người tạo, người được giao (và Admin) mở được chi tiết có trao đổi.
                'can_open', v_admin or v_me = (p.t).created_by or v_me is not distinct from (p.t).assignee_id)
           order by (p.t).created_at desc, (p.t).id), '[]'::jsonb),
         (select coalesce(jsonb_object_agg(x.status_code, x.n), '{}'::jsonb)
            from (select (s.t).status_code, count(*) as n from scope s group by (s.t).status_code) x)
    into v_total, v_rows, v_counts
    from page p;
  return jsonb_build_object('total', v_total, 'rows', v_rows, 'status_counts', v_counts);
end;
$$;
revoke execute on function app.teacher_class_tickets(integer, integer, uuid, text) from public, anon, authenticated;
grant execute on function app.teacher_class_tickets(integer, integer, uuid, text) to authenticated;
