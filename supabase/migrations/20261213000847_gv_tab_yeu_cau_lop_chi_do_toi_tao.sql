-- Migration 847 (Code E, 14/12/2026): tab «Yêu cầu» của một lớp (GV11) chỉ hiện yêu cầu do chính giáo viên tạo.
-- Chat 03:24: nhất quán với danh sách «Hỗ trợ» (migration 842, anh Trường chốt 14/12 00:54, R-GV-25). Bản trước (764) cho giáo viên thấy cả yêu cầu
-- người khác tạo gắn lớp mình. Chỉ đổi điều kiện phạm vi của app.teacher_class_tickets (create or replace, chữ ký, cột trả về, quyền gọi giữ nguyên).
-- Admin như cũ. Không thêm chỉ mục: lọc theo created_by dùng ticket_created_by_idx (có từ trước).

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
     -- 847 (anh Trường chốt 14/12/2026 00:54, Chat 03:24): giáo viên, trợ giảng chỉ thấy yêu cầu DO MÌNH TẠO (như danh sách Hỗ trợ, migration 842).
     -- Admin như cũ: mọi ticket gắn lớp hoặc do giáo viên báo.
     where (p_class_id is null or t.class_id = p_class_id)
       and case when v_admin then t.class_id is not null or t.ticket_type = 'GV'
                else t.branch_id = app.current_branch_id() and t.created_by = v_me end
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
