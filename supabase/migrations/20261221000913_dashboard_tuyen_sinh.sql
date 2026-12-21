-- 12.5 (thư Chat 12:50 21/12, mức CAO, mig 913): DỮ LIỆU DASHBOARD TUYỂN SINH VÀ DOANH SỐ (khung v2, HOP-THU/Dashboard-v2.html). Chỉ dữ liệu, chưa giao diện.
-- Làm gì: app.report_enrollment_dashboard(từ, đến, cơ sở, nguồn, kiểu so sánh) trả MỘT jsonb đủ số cho tab «Tuyển sinh và Doanh số»:
--   kpis (6 thẻ, kỳ này và kỳ so sánh), pace (nhịp tháng theo ngày), revenue_12m (doanh số 12 tháng Mới/Tái tục + mục tiêu),
--   funnel (đạt L4…L8, kỳ này và kỳ so sánh), test_levels (học lực khi test), loss (lý do mất khách, 3 nhóm),
--   open_stages (đang mở / im lặng quá hạn theo giai đoạn), l4_waiting (L4 theo nhóm con), detail (bảng chi tiết theo 6 chiều).
-- Nguồn số: lịch sử giai đoạn app.opportunity_stage_history (luật đã đạt của mig 910), report.sales_revenue (mig 912), app.sales_target (mig 911), app.student_test, danh mục.
-- Luật kỳ (đề xuất 12:55 gửi Chat):
--   - «Nhóm tạo trong kỳ» (cohort) = cơ hội có ngày tạo (giờ Việt Nam) trong [từ, đến]: phễu, tỉ lệ bước, L8/L1, học lực, lý do mất khách, bảng chi tiết phần cơ hội.
--   - «Đơn duyệt trong kỳ» = dòng report.sales_revenue có approved_on trong [từ, đến]: học sinh mới, doanh số, thực thu, số ngày chốt, bảng chi tiết phần tiền.
--   - Kỳ so sánh: 'prev' = kỳ liền trước cùng số ngày (kỳ bắt đầu ngày 1 của tháng → tháng trước, từ ngày 1 tới cùng số ngày); 'yoy' = lùi một năm.
-- Quyền: phân hệ mới DASHBOARD_TS, quyền Xem (qua app.save_permission_matrix): Admin (gồm Ban giám đốc) toàn hệ thống; Trưởng cơ sở cơ sở mình;
--   Tuyển sinh và ba vai trò Marketing «Của tôi» = chỉ cơ hội mình phụ trách và đơn mình là nhân sự. Hàm security definer, tự lọc theo phạm vi (không dựa RLS của người gọi).
-- Không bảng mới, không chỉ mục mới: đọc qua view và chỉ mục sẵn có (EXPLAIN ghi trong PR).
select set_config('hmt.migration', 'on', false);

-- ---------------------------------------------------------------------------
-- (1) Phân hệ quyền và tham số
-- ---------------------------------------------------------------------------
insert into app.catalog_item (catalog_code, code, name, sort_order) values
  ('PERM_MODULE', 'DASHBOARD_TS', 'Dashboard Tuyển sinh và Doanh số', 26);

-- Ngưỡng «im lặng quá hạn» theo giai đoạn (Q1 chờ Chat chốt giá trị). Đo từ lần đổi giai đoạn gần nhất (stage_changed_at, không có thì ngày tạo).
insert into app.setting_def
  (key, name, value_type, unit, min_value, max_value, value, allow_branch_override, module, legacy_ref, description)
values
  ('opp_silent_days_l1', 'Im lặng quá hạn: số ngày ở L1', 'INT', 'ngày', 1, 365, '2', true, 'TUYEN_SINH', null,
   'Cơ hội ở L1 quá chừng này ngày chưa đổi giai đoạn thì Dashboard tính là im lặng quá hạn.'),
  ('opp_silent_days_l2', 'Im lặng quá hạn: số ngày ở L2', 'INT', 'ngày', 1, 365, '3', true, 'TUYEN_SINH', null,
   'Cơ hội ở L2 quá chừng này ngày chưa đổi giai đoạn thì Dashboard tính là im lặng quá hạn.'),
  ('opp_silent_days_l4', 'Im lặng quá hạn: số ngày ở L4', 'INT', 'ngày', 1, 365, '4', true, 'TUYEN_SINH', null,
   'Cơ hội ở L4 quá chừng này ngày chưa đổi giai đoạn thì Dashboard tính là im lặng quá hạn.'),
  ('opp_silent_days_l5', 'Im lặng quá hạn: số ngày ở L5', 'INT', 'ngày', 1, 365, '3', true, 'TUYEN_SINH', null,
   'Cơ hội ở L5 quá chừng này ngày chưa đổi giai đoạn thì Dashboard tính là im lặng quá hạn.'),
  ('opp_silent_days_l6', 'Im lặng quá hạn: số ngày ở L6', 'INT', 'ngày', 1, 365, '2', true, 'TUYEN_SINH', null,
   'Cơ hội ở L6 quá chừng này ngày chưa đổi giai đoạn thì Dashboard tính là im lặng quá hạn.'),
  ('opp_silent_days_l7', 'Im lặng quá hạn: số ngày ở L7', 'INT', 'ngày', 1, 365, '5', true, 'TUYEN_SINH', null,
   'Cơ hội ở L7 quá chừng này ngày chưa đổi giai đoạn thì Dashboard tính là im lặng quá hạn.');
select set_config('hmt.migration', '', false);

select app.save_permission_matrix(
  app.permission_current_version(),
  (select jsonb_agg(jsonb_build_object('role', v.role, 'module', 'DASHBOARD_TS', 'action', 'XEM', 'scope', v.scope))
     from (values
       ('ADMIN', 'TOAN_HE_THONG'),
       ('BRANCH_MANAGER', 'CO_SO'),
       ('SALES', 'CUA_TOI'),
       -- Ba vai trò Marketing giữ cùng bộ quyền với Tuyển sinh (T1, mig 056 kiểm số ô bằng SALES).
       ('MARKETER', 'CUA_TOI'),
       ('MARKETING', 'CUA_TOI'),
       ('MARKETING_MANAGER', 'CUA_TOI')
     ) as v(role, scope)),
  'Mig 913 (12.5): Dashboard Tuyển sinh và Doanh số; Admin toàn hệ thống, Trưởng cơ sở cơ sở mình, Tuyển sinh (và Marketing) của mình.');

-- ---------------------------------------------------------------------------
-- (2) Phạm vi người xem. Ai gọi: hàm dashboard (không cấp cho ai).
-- Đầu vào: cơ sở người xem chọn (trống = mọi cơ sở được xem). Kết quả: (branch_ids lọc, owner_id lọc); trống = không lọc.
-- Luật: không có quyền DASHBOARD_TS · Xem → HMT_KHONG_CO_QUYEN.
-- Luật: phạm vi Cơ sở = các cơ sở của mình (cơ sở chính + thành viên cơ sở, app.my_branch_ids(), mig 861–865): chọn cơ sở ngoài danh sách
--   → HMT_KHONG_CO_QUYEN; để trống thì gộp mọi cơ sở của mình (không có cơ sở nào thì mảng rỗng, không thấy gì).
-- Luật: phạm vi Của tôi chỉ xem dòng mình phụ trách (cơ hội owner, đơn staff_id); cơ sở chọn thêm vẫn lọc.
-- ---------------------------------------------------------------------------
create or replace function app.dash_ts_scope(p_branch uuid, out branch_ids uuid[], out owner_id uuid)
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_scope text := app.permission_scope('DASHBOARD_TS', 'XEM');
  v_mine uuid[];
begin
  if v_scope is null then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền xem Dashboard Tuyển sinh.');
  end if;
  branch_ids := case when p_branch is not null then array[p_branch] end;
  if v_scope = 'CO_SO' then
    v_mine := (select app.my_branch_ids());
    if p_branch is not null and not (p_branch = any (v_mine)) then
      perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn chỉ xem được số liệu của cơ sở mình.');
    end if;
    branch_ids := coalesce(branch_ids, v_mine);
  elsif v_scope <> 'TOAN_HE_THONG' then
    owner_id := auth.uid();
  end if;
end;
$$;
revoke execute on function app.dash_ts_scope(uuid) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- (3) Kỳ so sánh. Đầu vào: kỳ, kiểu ('prev' | 'yoy'). Kết quả: (từ, đến) của kỳ so sánh.
-- Luật 'prev': kỳ bắt đầu ngày 1 và nằm trong một tháng → tháng trước, từ ngày 1 tới cùng số ngày (không quá ngày cuối tháng);
--   kỳ khác → kỳ liền trước cùng số ngày. Luật 'yoy': lùi đúng một năm.
-- ---------------------------------------------------------------------------
create or replace function app.dash_ts_compare_range(p_from date, p_to date, p_cmp text, out cmp_from date, out cmp_to date)
language plpgsql
immutable
set search_path = ''
as $$
declare
  v_prev_month date := (date_trunc('month', p_from) - interval '1 month')::date;
begin
  if p_cmp = 'yoy' then
    cmp_from := (p_from - interval '1 year')::date;
    cmp_to := (p_to - interval '1 year')::date;
  elsif p_from = date_trunc('month', p_from)::date and date_trunc('month', p_to) = date_trunc('month', p_from) then
    cmp_from := v_prev_month;
    cmp_to := least(v_prev_month + (p_to - p_from), (v_prev_month + interval '1 month' - interval '1 day')::date);
  else
    cmp_to := p_from - 1;
    cmp_from := cmp_to - (p_to - p_from);
  end if;
end;
$$;
revoke execute on function app.dash_ts_compare_range(date, date, text) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- (4) Hai tập nền. Không cấp cho ai; hàm dashboard gọi sau khi đã tính phạm vi.
-- app.dash_ts_cohort: cơ hội tạo trong kỳ (giờ Việt Nam), đang dùng, không phải dữ liệu mẫu, lọc cơ sở/người/nguồn.
--   Cột: đã đạt L4…L8 (luật đường chuẩn mig 910), giai đoạn và nhóm con hiện tại, bỏ qua test, khối (phiếu test đầu tiên), hình thức, ngày im lặng.
-- app.dash_ts_orders: đơn duyệt trong kỳ (report.sales_revenue), lọc cơ sở/người/nguồn (lọc nguồn thì đơn Tái tục không có nguồn nên rơi ra).
-- ---------------------------------------------------------------------------
create or replace function app.dash_ts_cohort(p_from date, p_to date, p_branches uuid[], p_owner uuid, p_source text)
returns table (opportunity_id uuid, branch_id uuid, owner_id uuid, source_code text, campaign_id uuid, study_mode_code text,
               grade_code text, created_on date, stage_code text, substage_code text, skipped_test boolean,
               reached_l4 boolean, reached_l5 boolean, reached_l6 boolean, reached_l7 boolean, reached_l8 boolean)
language sql
stable
security definer
set search_path = ''
as $$
  select o.id, o.branch_id, o.owner_id, o.source_code, o.campaign_id, o.study_mode_code,
         (select t.grade_code from app.student_test t where t.opportunity_id = o.id order by t.created_at, t.id limit 1),
         (o.created_at at time zone 'Asia/Ho_Chi_Minh')::date, o.stage_code, o.substage_code,
         coalesce(r.lvl, 0) >= 7 and o.skip_reason_code is not null, -- allow-number: hạng đường chuẩn L7
         coalesce(r.lvl, 0) >= 4, coalesce(r.lvl, 0) >= 5, coalesce(r.lvl, 0) >= 6, -- allow-number: hạng đường chuẩn L4–L6
         coalesce(r.lvl, 0) >= 7, coalesce(r.lvl, 0) >= 8 -- allow-number: hạng đường chuẩn L7–L8
    from app.opportunity o
    -- Hạng cao nhất từng đạt trên đường chuẩn: CÙNG luật với report.opportunity_reached (mig 910), đọc lịch sử của từng cơ hội qua chỉ mục
    -- opportunity_stage_history_opp_idx thay vì qua view (view gom cả bảng lịch sử trước khi lọc kỳ).
    left join lateral (
      select max(case h.to_stage when 'L4' then 4 when 'L5' then 5 when 'L6' then 6 when 'L7' then 7 when 'L8' then 8 end) as lvl -- allow-number: hạng đường chuẩn
        from app.opportunity_stage_history h
       where h.opportunity_id = o.id) r on true
   where o.record_status = 'DANG_DUNG'
     and o.created_at >= (p_from::timestamp at time zone 'Asia/Ho_Chi_Minh')
     and o.created_at < ((p_to + 1)::timestamp at time zone 'Asia/Ho_Chi_Minh')
     and not o.is_demo
     and (p_branches is null or o.branch_id = any (p_branches))
     and (p_owner is null or o.owner_id = p_owner)
     and (p_source is null or o.source_code = p_source);
$$;
revoke execute on function app.dash_ts_cohort(date, date, uuid[], uuid, text) from public, anon, authenticated;

create or replace function app.dash_ts_orders(p_from date, p_to date, p_branches uuid[], p_owner uuid, p_source text)
returns setof report.sales_revenue
language sql
stable
security definer
set search_path = ''
as $$
  select s.*
    from report.sales_revenue s
   where s.approved_on between p_from and p_to
     and (p_branches is null or s.branch_id = any (p_branches))
     and (p_owner is null or s.staff_id = p_owner)
     and (p_source is null or s.source_code = p_source);
$$;
revoke execute on function app.dash_ts_orders(date, date, uuid[], uuid, text) from public, anon, authenticated;

-- Mục tiêu (mig 911) của các tháng chạm kỳ, theo loại. Không chia theo nguồn: lọc nguồn thì trả trống (giao diện ẩn vạch mục tiêu).
create or replace function app.dash_ts_target(p_from date, p_to date, p_branches uuid[], p_owner uuid, p_source text, p_kind text)
returns bigint
language sql
stable
security definer
set search_path = ''
as $$
  select case when p_source is null then coalesce(sum(t.value), 0)::bigint end
    from app.sales_target t
   where t.target_month between date_trunc('month', p_from)::date and p_to
     and t.kind = p_kind
     and (p_branches is null or t.branch_id = any (p_branches))
     and (p_owner is null or t.user_id = p_owner);
$$;
revoke execute on function app.dash_ts_target(date, date, uuid[], uuid, text, text) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- (5) Thẻ kết quả của MỘT kỳ. Kết quả: {hs_new, hs_target, revenue, revenue_new, revenue_renew, revenue_target, paid,
--   opp_new, opp_l8, close_days_avg}.
-- Luật: học sinh mới = tổng số dòng ghi danh của đơn Mới duyệt trong kỳ (đơn hai em là hai học sinh).
-- Luật: doanh số = tổng tiền đơn đã duyệt (Mới + Tái tục, Q-69); thực thu = phiếu thu kế toán đã duyệt của chính các đơn đó.
-- Luật: L8/L1 = trong nhóm tạo trong kỳ, số đã đạt L8 trên số cơ hội.
-- Luật: số ngày chốt = ngày duyệt đơn Mới trừ ngày tạo cơ hội của đơn, trung bình một chữ số lẻ.
-- ---------------------------------------------------------------------------
create or replace function app.dash_ts_kpis(p_from date, p_to date, p_branches uuid[], p_owner uuid, p_source text)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  with ord as (select * from app.dash_ts_orders(p_from, p_to, p_branches, p_owner, p_source)),
       coh as (select * from app.dash_ts_cohort(p_from, p_to, p_branches, p_owner, p_source))
  select jsonb_build_object(
    'hs_new', (select coalesce(sum(line_count), 0) from ord where sale_kind = 'MOI'),
    'hs_target', app.dash_ts_target(p_from, p_to, p_branches, p_owner, p_source, 'HS_MOI'),
    'revenue', (select coalesce(sum(total_amount), 0) from ord),
    'revenue_new', (select coalesce(sum(total_amount), 0) from ord where sale_kind = 'MOI'),
    'revenue_renew', (select coalesce(sum(total_amount), 0) from ord where sale_kind = 'TAI_TUC'),
    'revenue_target', case when p_source is null then
        app.dash_ts_target(p_from, p_to, p_branches, p_owner, p_source, 'DS_MOI')
      + app.dash_ts_target(p_from, p_to, p_branches, p_owner, p_source, 'DS_TAI_TUC') end,
    'paid', (select coalesce(sum(paid_amount), 0) from ord),
    'opp_new', (select count(*) from coh),
    'opp_l8', (select count(*) from coh where reached_l8),
    'close_days_avg', (select round(avg(d.approved_on - (op.created_at at time zone 'Asia/Ho_Chi_Minh')::date), 1)
                         from ord d join app.sales_order so on so.id = d.order_id
                         join app.opportunity op on op.id = so.opportunity_id
                        where d.sale_kind = 'MOI'));
$$;
revoke execute on function app.dash_ts_kpis(date, date, uuid[], uuid, text) from public, anon, authenticated;

-- Số cơ hội mới 6 tháng tới tháng của p_to (đường nhỏ ở thẻ «Cơ hội mới»). Kết quả: [{month, count}] cũ trước.
create or replace function app.dash_ts_opp_6m(p_to date, p_branches uuid[], p_owner uuid, p_source text)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select jsonb_agg(jsonb_build_object('month', m.d, 'count',
           (select count(*) from app.dash_ts_cohort(m.d, (m.d + interval '1 month' - interval '1 day')::date, p_branches, p_owner, p_source)))
           order by m.d)
    from generate_series(date_trunc('month', p_to) - interval '5 months', date_trunc('month', p_to), interval '1 month') as g(t)
    cross join lateral (select g.t::date as d) m;
$$;
revoke execute on function app.dash_ts_opp_6m(date, uuid[], uuid, text) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- (6) Nhịp tháng: tháng chứa p_to. Kết quả: {month, days_in_month, as_of_day, target, current: [lũy kế ngày 1..as_of], previous: [lũy kế cả tháng trước]}.
-- Luật: học sinh mới cộng dồn theo ngày duyệt đơn Mới; mục tiêu HS_MOI của tháng (giao diện chia đều theo ngày).
-- ---------------------------------------------------------------------------
create or replace function app.dash_ts_pace(p_to date, p_branches uuid[], p_owner uuid, p_source text)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  with mo as (select date_trunc('month', p_to)::date as m0, (date_trunc('month', p_to) - interval '1 month')::date as m1),
       cur as (select d.approved_on, d.line_count from mo, app.dash_ts_orders(mo.m0, p_to, p_branches, p_owner, p_source) d where d.sale_kind = 'MOI'),
       prv as (select d.approved_on, d.line_count from mo, app.dash_ts_orders(mo.m1, mo.m0 - 1, p_branches, p_owner, p_source) d where d.sale_kind = 'MOI')
  select jsonb_build_object(
    'month', mo.m0,
    'days_in_month', ((mo.m0 + interval '1 month')::date - mo.m0),
    'as_of_day', extract(day from p_to)::int,
    'target', app.dash_ts_target(mo.m0, p_to, p_branches, p_owner, p_source, 'HS_MOI'),
    'current', (select jsonb_agg((select coalesce(sum(c.line_count), 0) from cur c where c.approved_on <= day) order by day)
                  from generate_series(mo.m0, p_to, interval '1 day') as g(t), lateral (select g.t::date as day) x),
    'previous', (select jsonb_agg((select coalesce(sum(c.line_count), 0) from prv c where c.approved_on <= day) order by day)
                   from generate_series(mo.m1, mo.m0 - 1, interval '1 day') as g(t), lateral (select g.t::date as day) x))
    from mo;
$$;
revoke execute on function app.dash_ts_pace(date, uuid[], uuid, text) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- (7) Doanh số 12 tháng tới tháng của p_to. Kết quả: [{month, new, renew, target}] cũ trước; target = DS_MOI + DS_TAI_TUC của tháng.
-- ---------------------------------------------------------------------------
create or replace function app.dash_ts_revenue_12m(p_to date, p_branches uuid[], p_owner uuid, p_source text)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  with mo as (select g.t::date as m0 from generate_series(date_trunc('month', p_to) - interval '11 months', date_trunc('month', p_to), interval '1 month') as g(t)),
       ord as (select * from app.dash_ts_orders((date_trunc('month', p_to) - interval '11 months')::date, (date_trunc('month', p_to) + interval '1 month' - interval '1 day')::date,
                                                p_branches, p_owner, p_source))
  select jsonb_agg(jsonb_build_object(
           'month', mo.m0,
           'new', (select coalesce(sum(o.total_amount), 0) from ord o where o.sale_kind = 'MOI' and date_trunc('month', o.approved_on) = mo.m0),
           'renew', (select coalesce(sum(o.total_amount), 0) from ord o where o.sale_kind = 'TAI_TUC' and date_trunc('month', o.approved_on) = mo.m0),
           'target', case when p_source is null then
               app.dash_ts_target(mo.m0, mo.m0, p_branches, p_owner, p_source, 'DS_MOI')
             + app.dash_ts_target(mo.m0, mo.m0, p_branches, p_owner, p_source, 'DS_TAI_TUC') end)
         order by mo.m0)
    from mo;
$$;
revoke execute on function app.dash_ts_revenue_12m(date, uuid[], uuid, text) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- (8) Phễu của MỘT kỳ (nhóm tạo trong kỳ). Kết quả: {l1, l4, l5, l6, l7, l8, skipped_test}.
-- Luật đường chuẩn mig 910: đã đạt Lk = từng ở Lk hoặc sau Lk; L2, L3 là nhánh rơi. Bỏ qua test = đạt L7 có lý do bỏ qua test.
-- ---------------------------------------------------------------------------
create or replace function app.dash_ts_funnel(p_from date, p_to date, p_branches uuid[], p_owner uuid, p_source text)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select jsonb_build_object('l1', count(*), 'l4', count(*) filter (where reached_l4), 'l5', count(*) filter (where reached_l5),
                            'l6', count(*) filter (where reached_l6), 'l7', count(*) filter (where reached_l7),
                            'l8', count(*) filter (where reached_l8), 'skipped_test', count(*) filter (where skipped_test))
    from app.dash_ts_cohort(p_from, p_to, p_branches, p_owner, p_source);
$$;
revoke execute on function app.dash_ts_funnel(date, date, uuid[], uuid, text) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- (9) Học lực khi test: nhóm tạo trong kỳ đã đạt L6, theo nhóm con xếp loại học lực GẦN NHẤT trong lịch sử giai đoạn (mig 910).
-- Luật: chỉ các nhóm con xếp loại L6C–L6G (L6A chưa có kết quả, L6B chưa phân loại thì không tính). Kết quả: [{code, name, count}] theo thứ tự danh mục.
-- ---------------------------------------------------------------------------
create or replace function app.dash_ts_test_levels(p_from date, p_to date, p_branches uuid[], p_owner uuid, p_source text)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  with lv as (
    select (select h.to_substage from app.opportunity_stage_history h
             where h.opportunity_id = c.opportunity_id and h.to_substage ~ '^L6[C-G]$'
             order by h.changed_at desc, h.id desc limit 1) as code
      from app.dash_ts_cohort(p_from, p_to, p_branches, p_owner, p_source) c
     where c.reached_l6)
  select coalesce(jsonb_agg(jsonb_build_object('code', i.code, 'name', i.name,
                                               'count', (select count(*) from lv where lv.code = i.code))
                            order by i.sort_order, i.code), '[]'::jsonb)
    from app.catalog_item i
   where i.catalog_code = 'OPP_SUBSTAGE' and i.code ~ '^L6[C-G]$';
$$;
revoke execute on function app.dash_ts_test_levels(date, date, uuid[], uuid, text) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- (10) Lý do mất khách, ba nhóm (nhóm tạo trong kỳ). Kết quả: {no_need, test_cancel, hesitate}: mỗi nhóm [{code, name, count}] nhiều trước.
-- Luật «Không có nhu cầu»: cơ hội đang ở L3, theo nhóm con.
-- Luật «Huỷ buổi test»: đếm LƯỢT phiếu test Đã huỷ của nhóm, theo lý do huỷ (danh mục Lý do huỷ test) (Q4 chờ Chat).
-- Luật «Do dự sau tư vấn»: cơ hội đang dừng ở L7, nhóm con L7D–L7L (cân nhắc, cần trao đổi) (Q3 chờ Chat).
-- ---------------------------------------------------------------------------
create or replace function app.dash_ts_loss(p_from date, p_to date, p_branches uuid[], p_owner uuid, p_source text)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  with coh as (select * from app.dash_ts_cohort(p_from, p_to, p_branches, p_owner, p_source)),
       grp as (
         select 'no_need' as g, 'OPP_SUBSTAGE' as cat, c.substage_code as code from coh c where c.stage_code = 'L3' and c.substage_code is not null
         union all
         select 'test_cancel', 'TEST_CANCEL_REASON', t.cancel_reason_code
           from app.student_test t join coh c on c.opportunity_id = t.opportunity_id
          where t.status_code = 'CANCELLED' and t.cancel_reason_code is not null
         union all
         select 'hesitate', 'OPP_SUBSTAGE', c.substage_code from coh c where c.stage_code = 'L7' and c.substage_code ~ '^L7[D-L]$'),
       cnt as (select g, cat, code, count(*) as n from grp group by g, cat, code)
  select jsonb_build_object(
    'no_need', coalesce((select jsonb_agg(jsonb_build_object('code', c.code, 'name', i.name, 'count', c.n) order by c.n desc, i.sort_order)
                           from cnt c join app.catalog_item i on i.catalog_code = c.cat and i.code = c.code where c.g = 'no_need'), '[]'::jsonb),
    'test_cancel', coalesce((select jsonb_agg(jsonb_build_object('code', c.code, 'name', i.name, 'count', c.n) order by c.n desc, i.sort_order)
                               from cnt c join app.catalog_item i on i.catalog_code = c.cat and i.code = c.code where c.g = 'test_cancel'), '[]'::jsonb),
    'hesitate', coalesce((select jsonb_agg(jsonb_build_object('code', c.code, 'name', i.name, 'count', c.n) order by c.n desc, i.sort_order)
                            from cnt c join app.catalog_item i on i.catalog_code = c.cat and i.code = c.code where c.g = 'hesitate'), '[]'::jsonb));
$$;
revoke execute on function app.dash_ts_loss(date, date, uuid[], uuid, text) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- (11) Cơ hội đang mở (không theo kỳ, Q2 chờ Chat): HIỆN ở L1, L2, L4, L5, L6, L7, lọc cơ sở/người/nguồn.
-- Luật im lặng quá hạn: số ngày từ lần đổi giai đoạn gần nhất (không có thì ngày tạo) tới hôm nay (giờ Việt Nam) LỚN HƠN ngưỡng
--   opp_silent_days_l<k> của cơ sở của cơ hội.
-- Kết quả: {stages: [{stage, name, open, silent}], l4_waiting: [{code, name, count}]}.
-- ---------------------------------------------------------------------------
create or replace function app.dash_ts_open(p_branches uuid[], p_owner uuid, p_source text)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  with th as (
    select b.id as branch_id, s.stage, app.get_setting_int('opp_silent_days_' || lower(s.stage), b.id) as days
      from app.branch b cross join (values ('L1'), ('L2'), ('L4'), ('L5'), ('L6'), ('L7')) as s(stage)),
       op as (
    select o.stage_code, o.substage_code,
           (now() at time zone 'Asia/Ho_Chi_Minh')::date - (coalesce(o.stage_changed_at, o.created_at) at time zone 'Asia/Ho_Chi_Minh')::date > th.days as silent
      from app.opportunity o
      join th on th.branch_id = o.branch_id and th.stage = o.stage_code
     where o.record_status = 'DANG_DUNG' and not o.is_demo
       and (p_branches is null or o.branch_id = any (p_branches))
       and (p_owner is null or o.owner_id = p_owner)
       and (p_source is null or o.source_code = p_source))
  select jsonb_build_object(
    'stages', (select jsonb_agg(jsonb_build_object('stage', i.code, 'name', i.name,
                                                   'open', (select count(*) from op where op.stage_code = i.code and not op.silent),
                                                   'silent', (select count(*) from op where op.stage_code = i.code and op.silent))
                                order by i.sort_order)
                 from app.catalog_item i where i.catalog_code = 'OPP_STAGE' and i.code in ('L1', 'L2', 'L4', 'L5', 'L6', 'L7')),
    'l4_waiting', (select coalesce(jsonb_agg(jsonb_build_object('code', i.code, 'name', i.name,
                                                                'count', (select count(*) from op where op.stage_code = 'L4' and op.substage_code = i.code))
                                             order by i.sort_order), '[]'::jsonb)
                     from app.catalog_item i where i.catalog_code = 'OPP_SUBSTAGE' and i.is_active and i.code ~ '^L4[A-Z]$'));
$$;
revoke execute on function app.dash_ts_open(uuid[], uuid, text) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- (12) Bảng chi tiết theo MỘT chiều: 'owner' (tư vấn viên), 'source', 'campaign', 'branch', 'grade', 'mode'.
-- Cột cơ hội (nhóm tạo trong kỳ): l1, l4, l5, l6, l7, l8. Cột tiền (đơn duyệt trong kỳ): hs_new, orders_new, revenue_new, revenue_renew, discount_new.
-- Luật: chiều Khối của cơ hội lấy khối phiếu test đầu tiên (không có → khoá trống, «Chưa rõ»); của đơn lấy khối dòng ghi danh đầu (mig 912) (Q6 chờ Chat).
-- Luật: chiều Chiến dịch không có doanh số tái tục (đơn tái tục không có chiến dịch). Mục tiêu HS chỉ ở chiều tư vấn viên.
-- Kết quả: [{key, name, ...số}] theo tên.
-- ---------------------------------------------------------------------------
create or replace function app.dash_ts_detail(p_from date, p_to date, p_branches uuid[], p_owner uuid, p_source text, p_dim text)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  with c as (
    select case p_dim when 'owner' then x.owner_id::text when 'source' then x.source_code when 'campaign' then x.campaign_id::text
                      when 'branch' then x.branch_id::text when 'grade' then x.grade_code when 'mode' then x.study_mode_code end as k, x.*
      from app.dash_ts_cohort(p_from, p_to, p_branches, p_owner, p_source) x),
       d as (
    select case p_dim when 'owner' then x.staff_id::text when 'source' then x.source_code when 'campaign' then x.campaign_id::text
                      when 'branch' then x.branch_id::text when 'grade' then x.grade_code when 'mode' then x.delivery_mode_code end as k, x.*
      from app.dash_ts_orders(p_from, p_to, p_branches, p_owner, p_source) x),
       ca as (select k, count(*) as l1, count(*) filter (where reached_l4) as l4, count(*) filter (where reached_l5) as l5,
                     count(*) filter (where reached_l6) as l6, count(*) filter (where reached_l7) as l7, count(*) filter (where reached_l8) as l8
                from c group by k),
       da as (select k, coalesce(sum(line_count) filter (where sale_kind = 'MOI'), 0) as hs_new,
                     count(*) filter (where sale_kind = 'MOI') as orders_new,
                     coalesce(sum(total_amount) filter (where sale_kind = 'MOI'), 0) as revenue_new,
                     coalesce(sum(total_amount) filter (where sale_kind = 'TAI_TUC'), 0) as revenue_renew,
                     coalesce(sum(discount_amount) filter (where sale_kind = 'MOI'), 0) as discount_new
                from d group by k),
       ta as (select t.user_id::text as k, sum(t.value) as hs_target
                from app.sales_target t
               where p_dim = 'owner' and p_source is null and t.kind = 'HS_MOI'
                 and t.target_month between date_trunc('month', p_from)::date and p_to
                 and (p_branches is null or t.branch_id = any (p_branches))
                 and (p_owner is null or t.user_id = p_owner)
               group by t.user_id)
  select coalesce(jsonb_agg(r order by r ->> 'name'), '[]'::jsonb)
    from (
      select jsonb_build_object(
        'key', x.k,
        'name', case p_dim
                  when 'owner' then (select u.display_name from app.user_account u where u.id::text = x.k)
                  when 'source' then (select i.name from app.catalog_item i where i.catalog_code = 'SOURCE' and i.code = x.k)
                  when 'campaign' then (select m.name from app.campaign m where m.id::text = x.k)
                  when 'branch' then (select b.name from app.branch b where b.id::text = x.k)
                  when 'grade' then (select i.name from app.catalog_item i where i.catalog_code = 'GRADE' and i.code = x.k)
                  when 'mode' then (select i.name from app.catalog_item i where i.catalog_code = 'STUDY_MODE' and i.code = x.k) end,
        'l1', coalesce(ca.l1, 0), 'l4', coalesce(ca.l4, 0), 'l5', coalesce(ca.l5, 0), 'l6', coalesce(ca.l6, 0),
        'l7', coalesce(ca.l7, 0), 'l8', coalesce(ca.l8, 0),
        'hs_new', coalesce(da.hs_new, 0), 'orders_new', coalesce(da.orders_new, 0), 'revenue_new', coalesce(da.revenue_new, 0),
        'revenue_renew', case when p_dim <> 'campaign' then coalesce(da.revenue_renew, 0) end,
        'discount_new', coalesce(da.discount_new, 0),
        'hs_target', case when p_dim = 'owner' and p_source is null then coalesce(ta.hs_target, 0) end) as r
        from (select k from ca union select k from da) x
        left join ca on ca.k is not distinct from x.k
        left join da on da.k is not distinct from x.k
        left join ta on ta.k = x.k) s;
$$;
revoke execute on function app.dash_ts_detail(date, date, uuid[], uuid, text, text) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- (13) app.report_enrollment_dashboard(từ, đến, cơ sở, nguồn, kiểu so sánh) -> jsonb. Hàm giao diện gọi.
-- Ai gọi: người có quyền DASHBOARD_TS · Xem (phạm vi theo (2)).
-- Đầu vào: khoảng ngày giờ Việt Nam (bắt buộc, đến ≥ từ); cơ sở (trống = mọi cơ sở được xem); nguồn (mã danh mục SOURCE, trống = mọi nguồn);
--   kiểu so sánh 'prev' (mặc định) hoặc 'yoy'.
-- Kết quả: {period:{from,to,cmp_from,cmp_to}, kpis:{current, compare, opp_6m}, pace, revenue_12m, funnel:{current, compare}, test_levels, loss,
--   open_stages, l4_waiting, detail:{owner, source, campaign, branch, grade, mode}}.
-- Lỗi: HMT_KHONG_CO_QUYEN; HMT_BAO_CAO_KHOANG_NGAY_SAI (khoảng ngày sai); HMT_DASHBOARD_SO_SANH_SAI (kiểu so sánh lạ).
-- ---------------------------------------------------------------------------
create or replace function app.report_enrollment_dashboard(p_from date, p_to date, p_branch uuid default null, p_source text default null,
                                                           p_cmp text default 'prev')
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_branches uuid[];
  v_owner uuid;
  v_cf date;
  v_ct date;
  v_src text := nullif(p_source, '');
  v_open jsonb;
begin
  select s.branch_ids, s.owner_id into v_branches, v_owner from app.dash_ts_scope(p_branch) s;
  -- Luật: khoảng ngày bắt buộc, ngày đến không trước ngày từ.
  if p_from is null or p_to is null or p_to < p_from then
    perform app.raise_error('HMT_BAO_CAO_KHOANG_NGAY_SAI', 'Khoảng ngày không hợp lệ: ngày đến phải sau hoặc bằng ngày từ.');
  end if;
  -- Luật: chỉ hai kiểu so sánh.
  if coalesce(p_cmp, 'prev') not in ('prev', 'yoy') then
    perform app.raise_error('HMT_DASHBOARD_SO_SANH_SAI', 'Kiểu so sánh không hợp lệ: chọn kỳ trước hoặc cùng kỳ năm trước.');
  end if;
  select r.cmp_from, r.cmp_to into v_cf, v_ct from app.dash_ts_compare_range(p_from, p_to, coalesce(p_cmp, 'prev')) r;
  v_open := app.dash_ts_open(v_branches, v_owner, v_src);

  return jsonb_build_object(
    'period', jsonb_build_object('from', p_from, 'to', p_to, 'cmp_from', v_cf, 'cmp_to', v_ct),
    'kpis', jsonb_build_object('current', app.dash_ts_kpis(p_from, p_to, v_branches, v_owner, v_src),
                               'compare', app.dash_ts_kpis(v_cf, v_ct, v_branches, v_owner, v_src),
                               'opp_6m', app.dash_ts_opp_6m(p_to, v_branches, v_owner, v_src)),
    'pace', app.dash_ts_pace(p_to, v_branches, v_owner, v_src),
    'revenue_12m', app.dash_ts_revenue_12m(p_to, v_branches, v_owner, v_src),
    'funnel', jsonb_build_object('current', app.dash_ts_funnel(p_from, p_to, v_branches, v_owner, v_src),
                                 'compare', app.dash_ts_funnel(v_cf, v_ct, v_branches, v_owner, v_src)),
    'test_levels', app.dash_ts_test_levels(p_from, p_to, v_branches, v_owner, v_src),
    'loss', app.dash_ts_loss(p_from, p_to, v_branches, v_owner, v_src),
    'open_stages', v_open -> 'stages',
    'l4_waiting', v_open -> 'l4_waiting',
    'detail', (select jsonb_object_agg(dim, app.dash_ts_detail(p_from, p_to, v_branches, v_owner, v_src, dim))
                 from unnest(array['owner', 'source', 'campaign', 'branch', 'grade', 'mode']) as dim));
end;
$$;
revoke execute on function app.report_enrollment_dashboard(date, date, uuid, text, text) from public, anon;
grant execute on function app.report_enrollment_dashboard(date, date, uuid, text, text) to authenticated;
