-- Mig 1089 (Code D, Chat 12:30 24/12 cấp số và OK cách tính; BC-5, bản mẫu 24/12 anh duyệt Q-175): SO SÁNH NHÂN VIÊN.
-- Màn «So sánh nhân viên» của Khối Kinh doanh, chạy ở Tổng quan công ty (T1, mọi cơ sở trong phạm vi) và Chi tiết cơ sở (T2, một cơ sở).
-- Mỗi nhân viên một dòng, đủ 4 mục tiêu tháng (HS mới, DS mới, Tỉ lệ tái tục, DS tái tục), tỉ lệ chốt sau test, cơ hội đang giữ.
-- Làm gì:
--   (1) app.bckd_renew_staff: tỉ lệ tái tục và mục tiêu tỉ lệ theo NGƯỜI PHỤ TRÁCH phiếu trong kỳ (cùng cách của mig 1075, 1088).
--   (2) app.bckd_staff_targets4: mục tiêu ba số tiền, học sinh theo nhân viên (như mig 925).
--   (3) app.bckd_staff_compare_body: ghép các khối thành mảng nhân viên và dòng tổng.
--   (4) app.report_staff_compare: hàm màn gọi; kiểm quyền như app.report_business (app.bckd_scope).
-- Luật chung:
--   - HS mới, DS mới, DS tái tục của nhân viên: cùng số của chiều «Nhân viên» màn Doanh số, HS mới (app.bckd_sale_dims, mig 1076),
--     để hai màn khớp nhau (HS mới đếm học sinh khác nhau, không đếm dòng ghi danh như thẻ cũ mig 925).
--   - Tỉ lệ tái tục = phiếu đã chốt ÷ phiếu đến lượt; phiếu đến lượt = phiếu tái tục có tháng đến hạn trong kỳ, trừ phiếu dừng học
--     (L5 DUNG_HOC, Q-84); chia theo người phụ trách phiếu (app.upsale_ticket.owner_id). Như get_sales_targets (mig 1075) và
--     bảng tái tục sớm theo nhân viên (mig 1088): một cách tính, không viết công thức thứ hai (Chat 12:30).
--   - Mục tiêu tỉ lệ (phần nghìn, mig 1075) của kỳ nhiều tháng: trung bình có trọng số theo phiếu đến lượt của từng tháng, như
--     app.bckd_renew_rate_target; tháng không có phiếu không vào. Không có phiếu cả kỳ thì null, như dòng tổng (Ra soát 12:43).
--   - Trạng thái: ba số cộng dồn so NHỊP mục tiêu (app.bckd_status_pace, như mig 925); tỉ lệ tái tục không cộng dồn theo ngày nên so
--     thẳng mục tiêu: % đạt = tỉ lệ ÷ mục tiêu, cùng ngưỡng bc_pace_good_pct / bc_pace_warn_pct, đủ cỡ mẫu bc_min_sample.
--   - Dòng tổng: số của CẢ phạm vi (kể cả đơn, phiếu không có nhân viên; màn ghi «Cả cơ sở» / «Cả công ty», không phải cộng các dòng), mục tiêu cộng mọi nhân viên, mục tiêu tỉ lệ của
--     app.bckd_renew_rate_target. Tỉ lệ chốt sau test và cơ hội đang giữ: cộng các dòng nhân viên.
-- Quyền: chỉ app.report_staff_compare cấp cho authenticated; trong hàm gọi app.bckd_scope (BC_KD_TONG_QUAN hoặc BC_KD_CO_SO · Xem).
-- Tham số mới: không. Bảng mới: không.
-- Chỉ mục: không thêm. Phiếu đọc qua app.bckd_e_tickets (chỉ mục upsale_ticket mig 929), upsale_ticket theo khoá chính;
--   app.sales_target theo sales_target_key_uidx (branch_id, target_month, ...); các hàm của mig 1076 như ghi ở đó.
select set_config('hmt.migration', 'on', false);

-- ---------------------------------------------------------------------------
-- (1) Tỉ lệ tái tục theo người phụ trách phiếu trong kỳ.
-- Ai gọi: app.bckd_staff_compare_body (nội bộ, không cấp cho ai). Đầu vào: kỳ, các cơ sở.
-- Kết quả: (người phụ trách; null = phiếu chưa ai phụ trách, phiếu đến lượt, đã chốt, mục tiêu tỉ lệ %).
-- ---------------------------------------------------------------------------
create or replace function app.bckd_renew_staff(p_from date, p_to date, p_branches uuid[])
returns table (owner_id uuid, due bigint, chot bigint, target_pct numeric)
language sql
stable
security definer
set search_path = ''
as $$
  with w as (
    -- Luật: phiếu đến lượt của từng tháng trong kỳ, trừ dừng học (Q-84); theo cơ sở, người phụ trách, tháng.
    select t.branch_id, u.owner_id, t.due_month, count(*) as n, count(*) filter (where t.outcome = 'CHOT') as chot
      from app.bckd_e_tickets(p_branches) t
      join app.upsale_ticket u on u.id = t.ticket_id
     where t.outcome <> 'DUNG'
       and t.due_month between date_trunc('month', p_from)::date and p_to
     group by t.branch_id, u.owner_id, t.due_month),
  g as (
    -- Luật: mục tiêu tỉ lệ của nhân viên ở từng (cơ sở, tháng), trọng số = phiếu đến lượt tháng đó (như bckd_renew_rate_target).
    select s.user_id, s.value, coalesce(w.n, 0) as n
      from app.sales_target s
      left join w on w.branch_id = s.branch_id and w.owner_id = s.user_id and w.due_month = s.target_month
     where s.kind = 'TI_LE_TAI_TUC' and s.value > 0
       and s.target_month between date_trunc('month', p_from)::date and p_to
       and s.branch_id = any (p_branches)),
  gt as (
    select g.user_id,
           round(sum(g.value * g.n) / nullif(sum(g.n), 0) / 10.0, 1) as target_pct -- allow-number: phần nghìn → %, một chữ số lẻ
      from g group by g.user_id),
  r as (select w.owner_id, sum(w.n)::bigint as due, sum(w.chot)::bigint as chot from w group by w.owner_id)
  select coalesce(r.owner_id, gt.user_id), coalesce(r.due, 0), coalesce(r.chot, 0), gt.target_pct
    from r full join gt on gt.user_id = r.owner_id;
$$;
revoke execute on function app.bckd_renew_staff(date, date, uuid[]) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- (2) Mục tiêu HS mới, DS mới, DS tái tục theo nhân viên trong kỳ.
-- Ai gọi: app.bckd_staff_compare_body. Kết quả: (nhân viên, ba mục tiêu; 0 khi chưa đặt).
-- Luật (như mig 925): cộng mục tiêu các tháng từ tháng của ngày đầu tới tháng của ngày cuối, ở các cơ sở đang xem.
-- ---------------------------------------------------------------------------
create or replace function app.bckd_staff_targets4(p_from date, p_to date, p_branches uuid[])
returns table (user_id uuid, hs_t bigint, new_t bigint, renew_t bigint)
language sql
stable
security definer
set search_path = ''
as $$
  select s.user_id,
         coalesce(sum(s.value) filter (where s.kind = 'HS_MOI'), 0)::bigint,
         coalesce(sum(s.value) filter (where s.kind = 'DS_MOI'), 0)::bigint,
         coalesce(sum(s.value) filter (where s.kind = 'DS_TAI_TUC'), 0)::bigint
    from app.sales_target s
   where s.branch_id = any (p_branches)
     and s.kind in ('HS_MOI', 'DS_MOI', 'DS_TAI_TUC')
     and s.target_month between date_trunc('month', p_from)::date and date_trunc('month', p_to)::date
   group by s.user_id;
$$;
revoke execute on function app.bckd_staff_targets4(date, date, uuid[]) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- (3b) Một dòng kết quả (nhân viên hoặc tổng) kèm trạng thái. Tách riêng (khai trước thân để thân gọi được) để dòng nhân viên và dòng tổng chấm cùng một luật.
-- Đầu vào: số đạt, mục tiêu (null: chưa đặt), phiếu đến lượt và đã chốt, hệ số nhịp (ngày đã qua ÷ số ngày), cơ sở của ngưỡng.
-- ---------------------------------------------------------------------------
create or replace function app.bckd_staff_compare_row(p_id uuid, p_name text, p_hs numeric, p_hs_t numeric, p_new numeric, p_new_t numeric,
                                                      p_renew numeric, p_renew_t numeric, p_due numeric, p_chot numeric, p_rate_t numeric,
                                                      p_tested numeric, p_closed numeric, p_open numeric, p_pace numeric, p_branch uuid)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select jsonb_build_object(
    'key', p_id, 'name', p_name,
    'hs', p_hs, 'hs_target', p_hs_t, 'new', p_new, 'new_target', p_new_t, 'renew', p_renew, 'renew_target', p_renew_t,
    'rate', app.bckd_pct(p_chot, p_due), 'rate_due', p_due, 'rate_chot', p_chot, 'rate_target', p_rate_t,
    'tested', p_tested, 'closed', p_closed, 'open', p_open,
    -- Luật: ba số cộng dồn so nhịp mục tiêu (như mig 925).
    'hs_status', app.bckd_status_pace(p_hs, p_hs_t * p_pace, p_branch),
    'new_status', app.bckd_status_pace(p_new, p_new_t * p_pace, p_branch),
    'renew_status', app.bckd_status_pace(p_renew, p_renew_t * p_pace, p_branch),
    -- Luật: tỉ lệ so thẳng mục tiêu (không theo nhịp), đủ cỡ mẫu phiếu đến lượt.
    'rate_status', case when coalesce(p_rate_t, 0) <= 0 or p_due = 0 then null
                        else app.bckd_rate_status(app.bckd_pct(p_chot, p_due) * 100 / p_rate_t, p_due::integer, -- allow-number: phần trăm
                                                  app.get_setting_int('bc_pace_good_pct', p_branch),
                                                  app.get_setting_int('bc_pace_warn_pct', p_branch), true, p_branch) end);
$$;
revoke execute on function app.bckd_staff_compare_row(uuid, text, numeric, numeric, numeric, numeric, numeric, numeric, numeric, numeric,
                                                      numeric, numeric, numeric, numeric, numeric, uuid) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- (3) Thân kết quả của hàm màn.
-- Ai gọi: app.report_staff_compare sau khi kiểm quyền. Kết quả: {staff: [...], total: {...}}.
-- Mỗi nhân viên: key, name, hs, hs_target, new, new_target, renew, renew_target, rate (%), rate_due, rate_chot, rate_target (%),
--   tested, closed (HS mới sau test), open (cơ hội đang giữ), hs_status, new_status, renew_status, rate_status.
-- Luật:
--   - Nhân viên vào bảng khi có số hoặc mục tiêu trong kỳ, hoặc đang giữ cơ hội; xếp theo tên.
--   - Mục tiêu chưa đặt trả null (giao diện ghi «chưa có mục tiêu»), không chấm trạng thái.
--   - Ngưỡng của cơ sở khi xem một cơ sở; giá trị chung khi xem nhiều cơ sở.
-- ---------------------------------------------------------------------------
create or replace function app.bckd_staff_compare_body(p_from date, p_to date, p_branches uuid[])
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  with sb as (select case when cardinality(p_branches) = 1 then p_branches[1] end as b),
       dy as (select d.days_elapsed::numeric / nullif(d.days_total, 0) as k from app.bckd_days(p_from, p_to) d),
       -- Luật: HS mới, DS mới, DS tái tục như chiều «Nhân viên» của màn Doanh số (mig 1076); k null = đơn không có nhân viên.
       ds as (select d.k::uuid as id, d.hs, d.rev_new as nw, d.rev_renew + d.rev_out as rn
                from app.bckd_sale_dims(p_from, p_to, p_branches) d where d.dim = 'staff'),
       tg as (select * from app.bckd_staff_targets4(p_from, p_to, p_branches)),
       rw as (select * from app.bckd_renew_staff(p_from, p_to, p_branches)),
       te as (select * from app.bckd_sale_staff_test(p_from, p_to, p_branches)),
       op as (select * from app.bckd_sale_staff_open(p_branches) where staff_id is not null),
       ids as (select id from ds where id is not null union select user_id from tg union select owner_id from rw where owner_id is not null
               union select staff_id from te union select staff_id from op),
       sr as (
         select i.id, u.display_name as name,
                coalesce(ds.hs, 0) as hs, nullif(tg.hs_t, 0) as hs_t,
                coalesce(ds.nw, 0) as nw, nullif(tg.new_t, 0) as nw_t,
                coalesce(ds.rn, 0) as rn, nullif(tg.renew_t, 0) as rn_t,
                coalesce(rw.due, 0) as due, coalesce(rw.chot, 0) as chot, rw.target_pct as rate_t,
                coalesce(te.tested, 0) as tested, coalesce(te.hs, 0) as closed, coalesce(op.open_opps, 0) as open
           from ids i
           join app.user_account u on u.id = i.id
           left join ds on ds.id = i.id
           left join tg on tg.user_id = i.id
           left join rw on rw.owner_id = i.id
           left join te on te.staff_id = i.id
           left join op on op.staff_id = i.id),
       tot as (
         select (select coalesce(sum(hs), 0) from ds) as hs, (select nullif(sum(hs_t), 0) from tg) as hs_t,
                (select coalesce(sum(nw), 0) from ds) as nw, (select nullif(sum(new_t), 0) from tg) as nw_t,
                (select coalesce(sum(rn), 0) from ds) as rn, (select nullif(sum(renew_t), 0) from tg) as rn_t,
                (select coalesce(sum(due), 0) from rw) as due, (select coalesce(sum(chot), 0) from rw) as chot,
                (select x.target_pct from app.bckd_renew_rate_target(p_from, p_to, p_branches) x where x.branch_id is null) as rate_t,
                (select coalesce(sum(tested), 0) from sr) as tested, (select coalesce(sum(closed), 0) from sr) as closed,
                (select coalesce(sum(open), 0) from sr) as open)
  select jsonb_build_object(
    'staff', coalesce((
      select jsonb_agg(app.bckd_staff_compare_row(r.id, r.name, r.hs, r.hs_t, r.nw, r.nw_t, r.rn, r.rn_t, r.due, r.chot, r.rate_t,
                                                  r.tested, r.closed, r.open, dy.k, sb.b) order by r.name, r.id)
        from sr r), '[]'::jsonb),
    'total', (select app.bckd_staff_compare_row(null::uuid, null::text, t.hs, t.hs_t, t.nw, t.nw_t, t.rn, t.rn_t, t.due, t.chot, t.rate_t,
                                                t.tested, t.closed, t.open, dy.k, sb.b) from tot t))
    from sb cross join dy;
$$;
revoke execute on function app.bckd_staff_compare_body(date, date, uuid[]) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- (4) Hàm màn «So sánh nhân viên».
-- Ai gọi: người có quyền Báo cáo Tổng quan · Xem (T1) hoặc Chi tiết cơ sở · Xem ở cơ sở đó (T2), qua app.bckd_scope.
-- Đầu vào: tầng ('T1', 'T2'), kỳ (từ, đến), cơ sở (T2). Kết quả: {meta, staff, total}.
-- Lỗi: HMT_BAO_CAO_KHOANG_NGAY_SAI và lỗi quyền, tầng của app.bckd_scope.
-- ---------------------------------------------------------------------------
create or replace function app.report_staff_compare(p_tier text, p_from date, p_to date, p_branch uuid default null)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_branches uuid[] := app.bckd_scope(p_tier, p_branch);
  v_d record;
begin
  -- Luật: khoảng ngày bắt buộc, ngày đến không trước ngày từ (như app.report_business).
  if p_from is null or p_to is null or p_to < p_from then
    perform app.raise_error('HMT_BAO_CAO_KHOANG_NGAY_SAI', 'Khoảng ngày không hợp lệ: ngày đến phải sau hoặc bằng ngày từ.');
  end if;
  select * into v_d from app.bckd_days(p_from, p_to);
  return jsonb_build_object(
    'meta', jsonb_build_object('tier', p_tier, 'from', p_from, 'to', p_to, 'days_total', v_d.days_total, 'days_elapsed', v_d.days_elapsed,
                               'as_of', (now() at time zone 'Asia/Ho_Chi_Minh')::date, 'branches', to_jsonb(v_branches)))
    || app.bckd_staff_compare_body(p_from, p_to, v_branches);
end;
$$;
revoke execute on function app.report_staff_compare(text, date, date, uuid) from public, anon;
grant execute on function app.report_staff_compare(text, date, date, uuid) to authenticated;

select set_config('hmt.migration', '', false);
