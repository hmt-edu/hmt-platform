-- Migration 1009 (Chat 03:14 23/12): phần current_date còn lại trong hàm nghiệp vụ, đổi sang ngày Việt Nam (app.vn_today, mig 999).
-- Từ 00:00 tới 07:00 giờ VN, ngày VN lớn hơn current_date (UTC) một ngày:
--   app.apply_fee_transfer, app.finish_enrollment_stop, app.finish_refund_request: ngày kết thúc lớp greatest(current_date, start_date) ghi hôm qua.
--   app.class_clash_warnings, app.save_class_timetable: mốc «buổi từ hôm nay», «áp dụng từ» mặc định và không trước hôm nay lùi một ngày.
--   app.import_one_student: ngày sinh hôm nay (VN) bị chặn «tương lai».
--   app.report_overview: «as_of» ghi hôm qua.
-- Cách sửa như mig 999, 1006: thay current_date bằng app.vn_today() ngay trên THÂN HÀM ĐANG CHẠY (pg_get_functiondef), giữ mọi bản vá regexp
-- (616, 862–865…). SQL động có chủ đích, lý do như trên. Quyền giữ nguyên (create or replace không đổi grant).
select set_config('hmt.migration', 'on', false);

-- Mỗi hàm phải còn ít nhất một current_date (không thì dừng để soát lại); sau khi sửa không còn current_date nào (bài 1009).
do $$
declare
  v_fn regprocedure;
  v_def text;
begin
  foreach v_fn in array array[
    'app.apply_fee_transfer(uuid, uuid, text, text, text)'::regprocedure,
    'app.finish_enrollment_stop(uuid)'::regprocedure,
    'app.finish_refund_request(uuid)'::regprocedure,
    'app.class_clash_warnings(uuid)'::regprocedure,
    'app.save_class_timetable(uuid, jsonb, date, boolean)'::regprocedure,
    'app.import_one_student(jsonb)'::regprocedure,
    'app.report_overview(date, date, uuid)'::regprocedure] loop
    v_def := pg_get_functiondef(v_fn);
    if v_def !~* '\mcurrent_date\M' then
      raise exception 'Mig 1009: % không còn current_date, cần soát lại', v_fn;
    end if;
    execute regexp_replace(v_def, '\mcurrent_date\M', 'app.vn_today()', 'gi');
  end loop;
end $$;

select set_config('hmt.migration', '', false);
