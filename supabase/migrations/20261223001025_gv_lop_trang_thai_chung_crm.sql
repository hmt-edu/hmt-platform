-- Migration 1025 (Code D, 23/12/2026; Chat 09:16, Code F thấy): cổng Giáo viên tính trạng thái lớp («Chưa khai giảng», «Đang học»,
-- «Đã kết thúc») khác CRM. CRM dùng app.class_operating_status (mig 100, sửa 1020: có buổi Done, hoặc có buổi đã học ở hệ thống cũ,
-- hoặc lớp nạp đã tới ngày khai giảng); cổng Giáo viên còn công thức riêng «ngày khai giảng đã qua là Đang học» (mig 761, 766, 846).
-- Hệ quả: một lớp mới đã tới ngày khai giảng nhưng chưa dạy buổi nào ở CRM là «Chưa khai giảng», ở cổng Giáo viên là «Đang học».
-- Sửa: ba hàm cổng Giáo viên dùng chung app.class_operating_status:
--   (1) app.teacher_my_classes (Lớp của tôi: cột, lọc, nhóm theo trạng thái), giữ vá 1014 (tìm theo mã lớp);
--   (2) app.teacher_class_overview (Chi tiết lớp: trạng thái);
--   (3) app.teacher_classes_overview (ô «lớp đang học» ở tổng quan Lớp của tôi).
-- Lớp chưa Đã duyệt (hàm chung trả null; giáo viên vẫn thấy lớp có khung giờ của mình) thì «Chưa khai giảng»: lớp chưa chạy.
-- Cách sửa: thay trên THÂN HÀM ĐANG CHẠY (pg_get_functiondef), mỗi chỗ thay khớp đúng một lần, không thì dừng. SQL động vì lý do này.
-- Quyền gọi giữ nguyên (hàm chung chạy trong hàm security definer). Chỉ mục: không thêm (tập lớp của một giáo viên nhỏ).

select set_config('hmt.migration', 'on', false);

-- Các migration chạy chung một phiên: xoá hàm tạm cùng tên có thể còn sót trước khi tạo.
drop function if exists pg_temp.patch_fn(regprocedure, text, text);
create function pg_temp.patch_fn(p_fn regprocedure, p_old text, p_new text) returns void language plpgsql as $f$
declare
  v_def text := pg_get_functiondef(p_fn);
  v_n int := (length(v_def) - length(replace(v_def, p_old, ''))) / length(p_old);
begin
  if v_n <> 1 then
    raise exception 'Mig 1025: % chỗ thay khớp % lần (phải đúng 1): thân hàm đã khác, xem lại', p_fn, v_n;
  end if;
  execute replace(v_def, p_old, p_new);
end $f$;

-- (1)
select pg_temp.patch_fn('app.teacher_my_classes(boolean,integer,integer,text,text,text,text,uuid,text)'::regprocedure,
  $o$      select c.*, case when c.status_code = 'DA_DONG' then 'DA_KET_THUC'
                       when c.start_date > v_today then 'CHUA_KHAI_GIANG' else 'DANG_HOC' end as state$o$,
  $n$      -- Mig 1025: cùng trạng thái vận hành với CRM.
      select c.*, coalesce(app.class_operating_status(c.id), 'CHUA_KHAI_GIANG') as state$n$);

-- (2)
select pg_temp.patch_fn('app.teacher_class_overview(uuid)'::regprocedure,
  $o$      'state', case when c.status_code = 'DA_DONG' then 'DA_KET_THUC'
                    when c.start_date > (now() at time zone 'Asia/Ho_Chi_Minh')::date then 'CHUA_KHAI_GIANG' else 'DANG_HOC' end,$o$,
  $n$      -- Mig 1025: cùng trạng thái vận hành với CRM.
      'state', coalesce(app.class_operating_status(c.id), 'CHUA_KHAI_GIANG'),$n$);

-- (3)
select pg_temp.patch_fn('app.teacher_classes_overview()'::regprocedure,
  $o$count(*) filter (where c.start_date <= v_today)$o$,
  $n$count(*) filter (where app.class_operating_status(c.id) = 'DANG_HOC') -- Mig 1025: cùng CRM$n$);

drop function pg_temp.patch_fn(regprocedure, text, text);
select set_config('hmt.migration', '', false);
