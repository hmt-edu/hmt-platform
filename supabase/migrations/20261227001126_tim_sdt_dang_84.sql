-- Mig 1126 (Chat 21:00 27/12, mức THẤP: chỉ đổi cách đọc chữ tìm). Khảo sát Chat 20:16: ô tìm gõ SĐT dạng «+84…» hay «84…» không ra,
-- vì số trong DB luôn là 0xxxxxxxxx (ràng buộc parent_phone_check).
-- Luật:
--   L1 app.search_phone_digits nhận thêm dấu «+» ở đầu. Chữ số lấy ra đủ 11 số và bắt đầu bằng 84 thì đổi 84 thành 0 (+84 912 345 678 → 0912345678).
--   L2 Chữ số khác giữ nguyên như mig 1007: đuôi số bắt đầu bằng 84 (ví dụ «84123») vẫn là đuôi số, không bị đổi.
--   L3 Quyền, phạm vi không đổi: giáo viên, trợ giảng (DUOC_PHAN_CONG) vẫn không dò theo SĐT (R-GV-13); điều kiện đó nằm ở hàm danh sách.
-- Hàm dùng chung cho list_students, student_group_counts, list_parents, parent_group_counts: cả bốn ô tìm cùng nhận dạng +84.
-- Không chỉ mục nào dựng trên hàm này (đã dò), nên đổi thân hàm không phải dựng lại chỉ mục. Không SQL động.
create or replace function app.search_phone_digits(p_text text)
returns text
language sql
immutable
set search_path = ''
as $$
  select case
           when btrim(coalesce(p_text, '')) !~ '^\+?[0-9][0-9 .()-]*$' then null
           -- L1: số Việt Nam dạng quốc tế, đủ 11 chữ số.
           when regexp_replace(p_text, '[^0-9]', '', 'g') ~ '^84[0-9]{9}$' then '0' || substr(regexp_replace(p_text, '[^0-9]', '', 'g'), 3) -- allow-number: 84 là mã nước, 9 số sau mã nước
           -- L2: như mig 1007.
           else regexp_replace(p_text, '[^0-9]', '', 'g')
         end;
$$;
revoke all on function app.search_phone_digits(text) from public, anon, authenticated;
