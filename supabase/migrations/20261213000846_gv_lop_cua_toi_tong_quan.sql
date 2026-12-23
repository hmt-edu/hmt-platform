-- Migration 846 (Code E, 14/12/2026): ba thẻ số đầu màn «Lớp của tôi» (GV10) tính ở máy chủ, có chuyên cần THÁNG NÀY để vẽ vòng %.
-- Chat 03:24 duyệt. Trước đây giao diện cộng từ các dòng đã tải của trang danh sách (chỉ đúng khi tải đủ, lệch theo bộ lọc, chuyên cần tính cả
-- thời gian). Nay một hàm trả đủ số, không phụ thuộc phân trang, bộ lọc.
-- Thêm app.teacher_classes_overview() (số nhiều, khác app.teacher_class_overview của MỘT lớp); không đổi hàm nào có sẵn.
-- Không thêm chỉ mục: dùng lại truy vấn «lớp của tôi» của teacher_my_classes (class_slot theo giáo viên, class_session theo giáo viên) và
-- app.teacher_class_scope_sessions theo từng lớp.

-- ---------------------------------------------------------------------------
-- app.teacher_classes_overview() → jsonb
--   {classes, active, students, attendance_rate, month_start}
-- Làm gì: số liệu tổng của MỌI lớp chưa kết thúc mà người gọi được phân công (khung giờ hoặc buổi, như «Lớp của tôi»).
--   classes = số lớp chưa kết thúc (kể cả chưa khai giảng); active = số lớp đang học (đã khai giảng);
--   students = số học sinh KHÁC NHAU đang xếp ở các lớp đó (một em học hai lớp chỉ tính một);
--   attendance_rate = tỷ lệ có mặt (kể cả đi muộn) / lượt đã điểm danh của các buổi CỦA TÔI từ ngày 1 tháng này đến hôm nay
--   (giờ Việt Nam), làm tròn một số lẻ; chưa có buổi điểm danh thì null (không phải 0).
-- Ai gọi: người có quyền Lớp · Xem (như teacher_my_classes); dữ liệu chỉ gồm lớp của chính người gọi (R-GV-08), không phụ huynh, học phí (R-GV-13).
-- Luật: R-GV-26 (chuyên cần theo công thức báo cáo: dùng app.session_student_facts); chuyên cần «Tháng này» (anh chốt 14/12 00:54).
-- ---------------------------------------------------------------------------
create or replace function app.teacher_classes_overview()
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_uid uuid := (select auth.uid());
  v_today date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
  v_month_start date := date_trunc('month', (now() at time zone 'Asia/Ho_Chi_Minh')::date)::date;
  v_classes uuid[];
  v_active integer;
  v_students integer;
  v_sessions uuid[];
  v_rate numeric;
begin
  -- Quyền: cùng cửa với «Lớp của tôi».
  if app.permission_scope('CLASS', 'XEM') is null then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền xem lớp.');
  end if;
  -- Lớp chưa kết thúc của tôi (khung giờ hoặc buổi, như app.teacher_my_classes; bỏ lớp Huỷ, Từ chối, Đã đóng).
  select coalesce(array_agg(c.id), '{}'), count(*) filter (where c.start_date <= v_today)
    into v_classes, v_active
    from app.class c
   where c.status_code not in ('HUY', 'TU_CHOI', 'DA_DONG')
     and (exists (select from app.class_slot sl where sl.class_id = c.id and sl.is_active and (sl.teacher_id = v_uid or sl.assistant_id = v_uid))
          or exists (select from app.class_session s where s.class_id = c.id and (s.teacher_id = v_uid or s.assistant_id = v_uid)));
  -- Học sinh khác nhau đang xếp ở các lớp đó.
  select count(distinct e.student_id)::integer into v_students
    from app.enrollment_class ec join app.enrollment e on e.id = ec.enrollment_id
   where ec.class_id = any (v_classes) and ec.end_date is null;
  -- Chuyên cần tháng này: các buổi của tôi trong tháng (hàm phạm vi buổi theo từng lớp, R-GV-08), cùng công thức báo cáo.
  select coalesce(array_agg(x.session_id), '{}') into v_sessions
    from unnest(v_classes) as k (class_id),
         lateral unnest(app.teacher_class_scope_sessions(k.class_id, v_month_start, v_today)) as x (session_id);
  select round(100.0 * count(*) filter (where f.present) / nullif(count(*) filter (where f.marked), 0), 1) -- allow-number: phần trăm
    into v_rate
    from app.session_student_facts(v_sessions) f;
  return jsonb_build_object('classes', cardinality(v_classes), 'active', v_active, 'students', v_students,
                            'attendance_rate', v_rate, 'month_start', v_month_start);
end;
$$;
revoke execute on function app.teacher_classes_overview() from public, anon;
grant execute on function app.teacher_classes_overview() to authenticated;
