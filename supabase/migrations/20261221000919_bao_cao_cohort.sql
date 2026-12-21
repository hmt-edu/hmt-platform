-- Migration 919 (Code E, 21/12/2026, mức CAO): BÁO CÁO KHỐI KINH DOANH, khối «Cohort chuyển đổi» (thẻ 13.3). Chỉ dữ liệu, chưa giao diện.
-- Thiết kế đã duyệt: HOP-THU/BC-THIET-KE-DU-LIEU.md mục B (Chat 15:05: «Đã test» = sớm hơn của L6 và phiếu test Hoàn thành; ngày bắt đầu lịch sử
--   tính theo từng cơ sở). Bản mẫu giao diện: bc-concept/Dashboard-HMT-ban-mau.html (anh OK 16:03): T1 «Cohort chuyển đổi · % … luỹ kế» (đường
--   trung bình mỗi cơ sở), T2 bản đồ nhiệt (mỗi nhóm một hàng, cột N0.. / T0.. / Th0..).
-- Dựa trên mig 917 (app.bckd_scope, app.bckd_ts, app.bckd_pct, tham số bc_min_sample, phân hệ BC_KD_TONG_QUAN / BC_KD_CO_SO), mig 910
--   (app.opportunity_stage_history). Không đổi quyền.
-- Làm gì:
--  (1) Tham số số nhóm, số cột mỗi kiểu kỳ (Ngày 30 × N0..N30, Tuần 12 × T0..T8, Tháng 12 × Th0..Th6; concept 6.1), nhóm BAO_CAO.
--  (2) Hàm con: ngày bắt đầu lịch sử theo cơ sở, tập cơ hội và ngày đạt bước đích, đầu kỳ và độ trễ theo kiểu kỳ.
--  (3) app.report_cohort(tầng, bước đích, kiểu kỳ, cơ sở) → jsonb: MỘT lần gọi cho một lựa chọn nút (gọi lại khi đổi nút).
-- Luật (mục B2):
--  - Gốc nhóm là CƠ HỘI đang dùng (không phải lead), ngày vào = ngày tạo theo giờ Việt Nam (Q-86 ngày lịch). Bỏ cơ hội mẫu (is_demo).
--  - Bước đích: HEN_TEST = lần đầu vào L5 hoặc giai đoạn sau trên đường chuẩn; DA_TEST = sớm hơn của lần đầu vào L6 trở lên và phiếu test Hoàn
--    thành đầu tiên của cơ hội; CHOT = đơn đầu tiên từ cơ hội đang Đã duyệt (bỏ đơn đầu kỳ, đơn mẫu; đơn đã huỷ không tính). L8D chốt ngoài hệ
--    thống KHÔNG vào tử số, đếm riêng «external_l8d» (Q-85).
--  - Ô (nhóm, k) = % LUỸ KẾ cơ hội của nhóm đã đạt bước đích trong ≤ k kỳ kể từ kỳ vào. Kỳ k chưa trôi qua → null (khác 0%).
--  - Nhóm vào trước ngày bắt đầu ghi lịch sử của cơ sở (dòng đổi giai đoạn DOI đầu tiên, không tính dòng đổ lại DO_LAI) → «pre», không có số:
--    mốc giai đoạn trước đó không có ngày thật. Cơ hội nạp từ Sheet (imported_at) luôn bỏ: mốc của chúng ghi ở ngày gốc (độ trễ giả = 0).
--  - Nhóm có n < bc_min_sample vẫn trả số, kèm small = true (giao diện làm mờ, ghi «nhóm nhỏ»).
--  - Đường trung bình = Σ số đã đạt ÷ Σ n của các nhóm đủ kỳ k (bình quân có trọng số theo cỡ nhóm), bỏ nhóm «pre».
select set_config('hmt.migration', 'on', false);

-- ---------------------------------------------------------------------------
-- (1) Tham số (concept 6.1). Không ghi đè theo cơ sở: T1 vẽ các cơ sở trên cùng một trục.
-- ---------------------------------------------------------------------------
insert into app.setting_def
  (key, name, value_type, unit, min_value, max_value, value, allow_branch_override, module, legacy_ref, description)
values
  ('bc_cohort_day_groups', 'Báo cáo cohort: số nhóm theo ngày', 'INT', 'nhóm', 1, 90, '30', false, 'BAO_CAO', null,
   'Cohort xem theo Ngày: số ngày gần nhất (mỗi ngày một nhóm cơ hội), tính cả hôm nay.'),
  ('bc_cohort_day_cols', 'Báo cáo cohort: số cột theo ngày', 'INT', 'cột', 1, 91, '31', false, 'BAO_CAO', null,
   'Cohort xem theo Ngày: số cột N0, N1… (N0 = cùng ngày tạo cơ hội).'),
  ('bc_cohort_week_groups', 'Báo cáo cohort: số nhóm theo tuần', 'INT', 'nhóm', 1, 52, '12', false, 'BAO_CAO', null,
   'Cohort xem theo Tuần (thứ Hai đầu tuần): số tuần gần nhất, tính cả tuần này.'),
  ('bc_cohort_week_cols', 'Báo cáo cohort: số cột theo tuần', 'INT', 'cột', 1, 53, '9', false, 'BAO_CAO', null,
   'Cohort xem theo Tuần: số cột T0, T1… (T0 = cùng tuần tạo cơ hội).'),
  ('bc_cohort_month_groups', 'Báo cáo cohort: số nhóm theo tháng', 'INT', 'nhóm', 1, 36, '12', false, 'BAO_CAO', null,
   'Cohort xem theo Tháng: số tháng gần nhất, tính cả tháng này.'),
  ('bc_cohort_month_cols', 'Báo cáo cohort: số cột theo tháng', 'INT', 'cột', 1, 37, '7', false, 'BAO_CAO', null,
   'Cohort xem theo Tháng: số cột Th0, Th1… (Th0 = cùng tháng tạo cơ hội).');
select set_config('hmt.migration', '', false);

-- ---------------------------------------------------------------------------
-- (2a) Ngày bắt đầu ghi lịch sử giai đoạn của từng cơ sở (Chat 15:05): ngày (giờ Việt Nam) của dòng DOI đầu tiên.
-- Không cấp cho ai. Cơ sở chưa có dòng DOI nào → history_start null (mọi nhóm là «pre»).
-- ---------------------------------------------------------------------------
create or replace function app.bckd_cohort_history_start(p_branches uuid[])
returns table (branch_id uuid, history_start date)
language sql
stable
security definer
set search_path = ''
as $$
  select b.id,
         (select (min(h.changed_at) at time zone 'Asia/Ho_Chi_Minh')::date
            from app.opportunity_stage_history h
           where h.branch_id = b.id and h.source = 'DOI')
    from unnest(p_branches) as b(id);
$$;
revoke execute on function app.bckd_cohort_history_start(uuid[]) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- (2b) Đầu kỳ của một ngày theo kiểu kỳ, và độ trễ (số kỳ) giữa hai ngày. Luật lõi, không cấp cho ai.
-- NGAY: chính ngày đó; TUAN: thứ Hai của tuần (ISO); THANG: ngày 1 của tháng. Độ trễ đếm theo đầu kỳ (Q-86 ngày lịch), không âm.
-- ---------------------------------------------------------------------------
create or replace function app.bckd_cohort_period(p_grain text, p_day date)
returns date
language sql
immutable
set search_path = ''
as $$
  select case p_grain when 'NGAY' then p_day
                      when 'TUAN' then date_trunc('week', p_day)::date
                      else date_trunc('month', p_day)::date end;
$$;
revoke execute on function app.bckd_cohort_period(text, date) from public, anon, authenticated;

create or replace function app.bckd_cohort_lag(p_grain text, p_start date, p_reach date)
returns integer
language sql
immutable
set search_path = ''
as $$
  select greatest(0, case p_grain
           when 'NGAY' then p_reach - p_start
           when 'TUAN' then (app.bckd_cohort_period('TUAN', p_reach) - app.bckd_cohort_period('TUAN', p_start)) / 7 -- allow-number: số ngày một tuần
           else ((extract(year from p_reach) - extract(year from p_start)) * 12                                   -- allow-number: số tháng một năm
                 + extract(month from p_reach) - extract(month from p_start))::integer end);
$$;
revoke execute on function app.bckd_cohort_lag(text, date, date) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- (2c) Tập cơ hội của các nhóm và ngày đạt bước đích. Không cấp cho ai; nhận mảng cơ sở đã kiểm quyền.
-- Đầu vào: khoảng ngày tạo [p_from, p_to], cơ sở, bước đích. Kết quả: mỗi cơ hội một dòng: cơ sở, ngày tạo, ngày đạt (null = chưa đạt),
--   is_l8d (L8D chưa có đơn đã duyệt, chỉ có nghĩa với CHOT).
-- ---------------------------------------------------------------------------
create or replace function app.bckd_cohort_reach(p_from date, p_to date, p_branches uuid[], p_target text)
returns table (opportunity_id uuid, branch_id uuid, start_on date, reach_on date, is_l8d boolean)
language sql
stable
security definer
set search_path = ''
as $$
  select o.id, o.branch_id, (o.created_at at time zone 'Asia/Ho_Chi_Minh')::date,
         (r.reach_at at time zone 'Asia/Ho_Chi_Minh')::date,
         o.substage_code = 'L8D' and r.reach_at is null
    from app.opportunity o
    cross join lateral (
      select case p_target
        -- Luật HEN_TEST: lần đầu vào L5 hoặc giai đoạn sau trên đường chuẩn.
        when 'HEN_TEST' then (select min(h.changed_at) from app.opportunity_stage_history h
                               where h.opportunity_id = o.id and h.to_stage in ('L5', 'L6', 'L7', 'L8'))
        -- Luật DA_TEST (Chat 15:05): sớm hơn của lần đầu vào L6 trở lên và phiếu test Hoàn thành đầu tiên của cơ hội.
        when 'DA_TEST' then least(
               (select min(h.changed_at) from app.opportunity_stage_history h
                 where h.opportunity_id = o.id and h.to_stage in ('L6', 'L7', 'L8')),
               (select min(t.completed_at) from app.student_test t
                 where t.opportunity_id = o.id and t.status_code in ('COMPLETED', 'COMPLETED_LEGACY')))
        -- Luật CHOT: đơn đầu tiên từ cơ hội đang Đã duyệt; bỏ đơn đầu kỳ, đơn mẫu; đơn đã huỷ không tính (Q-83, mục B2).
        else (select min(so.approved_at) from app.sales_order so
               where so.opportunity_id = o.id and so.status_code = 'DA_DUYET' and not so.is_opening and not so.is_demo)
      end as reach_at) r
   where o.record_status = 'DANG_DUNG'
     and not o.is_demo
     -- Luật: cơ hội nạp từ Sheet luôn bỏ (mốc giai đoạn ghi ở ngày gốc).
     and o.imported_at is null
     and o.branch_id = any (p_branches)
     and o.created_at >= app.bckd_ts(p_from) and o.created_at < app.bckd_ts(p_to + 1);
$$;
revoke execute on function app.bckd_cohort_reach(date, date, uuid[], text) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- (2d) Các nhóm của các cơ sở: mỗi (cơ sở, kỳ vào) một dòng, kể cả kỳ không có cơ hội (n = 0). Không cấp cho ai.
-- Đầu vào: cơ sở, bước đích, kiểu kỳ, kỳ đầu, số nhóm, số cột, hôm nay.
-- Kết quả: start (đầu kỳ vào), n, pre, small, counts[k] (số đã đạt luỹ kế, null khi kỳ k chưa trôi qua), vals[k] (%), external_l8d.
-- ---------------------------------------------------------------------------
create or replace function app.bckd_cohort_rows(p_branches uuid[], p_target text, p_grain text, p_first date, p_groups integer,
                                                p_cols integer, p_today date)
returns table (branch_id uuid, start date, n integer, pre boolean, small boolean, counts integer[], vals numeric[], external_l8d integer)
language sql
stable
security definer
set search_path = ''
as $$
  with periods as (
    select g.i, case p_grain when 'NGAY' then p_first + g.i
                             when 'TUAN' then p_first + g.i * 7                                                   -- allow-number: số ngày một tuần
                             else (p_first + make_interval(months => g.i))::date end as start
      from generate_series(0, p_groups - 1) as g(i)
  ),
  opp as (
    select r.branch_id, app.bckd_cohort_period(p_grain, r.start_on) as start,
           case when r.reach_on is null then null else app.bckd_cohort_lag(p_grain, r.start_on, r.reach_on) end as lag, r.is_l8d
      from app.bckd_cohort_reach(p_first, p_today, p_branches, p_target) r
  ),
  hs as (select * from app.bckd_cohort_history_start(p_branches))
  select b.id, p.start, coalesce(c.n, 0)::integer,
         -- Luật: nhóm vào trước ngày bắt đầu lịch sử của cơ sở không có số.
         hs.history_start is null or p.start < hs.history_start,
         coalesce(c.n, 0) < app.get_setting_int('bc_min_sample', b.id),
         k.counts, k.vals, coalesce(c.l8d, 0)::integer
    from unnest(p_branches) as b(id)
    cross join periods p
    join hs on hs.branch_id = b.id
    left join lateral (
      select count(*) as n, count(*) filter (where o.is_l8d) as l8d, array_agg(o.lag) as lags
        from opp o where o.branch_id = b.id and o.start = p.start) c on true
    cross join lateral (
      select array_agg(case when hs.history_start is null or p.start < hs.history_start then null
                            -- Luật: kỳ k chưa trôi qua → null.
                            when kk > app.bckd_cohort_lag(p_grain, p.start, p_today) then null
                            else (select count(*) from unnest(c.lags) l where l <= kk)::integer end order by kk) as counts,
             array_agg(case when hs.history_start is null or p.start < hs.history_start then null
                            when kk > app.bckd_cohort_lag(p_grain, p.start, p_today) then null
                            else app.bckd_pct((select count(*) from unnest(c.lags) l where l <= kk), c.n) end order by kk) as vals
        from generate_series(0, p_cols - 1) as kk) k;
$$;
revoke execute on function app.bckd_cohort_rows(uuid[], text, text, date, integer, integer, date) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- (3) Hàm cho giao diện.
-- Ai gọi: T1 cần Báo cáo Kinh doanh · Tổng quan công ty · Xem; T2 cần · Chi tiết cơ sở · Xem ở cơ sở đó (app.bckd_scope, Q-88).
-- Đầu vào: p_tier 'T1' | 'T2'; p_target 'HEN_TEST' | 'DA_TEST' | 'CHOT'; p_grain 'NGAY' | 'TUAN' | 'THANG'; p_branch (T2 bắt buộc).
-- Kết quả: { meta: {tier, target, grain, as_of, groups, cols},
--            branches: [{ id, code, name, history_start, average[k] (%), average_n[k] (Σ n các nhóm đủ kỳ k),
--                         cohorts (chỉ T2): [{start, n, pre, small, counts[k], vals[k], external_l8d}] }] }
--   Nhóm xếp từ cũ đến mới (nhóm cuối là kỳ hiện tại). T1 không trả từng nhóm (chỉ đường trung bình) để gọn băng thông.
-- Lỗi: HMT_KHONG_CO_QUYEN, HMT_BAO_CAO_THIEU_CO_SO, HMT_BAO_CAO_TANG_SAI (917); HMT_BAO_CAO_COHORT_SAI (bước đích hoặc kiểu kỳ sai).
-- ---------------------------------------------------------------------------
create or replace function app.report_cohort(p_tier text, p_target text, p_grain text, p_branch uuid default null)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_branches uuid[] := app.bckd_scope(p_tier, p_branch);
  v_today date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
  v_groups integer;
  v_cols integer;
  v_first date;
  v_res jsonb;
begin
  -- Luật: ba bước đích, ba kiểu kỳ (luật lõi).
  if p_target is null or p_target not in ('HEN_TEST', 'DA_TEST', 'CHOT')
     or p_grain is null or p_grain not in ('NGAY', 'TUAN', 'THANG') then
    perform app.raise_error('HMT_BAO_CAO_COHORT_SAI', 'Chọn bước đích (Hẹn test, Đã test, Chốt) và kiểu kỳ (Ngày, Tuần, Tháng).');
  end if;
  -- Số nhóm, số cột đọc từ tham số (concept 6.1).
  v_groups := app.get_setting_int(case p_grain when 'NGAY' then 'bc_cohort_day_groups' when 'TUAN' then 'bc_cohort_week_groups'
                                               else 'bc_cohort_month_groups' end);
  v_cols := app.get_setting_int(case p_grain when 'NGAY' then 'bc_cohort_day_cols' when 'TUAN' then 'bc_cohort_week_cols'
                                             else 'bc_cohort_month_cols' end);
  -- Kỳ đầu = kỳ hiện tại lùi (số nhóm − 1) kỳ.
  v_first := case p_grain when 'NGAY' then v_today - (v_groups - 1)
                          when 'TUAN' then app.bckd_cohort_period('TUAN', v_today) - (v_groups - 1) * 7                    -- allow-number: số ngày một tuần
                          else (app.bckd_cohort_period('THANG', v_today) - make_interval(months => v_groups - 1))::date end;

  with rows as (select * from app.bckd_cohort_rows(v_branches, p_target, p_grain, v_first, v_groups, v_cols, v_today)),
  avg as (
    -- Luật: trung bình có trọng số theo cỡ nhóm, chỉ các nhóm đủ kỳ k, bỏ nhóm «pre».
    select r.branch_id, k.kk,
           app.bckd_pct(sum(r.counts[k.kk + 1]) filter (where r.counts[k.kk + 1] is not null),
                        sum(r.n) filter (where r.counts[k.kk + 1] is not null)) as v,
           coalesce(sum(r.n) filter (where r.counts[k.kk + 1] is not null), 0)::integer as w
      from rows r cross join generate_series(0, v_cols - 1) as k(kk)
     group by r.branch_id, k.kk
  )
  select jsonb_build_object(
           'meta', jsonb_build_object('tier', p_tier, 'target', p_target, 'grain', p_grain, 'as_of', v_today,
                                      'groups', v_groups, 'cols', v_cols),
           'branches', coalesce(jsonb_agg(jsonb_build_object(
               'id', b.id, 'code', b.code, 'name', b.name,
               'history_start', (select h.history_start from app.bckd_cohort_history_start(array[b.id]) h),
               'average', (select jsonb_agg(a.v order by a.kk) from avg a where a.branch_id = b.id),
               'average_n', (select jsonb_agg(a.w order by a.kk) from avg a where a.branch_id = b.id),
               'cohorts', case when p_tier = 'T2' then
                   (select jsonb_agg(jsonb_build_object('start', r.start, 'n', r.n, 'pre', r.pre, 'small', r.small,
                                                        'counts', to_jsonb(r.counts), 'vals', to_jsonb(r.vals),
                                                        'external_l8d', r.external_l8d) order by r.start)
                      from rows r where r.branch_id = b.id) end)
             order by x.ord), '[]'::jsonb))
    into v_res
    from unnest(v_branches) with ordinality as x(id, ord)
    join app.branch b on b.id = x.id;
  return v_res;
end;
$$;
revoke execute on function app.report_cohort(text, text, text, uuid) from public, anon;
grant execute on function app.report_cohort(text, text, text, uuid) to authenticated;

-- ---------------------------------------------------------------------------
-- (4) Chỉ mục (EXPLAIN trong PR).
-- opportunity_stage_history_branch_doi_idx: ngày bắt đầu lịch sử của cơ sở = dòng DOI đầu tiên (bckd_cohort_history_start); chỉ mục
--   (branch_id, changed_at) của mig 910 phải lướt qua mọi dòng đổ lại DO_LAI ngày cũ trước khi gặp dòng DOI.
-- Còn lại đã có: opportunity_branch_created_idx (cơ hội theo cơ sở, ngày tạo), opportunity_stage_history_opp_idx (mốc giai đoạn theo cơ hội),
--   student_test_opportunity_idx (phiếu test theo cơ hội), sales_order_opportunity_idx (đơn theo cơ hội).
-- ---------------------------------------------------------------------------
create index opportunity_stage_history_branch_doi_idx on app.opportunity_stage_history (branch_id, changed_at) where source = 'DOI';
