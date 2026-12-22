-- Migration 999 (Chat 00:16, 02:45 23/12): Thu nợ đầu kỳ chặn sai «Ngày thu không được ở tương lai» từ 00:00 tới 07:00 giờ Việt Nam.
-- Gốc: app.create_opening_debt_receipt (mig 251) và app.save_opening_debt_receipt (mig 252) so ngày thu với current_date, là ngày UTC của máy chủ.
-- Từ 00:00 tới 07:00 giờ VN, ngày VN (ngày người dùng chọn «hôm nay») lớn hơn current_date một ngày nên bị coi là tương lai.
-- create còn lấy current_date làm ngày thu mặc định, nên phiếu tạo lúc đó ghi ngày hôm qua.
-- Sửa: (1) hàm app.vn_today(thời điểm) trả ngày theo giờ Việt Nam; (2) hai hàm trên: thay current_date bằng app.vn_today() ngay trên thân hàm đang chạy.
-- Quyền hai hàm giữ nguyên (create or replace không đổi grant). export_leads bản mới nhất (956) đã dùng ngày VN: không sửa.
select set_config('hmt.migration', 'on', false);

-- app.vn_today(thời điểm, mặc định bây giờ): ngày theo giờ Việt Nam (Asia/Ho_Chi_Minh). Ai gọi: hàm nội bộ và mọi người đăng nhập (không lộ dữ liệu).
-- Tham số thời điểm để bài kiểm thử truyền giờ cố định.
create function app.vn_today(p_at timestamptz default now())
returns date
language sql
stable
set search_path = ''
as $$
  select (p_at at time zone 'Asia/Ho_Chi_Minh')::date;
$$;
revoke all on function app.vn_today(timestamptz) from public, anon;
grant execute on function app.vn_today(timestamptz) to authenticated;

-- Thay current_date trên THÂN HÀM ĐANG CHẠY (pg_get_functiondef), không chép từ file: các mig 616 và khác vá hàm bằng regexp nên
-- file 251, 252 cũ hơn DB (Tester 03:11, Chat 03:14 23/12). SQL động có chủ đích: cách duy nhất sửa đúng bản đang chạy mà không mất bản vá.
-- Mỗi hàm phải còn ít nhất một current_date (nếu không thì dừng, báo lỗi) và sau khi sửa không còn current_date nào.
do $$
declare
  v_fn regprocedure;
  v_def text;
  v_new text;
begin
  foreach v_fn in array array['app.create_opening_debt_receipt(uuid, jsonb)'::regprocedure, 'app.save_opening_debt_receipt(uuid, jsonb)'::regprocedure] loop
    v_def := pg_get_functiondef(v_fn);
    if v_def !~* '\mcurrent_date\M' then
      raise exception 'Mig 999: % không còn current_date, cần soát lại', v_fn;
    end if;
    v_new := regexp_replace(v_def, '\mcurrent_date\M', 'app.vn_today()', 'gi');
    execute v_new;
  end loop;
end $$;

select set_config('hmt.migration', '', false);
