-- Migration 921 (Code B, việc 14.2 phần sau, Chat 20:32 21/12): Báo cáo Khối Kinh doanh, Tầng 1 theo cơ sở.
-- Luật anh Trường: ở Tổng quan công ty mỗi chỉ số phải so được giữa các cơ sở. Mig 917/918 chỉ trả các chuỗi theo tháng/tuần và lý do mất
-- cộng chung, nên migration này thêm vào by_branch[] của app.report_business('T1', …):
--   KET_QUA · M01_DOANH_SO: months12 (doanh số 12 tháng theo cơ sở), target_new, target_renew (mục tiêu DS mới, DS tái tục, Q-70), new_cmp,
--     renew_cmp (kỳ so sánh); M01.parts_target {new, renew}, M01.parts_cmp {new, renew} cho dải KPI.
--   TUYEN_SINH · M08_CO_HOI_MAT: reasons {mã lý do: số} theo cơ sở; M08.reason_names {mã: tên trong danh mục}.
--   TAI_TUC · M10_TAI_TUC: series (tỉ lệ tái tục 12 tháng theo cơ sở).
--   LOP · M13_DANG_HOC: series (học sinh đang học cuối mỗi tháng, 12 tháng); M15_CHUYEN_CAN: series (12 tuần);
--     M17_LOP_CAN_CHU_Y mới: số lớp chạm ít nhất một ngưỡng xấu, cùng luật bảng lớp Tầng 2 (report_class_table, mig 918).
-- Mỗi phần tính MỘT lần cho mọi cơ sở (gom nhóm theo cơ sở), không gọi theo từng cơ sở; riêng chuyên cần gần đây của M17 đọc cửa sổ
--   bc_attend_window_days theo từng cơ sở (tham số ghi đè theo cơ sở) nên gọi bckd_e_attend một lần mỗi cơ sở (số cơ sở nhỏ, không theo dòng).
-- Không đổi bảng, quyền, tham số. Chỉ định nghĩa lại app.report_business (chép bản mig 917, thêm một bước gọi app.bckd_t1_enrich).
-- Hàm con security definer, không cấp cho ai (gọi qua report_business đã kiểm quyền bằng app.bckd_scope).

-- ---------------------------------------------------------------------------
-- (1) Gắn thêm trường vào từng phần tử by_branch[] của một chỉ số theo branch_id. p_extra: {"<branch_id>": {…}}.
-- ---------------------------------------------------------------------------
create or replace function app.bckd_t1_attach(p_metric jsonb, p_extra jsonb)
returns jsonb
language sql
immutable
set search_path = ''
as $$
  select case when p_metric is null or jsonb_typeof(p_metric -> 'by_branch') <> 'array' then p_metric
              else p_metric || jsonb_build_object('by_branch', coalesce((
                     select jsonb_agg(x.e || coalesce(p_extra -> (x.e ->> 'branch_id'), '{}'::jsonb) order by x.ord)
                       from jsonb_array_elements(p_metric -> 'by_branch') with ordinality as x(e, ord)), '[]'::jsonb)) end;
$$;
revoke execute on function app.bckd_t1_attach(jsonb, jsonb) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- (2) Kết quả theo cơ sở: doanh số 12 tháng (như app.bckd_revenue_12m của mig 917 nhưng gom theo cơ sở), mục tiêu DS mới / DS tái tục
--   (app.sales_target, Q-70) và DS mới / DS tái tục của kỳ so sánh. DS tái tục = TAI_TUC + TAI_TUC_NGOAI (như phần «renew» + «renew_out»).
-- Kết quả: {"<branch_id>": {months12: [{month, new, renew, renew_out, target}], target_new, target_renew, new_cmp, renew_cmp},
--           "TONG": {target_new, target_renew, new_cmp, renew_cmp}}.
-- ---------------------------------------------------------------------------
create or replace function app.bckd_t1_ket_qua(p_from date, p_to date, p_cf date, p_ct date, p_branches uuid[])
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  with w as (select (date_trunc('month', p_to) - interval '11 months')::date as a, -- allow-number: đường 12 tháng (concept mục 6)
                    (date_trunc('month', p_to) + interval '1 month' - interval '1 day')::date as z),
       mo as (select g.t::date as m from w, generate_series(w.a, w.z, interval '1 month') as g(t)),
       o as (select o.branch_id, date_trunc('month', o.event_on)::date as m,
                    sum(o.sign * o.total_amount) filter (where o.sale_kind = 'MOI') as nw,
                    sum(o.sign * o.total_amount) filter (where o.sale_kind = 'TAI_TUC') as rn,
                    sum(o.sign * o.total_amount) filter (where o.sale_kind = 'TAI_TUC_NGOAI') as ro
               from w cross join lateral app.bckd_orders(w.a, w.z, p_branches) o
              group by o.branch_id, date_trunc('month', o.event_on)),
       tg as (select t.branch_id, t.target_month as m, sum(t.value) filter (where t.kind in ('DS_MOI', 'DS_TAI_TUC')) as v
                from w join app.sales_target t on t.target_month between w.a and w.z
               where t.branch_id = any (p_branches)
               group by t.branch_id, t.target_month),
       s12 as (select b.id, jsonb_agg(jsonb_build_object('month', mo.m, 'new', coalesce(o.nw, 0), 'renew', coalesce(o.rn, 0),
                                                        'renew_out', coalesce(o.ro, 0), 'target', nullif(coalesce(tg.v, 0), 0)) order by mo.m) as j
                 from unnest(p_branches) as b(id)
                 cross join mo
                 left join o on o.branch_id = b.id and o.m = mo.m
                 left join tg on tg.branch_id = b.id and tg.m = mo.m
                group by b.id),
       t as (select * from app.bckd_targets(p_from, p_to, p_branches)),
       c as (select * from app.bckd_kq_raw(p_cf, p_ct, p_branches))
  select coalesce(jsonb_object_agg(s.id::text, jsonb_build_object(
           'months12', s.j, 'target_new', nullif(t.ds_moi, 0), 'target_renew', nullif(t.ds_tai_tuc, 0),
           'new_cmp', coalesce(c.rev_new, 0), 'renew_cmp', coalesce(c.rev_renew, 0) + coalesce(c.rev_out, 0))), '{}'::jsonb)
         || jsonb_build_object('TONG', jsonb_build_object(
           'target_new', (select nullif(sum(t2.ds_moi), 0) from t t2), 'target_renew', (select nullif(sum(t2.ds_tai_tuc), 0) from t t2),
           'new_cmp', (select coalesce(sum(c2.rev_new), 0) from c c2),
           'renew_cmp', (select coalesce(sum(coalesce(c2.rev_renew, 0) + coalesce(c2.rev_out, 0)), 0) from c c2)))
    from s12 s
    left join t on t.branch_id = s.id
    left join c on c.branch_id = s.id;
$$;
revoke execute on function app.bckd_t1_ket_qua(date, date, date, date, uuid[]) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- (3) Cơ hội mất theo lý do và cơ sở (cùng tập cơ hội của M08, app.bckd_losses mig 917). Lý do không ghi mã thì khoá '' (giao diện gộp vào
--   «Lý do khác»). Tên lý do lấy từ danh mục (catalog_code của dòng mất), không viết chữ trong code.
-- Kết quả: {"<branch_id>": {reasons: {mã: số}}, "NAMES": {mã: tên}}.
-- ---------------------------------------------------------------------------
create or replace function app.bckd_t1_losses(p_from date, p_to date, p_branches uuid[], p_skip_imported boolean)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  with lo as materialized (select l.branch_id, l.catalog_code, coalesce(l.code, '') as code
                             from app.bckd_losses(p_from, p_to, p_branches, p_skip_imported) l),
       r as (select x.branch_id, jsonb_object_agg(x.code, x.n) as j
               from (select lo.branch_id, lo.code, count(*) as n from lo group by lo.branch_id, lo.code) x
              group by x.branch_id)
  select coalesce((select jsonb_object_agg(r.branch_id::text, jsonb_build_object('reasons', r.j)) from r), '{}'::jsonb)
         || jsonb_build_object('NAMES', coalesce((
              select jsonb_object_agg(n.code, n.name)
                from (select distinct on (lo.code) lo.code, i.name
                        from lo join app.catalog_item i on i.catalog_code = lo.catalog_code and i.code = lo.code
                       order by lo.code) n), '{}'::jsonb));
$$;
revoke execute on function app.bckd_t1_losses(date, date, uuid[], boolean) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- (4) Tỉ lệ tái tục 12 tháng theo cơ sở (như chuỗi của M10 mig 918, lấy dòng từng cơ sở thay dòng tổng). Mỗi tháng một lần gọi
--   app.bckd_e_renew cho mọi cơ sở (12 lần, như mig 918), không theo cơ sở.
-- Kết quả: {"<branch_id>": {series: [{month, value, n}]}}.
-- ---------------------------------------------------------------------------
create or replace function app.bckd_t1_renew_series(p_to date, p_branches uuid[])
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  with mo as (select * from app.bckd_e_months(p_to, 12)), -- allow-number: đường 12 tháng (concept mục 6)
       r as (select mo.k, mo.m, x.branch_id, x.chot, x.lost
               from mo cross join lateral app.bckd_e_renew(p_branches, mo.m, (mo.m + interval '1 month - 1 day')::date) x
              where x.branch_id is not null)
  select coalesce(jsonb_object_agg(b.id::text, jsonb_build_object('series', (
           select jsonb_agg(jsonb_build_object('month', mo.m, 'value', app.bckd_pct(r.chot, r.chot + r.lost), 'n', coalesce(r.chot + r.lost, 0))
                            order by mo.k)
             from mo left join r on r.k = mo.k and r.branch_id = b.id))), '{}'::jsonb)
    from unnest(p_branches) as b(id);
$$;
revoke execute on function app.bckd_t1_renew_series(date, uuid[]) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- (5) Học sinh đang học cuối mỗi tháng (12 tháng) và chuyên cần 12 tuần theo cơ sở (như chuỗi của M13, M15 mig 918).
--   Học sinh đang học: MỘT lần gọi app.bckd_e_active với 12 ngày cuối tháng (tháng đang chạy lấy hôm nay). Chuyên cần: MỘT lần gọi
--   app.bckd_e_attend cho 12 tuần, gom theo cơ sở và tuần.
-- Kết quả: {"<branch_id>": {active: [{month, value}], attend: [{week, value, n}]}}.
-- ---------------------------------------------------------------------------
create or replace function app.bckd_t1_lop_series(p_to date, p_branches uuid[])
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  with td as (select (now() at time zone 'Asia/Ho_Chi_Minh')::date as d),
       mo as (select m.k, m.m, least((m.m + interval '1 month - 1 day')::date, td.d) as d
                from app.bckd_e_months(p_to, 12) m, td), -- allow-number: đường 12 tháng (concept mục 6)
       ac as (select a.branch_id, a.d, count(distinct a.student_id) as n
                from app.bckd_e_active(p_branches, (select array_agg(mo.d) from mo)) a
               group by a.branch_id, a.d),
       wk as (select g.w::date as w
                from generate_series(date_trunc('week', p_to) - interval '11 weeks', date_trunc('week', p_to), interval '1 week') as g(w)), -- allow-number: đường 12 tuần (concept mục 6)
       aw as (select a.branch_id, a.week, sum(a.present) as p, sum(a.marked) as m
                from app.bckd_e_attend(p_branches, (date_trunc('week', p_to) - interval '11 weeks')::date, p_to) a -- allow-number: đường 12 tuần
               group by a.branch_id, a.week)
  select coalesce(jsonb_object_agg(b.id::text, jsonb_build_object(
           'active', (select jsonb_agg(jsonb_build_object('month', mo.m, 'value', coalesce(ac.n, 0)) order by mo.k)
                        from mo left join ac on ac.branch_id = b.id and ac.d = mo.d),
           'attend', (select jsonb_agg(jsonb_build_object('week', wk.w, 'value', app.bckd_pct(aw.p, aw.m), 'n', coalesce(aw.m, 0)) order by wk.w)
                        from wk left join aw on aw.branch_id = b.id and aw.week = wk.w))), '{}'::jsonb)
    from unnest(p_branches) as b(id);
$$;
revoke execute on function app.bckd_t1_lop_series(date, uuid[]) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- (6) M17_LOP_CAN_CHU_Y: số lớp đang chạy chạm ít nhất một ngưỡng xấu, theo cơ sở. Cùng luật bảng lớp Tầng 2 (app.report_class_table, mig 918):
--   lớp nhóm ở mức lấp đầy VANG; chuyên cần trong bc_attend_window_days gần nhất ở trạng thái XAU (bc_attend_good_pct / bc_attend_bad_pct);
--   tái tục của phiếu kết thúc trong bc_potential_months tháng gần nhất ở trạng thái XAU (bc_renew_good_pct / bc_renew_bad_pct, đủ mẫu).
--   Ngưỡng đọc theo từng cơ sở (tham số ghi đè). Lớp: Đã duyệt, không phải lớp mẫu.
-- Kết quả (khuôn chung): value = tổng lớp cần chú ý, n = tổng lớp; by_branch [{branch_id, value, total, fill_bad, attend_bad, renew_bad}].
-- ---------------------------------------------------------------------------
create or replace function app.bckd_t1_m17(p_branches uuid[])
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  with td as (select (now() at time zone 'Asia/Ho_Chi_Minh')::date as d),
       cls as (select c.id, c.branch_id from app.class c
                where c.branch_id = any (p_branches) and c.status_code = 'DA_DUYET' and not c.is_demo),
       fill as (select f.class_id, f.bucket from td cross join lateral app.bckd_e_fill(p_branches, td.d) f),
       -- Cửa sổ chuyên cần theo từng cơ sở: một lần gọi mỗi cơ sở (không theo lớp).
       att as (select a.class_id, app.bckd_pct(sum(a.present), sum(a.marked)) as pct
                 from td cross join unnest(p_branches) as b(id)
                 cross join lateral app.bckd_e_attend(array[b.id], td.d - app.get_setting_int('bc_attend_window_days', b.id)::integer, td.d) a
                group by a.class_id),
       rn as (select t.class_id, app.bckd_pct(count(*) filter (where t.outcome = 'CHOT'), count(*)) as pct, count(*) as n
                from td cross join lateral app.bckd_e_tickets(p_branches) t
               where t.outcome in ('CHOT', 'MAT', 'QUA_HAN')
                 and t.end_date between (td.d - make_interval(months => app.get_setting_int('bc_potential_months', t.branch_id)::integer))::date and td.d
               group by t.class_id),
       r as (select c.branch_id,
                    coalesce(f.bucket = 'VANG', false) as fill_bad,
                    coalesce(app.bckd_rate_status(att.pct, null::integer, app.get_setting_int('bc_attend_good_pct', c.branch_id),
                                                  app.get_setting_int('bc_attend_bad_pct', c.branch_id), true, c.branch_id) = 'XAU', false) as attend_bad,
                    coalesce(app.bckd_rate_status(rn.pct, rn.n::integer, app.get_setting_int('bc_renew_good_pct', c.branch_id),
                                                  app.get_setting_int('bc_renew_bad_pct', c.branch_id), true, c.branch_id) = 'XAU', false) as renew_bad
               from cls c
               left join fill f on f.class_id = c.id
               left join att on att.class_id = c.id
               left join rn on rn.class_id = c.id),
       g as (select b.id as branch_id, count(r.branch_id) as total,
                    count(r.branch_id) filter (where r.fill_bad or r.attend_bad or r.renew_bad) as bad,
                    count(r.branch_id) filter (where r.fill_bad) as fill_bad, count(r.branch_id) filter (where r.attend_bad) as attend_bad,
                    count(r.branch_id) filter (where r.renew_bad) as renew_bad
               from unnest(p_branches) with ordinality as b(id, ord)
               left join r on r.branch_id = b.id
              group by b.id, b.ord)
  select app.bckd_e_pack('T1', (select coalesce(sum(g.bad), 0) from g), null, (select coalesce(sum(g.total), 0) from g)::bigint, null,
           (select jsonb_agg(jsonb_build_object('branch_id', g.branch_id, 'value', g.bad, 'total', g.total, 'fill_bad', g.fill_bad,
                                                'attend_bad', g.attend_bad, 'renew_bad', g.renew_bad)
                             order by array_position(p_branches, g.branch_id)) from g),
           null, null, null);
$$;
revoke execute on function app.bckd_t1_m17(uuid[]) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- (7) Bước gắn số theo cơ sở cho một phần của Tầng 1 (report_business gọi sau khi có kết quả 917/918).
-- ---------------------------------------------------------------------------
create or replace function app.bckd_t1_enrich(p_section text, p_res jsonb, p_from date, p_to date, p_cf date, p_ct date,
                                              p_branches uuid[], p_skip_imported boolean)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_x jsonb;
  v_res jsonb := p_res;
begin
  if p_section = 'KET_QUA' then
    v_x := app.bckd_t1_ket_qua(p_from, p_to, p_cf, p_ct, p_branches);
    v_res := jsonb_set(v_res, '{M01_DOANH_SO}', app.bckd_t1_attach(v_res -> 'M01_DOANH_SO', v_x - 'TONG')
             || jsonb_build_object('parts_target', jsonb_build_object('new', v_x -> 'TONG' -> 'target_new', 'renew', v_x -> 'TONG' -> 'target_renew'),
                                   'parts_cmp', jsonb_build_object('new', v_x -> 'TONG' -> 'new_cmp', 'renew', v_x -> 'TONG' -> 'renew_cmp')));
  elsif p_section = 'TUYEN_SINH' then
    v_x := app.bckd_t1_losses(p_from, p_to, p_branches, p_skip_imported);
    v_res := jsonb_set(v_res, '{M08_CO_HOI_MAT}', app.bckd_t1_attach(v_res -> 'M08_CO_HOI_MAT', v_x - 'NAMES')
             || jsonb_build_object('reason_names', v_x -> 'NAMES'));
  elsif p_section = 'TAI_TUC' then
    v_res := jsonb_set(v_res, '{M10_TAI_TUC}', app.bckd_t1_attach(v_res -> 'M10_TAI_TUC', app.bckd_t1_renew_series(p_to, p_branches)));
  elsif p_section = 'LOP' then
    v_x := app.bckd_t1_lop_series(p_to, p_branches);
    v_res := jsonb_set(v_res, '{M13_DANG_HOC}', app.bckd_t1_attach(v_res -> 'M13_DANG_HOC',
               (select coalesce(jsonb_object_agg(k, jsonb_build_object('series', v -> 'active')), '{}'::jsonb) from jsonb_each(v_x) as e(k, v))));
    v_res := jsonb_set(v_res, '{M15_CHUYEN_CAN}', app.bckd_t1_attach(v_res -> 'M15_CHUYEN_CAN',
               (select coalesce(jsonb_object_agg(k, jsonb_build_object('series', v -> 'attend')), '{}'::jsonb) from jsonb_each(v_x) as e(k, v))));
    v_res := v_res || jsonb_build_object('M17_LOP_CAN_CHU_Y', app.bckd_t1_m17(p_branches));
  end if;
  return v_res;
end;
$$;
revoke execute on function app.bckd_t1_enrich(text, jsonb, date, date, date, date, uuid[], boolean) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- (8) app.report_business: chép bản mig 917, chỉ thêm bước (7) cho Tầng 1. Quyền, đầu vào, lỗi giữ nguyên (xem mig 917 mục 6).
-- ---------------------------------------------------------------------------
create or replace function app.report_business(p_tier text, p_section text, p_from date, p_to date, p_branch uuid default null,
                                               p_cmp text default 'prev', p_skip_imported boolean default false)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_branches uuid[] := app.bckd_scope(p_tier, p_branch);
  v_all uuid[];
  v_cf date;
  v_ct date;
  v_days record;
  v_res jsonb;
begin
  -- Luật: khoảng ngày bắt buộc, ngày đến không trước ngày từ.
  if p_from is null or p_to is null or p_to < p_from then
    perform app.raise_error('HMT_BAO_CAO_KHOANG_NGAY_SAI', 'Khoảng ngày không hợp lệ: ngày đến phải sau hoặc bằng ngày từ.');
  end if;
  -- Luật: chỉ hai kiểu so sánh.
  if coalesce(p_cmp, 'prev') not in ('prev', 'yoy') then
    perform app.raise_error('HMT_BAO_CAO_SO_SANH_SAI', 'Kiểu so sánh không hợp lệ: chọn kỳ trước hoặc cùng kỳ năm trước.');
  end if;
  select r.cmp_from, r.cmp_to into v_cf, v_ct from app.bckd_compare_range(p_from, p_to, coalesce(p_cmp, 'prev')) r;
  select * into v_days from app.bckd_days(p_from, p_to);
  v_all := array(select b.id from app.branch b where b.is_active order by b.sort_order, b.code);

  -- Luật: bốn phần; TAI_TUC và LOP do mig 918 cung cấp (app.bckd_section_e).
  if p_section = 'KET_QUA' then
    v_res := app.bckd_section_ket_qua(p_tier, p_from, p_to, v_cf, v_ct, v_branches, v_all);
  elsif p_section = 'TUYEN_SINH' then
    v_res := app.bckd_section_tuyen_sinh(p_tier, p_from, p_to, v_cf, v_ct, v_branches, v_all, coalesce(p_skip_imported, false));
  elsif p_section in ('TAI_TUC', 'LOP') then
    if to_regprocedure('app.bckd_section_e(text, date, date, date, date, uuid[], uuid, text[])') is null then
      perform app.raise_error('HMT_BAO_CAO_PHAN_CHUA_CO', 'Phần báo cáo này chưa có số liệu.');
    end if;
    v_res := app.bckd_section_e(p_tier, p_from, p_to, v_cf, v_ct, v_branches, p_branch, array[p_section]);
  else
    perform app.raise_error('HMT_BAO_CAO_PHAN_SAI', 'Phần báo cáo không hợp lệ.');
  end if;

  -- Luật mig 921 (anh Trường, Chat 20:32 21/12): Tầng 1 mỗi chỉ số phải so được giữa các cơ sở; thêm số theo từng cơ sở.
  if p_tier = 'T1' then
    v_res := app.bckd_t1_enrich(p_section, v_res, p_from, p_to, v_cf, v_ct, v_branches, coalesce(p_skip_imported, false));
  end if;

  return jsonb_build_object(
    'meta', jsonb_build_object(
      'tier', p_tier, 'section', p_section, 'from', p_from, 'to', p_to, 'cmp_from', v_cf, 'cmp_to', v_ct,
      'as_of', (now() at time zone 'Asia/Ho_Chi_Minh')::date, 'days_total', v_days.days_total, 'days_elapsed', v_days.days_elapsed,
      'branches', (select coalesce(jsonb_agg(jsonb_build_object('id', b.id, 'code', b.code, 'name', b.name) order by x.ord), '[]'::jsonb)
                     from unnest(v_branches) with ordinality as x(id, ord) join app.branch b on b.id = x.id),
      'notes', coalesce(v_res -> 'notes', '[]'::jsonb)),
    'metrics', v_res - 'notes');
end;
$$;

revoke execute on function app.report_business(text, text, date, date, uuid, text, boolean) from public, anon;
grant execute on function app.report_business(text, text, date, date, uuid, text, boolean) to authenticated;

