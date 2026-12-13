-- Migration 848 (Code E, 14/12/2026): tab «Yêu cầu» của một lớp (GV11) chỉ hiện yêu cầu do chính giáo viên tạo.
-- Anh Trường chốt 14/12/2026 00:54 (R-GV-25), Chat 03:24; nhất quán với danh sách «Hỗ trợ» (842). Thay bản 847 (đã bỏ): migration 865 («Thành viên cơ sở»,
-- #1293) tạo lại app.teacher_class_tickets từ bản cũ và chạy SAU 847 nên trả phạm vi «lớp của tôi»; số 848 nằm sau 865 theo ngày để bản này thắng.
-- Chép NGUYÊN hàm của 865 (giữ app.in_my_branches), chỉ đổi điều kiện phạm vi giáo viên: «mình tạo hoặc lớp mình» thành «mình tạo». Admin như cũ.
-- Chữ ký, cột trả về, quyền gọi giữ nguyên. Không thêm chỉ mục: lọc theo created_by dùng ticket_created_by_idx (có từ trước).

CREATE OR REPLACE FUNCTION app.teacher_class_tickets(p_limit integer DEFAULT NULL::integer, p_offset integer DEFAULT 0, p_class_id uuid DEFAULT NULL::uuid, p_filter text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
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
     -- 848 (anh Trường chốt 14/12/2026 00:54): giáo viên, trợ giảng chỉ thấy yêu cầu DO MÌNH TẠO (như danh sách Hỗ trợ, 842). Admin như cũ.
     where (p_class_id is null or t.class_id = p_class_id)
       and case when v_admin then t.class_id is not null or t.ticket_type = 'GV'
                else app.in_my_branches(t.branch_id)
                     and t.created_by = v_me end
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
$function$;
