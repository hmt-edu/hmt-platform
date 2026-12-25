-- Mig 1111 (code-d, 25/12/2026; Tester 15:39, Chat 15:41; mức VỪA: đổi hàm đọc, không bảng mới, không quyền mới).
-- Lỗi: hồ sơ học sinh, tab Học tập: cột Giáo viên, Lịch học luôn «—» kể cả lớp đang chạy, vì app.enrollment_list không trả hai thông tin này.
-- Sửa: app.enrollment_list trả thêm cho lớp ĐANG XẾP của ghi danh (cur_class_id; chưa xếp hay đã rời lớp thì null, mảng rỗng):
--   class_teacher_names: tên giáo viên các khung giờ đang dùng, cách nhau dấu phẩy (như teacher_names của app.list_classes, mig 784);
--   class_schedule: các khung giờ đang dùng [{weekday, start_time, end_time, room_name}] theo thứ, giờ (như schedule của app.list_classes).
-- Tên giáo viên đọc qua app.staff_display_name (security definer): Tuyển sinh không đọc được bảng tài khoản.
-- Cách sửa: vá trên THÂN ĐANG CHẠY (pg_get_functiondef), chỗ thay phải khớp đúng một lần, không thì dừng (bài học #1733). SQL động có chủ đích:
-- execute thân hàm đã thay, không có dữ liệu người dùng. app.enrollment_list: bản 991, vá 1029, 1057, 1087, 1098.
-- Chỉ mục: không thêm. Đọc app.class_slot theo class_id (chỉ mục class_slot_class_idx có sẵn), chỉ cho tối đa một trang ghi danh (≤ 100 dòng).
select set_config('hmt.migration', 'on', false);

drop function if exists pg_temp.patch_fn(regprocedure, text, text);
create function pg_temp.patch_fn(p_fn regprocedure, p_old text, p_new text) returns void language plpgsql as $f$
declare
  v_def text := pg_get_functiondef(p_fn);
  v_n int := (length(v_def) - length(replace(v_def, p_old, ''))) / length(p_old);
begin
  if v_n <> 1 then
    raise exception 'Mig 1111: % chỗ thay khớp % lần (phải đúng 1): thân hàm đã khác, xem lại', p_fn, v_n;
  end if;
  execute replace(v_def, p_old, p_new);
end $f$;

-- Chỗ thay: cuối giá trị class_start_date (mig 1087). Chuỗi thay không có «--» giữa dòng phía sau để không biến phần sau thành chú thích.
select pg_temp.patch_fn('app.enrollment_list(jsonb,text,integer,integer)'::regprocedure,
  $o$case when p.status_code in ('DUNG', 'HOAN_THANH') then p.start_date end), -- Mig 1087: ghi danh nạp cũ không có dòng xếp lớp$o$,
  $n$case when p.status_code in ('DUNG', 'HOAN_THANH') then p.start_date end), -- Mig 1087: ghi danh nạp cũ không có dòng xếp lớp
             /* Mig 1111: giáo viên và lịch học của lớp đang xếp (tab Học tập hồ sơ học sinh). */
             'class_teacher_names', (select string_agg(distinct app.staff_display_name(sl.teacher_id), ', ') from app.class_slot sl
                                      where sl.class_id = p.cur_class_id and sl.is_active and sl.teacher_id is not null),
             'class_schedule', coalesce((select jsonb_agg(jsonb_build_object('weekday', sl.weekday, 'start_time', sl.start_time, 'end_time', sl.end_time,
                                                                             'room_name', (select r.name from app.room r where r.id = sl.room_id))
                                                          order by sl.weekday, sl.start_time)
                                           from app.class_slot sl where sl.class_id = p.cur_class_id and sl.is_active), '[]'::jsonb),$n$);

drop function pg_temp.patch_fn(regprocedure, text, text);
select set_config('hmt.migration', '', false);
