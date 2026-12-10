-- Migration 825 (KHO 5.8, Chat duyệt 11/12 00:35): app.session_overview trả thêm tổng số buổi của lớp và «Buổi trước» cho màn
-- Buổi dạy (canvas S03: «Buổi 16 / 24», «Buổi trước (Buổi 15)», «BTVN cần chấm»).
-- Chỉ sửa hàm bọc của 767; phần tiến độ (session_overview_base) không đổi. KHÔNG trả ghi chú vận hành hay dữ liệu phụ huynh (R-GV-13).
-- Chỉ mục: không thêm (đọc class theo khoá chính, session_content theo khoá chính, dòng nội dung theo khoá (session_id, sort_order);
-- buổi trước dùng app.previous_session có sẵn).

-- app.session_previous(buổi): tổng số buổi của lớp và nội dung, BTVN của buổi liền trước còn sống (nội bộ, nơi gọi đã kiểm quyền).
-- Kết quả: {total_sessions, prev_session_date, prev_lines[], prev_homework_text}. Buổi đầu lớp: ngày và BTVN null, dòng nội dung rỗng.
-- Số buổi trước (prev_session_no) và trạng thái BTVN (prev_homework_state) đã có sẵn trong phần tiến độ.
create or replace function app.session_previous(p_session_id uuid)
returns jsonb
language plpgsql
stable
set search_path = ''
as $$
declare
  v_prev app.class_session;
  v_total integer;
begin
  select c.total_sessions into v_total
    from app.class_session s join app.class c on c.id = s.class_id
   where s.id = p_session_id;
  -- Cùng định nghĩa «buổi trước» với bước chấm BTVN (R-GV-11): bỏ buổi Huỷ, Đã thay.
  v_prev := app.previous_session(p_session_id);
  return jsonb_build_object(
    'total_sessions', v_total,
    'prev_session_date', v_prev.session_date,
    'prev_lines', coalesce((select jsonb_agg(l.line_text order by l.sort_order)
                              from app.session_content_line l where l.session_id = v_prev.id and l.is_active), '[]'::jsonb),
    'prev_homework_text', (select sc.homework_text from app.session_content sc where sc.session_id = v_prev.id));
end;
$$;
revoke all on function app.session_previous(uuid) from public, anon, authenticated;

-- app.session_overview(buổi): tiến độ các việc của buổi kèm phòng, giáo viên, trợ giảng (734), class_id (767), tổng số buổi và buổi trước.
-- Ai gọi: người được xem buổi. Luật R-GV-08, R-GV-13: quyền kiểm trong session_overview_base (gọi trước, bị chặn thì dừng).
-- Quyền theo buổi ĐANG mở: người dạy thay đọc được nội dung, BTVN buổi trước dù không dạy buổi đó (màn chấm BTVN cũng vậy).
create or replace function app.session_overview(p_session_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_overview jsonb;
begin
  v_overview := app.session_overview_base(p_session_id);
  return v_overview || app.session_people(p_session_id) || app.session_previous(p_session_id)
         || jsonb_build_object('class_id', (select s.class_id from app.class_session s where s.id = p_session_id));
end;
$$;
revoke all on function app.session_overview(uuid) from public, anon;
grant execute on function app.session_overview(uuid) to authenticated;
