-- Migration 1006 (Chat 03:01, 03:14 23/12): sửa nốt các hàm tiền và nạp dùng current_date (ngày UTC của máy chủ) thay ngày Việt Nam.
-- Từ 00:00 tới 07:00 giờ VN, ngày VN lớn hơn current_date một ngày:
--   app.receipt_normalize: phiếu thu theo đơn chọn ngày thu hôm nay bị chặn «tương lai»; bỏ trống ngày thu thì ghi hôm qua.
--   app.approve_opening_debt_receipt, app.reverse_money_in: ngày ghi sổ số dư là hôm qua.
--   app.import_one_opportunity: ngày tạo, ngày chốt L8D của dòng nạp là hôm nay (VN) bị chặn «tương lai».
-- Cách sửa: thay current_date bằng app.vn_today() (mig 999) ngay trên THÂN HÀM ĐANG CHẠY (pg_get_functiondef), không chép từ file,
-- vì nhiều mig (616, 862–865…) vá hàm bằng regexp nên file cũ hơn DB (Tester 03:11, Chat 03:14). SQL động có chủ đích, lý do như trên.
-- Quyền giữ nguyên (create or replace không đổi grant).
select set_config('hmt.migration', 'on', false);

-- Mỗi hàm phải còn ít nhất một current_date (không thì dừng để soát lại); sau khi sửa không còn current_date nào (bài 1006).
do $$
declare
  v_fn regprocedure;
  v_def text;
begin
  foreach v_fn in array array[
    'app.receipt_normalize(app.sales_order, jsonb, uuid)'::regprocedure,
    'app.approve_opening_debt_receipt(uuid)'::regprocedure,
    'app.reverse_money_in(uuid, text, text)'::regprocedure,
    'app.import_one_opportunity(jsonb)'::regprocedure] loop
    v_def := pg_get_functiondef(v_fn);
    if v_def !~* '\mcurrent_date\M' then
      raise exception 'Mig 1006: % không còn current_date, cần soát lại', v_fn;
    end if;
    execute regexp_replace(v_def, '\mcurrent_date\M', 'app.vn_today()', 'gi');
  end loop;
end $$;

select set_config('hmt.migration', '', false);
