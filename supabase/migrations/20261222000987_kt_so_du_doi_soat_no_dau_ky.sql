-- Migration 987 (Chat cấp 22:26 22/12): soi UX Kế toán, phần máy chủ của KT-L1, KT-L3, KT-L4.
-- (1) app.list_customer_balances (TC-14): thêm lọc «sign» (NO = khách còn nợ, THUA = thu thừa) và trả tổng nợ, tổng thừa trên cả bộ lọc
--     (soi ke-toan dòng 6). Chép từ bản mới nhất 20261213000864_thanh_vien_co_so_ban_hang_thu_chi.sql, chỉ thêm hai phần đó; giữ only_positive cho giao diện cũ.
-- (2) app.list_receipt_reconciliation (TC-15): trả thêm «matched_by_name» (người đánh dấu khớp) (soi ke-toan dòng 8).
--     Chép từ bản mới nhất 20261119000478_tc15_doi_soat_thu_tien.sql, chỉ thêm cột bank_matched_by và một khoá trả về.
-- (3) app.list_opening_debt_parents (TC-02 Thu nợ đầu kỳ): MỚI, gợi ý chỉ phụ huynh còn nợ đầu kỳ, kèm số nợ còn lại (soi ke-toan dòng 9).
--     Hàm riêng, không sửa app.list_parents (đang có PR khác sửa hàm đó).

-- (1) ----------------------------------------------------------------------------------------------------------------
-- app.list_customer_balances(bộ lọc, số dòng, bỏ qua): danh sách số dư khách hàng. Ai gọi: người có quyền Phiếu thu · Xem (phạm vi cơ sở như cũ).
-- Bộ lọc: q, branch_id, only_positive (cũ), sign ('NO' số dư âm = khách còn nợ; 'THUA' số dư dương = thu thừa).
-- Kết quả {total, sum_debt, sum_credit, rows[]}: sum_debt là tổng tiền khách còn nợ (số dương), sum_credit tổng thu thừa; tính trên cả bộ lọc trừ lọc sign
-- để hai ô tổng luôn cho thấy cả hai phía.
CREATE OR REPLACE FUNCTION app.list_customer_balances(p_filters jsonb DEFAULT '{}'::jsonb, p_limit integer DEFAULT NULL::integer, p_offset integer DEFAULT 0)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_scope text := app.permission_scope('RECEIPT', 'XEM');
  v_my_branch uuid := app.current_branch_id();
  v_my_branches uuid[] := (select app.my_branch_ids());
  v_limit integer := least(greatest(coalesce(p_limit, app.get_setting_int('list_page_size_default')), 1), app.get_setting_int('list_page_size_max'));
  v_offset integer := greatest(coalesce(p_offset, 0), 0);
  v_q text := nullif(btrim(coalesce(p_filters ->> 'q', '')), '');
  v_branch uuid := nullif(p_filters ->> 'branch_id', '')::uuid;
  v_positive boolean := coalesce((p_filters ->> 'only_positive')::boolean, false);
  -- Luật (soi KT-04): số dư âm là khách còn nợ, dương là thu thừa (Migrate xác nhận 22/12). Lọc nhanh theo một phía.
  v_sign text := nullif(p_filters ->> 'sign', '');
  v_total bigint;
  v_sum_debt bigint;
  v_sum_credit bigint;
  v_rows jsonb;
begin
  if v_scope is null then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền xem số dư khách hàng.');
  end if;
  with g as (
    select e.parent_id, sum(e.amount)::bigint as balance, max(e.entry_date) as last_date, count(*)::int as entries
      from app.customer_balance_entry e
      join app.parent p on p.id = e.parent_id
     where (v_scope = 'TOAN_HE_THONG' or (cardinality(v_my_branches) = 1 and p.branch_id = v_my_branches[1] or cardinality(v_my_branches) > 1 and p.branch_id = any (v_my_branches)))
       and (v_branch is null or p.branch_id = v_branch)
       and (v_q is null or p.full_name ilike '%' || v_q || '%' or p.code ilike '%' || v_q || '%' or p.phone like '%' || v_q || '%')
     group by e.parent_id
    having (not v_positive or sum(e.amount) > 0)
  ),
  s as (
    select * from g
     where v_sign is null or (v_sign = 'NO' and g.balance < 0) or (v_sign = 'THUA' and g.balance > 0)
  )
  select (select count(*) from s),
         -- Tổng hai phía trên bộ lọc (không theo sign): tổng nợ ghi số dương.
         (select coalesce(-sum(g.balance) filter (where g.balance < 0), 0) from g),
         (select coalesce(sum(g.balance) filter (where g.balance > 0), 0) from g),
         coalesce((select jsonb_agg(jsonb_build_object(
                    'parent_id', x.parent_id, 'parent_code', p.code, 'parent_name', p.full_name,
                    'branch_code', (select b.code from app.branch b where b.id = p.branch_id),
                    'balance', x.balance, 'last_date', x.last_date, 'entries', x.entries) order by x.balance desc, x.parent_id)
                   from (select s.* from s order by s.balance desc, s.parent_id limit v_limit offset v_offset) x
                   join app.parent p on p.id = x.parent_id), '[]'::jsonb)
    into v_total, v_sum_debt, v_sum_credit, v_rows;
  return jsonb_build_object('total', v_total, 'sum_debt', v_sum_debt, 'sum_credit', v_sum_credit, 'rows', v_rows);
end;
$function$;

-- (2) ----------------------------------------------------------------------------------------------------------------
-- app.list_receipt_reconciliation(bộ lọc, sắp xếp, số dòng, bỏ qua): TC-15. Chỉ đọc. Ai gọi: Kế toán, Admin.
-- Bộ lọc (jsonb): from, to (ngày thu, to tính cả ngày), branch_id (cơ sở thu), account (mã tài khoản nhận, «NONE» = chưa ghi), method (hình thức), q (mã giao dịch, mã phiếu),
-- matched ('KHOP' | 'CHUA'). Sắp xếp: date_desc (mặc định), date_asc, amount_desc. Kết quả {total, sum_all, sum_matched, sum_unmatched, count_unmatched, rows[]}; các tổng tính trên cả bộ lọc.
-- Mới (987): mỗi dòng có matched_by_name (người đánh dấu khớp; null khi chưa khớp), để không khớp hai lần (soi KT-05).
create or replace function app.list_receipt_reconciliation(
  p_filters jsonb default '{}'::jsonb, p_sort text default 'date_desc', p_limit integer default null, p_offset integer default 0)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_limit integer := least(greatest(coalesce(p_limit, app.get_setting_int('list_page_size_default')), 1), app.get_setting_int('list_page_size_max'));
  v_offset integer := greatest(coalesce(p_offset, 0), 0);
  v_from date := nullif(p_filters ->> 'from', '')::date;
  v_to date := nullif(p_filters ->> 'to', '')::date;
  v_branch uuid := nullif(p_filters ->> 'branch_id', '')::uuid;
  v_account text := nullif(p_filters ->> 'account', '');
  v_method text := nullif(p_filters ->> 'method', '');
  v_q text := nullif(app.fold_text(btrim(coalesce(p_filters ->> 'q', ''))), '');
  v_matched text := nullif(p_filters ->> 'matched', '');
  v_result jsonb;
begin
  perform app.assert_reconcile_access();
  with f as not materialized (
    select r.id, r.code, r.paid_on, r.amount, r.txn_ref, r.payment_method_code, r.receiving_account_code, r.bank_matched_at, r.bank_matched_by,
           r.collect_branch_id, r.receiver_id, r.parent_id
      from app.receipt r
     where r.status_code = 'DA_DUYET'
       and (v_from is null or r.paid_on >= v_from)
       and (v_to is null or r.paid_on <= v_to)
       and (v_branch is null or r.collect_branch_id = v_branch)
       and (v_account is null or (v_account = 'NONE' and r.receiving_account_code is null) or r.receiving_account_code = v_account)
       and (v_method is null or r.payment_method_code = v_method)
       and (v_q is null or app.fold_text(coalesce(r.txn_ref, '') || ' ' || r.code) like '%' || v_q || '%')
       and (v_matched is null or (v_matched = 'KHOP' and r.bank_matched_at is not null) or (v_matched = 'CHUA' and r.bank_matched_at is null))
  ),
  page as (
    select * from f
     order by case when p_sort = 'date_asc' then f.paid_on end asc,
              case when p_sort = 'amount_desc' then f.amount end desc,
              f.paid_on desc, f.id
     limit v_limit offset v_offset
  )
  select jsonb_build_object(
           'total', (select count(*) from f),
           'sum_all', (select coalesce(sum(amount), 0) from f),
           'sum_matched', (select coalesce(sum(amount) filter (where bank_matched_at is not null), 0) from f),
           'sum_unmatched', (select coalesce(sum(amount) filter (where bank_matched_at is null), 0) from f),
           'count_unmatched', (select count(*) filter (where bank_matched_at is null) from f),
           'rows', coalesce(jsonb_agg(jsonb_build_object(
             'id', p.id, 'code', p.code, 'paid_on', p.paid_on, 'amount', p.amount, 'txn_ref', p.txn_ref,
             'payment_method_code', p.payment_method_code, 'receiving_account_code', p.receiving_account_code,
             'matched', p.bank_matched_at is not null, 'bank_matched_at', p.bank_matched_at,
             'matched_by_name', case when p.bank_matched_by is not null then app.staff_display_name(p.bank_matched_by) end,
             'collect_branch_code', (select b.code from app.branch b where b.id = p.collect_branch_id),
             'receiver_name', app.staff_display_name(p.receiver_id),
             'parent_name', (select pa.full_name from app.parent pa where pa.id = p.parent_id))
             order by case when p_sort = 'date_asc' then p.paid_on end asc,
                      case when p_sort = 'amount_desc' then p.amount end desc,
                      p.paid_on desc, p.id), '[]'::jsonb))
    into v_result
    from page p;
  return v_result;
end;
$$;

-- (3) ----------------------------------------------------------------------------------------------------------------
-- app.list_opening_debt_parents(tìm, số dòng): gợi ý phụ huynh CÒN nợ đầu kỳ cho hộp «Thu nợ đầu kỳ» (TC-02). Ai gọi: người có quyền Phiếu thu · Tạo;
-- chỉ phụ huynh thuộc cơ sở mình thao tác được (toàn hệ thống thì mọi cơ sở). Đầu vào: chuỗi tìm (tên, mã, SĐT), số dòng (mặc định, tối đa theo tham số).
-- Kết quả {rows: [{id, code, full_name, phone, branch_code, remaining}]}, remaining = app.opening_debt_remaining (đã trừ phiếu đang chờ), chỉ dòng > 0.
-- Luật: R-V2-15 (thu nợ đầu kỳ không vượt nợ còn lại); soi KT-06: không gợi ý phụ huynh không có nợ.
create or replace function app.list_opening_debt_parents(p_search text default null, p_limit integer default null)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_scope text := app.permission_scope('RECEIPT', 'TAO');
  v_my_branches uuid[] := (select app.my_branch_ids());
  v_limit integer := least(greatest(coalesce(p_limit, app.get_setting_int('list_page_size_default')), 1), app.get_setting_int('list_page_size_max'));
  v_q text := nullif(btrim(coalesce(p_search, '')), '');
  v_rows jsonb;
begin
  -- Luật quyền: như hàm tạo phiếu thu nợ đầu kỳ (Phiếu thu · Tạo).
  if v_scope is null then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền tạo phiếu thu.');
  end if;
  with d as (
    -- Phụ huynh có dòng nợ đầu kỳ trong sổ số dư (chỉ mục khoá ngoại parent_id của sổ).
    select e.parent_id
      from app.customer_balance_entry e
     where e.entry_type in ('DAU_KY_CONG_NO', 'THU_NO_DAU_KY', 'DAO_THU_NO_DAU_KY')
     group by e.parent_id
    having sum(e.amount) < 0
  ),
  c as (
    select p.id, p.code, p.full_name, p.phone, p.branch_id, app.opening_debt_remaining(p.id) as remaining
      from d
      join app.parent p on p.id = d.parent_id
     where (v_scope = 'TOAN_HE_THONG' or p.branch_id = any (v_my_branches))
       and (v_q is null or p.full_name ilike '%' || v_q || '%' or p.code ilike '%' || v_q || '%' or p.phone like '%' || v_q || '%')
  )
  select coalesce(jsonb_agg(jsonb_build_object(
           'id', x.id, 'code', x.code, 'full_name', x.full_name, 'phone', x.phone,
           'branch_code', (select b.code from app.branch b where b.id = x.branch_id),
           'remaining', x.remaining) order by x.full_name, x.id), '[]'::jsonb)
    into v_rows
    from (select c.* from c where c.remaining > 0 order by c.full_name, c.id limit v_limit) x;
  return jsonb_build_object('rows', v_rows);
end;
$$;

revoke execute on function app.list_opening_debt_parents(text, integer) from public, anon;
grant execute on function app.list_opening_debt_parents(text, integer) to authenticated;
