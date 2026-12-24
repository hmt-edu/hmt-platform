-- Mig 1076 (Code D, Chat 09:39 24/12, BC-4, BC-7, BC-8; anh duyệt màn 09:53 Q-175): DOANH SỐ VÀ HỌC SINH MỚI THEO CHIỀU.
-- Màn «Doanh số và học sinh mới» và «So sánh nhân viên» (bản mẫu 24/12) cần, cho Tổng quan (T1) và Chi tiết cơ sở (T2), có kỳ so sánh:
--   doanh số (Mới, Tái tục, Tái tục ngoài phiếu) và học sinh mới theo nguồn, kênh, chiến dịch, nhân viên, khối, loại đơn;
--   bảng «Nguồn nào ra tiền» (cơ hội tạo trong kỳ, số chốt); doanh số tuyển mới theo nguồn từng tháng; tỉ lệ chốt sau test theo nhân viên.
-- Làm gì:
--   (1) app.bckd_sale_events: sự kiện doanh số của app.bckd_orders (mig 934) thêm kênh, chiến dịch của cơ hội.
--   (2) app.bckd_sale_grade: doanh số theo khối, tổng luôn bằng tổng doanh số (phần đơn không nằm trong dòng ghi danh vào nhóm «Chưa ghi»).
--   (3) app.bckd_sale_new_students: mỗi học sinh mới một dòng, gắn chiều của đơn gần nhất trong kỳ.
--   (4) app.bckd_sale_dims: số theo từng chiều.
--   (5) app.bckd_sale_source_close, app.bckd_sale_source_months, app.bckd_sale_staff_test, app.bckd_sale_staff_open: các khối phụ của màn.
--   (6) app.report_sales_breakdown: hàm màn gọi; kiểm quyền như app.report_business (app.bckd_scope).
-- Luật chung:
--   - Cùng luật doanh số của thẻ Doanh số, HS mới (mig 917, 934): đơn đã duyệt cộng vào kỳ duyệt, đơn huỷ sau duyệt trừ vào kỳ huỷ;
--     doanh số lịch sử (app.legacy_revenue) cộng vào, không có nhân viên, nguồn, kênh, chiến dịch.
--   - Dòng không có nguồn, kênh, chiến dịch, nhân viên, khối trả thành nhóm «Chưa ghi» (key null, unset true). Mỗi chiều cộng lại bằng
--     đúng tổng doanh số và tổng học sinh mới của kỳ (Chat 09:39).
--   - Học sinh mới đếm học sinh khác nhau theo cơ sở như M02 (mig 934): tổng khớp app.bckd_kq_raw.
-- Quyền: chỉ app.report_sales_breakdown cấp cho authenticated; trong hàm gọi app.bckd_scope (BC_KD_TONG_QUAN hoặc BC_KD_CO_SO · Xem).
-- Tham số mới: bc_source_trend_months (số tháng của biểu đồ doanh số tuyển mới theo nguồn).
-- Chỉ mục: không thêm. Hàm đọc theo app.sales_order (approved_at, cancelled_at), app.legacy_revenue (branch_id, revenue_on),
--   app.opportunity (created_at qua app.bckd_cohort), app.student_test (completed_at qua app.bckd_tested), đều đã có chỉ mục từ mig 917, 934.
select set_config('hmt.migration', 'on', false);

insert into app.setting_def
  (key, name, value_type, unit, min_value, max_value, value, allow_branch_override, module, legacy_ref, description)
values
  ('bc_source_trend_months', 'Báo cáo: số tháng của biểu đồ doanh số tuyển mới theo nguồn', 'INT', 'tháng', 2, 24, '6', false, 'BAO_CAO', null,
   'Biểu đồ «Doanh số tuyển mới theo nguồn» trên màn Doanh số và học sinh mới hiện chừng này tháng, tính lùi từ tháng của ngày cuối kỳ.');

-- ---------------------------------------------------------------------------
-- (1) Sự kiện doanh số kèm kênh, chiến dịch.
-- Ai gọi: các hàm dưới (nội bộ, không cấp cho ai). Đầu vào: kỳ, các cơ sở. Kết quả: mỗi sự kiện của app.bckd_orders một dòng.
-- Luật: kênh, chiến dịch lấy từ cơ hội của đơn (chép từ lead lúc tạo); đơn không có cơ hội và doanh số lịch sử thì trống.
-- ---------------------------------------------------------------------------
create or replace function app.bckd_sale_events(p_from date, p_to date, p_branches uuid[])
returns table (order_id uuid, branch_id uuid, event_on date, sign integer, sale_kind text, staff_id uuid, source_code text,
               channel_code text, campaign_id uuid, total_amount bigint)
language sql
stable
security definer
set search_path = ''
as $$
  select e.order_id, e.branch_id, e.event_on, e.sign, e.sale_kind, e.staff_id, e.source_code, op.channel_code, op.campaign_id, e.total_amount
    from app.bckd_orders(p_from, p_to, p_branches) e
    left join app.sales_order so on so.id = e.order_id
    left join app.opportunity op on op.id = so.opportunity_id;
$$;
revoke execute on function app.bckd_sale_events(date, date, uuid[]) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- (2) Doanh số theo khối.
-- Ai gọi: app.bckd_sale_dims. Kết quả: (loại đơn, nhân viên, khối, số tiền có dấu).
-- Luật:
--   - Đơn hệ thống: tiền dòng ghi danh theo khối của dòng (cùng tập dòng như app.bckd_lines: dòng còn hiệu lực, hoặc mọi dòng của đơn huỷ).
--   - Phần chênh giữa tổng đơn và tổng dòng ghi danh (đơn không có dòng ghi danh, điều chỉnh cấp đơn) vào nhóm «Chưa ghi», để cộng các khối
--     bằng đúng tổng doanh số.
--   - Doanh số lịch sử: khối chụp lúc nạp (mig 934).
-- ---------------------------------------------------------------------------
create or replace function app.bckd_sale_grade(p_from date, p_to date, p_branches uuid[])
returns table (sale_kind text, staff_id uuid, grade_code text, amount bigint)
language sql
stable
security definer
set search_path = ''
as $$
  with e as materialized (select * from app.bckd_sale_events(p_from, p_to, p_branches)),
       l as (select l.order_id, l.grade_code, sum(l.line_total)::bigint as amt
               from app.sales_order_line l
               join app.sales_order o on o.id = l.order_id
              where l.order_id in (select e.order_id from e) and l.line_kind = 'ENROL' and (l.is_live or o.status_code = 'HUY')
              group by l.order_id, l.grade_code
             union all
             select lr.id, lr.grade_code, lr.amount
               from app.legacy_revenue lr
              where lr.id in (select e.order_id from e)),
       lt as (select l.order_id, sum(l.amt)::bigint as amt from l group by l.order_id)
  select e.sale_kind, e.staff_id, l.grade_code, (e.sign * l.amt)::bigint
    from e join l on l.order_id = e.order_id
  union all
  -- Luật: phần chênh vào «Chưa ghi».
  select e.sale_kind, e.staff_id, null::text, (e.sign * (e.total_amount - coalesce(lt.amt, 0)))::bigint
    from e left join lt on lt.order_id = e.order_id
   where e.total_amount <> coalesce(lt.amt, 0);
$$;
revoke execute on function app.bckd_sale_grade(date, date, uuid[]) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- (3) Học sinh mới, mỗi (cơ sở, học sinh) một dòng.
-- Ai gọi: app.bckd_sale_dims. Kết quả: (n = +1 hoặc −1, nhân viên, nguồn, kênh, chiến dịch, khối).
-- Luật:
--   - Cùng tập với M02 (app.bckd_new_students, có doanh số lịch sử): n = dấu của tổng dấu sự kiện của học sinh ở cơ sở trong kỳ
--     (đơn duyệt kỳ trước, huỷ kỳ này thì −1), nên cộng n bằng đúng số HS mới của app.bckd_kq_raw.
--   - Chiều của học sinh lấy từ sự kiện gần nhất cùng dấu với n (một học sinh chỉ vào một nhóm của mỗi chiều).
-- ---------------------------------------------------------------------------
create or replace function app.bckd_sale_new_students(p_from date, p_to date, p_branches uuid[])
returns table (n integer, staff_id uuid, source_code text, channel_code text, campaign_id uuid, grade_code text)
language sql
stable
security definer
set search_path = ''
as $$
  with e as materialized (select * from app.bckd_sale_events(p_from, p_to, p_branches) where sale_kind = 'MOI'),
       s as (select e.branch_id, l.student_id, e.event_on, e.sign, e.staff_id, e.source_code, e.channel_code, e.campaign_id, l.grade_code
               from e
               join app.sales_order so on so.id = e.order_id
               join app.sales_order_line l on l.order_id = e.order_id
              where l.line_kind = 'ENROL' and l.student_id is not null and (l.is_live or so.status_code = 'HUY')
             union all
             select e.branch_id, lr.student_id, e.event_on, 1, null, null, null, null, lr.grade_code
               from e join app.legacy_revenue lr on lr.id = e.order_id),
       k as (select s.branch_id, s.student_id, sign(sum(s.sign))::int as n from s group by s.branch_id, s.student_id)
  select k.n, x.staff_id, x.source_code, x.channel_code, x.campaign_id, x.grade_code
    from k
    cross join lateral (select s.* from s
                         where s.branch_id = k.branch_id and s.student_id = k.student_id and s.sign = k.n
                         order by s.event_on desc limit 1) x
   where k.n <> 0;
$$;
revoke execute on function app.bckd_sale_new_students(date, date, uuid[]) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- (4) Số theo chiều.
-- Ai gọi: app.report_sales_breakdown. Kết quả: (chiều, khoá, DS Mới, DS Tái tục, DS Tái tục ngoài phiếu, HS mới).
-- Chiều: source, channel, campaign, staff, grade, kind. Khoá null = «Chưa ghi».
-- Luật: chiều kind dùng chính loại đơn làm khoá (MOI, TAI_TUC, TAI_TUC_NGOAI); mọi chiều cộng lại bằng cùng một tổng.
-- ---------------------------------------------------------------------------
create or replace function app.bckd_sale_dims(p_from date, p_to date, p_branches uuid[])
returns table (dim text, k text, rev_new bigint, rev_renew bigint, rev_out bigint, hs bigint)
language sql
stable
security definer
set search_path = ''
as $$
  with e as materialized (select * from app.bckd_sale_events(p_from, p_to, p_branches)),
       hs as materialized (select * from app.bckd_sale_new_students(p_from, p_to, p_branches)),
       r as (select d.dim, d.k, e.sale_kind, e.sign * e.total_amount as amt, 0 as n
               from e
               cross join lateral (values ('source', e.source_code), ('channel', e.channel_code), ('campaign', e.campaign_id::text),
                                          ('staff', e.staff_id::text), ('kind', e.sale_kind)) as d(dim, k)
             union all
             select 'grade', g.grade_code, g.sale_kind, g.amount, 0
               from app.bckd_sale_grade(p_from, p_to, p_branches) g
             union all
             select d.dim, d.k, 'MOI', 0, hs.n
               from hs
               cross join lateral (values ('source', hs.source_code), ('channel', hs.channel_code), ('campaign', hs.campaign_id::text),
                                          ('staff', hs.staff_id::text), ('grade', hs.grade_code), ('kind', 'MOI')) as d(dim, k))
  select r.dim, r.k,
         coalesce(sum(r.amt) filter (where r.sale_kind = 'MOI'), 0)::bigint,
         coalesce(sum(r.amt) filter (where r.sale_kind = 'TAI_TUC'), 0)::bigint,
         coalesce(sum(r.amt) filter (where r.sale_kind = 'TAI_TUC_NGOAI'), 0)::bigint,
         sum(r.n)::bigint
    from r
   group by r.dim, r.k;
$$;
revoke execute on function app.bckd_sale_dims(date, date, uuid[]) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- (5a) «Nguồn nào ra tiền»: cơ hội tạo trong kỳ và số đã chốt, theo nguồn.
-- Ai gọi: app.report_sales_breakdown. Luật: cùng nhóm cơ hội của phễu tuyển sinh (app.bckd_cohort, mig 949: tính cả cơ hội nạp).
-- ---------------------------------------------------------------------------
create or replace function app.bckd_sale_source_close(p_from date, p_to date, p_branches uuid[])
returns table (source_code text, opps bigint, closed bigint)
language sql
stable
security definer
set search_path = ''
as $$
  select c.source_code, count(*)::bigint, count(*) filter (where c.closed)::bigint
    from app.bckd_cohort(p_from, p_to, p_branches, false) c
   group by c.source_code;
$$;
revoke execute on function app.bckd_sale_source_close(date, date, uuid[]) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- (5b) Doanh số tuyển mới theo nguồn, từng tháng.
-- Ai gọi: app.report_sales_breakdown. Luật: số tháng = tham số bc_source_trend_months, lùi từ tháng của ngày cuối kỳ (gồm tháng đó);
--   chỉ đơn Mới; nguồn trống vào «Chưa ghi».
-- ---------------------------------------------------------------------------
create or replace function app.bckd_sale_source_months(p_to date, p_branches uuid[])
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  with lim as (select (date_trunc('month', p_to) - make_interval(months => (app.get_setting_int('bc_source_trend_months') - 1)::int))::date as m1,
                      (date_trunc('month', p_to) + interval '1 month' - interval '1 day')::date as m2),
       mo as (select g.t::date as m0 from lim, generate_series(lim.m1::timestamp, lim.m2::timestamp, interval '1 month') as g(t)),
       v as (select date_trunc('month', e.event_on)::date as m0, e.source_code as k, sum(e.sign * e.total_amount)::bigint as amt
               from lim, app.bckd_sale_events(lim.m1, lim.m2, p_branches) e
              where e.sale_kind = 'MOI'
              group by date_trunc('month', e.event_on), e.source_code)
  select coalesce(jsonb_agg(jsonb_build_object(
           'month', mo.m0,
           'items', coalesce((select jsonb_agg(jsonb_build_object('key', v.k, 'unset', v.k is null, 'value', v.amt) order by v.amt desc)
                                from v where v.m0 = mo.m0), '[]'::jsonb))
         order by mo.m0), '[]'::jsonb)
    from mo;
$$;
revoke execute on function app.bckd_sale_source_months(date, uuid[]) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- (5c) Tỉ lệ chốt sau test theo nhân viên (thẻ «Tỉ lệ chốt sau test» màn So sánh nhân viên).
-- Ai gọi: app.report_sales_breakdown. Kết quả: (nhân viên, HS đã test, HS mới).
-- Luật: cùng luật chỉ số 7 (mig 917, 934): HS mới (đơn hệ thống, KHÔNG cộng doanh số lịch sử) ÷ HS đã test trong kỳ (app.bckd_tested);
--   nhân viên của HS đã test = người phụ trách cơ hội của phiếu test; nhân viên của HS mới = nhân viên của đơn (app.bckd_orders).
-- ---------------------------------------------------------------------------
create or replace function app.bckd_sale_staff_test(p_from date, p_to date, p_branches uuid[])
returns table (staff_id uuid, tested bigint, hs bigint)
language sql
stable
security definer
set search_path = ''
as $$
  with t as (select op.owner_id as staff_id, count(*)::bigint as n
               from app.bckd_tested(p_from, p_to, p_branches) x
               cross join lateral (select st.opportunity_id from app.student_test st
                                    where st.student_id = x.student_id and st.branch_id = x.branch_id
                                      and st.status_code in ('COMPLETED', 'COMPLETED_LEGACY')
                                      and st.completed_at >= app.bckd_ts(p_from) and st.completed_at < app.bckd_ts(p_to + 1)
                                    order by st.completed_at, st.id limit 1) f
               left join app.opportunity op on op.id = f.opportunity_id
              group by op.owner_id),
       -- Luật: nhân viên của HS mới chọn như app.bckd_sale_new_students (sự kiện gần nhất cùng dấu), để hai bảng của màn chia em cho cùng người.
       ev as (select e.branch_id, l.student_id, e.event_on, e.sign, e.staff_id
                from app.bckd_sale_events(p_from, p_to, p_branches) e
                join app.sales_order so on so.id = e.order_id
                join app.sales_order_line l on l.order_id = e.order_id
               where e.sale_kind = 'MOI' and l.line_kind = 'ENROL' and l.student_id is not null and (l.is_live or so.status_code = 'HUY')),
       k as (select ev.branch_id, ev.student_id, sign(sum(ev.sign))::int as n from ev group by ev.branch_id, ev.student_id),
       h as (select x.staff_id, sum(k.n)::bigint as n
               from k
               cross join lateral (select ev.staff_id from ev
                                    where ev.branch_id = k.branch_id and ev.student_id = k.student_id and ev.sign = k.n
                                    order by ev.event_on desc limit 1) x
              where k.n <> 0
              group by x.staff_id)
  select coalesce(t.staff_id, h.staff_id), coalesce(t.n, 0), coalesce(h.n, 0)
    from t full join h on t.staff_id = h.staff_id
   where coalesce(t.staff_id, h.staff_id) is not null;
$$;
revoke execute on function app.bckd_sale_staff_test(date, date, uuid[]) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- (5e) Cơ hội đang giữ theo nhân viên (bảng tổng hợp màn So sánh nhân viên).
-- Ai gọi: app.bckd_sale_breakdown_body. Kết quả: (nhân viên phụ trách, số cơ hội).
-- Luật (Chat 10:39 24/12, theo Q-148): cơ hội đang dùng, đang chăm sóc (care_status active, gồm cả L3), chưa ở L8; không tính dữ liệu thử.
--   Số lúc xem (không theo kỳ).
-- ---------------------------------------------------------------------------
create or replace function app.bckd_sale_staff_open(p_branches uuid[])
returns table (staff_id uuid, open_opps bigint)
language sql
stable
security definer
set search_path = ''
as $$
  select o.owner_id, count(*)::bigint
    from app.opportunity o
   where o.branch_id = any (p_branches) and o.record_status = 'DANG_DUNG' and o.care_status = 'active'
     and o.stage_code <> 'L8' and not o.is_demo
   group by o.owner_id;
$$;
revoke execute on function app.bckd_sale_staff_open(uuid[]) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- (5d) Thân kết quả của hàm màn (tách cho gọn).
-- Ai gọi: app.report_sales_breakdown sau khi kiểm quyền. Kết quả: {totals, dims, source_close, source_months, staff_test}.
-- Luật:
--   - Kỳ này và kỳ so sánh ghép theo (chiều, khoá); khoá null là một nhóm «Chưa ghi».
--   - Tên: nguồn (danh mục SOURCE), kênh (SOURCE_CHANNEL), chiến dịch (app.campaign), nhân viên (app.user_account), khối (PRODUCT_GRADE);
--     loại đơn không có tên (giao diện ghi theo mã).
--   - totals lấy từ chiều kind (mọi sự kiện đúng một lần): bằng tổng của mọi chiều khác.
-- ---------------------------------------------------------------------------
create or replace function app.bckd_sale_breakdown_body(p_from date, p_to date, p_cf date, p_ct date, p_branches uuid[])
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  with a as (select d.dim, d.k, sum(d.rev_new) filter (where d.cur) as nw, sum(d.rev_renew) filter (where d.cur) as rn,
                    sum(d.rev_out) filter (where d.cur) as ro, sum(d.hs) filter (where d.cur) as hs,
                    sum(d.rev_new) filter (where not d.cur) as c_nw, sum(d.rev_renew) filter (where not d.cur) as c_rn,
                    sum(d.rev_out) filter (where not d.cur) as c_ro, sum(d.hs) filter (where not d.cur) as c_hs
               from (select x.*, true as cur from app.bckd_sale_dims(p_from, p_to, p_branches) x
                     union all
                     select y.*, false from app.bckd_sale_dims(p_cf, p_ct, p_branches) y) d
              group by d.dim, d.k),
       n as (select a.*,
                    case a.dim
                      when 'source' then (select i.name from app.catalog_item i where i.catalog_code = 'SOURCE' and i.code = a.k)
                      when 'channel' then (select i.name from app.catalog_item i where i.catalog_code = 'SOURCE_CHANNEL' and i.code = a.k)
                      when 'grade' then (select i.name from app.catalog_item i where i.catalog_code = 'PRODUCT_GRADE' and i.code = a.k)
                      when 'campaign' then (select c.name from app.campaign c where c.id::text = a.k)
                      when 'staff' then (select u.display_name from app.user_account u where u.id::text = a.k)
                    end as name
               from a),
       j as (select n.dim, jsonb_agg(jsonb_build_object(
                      'key', n.k, 'name', n.name, 'unset', n.k is null,
                      'new', coalesce(n.nw, 0), 'renew', coalesce(n.rn, 0), 'renew_out', coalesce(n.ro, 0), 'hs', coalesce(n.hs, 0),
                      'cmp_new', coalesce(n.c_nw, 0), 'cmp_renew', coalesce(n.c_rn, 0), 'cmp_renew_out', coalesce(n.c_ro, 0),
                      'cmp_hs', coalesce(n.c_hs, 0))
                    order by n.k is null, coalesce(n.nw, 0) + coalesce(n.rn, 0) + coalesce(n.ro, 0) desc, coalesce(n.hs, 0) desc, n.name, n.k) as items
               from n group by n.dim),
       t as (select coalesce(sum(a.nw), 0) as nw, coalesce(sum(a.rn), 0) as rn, coalesce(sum(a.ro), 0) as ro, coalesce(sum(a.hs), 0) as hs,
                    coalesce(sum(a.c_nw), 0) as c_nw, coalesce(sum(a.c_rn), 0) as c_rn, coalesce(sum(a.c_ro), 0) as c_ro,
                    coalesce(sum(a.c_hs), 0) as c_hs
               from a where a.dim = 'kind')
  select jsonb_build_object(
    'totals', (select jsonb_build_object('new', t.nw, 'renew', t.rn, 'renew_out', t.ro, 'hs', t.hs,
                                         'cmp_new', t.c_nw, 'cmp_renew', t.c_rn, 'cmp_renew_out', t.c_ro, 'cmp_hs', t.c_hs) from t),
    'dims', (select jsonb_object_agg(d.dim, coalesce(j.items, '[]'::jsonb))
               from unnest(array['source', 'channel', 'campaign', 'staff', 'grade', 'kind']) as d(dim)
               left join j on j.dim = d.dim),
    'source_close', (select coalesce(jsonb_agg(jsonb_build_object('key', s.source_code, 'unset', s.source_code is null, 'name', i.name,
                                                                  'opps', s.opps, 'closed', s.closed)
                                               order by s.source_code is null, s.opps desc, i.name), '[]'::jsonb)
                       from app.bckd_sale_source_close(p_from, p_to, p_branches) s
                       left join app.catalog_item i on i.catalog_code = 'SOURCE' and i.code = s.source_code),
    'source_months', app.bckd_sale_source_months(p_to, p_branches),
    'staff_test', (select coalesce(jsonb_agg(jsonb_build_object('key', s.staff_id, 'name', u.display_name, 'tested', s.tested, 'hs', s.hs)
                                             order by u.display_name, s.staff_id), '[]'::jsonb)
                     from app.bckd_sale_staff_test(p_from, p_to, p_branches) s
                     join app.user_account u on u.id = s.staff_id),
    'staff_open', (select coalesce(jsonb_agg(jsonb_build_object('key', s.staff_id, 'name', u.display_name, 'open', s.open_opps)
                                             order by u.display_name, s.staff_id), '[]'::jsonb)
                     from app.bckd_sale_staff_open(p_branches) s
                     join app.user_account u on u.id = s.staff_id));
$$;
revoke execute on function app.bckd_sale_breakdown_body(date, date, date, date, uuid[]) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- (6) Hàm màn: doanh số và học sinh mới theo chiều.
-- Ai gọi: authenticated (màn Doanh số và học sinh mới, So sánh nhân viên). Quyền: app.bckd_scope như app.report_business
--   (T1: BC_KD_TONG_QUAN · Xem, mọi cơ sở trong phạm vi; T2: BC_KD_CO_SO · Xem, một cơ sở thuộc phạm vi).
-- Đầu vào: tầng, kỳ (từ, đến), cơ sở (T2), kiểu so sánh (prev | yoy).
-- Kết quả: {meta, totals, dims: {source, channel, campaign, staff, grade, kind}, source_close, source_months, staff_test, staff_open}.
--   Mỗi dòng chiều: {key, name, unset, new, renew, renew_out, hs, cmp_new, cmp_renew, cmp_renew_out, cmp_hs}; xếp theo tổng doanh số giảm dần,
--   nhóm «Chưa ghi» cuối.
-- Lỗi: HMT_BAO_CAO_KHOANG_NGAY_SAI, HMT_BAO_CAO_SO_SANH_SAI, và lỗi quyền của app.bckd_scope.
-- ---------------------------------------------------------------------------
create or replace function app.report_sales_breakdown(p_tier text, p_from date, p_to date, p_branch uuid default null, p_cmp text default 'prev')
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_branches uuid[] := app.bckd_scope(p_tier, p_branch);
  v_cf date;
  v_ct date;
begin
  -- Luật: khoảng ngày bắt buộc, ngày đến không trước ngày từ (như app.report_business).
  if p_from is null or p_to is null or p_to < p_from then
    perform app.raise_error('HMT_BAO_CAO_KHOANG_NGAY_SAI', 'Khoảng ngày không hợp lệ: ngày đến phải sau hoặc bằng ngày từ.');
  end if;
  -- Luật: chỉ hai kiểu so sánh.
  if coalesce(p_cmp, 'prev') not in ('prev', 'yoy') then
    perform app.raise_error('HMT_BAO_CAO_SO_SANH_SAI', 'Kiểu so sánh không hợp lệ: chọn kỳ trước hoặc cùng kỳ năm trước.');
  end if;
  select r.cmp_from, r.cmp_to into v_cf, v_ct from app.bckd_compare_range(p_from, p_to, coalesce(p_cmp, 'prev')) r;

  return jsonb_build_object(
    'meta', jsonb_build_object('tier', p_tier, 'from', p_from, 'to', p_to, 'cmp_from', v_cf, 'cmp_to', v_ct,
                               'as_of', (now() at time zone 'Asia/Ho_Chi_Minh')::date, 'branches', to_jsonb(v_branches)))
    || app.bckd_sale_breakdown_body(p_from, p_to, v_cf, v_ct, v_branches);
end;
$$;
revoke execute on function app.report_sales_breakdown(text, date, date, uuid, text) from public, anon;
grant execute on function app.report_sales_breakdown(text, date, date, uuid, text) to authenticated;

select set_config('hmt.migration', '', false);
