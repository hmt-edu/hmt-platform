-- Migration 831 (Code A, 13/12/2026, nhóm hàm 1 cổng Giáo viên, Chat duyệt 21:24): danh sách «Vắng liên tiếp» cho GV13 và Trang chủ.
-- Chỉ THÊM một hàm đọc; không bảng, cột, tham số mới. Ngưỡng N là tham số teacher_attention_absent_streak (mig 739, mặc định 2, ghi đè theo cơ sở).
-- Chỉ mục: không thêm (đọc class_session theo class_id, session_attendance theo session_id; EXPLAIN dán ở PR).

-- app.teacher_absent_streak_students(lớp hoặc null, số dòng, bỏ qua) → jsonb
--   {total, rows[{class_id, class_code, student_id, student_name, streak, last_absent_date, session_nos[]}]}
-- Làm gì: các em đang xếp lớp vắng ≥ N buổi ĐÃ ĐIỂM DANH gần nhất liên tiếp (vắng có phép và không phép đều tính; học thử không tính),
--   cùng luật với app.student_absent_streak (mig 756) và «Học sinh cần chú ý» (mig 739). Xếp: chuỗi dài trước, rồi mã lớp, tên em.
-- p_class_id có: một lớp, người gọi phải được phân công lớp đó (HMT_KHONG_CO_QUYEN nếu không). p_class_id null: mọi lớp đang học tôi dạy hoặc trợ giảng.
-- Phân trang ở DB (mặc định/tối đa theo cài đặt). Không SĐT, phụ huynh (R-GV-13).
create or replace function app.teacher_absent_streak_students(p_class_id uuid default null, p_limit integer default null, p_offset integer default 0)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_uid uuid := (select auth.uid());
  v_limit integer;
  v_today date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
begin
  if p_class_id is not null then
    perform app.assert_teacher_class_access(p_class_id);
  elsif app.permission_scope('CLASS', 'XEM') is null then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền xem lớp.');
  end if;
  v_limit := least(greatest(coalesce(p_limit, app.get_setting_int('list_page_size_default')), 1), app.get_setting_int('list_page_size_max'));
  return (
    with cls as (
      select c.id, c.code, app.get_setting_int('teacher_attention_absent_streak', c.branch_id)::integer as n
        from app.class c
       where c.status_code not in ('HUY', 'TU_CHOI')
         and ((p_class_id is not null and c.id = p_class_id)
              or (p_class_id is null and c.status_code <> 'DA_DONG'
                  and (exists (select from app.class_slot sl where sl.class_id = c.id and sl.is_active and (sl.teacher_id = v_uid or sl.assistant_id = v_uid))
                       or exists (select from app.class_session s where s.class_id = c.id and (s.teacher_id = v_uid or s.assistant_id = v_uid)))))
    ), m as (
      -- Mỗi (lớp, em, buổi đã điểm danh), mới → cũ; broken = số buổi KHÔNG vắng tính từ buổi mới nhất tới dòng này (0 = chuỗi chưa đứt).
      select a.*, count(*) filter (where not a.absent)
               over (partition by a.class_id, a.student_id order by a.session_date desc, a.start_time desc, a.session_id) as broken
        from (
          select cls.id as class_id, sa.student_id, s.id as session_id, s.session_no, s.session_date, s.start_time,
                 sa.teacher_status_code in ('VANG_CO_PHEP', 'VANG_KHONG_PHEP') as absent
            from cls
            join app.class_session s on s.class_id = cls.id and s.status_code in ('DA_CHOT', 'DONE') and s.session_date <= v_today
            join app.session_attendance sa on sa.session_id = s.id and sa.is_active and not sa.is_trial and sa.teacher_status_code is not null
        ) a
    ), st as (
      select m.class_id, m.student_id, count(*) as streak, max(m.session_date) as last_absent_date,
             jsonb_agg(m.session_no order by m.session_date, m.start_time) as session_nos
        from m where m.broken = 0 and m.absent group by m.class_id, m.student_id
    ), f as (
      select cls.code as class_code, st.*, stu.full_name
        from st
        join cls on cls.id = st.class_id and st.streak >= cls.n
        join app.student stu on stu.id = st.student_id
       where exists (select from app.enrollment_class ec join app.enrollment e on e.id = ec.enrollment_id
                      where ec.class_id = st.class_id and e.student_id = st.student_id and ec.end_date is null)
    ), page as (
      select * from f order by f.streak desc, f.class_code, f.full_name, f.student_id
       limit v_limit offset greatest(coalesce(p_offset, 0), 0)
    )
    select jsonb_build_object(
      'total', (select count(*) from f),
      'rows', coalesce((select jsonb_agg(jsonb_build_object(
                  'class_id', p.class_id, 'class_code', p.class_code, 'student_id', p.student_id, 'student_name', p.full_name,
                  'streak', p.streak, 'last_absent_date', p.last_absent_date, 'session_nos', p.session_nos)
                  order by p.streak desc, p.class_code, p.full_name, p.student_id) from page p), '[]'::jsonb)));
end;
$$;

revoke execute on function app.teacher_absent_streak_students(uuid, integer, integer) from public, anon;
grant execute on function app.teacher_absent_streak_students(uuid, integer, integer) to authenticated;
