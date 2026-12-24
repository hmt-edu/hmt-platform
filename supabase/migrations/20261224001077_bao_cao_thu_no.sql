-- Mig 1077 (Chat 09:39, 09:56 24/12; anh duyệt màn Thu nợ 09:53, Q-175): BC-1 báo cáo Thu nợ của Khối Kinh doanh.
-- Làm gì: hàm đọc app.report_debt cho màn Thu nợ (bản mẫu «Báo cáo HMT · bản mẫu bổ sung 24/12», HOP-THU/BAN-MAU-BAO-CAO-24-12.html).
-- Ai gọi: người xem báo cáo Khối Kinh doanh: T1 Tổng quan (BC_KD_TONG_QUAN · Xem), T2 Chi tiết cơ sở (BC_KD_CO_SO · Xem), phạm vi qua
--   app.bckd_scope (như app.report_business: bỏ cơ sở trong bc_excluded_branches; T2 bắt buộc một cơ sở thuộc phạm vi).
-- Luật:
--   N1 Số khớp màn Công nợ (TC-13, app.list_receivables): cùng tập đơn (Đã duyệt, chưa chuyển phí), cùng lịch đợt có hạn, cùng cách chia
--      tiền đã thu vào từng đợt theo thứ tự đợt. «Còn phải thu» = tổng còn nợ các đợt; «quá hạn» = hạn trước hôm nay (giờ Việt Nam).
--   N2 Tuổi nợ: Chưa đến hạn (hạn từ hôm nay), 1–mốc 1, (mốc 1+1)–mốc 2, trên mốc 2 ngày; mốc là tham số debt_aging_band_1_days,
--      debt_aging_band_2_days (mặc định 30, 60).
--   N3 Nhân viên phụ trách = người phụ trách cơ hội hoặc phiếu tái tục của đơn (như doanh số, app.bckd_orders); trống thì người tạo đơn
--      (Chat chốt 10:39 24/12; ba định nghĩa N3, N4, N5 Chat duyệt cùng lúc).
--   N4 «Nợ thu được» trong một tháng = phần tiền vào trong tháng đó rơi vào đợt đã quá hạn lúc tiền vào (hạn trước ngày tiền vào).
--      Ngày tiền vào = ngày thu của phiếu thu; khoản cấn số dư (không phiếu) lấy ngày dòng sổ số dư.
--      Chia tiền vào đợt theo thứ tự ngày thu rồi thứ tự đợt (cộng dồn), như N1.
--      Khoản đã đảo và khoản đảo của nó bỏ cả hai (Chat 11:00 24/12).
--   N5 «Thu đúng hạn» của một tháng = tiền các đợt có hạn trong tháng (tới hôm nay) đã thu trước hoặc đúng ngày hạn ÷ tiền các đợt đó.
--      Không có đợt nào đến hạn thì null.
--   N6 Chuỗi «Nợ thu được» gồm debt_report_months tháng tính tới tháng chọn (mặc định 6).
--   N7 «Khoản cần gọi trước»: debt_report_top_rows đợt quá hạn lâu nhất (mặc định 5), cùng số ngày thì còn nợ nhiều trước.
-- Không đổi bảng có sẵn; không ghi gì. Chỉ đọc (stable).
-- Chỉ mục: không thêm. Đơn lọc theo branch_id (sales_order_branch_idx), đợt theo order_id (khoá chính order_id, seq),
--   tiền vào theo order_id (money_in_order_idx), phiếu thu và dòng sổ số dư theo khoá chính. EXPLAIN ở mô tả PR.
select set_config('hmt.migration', 'on', false);

insert into app.setting_def (key, name, value_type, unit, min_value, max_value, value, allow_branch_override, module, legacy_ref, description)
values
  ('debt_aging_band_1_days', 'Báo cáo Thu nợ: mốc tuổi nợ thứ nhất', 'INT', 'ngày', 1, 365, '30', false, 'BAN_HANG', 'BC-1',
   'Nợ quá hạn từ 1 tới bấy nhiêu ngày vào nhóm thứ nhất của báo cáo Thu nợ (mặc định 1–30 ngày).'),
  ('debt_aging_band_2_days', 'Báo cáo Thu nợ: mốc tuổi nợ thứ hai', 'INT', 'ngày', 2, 730, '60', false, 'BAN_HANG', 'BC-1',
   'Nợ quá hạn sau mốc thứ nhất tới bấy nhiêu ngày vào nhóm thứ hai; quá hơn vào nhóm cuối (mặc định 31–60, trên 60 ngày).'),
  ('debt_report_months', 'Báo cáo Thu nợ: số tháng của chuỗi nợ thu được', 'INT', 'tháng', 1, 24, '6', false, 'BAN_HANG', 'BC-1',
   'Biểu đồ «Nợ thu được» hiện bấy nhiêu tháng tính tới tháng đang xem.'),
  ('debt_report_top_rows', 'Báo cáo Thu nợ: số khoản cần gọi trước', 'INT', 'khoản', 1, 50, '5', false, 'BAN_HANG', 'BC-1',
   'Bảng «Khoản cần gọi trước» hiện bấy nhiêu đợt quá hạn lâu nhất.')
on conflict (key) do nothing;

-- app.debt_installments(cơ sở): mỗi đợt có hạn của đơn Đã duyệt chưa chuyển phí, kèm số đã thu chia theo thứ tự đợt (N1),
-- và người phụ trách đơn (N3).
-- Tập đơn và số tiền chép đúng CTE ord, inst của app.list_receivables (mig 864): giữ hai nơi cùng số. Nội bộ.
create or replace function app.debt_installments(p_branches uuid[])
returns table (order_id uuid, order_code text, branch_id uuid, staff_id uuid, seq integer, due_date date,
               due_amount bigint, paid_amount bigint, cum_from bigint, cum_to bigint)
language sql
stable
security definer
set search_path = ''
as $$
  with ord as (
    -- Luật N3: người phụ trách đơn = người phụ trách cơ hội hoặc phiếu tái tục của đơn (như app.bckd_orders, mig 917);
    -- đơn không có người phụ trách thì lấy người tạo đơn (Chat chốt 10:39 24/12).
    select o.id, o.code, o.branch_id, coalesce(op.owner_id, t.owner_id, o.created_by) as created_by,
           (select coalesce(sum(m.amount), 0) from app.money_in m where m.order_id = o.id)::bigint as paid_total
      from app.sales_order o
      left join app.opportunity op on op.id = o.opportunity_id
      left join app.upsale_ticket t on t.id = o.renewal_ticket_id
     where o.status_code = 'DA_DUYET' and o.fee_transferred_at is null and o.branch_id = any (p_branches)
  ),
  inst as (
    select o.id, o.code, o.branch_id, o.created_by, o.paid_total, i.seq, i.due_date, i.amount::bigint as due_amount,
           coalesce(sum(i.amount) over (partition by i.order_id order by i.seq rows between unbounded preceding and 1 preceding), 0)::bigint as cum_from
      from ord o join app.sales_order_installment i on i.order_id = o.id
     where i.due_date is not null
  )
  select x.id, x.code, x.branch_id, x.created_by, x.seq, x.due_date, x.due_amount,
         greatest(least(x.due_amount, x.paid_total - x.cum_from), 0)::bigint, x.cum_from, x.cum_from + x.due_amount
    from inst x
$$;
revoke execute on function app.debt_installments(uuid[]) from public, anon, authenticated;

-- app.debt_payment_slices(cơ sở): phần tiền của từng khoản tiền vào (dương) rơi vào từng đợt, kèm ngày tiền vào và hạn đợt (N4, N5).
-- Khoản tiền vào cộng dồn theo ngày thu của phiếu thu; đoạn [cộng dồn trước, cộng dồn sau) giao với đoạn tiền của đợt. Nội bộ.
create or replace function app.debt_payment_slices(p_branches uuid[])
returns table (order_id uuid, branch_id uuid, staff_id uuid, seq integer, paid_on date, due_date date, amount bigint)
language sql
stable
security definer
set search_path = ''
as $$
  with pay as (
    -- Luật N4 (Tester 10:36, Chat 11:00 24/12): khoản đã đảo và khoản đảo của nó bỏ cả hai trước khi chia vào đợt. Đảo luôn đảo
    -- trọn khoản và mỗi khoản đảo một lần (mig 180), nên tổng còn lại vẫn bằng số đã thu của màn Công nợ; không bỏ thì
    -- «thu, đảo, thu lại» tính hai lần.
    -- Mọi khoản tiền vào dương đều tính (cùng tập với paid_total của Công nợ), kể cả khoản cấn số dư vào đơn (TC-16, mig 454:
    -- không phiếu thu, có dòng sổ số dư). Ngày tiền vào: ngày thu của phiếu thu, không có thì ngày dòng sổ số dư, không có nữa
    -- thì ngày tạo khoản theo giờ Việt Nam (Ra soát 11:13, Chat 11:15 24/12).
    select m.order_id, coalesce(r.paid_on, be.entry_date, app.vn_today(m.created_at)) as paid_on, m.amount,
           sum(m.amount) over (partition by m.order_id
                               order by coalesce(r.paid_on, be.entry_date, app.vn_today(m.created_at)), m.created_at, m.id)::bigint as cp
      from app.money_in m
      left join app.receipt r on r.id = m.receipt_id
      left join app.customer_balance_entry be on be.id = m.balance_entry_id
      join app.sales_order o on o.id = m.order_id
     where o.status_code = 'DA_DUYET' and o.fee_transferred_at is null and o.branch_id = any (p_branches)
       and m.reversal_of is null
       and not exists (select from app.money_in x where x.reversal_of = m.id)
  )
  select i.order_id, i.branch_id, i.staff_id, i.seq, p.paid_on, i.due_date,
         (least(p.cp, i.cum_to) - greatest(p.cp - p.amount, i.cum_from))::bigint
    from pay p join app.debt_installments(p_branches) i on i.order_id = p.order_id
   where p.amount > 0 and least(p.cp, i.cum_to) > greatest(p.cp - p.amount, i.cum_from)
$$;
revoke execute on function app.debt_payment_slices(uuid[]) from public, anon, authenticated;

-- app.report_debt(tầng, cơ sở, tháng): số liệu màn Thu nợ. p_month là một ngày bất kỳ trong tháng xem (trống = tháng này).
-- Kết quả: meta; totals (còn phải thu, số học sinh, quá hạn, nợ thu được tháng này và tháng trước, thu đúng hạn tháng này và tháng trước);
--   aging (4 nhóm tuổi nợ); by_staff (nhân viên × 4 nhóm); by_branch; collected_months (chuỗi nợ thu được); top_overdue (các đợt quá hạn lâu nhất, N7).
create or replace function app.report_debt(p_tier text, p_branch uuid default null, p_month date default null)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_branches uuid[] := app.bckd_scope(p_tier, p_branch);
  v_today date := app.vn_today();
  v_m date := date_trunc('month', coalesce(p_month, app.vn_today()))::date;
  v_m_end date := (date_trunc('month', coalesce(p_month, app.vn_today())) + interval '1 month')::date - 1;
  v_pm date := (date_trunc('month', coalesce(p_month, app.vn_today())) - interval '1 month')::date;
  v_b1 integer := app.get_setting_int('debt_aging_band_1_days');
  v_b2 integer := app.get_setting_int('debt_aging_band_2_days');
  v_n integer := app.get_setting_int('debt_report_months');
  v_top integer := app.get_setting_int('debt_report_top_rows');
  v_res jsonb;
begin
  -- Luật N2: mốc thứ hai phải sau mốc thứ nhất (tham số sửa sai thì báo, không đoán).
  if v_b2 <= v_b1 then
    perform app.raise_error('HMT_BAO_CAO_MOC_NO_SAI', 'Tham số tuổi nợ sai: mốc thứ hai phải lớn hơn mốc thứ nhất.');
  end if;

  with inst as materialized (
    select i.*, (i.due_amount - i.paid_amount) as owed,
           -- Luật N2: nhóm tuổi nợ theo số ngày quá hạn tính tới hôm nay.
           case when i.due_date >= v_today then 'CHUA_DEN_HAN'
                when v_today - i.due_date <= v_b1 then 'MOC_1'
                when v_today - i.due_date <= v_b2 then 'MOC_2'
                else 'TREN_MOC_2' end as band
      from app.debt_installments(v_branches) i
  ),
  owed as (select * from inst where owed > 0),
  slices as materialized (select * from app.debt_payment_slices(v_branches)),
  -- Học sinh của đơn: em trên dòng đơn ghi danh (hồ sơ học sinh, hoặc em dự kiến khi chưa có hồ sơ).
  order_students as (
    select distinct l.order_id, coalesce(l.student_id, l.prospect_student_id) as sid
      from app.sales_order_line l
     where l.line_kind = 'ENROL' and l.order_id in (select order_id from inst)
       and coalesce(l.student_id, l.prospect_student_id) is not null
  ),
  -- Luật N4: nợ thu được theo tháng.
  coll as (
    select date_trunc('month', s.paid_on)::date as month, s.order_id, s.branch_id, s.amount
      from slices s where s.due_date < s.paid_on
  ),
  -- Luật N5: thu đúng hạn của một tháng.
  ontime as (
    select date_trunc('month', i.due_date)::date as month, sum(i.due_amount) as due_sum,
           sum((select coalesce(sum(s.amount), 0) from slices s
                 where s.order_id = i.order_id and s.seq = i.seq and s.paid_on <= i.due_date)) as ontime_sum
      from inst i
     where i.due_date <= v_today and i.due_date >= v_pm and i.due_date <= v_m_end
     group by 1
  ),
  bands(band, ord) as (values ('CHUA_DEN_HAN', 1), ('MOC_1', 2), ('MOC_2', 3), ('TREN_MOC_2', 4)) -- allow-number: thứ tự hiện 4 nhóm tuổi nợ
  select jsonb_build_object(
    'meta', jsonb_build_object(
      'tier', p_tier, 'as_of', v_today, 'month', v_m, 'month_end', v_m_end, 'prev_month', v_pm,
      'band_1_days', v_b1, 'band_2_days', v_b2,
      'branches', (select coalesce(jsonb_agg(jsonb_build_object('id', b.id, 'code', b.code, 'name', b.name) order by x.ord), '[]'::jsonb)
                     from unnest(v_branches) with ordinality as x(id, ord) join app.branch b on b.id = x.id)),
    'totals', jsonb_build_object(
      'owed', (select coalesce(sum(owed), 0) from owed),
      'owed_students', (select count(distinct sid) from order_students where order_id in (select order_id from owed)),
      'overdue', (select coalesce(sum(owed), 0) from owed where band <> 'CHUA_DEN_HAN'),
      'collected', (select coalesce(sum(amount), 0) from coll where month = v_m),
      'collected_students', (select count(distinct sid) from order_students where order_id in (select order_id from coll where month = v_m)),
      'collected_prev', (select coalesce(sum(amount), 0) from coll where month = v_pm),
      'ontime_rate', (select round(ontime_sum::numeric / nullif(due_sum, 0), 4) from ontime where month = v_m), -- allow-number: 4 số lẻ của tỉ lệ
      'ontime_rate_prev', (select round(ontime_sum::numeric / nullif(due_sum, 0), 4) from ontime where month = v_pm)), -- allow-number: 4 số lẻ của tỉ lệ
    'aging', (select jsonb_agg(jsonb_build_object('band', b.band, 'owed', coalesce((select sum(o.owed) from owed o where o.band = b.band), 0))
                               order by b.ord) from bands b),
    -- Luật N3: theo nhân viên phụ trách đơn; không có ai (cả người tạo) thì staff_id null.
    'by_staff', (select coalesce(jsonb_agg(jsonb_build_object(
                    'staff_id', z.staff_id, 'staff_name', app.staff_display_name(z.staff_id), 'owed', z.owed,
                    'bands', jsonb_build_object('CHUA_DEN_HAN', z.b0, 'MOC_1', z.b1, 'MOC_2', z.b2, 'TREN_MOC_2', z.b3))
                    order by z.b3 desc, z.owed desc), '[]'::jsonb)
                   from (select o.staff_id, sum(o.owed) as owed,
                                sum(o.owed) filter (where o.band = 'CHUA_DEN_HAN') as b0, sum(o.owed) filter (where o.band = 'MOC_1') as b1,
                                sum(o.owed) filter (where o.band = 'MOC_2') as b2, coalesce(sum(o.owed) filter (where o.band = 'TREN_MOC_2'), 0) as b3
                           from owed o group by o.staff_id) z),
    'by_branch', (select coalesce(jsonb_agg(jsonb_build_object(
                     'branch_id', b.id, 'code', b.code, 'name', b.name,
                     'owed', (select coalesce(sum(o.owed), 0) from owed o where o.branch_id = b.id),
                     'overdue', (select coalesce(sum(o.owed), 0) from owed o where o.branch_id = b.id and o.band <> 'CHUA_DEN_HAN'),
                     'collected', (select coalesce(sum(c.amount), 0) from coll c where c.branch_id = b.id and c.month = v_m))
                     order by x.ord), '[]'::jsonb)
                    from unnest(v_branches) with ordinality as x(id, ord) join app.branch b on b.id = x.id),
    -- Luật N6: chuỗi tháng.
    'collected_months', (select jsonb_agg(jsonb_build_object('month', g.m,
                            'amount', (select coalesce(sum(c.amount), 0) from coll c where c.month = g.m)) order by g.m)
                           from (select (v_m - make_interval(months => k))::date as m from generate_series(0, v_n - 1) k) g),
    'top_overdue', (select coalesce(jsonb_agg(t.j order by t.days desc, t.owed desc), '[]'::jsonb) from (
                      select v_today - o.due_date as days, o.owed, jsonb_build_object(
                        'order_id', o.order_id, 'order_code', o.order_code, 'seq', o.seq, 'owed', o.owed, 'overdue_days', v_today - o.due_date,
                        'staff_name', app.staff_display_name(o.staff_id),
                        'student_code', st.code, 'grade', st.grade) as j -- khối tính từ năm sinh (mig 950)
                        from owed o
                        left join lateral (
                          select s.code, app.student_grade(s.birth_year, s.branch_id) as grade from app.sales_order_line l join app.student s on s.id = l.student_id
                           where l.order_id = o.order_id and l.line_kind = 'ENROL' order by l.line_no limit 1) st on true
                       where o.band <> 'CHUA_DEN_HAN'
                       order by v_today - o.due_date desc, o.owed desc
                       limit v_top) t))
    into v_res;
  return v_res;
end;
$$;
comment on function app.report_debt(text, uuid, date) is 'BC-1 Thu nợ (mig 1077): còn phải thu, tuổi nợ, theo nhân viên, nợ thu được theo tháng, thu đúng hạn. Số khớp màn Công nợ.';
revoke execute on function app.report_debt(text, uuid, date) from public, anon;
grant execute on function app.report_debt(text, uuid, date) to authenticated;

select set_config('hmt.migration', '', false);
