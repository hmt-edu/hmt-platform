-- Mig 1112 (code-b, 25/12/2026; Chat 16:18 cấp số): «Cần kiểm giờ» (Q-192) tìm được ở danh sách Học sinh của lớp (LOP-09).
-- Mig 1098 đã cho danh sách Ghi danh lọc hours_check và trả dấu hours_unknown ở app.enrollment_list, app.list_class_students; tab Học tập của
-- hồ sơ học sinh đọc bằng app.enrollment_list nên không cần đổi DB. Mig này CHỈ thêm lọc hours_check vào hai hàm đọc của lớp:
--   (1) app.list_class_students: p_filters nhận hours_check (true: chỉ em có ghi danh còn dấu; false: chỉ em không có dấu).
--   (2) app.class_student_group_counts: nhận cùng lọc, để số của Group By khớp với danh sách.
-- Luật: dấu lấy như cột hours_unknown của mig 1098 (app.legacy_enrollment_check.hours_unknown của ghi danh). Phạm vi «được phân công»
--   (giáo viên) không thấy dấu (Ra soát 21:34, mig 1098) nên lọc true trả rỗng với phạm vi đó. Không đổi bảng, quyền, dữ liệu.
-- Chỉ mục: không thêm. Dòng đối chiếu đọc theo enrollment_id (unique, chỉ mục sẵn có), trên tập học sinh của một lớp.
-- Cách vá: thay trên THÂN ĐANG CHẠY (pg_get_functiondef), mỗi chỗ thay phải khớp đúng một lần, không thì dừng (bài học #1733).
--   app.list_class_students: bản 995, vá 1086, 1098. app.class_student_group_counts: bản 614, vá 995.
-- SQL động có chủ đích: execute thân hàm đã thay, không có dữ liệu người dùng.
select set_config('hmt.migration', 'on', false);

create function pg_temp.patch_fn(p_fn regprocedure, p_old text, p_new text) returns void language plpgsql as $f$
declare
  v_def text := pg_get_functiondef(p_fn);
  v_n int := (length(v_def) - length(replace(v_def, p_old, ''))) / length(p_old);
begin
  if v_n <> 1 then
    raise exception 'Mig 1112: % chỗ thay khớp % lần (phải đúng 1): thân hàm đã khác, xem lại', p_fn, v_n;
  end if;
  execute replace(v_def, p_old, p_new);
end $f$;

-- Biến lọc hours_check, cùng một chỗ ở hai hàm.
select pg_temp.patch_fn('app.list_class_students(uuid,jsonb,text,integer,integer)'::regprocedure,
  $o$  v_branch uuid := nullif(p_filters ->> 'branch_id', '')::uuid;
$o$,
  $n$  v_branch uuid := nullif(p_filters ->> 'branch_id', '')::uuid;
  v_hours_check boolean := nullif(p_filters ->> 'hours_check', '')::boolean; /* 1112 (Q-192): lọc «Cần kiểm giờ» */
$n$);
select pg_temp.patch_fn('app.class_student_group_counts(uuid,jsonb,text[])'::regprocedure,
  $o$  v_branch uuid := nullif(p_filters ->> 'branch_id', '')::uuid;
$o$,
  $n$  v_branch uuid := nullif(p_filters ->> 'branch_id', '')::uuid;
  v_hours_check boolean := nullif(p_filters ->> 'hours_check', '')::boolean; /* 1112 (Q-192): lọc «Cần kiểm giờ» */
$n$);

-- Luật lọc: dấu như cột hours_unknown (mig 1098); phạm vi được phân công không thấy dấu.
select pg_temp.patch_fn('app.list_class_students(uuid,jsonb,text,integer,integer)'::regprocedure,
  $o$       and (v_branch is null or e.branch_id = v_branch)
$o$,
  $n$       and (v_branch is null or e.branch_id = v_branch)
       and (v_hours_check is null
            or (v_scope <> 'DUOC_PHAN_CONG'
                and coalesce((select k.hours_unknown from app.legacy_enrollment_check k where k.enrollment_id = e.id), false)) = v_hours_check)
$n$);
select pg_temp.patch_fn('app.class_student_group_counts(uuid,jsonb,text[])'::regprocedure,
  $o$       and (v_branch is null or e.branch_id = v_branch)
$o$,
  $n$       and (v_branch is null or e.branch_id = v_branch)
       and (v_hours_check is null
            or (v_scope <> 'DUOC_PHAN_CONG'
                and coalesce((select k.hours_unknown from app.legacy_enrollment_check k where k.enrollment_id = e.id), false)) = v_hours_check)
$n$);

drop function pg_temp.patch_fn(regprocedure, text, text);
select set_config('hmt.migration', '', false);
