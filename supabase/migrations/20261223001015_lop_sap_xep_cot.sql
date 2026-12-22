-- Migration 1015 (Code D, 23/12/2026; Soi UX Đào tạo dòng 11; thay số 1010 theo Chat 04:58): LOP-01 sắp xếp thêm Môn, Cơ sở, Sĩ số
-- (trước chỉ Mã lớp, Khai giảng giảm dần), có cả chiều tăng và giảm; giá trị trống luôn xuống cuối (Code F 03:59).
-- app.list_classes: sửa thẳng trên thân đang chạy (pg_get_functiondef), không chép file, để giữ bản vá của 1011 (che mã cũ, chặn
-- search_text cho giáo viên). Hai chỗ thay, mỗi chỗ phải khớp đúng một lần, không thì dừng. SQL động bắt buộc vì lý do này.
--   (1) CTE page: thêm CTE s tính giá trị sắp (tên môn, mã cơ sở; sĩ số chỉ tính khi sắp theo sĩ số), đánh số ord theo p_sort.
--   (2) Mảng kết quả sắp theo ord (cùng thứ tự với trang).
-- Kết quả vẫn dựng bằng jsonb_build_object nên không lộ cột sort_*. Quyền, phạm vi, bộ lọc, phân trang không đổi.
-- Chỉ mục: không thêm; giá trị sắp tính trên tập đã lọc (một trang danh sách lớp, vài trăm dòng).

select set_config('hmt.migration', 'on', false);

do $do$
declare
  v_def text := pg_get_functiondef('app.list_classes(jsonb,text,integer,integer)'::regprocedure);
  v_pairs text[] := array[
    $o1$  ), page as (
    select * from g
     order by case when p_sort = 'code_desc' then g.code end desc,
              case when p_sort = 'start_desc' then g.start_date end desc,
              g.code
$o1$,
    $n1$  ), s as (
    -- 1015 (Soi UX Đào tạo dòng 11): sắp theo Môn, Cơ sở, Sĩ số ở máy chủ (thêm vào Mã lớp, Khai giảng). Giá trị sắp tính sau khi lọc.
    select g.*,
           (select ci.name from app.catalog_item ci where ci.catalog_code = 'SUBJECT' and ci.code = g.subject_code) as sort_subject,
           (select b2.code from app.branch b2 where b2.id = g.branch_id) as sort_branch,
           case when p_sort in ('size_asc', 'size_desc') then
             (select count(*) from app.enrollment_class ec join app.enrollment e on e.id = ec.enrollment_id
               where ec.class_id = g.id and ec.end_date is null and e.status_code in ('DA_XEP_LOP', 'DANG_HOC', 'BAO_LUU')) end as sort_size
      from g
  ), page as (
    -- Code F 03:59: giá trị trống luôn xuống cuối, cả khi sắp giảm (start_date của lớp là not null; còn tên môn có thể trống).
    select s.*, row_number() over (
             order by case when p_sort = 'code_desc' then s.code end desc nulls last,
                      case when p_sort = 'start_desc' then s.start_date end desc nulls last,
                      case when p_sort = 'start_asc' then s.start_date end asc nulls last,
                      case when p_sort = 'subject_asc' then s.sort_subject end asc nulls last,
                      case when p_sort = 'subject_desc' then s.sort_subject end desc nulls last,
                      case when p_sort = 'branch_asc' then s.sort_branch end asc nulls last,
                      case when p_sort = 'branch_desc' then s.sort_branch end desc nulls last,
                      case when p_sort = 'size_asc' then s.sort_size end asc nulls last,
                      case when p_sort = 'size_desc' then s.sort_size end desc nulls last,
                      s.code) as ord
      from s
     order by ord
$n1$,
    $o2$             order by case when p_sort = 'code_desc' then p.code end desc, case when p_sort = 'start_desc' then p.start_date end desc, p.code), '[]'::jsonb))$o2$,
    $n2$             order by p.ord), '[]'::jsonb))$n2$];
  v_n int;
begin
  for i in 1 .. array_length(v_pairs, 1) / 2 loop -- allow-number: mảng xếp cặp (chữ cũ, chữ mới)
    v_n := (length(v_def) - length(replace(v_def, v_pairs[2 * i - 1], ''))) / length(v_pairs[2 * i - 1]); -- allow-number: chữ cũ ở vị trí lẻ
    if v_n <> 1 then
      raise exception 'Mig 1015: list_classes chỗ thay thứ % khớp % lần (phải đúng 1): thân hàm đã khác, xem lại', i, v_n;
    end if;
    v_def := replace(v_def, v_pairs[2 * i - 1], v_pairs[2 * i]); -- allow-number: chữ mới ở vị trí chẵn
  end loop;
  execute v_def;
end
$do$;
