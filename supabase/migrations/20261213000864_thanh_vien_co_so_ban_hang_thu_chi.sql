-- Mig 864 (Code C, anh duyệt 13/12/2026): «Thành viên cơ sở» PR 4/5, nhóm Bán hàng, Thu chi, Cấu hình giá (đơn, báo giá, phiếu thu, tiền vào, phiếu chi, công nợ, việc chờ duyệt).
-- Cách vá giống mig 863 (thân hàm lấy từ bản đang chạy bằng pg_get_functiondef): cơ sở chính + thành viên; một cơ sở giữ phép so bằng (giữ chỉ mục);
-- «khác cơ sở mình» thành app.in_my_branches. Mặc định khi tạo mới vẫn là cơ sở chính.
-- Chốt tiền KHÔNG đổi: không tự duyệt, phiếu thu do Kế toán duyệt, đơn do quản lý trực tiếp duyệt (theo vai trò, người tạo và manager_id, không theo cơ sở).
-- Số lượng hàm được kiểm trước và sau; lệch thì migration dừng (HMT_VA_LECH_SO_LUONG).

-- Kiểm trước: các hàm sắp vá chưa dùng cơ sở thành viên (đúng 19 hàm), lệch thì dừng.
do $$
declare v_n integer;
begin
  select count(*) into v_n from pg_proc p join pg_namespace n on n.oid = p.pronamespace
   where n.nspname = 'app' and p.proname = any (array['export_orders','export_quotations','get_customer_balance_history','get_payment_voucher','list_customer_balances','list_money_in','list_orders','list_payment_vouchers','list_quotations','list_receipts','list_receivables','money_in_group_counts','order_group_counts','quotation_group_counts','receipt_group_counts','receipt_receiver_options','receivable_group_counts','voucher_group_counts','my_approval_items'])
     and p.prosrc !~ 'my_branch_ids|in_my_branches|user_in_branch|v_my_branches';
  if v_n <> 19 then -- allow-number: số hàm đã đếm khi dò, để kiểm vá đủ (không phải số nghiệp vụ)
    raise exception 'HMT_VA_LECH_SO_LUONG: % hàm chưa vá, cần 19', v_n;
  end if;
end $$;

-- app.export_orders(p_filters jsonb)
CREATE OR REPLACE FUNCTION app.export_orders(p_filters jsonb DEFAULT '{}'::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_scope text := app.permission_scope('SALES_ORDER', 'XUAT');
  v_my_branch uuid := app.current_branch_id();
  v_my_branches uuid[] := (select app.my_branch_ids());
  v_q text := app.fold_text(nullif(btrim(coalesce(p_filters ->> 'q', '')), ''));
  v_status text[] := array(select jsonb_array_elements_text(p_filters -> 'status'));
  v_branch uuid := nullif(p_filters ->> 'branch_id', '')::uuid;
  v_opp uuid := nullif(p_filters ->> 'opportunity_id', '')::uuid;
  v_quo uuid := nullif(p_filters ->> 'quotation_id', '')::uuid;
  v_parent uuid := nullif(p_filters ->> 'parent_id', '')::uuid;
  -- Mig 814: loại đơn (true = chỉ đơn đầu kỳ, false = chỉ đơn bán; trống = cả hai).
  v_opening boolean := nullif(p_filters ->> 'is_opening', '')::boolean;
  v_ticket uuid := nullif(p_filters ->> 'upsale_ticket_id', '')::uuid;
  v_mine boolean := coalesce((p_filters ->> 'mine')::boolean, false);
  v_waiting boolean := coalesce((p_filters ->> 'waiting_me')::boolean, false);
  v_from timestamptz := nullif(p_filters ->> 'created_from', '')::timestamptz;
  v_to timestamptz := nullif(p_filters ->> 'created_to', '')::timestamptz;
  v_max integer := app.get_setting_int('export_max_rows');
  v_total bigint;
  v_rows jsonb;
  v_count integer;
begin
  -- Phạm vi dòng lấy từ quyền Xuất, không phải Xem.
  if v_scope is null then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền xuất danh sách đơn hàng.');
  end if;
  select count(*) into v_total
    from app.sales_order o
   where (v_scope = 'TOAN_HE_THONG' or (cardinality(v_my_branches) = 1 and o.branch_id = v_my_branches[1] or cardinality(v_my_branches) > 1 and o.branch_id = any (v_my_branches)))
     and (v_q is null or o.search_text like '%' || v_q || '%')
     and (cardinality(v_status) = 0 or o.status_code = any (v_status))
     and (v_branch is null or o.branch_id = v_branch)
     and (v_opp is null or o.opportunity_id = v_opp)
     and (v_quo is null or o.quotation_id = v_quo)
     and (v_parent is null or o.parent_id = v_parent)
     and (v_ticket is null or o.renewal_ticket_id = v_ticket)
     and (not v_mine or o.created_by = auth.uid())
     and (not v_waiting or (o.status_code = 'DA_TRINH' and (o.assigned_approver_id = auth.uid() or o.approval_route = 'TRUONG_CS' and (select app.is_branch_manager_at(auth.uid(), 'SALES_ORDER', o.branch_id)))))
     and (v_from is null or o.created_at >= v_from)
     and (v_to is null or o.created_at < v_to);
  with f as (
    select o.*
      from app.sales_order o
     where (v_scope = 'TOAN_HE_THONG' or (cardinality(v_my_branches) = 1 and o.branch_id = v_my_branches[1] or cardinality(v_my_branches) > 1 and o.branch_id = any (v_my_branches)))
       and (v_q is null or o.search_text like '%' || v_q || '%')
       and (cardinality(v_status) = 0 or o.status_code = any (v_status))
       and (v_branch is null or o.branch_id = v_branch)
       and (v_opp is null or o.opportunity_id = v_opp)
       and (v_quo is null or o.quotation_id = v_quo)
       and (v_parent is null or o.parent_id = v_parent)
       and (v_opening is null or o.is_opening = v_opening)
       and (v_ticket is null or o.renewal_ticket_id = v_ticket)
       and (not v_mine or o.created_by = auth.uid())
       and (not v_waiting or (o.status_code = 'DA_TRINH' and (o.assigned_approver_id = auth.uid() or o.approval_route = 'TRUONG_CS' and (select app.is_branch_manager_at(auth.uid(), 'SALES_ORDER', o.branch_id)))))
       and (v_from is null or o.created_at >= v_from)
       and (v_to is null or o.created_at < v_to)
     order by o.created_at desc, o.id
     limit v_max
  )
  select coalesce(jsonb_agg(jsonb_build_object(
           'code', f.code,
           'status', (select c.name from app.catalog_item c where c.catalog_code = 'ORDER_STATUS' and c.code = f.status_code),
           'parent_name', par.full_name, 'parent_phone', par.phone, 'opportunity', op.code, 'quotation', q.code,
           'students', (select string_agg(distinct coalesce(s.full_name, v.full_name), '; ') from app.sales_order_line l
                          left join app.prospect_student_v v on v.id = l.prospect_student_id
                          left join app.student s on s.id = l.student_id where l.order_id = f.id),
           'total_amount', f.total_amount, 'submitted_at', f.submitted_at, 'approved_at', f.approved_at,
           'branch', b.code, 'created_by', app.staff_display_name(f.created_by), 'created_at', f.created_at)
           order by f.created_at desc, f.id), '[]'::jsonb),
         count(*)::integer
    into v_rows, v_count
    from f
    join app.branch b on b.id = f.branch_id
    join app.parent par on par.id = f.parent_id
    left join app.opportunity op on op.id = f.opportunity_id
    left join app.quotation q on q.id = f.quotation_id;
  perform app.log_export('SALES_ORDER', p_filters, v_count);
  return jsonb_build_object('total', v_total, 'exported', v_count, 'truncated', v_total > v_count, 'rows', v_rows);
end;
$function$;

-- app.export_quotations(p_filters jsonb)
CREATE OR REPLACE FUNCTION app.export_quotations(p_filters jsonb DEFAULT '{}'::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_scope text := app.permission_scope('QUOTATION', 'XUAT');
  v_my_branch uuid := app.current_branch_id();
  v_my_branches uuid[] := (select app.my_branch_ids());
  v_q text := app.fold_text(nullif(btrim(coalesce(p_filters ->> 'q', '')), ''));
  v_status text[] := array(select jsonb_array_elements_text(p_filters -> 'status'));
  -- Mã lưu trong DB cần xét trước: Đã chuyển đơn nằm trong các báo giá Đã gửi (Đ243).
  v_status_db text[] := array(select distinct case when x = 'DA_CHUYEN_DON' then 'DA_GUI' else x end from unnest(v_status) x);
  v_branch uuid := nullif(p_filters ->> 'branch_id', '')::uuid;
  v_opp uuid := nullif(p_filters ->> 'opportunity_id', '')::uuid;
  v_parent uuid := nullif(p_filters ->> 'parent_id', '')::uuid;
  v_ticket uuid := nullif(p_filters ->> 'upsale_ticket_id', '')::uuid;
  v_mine boolean := coalesce((p_filters ->> 'mine')::boolean, false);
  v_expired boolean := coalesce((p_filters ->> 'expired')::boolean, false);
  v_converted boolean := (p_filters ->> 'converted')::boolean;
  v_from timestamptz := nullif(p_filters ->> 'created_from', '')::timestamptz;
  v_to timestamptz := nullif(p_filters ->> 'created_to', '')::timestamptz;
  v_today date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
  v_max integer := app.get_setting_int('export_max_rows');
  v_total bigint;
  v_rows jsonb;
  v_count integer;
begin
  -- Phạm vi dòng lấy từ quyền Xuất, không phải Xem.
  if v_scope is null then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền xuất danh sách báo giá.');
  end if;
  select count(*) into v_total
    from app.quotation q
   where (v_scope = 'TOAN_HE_THONG' or (cardinality(v_my_branches) = 1 and q.branch_id = v_my_branches[1] or cardinality(v_my_branches) > 1 and q.branch_id = any (v_my_branches)))
     and (v_q is null or q.search_text like '%' || v_q || '%')
     -- Tình trạng hiển thị (Đ243): Đã gửi chỉ gồm báo giá chưa chuyển hết; Đã chuyển đơn là báo giá Đã gửi mà mọi dòng đã lên đơn. Các giá trị nối bằng HOẶC.
     and (cardinality(v_status) = 0 or (q.status_code = any (v_status_db)
          and (case when q.status_code = 'DA_GUI' and app.quotation_converted(q.id) then 'DA_CHUYEN_DON' else q.status_code end) = any (v_status)))
     and (v_branch is null or q.branch_id = v_branch)
     and (v_opp is null or q.opportunity_id = v_opp)
     and (v_parent is null or q.parent_id = v_parent)
     and (v_ticket is null or q.upsale_ticket_id = v_ticket)
     and (not v_mine or q.created_by = auth.uid())
     and (not v_expired or (q.status_code = 'DA_GUI' and q.valid_until < v_today))
     -- Đã chuyển đơn: báo giá Đã gửi mà mọi dòng đã lên đơn còn sống (app.quotation_converted); false thì loại các báo giá đó.
     and (v_converted is null or (q.status_code = 'DA_GUI' and app.quotation_converted(q.id)) = v_converted)
     and (v_from is null or q.created_at >= v_from)
     and (v_to is null or q.created_at < v_to);
  with f as (
    select q.*
      from app.quotation q
     where (v_scope = 'TOAN_HE_THONG' or (cardinality(v_my_branches) = 1 and q.branch_id = v_my_branches[1] or cardinality(v_my_branches) > 1 and q.branch_id = any (v_my_branches)))
       and (v_q is null or q.search_text like '%' || v_q || '%')
       -- Tình trạng hiển thị (Đ243): Đã gửi chỉ gồm báo giá chưa chuyển hết; Đã chuyển đơn là báo giá Đã gửi mà mọi dòng đã lên đơn. Các giá trị nối bằng HOẶC.
       and (cardinality(v_status) = 0 or (q.status_code = any (v_status_db)
            and (case when q.status_code = 'DA_GUI' and app.quotation_converted(q.id) then 'DA_CHUYEN_DON' else q.status_code end) = any (v_status)))
       and (v_branch is null or q.branch_id = v_branch)
       and (v_opp is null or q.opportunity_id = v_opp)
       and (v_parent is null or q.parent_id = v_parent)
       and (v_ticket is null or q.upsale_ticket_id = v_ticket)
       and (not v_mine or q.created_by = auth.uid())
       and (not v_expired or (q.status_code = 'DA_GUI' and q.valid_until < v_today))
       -- Đã chuyển đơn: báo giá Đã gửi mà mọi dòng đã lên đơn còn sống (app.quotation_converted); false thì loại các báo giá đó.
       and (v_converted is null or (q.status_code = 'DA_GUI' and app.quotation_converted(q.id)) = v_converted)
       and (v_from is null or q.created_at >= v_from)
       and (v_to is null or q.created_at < v_to)
     order by q.created_at desc, q.id
     limit v_max
  )
  select coalesce(jsonb_agg(jsonb_build_object(
           'code', f.code,
           'status', (select c.name from app.catalog_item c where c.catalog_code = 'QUOTATION_STATUS' and c.code = f.status_code),
           'parent_name', par.full_name, 'parent_phone', par.phone, 'opportunity', coalesce(o.code, (select u.code from app.upsale_ticket u where u.id = f.upsale_ticket_id)),
           'students', (select string_agg(distinct coalesce(v.full_name, s.full_name), '; ') from app.quotation_line l
                          left join app.prospect_student_v v on v.id = l.prospect_student_id
                          left join app.student s on s.id = l.student_id where l.quotation_id = f.id),
           'total_amount', f.total_amount, 'valid_until', f.valid_until, 'sent_at', f.sent_at,
           'branch', b.code, 'created_by', app.staff_display_name(f.created_by), 'created_at', f.created_at)
           order by f.created_at desc, f.id), '[]'::jsonb),
         count(*)::integer
    into v_rows, v_count
    from f
    join app.branch b on b.id = f.branch_id
    join app.parent par on par.id = f.parent_id
    left join app.opportunity o on o.id = f.opportunity_id;
  perform app.log_export('QUOTATION', p_filters, v_count);
  return jsonb_build_object('total', v_total, 'exported', v_count, 'truncated', v_total > v_count, 'rows', v_rows);
end;
$function$;

-- app.get_customer_balance_history(p_parent_id uuid)
CREATE OR REPLACE FUNCTION app.get_customer_balance_history(p_parent_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_scope text := app.permission_scope('RECEIPT', 'XEM');
  v_my_branch uuid := app.current_branch_id();
  v_my_branches uuid[] := (select app.my_branch_ids());
  p app.parent;
begin
  if v_scope is null then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền xem số dư khách hàng.');
  end if;
  select * into p from app.parent where id = p_parent_id;
  if p.id is null or not (v_scope = 'TOAN_HE_THONG' or (cardinality(v_my_branches) = 1 and p.branch_id = v_my_branches[1] or cardinality(v_my_branches) > 1 and p.branch_id = any (v_my_branches))) then
    perform app.raise_error('HMT_KHONG_TIM_THAY', 'Không tìm thấy phụ huynh.');
  end if;
  return jsonb_build_object(
    'parent', jsonb_build_object('id', p.id, 'code', p.code, 'name', p.full_name,
                                 'branch_code', (select b.code from app.branch b where b.id = p.branch_id)),
    'balance', coalesce((select sum(e.amount) from app.customer_balance_entry e where e.parent_id = p.id), 0)::bigint,
    'entries', coalesce((select jsonb_agg(jsonb_build_object(
        'id', e.id, 'entry_type', e.entry_type, 'amount', e.amount, 'entry_date', e.entry_date,
        'source_ref', e.source_ref, 'note', e.note,
        'enrollment_code', (select en.code from app.enrollment en where en.id = e.enrollment_id),
        'student_name', (select s.full_name from app.student s where s.id = e.student_id)) order by e.seq desc)
      from app.customer_balance_entry e where e.parent_id = p.id), '[]'::jsonb));
end;
$function$;

-- app.get_payment_voucher(p_id uuid)
CREATE OR REPLACE FUNCTION app.get_payment_voucher(p_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_scope text := app.permission_scope('RECEIPT', 'XEM');
  v_my_branch uuid := app.current_branch_id();
  v_my_branches uuid[] := (select app.my_branch_ids());
  v app.payment_voucher;
  r app.refund_request;
  e app.enrollment;
begin
  if v_scope is null then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền xem phiếu chi.');
  end if;
  select * into v from app.payment_voucher where id = p_id;
  if v.id is null or not (v_scope = 'TOAN_HE_THONG' or (cardinality(v_my_branches) = 1 and v.branch_id = v_my_branches[1] or cardinality(v_my_branches) > 1 and v.branch_id = any (v_my_branches))) then
    perform app.raise_error('HMT_KHONG_TIM_THAY', 'Không tìm thấy phiếu chi.');
  end if;
  select * into r from app.refund_request where id = v.refund_request_id;
  select * into e from app.enrollment where id = r.enrollment_id;
  return jsonb_build_object(
    'voucher', jsonb_build_object(
      'id', v.id, 'code', v.code, 'status_code', v.status_code, 'amount', v.amount, 'pay_note', v.pay_note,
      'planned_on', v.planned_on, 'payout_account_note', case when app.has_permission('ACCOUNTING', 'DUYET') then v.payout_account_note end,
      'payment_method_code', v.payment_method_code,
      'payment_method', (select c.name from app.catalog_item c where c.catalog_code = 'PAYMENT_METHOD' and c.code = v.payment_method_code),
      'created_at', v.created_at, 'paid_at', v.paid_at, 'created_by_name', app.staff_display_name(v.created_by),
      'paid_by_name', app.staff_display_name(v.paid_by),
      'branch_code', (select b.code from app.branch b where b.id = v.branch_id),
      'parent_id', v.parent_id,
      'parent_code', (select p.code from app.parent p where p.id = v.parent_id),
      'parent_name', (select p.full_name from app.parent p where p.id = v.parent_id),
      'can_pay', v.status_code = 'CHO_CHI' and app.has_permission('ACCOUNTING', 'DUYET')),
    'refund', jsonb_build_object(
      'id', r.id, 'kind_code', r.kind_code, 'reason_code', r.reason_code, 'note', r.note, 'ticket_ref', r.ticket_ref,
      'hours_refund', r.hours_refund, 'paid_amount', r.paid_amount, 'hours_used', r.hours_used,
      -- Tiền giờ đã học (giá gốc) và tiền gốc các lần hoàn trước, suy từ số đã chụp lúc tạo để bảng tính cộng khớp (R-TIEN-28, sửa T1).
      'used_amount', round(r.hours_used * r.unit_price_base)::bigint,
      'prior_refund_amount', case when r.kind_code = 'TOAN_BO'
        then greatest(r.paid_amount - round(r.hours_used * r.unit_price_base)::bigint - r.base_amount, 0) else 0 end,
      'unit_price_base', r.unit_price_base, 'unit_price_net', r.unit_price_net, 'base_amount', r.base_amount,
      'fee_percent', r.fee_percent, 'fee_amount', r.fee_amount, 'refund_amount', r.refund_amount),
    'enrollment', jsonb_build_object(
      'id', e.id, 'code', e.code, 'status_code', e.status_code,
      'student_name', (select s.full_name from app.student s where s.id = e.student_id)));
end;
$function$;

-- app.list_customer_balances(p_filters jsonb, p_limit integer, p_offset integer)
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
  v_total bigint;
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
  )
  select (select count(*) from g),
         coalesce((select jsonb_agg(jsonb_build_object(
                    'parent_id', x.parent_id, 'parent_code', p.code, 'parent_name', p.full_name,
                    'branch_code', (select b.code from app.branch b where b.id = p.branch_id),
                    'balance', x.balance, 'last_date', x.last_date, 'entries', x.entries) order by x.balance desc, x.parent_id)
                   from (select g.* from g order by g.balance desc, g.parent_id limit v_limit offset v_offset) x
                   join app.parent p on p.id = x.parent_id), '[]'::jsonb)
    into v_total, v_rows;
  return jsonb_build_object('total', v_total, 'rows', v_rows);
end;
$function$;

-- app.list_money_in(p_filters jsonb, p_sort text, p_limit integer, p_offset integer)
CREATE OR REPLACE FUNCTION app.list_money_in(p_filters jsonb DEFAULT '{}'::jsonb, p_sort text DEFAULT 'date_desc'::text, p_limit integer DEFAULT NULL::integer, p_offset integer DEFAULT 0)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_scope text := app.permission_scope('ACCOUNTING', 'XEM');
  v_my_branch uuid := app.current_branch_id();
  v_my_branches uuid[] := (select app.my_branch_ids());
  v_limit integer := least(greatest(coalesce(p_limit, app.get_setting_int('list_page_size_default')), 1), app.get_setting_int('list_page_size_max'));
  v_offset integer := greatest(coalesce(p_offset, 0), 0);
  v_q text := app.fold_text(nullif(btrim(coalesce(p_filters ->> 'q', '')), ''));
  v_branch uuid := nullif(p_filters ->> 'branch_id', '')::uuid;
  v_from timestamptz := nullif(p_filters ->> 'created_from', '')::timestamptz;
  v_to timestamptz := nullif(p_filters ->> 'created_to', '')::timestamptz;
  v_kind text := nullif(p_filters ->> 'kind', '');
  v_result jsonb;
begin
  if v_scope is null then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền xem sổ khoản tiền vào.');
  end if;
  with f as not materialized (
    select m.*, r.code as receipt_code, r.search_text, orig.code as reversal_of_code,
           exists (select from app.money_in x where x.reversal_of = m.id) as is_reversed
      from app.money_in m
      left join app.receipt r on r.id = m.receipt_id
      left join app.money_in orig on orig.id = m.reversal_of
      left join app.receipt ro on ro.id = orig.receipt_id
     where (v_scope = 'TOAN_HE_THONG' or (cardinality(v_my_branches) = 1 and m.branch_id = v_my_branches[1] or cardinality(v_my_branches) > 1 and m.branch_id = any (v_my_branches)))
       and (v_branch is null or m.branch_id = v_branch)
       and (v_from is null or m.created_at >= v_from)
       and (v_to is null or m.created_at < v_to)
       and (v_kind is null or (v_kind = 'THU' and m.amount > 0) or (v_kind = 'DAO' and m.amount < 0))
       and (v_q is null or coalesce(r.search_text, ro.search_text) like '%' || v_q || '%' or app.fold_text(m.code) like '%' || v_q || '%' or app.fold_text(orig.code) like '%' || v_q || '%')
  ),
  page as (
    select * from f
     order by case when p_sort = 'date_asc' then f.created_at end asc,
              case when p_sort = 'amount_desc' then f.amount end desc,
              case when p_sort = 'amount_asc' then f.amount end asc,
              f.created_at desc, f.id
     limit v_limit offset v_offset
  )
  select jsonb_build_object(
           'total', (select count(*) from f),
           'sum', (select coalesce(sum(amount), 0) from f),
           'rows', coalesce(jsonb_agg(jsonb_build_object(
             'id', p.id, 'code', p.code, 'receipt_id', p.receipt_id, 'receipt_code', p.receipt_code,
             'order_id', p.order_id, 'order_code', o.code, 'parent_id', p.parent_id, 'parent_name', par.full_name,
             'amount', p.amount, 'created_at', p.created_at, 'branch_code', b.code,
             'reversal_of_code', p.reversal_of_code, 'is_reversed', p.is_reversed, 'reason_code', p.reason_code,
             -- C76 (TC-09): mã khoản đảo đã hoàn tác khoản này, cho ghi chú «Đã hoàn tác bằng …».
             'reversed_by_code', (select x.code from app.money_in x where x.reversal_of = p.id order by x.created_at desc limit 1))
             order by case when p_sort = 'date_asc' then p.created_at end asc,
                      case when p_sort = 'amount_desc' then p.amount end desc,
                      case when p_sort = 'amount_asc' then p.amount end asc,
                      p.created_at desc, p.id), '[]'::jsonb))
    into v_result
    from page p
    join app.branch b on b.id = p.branch_id
    join app.parent par on par.id = p.parent_id
    left join app.sales_order o on o.id = p.order_id;
  return v_result;
end;
$function$;

-- app.list_orders(p_filters jsonb, p_sort text, p_limit integer, p_offset integer)
CREATE OR REPLACE FUNCTION app.list_orders(p_filters jsonb DEFAULT '{}'::jsonb, p_sort text DEFAULT 'created_desc'::text, p_limit integer DEFAULT NULL::integer, p_offset integer DEFAULT 0)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_scope text := app.permission_scope('SALES_ORDER', 'XEM');
  v_my_branch uuid := app.current_branch_id();
  v_my_branches uuid[] := (select app.my_branch_ids());
  v_limit integer := least(greatest(coalesce(p_limit, app.get_setting_int('list_page_size_default')), 1),
                           app.get_setting_int('list_page_size_max'));
  v_offset integer := greatest(coalesce(p_offset, 0), 0);
  v_q text := app.fold_text(nullif(btrim(coalesce(p_filters ->> 'q', '')), ''));
  v_status text[] := array(select jsonb_array_elements_text(p_filters -> 'status'));
  v_branch uuid := nullif(p_filters ->> 'branch_id', '')::uuid;
  -- C95: người lập của bản ghi; dùng để mở một nhóm Group By «Sale».
  v_creator uuid := nullif(p_filters ->> 'creator_id', '')::uuid;
  v_opp uuid := nullif(p_filters ->> 'opportunity_id', '')::uuid;
  v_quo uuid := nullif(p_filters ->> 'quotation_id', '')::uuid;
  -- C-27-21: đơn của một phiếu tái tục (nút «Đơn hàng» trên phiếu).
  v_ticket uuid := nullif(p_filters ->> 'upsale_ticket_id', '')::uuid;
  v_parent uuid := nullif(p_filters ->> 'parent_id', '')::uuid;
  -- Mig 814: loại đơn (true = chỉ đơn đầu kỳ, false = chỉ đơn bán; trống = cả hai).
  v_opening boolean := nullif(p_filters ->> 'is_opening', '')::boolean;
  v_mine boolean := coalesce((p_filters ->> 'mine')::boolean, false);
  v_waiting boolean := coalesce((p_filters ->> 'waiting_me')::boolean, false);
  v_from timestamptz := nullif(p_filters ->> 'created_from', '')::timestamptz;
  v_to timestamptz := nullif(p_filters ->> 'created_to', '')::timestamptz;
  v_result jsonb;
begin
  if v_scope is null then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền xem danh sách đơn hàng.');
  end if;
  -- not materialized: f dùng hai lần (đếm và lấy trang).
  with f as not materialized (
    select o.*
      from app.sales_order o
     where (v_scope = 'TOAN_HE_THONG' or (v_scope = 'CO_SO' and (cardinality(v_my_branches) = 1 and o.branch_id = v_my_branches[1] or cardinality(v_my_branches) > 1 and o.branch_id = any (v_my_branches))))
       and (v_q is null or o.search_text like '%' || v_q || '%')
       and (cardinality(v_status) = 0 or o.status_code = any (v_status))
       and (v_branch is null or o.branch_id = v_branch)
       and (v_creator is null or o.created_by = v_creator)
       and (v_opp is null or o.opportunity_id = v_opp)
       and (v_quo is null or o.quotation_id = v_quo)
       and (v_ticket is null or o.renewal_ticket_id = v_ticket)
       and (v_parent is null or o.parent_id = v_parent)
       and (v_opening is null or o.is_opening = v_opening)
       and (not v_mine or o.created_by = auth.uid())
       and (not v_waiting or (o.status_code = 'DA_TRINH' and (o.assigned_approver_id = auth.uid() or o.approval_route = 'TRUONG_CS' and (select app.is_branch_manager_at(auth.uid(), 'SALES_ORDER', o.branch_id)))))
       and (v_from is null or o.created_at >= v_from)
       and (v_to is null or o.created_at < v_to)
  ),
  page as (
    select * from f
     order by case when p_sort = 'created_asc' then f.created_at end asc,
              case when p_sort = 'total_desc' then f.total_amount end desc,
              f.created_at desc, f.id
     limit v_limit offset v_offset
  )
  select jsonb_build_object(
           'total', (select count(*) from f),
           'rows', coalesce(jsonb_agg(jsonb_build_object(
             'id', p.id, 'code', p.code, 'status_code', p.status_code,
             'status', (select c.name from app.catalog_item c where c.catalog_code = 'ORDER_STATUS' and c.code = p.status_code),
             'parent_id', p.parent_id, 'parent_code', par.code, 'parent_name', par.full_name, 'parent_phone', par.phone,
             'opportunity_id', p.opportunity_id, 'opportunity_code', op.code,
             'quotation_id', p.quotation_id, 'quotation_code', q.code,
             'student_name', (select coalesce(s.full_name, v.full_name) from app.sales_order_line l
                                left join app.prospect_student_v v on v.id = l.prospect_student_id
                                left join app.student s on s.id = l.student_id
                               where l.order_id = p.id order by l.line_no limit 1),
             -- Tên các em theo thứ tự dòng, không trùng; chỉ gom cho các đơn của trang đang hiện (p là trang, không quét cả bảng).
             'student_names', (select coalesce(jsonb_agg(x.nm order by x.first_line), '[]'::jsonb)
                                 from (select coalesce(s.full_name, v.full_name) as nm, min(l.line_no) as first_line
                                         from app.sales_order_line l
                                         left join app.prospect_student_v v on v.id = l.prospect_student_id
                                         left join app.student s on s.id = l.student_id
                                        where l.order_id = p.id and coalesce(s.full_name, v.full_name) is not null
                                        group by coalesce(s.full_name, v.full_name)) x),
             'line_count', (select count(*) from app.sales_order_line l where l.order_id = p.id),
             'total_amount', p.total_amount, 'needs_acknowledgement', p.needs_acknowledgement, 'is_opening', p.is_opening,
             -- Tiền đã thu của đơn (khoản tiền vào, kể cả khoản âm hoàn tác) cho cột «Đã thu», «Còn phải thu», «Thu tiền» của canvas BH06; chỉ tính cho đơn của trang đang hiện.
             'paid_amount', (select coalesce(sum(m.amount), 0)::bigint from app.money_in m where m.order_id = p.id),
             'fee_transferred_at', p.fee_transferred_at,
             'submitted_at', p.submitted_at, 'approved_at', p.approved_at, 'created_at', p.created_at, 'branch_code', b.code,
             'created_by_name', app.staff_display_name(p.created_by),
             'approver_name', app.staff_display_name(p.assigned_approver_id))
             order by case when p_sort = 'created_asc' then p.created_at end asc,
                      case when p_sort = 'total_desc' then p.total_amount end desc,
                      p.created_at desc, p.id), '[]'::jsonb))
    into v_result
    from page p
    join app.branch b on b.id = p.branch_id
    join app.parent par on par.id = p.parent_id
    left join app.opportunity op on op.id = p.opportunity_id
    left join app.quotation q on q.id = p.quotation_id;
  return v_result;
end;
$function$;

-- app.list_payment_vouchers(p_filters jsonb, p_limit integer, p_offset integer)
CREATE OR REPLACE FUNCTION app.list_payment_vouchers(p_filters jsonb DEFAULT '{}'::jsonb, p_limit integer DEFAULT NULL::integer, p_offset integer DEFAULT 0)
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
  v_status text[] := array(select jsonb_array_elements_text(p_filters -> 'status'));
  v_branch uuid := nullif(p_filters ->> 'branch_id', '')::uuid;
  -- C95: hình thức chi (mảng mã PAYMENT_METHOD); dùng để mở một nhóm Group By «Hình thức».
  v_method text[] := array(select jsonb_array_elements_text(p_filters -> 'payment_method'));
  v_from timestamptz := nullif(p_filters ->> 'created_from', '')::timestamptz;
  v_to timestamptz := nullif(p_filters ->> 'created_to', '')::timestamptz;
  v_total bigint;
  v_rows jsonb;
begin
  if v_scope is null then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền xem danh sách phiếu chi.');
  end if;
  with f as (
    select v.id, v.created_at
      from app.payment_voucher v
      join app.refund_request r on r.id = v.refund_request_id
      join app.parent p on p.id = v.parent_id
     where (v_scope = 'TOAN_HE_THONG' or (cardinality(v_my_branches) = 1 and v.branch_id = v_my_branches[1] or cardinality(v_my_branches) > 1 and v.branch_id = any (v_my_branches)))
       and (cardinality(v_status) = 0 or v.status_code = any (v_status))
       and (v_branch is null or v.branch_id = v_branch)
       and (cardinality(v_method) = 0 or v.payment_method_code = any (v_method))
       and (v_from is null or v.created_at >= v_from)
       and (v_to is null or v.created_at < v_to)
       and (v_q is null or v.code ilike '%' || v_q || '%' or r.ticket_ref ilike '%' || v_q || '%'
            or p.full_name ilike '%' || v_q || '%' or p.code ilike '%' || v_q || '%')
  )
  select (select count(*) from f),
         coalesce((select jsonb_agg(jsonb_build_object(
                    'id', v.id, 'code', v.code, 'status_code', v.status_code, 'amount', v.amount,
                    'ticket_ref', r.ticket_ref, 'refund_request_id', r.id, 'kind_code', r.kind_code,
                    'parent_id', p.id, 'parent_code', p.code, 'parent_name', p.full_name,
                    'branch_code', (select b.code from app.branch b where b.id = v.branch_id),
                    'created_at', v.created_at, 'paid_at', v.paid_at,
                    'planned_on', v.planned_on, 'payout_account_note', case when (select app.has_permission('ACCOUNTING', 'DUYET')) then v.payout_account_note end,
                    'payment_method_code', v.payment_method_code,
                    'payment_method', (select c.name from app.catalog_item c where c.catalog_code = 'PAYMENT_METHOD' and c.code = v.payment_method_code)) order by v.created_at desc, v.id)
                   from (select f.id from f order by f.created_at desc, f.id limit v_limit offset v_offset) x
                   join app.payment_voucher v on v.id = x.id
                   join app.refund_request r on r.id = v.refund_request_id
                   join app.parent p on p.id = v.parent_id), '[]'::jsonb)
    into v_total, v_rows;
  return jsonb_build_object('total', v_total, 'rows', v_rows);
end;
$function$;

-- app.list_quotations(p_filters jsonb, p_sort text, p_limit integer, p_offset integer)
CREATE OR REPLACE FUNCTION app.list_quotations(p_filters jsonb DEFAULT '{}'::jsonb, p_sort text DEFAULT 'created_desc'::text, p_limit integer DEFAULT NULL::integer, p_offset integer DEFAULT 0)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_scope text := app.permission_scope('QUOTATION', 'XEM');
  v_my_branch uuid := app.current_branch_id();
  v_my_branches uuid[] := (select app.my_branch_ids());
  v_limit integer := least(greatest(coalesce(p_limit, app.get_setting_int('list_page_size_default')), 1),
                           app.get_setting_int('list_page_size_max'));
  v_offset integer := greatest(coalesce(p_offset, 0), 0);
  v_q text := app.fold_text(nullif(btrim(coalesce(p_filters ->> 'q', '')), ''));
  v_status text[] := array(select jsonb_array_elements_text(p_filters -> 'status'));
  -- Mã lưu trong DB cần xét trước: Đã chuyển đơn nằm trong các báo giá Đã gửi (Đ243).
  v_status_db text[] := array(select distinct case when x = 'DA_CHUYEN_DON' then 'DA_GUI' else x end from unnest(v_status) x);
  v_branch uuid := nullif(p_filters ->> 'branch_id', '')::uuid;
  -- C95: người lập của bản ghi; dùng để mở một nhóm Group By «Người lập».
  v_creator uuid := nullif(p_filters ->> 'creator_id', '')::uuid;
  v_opp uuid := nullif(p_filters ->> 'opportunity_id', '')::uuid;
  v_parent uuid := nullif(p_filters ->> 'parent_id', '')::uuid;
  -- Tab «Báo giá và đơn» của phiếu tái tục.
  v_ticket uuid := nullif(p_filters ->> 'upsale_ticket_id', '')::uuid;
  v_mine boolean := coalesce((p_filters ->> 'mine')::boolean, false);
  v_expired boolean := coalesce((p_filters ->> 'expired')::boolean, false);
  v_converted boolean := (p_filters ->> 'converted')::boolean;
  v_from timestamptz := nullif(p_filters ->> 'created_from', '')::timestamptz;
  v_to timestamptz := nullif(p_filters ->> 'created_to', '')::timestamptz;
  v_today date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
  v_result jsonb;
begin
  if v_scope is null then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền xem danh sách báo giá.');
  end if;
  -- not materialized: f dùng hai lần (đếm và lấy trang).
  with f as not materialized (
    select q.*
      from app.quotation q
     where (v_scope = 'TOAN_HE_THONG' or (v_scope = 'CO_SO' and (cardinality(v_my_branches) = 1 and q.branch_id = v_my_branches[1] or cardinality(v_my_branches) > 1 and q.branch_id = any (v_my_branches))))
       and (v_q is null or q.search_text like '%' || v_q || '%')
       -- Tình trạng hiển thị (Đ243): Đã gửi chỉ gồm báo giá chưa chuyển hết; Đã chuyển đơn là báo giá Đã gửi mà mọi dòng đã lên đơn. Các giá trị nối bằng HOẶC.
       and (cardinality(v_status) = 0 or (q.status_code = any (v_status_db)
            and (case when q.status_code = 'DA_GUI' and app.quotation_converted(q.id) then 'DA_CHUYEN_DON' else q.status_code end) = any (v_status)))
       and (v_branch is null or q.branch_id = v_branch)
       and (v_creator is null or q.created_by = v_creator)
       and (v_opp is null or q.opportunity_id = v_opp)
       and (v_parent is null or q.parent_id = v_parent)
       and (v_ticket is null or q.upsale_ticket_id = v_ticket)
       and (not v_mine or q.created_by = auth.uid())
       and (not v_expired or (q.status_code = 'DA_GUI' and q.valid_until < v_today))
       -- Đã chuyển đơn: báo giá Đã gửi mà mọi dòng đã lên đơn còn sống (app.quotation_converted); false thì loại các báo giá đó.
       and (v_converted is null or (q.status_code = 'DA_GUI' and app.quotation_converted(q.id)) = v_converted)
       and (v_from is null or q.created_at >= v_from)
       and (v_to is null or q.created_at < v_to)
  ),
  page as (
    select * from f
     order by case when p_sort = 'created_asc' then f.created_at end asc,
              case when p_sort = 'total_desc' then f.total_amount end desc,
              case when p_sort = 'valid_asc' then f.valid_until end asc nulls last,
              f.created_at desc, f.id
     limit v_limit offset v_offset
  )
  select jsonb_build_object(
           'total', (select count(*) from f),
           'rows', coalesce(jsonb_agg(jsonb_build_object(
             'id', p.id, 'code', p.code, 'status_code', p.status_code,
             'display_status_code', case when p.status_code = 'DA_GUI' and app.quotation_converted(p.id) then 'DA_CHUYEN_DON' else p.status_code end,
             'parent_id', p.parent_id, 'parent_code', par.code, 'parent_name', par.full_name, 'parent_phone', par.phone,
             'opportunity_id', p.opportunity_id, 'opportunity_code', o.code,
             'upsale_ticket_id', p.upsale_ticket_id,
             'upsale_ticket_code', (select u.code from app.upsale_ticket u where u.id = p.upsale_ticket_id),
             'student_name', (select coalesce(v.full_name, s.full_name) from app.quotation_line l
                               left join app.prospect_student_v v on v.id = l.prospect_student_id
                               left join app.student s on s.id = l.student_id
                               where l.quotation_id = p.id order by l.line_no limit 1),
             'student_names', (select coalesce(jsonb_agg(x.full_name order by x.first_line), '[]'::jsonb)
                                 from (select coalesce(v.full_name, s.full_name) as full_name, min(l.line_no) as first_line
                                         from app.quotation_line l
                                         left join app.prospect_student_v v on v.id = l.prospect_student_id
                                         left join app.student s on s.id = l.student_id
                                        where l.quotation_id = p.id and coalesce(v.full_name, s.full_name) is not null
                                        group by coalesce(v.full_name, s.full_name)) x),
             'student_count', (select count(distinct coalesce(l.prospect_student_id, l.student_id)) from app.quotation_line l where l.quotation_id = p.id),
             'total_amount', p.total_amount, 'valid_until', p.valid_until,
             'overdue_days', case when p.status_code = 'DA_GUI' and p.valid_until < v_today then v_today - p.valid_until end,
             'sent_at', p.sent_at, 'created_at', p.created_at, 'branch_code', b.code,
             'created_by_name', app.staff_display_name(p.created_by))
             order by case when p_sort = 'created_asc' then p.created_at end asc,
                      case when p_sort = 'total_desc' then p.total_amount end desc,
                      case when p_sort = 'valid_asc' then p.valid_until end asc nulls last,
                      p.created_at desc, p.id), '[]'::jsonb))
    into v_result
    from page p
    join app.branch b on b.id = p.branch_id
    join app.parent par on par.id = p.parent_id
    left join app.opportunity o on o.id = p.opportunity_id;
  return v_result;
end;
$function$;

-- app.list_receipts(p_filters jsonb, p_sort text, p_limit integer, p_offset integer)
CREATE OR REPLACE FUNCTION app.list_receipts(p_filters jsonb DEFAULT '{}'::jsonb, p_sort text DEFAULT 'created_desc'::text, p_limit integer DEFAULT NULL::integer, p_offset integer DEFAULT 0)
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
  v_q text := app.fold_text(nullif(btrim(coalesce(p_filters ->> 'q', '')), ''));
  v_status text[] := array(select jsonb_array_elements_text(p_filters -> 'status'));
  v_branch uuid := nullif(p_filters ->> 'branch_id', '')::uuid;
  -- C89: chip nhiều cơ sở (canvas TC01, TC04): mảng branch_ids thu hẹp thêm, KHÔNG nới phạm vi: điều kiện phạm vi cơ sở của người gọi vẫn áp dụng bên cạnh.
  v_branches uuid[] := array(select jsonb_array_elements_text(p_filters -> 'branch_ids')::uuid);
  v_method text[] := array(select jsonb_array_elements_text(p_filters -> 'payment_method'));
  -- C82: bộ lọc «Sao kê» của TC-04: 'KHOP' = đã khớp sao kê, 'CHUA' = chưa khớp; khác hoặc trống = không lọc.
  v_bank text := nullif(p_filters ->> 'bank_matched', '');
  v_order uuid := nullif(p_filters ->> 'order_id', '')::uuid;
  v_parent uuid := nullif(p_filters ->> 'parent_id', '')::uuid;
  v_mine boolean := coalesce((p_filters ->> 'mine')::boolean, false);
  v_wait_mgr boolean := coalesce((p_filters ->> 'waiting_manager')::boolean, false);
  v_wait_acc boolean := coalesce((p_filters ->> 'waiting_accounting')::boolean, false);
  v_from timestamptz := nullif(p_filters ->> 'created_from', '')::timestamptz;
  v_to timestamptz := nullif(p_filters ->> 'created_to', '')::timestamptz;
  v_result jsonb;
begin
  if v_scope is null then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền xem danh sách phiếu thu.');
  end if;
  with f as not materialized (
    select r.*
      from app.receipt r
     where (v_scope = 'TOAN_HE_THONG' or (v_scope = 'CO_SO' and (cardinality(v_my_branches) = 1 and r.branch_id = v_my_branches[1] or cardinality(v_my_branches) > 1 and r.branch_id = any (v_my_branches))))
       and (cardinality(v_status) = 0 or r.status_code = any (v_status))
       and (v_branch is null or r.branch_id = v_branch)
       and (cardinality(v_branches) = 0 or r.branch_id = any (v_branches))
       and (cardinality(v_method) = 0 or r.payment_method_code = any (v_method))
       and (v_bank is null or (v_bank = 'KHOP' and r.bank_matched_at is not null) or (v_bank = 'CHUA' and r.bank_matched_at is null))
       and (v_order is null or r.order_id = v_order)
       and (v_parent is null or r.parent_id = v_parent)
       and (not v_mine or r.created_by = auth.uid())
       and (not v_wait_mgr or (r.status_code = 'DA_GUI' and (r.assigned_approver_id = auth.uid() or r.approval_route = 'TRUONG_CS' and (select app.is_branch_manager_at(auth.uid(), 'RECEIPT', r.branch_id)))))
       and (not v_wait_acc or r.status_code = 'CHO_KE_TOAN')
       and (v_from is null or r.created_at >= v_from)
       and (v_to is null or r.created_at < v_to)
       and (v_q is null or r.search_text like '%' || v_q || '%')
  ),
  page as (
    select * from f
     order by case when p_sort = 'created_asc' then f.created_at end asc,
              case when p_sort = 'amount_desc' then f.amount end desc,
              f.created_at desc, f.id
     limit v_limit offset v_offset
  )
  select jsonb_build_object(
           'total', (select count(*) from f),
           'rows', coalesce(jsonb_agg(jsonb_build_object(
             'id', p.id, 'code', p.code, 'status_code', p.status_code,
             'status', (select c.name from app.catalog_item c where c.catalog_code = 'RECEIPT_STATUS' and c.code = p.status_code),
             'order_id', p.order_id, 'order_code', o.code, 'is_opening_debt', p.is_opening_debt, 'parent_id', p.parent_id, 'parent_code', par.code, 'parent_name', par.full_name,
             'amount', p.amount, 'payment_method_code', p.payment_method_code,
             'payment_method', (select c.name from app.catalog_item c where c.catalog_code = 'PAYMENT_METHOD' and c.code = p.payment_method_code),
             'paid_on', p.paid_on, 'branch_code', b.code, 'collect_branch_code', cb.code,
             'created_at', p.created_at, 'created_by_name', app.staff_display_name(p.created_by),
             'approver_name', app.staff_display_name(p.assigned_approver_id), 'submitted_at', p.submitted_at,
             -- Người nhận tiền (cột của canvas TC01); bắt buộc có từ khi lập phiếu.
             'receiver_name', app.staff_display_name(p.receiver_id),
             -- C67 (Kho #14, TC-04): mã giao dịch của phiếu cho cột «Mã giao dịch» của hàng chờ kế toán.
             'txn_ref', p.txn_ref,
             -- C82 (Kho #14, TC-04): «Sao kê» = phiếu đã được Kế toán đánh dấu khớp ở TC-15 (cột bank_matched_at, migration 478).
             'bank_matched', p.bank_matched_at is not null)
             order by case when p_sort = 'created_asc' then p.created_at end asc,
                      case when p_sort = 'amount_desc' then p.amount end desc,
                      p.created_at desc, p.id), '[]'::jsonb))
    into v_result
    from page p
    join app.branch b on b.id = p.branch_id
    join app.branch cb on cb.id = p.collect_branch_id
    join app.parent par on par.id = p.parent_id
    left join app.sales_order o on o.id = p.order_id;
  return v_result;
end;
$function$;

-- app.list_receivables(p_filters jsonb, p_sort text, p_limit integer, p_offset integer)
CREATE OR REPLACE FUNCTION app.list_receivables(p_filters jsonb DEFAULT '{}'::jsonb, p_sort text DEFAULT 'due_asc'::text, p_limit integer DEFAULT NULL::integer, p_offset integer DEFAULT 0)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_scope text := app.permission_scope('SALES_ORDER', 'XEM');
  v_my_branch uuid := app.current_branch_id();
  v_my_branches uuid[] := (select app.my_branch_ids());
  v_limit integer := least(greatest(coalesce(p_limit, app.get_setting_int('list_page_size_default')), 1), app.get_setting_int('list_page_size_max'));
  v_offset integer := greatest(coalesce(p_offset, 0), 0);
  v_soon integer := app.get_setting_int('debt_due_soon_days');
  v_today date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
  v_q text := app.fold_text(nullif(btrim(coalesce(p_filters ->> 'q', '')), ''));
  v_status text[] := array(select jsonb_array_elements_text(p_filters -> 'status'));
  v_branch uuid := nullif(p_filters ->> 'branch_id', '')::uuid;
  v_sale uuid := nullif(p_filters ->> 'sale_id', '')::uuid;
  v_from date := nullif(p_filters ->> 'due_from', '')::date;
  v_to date := nullif(p_filters ->> 'due_to', '')::date;
  v_result jsonb;
begin
  if v_scope is null then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền xem công nợ.');
  end if;
  with ord as not materialized (
    select o.id, o.code, o.branch_id, o.parent_id, o.created_by,
           (select coalesce(sum(m.amount), 0) from app.money_in m where m.order_id = o.id)::bigint as paid_total,
           (select count(*) from app.sales_order_installment c where c.order_id = o.id) as seq_count
      from app.sales_order o
     where o.status_code = 'DA_DUYET' and o.fee_transferred_at is null
       and (v_scope = 'TOAN_HE_THONG' or (v_scope = 'CO_SO' and (cardinality(v_my_branches) = 1 and o.branch_id = v_my_branches[1] or cardinality(v_my_branches) > 1 and o.branch_id = any (v_my_branches))))
       and (v_branch is null or o.branch_id = v_branch)
       and (v_sale is null or o.created_by = v_sale)
  ),
  inst as (
    select o.id as order_id, o.code as order_code, o.branch_id, o.parent_id, o.created_by, o.seq_count,
           i.seq, i.due_date, i.amount as due_amount,
           greatest(least(i.amount, o.paid_total - coalesce(sum(i.amount) over (partition by i.order_id order by i.seq rows between unbounded preceding and 1 preceding), 0)), 0)::bigint as paid_amount
      from ord o join app.sales_order_installment i on i.order_id = o.id
     where i.due_date is not null
  ),
  f as not materialized (
    select x.*, par.full_name as parent_name, (x.due_amount - x.paid_amount) as owed,
           case when x.due_date < v_today then 'QUA_HAN' when x.due_date <= v_today + v_soon then 'SAP_DEN_HAN' else 'CHUA_DEN_HAN' end as status
      from inst x join app.parent par on par.id = x.parent_id
     where x.due_amount > x.paid_amount
       and (v_from is null or x.due_date >= v_from)
       and (v_to is null or x.due_date <= v_to)
       and (v_q is null or app.fold_text(x.order_code) like '%' || v_q || '%' or app.fold_text(par.full_name) like '%' || v_q || '%' or par.phone like '%' || v_q || '%')
  ),
  g as (select * from f where cardinality(v_status) = 0 or status = any (v_status)),
  page as (
    select * from g
     order by case when p_sort = 'due_desc' then g.due_date end desc,
              case when p_sort = 'owed_desc' then g.owed end desc,
              g.due_date asc, g.order_code, g.seq
     limit v_limit offset v_offset
  )
  select jsonb_build_object(
           'total', (select count(*) from g),
           'owed_sum', (select coalesce(sum(owed), 0) from g),
           'rows', coalesce(jsonb_agg(jsonb_build_object(
             'order_id', p.order_id, 'order_code', p.order_code, 'parent_id', p.parent_id, 'parent_name', p.parent_name,
             'branch_code', b.code, 'sale_name', app.staff_display_name(p.created_by), 'seq', p.seq, 'seq_count', p.seq_count,
             'due_date', p.due_date, 'due_amount', p.due_amount, 'paid_amount', p.paid_amount, 'owed', p.owed, 'status', p.status,
             'overdue_days', case when p.status = 'QUA_HAN' then v_today - p.due_date else null end)
             order by case when p_sort = 'due_desc' then p.due_date end desc,
                      case when p_sort = 'owed_desc' then p.owed end desc,
                      p.due_date asc, p.order_code, p.seq), '[]'::jsonb))
    into v_result
    from page p join app.branch b on b.id = p.branch_id;
  return v_result;
end;
$function$;

-- app.money_in_group_counts(p_filters jsonb, p_fields text[])
CREATE OR REPLACE FUNCTION app.money_in_group_counts(p_filters jsonb DEFAULT '{}'::jsonb, p_fields text[] DEFAULT ARRAY[]::text[])
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_scope text := app.permission_scope('ACCOUNTING', 'XEM');
  v_my_branch uuid := app.current_branch_id();
  v_my_branches uuid[] := (select app.my_branch_ids());
  v_q text := app.fold_text(nullif(btrim(coalesce(p_filters ->> 'q', '')), ''));
  v_branch uuid := nullif(p_filters ->> 'branch_id', '')::uuid;
  v_from timestamptz := nullif(p_filters ->> 'created_from', '')::timestamptz;
  v_to timestamptz := nullif(p_filters ->> 'created_to', '')::timestamptz;
  v_kind text := nullif(p_filters ->> 'kind', '');
  v_f1 text := p_fields[1];
  v_f2 text := p_fields[2]; -- allow-number: luật Group By tối đa hai cấp (K1_nhom), không phải số nghiệp vụ cấu hình
  v_result jsonb;
begin
  if v_scope is null then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền xem sổ khoản tiền vào.');
  end if;
  if coalesce(cardinality(p_fields), 0) not between 1 and 2 -- allow-number: luật Group By tối đa hai cấp (K1_nhom), không phải số nghiệp vụ cấu hình
     or exists (select from unnest(p_fields) x where x not in ('branch', 'day'))
     or (v_f2 is not null and v_f1 = v_f2) then
    perform app.raise_error('HMT_NHOM_SAI', 'Chọn một hoặc hai trường nhóm khác nhau (cơ sở, ngày).');
  end if;
  with f as not materialized (
    select m.*, r.code as receipt_code, r.search_text, orig.code as reversal_of_code,
           exists (select from app.money_in x where x.reversal_of = m.id) as is_reversed
      from app.money_in m
      left join app.receipt r on r.id = m.receipt_id
      left join app.money_in orig on orig.id = m.reversal_of
      left join app.receipt ro on ro.id = orig.receipt_id
     where (v_scope = 'TOAN_HE_THONG' or (cardinality(v_my_branches) = 1 and m.branch_id = v_my_branches[1] or cardinality(v_my_branches) > 1 and m.branch_id = any (v_my_branches)))
       and (v_branch is null or m.branch_id = v_branch)
       and (v_from is null or m.created_at >= v_from)
       and (v_to is null or m.created_at < v_to)
       and (v_kind is null or (v_kind = 'THU' and m.amount > 0) or (v_kind = 'DAO' and m.amount < 0))
       and (v_q is null or coalesce(r.search_text, ro.search_text) like '%' || v_q || '%' or app.fold_text(m.code) like '%' || v_q || '%' or app.fold_text(orig.code) like '%' || v_q || '%')
  ),
  keyed as (
    select case v_f1 when 'branch' then f.branch_id::text when 'day' then (f.created_at at time zone 'Asia/Ho_Chi_Minh')::date::text end as k1,
           case v_f2 when 'branch' then f.branch_id::text when 'day' then (f.created_at at time zone 'Asia/Ho_Chi_Minh')::date::text end as k2
      from f
  ),
  grouped as (select k1, k2, count(*) as n from keyed group by k1, k2)
  select jsonb_build_object(
           'total', (select coalesce(sum(n), 0) from grouped),
           'groups', coalesce(jsonb_agg(jsonb_build_object(
             'k1', coalesce(g.k1, ''), 'l1', app.treasury_group_label(v_f1, g.k1),
             'k2', case when v_f2 is null then null else coalesce(g.k2, '') end,
             'l2', case when v_f2 is null then null else app.treasury_group_label(v_f2, g.k2) end,
             'count', g.n) order by g.k1 desc nulls first, g.k2 nulls first), '[]'::jsonb))
    into v_result
    from grouped g;
  return v_result;
end;
$function$;

-- app.order_group_counts(p_filters jsonb, p_fields text[])
CREATE OR REPLACE FUNCTION app.order_group_counts(p_filters jsonb DEFAULT '{}'::jsonb, p_fields text[] DEFAULT ARRAY[]::text[])
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_scope text := app.permission_scope('SALES_ORDER', 'XEM');
  v_my_branch uuid := app.current_branch_id();
  v_my_branches uuid[] := (select app.my_branch_ids());
  v_q text := app.fold_text(nullif(btrim(coalesce(p_filters ->> 'q', '')), ''));
  v_status text[] := array(select jsonb_array_elements_text(p_filters -> 'status'));
  v_branch uuid := nullif(p_filters ->> 'branch_id', '')::uuid;
  -- C95: người lập của bản ghi; dùng để mở một nhóm Group By «Sale».
  v_creator uuid := nullif(p_filters ->> 'creator_id', '')::uuid;
  v_opp uuid := nullif(p_filters ->> 'opportunity_id', '')::uuid;
  v_quo uuid := nullif(p_filters ->> 'quotation_id', '')::uuid;
  -- C-27-21: đơn của một phiếu tái tục (nút «Đơn hàng» trên phiếu).
  v_ticket uuid := nullif(p_filters ->> 'upsale_ticket_id', '')::uuid;
  v_parent uuid := nullif(p_filters ->> 'parent_id', '')::uuid;
  -- Mig 814: loại đơn (true = chỉ đơn đầu kỳ, false = chỉ đơn bán; trống = cả hai).
  v_opening boolean := nullif(p_filters ->> 'is_opening', '')::boolean;
  v_mine boolean := coalesce((p_filters ->> 'mine')::boolean, false);
  v_waiting boolean := coalesce((p_filters ->> 'waiting_me')::boolean, false);
  v_from timestamptz := nullif(p_filters ->> 'created_from', '')::timestamptz;
  v_to timestamptz := nullif(p_filters ->> 'created_to', '')::timestamptz;
  v_f1 text := p_fields[1];
  v_f2 text := p_fields[2]; -- allow-number: luật Group By tối đa hai cấp (K1_nhom), không phải số nghiệp vụ cấu hình
  v_result jsonb;
begin
  -- Luật: quyền xem đơn hàng.
  if v_scope is null then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền xem danh sách đơn hàng.');
  end if;
  -- Luật Đ35: chỉ nhóm theo trường cho phép, tối đa hai cấp, hai cấp khác nhau.
  if coalesce(cardinality(p_fields), 0) not between 1 and 2 -- allow-number: luật Group By tối đa hai cấp (K1_nhom), không phải số nghiệp vụ cấu hình
     or exists (select from unnest(p_fields) x where x not in ('status', 'branch', 'sale'))
     or (v_f2 is not null and v_f1 = v_f2) then
    perform app.raise_error('HMT_NHOM_SAI', 'Chọn một hoặc hai trường nhóm khác nhau (tình trạng, cơ sở, sale).');
  end if;
  with f as not materialized (
    select o.*
      from app.sales_order o
     where (v_scope = 'TOAN_HE_THONG' or (v_scope = 'CO_SO' and (cardinality(v_my_branches) = 1 and o.branch_id = v_my_branches[1] or cardinality(v_my_branches) > 1 and o.branch_id = any (v_my_branches))))
       and (v_q is null or o.search_text like '%' || v_q || '%')
       and (cardinality(v_status) = 0 or o.status_code = any (v_status))
       and (v_branch is null or o.branch_id = v_branch)
       and (v_creator is null or o.created_by = v_creator)
       and (v_opp is null or o.opportunity_id = v_opp)
       and (v_quo is null or o.quotation_id = v_quo)
       and (v_ticket is null or o.renewal_ticket_id = v_ticket)
       and (v_parent is null or o.parent_id = v_parent)
       and (v_opening is null or o.is_opening = v_opening)
       and (not v_mine or o.created_by = auth.uid())
       and (not v_waiting or (o.status_code = 'DA_TRINH' and (o.assigned_approver_id = auth.uid() or o.approval_route = 'TRUONG_CS' and (select app.is_branch_manager_at(auth.uid(), 'SALES_ORDER', o.branch_id)))))
       and (v_from is null or o.created_at >= v_from)
       and (v_to is null or o.created_at < v_to)
  ),
  keyed as (
    select case v_f1 when 'status' then f.status_code when 'branch' then f.branch_id::text when 'sale' then f.created_by::text end as k1,
           case v_f2 when 'status' then f.status_code when 'branch' then f.branch_id::text when 'sale' then f.created_by::text end as k2
      from f
  ),
  grouped as (select k1, k2, count(*) as n from keyed group by k1, k2)
  select jsonb_build_object(
           'total', (select coalesce(sum(n), 0) from grouped),
           'groups', coalesce(jsonb_agg(jsonb_build_object(
             'k1', coalesce(g.k1, ''), 'l1', app.order_group_label(v_f1, g.k1),
             'k2', case when v_f2 is null then null else coalesce(g.k2, '') end,
             'l2', case when v_f2 is null then null else app.order_group_label(v_f2, g.k2) end,
             'count', g.n) order by g.k1 nulls first, g.k2 nulls first), '[]'::jsonb))
    into v_result
    from grouped g;
  return v_result;
end;
$function$;

-- app.quotation_group_counts(p_filters jsonb, p_fields text[])
CREATE OR REPLACE FUNCTION app.quotation_group_counts(p_filters jsonb DEFAULT '{}'::jsonb, p_fields text[] DEFAULT ARRAY[]::text[])
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_scope text := app.permission_scope('QUOTATION', 'XEM');
  v_my_branch uuid := app.current_branch_id();
  v_my_branches uuid[] := (select app.my_branch_ids());
  v_q text := app.fold_text(nullif(btrim(coalesce(p_filters ->> 'q', '')), ''));
  v_status text[] := array(select jsonb_array_elements_text(p_filters -> 'status'));
  -- Mã lưu trong DB cần xét trước: Đã chuyển đơn nằm trong các báo giá Đã gửi (Đ243).
  v_status_db text[] := array(select distinct case when x = 'DA_CHUYEN_DON' then 'DA_GUI' else x end from unnest(v_status) x);
  v_branch uuid := nullif(p_filters ->> 'branch_id', '')::uuid;
  -- C95: người lập của bản ghi; dùng để mở một nhóm Group By «Người lập».
  v_creator uuid := nullif(p_filters ->> 'creator_id', '')::uuid;
  v_opp uuid := nullif(p_filters ->> 'opportunity_id', '')::uuid;
  v_parent uuid := nullif(p_filters ->> 'parent_id', '')::uuid;
  v_ticket uuid := nullif(p_filters ->> 'upsale_ticket_id', '')::uuid;
  v_mine boolean := coalesce((p_filters ->> 'mine')::boolean, false);
  v_expired boolean := coalesce((p_filters ->> 'expired')::boolean, false);
  v_converted boolean := (p_filters ->> 'converted')::boolean;
  v_from timestamptz := nullif(p_filters ->> 'created_from', '')::timestamptz;
  v_to timestamptz := nullif(p_filters ->> 'created_to', '')::timestamptz;
  v_today date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
  v_f1 text := p_fields[1];
  v_f2 text := p_fields[2]; -- allow-number: luật Group By tối đa hai cấp (K1_nhom), không phải số nghiệp vụ cấu hình
  v_result jsonb;
begin
  if v_scope is null then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền xem danh sách báo giá.');
  end if;
  -- Luật Đ35: chỉ nhóm theo trường cho phép, tối đa hai cấp, hai cấp khác nhau.
  if coalesce(cardinality(p_fields), 0) not between 1 and 2 -- allow-number: luật Group By tối đa hai cấp (K1_nhom), không phải số nghiệp vụ cấu hình
     or exists (select from unnest(p_fields) x where x not in ('status', 'branch', 'creator'))
     or (v_f2 is not null and v_f1 = v_f2) then
    perform app.raise_error('HMT_NHOM_SAI', 'Chọn một hoặc hai trường nhóm khác nhau (tình trạng, cơ sở, người lập).');
  end if;
  with f as not materialized (
    select q.*
      from app.quotation q
     where (v_scope = 'TOAN_HE_THONG' or (v_scope = 'CO_SO' and (cardinality(v_my_branches) = 1 and q.branch_id = v_my_branches[1] or cardinality(v_my_branches) > 1 and q.branch_id = any (v_my_branches))))
       and (v_q is null or q.search_text like '%' || v_q || '%')
       -- Tình trạng hiển thị (Đ243): Đã gửi chỉ gồm báo giá chưa chuyển hết; Đã chuyển đơn là báo giá Đã gửi mà mọi dòng đã lên đơn. Các giá trị nối bằng HOẶC.
       and (cardinality(v_status) = 0 or (q.status_code = any (v_status_db)
            and (case when q.status_code = 'DA_GUI' and app.quotation_converted(q.id) then 'DA_CHUYEN_DON' else q.status_code end) = any (v_status)))
       and (v_branch is null or q.branch_id = v_branch)
       and (v_creator is null or q.created_by = v_creator)
       and (v_opp is null or q.opportunity_id = v_opp)
       and (v_parent is null or q.parent_id = v_parent)
       and (v_ticket is null or q.upsale_ticket_id = v_ticket)
       and (not v_mine or q.created_by = auth.uid())
       and (not v_expired or (q.status_code = 'DA_GUI' and q.valid_until < v_today))
       -- Đã chuyển đơn: báo giá Đã gửi mà mọi dòng đã lên đơn còn sống (app.quotation_converted); false thì loại các báo giá đó.
       and (v_converted is null or (q.status_code = 'DA_GUI' and app.quotation_converted(q.id)) = v_converted)
       and (v_from is null or q.created_at >= v_from)
       and (v_to is null or q.created_at < v_to)
  ),
  keyed as (
    select case v_f1 when 'status' then (case when f.status_code = 'DA_GUI' and app.quotation_converted(f.id) then 'DA_CHUYEN_DON' else f.status_code end)
                     when 'branch' then f.branch_id::text when 'creator' then f.created_by::text end as k1,
           case v_f2 when 'status' then (case when f.status_code = 'DA_GUI' and app.quotation_converted(f.id) then 'DA_CHUYEN_DON' else f.status_code end)
                     when 'branch' then f.branch_id::text when 'creator' then f.created_by::text end as k2
      from f
  ),
  grouped as (select k1, k2, count(*) as n from keyed group by k1, k2)
  select jsonb_build_object(
           'total', (select coalesce(sum(n), 0) from grouped),
           'groups', coalesce(jsonb_agg(jsonb_build_object(
             'k1', coalesce(g.k1, ''), 'l1', app.quotation_group_label(v_f1, g.k1),
             'k2', case when v_f2 is null then null else coalesce(g.k2, '') end,
             'l2', case when v_f2 is null then null else app.quotation_group_label(v_f2, g.k2) end,
             'count', g.n) order by g.k1 nulls first, g.k2 nulls first), '[]'::jsonb))
    into v_result
    from grouped g;
  return v_result;
end;
$function$;

-- app.receipt_group_counts(p_filters jsonb, p_fields text[])
CREATE OR REPLACE FUNCTION app.receipt_group_counts(p_filters jsonb DEFAULT '{}'::jsonb, p_fields text[] DEFAULT ARRAY[]::text[])
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_scope text := app.permission_scope('RECEIPT', 'XEM');
  v_my_branch uuid := app.current_branch_id();
  v_my_branches uuid[] := (select app.my_branch_ids());
  v_q text := app.fold_text(nullif(btrim(coalesce(p_filters ->> 'q', '')), ''));
  v_status text[] := array(select jsonb_array_elements_text(p_filters -> 'status'));
  v_branch uuid := nullif(p_filters ->> 'branch_id', '')::uuid;
  -- C89: chip nhiều cơ sở (canvas TC01, TC04): mảng branch_ids thu hẹp thêm, KHÔNG nới phạm vi: điều kiện phạm vi cơ sở của người gọi vẫn áp dụng bên cạnh.
  v_branches uuid[] := array(select jsonb_array_elements_text(p_filters -> 'branch_ids')::uuid);
  v_method text[] := array(select jsonb_array_elements_text(p_filters -> 'payment_method'));
  -- C88: bộ lọc «Sao kê» như list_receipts ('KHOP' | 'CHUA'), để số đếm khớp danh sách.
  v_bank text := nullif(p_filters ->> 'bank_matched', '');
  v_order uuid := nullif(p_filters ->> 'order_id', '')::uuid;
  v_parent uuid := nullif(p_filters ->> 'parent_id', '')::uuid;
  v_mine boolean := coalesce((p_filters ->> 'mine')::boolean, false);
  v_wait_mgr boolean := coalesce((p_filters ->> 'waiting_manager')::boolean, false);
  v_wait_acc boolean := coalesce((p_filters ->> 'waiting_accounting')::boolean, false);
  v_from timestamptz := nullif(p_filters ->> 'created_from', '')::timestamptz;
  v_to timestamptz := nullif(p_filters ->> 'created_to', '')::timestamptz;
  v_f1 text := p_fields[1];
  v_f2 text := p_fields[2]; -- allow-number: luật Group By tối đa hai cấp (K1_nhom), không phải số nghiệp vụ cấu hình
  v_result jsonb;
begin
  if v_scope is null then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền xem danh sách phiếu thu.');
  end if;
  -- Luật Đ35: chỉ nhóm theo trường cho phép, tối đa hai cấp, hai cấp khác nhau.
  if coalesce(cardinality(p_fields), 0) not between 1 and 2 -- allow-number: luật Group By tối đa hai cấp (K1_nhom), không phải số nghiệp vụ cấu hình
     or exists (select from unnest(p_fields) x where x not in ('status', 'method', 'branch', 'bank'))
     or (v_f2 is not null and v_f1 = v_f2) then
    perform app.raise_error('HMT_NHOM_SAI', 'Chọn một hoặc hai trường nhóm khác nhau (tình trạng, hình thức, cơ sở, sao kê).');
  end if;
  with f as not materialized (
    select r.*
      from app.receipt r
     where (v_scope = 'TOAN_HE_THONG' or (v_scope = 'CO_SO' and (cardinality(v_my_branches) = 1 and r.branch_id = v_my_branches[1] or cardinality(v_my_branches) > 1 and r.branch_id = any (v_my_branches))))
       and (cardinality(v_status) = 0 or r.status_code = any (v_status))
       and (v_branch is null or r.branch_id = v_branch)
       and (cardinality(v_branches) = 0 or r.branch_id = any (v_branches))
       and (cardinality(v_method) = 0 or r.payment_method_code = any (v_method))
       and (v_bank is null or (v_bank = 'KHOP' and r.bank_matched_at is not null) or (v_bank = 'CHUA' and r.bank_matched_at is null))
       and (v_order is null or r.order_id = v_order)
       and (v_parent is null or r.parent_id = v_parent)
       and (not v_mine or r.created_by = auth.uid())
       and (not v_wait_mgr or (r.status_code = 'DA_GUI' and (r.assigned_approver_id = auth.uid() or r.approval_route = 'TRUONG_CS' and (select app.is_branch_manager_at(auth.uid(), 'RECEIPT', r.branch_id)))))
       and (not v_wait_acc or r.status_code = 'CHO_KE_TOAN')
       and (v_from is null or r.created_at >= v_from)
       and (v_to is null or r.created_at < v_to)
       and (v_q is null or r.search_text like '%' || v_q || '%')
  ),
  keyed as (
    select case v_f1 when 'status' then f.status_code when 'method' then f.payment_method_code when 'branch' then f.branch_id::text
                   when 'bank' then case when f.bank_matched_at is not null then 'KHOP' else 'CHUA' end end as k1,
           case v_f2 when 'status' then f.status_code when 'method' then f.payment_method_code when 'branch' then f.branch_id::text
                   when 'bank' then case when f.bank_matched_at is not null then 'KHOP' else 'CHUA' end end as k2
      from f
  ),
  grouped as (select k1, k2, count(*) as n from keyed group by k1, k2)
  select jsonb_build_object(
           'total', (select coalesce(sum(n), 0) from grouped),
           'groups', coalesce(jsonb_agg(jsonb_build_object(
             'k1', coalesce(g.k1, ''), 'l1', app.receipt_group_label(v_f1, g.k1),
             'k2', case when v_f2 is null then null else coalesce(g.k2, '') end,
             'l2', case when v_f2 is null then null else app.receipt_group_label(v_f2, g.k2) end,
             'count', g.n) order by g.k1 nulls first, g.k2 nulls first), '[]'::jsonb))
    into v_result
    from grouped g;
  return v_result;
end;
$function$;

-- app.receipt_receiver_options(p_search text, p_limit integer)
CREATE OR REPLACE FUNCTION app.receipt_receiver_options(p_search text DEFAULT NULL::text, p_limit integer DEFAULT NULL::integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_q text := nullif(app.fold_text(btrim(coalesce(p_search, ''))), '');
begin
  if not (app.has_permission('RECEIPT', 'TAO') or app.has_permission('RECEIPT', 'SUA')) then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền chọn người nhận tiền.');
  end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object('id', t.id, 'name', t.display_name, 'branch_code', t.branch_code, 'same_branch', t.same_branch)
                     order by t.same_branch desc, t.display_name)
      from (select u.id, u.display_name, b.code as branch_code, (app.in_my_branches(u.branch_id)) as same_branch
              from app.user_account u join app.branch b on b.id = u.branch_id
             where u.student_code is null and u.parent_code is null and not u.is_locked
               and (v_q is null or app.fold_text(u.display_name) like '%' || v_q || '%')
             order by (app.in_my_branches(u.branch_id)) desc, u.display_name
             limit least(greatest(coalesce(p_limit, app.get_setting_int('list_page_size_default')), 1), app.get_setting_int('list_page_size_max'))) t), '[]'::jsonb);
end;
$function$;

-- app.receivable_group_counts(p_filters jsonb, p_fields text[])
CREATE OR REPLACE FUNCTION app.receivable_group_counts(p_filters jsonb DEFAULT '{}'::jsonb, p_fields text[] DEFAULT ARRAY[]::text[])
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_scope text := app.permission_scope('SALES_ORDER', 'XEM');
  v_my_branch uuid := app.current_branch_id();
  v_my_branches uuid[] := (select app.my_branch_ids());
  v_soon integer := app.get_setting_int('debt_due_soon_days');
  v_today date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
  v_q text := app.fold_text(nullif(btrim(coalesce(p_filters ->> 'q', '')), ''));
  v_status text[] := array(select jsonb_array_elements_text(p_filters -> 'status'));
  v_branch uuid := nullif(p_filters ->> 'branch_id', '')::uuid;
  v_sale uuid := nullif(p_filters ->> 'sale_id', '')::uuid;
  v_from date := nullif(p_filters ->> 'due_from', '')::date;
  v_to date := nullif(p_filters ->> 'due_to', '')::date;
  v_f1 text := p_fields[1];
  v_f2 text := p_fields[2]; -- allow-number: luật Group By tối đa hai cấp (K1_nhom), không phải số nghiệp vụ cấu hình
  v_result jsonb;
begin
  if v_scope is null then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền xem công nợ.');
  end if;
  if coalesce(cardinality(p_fields), 0) not between 1 and 2 -- allow-number: luật Group By tối đa hai cấp (K1_nhom), không phải số nghiệp vụ cấu hình
     or exists (select from unnest(p_fields) x where x not in ('branch', 'sale', 'status'))
     or (v_f2 is not null and v_f1 = v_f2) then
    perform app.raise_error('HMT_NHOM_SAI', 'Chọn một hoặc hai trường nhóm khác nhau (cơ sở, người lập đơn, tình trạng nợ).');
  end if;
  with ord as not materialized (
    select o.id, o.code, o.branch_id, o.parent_id, o.created_by,
           (select coalesce(sum(m.amount), 0) from app.money_in m where m.order_id = o.id)::bigint as paid_total,
           (select count(*) from app.sales_order_installment c where c.order_id = o.id) as seq_count
      from app.sales_order o
     where o.status_code = 'DA_DUYET' and o.fee_transferred_at is null
       and (v_scope = 'TOAN_HE_THONG' or (v_scope = 'CO_SO' and (cardinality(v_my_branches) = 1 and o.branch_id = v_my_branches[1] or cardinality(v_my_branches) > 1 and o.branch_id = any (v_my_branches))))
       and (v_branch is null or o.branch_id = v_branch)
       and (v_sale is null or o.created_by = v_sale)
  ),
  inst as (
    select o.id as order_id, o.code as order_code, o.branch_id, o.parent_id, o.created_by, o.seq_count,
           i.seq, i.due_date, i.amount as due_amount,
           greatest(least(i.amount, o.paid_total - coalesce(sum(i.amount) over (partition by i.order_id order by i.seq rows between unbounded preceding and 1 preceding), 0)), 0)::bigint as paid_amount
      from ord o join app.sales_order_installment i on i.order_id = o.id
     where i.due_date is not null
  ),
  f as not materialized (
    select x.*, par.full_name as parent_name, (x.due_amount - x.paid_amount) as owed,
           case when x.due_date < v_today then 'QUA_HAN' when x.due_date <= v_today + v_soon then 'SAP_DEN_HAN' else 'CHUA_DEN_HAN' end as status
      from inst x join app.parent par on par.id = x.parent_id
     where x.due_amount > x.paid_amount
       and (v_from is null or x.due_date >= v_from)
       and (v_to is null or x.due_date <= v_to)
       and (v_q is null or app.fold_text(x.order_code) like '%' || v_q || '%' or app.fold_text(par.full_name) like '%' || v_q || '%' or par.phone like '%' || v_q || '%')
  ),
  g as (select * from f where cardinality(v_status) = 0 or status = any (v_status)),
  keyed as (
    select case v_f1 when 'branch' then g.branch_id::text when 'sale' then g.created_by::text when 'status' then g.status end as k1,
           case v_f2 when 'branch' then g.branch_id::text when 'sale' then g.created_by::text when 'status' then g.status end as k2
      from g
  ),
  grouped as (select k1, k2, count(*) as n from keyed group by k1, k2)
  select jsonb_build_object(
           'total', (select coalesce(sum(n), 0) from grouped),
           'groups', coalesce(jsonb_agg(jsonb_build_object(
             'k1', coalesce(g.k1, ''), 'l1', app.treasury_group_label(v_f1, g.k1),
             'k2', case when v_f2 is null then null else coalesce(g.k2, '') end,
             'l2', case when v_f2 is null then null else app.treasury_group_label(v_f2, g.k2) end,
             'count', g.n) order by g.k1 nulls first, g.k2 nulls first), '[]'::jsonb))
    into v_result
    from grouped g;
  return v_result;
end;
$function$;

-- app.voucher_group_counts(p_filters jsonb, p_fields text[])
CREATE OR REPLACE FUNCTION app.voucher_group_counts(p_filters jsonb DEFAULT '{}'::jsonb, p_fields text[] DEFAULT ARRAY[]::text[])
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_scope text := app.permission_scope('RECEIPT', 'XEM');
  v_my_branch uuid := app.current_branch_id();
  v_my_branches uuid[] := (select app.my_branch_ids());
  v_q text := nullif(btrim(coalesce(p_filters ->> 'q', '')), '');
  v_status text[] := array(select jsonb_array_elements_text(p_filters -> 'status'));
  v_branch uuid := nullif(p_filters ->> 'branch_id', '')::uuid;
  -- C95: hình thức chi (mảng mã PAYMENT_METHOD); dùng để mở một nhóm Group By «Hình thức».
  v_method text[] := array(select jsonb_array_elements_text(p_filters -> 'payment_method'));
  v_from timestamptz := nullif(p_filters ->> 'created_from', '')::timestamptz;
  v_to timestamptz := nullif(p_filters ->> 'created_to', '')::timestamptz;
  v_f1 text := p_fields[1];
  v_f2 text := p_fields[2]; -- allow-number: luật Group By tối đa hai cấp (K1_nhom), không phải số nghiệp vụ cấu hình
  v_result jsonb;
begin
  if v_scope is null then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền xem danh sách phiếu chi.');
  end if;
  if coalesce(cardinality(p_fields), 0) not between 1 and 2 -- allow-number: luật Group By tối đa hai cấp (K1_nhom), không phải số nghiệp vụ cấu hình
     or exists (select from unnest(p_fields) x where x not in ('status', 'branch', 'method'))
     or (v_f2 is not null and v_f1 = v_f2) then
    perform app.raise_error('HMT_NHOM_SAI', 'Chọn một hoặc hai trường nhóm khác nhau (tình trạng, cơ sở, hình thức).');
  end if;
  with f as (
    select v.status_code, v.branch_id, v.payment_method_code
      from app.payment_voucher v
      join app.refund_request r on r.id = v.refund_request_id
      join app.parent p on p.id = v.parent_id
     where (v_scope = 'TOAN_HE_THONG' or (cardinality(v_my_branches) = 1 and v.branch_id = v_my_branches[1] or cardinality(v_my_branches) > 1 and v.branch_id = any (v_my_branches)))
       and (cardinality(v_status) = 0 or v.status_code = any (v_status))
       and (v_branch is null or v.branch_id = v_branch)
       and (cardinality(v_method) = 0 or v.payment_method_code = any (v_method))
       and (v_from is null or v.created_at >= v_from)
       and (v_to is null or v.created_at < v_to)
       and (v_q is null or v.code ilike '%' || v_q || '%' or r.ticket_ref ilike '%' || v_q || '%'
            or p.full_name ilike '%' || v_q || '%' or p.code ilike '%' || v_q || '%')
  ),
  keyed as (
    select case v_f1 when 'status' then f.status_code when 'branch' then f.branch_id::text when 'method' then f.payment_method_code end as k1,
           case v_f2 when 'status' then f.status_code when 'branch' then f.branch_id::text when 'method' then f.payment_method_code end as k2
      from f
  ),
  grouped as (select k1, k2, count(*) as n from keyed group by k1, k2)
  select jsonb_build_object(
           'total', (select coalesce(sum(n), 0) from grouped),
           'groups', coalesce(jsonb_agg(jsonb_build_object(
             'k1', coalesce(g.k1, ''), 'l1', app.voucher_group_label(v_f1, g.k1),
             'k2', case when v_f2 is null then null else coalesce(g.k2, '') end,
             'l2', case when v_f2 is null then null else app.voucher_group_label(v_f2, g.k2) end,
             'count', g.n) order by g.k1 nulls first, g.k2 nulls first), '[]'::jsonb))
    into v_result
    from grouped g;
  return v_result;
end;
$function$;

-- app.my_approval_items()
CREATE OR REPLACE FUNCTION app.my_approval_items()
 RETURNS TABLE(kind text, ref_id uuid, code text, subject_name text, subject_code text, detail text, level_no integer, level_total integer, level_label text, creator_id uuid, waiting_since timestamp with time zone, branch_id uuid)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_me uuid := auth.uid();
  v_admin boolean := 'ADMIN' = any (app.current_roles());
  -- Hiệu năng (F19): phạm vi quyền tính MỘT lần, không gọi hàm quyền từng dòng (cùng ý nghĩa app.can_see_branch).
  v_my_branch uuid := (select app.current_branch_id());
  v_my_branches uuid[] := (select app.my_branch_ids());
  v_s_acc text := app.permission_scope('ACCOUNTING', 'DUYET');
  v_s_class text := app.permission_scope('CLASS', 'DUYET');
  v_s_sess text := app.permission_scope('SESSION', 'DUYET');
  v_s_enr text := app.permission_scope('ENROLLMENT', 'DUYET');
  v_s_tk text := app.permission_scope('TICKET', 'DUYET');
  v_is_acc boolean := exists (select from app.user_role ur where ur.user_id = auth.uid() and ur.is_active and ur.role_code in ('ACCOUNTANT', 'ADMIN'));
  -- Luật R-CS-07 (N0 #18): phiếu nghiệp vụ cấp Quản lý cơ sở chỉ Trưởng cơ sở hoặc Admin thấy trong «Việc chờ tôi duyệt»; Kế toán không.
  v_is_mgr boolean := exists (select from app.user_role ur where ur.user_id = auth.uid() and ur.is_active and ur.role_code in ('BRANCH_MANAGER', 'ADMIN'));
begin
  -- Luật quyền: người gọi phải đăng nhập, đã sẵn sàng (không bị khoá, đã qua đổi mật khẩu lần đầu).
  if v_me is null or not app.current_user_ready() then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền xem việc chờ duyệt.');
  end if;
  return query
  -- Đơn hàng chờ quản lý (R-V2-12).
  select 'DON_HANG', o.id, o.code, p.full_name, null::text, null::text, 1, 1,
         case o.approval_route when 'TRUONG_CS' then 'Trưởng cơ sở' else 'Quản lý trực tiếp' end, o.created_by, coalesce(o.submitted_at, o.created_at), o.branch_id
    from app.sales_order o join app.parent p on p.id = o.parent_id
   where o.status_code = 'DA_TRINH'
     and (v_admin or o.approval_route = 'TRUONG_CS' or o.assigned_approver_id is null or o.assigned_approver_id = v_me) -- lọc rẻ trước khi gọi hàm
     and app.can_approve_as_manager(o.created_by, 'DON', o.assigned_approver_id, o.approval_route, o.branch_id)
  union all
  -- Phiếu thu, cấp quản lý (R-V2-12); Admin không duyệt phiếu thu.
  select 'PHIEU_THU', r.id, r.code, p.full_name, null::text, null::text, 1, 2, -- allow-number: số cấp duyệt theo luật hai cấp, không phải tham số
         case r.approval_route when 'TRUONG_CS' then 'Trưởng cơ sở → Kế toán' else 'Quản lý trực tiếp → Kế toán' end, r.created_by, coalesce(r.submitted_at, r.created_at), r.branch_id
    from app.receipt r join app.parent p on p.id = r.parent_id
   where r.status_code = 'DA_GUI'
     and (r.approval_route = 'TRUONG_CS' or r.assigned_approver_id is null or r.assigned_approver_id = v_me) -- lọc rẻ trước khi gọi hàm
     and app.can_approve_as_manager(r.created_by, 'PHIEU_THU', r.assigned_approver_id, r.approval_route, r.branch_id)
  union all
  -- Phiếu thu, cấp Kế toán.
  select 'PHIEU_THU', r.id, r.code, p.full_name, null::text, null::text, 2, 2, 'Kế toán', r.created_by, coalesce(r.manager_approved_at, r.submitted_at, r.created_at), r.branch_id -- allow-number: số cấp duyệt theo luật hai cấp, không phải tham số
    from app.receipt r join app.parent p on p.id = r.parent_id
   where r.status_code = 'CHO_KE_TOAN' and (v_s_acc is not null and (v_s_acc = 'TOAN_HE_THONG' or app.in_my_branches(r.branch_id)))
  union all
  -- Lớp: Đã trình chờ Xác nhận, Đã xác nhận chờ Duyệt (R-LOP-02).
  select 'LOP', c.id, c.code, null::text, null::text, null::text, case c.status_code when 'DA_TRINH' then 1 else 2 end, 2, -- allow-number: số cấp duyệt theo luật hai cấp, không phải tham số
         case c.status_code when 'DA_TRINH' then 'Xác nhận' else 'Duyệt' end, c.submitted_by,
         coalesce((select max(e.created_at) from app.class_event e where e.class_id = c.id and e.to_status = c.status_code), c.updated_at), c.branch_id
    from app.class c
   where c.status_code in ('DA_TRINH', 'DA_XAC_NHAN') and (v_s_class is not null and (v_s_class = 'TOAN_HE_THONG' or app.in_my_branches(c.branch_id)))
  union all
  -- Yêu cầu buổi (R-BUOI-03).
  select 'YEU_CAU_BUOI', q.id, q.code, null::text, null::text, c.code || ' · ' || to_char(q.session_date, 'DD/MM/YYYY'), 1, 1, 'Trưởng cơ sở', q.created_by,
         coalesce(q.submitted_at, q.created_at), q.branch_id
    from app.session_request q join app.class c on c.id = q.class_id
   where q.status_code = 'CHO_DUYET' and (v_s_sess is not null and (v_s_sess = 'TOAN_HE_THONG' or app.in_my_branches(q.branch_id)))
     and (q.created_by is distinct from v_me or v_admin)
  union all
  -- Hoàn phí hai cấp.
  select 'HOAN_PHI', f.id, e.code, s.full_name, s.code, null::text, case f.status_code when 'CHO_QL' then 1 else 2 end, 2, -- allow-number: số cấp duyệt theo luật hai cấp, không phải tham số
         case f.status_code when 'CHO_QL' then 'Trưởng cơ sở' else 'Kế toán' end, f.created_by,
         case f.status_code when 'CHO_QL' then f.created_at else coalesce(f.manager_at, f.created_at) end, f.branch_id
    from app.refund_request f join app.enrollment e on e.id = f.enrollment_id join app.student s on s.id = f.student_id
   where (f.status_code = 'CHO_QL' and (v_s_enr is not null and (v_s_enr = 'TOAN_HE_THONG' or app.in_my_branches(f.branch_id))) and (f.created_by is distinct from v_me or v_admin))
      or (f.status_code = 'CHO_KE_TOAN' and (v_s_acc is not null and (v_s_acc = 'TOAN_HE_THONG' or app.in_my_branches(f.branch_id))))
  union all
  -- Dừng học hai cấp.
  select 'DUNG_HOC', d.id, e.code, s.full_name, s.code, null::text, case d.status_code when 'CHO_QL' then 1 else 2 end, 2, -- allow-number: số cấp duyệt theo luật hai cấp, không phải tham số
         case d.status_code when 'CHO_QL' then 'Trưởng cơ sở' else 'Kế toán' end, d.created_by,
         case d.status_code when 'CHO_QL' then d.created_at else coalesce(d.manager_at, d.created_at) end, d.branch_id
    from app.enrollment_stop d join app.enrollment e on e.id = d.enrollment_id join app.student s on s.id = d.student_id
   where (d.status_code = 'CHO_QL' and (v_s_enr is not null and (v_s_enr = 'TOAN_HE_THONG' or app.in_my_branches(d.branch_id))) and (d.created_by is distinct from v_me or v_admin))
      or (d.status_code = 'CHO_KE_TOAN' and (v_s_acc is not null and (v_s_acc = 'TOAN_HE_THONG' or app.in_my_branches(d.branch_id))))
  union all
  -- Bảo lưu.
  select 'BAO_LUU', h.id, e.code, s.full_name, s.code, null::text, 1, 1, 'Trưởng cơ sở', h.created_by, h.created_at, h.branch_id
    from app.enrollment_hold h join app.enrollment e on e.id = h.enrollment_id join app.student s on s.id = h.student_id
   where h.status_code = 'CHO_DUYET' and (v_s_enr is not null and (v_s_enr = 'TOAN_HE_THONG' or app.in_my_branches(h.branch_id))) and (h.created_by is distinct from v_me or v_admin)
  union all
  -- Chuyển lớp: duyệt ở cơ sở đi và cơ sở đến (mỗi cơ sở một lần).
  select 'CHUYEN_LOP', t.id, e.code, s.full_name, s.code, null::text, 1 + (t.approved_from_at is not null)::int + (t.approved_to_at is not null)::int,
         case when t.from_branch_id = t.to_branch_id then 1 else 2 end, 'Trưởng cơ sở', t.created_by, coalesce(t.approved_from_at, t.approved_to_at, t.created_at), t.from_branch_id -- allow-number: số cấp duyệt theo luật hai cấp, không phải tham số
    from app.class_transfer t join app.enrollment e on e.id = t.enrollment_id join app.student s on s.id = t.student_id
   where t.status_code = 'CHO_DUYET' and (t.created_by is distinct from v_me or v_admin)
     and ((t.approved_from_at is null and (v_s_enr is not null and (v_s_enr = 'TOAN_HE_THONG' or app.in_my_branches(t.from_branch_id))))
          or (t.approved_to_at is null and (v_s_enr is not null and (v_s_enr = 'TOAN_HE_THONG' or app.in_my_branches(t.to_branch_id)))))
  union all
  -- Phiếu nghiệp vụ Aftersale có bước duyệt (R-CS-07, R-V2-24).
  select 'PHIEU_NGHIEP_VU', k.id, k.code, null::text, null::text, k.task_type, k.current_level, cardinality(k.levels),
         case k.levels[k.current_level] when 'KE_TOAN' then 'Kế toán' else 'Trưởng cơ sở' end, k.created_by, coalesce(k.submitted_at, k.created_at), k.branch_id
    from app.ticket_task k
   where k.status_code = 'CHO_DUYET' and (k.created_by is distinct from v_me or (v_admin and 'KE_TOAN' = any (k.levels)))
     and ((k.levels[k.current_level] = 'KE_TOAN'
           and v_is_acc and v_s_tk is not null)
          or (k.levels[k.current_level] is distinct from 'KE_TOAN' and v_is_mgr and (v_s_tk is not null and (v_s_tk = 'TOAN_HE_THONG' or app.in_my_branches(k.branch_id)))));
end;
$function$;

-- Kiểm sau: cả 19 hàm đã dùng cơ sở thành viên.
do $$
declare v_n integer;
begin
  select count(*) into v_n from pg_proc p join pg_namespace n on n.oid = p.pronamespace
   where n.nspname = 'app' and p.proname = any (array['export_orders','export_quotations','get_customer_balance_history','get_payment_voucher','list_customer_balances','list_money_in','list_orders','list_payment_vouchers','list_quotations','list_receipts','list_receivables','money_in_group_counts','order_group_counts','quotation_group_counts','receipt_group_counts','receipt_receiver_options','receivable_group_counts','voucher_group_counts','my_approval_items'])
     and p.prosrc ~ 'my_branch_ids|in_my_branches|user_in_branch|v_my_branches';
  if v_n <> 19 then -- allow-number: số hàm đã đếm khi dò, để kiểm vá đủ (không phải số nghiệp vụ)
    raise exception 'HMT_VA_LECH_SO_LUONG: % hàm đã vá, cần 19', v_n;
  end if;
end $$;
