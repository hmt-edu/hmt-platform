-- Migration 1133 (Chat 22:51 28/12, KHO-VIEC mục 8): ô tìm ở Lịch dạy (cổng GV) tìm được theo tên học sinh.
-- Lịch dạy tải buổi bằng app.teacher_my_sessions rồi lọc ô tìm trong trình duyệt theo môn, mã lớp. Dòng buổi không mang danh sách học sinh
-- (không tải tên mọi em của mọi buổi về máy). Hàm mới nhận các buổi màn đang có (tối đa một trang) và chữ tìm, trả những buổi có em
-- trùng tên; giao diện gộp kết quả này với phần lọc môn, mã lớp.
--
-- app.teacher_sessions_by_student(p_session_ids uuid[], p_q text) → uuid[]
--   Ai gọi: giáo viên, trợ giảng (ATTENDANCE · XEM như teacher_my_sessions).
--   Luật R-GV-08: chỉ buổi người gọi dạy hoặc trợ giảng; buổi khác trong mảng bị bỏ qua im lặng, nên giáo viên lớp khác không dò được tên.
--   Luật R-GV-13: chỉ trả mã buổi, không trả tên, SĐT, phụ huynh, tiền.
--   Em «trong buổi»: dòng điểm danh của buổi; buổi chưa có dòng điểm danh (buổi tương lai) thì các em đang xếp vào lớp.
--   Tìm bỏ dấu, không phân biệt hoa thường (app.fold_text), khớp một phần tên (strpos: ký tự % _ trong chữ tìm không thành ký tự đại diện); chữ tìm trống thì trả mảng rỗng.
--   Chỉ mục: dùng sẵn session_attendance (session_id, student_id) unique và enrollment_class_class_open_idx; mỗi lần gọi tối đa 100 buổi.

create or replace function app.teacher_sessions_by_student(p_session_ids uuid[], p_q text)
returns uuid[]
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_q text := app.fold_text(btrim(coalesce(p_q, '')));
  v_ids uuid[];
begin
  if app.permission_scope('ATTENDANCE', 'XEM') is null then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền xem buổi dạy.');
  end if;
  if v_q = '' or coalesce(cardinality(p_session_ids), 0) = 0 then
    return '{}'::uuid[];
  end if;
  -- Trần một trang (quy ước hiệu năng): màn chỉ gửi các buổi đang hiện.
  if cardinality(p_session_ids) > 100 then -- allow-number: trần phân trang theo quy ước hiệu năng
    perform app.raise_error('HMT_THAM_SO_SAI', 'Quá nhiều buổi trong một lần tìm.');
  end if;

  select coalesce(array_agg(s.id order by s.session_date, s.start_time, s.id), '{}'::uuid[]) into v_ids
    from app.class_session s
   where s.id = any (p_session_ids)
     -- Luật R-GV-08: chỉ buổi của chính người gọi (cùng điều kiện với teacher_my_sessions).
     and auth.uid() in (s.teacher_id, s.assistant_id)
     and s.status_code <> 'DA_THAY'
     and (
       -- Em có dòng điểm danh trong buổi.
       exists (select 1 from app.session_attendance sa join app.student st on st.id = sa.student_id
                where sa.session_id = s.id and strpos(app.fold_text(st.full_name), v_q) > 0)
       -- Buổi chưa có dòng điểm danh: các em đang xếp vào lớp.
       or (not exists (select 1 from app.session_attendance sa where sa.session_id = s.id)
           and exists (select 1 from app.enrollment_class ec
                         join app.enrollment e on e.id = ec.enrollment_id
                         join app.student st on st.id = e.student_id
                        where ec.class_id = s.class_id and ec.end_date is null
                          and strpos(app.fold_text(st.full_name), v_q) > 0))
     );
  return v_ids;
end;
$$;
revoke execute on function app.teacher_sessions_by_student(uuid[], text) from public, anon, authenticated;
grant execute on function app.teacher_sessions_by_student(uuid[], text) to authenticated;
