-- Migration 1052 (Chat 15:12 23/12, cấp số 1052; Soi UX 2 khung SOI2_KT01_danh_sach, SOI2_KT01_chon_cot). Rủi ro THẤP: chỉ đọc thêm hai cột.
-- Việc: app.list_money_in mỗi dòng trả thêm Hình thức và Tài khoản nhận của phiếu thu của khoản:
--   payment_method_code, payment_method_name (danh mục PAYMENT_METHOD),
--   receiving_account_code, receiving_account_name (danh mục RECEIVING_ACCOUNT, mig 478; tuỳ chọn, null khi chưa ghi).
-- Khoản đảo (TC-09) không có phiếu riêng: lấy phiếu của khoản gốc. Khoản thu nợ đầu kỳ có phiếu thu như thường.
-- Vá trên THÂN ĐANG CHẠY (bản 864): chỗ thay phải khớp đúng một lần, không thì dừng. SQL động có chủ đích.
-- Quyền, bộ lọc, sắp xếp, phân trang không đổi. Chỉ đọc cho dòng của trang (tối đa list_page_size_max), theo khoá chính receipt.id.
-- Chat 15:12 (Hỏi 3): giữ cột Phụ huynh, không đổi sang Học sinh.
select set_config('hmt.migration', 'on', false);

do $$
declare
  v_fn regprocedure := 'app.list_money_in(jsonb, text, integer, integer)'::regprocedure;
  v_def text := pg_get_functiondef(v_fn);
  v_old constant text := $o$'reversal_of_code', p.reversal_of_code, 'is_reversed', p.is_reversed, 'reason_code', p.reason_code,$o$;
  v_new constant text := $n$'reversal_of_code', p.reversal_of_code, 'is_reversed', p.is_reversed, 'reason_code', p.reason_code,
             /* Mig 1052: Hình thức, Tài khoản nhận của phiếu thu (khoản đảo lấy phiếu của khoản gốc). */
             'payment_method_code', pr.payment_method_code,
             'payment_method_name', (select ci.name from app.catalog_item ci
                                      where ci.catalog_code = 'PAYMENT_METHOD' and ci.code = pr.payment_method_code),
             'receiving_account_code', pr.receiving_account_code,
             'receiving_account_name', (select ci.name from app.catalog_item ci
                                         where ci.catalog_code = 'RECEIVING_ACCOUNT' and ci.code = pr.receiving_account_code),$n$;
  v_old2 constant text := $o$    join app.parent par on par.id = p.parent_id$o$;
  v_new2 constant text := $n$    join app.parent par on par.id = p.parent_id
    /* Mig 1052: phiếu thu của khoản, hoặc của khoản gốc khi là khoản đảo. */
    left join lateral (select rr.payment_method_code, rr.receiving_account_code
                         from app.receipt rr
                        where rr.id = coalesce(p.receipt_id,
                                               (select o2.receipt_id from app.money_in o2 where o2.id = p.reversal_of))) pr on true$n$;
  v_n integer;
begin
  v_n := (length(v_def) - length(replace(v_def, v_old, ''))) / length(v_old);
  if v_n <> 1 then raise exception 'Mig 1052: % chỗ thay 1 khớp % lần (phải đúng 1)', v_fn, v_n; end if;
  v_n := (length(v_def) - length(replace(v_def, v_old2, ''))) / length(v_old2);
  if v_n <> 1 then raise exception 'Mig 1052: % chỗ thay 2 khớp % lần (phải đúng 1)', v_fn, v_n; end if;
  execute replace(replace(v_def, v_old, v_new), v_old2, v_new2);
end $$;

select set_config('hmt.migration', '', false);
