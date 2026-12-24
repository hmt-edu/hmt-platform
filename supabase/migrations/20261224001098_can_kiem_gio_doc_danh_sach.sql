-- Mig 1098 (Code C, 24/12/2026; Chat 17:43 giao Q-192; mức CAO vì đổi hàm đọc danh sách Ghi danh). Dựng trên mig 1097 (#1959, code-a).
-- Q-192 (anh OK 17:43): ghi danh nạp có dấu «Cần kiểm giờ» (app.legacy_enrollment_check.hours_unknown, mig 1069, 1097) phải tìm được
-- và nhìn thấy ở các màn của nhân viên: danh sách Ghi danh (nhãn, lọc nhanh, cột «Giờ theo file cũ»), hồ sơ ghi danh (khối Quỹ giờ),
-- danh sách học sinh của lớp (nhãn). Nút «Đã kiểm» là hàm app.mark_enrollment_hours_checked của mig 1097 (không đổi ở đây).
-- Mig này CHỈ đổi bốn hàm đọc, không đổi bảng, quyền, dữ liệu:
--   (1) app.enrollment_list: p_filters nhận hours_check (true: chỉ ghi danh còn dấu; false: chỉ ghi danh không có dấu);
--       mỗi dòng trả hours_unknown (dấu đang bật) và file_hours_left (giờ còn lại đúng file cũ, có thể âm; null khi không nạp hay file trống).
--   (2) app.enrollment_group_counts: nhận cùng lọc hours_check, để số của Group By khớp với danh sách.
--   (3) app.enrollment_record: trả 'hours_check' {needed, file_hours_left, checked_at, checked_by_name, checked_note, opening_hours_checked}
--       khi ghi danh là ghi danh nạp có dấu hoặc đã kiểm; không thì null.
--   (4) app.list_class_students: mỗi dòng trả hours_unknown.
-- Ai thấy: như hàm đọc gốc (nhân viên có quyền xem ghi danh, lớp, theo phạm vi cơ sở). Các hàm của cổng Giáo viên, Học tập, Phụ huynh
-- không đổi. app.list_class_students cho giáo viên đọc lớp được phân công (CLASS·XEM DUOC_PHAN_CONG) nên với phạm vi đó luôn trả false
-- (Ra soát 21:34): giáo viên, học sinh, phụ huynh không thấy dấu hay số giờ file cũ.
-- Chỉ mục: không thêm. Dòng đối chiếu đọc theo enrollment_id (unique, chỉ mục sẵn có): lọc dùng exists theo khoá đó; cột, nhãn chỉ tính
-- cho dòng của trang.
-- Cách vá: thay trên THÂN ĐANG CHẠY (pg_get_functiondef), mỗi chỗ thay phải khớp đúng một lần, không thì dừng (bài học #1733).
--   app.enrollment_list: bản 991, vá 1029, 1057, 1087. app.enrollment_group_counts: bản 991. app.enrollment_record: bản 980, vá 1029,
--   1030, 1071. app.list_class_students: bản 995, vá 1086.
-- SQL động có chủ đích: execute thân hàm đã thay, không có dữ liệu người dùng.
select set_config('hmt.migration', 'on', false);

create function pg_temp.patch_fn(p_fn regprocedure, p_old text, p_new text) returns void language plpgsql as $f$
declare
  v_def text := pg_get_functiondef(p_fn);
  v_n int := (length(v_def) - length(replace(v_def, p_old, ''))) / length(p_old);
begin
  if v_n <> 1 then
    raise exception 'Mig 1098: % chỗ thay khớp % lần (phải đúng 1): thân hàm đã khác, xem lại', p_fn, v_n;
  end if;
  execute replace(v_def, p_old, p_new);
end $f$;

-- (1), (2): biến lọc hours_check, cùng một chỗ ở hai hàm.
select pg_temp.patch_fn('app.enrollment_list(jsonb,text,integer,integer)'::regprocedure,
  $o$  v_grade text[] := array(select jsonb_array_elements_text(coalesce(p_filters -> 'grade_code', '[]'::jsonb)));
$o$,
  $n$  v_grade text[] := array(select jsonb_array_elements_text(coalesce(p_filters -> 'grade_code', '[]'::jsonb)));
  v_hours_check boolean := nullif(p_filters ->> 'hours_check', '')::boolean; -- 1098 (Q-192): lọc «Cần kiểm giờ»
$n$);
select pg_temp.patch_fn('app.enrollment_group_counts(jsonb,text[])'::regprocedure,
  $o$  v_grade text[] := array(select jsonb_array_elements_text(coalesce(p_filters -> 'grade_code', '[]'::jsonb)));
$o$,
  $n$  v_grade text[] := array(select jsonb_array_elements_text(coalesce(p_filters -> 'grade_code', '[]'::jsonb)));
  v_hours_check boolean := nullif(p_filters ->> 'hours_check', '')::boolean; -- 1098 (Q-192): lọc «Cần kiểm giờ»
$n$);

-- Luật lọc «Cần kiểm giờ» (Q-192): true giữ ghi danh có dòng đối chiếu nạp đang bật dấu; false giữ ghi danh không có dấu.
select pg_temp.patch_fn('app.enrollment_list(jsonb,text,integer,integer)'::regprocedure,
  $o$         and (cardinality(v_grade) = 0 or f.cur_grade_code = any (v_grade))
$o$,
  $n$         and (cardinality(v_grade) = 0 or f.cur_grade_code = any (v_grade))
         -- 1098 (Q-192): Luật lọc «Cần kiểm giờ» theo dấu ở dòng đối chiếu nạp (đọc theo enrollment_id, unique).
         and (v_hours_check is null or v_hours_check = exists (
               select from app.legacy_enrollment_check k where k.enrollment_id = f.id and k.hours_unknown))
$n$);
select pg_temp.patch_fn('app.enrollment_group_counts(jsonb,text[])'::regprocedure,
  $o$         and (cardinality(v_grade) = 0 or f.cur_grade_code = any (v_grade))
$o$,
  $n$         and (cardinality(v_grade) = 0 or f.cur_grade_code = any (v_grade))
         -- 1098 (Q-192): Luật lọc «Cần kiểm giờ», như app.enrollment_list.
         and (v_hours_check is null or v_hours_check = exists (
               select from app.legacy_enrollment_check k where k.enrollment_id = f.id and k.hours_unknown))
$n$);

-- (1) Cột của dòng: dấu và giờ theo file cũ (chỉ dòng của trang).
select pg_temp.patch_fn('app.enrollment_list(jsonb,text,integer,integer)'::regprocedure,
  $o$'grade_code', p.cur_grade_code, 'grade_name', gr.name)$o$,
  $n$'grade_code', p.cur_grade_code, 'grade_name', gr.name,
             -- 1098 (Q-192): nhãn «Cần kiểm giờ» và cột «Giờ theo file cũ».
             'hours_unknown', coalesce((select k.hours_unknown from app.legacy_enrollment_check k where k.enrollment_id = p.id), false),
             'file_hours_left', (select k.file_hours_left from app.legacy_enrollment_check k where k.enrollment_id = p.id))$n$);

-- (3) Hồ sơ ghi danh, khối Quỹ giờ: dấu, số file cũ, ai kiểm, lúc nào, ghi chú.
select pg_temp.patch_fn('app.enrollment_record(uuid)'::regprocedure,
  $o$'legacy_studied_hours', $o$,
  $n$'hours_check', (select jsonb_build_object(
        'needed', k.hours_unknown, 'file_hours_left', k.file_hours_left,
        'checked_at', k.hours_checked_at, 'checked_by_name', app.staff_display_name(k.hours_checked_by),
        'checked_note', k.hours_checked_note, 'opening_hours_checked', k.opening_hours_checked)
      from app.legacy_enrollment_check k
     where k.enrollment_id = e.id and (k.hours_unknown or k.hours_checked_at is not null)), -- 1098 (Q-192)
    'legacy_studied_hours', $n$);

-- (4) Danh sách học sinh của lớp: nhãn «Cần kiểm giờ».
select pg_temp.patch_fn('app.list_class_students(uuid,jsonb,text,integer,integer)'::regprocedure,
  $o$'enrollment_id', p.enrollment_id, $o$,
  $n$'enrollment_id', p.enrollment_id,
             -- 1098 (Q-192, Ra soát 21:34): chỉ nhân viên thấy dấu; giáo viên (phạm vi DUOC_PHAN_CONG) luôn nhận false.
             'hours_unknown', v_scope <> 'DUOC_PHAN_CONG' and coalesce((select k.hours_unknown from app.legacy_enrollment_check k where k.enrollment_id = p.enrollment_id), false),
             $n$);

drop function pg_temp.patch_fn(regprocedure, text, text);

select set_config('hmt.migration', '', false);
