-- Migration 767 (Code B, 30/11/2026, thẻ B-30-30, Chat cấp số 23:16): app.session_overview trả thêm class_id của buổi để ngăn kéo nhận xét
-- một em (khung GV2-01_ngan_keo) vẽ radar «So với trung bình n buổi trước» và «BTVN buổi trước» từ app.teacher_student_dashboard (cần mã lớp).
-- KHÔNG đổi quyền xem: kiểm quyền vẫn ở app.session_overview_base (gọi trước, bị chặn thì dừng); class_id là mã của lớp mà người xem buổi
-- đã được thấy (mã lớp class_code vốn đã trả). Chỉ sửa hàm bọc của migration 734, không đụng phần tiến độ (session_overview_base).
-- Chỉ mục: không thêm (đọc class_session theo khoá chính).

-- app.session_overview(buổi): tiến độ các việc của buổi kèm phòng, giáo viên, trợ giảng (734); 767 thêm class_id. Ai gọi: người được xem buổi.
-- Luật R-GV-08, R-GV-13: quyền kiểm trong session_overview_base (gọi trước, bị chặn thì dừng); chỉ trả tên nhân sự, không số điện thoại.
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
  return v_overview || app.session_people(p_session_id)
         || jsonb_build_object('class_id', (select s.class_id from app.class_session s where s.id = p_session_id));
end;
$$;
revoke all on function app.session_overview(uuid) from public, anon;
grant execute on function app.session_overview(uuid) to authenticated;
