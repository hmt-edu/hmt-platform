-- Migration 925 (Code E, việc 14.7 mục B3, Chat cấp 00:44 22/12/2026, mức CAO): Báo cáo Khối Kinh doanh, Chi tiết cơ sở,
-- thẻ «Nhân viên × 3 mục tiêu» theo bản mẫu: mỗi nhân viên số đạt và mục tiêu tháng của HS mới, DS mới, DS tái tục.
--   (1) app.bckd_t2_staff_targets(từ, đến, cơ sở): mảng nhân viên; không cấp cho ai;
--   (2) app.bckd_t2_enrich (chép mig 924): phần KET_QUA thêm STAFF_TARGETS.
-- Nguồn: số đạt từ app.bckd_orders (mig 917, cùng luật Doanh số, HS mới của cơ sở: đơn đã duyệt, đơn huỷ sau duyệt trừ vào kỳ huỷ);
--   mục tiêu từ app.sales_target theo user_id (mig 911, Q-66, Q-70), cộng các tháng chạm kỳ.
-- Quyền: không đổi. report_business giữ bckd_scope (Chi tiết cơ sở một cơ sở). Không đổi bảng, tham số.
-- Chỉ mục: không thêm. sales_target có sales_target_key_uidx (branch_id, target_month, ...) cho lọc cơ sở, tháng.
select set_config('hmt.migration', 'on', false);

-- ---------------------------------------------------------------------------
-- (1) Nhân viên × 3 mục tiêu của một cơ sở trong kỳ.
-- Ai gọi: app.bckd_t2_enrich. Đầu vào: kỳ (từ, đến), mảng một cơ sở. Kết quả: [{key, name, hs, hs_target, new, new_target, renew, renew_target, hs_status, new_status, renew_status}].
-- Luật:
--   - HS mới = số dòng ghi danh của đơn Mới (MOI) nhân viên phụ trách; DS mới = tổng đơn Mới; DS tái tục = đơn Tái tục + Tái tục ngoài phiếu
--     (cùng cách tách DS mới, DS tái tục của thẻ Doanh số, mig 917, 921);
--   - mục tiêu = tổng mục tiêu HS_MOI, DS_MOI, DS_TAI_TUC của nhân viên ở cơ sở này, các tháng từ tháng của ngày đầu tới tháng của ngày cuối;
--     chưa đặt thì null (giao diện hiện «chưa có mục tiêu»);
--   - nhân viên có mục tiêu hoặc có đơn trong kỳ; đơn không có nhân viên phụ trách không vào bảng; xếp theo tên.
-- ---------------------------------------------------------------------------
create or replace function app.bckd_t2_staff_targets(p_from date, p_to date, p_branches uuid[])
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  with o as (select x.staff_id, sum(x.sign * x.line_count) filter (where x.sale_kind = 'MOI') as hs,
                    sum(x.sign * x.total_amount) filter (where x.sale_kind = 'MOI') as nw,
                    sum(x.sign * x.total_amount) filter (where x.sale_kind in ('TAI_TUC', 'TAI_TUC_NGOAI')) as rn
               from app.bckd_orders(p_from, p_to, p_branches) x
              where x.staff_id is not null
              group by x.staff_id),
       t as (select s.user_id, sum(s.value) filter (where s.kind = 'HS_MOI') as hs_t,
                    sum(s.value) filter (where s.kind = 'DS_MOI') as nw_t,
                    sum(s.value) filter (where s.kind = 'DS_TAI_TUC') as rn_t
               from app.sales_target s
              where s.branch_id = any (p_branches)
                and s.target_month between date_trunc('month', p_from)::date and date_trunc('month', p_to)::date
              group by s.user_id),
       k as (select o.staff_id as id from o union select t.user_id from t),
       -- Nhịp (Q-86, mig 924): mục tiêu tới hôm nay = mục tiêu × ngày đã qua ÷ số ngày của kỳ (tháng đang chạy: cả tháng).
       dy as (select d.days_elapsed::numeric / nullif(d.days_total, 0) as k from app.bckd_days(p_from, p_to) d)
  select coalesce(jsonb_agg(jsonb_build_object(
           'key', k.id, 'name', u.display_name,
           'hs', coalesce(o.hs, 0), 'hs_target', nullif(t.hs_t, 0),
           'new', coalesce(o.nw, 0), 'new_target', nullif(t.nw_t, 0),
           'renew', coalesce(o.rn, 0), 'renew_target', nullif(t.rn_t, 0),
           -- Luật: trạng thái so nhịp cùng ngưỡng thẻ Doanh số, HS mới (app.bckd_status_pace, tham số bc_pace_* của cơ sở); chưa đặt mục tiêu thì null.
           'hs_status', app.bckd_status_pace(coalesce(o.hs, 0), nullif(t.hs_t, 0) * dy.k, p_branches[1]),
           'new_status', app.bckd_status_pace(coalesce(o.nw, 0), nullif(t.nw_t, 0) * dy.k, p_branches[1]),
           'renew_status', app.bckd_status_pace(coalesce(o.rn, 0), nullif(t.rn_t, 0) * dy.k, p_branches[1]))
         order by u.display_name, k.id), '[]'::jsonb)
    from k
    cross join dy
    join app.user_account u on u.id = k.id
    left join o on o.staff_id = k.id
    left join t on t.user_id = k.id;
$$;
revoke execute on function app.bckd_t2_staff_targets(date, date, uuid[]) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- (2) app.bckd_t2_enrich: chép mig 924, phần KET_QUA thêm STAFF_TARGETS.
-- ---------------------------------------------------------------------------
create or replace function app.bckd_t2_enrich(p_section text, p_res jsonb, p_from date, p_to date, p_cf date, p_ct date,
                                              p_branches uuid[], p_all uuid[])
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
    -- Luật B2: mục tiêu và số kỳ so sánh của DS mới, DS tái tục, cùng hàm Tầng 1 (mig 921) trên đúng một cơ sở.
    v_x := app.bckd_t1_ket_qua(p_from, p_to, p_cf, p_ct, p_branches);
    v_res := jsonb_set(v_res, '{M01_DOANH_SO}', (v_res -> 'M01_DOANH_SO')
             || jsonb_build_object('parts_target', jsonb_build_object('new', v_x -> 'TONG' -> 'target_new', 'renew', v_x -> 'TONG' -> 'target_renew'),
                                   'parts_cmp', jsonb_build_object('new', v_x -> 'TONG' -> 'new_cmp', 'renew', v_x -> 'TONG' -> 'renew_cmp')));
    -- Luật B4: số đầu trang.
    v_res := v_res || jsonb_build_object('HEAD', app.bckd_t2_head(p_branches));
    -- Luật mig 925: nhân viên × 3 mục tiêu (HS mới, DS mới, DS tái tục).
    v_res := v_res || jsonb_build_object('STAFF_TARGETS', app.bckd_t2_staff_targets(p_from, p_to, p_branches));
  elsif p_section = 'TUYEN_SINH' then
    -- Luật B7: học lực kỳ so sánh (cơ sở) và cả hệ thống trong kỳ (mọi cơ sở đang dùng; chỉ số đếm gộp, không lộ số từng cơ sở).
    v_res := jsonb_set(v_res, '{M07_HS_DA_TEST,by_dim}', coalesce(v_res #> '{M07_HS_DA_TEST,by_dim}', '{}'::jsonb)
             || jsonb_build_object('level_cmp', app.bckd_t2_levels(p_cf, p_ct, p_branches),
                                   'level_sys', app.bckd_t2_levels(p_from, p_to, p_all)));
  elsif p_section = 'TAI_TUC' then
    -- Luật B5: ngưỡng tốt tỉ lệ tái tục của cơ sở (tham số, cùng ngưỡng chấm trạng thái M10 của mig 918).
    v_res := jsonb_set(v_res, '{M10_TAI_TUC}', (v_res -> 'M10_TAI_TUC')
             || jsonb_build_object('threshold', app.get_setting_int('bc_renew_good_pct', p_branches[1])));
  end if;
  return v_res;
end;
$$;
revoke execute on function app.bckd_t2_enrich(text, jsonb, date, date, date, date, uuid[], uuid[]) from public, anon, authenticated;

select set_config('hmt.migration', '', false);
