-- Migration 1040 (Code D, 23/12/2026; Chat 13:33 cấp số; Soi UX Đào tạo dòng 11 phần còn lại): LOP-01 sắp thêm theo Thứ, Giờ học, Giáo viên
-- ở máy chủ, cả chiều tăng và giảm; lớp chưa có khung giờ (trống) luôn xuống cuối.
-- Luật sắp: Thứ = thứ sớm nhất trong tuần của các khung giờ đang dùng (cùng thứ thì giờ bắt đầu sớm hơn trước); Giờ học = giờ bắt đầu sớm
-- nhất; Giáo viên = tên giáo viên đứng đầu theo chữ cái (cột Giáo viên ghi danh sách tên theo chữ cái). Giá trị chỉ tính khi sắp theo cột đó.
-- app.list_classes: vá trên THÂN ĐANG CHẠY (pg_get_functiondef, bản vá 1011, 1015, 1016, 1021 giữ nguyên), mỗi chỗ thay khớp đúng một lần,
-- không thì dừng; SQL động vì lý do này. Quyền, phạm vi, bộ lọc, phân trang không đổi.
-- Chỉ mục: không thêm (class_slot có chỉ mục theo class_id; giá trị sắp tính trên tập đã lọc).

select set_config('hmt.migration', 'on', false);

drop function if exists pg_temp.patch_fn(regprocedure, text[]);
create function pg_temp.patch_fn(p_fn regprocedure, p_pairs text[]) returns void language plpgsql as $f$
declare
  v_def text := pg_get_functiondef(p_fn);
  v_n int;
begin
  for i in 1 .. array_length(p_pairs, 1) / 2 loop -- allow-number: mảng xếp cặp (chữ cũ, chữ mới)
    v_n := (length(v_def) - length(replace(v_def, p_pairs[2 * i - 1], ''))) / length(p_pairs[2 * i - 1]); -- allow-number: chữ cũ ở vị trí lẻ
    if v_n <> 1 then
      raise exception 'Mig 1040: % chỗ thay thứ % khớp % lần (phải đúng 1): thân hàm đã khác, xem lại', p_fn, i, v_n;
    end if;
    v_def := replace(v_def, p_pairs[2 * i - 1], p_pairs[2 * i]); -- allow-number: chữ mới ở vị trí chẵn
  end loop;
  execute v_def;
end;
$f$;

select pg_temp.patch_fn('app.list_classes(jsonb,text,integer,integer)'::regprocedure, array[
$o$           (select b2.code from app.branch b2 where b2.id = g.branch_id) as sort_branch,
$o$,
$n$           (select b2.code from app.branch b2 where b2.id = g.branch_id) as sort_branch,
           -- 1040: Thứ (thứ sớm nhất, rồi giờ bắt đầu), Giờ học (giờ bắt đầu sớm nhất), Giáo viên (tên đầu theo chữ cái); chỉ tính khi cần.
           case when p_sort in ('weekday_asc', 'weekday_desc') then
             (select min(sl.weekday) from app.class_slot sl where sl.class_id = g.id and sl.is_active) end as sort_weekday,
           case when p_sort in ('weekday_asc', 'weekday_desc', 'time_asc', 'time_desc') then
             (select min(sl.start_time) from app.class_slot sl where sl.class_id = g.id and sl.is_active
                and (p_sort in ('time_asc', 'time_desc')
                     or sl.weekday = (select min(x.weekday) from app.class_slot x where x.class_id = g.id and x.is_active))) end as sort_time,
           case when p_sort in ('teacher_asc', 'teacher_desc') then
             (select min(app.staff_display_name(sl.teacher_id)) from app.class_slot sl
               where sl.class_id = g.id and sl.is_active and sl.teacher_id is not null) end as sort_teacher,
$n$,
$o$                      case when p_sort = 'size_desc' then s.sort_size end desc nulls last,
$o$,
$n$                      case when p_sort = 'size_desc' then s.sort_size end desc nulls last,
                      case when p_sort = 'weekday_asc' then s.sort_weekday end asc nulls last,
                      case when p_sort = 'weekday_desc' then s.sort_weekday end desc nulls last,
                      case when p_sort = 'weekday_asc' then s.sort_time end asc nulls last,
                      case when p_sort = 'weekday_desc' then s.sort_time end desc nulls last,
                      case when p_sort = 'time_asc' then s.sort_time end asc nulls last,
                      case when p_sort = 'time_desc' then s.sort_time end desc nulls last,
                      case when p_sort = 'teacher_asc' then s.sort_teacher end asc nulls last,
                      case when p_sort = 'teacher_desc' then s.sort_teacher end desc nulls last,
$n$]);

drop function pg_temp.patch_fn(regprocedure, text[]);
