-- Migration 1088 (code-b, 24/12/2026; Chat 11:40 cấp số): màn «Tái tục, xem trước T+2» của Khối Kinh doanh (bản mẫu 24/12 anh duyệt).
-- Một lần gọi cho cả màn: app.report_renew_preview(p_tier, p_branch, p_to). Chạy ở cả hai loại báo cáo (khung menu Code C 12:04):
--   T1 Tổng quan công ty = mọi cơ sở trong phạm vi (cộng dồn); T2 Chi tiết cơ sở = một cơ sở.
--   series: 12 tháng tới tháng của p_to (luật cũ chuỗi M10: tử = đã chốt, mẫu = đã chốt + mất/quá hạn, theo tháng hết của phiếu)
--           + 2 tháng tới còn ở tương lai (mig 1074, app.bckd_e_renew_future: tử = đã chốt sớm, mẫu = mọi em đến lượt, future = true).
--   staff: bảng «Tái tục sớm theo nhân viên» cho hai tháng tới: mỗi NGƯỜI PHỤ TRÁCH phiếu một dòng (đến lượt, đã chốt sớm);
--          em đến lượt chưa có phiếu (không ai phụ trách) gom một dòng riêng, để cộng các dòng = dòng cơ sở.
--   threshold_pct: vạch ngưỡng xấu (tham số bc_renew_bad_pct của cơ sở).
-- Ai gọi: như app.report_business: T1 cần Báo cáo Tổng quan · Xem, T2 cần Chi tiết cơ sở · Xem ở cơ sở đó (app.bckd_scope).
-- Luật: đến lượt không tính phiếu dừng học (L5 DUNG_HOC, Q-84), như chuỗi tái tục; tỉ lệ từng người = đã chốt sớm ÷ đến lượt.
-- Chỉ mục: không thêm. Phiếu đọc qua app.bckd_e_tickets (một cơ sở; chỉ mục upsale_ticket mig 929), tên nhân viên theo khoá chính.

select set_config('hmt.migration', 'on', false);

-- Hai tháng tới theo người phụ trách phiếu (nội bộ). k 12 = tháng sau, 13 = tháng sau nữa (như app.bckd_e_renew_future).
create or replace function app.bckd_e_renew_future_staff(p_branches uuid[], p_to date)
returns table (k integer, m date, owner_id uuid, due bigint, chot bigint)
language sql
stable
security definer
set search_path = ''
as $$
  with mo as (
    select f.k, f.m from app.bckd_e_renew_future(p_branches, p_to) f where f.branch_id is null),
  tk as (
    -- Phiếu đến hạn tháng đó, trừ dừng học (Q-84).
    select mo.k, mo.m, u.owner_id, t.outcome
      from app.bckd_e_tickets(p_branches) t
      join mo on mo.m = t.due_month
      join app.upsale_ticket u on u.id = t.ticket_id
     where t.outcome <> 'DUNG'),
  parts as (
    select tk.k, tk.m, tk.owner_id, count(*) as due, count(*) filter (where tk.outcome = 'CHOT') as chot
      from tk group by tk.k, tk.m, tk.owner_id
    union all
    -- Em đến lượt chưa có phiếu: chưa ai phụ trách (owner_id null).
    select mo.k, mo.m, null::uuid, d.no_ticket, 0::bigint
      from mo cross join lateral app.bckd_e_due(p_branches, mo.m) d
     where d.branch_id is null and d.no_ticket > 0) -- dòng tổng các cơ sở (grouping sets của bckd_e_due)
  -- Luật: mỗi (người phụ trách, tháng) đúng một dòng. Phiếu chưa giao ai và em chưa có phiếu cùng owner_id null nên cộng
  -- chung một dòng «chưa có phiếu hoặc chưa giao» (Chat 14:42: trước đây ra hai dòng cùng tháng, màn chỉ lấy dòng đầu).
  select p.k, p.m, p.owner_id, sum(p.due)::bigint, sum(p.chot)::bigint
    from parts p group by p.k, p.m, p.owner_id;
$$;
revoke all on function app.bckd_e_renew_future_staff(uuid[], date) from public, anon, authenticated;

create or replace function app.report_renew_preview(p_tier text, p_branch uuid, p_to date)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_branches uuid[];
  v_past jsonb;
  v_future jsonb;
  v_staff jsonb;
begin
  -- Luật quyền và phạm vi như app.report_business: T1 mọi cơ sở trong phạm vi, T2 đúng một cơ sở.
  v_branches := app.bckd_scope(p_tier, p_branch);
  if p_to is null then
    perform app.raise_error('HMT_BAO_CAO_KHOANG_NGAY_SAI', 'Chọn kỳ báo cáo.');
  end if;

  -- 12 tháng (luật cũ M10): tử = đã chốt, mẫu = đã chốt + mất/quá hạn.
  select coalesce(jsonb_agg(jsonb_build_object('month', mo.m, 'chot', coalesce(r.chot, 0), 'due', coalesce(r.chot, 0) + coalesce(r.lost, 0),
                                               'value', app.bckd_pct(coalesce(r.chot, 0), coalesce(r.chot, 0) + coalesce(r.lost, 0)),
                                               'future', false) order by mo.m), '[]')
    into v_past
    from app.bckd_e_months(p_to, 12) mo -- allow-number: đường 12 tháng như chuỗi M10
    left join app.bckd_e_renew_months(v_branches, p_to) r on r.k = mo.k and r.branch_id is null; -- dòng tổng các cơ sở

  -- Hai tháng tới (mig 1074): tử = đã chốt sớm, mẫu = mọi em đến lượt.
  select coalesce(jsonb_agg(jsonb_build_object('month', f.m, 'chot', f.chot, 'due', f.due, 'value', app.bckd_pct(f.chot, f.due),
                                               'future', true) order by f.k), '[]')
    into v_future
    from app.bckd_e_renew_future(v_branches, p_to) f
   where f.branch_id is null; -- dòng tổng các cơ sở

  -- Bảng theo nhân viên: mỗi dòng một người, hai tháng tới cạnh nhau.
  select coalesce(jsonb_agg(jsonb_build_object(
           'owner_id', s.owner_id,
           'name', case when s.owner_id is null then null else app.staff_display_name(s.owner_id) end,
           'no_ticket', s.owner_id is null, -- phiếu chưa giao ai hoặc em chưa có phiếu (một dòng)
           'months', s.months) order by s.owner_id is null, app.staff_display_name(s.owner_id)), '[]')
    into v_staff
    from (select x.owner_id,
                 jsonb_agg(jsonb_build_object('month', x.m, 'due', x.due, 'chot', x.chot, 'value', app.bckd_pct(x.chot, x.due)) order by x.k) as months
            from app.bckd_e_renew_future_staff(v_branches, p_to) x
           group by x.owner_id) s;

  return jsonb_build_object(
    'tier', p_tier,
    'branch_id', p_branch,
    'to', p_to,
    'series', v_past || v_future,
    'staff', v_staff,
    -- Vạch ngưỡng: của cơ sở ở T2; giá trị chung ở T1.
    'threshold_pct', app.get_setting_int('bc_renew_bad_pct', case when p_tier = 'T2' then p_branch end));
end;
$$;
revoke all on function app.report_renew_preview(text, uuid, date) from public, anon;
grant execute on function app.report_renew_preview(text, uuid, date) to authenticated;

select set_config('hmt.migration', '', false);
