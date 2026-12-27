-- Migration 1123 (Code E, 27/12/2026; Q-205 anh OK, Chat 14:38): sĩ số lớp KHÔNG tính em Bảo lưu, số em bảo lưu ghi riêng
-- («6, bảo lưu 1»; không có em bảo lưu thì chỉ «6»). Ví dụ đối chiếu: lớp 7H11 CS4 web đang 7, Lịch lớp 6.
-- Đổi (chỉ phần ĐỌC để hiện sĩ số):
--   (1) app.list_classes (bản 784, vá 865, 1011, 1015, 1016, 1021, 1040, 1080, 1115): 'enrolled' chỉ đếm ghi danh DA_XEP_LOP, DANG_HOC;
--       thêm 'on_hold' = số ghi danh BAO_LUU đang ở lớp. Sắp theo Sĩ số (sort_size, mig 1015) đếm cùng phép với 'enrolled'.
--   (2) app.teacher_my_classes (bản 845, vá 1025): 'student_count' (cổng Giáo viên, thẻ lớp và mục Sĩ số) bỏ em Bảo lưu;
--       thêm 'on_hold_count'. Trước đây đếm mọi dòng xếp lớp đang mở, kể cả em bảo lưu.
--   (3) app.teacher_classes_overview (bản 846, vá 1025): ô «Học sinh» ở tổng quan Lớp của tôi bỏ em Bảo lưu, cùng phép với (2).
-- Giữ nguyên (không đổi luật xếp lớp trong PR này, theo đề xuất Chat):
--   app.class_seats_left, app.assert_class_fits: chỗ còn lại VẪN giữ chỗ cho em bảo lưu (em quay lại học cần chỗ).
--   app.room_capacity_note (nhắc sĩ số vượt số chỗ phòng), app.class_close_check (em còn giờ khi đóng lớp): giữ như cũ.
--   Báo cáo lấp đầy (app.bckd_e_fill qua app.bckd_e_active) đã bỏ em đang bảo lưu từ trước; điểm danh buổi không có em bảo lưu.
--   app.get_class_record: danh sách students đã có enrollment_status; màn tự tách số bảo lưu, không đổi hàm.
-- Chỉ mục: không thêm; cùng phép đếm như cũ trên enrollment_class theo lớp (enrollment_class_class_idx).
-- Cách vá: thay trên THÂN ĐANG CHẠY (pg_get_functiondef), mỗi chỗ thay phải khớp đúng một lần, không thì dừng (bài học #1733).
-- SQL động có chủ đích: execute thân hàm đã thay, không có dữ liệu người dùng.
select set_config('hmt.migration', 'on', false);

create function pg_temp.patch_fn(p_fn regprocedure, p_old text, p_new text) returns void language plpgsql as $f$
declare
  v_def text := pg_get_functiondef(p_fn);
  v_n int := (length(v_def) - length(replace(v_def, p_old, ''))) / length(p_old);
begin
  if v_n <> 1 then
    raise exception 'Mig 1123: % chỗ thay khớp % lần (phải đúng 1): thân hàm đã khác, xem lại', p_fn, v_n;
  end if;
  execute replace(v_def, p_old, p_new);
end $f$;

-- ================= (1) Danh sách Lớp: sĩ số và số em bảo lưu =================
select pg_temp.patch_fn('app.list_classes(jsonb,text,integer,integer)'::regprocedure,
  $o$             'enrolled', (select count(*) from app.enrollment_class ec join app.enrollment e on e.id = ec.enrollment_id
                           where ec.class_id = p.id and ec.end_date is null and e.status_code in ('DA_XEP_LOP', 'DANG_HOC', 'BAO_LUU')),
$o$,
  $n$             -- Mig 1123 (Q-205): sĩ số không tính em Bảo lưu; số em bảo lưu trả riêng ở on_hold.
             'enrolled', (select count(*) from app.enrollment_class ec join app.enrollment e on e.id = ec.enrollment_id
                           where ec.class_id = p.id and ec.end_date is null and e.status_code in ('DA_XEP_LOP', 'DANG_HOC')),
             'on_hold', (select count(*) from app.enrollment_class ec join app.enrollment e on e.id = ec.enrollment_id
                          where ec.class_id = p.id and ec.end_date is null and e.status_code = 'BAO_LUU'),
$n$);

select pg_temp.patch_fn('app.list_classes(jsonb,text,integer,integer)'::regprocedure,
  $o$where ec.class_id = g.id and ec.end_date is null and e.status_code in ('DA_XEP_LOP', 'DANG_HOC', 'BAO_LUU')) end as sort_size$o$,
  $n$where ec.class_id = g.id and ec.end_date is null and e.status_code in ('DA_XEP_LOP', 'DANG_HOC')) end as sort_size$n$);

-- ================= (2) Cổng Giáo viên: Lớp của tôi =================
select pg_temp.patch_fn('app.teacher_my_classes(boolean,integer,integer,text,text,text,text,uuid,text)'::regprocedure,
  $o$                  'student_count', (select count(distinct e.student_id) from app.enrollment_class ec
                                      join app.enrollment e on e.id = ec.enrollment_id where ec.class_id = p.id and ec.end_date is null),
$o$,
  $n$                  -- Mig 1123 (Q-205): sĩ số không tính em Bảo lưu; số em bảo lưu trả riêng ở on_hold_count.
                  'student_count', (select count(distinct e.student_id) from app.enrollment_class ec
                                      join app.enrollment e on e.id = ec.enrollment_id where ec.class_id = p.id and ec.end_date is null
                                       and e.status_code <> 'BAO_LUU'),
                  'on_hold_count', (select count(distinct e.student_id) from app.enrollment_class ec
                                      join app.enrollment e on e.id = ec.enrollment_id where ec.class_id = p.id and ec.end_date is null
                                       and e.status_code = 'BAO_LUU'),
$n$);

-- ================= (3) Cổng Giáo viên: tổng quan Lớp của tôi =================
select pg_temp.patch_fn('app.teacher_classes_overview()'::regprocedure,
  $o$   where ec.class_id = any (v_classes) and ec.end_date is null;$o$,
  $n$   where ec.class_id = any (v_classes) and ec.end_date is null
     -- Mig 1123 (Q-205): không tính em Bảo lưu.
     and e.status_code <> 'BAO_LUU';$n$);

drop function pg_temp.patch_fn(regprocedure, text, text);
select set_config('hmt.migration', '', false);
