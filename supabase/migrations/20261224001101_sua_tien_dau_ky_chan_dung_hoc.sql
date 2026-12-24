-- Mig 1101 (Chat 22:12 24/12, theo ý Ra soát 21:53): «Sửa tiền đầu kỳ» (mig 1099) chặn thêm khi ghi danh đang có phiếu Dừng học mở.
-- Lý do: phiếu Dừng học chụp số dư (app.enrollment_stop.balance_amount) theo tiền đầu kỳ lúc tạo; sửa tiền giữa chừng thì số đã chụp sai.
-- Làm gì: vá luật S3 của app.opening_amount_plan (mig 1099): thêm enrollment_stop chưa xong (Nháp, Chờ quản lý, Chờ kế toán, như các
--   hàm Hoàn, Dừng học mig 232, 235, 663) và phiếu nghiệp vụ DUNG_HOC đang mở. Câu báo nêu cả Dừng học.
-- Kèm (Ra soát 22:13): câu báo tiền còn lại âm (app.opening_amount_not_negative) hiện đúng «0 giờ», số tiền có dấu chấm nghìn (Chat 23:01).
-- Vá bằng pg_temp.patch_fn trên thân hàm đang chạy (pg_get_functiondef), mỗi chỗ thay phải khớp đúng một lần.
-- Chỉ mục: không thêm. enrollment_stop tra theo enrollment_id (khoá ngoại, mig 232 có chỉ mục), ticket_task(branch_id, status_code).
select set_config('hmt.migration', 'on', false);

create function pg_temp.patch_fn(p_fn regprocedure, p_old text, p_new text) returns void language plpgsql as $f$
declare
  v_def text := pg_get_functiondef(p_fn);
  v_n int := (length(v_def) - length(replace(v_def, p_old, ''))) / length(p_old);
begin
  if v_n <> 1 then
    raise exception 'Mig 1101: % chỗ thay khớp % lần (phải đúng 1): thân hàm đã khác, xem lại', p_fn, v_n;
  end if;
  execute replace(v_def, p_old, p_new);
end $f$;

select pg_temp.patch_fn('app.opening_amount_plan(uuid,bigint)'::regprocedure,
  $o$  -- S3: phiếu Hoàn hoặc Chuyển phí đang mở.
$o$,
  $n$  -- S3: phiếu Hoàn, Dừng học (mig 1101) hoặc Chuyển phí đang mở.
$n$);
select pg_temp.patch_fn('app.opening_amount_plan(uuid,bigint)'::regprocedure,
  $o$     or exists (select from app.ticket_task k
                 where k.branch_id = e.branch_id and k.task_type in ('HOAN_PHI', 'CHUYEN_PHI')
$o$,
  $n$     or exists (select from app.enrollment_stop t where t.enrollment_id = e.id and t.status_code in ('NHAP', 'CHO_QL', 'CHO_KE_TOAN'))
     or exists (select from app.ticket_task k
                 where k.branch_id = e.branch_id and k.task_type in ('HOAN_PHI', 'DUNG_HOC', 'CHUYEN_PHI')
$n$);
select pg_temp.patch_fn('app.opening_amount_plan(uuid,bigint)'::regprocedure,
  $o$'Ghi danh đang có phiếu Hoàn hoặc Chuyển phí chưa xong: xử lý phiếu trước rồi sửa tiền đầu kỳ.'$o$,
  $n$'Ghi danh đang có phiếu Hoàn, Dừng học hoặc Chuyển phí chưa xong: xử lý phiếu trước rồi sửa tiền đầu kỳ.'$n$);
-- Ra soát 22:13 (THẤP): câu báo S10 bỏ số 0 cuối bằng rtrim nên «0» thành chuỗi rỗng; dùng trim_scale.
select pg_temp.patch_fn('app.opening_amount_not_negative(jsonb)'::regprocedure,
  $o$replace(rtrim(rtrim(p_plan ->> 'hours_used', '0'), '.'), '.', ',')$o$,
  $n$replace(trim_scale((p_plan ->> 'hours_used')::numeric)::text, '.', ',')$n$);
-- Chat 23:01: số tiền trong câu báo S10 có dấu chấm nghìn (như câu báo phiếu thu, công nợ).
select pg_temp.patch_fn('app.opening_amount_not_negative(jsonb)'::regprocedure,
  $o$-(p_plan ->> 'remaining_now')::bigint));$o$,
  $n$replace(to_char(-(p_plan ->> 'remaining_now')::bigint, 'FM999G999G999G999'), ',', '.')));$n$);
drop function pg_temp.patch_fn(regprocedure, text, text);

select set_config('hmt.migration', '', false);
