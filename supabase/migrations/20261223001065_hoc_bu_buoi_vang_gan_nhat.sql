-- YC-03 Tạo yêu cầu học bù (Soi UX Đào tạo dòng 121, phần máy chủ): cạnh tên mỗi em hiện buổi vắng gần nhất ở lớp này.
-- Chỉ đọc, không thêm bảng hay cột.
-- Chỉ mục dùng: session_attendance_class_idx (class_id) để lấy điểm danh của lớp;
-- khoá chính class_session (id) để nối ngày buổi. Một lớp chỉ vài chục buổi × vài chục em nên không cần chỉ mục mới.

-- app.class_last_absences(p_class_id): buổi vắng gần nhất của từng em trong lớp.
-- Ai gọi: người được tạo yêu cầu buổi ở cơ sở của lớp (SESSION · TAO), như save_makeup_request (mig 141).
-- Đầu vào: id lớp. Kết quả: [{student_id, session_date}], mỗi em có ít nhất một buổi vắng thì một dòng.
-- Luật:
--   * Vắng tính theo ô giáo viên, ô chính thức (R-DD-02): VANG_CO_PHEP, VANG_KHONG_PHEP.
--   * Bỏ dòng điểm danh đã loại (is_active false) và buổi huỷ hoặc đã thay (HUY_*, DA_THAY).
create or replace function app.class_last_absences(p_class_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_branch uuid;
begin
  select c.branch_id into v_branch from app.class c where c.id = p_class_id;
  if v_branch is null then
    perform app.raise_error('HMT_KHONG_TIM_THAY', 'Không tìm thấy lớp.');
  end if;

  -- Quyền: như tạo yêu cầu học bù.
  perform app.assert_can('SESSION', 'TAO', v_branch);

  return coalesce((
    select jsonb_agg(jsonb_build_object('student_id', x.student_id, 'session_date', x.last_date))
    from (
      select sa.student_id, max(s.session_date) as last_date
      from app.session_attendance sa
      join app.class_session s on s.id = sa.session_id
      where sa.class_id = p_class_id
        and sa.is_active
        -- R-DD-02: ô giáo viên là trạng thái chính thức.
        and sa.teacher_status_code in ('VANG_CO_PHEP', 'VANG_KHONG_PHEP')
        -- Buổi huỷ hoặc đã thay không tính.
        and s.status_code not in ('HUY_CO_PHI', 'HUY_KHONG_PHI', 'DA_THAY')
      group by sa.student_id
    ) x
  ), '[]'::jsonb);
end;
$$;

revoke all on function app.class_last_absences(uuid) from public, anon;
grant execute on function app.class_last_absences(uuid) to authenticated;
