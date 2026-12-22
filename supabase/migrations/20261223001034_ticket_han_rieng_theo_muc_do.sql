-- Migration 1034 (viết lại #1632 mig 955 trên main 23/12, Chat 12:09 cấp số 1034; gốc: Chat 15:47 22/12, mục 5; đề xuất của Code B mục (c)): hạn riêng của nhóm con không còn đè lên mức độ cao hơn.
-- Trước đây app.ticket_resolve_hours = coalesce(hạn riêng nhóm con, bảng loại × mức độ): nhóm con có hạn riêng (ví dụ Hoàn phí) thì
-- ticket Khẩn cũng nhận hạn riêng dài, không theo mức độ. Nay:
--   • mức độ của ticket là mức mặc định của nhóm con hoặc thấp hơn: lấy hạn riêng;
--   • mức độ cao hơn mức mặc định: lấy số nhỏ hơn giữa hạn riêng và hạn theo bảng.
-- "Cao hơn" so theo thứ tự của danh mục hệ thống TICKET_PRIORITY (Khẩn 1, Cao 2, Thường 3, Thấp 4: số nhỏ là cao hơn). Không so bằng
-- số giờ vì bảng có hai mức cùng số giờ (DN Cao và DN Thường cùng 48 giờ).
-- Ticket đang mở giữ hạn đã chụp lúc tạo (cột hạn trên app.ticket), không tính lại. Chữ ký hàm giữ nguyên nên mọi nơi gọi
-- (tạo ticket, đổi loại/nhóm/mức độ, phiếu Hoàn phí từ cổng PH, cổng GV) dùng luật mới.
-- Thân đang chạy: mig 157 (bản duy nhất; dò lại 23/12 trên main: không migration nào tạo lại hay vá bằng pg_get_functiondef), nên
-- thay cả hàm ngắn này tương đương vá trên thân đang chạy. Quyền giữ nguyên (create or replace không đổi quyền: đã thu khỏi người dùng ở 157). Chỉ mục: không thêm (đọc theo khoá chính ticket_category.code, khoá
-- (ticket_type, priority_code) của ticket_sla_rule, khoá (catalog_code, code) của catalog_item).

select set_config('hmt.migration', 'on', false);

-- app.ticket_resolve_hours(loại, mức độ, mã nhóm con): số giờ hạn xử lý xong. Nội bộ (các hàm tạo, sửa ticket gọi). AS-07, mục (c) 22/12.
create or replace function app.ticket_resolve_hours(p_type text, p_priority text, p_category_code text)
returns integer
language sql
stable
set search_path = ''
as $$
  select case
           -- Không có hạn riêng: theo bảng như cũ.
           when c.resolve_hours_override is null then r.resolve_hours
           -- Luật mới: mức độ ticket cao hơn mức mặc định của nhóm con thì lấy số nhỏ hơn (least bỏ qua giá trị trống).
           when pt.sort_order < pd.sort_order then least(c.resolve_hours_override, r.resolve_hours)
           -- Mức mặc định hoặc thấp hơn (hoặc nhóm con chưa có mức mặc định): hạn riêng.
           else c.resolve_hours_override
         end
    from (select 1) one
    left join app.ticket_category c on c.code = p_category_code
    left join app.ticket_sla_rule r on r.ticket_type = p_type and r.priority_code = p_priority
    left join app.catalog_item pt on pt.catalog_code = 'TICKET_PRIORITY' and pt.code = p_priority
    left join app.catalog_item pd on pd.catalog_code = 'TICKET_PRIORITY' and pd.code = c.default_priority;
$$;

select set_config('hmt.migration', '', false);
