-- Mig 954 (Code E, CAO; Chat cấp số và giao việc 15:47 22/12, theo thư Migrate 15:32 mục 2).
-- 14 học sinh do tài khoản thử tạo trên cơ sở THẬT của staging (mã hệ thống, không có mã cũ) đang được báo cáo đếm là học sinh đang học:
--   CS1: HSSTCS11 … HSSTCS18 (8 em, tạo 19/11); CS4: HSDM261214CS4A1 … HSDM261214CS4A6 (6 em, tạo 14/12).
-- Làm như mig 936 phần 8 (cơ hội thử): đánh dấu is_demo cho học sinh và các bản ghi nối với các em mà báo cáo đọc theo dấu:
--   ghi danh (học sinh đang học, M13 đọc dấu của ghi danh), đơn chỉ gồm dòng của các em này (doanh số đọc dấu của đơn), phiếu thu của các đơn đó.
-- (1) app.mark_demo_students(mã cơ sở, mã học sinh[]): hàm con, không cấp cho ai. (2) Khối DO chỉ chạy khi môi trường là STAGING; nơi khác
-- không làm gì. Không thêm chỉ mục: chạy một lần trên 14 mã (student.code có chỉ mục unique).

select set_config('hmt.migration', 'on', false);

-- (1) Đánh dấu dữ liệu thử cho học sinh tạo bằng tài khoản thử trên cơ sở thật. Ai gọi: khối (2) của migration này (chỉ STAGING), pgTAP.
-- Đầu vào: mã cơ sở, danh sách mã học sinh. Kết quả: {students, enrollments, orders} số bản ghi thuộc phạm vi (tính cả đã có dấu).
-- Luật: chỉ học sinh đúng mã, đúng cơ sở, KHÔNG có mã cũ (không phải dòng nạp). Đơn chỉ nhận dấu khi MỌI dòng đơn là của các em này
-- (đơn có dòng của em khác giữ nguyên, để không bỏ doanh số thật). Chạy lại không đổi gì.
create or replace function app.mark_demo_students(p_branch_code text, p_codes text[])
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_st uuid[];
  v_ord uuid[];
  v_enr integer;
begin
  select coalesce(array_agg(s.id), '{}') into v_st
    from app.student s
    join app.branch b on b.id = s.branch_id
   where b.code = p_branch_code and s.legacy_ref is null and s.code = any (p_codes);
  -- Đơn có ít nhất một dòng của các em này và không dòng nào của em khác (dòng không gắn học sinh cũng giữ đơn lại).
  select coalesce(array_agg(so.id), '{}') into v_ord
    from app.sales_order so
   where exists (select from app.sales_order_line l where l.order_id = so.id and l.student_id = any (v_st))
     and not exists (select from app.sales_order_line l where l.order_id = so.id and (l.student_id is null or not (l.student_id = any (v_st))));
  select count(*) into v_enr from app.enrollment e where e.student_id = any (v_st);

  update app.student set is_demo = true where id = any (v_st) and not is_demo;
  update app.enrollment set is_demo = true where student_id = any (v_st) and not is_demo;
  update app.sales_order set is_demo = true where id = any (v_ord) and not is_demo;
  update app.receipt set is_demo = true where order_id = any (v_ord) and not is_demo;
  return jsonb_build_object('students', cardinality(v_st), 'enrollments', v_enr, 'orders', cardinality(v_ord));
end;
$$;
revoke execute on function app.mark_demo_students(text, text[]) from public, anon, authenticated;

-- (2) Chỉ STAGING: 14 học sinh thử do Migrate liệt kê 15:32 22/12.
do $$
begin
  if exists (select from app.deployment_env where env_code = 'STAGING') then
    perform app.mark_demo_students('CS1', array(select 'HSSTCS' || g from generate_series(11, 18) g)); -- allow-number: mã học sinh thử do Migrate liệt kê
    perform app.mark_demo_students('CS4', array(select 'HSDM261214CS4A' || g from generate_series(1, 6) g)); -- allow-number: mã học sinh thử do Migrate liệt kê
  end if;
end;
$$;

select set_config('hmt.migration', '', false);
