-- Mig 1127 (Chat 21:45 27/12, Tester 21:32; mức THẤP: chỉ đổi cách đọc chữ tìm của ô «Tìm mọi thứ», CHUNG-11).
-- Mig 1050 viết riêng một biểu thức SĐT trong app.search_records: chỉ nhận số bắt đầu bằng 0 hoặc «+84»; gõ «84…» (không dấu +) không ra.
-- Mig 1126 đã sửa app.search_phone_digits cho ô tìm màn Học sinh, Phụ huynh; ô «Tìm mọi thứ» chưa dùng hàm này.
-- Luật:
--   L1 app.search_records đọc SĐT cùng phép với app.search_phone_digits (mig 1007, 1126): chữ số đủ 11 số, bắt đầu bằng 84 thì đổi về 0.
--      Kết quả là SĐT (bắt đầu bằng 0, đủ 9 chữ số trở lên, như mig 1050) thì tìm bằng số đó. Khác thì giữ app.fold_text như cũ
--      (ví dụ «2026 2027» vẫn giữ dấu cách).
--      Biểu thức viết trong hàm, không gọi app.search_phone_digits: search_records chạy bằng quyền người gọi, còn hàm đó giữ không mở cho
--      người dùng (bài 1007). Bài 1127 so hai cách đọc trên cùng bộ chữ mẫu để không lệch nhau.
--   L2 Nhánh Học sinh (app.search_match_student_ids) khớp thêm SĐT 1, SĐT 2 của phụ huynh gắn với em, như màn Học sinh (mig 1007).
--      Em không có SĐT trong mã cũ cũng tìm ra bằng SĐT phụ huynh (ca CS2 1161, Tester 20:07).
--   L3 Giáo viên, trợ giảng (phạm vi Được phân công) không dò theo SĐT (R-GV-13): L2 không áp cho phạm vi đó. Các nhánh phụ huynh, lead, cơ hội,
--      đơn, phiếu thu vẫn do RLS bảng lo phạm vi (không đổi).
-- Chỉ mục: không thêm. L2 dùng parent_search_idx (gin trigram) và student_parent_idx (parent_id) có sẵn, như mig 1007.
-- Vá trên thân đang chạy (pg_get_functiondef), mỗi chỗ thay khớp đúng 1 lần. SQL động có chủ đích: execute thân hàm đã thay.
select set_config('hmt.migration', 'on', false);

create function pg_temp.patch_fn(p_fn regprocedure, p_old text, p_new text) returns void language plpgsql as $f$
declare
  v_def text := pg_get_functiondef(p_fn);
  v_n int := (length(v_def) - length(replace(v_def, p_old, ''))) / length(p_old);
begin
  if v_n <> 1 then
    raise exception 'Mig 1127: % chỗ thay khớp % lần (phải đúng 1): thân hàm đã khác, xem lại', p_fn, v_n;
  end if;
  execute replace(v_def, p_old, p_new);
end $f$;

-- L1.
select pg_temp.patch_fn('app.search_records(text)'::regprocedure,
  $o$when btrim(coalesce(p_query, '')) ~ '^(\+84|0)[0-9 .()-]*$'
                      and length(regexp_replace(p_query, '[^0-9]', '', 'g')) >= 9$o$ || E'\n' -- allow-number: chữ cũ của mig 1050 (đủ 9 chữ số) để tìm và thay, không phải luật mới
  || $o$                     then regexp_replace(regexp_replace(btrim(p_query), '[^0-9+]', '', 'g'), '^\+84', '0')$o$,
  $n$when btrim(coalesce(p_query, '')) ~ '^\+?[0-9][0-9 .()-]*$' /* 1127 L1: cùng phép app.search_phone_digits (mig 1126), nhận cả «84…» */
                      and regexp_replace(p_query, '[^0-9]', '', 'g') ~ '^(0[0-9]{8,}|84[0-9]{9})$' -- allow-number: 0 và 8 số trở lên (như 1050); 84 và 9 số (mã nước, như 1126)
                     then regexp_replace(regexp_replace(p_query, '[^0-9]', '', 'g'), '^84([0-9]{9})$', '0\1')$n$);

-- L2, L3: một chỗ thay (mở và đóng ngoặc cùng lúc).
select pg_temp.patch_fn('app.search_match_student_ids(text)'::regprocedure,
  $o$and case when (select app.permission_scope('STUDENT', 'XEM')) = 'DUOC_PHAN_CONG'
              then app.fold_text(s.code || ' ' || s.full_name || ' ' || coalesce(s.school, ''))
              else s.search_text end like '%' || p_q || '%';$o$,
  $n$and (case when (select app.permission_scope('STUDENT', 'XEM')) = 'DUOC_PHAN_CONG'
              then app.fold_text(s.code || ' ' || s.full_name || ' ' || coalesce(s.school, ''))
              else s.search_text end like '%' || p_q || '%'
          /* 1127 L2, L3: SĐT phụ huynh, trừ phạm vi Được phân công */
          or (p_q ~ '^0[0-9]{8,}$' and (select app.permission_scope('STUDENT', 'XEM')) <> 'DUOC_PHAN_CONG'
              and s.parent_id in (select p.id from app.parent p where p.search_text like '%' || p_q || '%')));$n$);

drop function pg_temp.patch_fn(regprocedure, text, text);

select set_config('hmt.migration', '', false);
