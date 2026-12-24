-- Mig 1072 (code-d; Chat cấp số và giao 08:26 24/12): Báo cáo KD, phần Tái tục chậm. Thẻ «Tiềm năng tháng sau» (M12) tốn nhiều nhất.
-- Đo trên staging (kiem-staging do-bckd-song-song, run 51476262658, lần ấm): report_business('T1','TAI_TUC') 771 ms, trong đó
--   app.bckd_e_m12 458 ms, app.bckd_e_m09 263 ms.
-- Nguyên nhân: app.bckd_e_m12 (mig 918) gọi app.bckd_e_potential MỘT lần cho cả phạm vi, rồi THÊM một lần cho TỪNG cơ sở. Mỗi lần gọi lại
--   chạy app.bckd_e_due, app.bckd_e_renew, app.bckd_e_tickets (hàm phiếu tái tục nặng). Tầng 1 có N cơ sở thì chạy N+1 lần.
-- Sửa: gọi app.bckd_e_due, app.bckd_e_renew, app.bckd_e_tickets MỘT lần cho cả phạm vi. Ba hàm này vốn trả dòng từng cơ sở và dòng tổng
--   (branch_id trống), nên số của từng cơ sở lấy từ chính dòng đó. Tỉ lệ hệ thống (khi mẫu cơ sở nhỏ) đọc một lần, chỉ khi cần.
--   Luật và công thức giữ y như app.bckd_e_potential (mig 918; hàm vẫn giữ):
--   - tiềm năng = đã chốt (doanh số phiếu Chốt đến hạn tháng sau) + số phiếu đến hạn còn mở hoặc chưa có phiếu × tỉ lệ tái tục
--     × doanh số mỗi phiếu, tính theo các phiếu đã đóng trong bc_potential_months tháng trước;
--   - mẫu nhỏ hơn bc_min_sample, hoặc chưa phiếu nào Chốt, thì dùng tỉ lệ cả hệ thống, ghi chú DUNG_TI_LE_HE_THONG;
--   - mục tiêu = tổng mục tiêu DS_TAI_TUC của tháng sau.
--   Cùng chữ ký nên giữ quyền (đã revoke hết ở mig 918). Kết quả y hệt: bước đo do-bckd-tt nạp mig này trong giao dịch hoàn tác và so mã băm
--   kết quả report_business trước, sau; pgTAP 1072 so từng cơ sở với app.bckd_e_potential.
-- Chỉ mục: không thêm. Không đọc bảng mới; chỉ bớt số lần gọi các hàm sẵn có.

select set_config('hmt.migration', 'on', false);

-- Thẻ M12 «Tiềm năng tháng sau». Ai gọi: app.bckd_section_e (phần TAI_TUC). Đầu vào: tầng, ngày đến của kỳ, cơ sở trong phạm vi.
-- Kết quả: khuôn app.bckd_e_pack như mig 918: value, status, by_branch (mỗi cơ sở một đối tượng tiềm năng kèm branch_id), target, detail.
create or replace function app.bckd_e_m12(p_tier text, p_to date, p_branches uuid[])
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_b uuid := case when p_tier = 'T2' then p_branches[1] end;
  v_next date := (date_trunc('month', p_to) + interval '1 month')::date;
  v_hist_to date := (date_trunc('month', p_to) - interval '1 day')::date;
  v_hist_from date := (date_trunc('month', p_to) - make_interval(months => app.get_setting_int('bc_potential_months')::integer))::date;
  v_min numeric := app.get_setting_int('bc_min_sample');
  v_p jsonb;
  v_by jsonb;
  v_pct numeric;
begin
  with due as materialized (select * from app.bckd_e_due(p_branches, v_next)),
       ren as materialized (select * from app.bckd_e_renew(p_branches, v_hist_from, v_hist_to)),
       -- Đã chốt: doanh số các phiếu Chốt đến hạn tháng sau, theo cơ sở và tổng.
       sec as materialized (
         select t.branch_id, coalesce(sum(t.revenue), 0)::bigint as amount
           from app.bckd_e_tickets(p_branches) t
          where t.due_month = v_next and t.outcome = 'CHOT'
          group by grouping sets ((t.branch_id), ())),
       tg as materialized (
         select st.branch_id, sum(st.value) as v
           from app.sales_target st
          where st.target_month = v_next and st.kind = 'DS_TAI_TUC' and st.branch_id = any (p_branches)
          group by grouping sets ((st.branch_id), ())),
       -- Khoá: trống = cả phạm vi, rồi từng cơ sở theo thứ tự phạm vi.
       ks as (select null::uuid as k, 0::bigint as ord
              union all
              select x.b, x.ord from unnest(p_branches) with ordinality as x(b, ord)),
       base as (
         select ks.k, ks.ord,
                coalesce(d.open_cnt, 0) + coalesce(d.no_ticket, 0) as due_open,
                coalesce(r.chot, 0) as chot, coalesce(r.lost, 0) as lost, coalesce(r.revenue, 0) as revenue,
                coalesce(s.amount, 0) as secured, t.v as target
           from ks
           left join due d on d.branch_id is not distinct from ks.k
           left join ren r on r.branch_id is not distinct from ks.k
           left join sec s on s.branch_id is not distinct from ks.k
           left join tg t on t.branch_id is not distinct from ks.k),
       -- Luật mig 918: mẫu nhỏ hoặc chưa phiếu nào Chốt thì dùng tỉ lệ cả hệ thống (đọc một lần, chỉ khi có khoá cần).
       sysr as (select to_jsonb(r) as j from app.bckd_e_renew(null, v_hist_from, v_hist_to) r where r.branch_id is null),
       rt as (
         select base.*,
                (base.chot + base.lost < v_min or base.chot = 0) as use_sys
           from base),
       x as (
         select rt.k, rt.ord, rt.secured, rt.due_open, rt.target,
                case when rt.use_sys then ((select j from sysr) ->> 'chot')::bigint else rt.chot end as chot,
                case when rt.use_sys then ((select j from sysr) ->> 'lost')::bigint else rt.lost end as lost,
                case when rt.use_sys then ((select j from sysr) ->> 'revenue')::bigint else rt.revenue end as revenue,
                case when rt.use_sys then 'DUNG_TI_LE_HE_THONG' end as note
           from rt),
       pot as (
         select x.k, x.ord, jsonb_build_object(
                  'value', x.secured + coalesce(round(x.due_open * x.chot::numeric / nullif(x.chot + x.lost, 0) * x.revenue / nullif(x.chot, 0)), 0),
                  'secured', x.secured, 'due_open', x.due_open, 'rate', app.bckd_pct(x.chot, x.chot + x.lost),
                  'per_ticket', round(x.revenue::numeric / nullif(x.chot, 0)), 'note', x.note, 'target', x.target) as j
           from x)
  select (select pot.j from pot where pot.k is null),
         (select jsonb_agg(pot.j || jsonb_build_object('branch_id', pot.k) order by pot.ord) from pot where pot.k is not null)
    into v_p, v_by;

  v_pct := app.bckd_pct((v_p ->> 'value')::numeric, nullif((v_p ->> 'target')::numeric, 0));
  return app.bckd_e_pack(p_tier, (v_p ->> 'value')::numeric, null, null,
           app.bckd_rate_status(v_pct, null::integer, app.get_setting_int('bc_pace_good_pct', v_b), app.get_setting_int('bc_pace_warn_pct', v_b), true, v_b),
           v_by,
           null, '{}', null,
           jsonb_build_object('target', (v_p ->> 'target')::numeric, 'detail', v_p - 'value' - 'target'));
end;
$$;
revoke all on function app.bckd_e_m12(text, date, uuid[]) from public, anon, authenticated;

select set_config('hmt.migration', '', false);
