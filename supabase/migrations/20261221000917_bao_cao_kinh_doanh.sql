-- Migration 917 (Code A, 21/12/2026, mức CAO): BÁO CÁO KHỐI KINH DOANH, hàm chung + chỉ số 1–8 + quyền. Chỉ dữ liệu, chưa giao diện.
-- Thiết kế đã duyệt: HOP-THU/BC-THIET-KE-DU-LIEU.md mục A (Chat 15:05, QUYET-DINH-ANH 15:26), concept bc-concept/CONCEPT-BAO-CAO-KINH-DOANH-v1.md.
-- Quyết định: Q-83 (doanh số = đơn đã duyệt theo ngày duyệt, huỷ trừ vào ngày huỷ; đã thu là dòng phụ), Q-85 (L8D đếm riêng «+n chốt ngoài
--   hệ thống», không vào HS mới, doanh số), Q-86 (nhịp theo ngày lịch), Q-87 (ngưỡng là tham số), Q-88 (nhân viên xem đủ số của cơ sở mình,
--   kể cả của đồng nghiệp); A6 1–6 (Chat 15:05): system_avg ở T2 cho mọi người; phễu 5 bước từ L1; ngưỡng so trung bình hệ thống ≥5 điểm chú ý,
--   ≥10 điểm xấu; TAI_TUC_NGOAI vào doanh số tái tục, không vào HS mới; đơn huỷ trừ cả HS và doanh số; phễu giữ dữ liệu nạp, có tuỳ chọn bỏ.
-- Làm gì:
--  (1) Hai phân hệ quyền: BC_KD_CO_SO (Tầng 2, chi tiết một cơ sở) và BC_KD_TONG_QUAN (Tầng 1, tổng quan công ty), qua app.save_permission_matrix.
--  (2) Tham số ngưỡng (setting_def, nhóm BAO_CAO). Cơ hội mất hiện theo từng lý do, KHÔNG chia «phía mình / phía khách» (anh bác 15:41, thư Chat 15:46).
--  (3) Hàm phạm vi app.bckd_scope, kỳ so sánh app.bckd_compare_range, các tập nền (đơn, dòng đơn, nhóm cơ hội, phiếu test, mục tiêu).
--  (4) Hai phần: KET_QUA (chỉ số 1–4) và TUYEN_SINH (chỉ số 5–8). Hai phần TAI_TUC, LOP do mig 918 viết (chỗ nối Mục C, Chat 15:46):
--      app.bckd_section_e(p_tier, p_from, p_to, p_cmp_from, p_cmp_to, p_branches, p_branch, p_sections) → {M09…M16}; hàm chung gọi khi đã có,
--      chưa có thì báo lỗi HMT_BAO_CAO_PHAN_CHUA_CO. Hàm chấm trạng thái chung app.bckd_rate_status làm ở đây, 918 dùng lại.
--  (5) app.report_business(tầng, phần, từ, đến, cơ sở, so với, bỏ dữ liệu nạp) → jsonb. MỘT lần gọi cho MỘT phần (luật Hiệu năng).
-- Khuôn kết quả (chung 16 chỉ số): {meta, metrics: {<mã>: {value, cmp, target, pace_target, forecast, status, n, by_branch, system_avg, by_dim, series}}}.
--   T1: value = cả hệ thống người xem được, by_branch = từng cơ sở (cùng thang). T2: value = một cơ sở, system_avg = số chung hệ thống, by_dim theo chiều.
--   status: 'TOT' | 'CHU_Y' | 'XAU' | null (chưa đủ mẫu, chưa có mục tiêu, chỉ số không có ngưỡng). Mọi tỉ lệ là phần trăm một chữ số lẻ.
-- Quyền: hàm security definer, tự lọc theo mảng cơ sở đã kiểm quyền (không dựa RLS của người gọi: nhân viên Tuyển sinh theo RLS chưa chắc
--   đọc được đơn, phiếu test của đồng nghiệp, trong khi Q-88 cho xem đủ).
select set_config('hmt.migration', 'on', false);

-- ---------------------------------------------------------------------------
-- (1) Phân hệ quyền
-- ---------------------------------------------------------------------------
insert into app.catalog_item (catalog_code, code, name, sort_order) values
  ('PERM_MODULE', 'BC_KD_CO_SO', 'Báo cáo Kinh doanh · Chi tiết cơ sở', 27),
  ('PERM_MODULE', 'BC_KD_TONG_QUAN', 'Báo cáo Kinh doanh · Tổng quan công ty', 28);

-- ---------------------------------------------------------------------------
-- (2) Tham số ngưỡng (Q-87, A6.3). Ghi đè được theo cơ sở.
-- ---------------------------------------------------------------------------
insert into app.setting_def
  (key, name, value_type, unit, min_value, max_value, value, allow_branch_override, module, legacy_ref, description)
values
  ('bc_pace_good_pct', 'Báo cáo: nhịp đạt mục tiêu, mức tốt', 'INT', '%', 1, 200, '100', true, 'BAO_CAO', null,
   'Số so mục tiêu đến hôm nay (mục tiêu × ngày đã qua ÷ số ngày của kỳ) từ mức này trở lên thì chấm tốt.'),
  ('bc_pace_warn_pct', 'Báo cáo: nhịp đạt mục tiêu, mức chú ý', 'INT', '%', 1, 200, '90', true, 'BAO_CAO', null,
   'Số so mục tiêu đến hôm nay từ mức này tới dưới mức tốt thì chấm chú ý; thấp hơn thì chấm xấu.'),
  ('bc_min_sample', 'Báo cáo: cỡ mẫu tối thiểu để chấm tỉ lệ', 'INT', 'mẫu', 1, 1000, '20', true, 'BAO_CAO', null,
   'Tỉ lệ có mẫu số nhỏ hơn số này thì không chấm trạng thái, giao diện ghi «chưa đủ mẫu».'),
  ('bc_avg_warn_pp', 'Báo cáo: kém trung bình hệ thống, mức chú ý', 'INT', 'điểm %', 1, 100, '5', true, 'BAO_CAO', null,
   'Tỉ lệ của cơ sở kém trung bình hệ thống từ chừng này điểm phần trăm thì chấm chú ý.'),
  ('bc_avg_bad_pp', 'Báo cáo: kém trung bình hệ thống, mức xấu', 'INT', 'điểm %', 1, 100, '10', true, 'BAO_CAO', null,
   'Tỉ lệ của cơ sở kém trung bình hệ thống từ chừng này điểm phần trăm thì chấm xấu.'),
  ('bc_discount_gap_pp', 'Báo cáo: chiết khấu cao hơn trung bình cơ sở', 'INT', 'điểm %', 1, 100, '3', true, 'BAO_CAO', null,
   '% chiết khấu của một nhân viên cao hơn trung bình cơ sở từ chừng này điểm phần trăm thì chấm xấu.');
select set_config('hmt.migration', '', false);

select app.save_permission_matrix(
  app.permission_current_version(),
  (select jsonb_agg(jsonb_build_object('role', v.role, 'module', v.module, 'action', 'XEM', 'scope', v.scope))
     from (values
       ('ADMIN', 'BC_KD_CO_SO', 'TOAN_HE_THONG'),
       ('BRANCH_MANAGER', 'BC_KD_CO_SO', 'CO_SO'),
       ('SALES', 'BC_KD_CO_SO', 'CO_SO'),
       ('CSKH', 'BC_KD_CO_SO', 'CO_SO'),
       -- Luật R-V2-09: ba vai trò Marketing quyền như Tuyển sinh, phạm vi tất cả cơ sở (Cơ sở của Tuyển sinh đổi thành Toàn hệ thống).
       ('MARKETER', 'BC_KD_CO_SO', 'TOAN_HE_THONG'),
       ('MARKETING', 'BC_KD_CO_SO', 'TOAN_HE_THONG'),
       ('MARKETING_MANAGER', 'BC_KD_CO_SO', 'TOAN_HE_THONG'),
       ('ADMIN', 'BC_KD_TONG_QUAN', 'TOAN_HE_THONG'),
       -- Concept mục 7: Trưởng cơ sở thấy cả Tổng quan công ty.
       ('BRANCH_MANAGER', 'BC_KD_TONG_QUAN', 'TOAN_HE_THONG'),
       -- Anh chốt 16:32 21/12: ba vai Marketing xem mọi cơ sở, có cả Tổng quan công ty.
       ('MARKETER', 'BC_KD_TONG_QUAN', 'TOAN_HE_THONG'),
       ('MARKETING', 'BC_KD_TONG_QUAN', 'TOAN_HE_THONG'),
       ('MARKETING_MANAGER', 'BC_KD_TONG_QUAN', 'TOAN_HE_THONG')
     ) as v(role, module, scope)),
  'Mig 917: Báo cáo Khối Kinh doanh. Chi tiết cơ sở: Admin toàn hệ thống, nhân viên khối kinh doanh cơ sở mình (Q-88), ba vai Marketing tất cả cơ sở (R-V2-09); Tổng quan công ty: Admin, Trưởng cơ sở, ba vai Marketing (anh chốt 16:32 21/12).');

-- ---------------------------------------------------------------------------
-- (3a) Phạm vi người xem. Ai gọi: app.report_business (không cấp cho ai).
-- Đầu vào: tầng 'T1' | 'T2'; cơ sở chọn (T2 bắt buộc). Kết quả: mảng cơ sở được tính.
-- Luật: T1 đọc quyền BC_KD_TONG_QUAN · Xem, T2 đọc BC_KD_CO_SO · Xem; không có → HMT_KHONG_CO_QUYEN.
-- Luật: phạm vi Toàn hệ thống = mọi cơ sở đang hoạt động; phạm vi Cơ sở = app.my_branch_ids() (cơ sở chính + thành viên cơ sở, mig 861).
--   Phạm vi khác (Của tôi…) không dùng cho báo cáo này (Q-88) → HMT_KHONG_CO_QUYEN.
-- Luật: T2 phải chọn đúng một cơ sở (HMT_BAO_CAO_THIEU_CO_SO), cơ sở đó nằm trong phạm vi (HMT_KHONG_CO_QUYEN).
-- ---------------------------------------------------------------------------
create or replace function app.bckd_scope(p_tier text, p_branch uuid)
returns uuid[]
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_scope text;
  v_all uuid[];
begin
  if p_tier not in ('T1', 'T2') or p_tier is null then
    perform app.raise_error('HMT_BAO_CAO_TANG_SAI', 'Loại báo cáo không hợp lệ: chọn Tổng quan công ty hoặc Chi tiết cơ sở.');
  end if;
  v_scope := app.permission_scope(case p_tier when 'T1' then 'BC_KD_TONG_QUAN' else 'BC_KD_CO_SO' end, 'XEM');

  -- Luật: chỉ hai phạm vi Toàn hệ thống và Cơ sở.
  if v_scope = 'TOAN_HE_THONG' then
    v_all := array(select b.id from app.branch b where b.is_active order by b.sort_order, b.code);
  elsif v_scope = 'CO_SO' then
    v_all := coalesce((select app.my_branch_ids()), '{}');
  else
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền xem báo cáo này.');
  end if;

  if p_tier = 'T1' then
    return v_all;
  end if;
  -- Luật: Chi tiết cơ sở phải chọn một cơ sở thuộc phạm vi.
  if p_branch is null then
    perform app.raise_error('HMT_BAO_CAO_THIEU_CO_SO', 'Chọn một cơ sở để xem Chi tiết cơ sở.');
  end if;
  if not (p_branch = any (v_all)) then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn chỉ xem được số liệu của cơ sở mình.');
  end if;
  return array[p_branch];
end;
$$;
revoke execute on function app.bckd_scope(text, uuid) from public, anon, authenticated;

-- (3b) Kỳ so sánh, cùng luật bản Dashboard Tuyển sinh (#1537): 'prev' kỳ trọn trong một tháng bắt đầu ngày 1 → tháng trước từ ngày 1 tới cùng
--   số ngày (không quá ngày cuối tháng); kỳ khác → kỳ liền trước cùng số ngày. 'yoy' lùi đúng một năm.
create or replace function app.bckd_compare_range(p_from date, p_to date, p_cmp text, out cmp_from date, out cmp_to date)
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
revoke execute on function app.bckd_compare_range(date, date, text) from public, anon, authenticated;

-- (3c) Mốc thời gian của một ngày giờ Việt Nam (đầu ngày), dùng để lọc cột timestamptz qua chỉ mục.
create or replace function app.bckd_ts(p_day date)
returns timestamptz
language sql
immutable
set search_path = ''
as $$ select p_day::timestamp at time zone 'Asia/Ho_Chi_Minh' $$;
revoke execute on function app.bckd_ts(date) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- (3d) Sự kiện doanh số trong kỳ. Mỗi đơn tối đa hai sự kiện: +1 ngày duyệt, −1 ngày huỷ (đơn đã duyệt rồi mới huỷ).
-- Luật Q-83: đơn đã duyệt tính vào ngày duyệt (kể cả đơn bị huỷ SAU đó); đơn huỷ sau duyệt trừ vào ngày huỷ. Hàm huỷ đơn (mig 083, 451) chỉ
--   đổi trạng thái và ghi cancelled_at, approved_at còn nguyên.
-- Luật: bỏ đơn đầu kỳ (is_opening, nạp dữ liệu cũ) và đơn mẫu (is_demo), như view doanh số mig 912.
-- Luật loại đơn: TAI_TUC = đơn từ phiếu tái tục; TAI_TUC_NGOAI = đơn từ cơ hội mà có em trên đơn đã có ghi danh từ một đơn khác chưa huỷ
--   (hoặc ghi danh nạp không có đơn) tạo trước lúc duyệt (A6.4: vào doanh số tái tục, không vào HS mới); còn lại MOI.
-- Luật nhân sự: người phụ trách cơ hội (đơn từ cơ hội) hoặc phiếu tái tục.
-- Cột paid_amount (đã thu, dòng phụ) chỉ có ở sự kiện +1: phiếu thu kế toán đã duyệt của đơn, không tính phiếu thu nợ đầu kỳ.
-- ---------------------------------------------------------------------------
create or replace function app.bckd_orders(p_from date, p_to date, p_branches uuid[])
returns table (order_id uuid, branch_id uuid, event_on date, sign integer, sale_kind text, staff_id uuid, source_code text,
               total_amount bigint, paid_amount bigint, line_count integer)
language sql
stable
security definer
set search_path = ''
as $$
  with ev as (
    select o.id, o.branch_id, (o.approved_at at time zone 'Asia/Ho_Chi_Minh')::date as event_on, 1 as sign
      from app.sales_order o
     where o.approved_at >= app.bckd_ts(p_from) and o.approved_at < app.bckd_ts(p_to + 1)
       and o.status_code in ('DA_DUYET', 'HUY') and o.branch_id = any (p_branches)
    union all
    select o.id, o.branch_id, (o.cancelled_at at time zone 'Asia/Ho_Chi_Minh')::date, -1
      from app.sales_order o
     where o.cancelled_at >= app.bckd_ts(p_from) and o.cancelled_at < app.bckd_ts(p_to + 1)
       and o.status_code = 'HUY' and o.approved_at is not null and o.branch_id = any (p_branches))
  select o.id, ev.branch_id, ev.event_on, ev.sign,
         case when o.renewal_ticket_id is not null then 'TAI_TUC'
              when exists (select from app.sales_order_line l
                             join app.enrollment e on e.student_id = l.student_id and e.order_id is distinct from o.id
                             left join app.sales_order eo on eo.id = e.order_id
                            where l.order_id = o.id and l.line_kind = 'ENROL' and l.student_id is not null
                              and e.created_at < o.approved_at
                              and (eo.id is null or (eo.status_code <> 'HUY' and not eo.is_demo))) then 'TAI_TUC_NGOAI'
              else 'MOI' end,
         coalesce(op.owner_id, t.owner_id), op.source_code, o.total_amount,
         case when ev.sign = 1 then coalesce((select sum(r.amount) from app.receipt r
                                               where r.order_id = o.id and r.status_code = 'DA_DUYET' and not r.is_opening_debt), 0)::bigint
              else 0::bigint end,
         -- Đơn huỷ đã tắt is_live các dòng: vẫn đếm dòng của đơn huỷ để trừ đúng số học sinh.
         (select count(*)::int from app.sales_order_line l
           where l.order_id = o.id and l.line_kind = 'ENROL' and (l.is_live or o.status_code = 'HUY'))
    from ev
    join app.sales_order o on o.id = ev.id
    left join app.opportunity op on op.id = o.opportunity_id
    left join app.upsale_ticket t on t.id = o.renewal_ticket_id
   where not o.is_opening and not o.is_demo;
$$;
revoke execute on function app.bckd_orders(date, date, uuid[]) from public, anon, authenticated;

-- (3e) Dòng ghi danh của các sự kiện doanh số (chiều khối, gói, hình thức; % chiết khấu). Cùng dấu với sự kiện.
create or replace function app.bckd_lines(p_from date, p_to date, p_branches uuid[])
returns table (branch_id uuid, sign integer, sale_kind text, staff_id uuid, grade_code text, package_code text, package_name text,
               delivery_mode_code text, gross_amount bigint, discount_amount bigint, line_total bigint)
language sql
stable
security definer
set search_path = ''
as $$
  select e.branch_id, e.sign, e.sale_kind, e.staff_id, l.grade_code, l.package_code, l.package_name, l.delivery_mode_code,
         l.gross_amount, l.discount_amount, l.line_total
    from app.bckd_orders(p_from, p_to, p_branches) e
    join app.sales_order o on o.id = e.order_id
    join app.sales_order_line l on l.order_id = e.order_id
   where l.line_kind = 'ENROL' and (l.is_live or o.status_code = 'HUY');
$$;
revoke execute on function app.bckd_lines(date, date, uuid[]) from public, anon, authenticated;

-- (3f) Mục tiêu tháng (mig 911) của các tháng chạm kỳ, theo cơ sở.
create or replace function app.bckd_targets(p_from date, p_to date, p_branches uuid[])
returns table (branch_id uuid, hs_moi bigint, ds_moi bigint, ds_tai_tuc bigint)
language sql
stable
security definer
set search_path = ''
as $$
  select t.branch_id,
         coalesce(sum(t.value) filter (where t.kind = 'HS_MOI'), 0)::bigint,
         coalesce(sum(t.value) filter (where t.kind = 'DS_MOI'), 0)::bigint,
         coalesce(sum(t.value) filter (where t.kind = 'DS_TAI_TUC'), 0)::bigint
    from app.sales_target t
   where t.target_month between date_trunc('month', p_from)::date and p_to
     and t.branch_id = any (p_branches)
   group by t.branch_id;
$$;
revoke execute on function app.bckd_targets(date, date, uuid[]) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- (3g) Nhóm cơ hội tạo trong kỳ (giờ Việt Nam), đang dùng, không phải mẫu.
-- Luật đường chuẩn mig 910: hạng cao nhất từng đạt L4…L8 (lvl, 0 = chưa đạt L4). Chốt = có đơn từ cơ hội đang Đã duyệt (không đầu kỳ, không mẫu).
-- Luật Q-85: L8D = cơ hội ở nhóm con L8D mà chưa có đơn duyệt («+n chốt ngoài hệ thống»).
-- Luật A6.6: p_skip_imported = true thì bỏ cơ hội nạp từ Sheet (imported_at có giá trị).
-- ---------------------------------------------------------------------------
create or replace function app.bckd_cohort(p_from date, p_to date, p_branches uuid[], p_skip_imported boolean)
returns table (opportunity_id uuid, branch_id uuid, owner_id uuid, source_code text, stage_code text, substage_code text,
               imported boolean, lvl integer, closed boolean, is_l8d boolean)
language sql
stable
security definer
set search_path = ''
as $$
  select o.id, o.branch_id, o.owner_id, o.source_code, o.stage_code, o.substage_code, o.imported_at is not null,
         coalesce(r.lvl, 0), c.closed, o.substage_code = 'L8D' and not c.closed
    from app.opportunity o
    left join lateral (
      select max(case h.to_stage when 'L4' then 4 when 'L5' then 5 when 'L6' then 6 when 'L7' then 7 when 'L8' then 8 end) as lvl -- allow-number: hạng đường chuẩn
        from app.opportunity_stage_history h
       where h.opportunity_id = o.id) r on true
    cross join lateral (
      select exists (select from app.sales_order so
                      where so.opportunity_id = o.id and so.status_code = 'DA_DUYET' and not so.is_opening and not so.is_demo) as closed) c
   where o.record_status = 'DANG_DUNG'
     and o.created_at >= app.bckd_ts(p_from) and o.created_at < app.bckd_ts(p_to + 1)
     and not o.is_demo
     and o.branch_id = any (p_branches)
     and (not p_skip_imported or o.imported_at is null);
$$;
revoke execute on function app.bckd_cohort(date, date, uuid[], boolean) from public, anon, authenticated;

-- (3h) Học sinh đã test trong kỳ: mỗi em một dòng, phiếu test Hoàn thành ĐẦU TIÊN của em có ngày hoàn thành trong kỳ.
-- Học lực: nhóm con xếp loại L6C–L6G gần nhất trong lịch sử của cơ hội của phiếu; không có thì CHUA_PHAN_LOAI (L6A, L6B, nạp cũ).
create or replace function app.bckd_tested(p_from date, p_to date, p_branches uuid[])
returns table (student_id uuid, branch_id uuid, level_code text)
language sql
stable
security definer
set search_path = ''
as $$
  select f.student_id, f.branch_id,
         coalesce((select h.to_substage from app.opportunity_stage_history h
                    where h.opportunity_id = f.opportunity_id and h.to_substage ~ '^L6[C-G]$'
                    order by h.changed_at desc, h.id desc limit 1), 'CHUA_PHAN_LOAI')
    from (select distinct on (t.student_id) t.student_id, t.branch_id, t.opportunity_id, t.completed_at
            from app.student_test t
           where t.status_code in ('COMPLETED', 'COMPLETED_LEGACY') and t.completed_at is not null
             and t.student_id in (select t2.student_id from app.student_test t2
                                   where t2.status_code in ('COMPLETED', 'COMPLETED_LEGACY')
                                     and t2.completed_at >= app.bckd_ts(p_from) and t2.completed_at < app.bckd_ts(p_to + 1)
                                     and t2.branch_id = any (p_branches))
           order by t.student_id, t.completed_at, t.id) f
   where f.completed_at >= app.bckd_ts(p_from) and f.completed_at < app.bckd_ts(p_to + 1)
     and f.branch_id = any (p_branches);
$$;
revoke execute on function app.bckd_tested(date, date, uuid[]) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- (3i) Chấm trạng thái. Không cấp cho ai.
-- app.bckd_pct: a ÷ b theo phần trăm, một chữ số lẻ; b = 0 → null.
-- app.bckd_rate_status (HÀM CHUNG, mig 918 dùng lại): so một số với hai ngưỡng tốt / xấu.
--   Số càng cao càng tốt: ≥ ngưỡng tốt → TOT; ≥ ngưỡng xấu → CHU_Y; thấp hơn → XAU. Số càng thấp càng tốt (p_higher_better = false):
--   ≤ ngưỡng tốt → TOT; ≤ ngưỡng xấu → CHU_Y; cao hơn → XAU. Số trống → null. Mẫu (p_n) nhỏ hơn bc_min_sample → null; p_n trống thì không xét mẫu.
-- app.bckd_status_pace (chỉ số so mục tiêu): % đạt so mục tiêu đến hôm nay, ngưỡng bc_pace_good_pct / bc_pace_warn_pct; không có mục tiêu → null.
-- app.bckd_status_avg (tỉ lệ so trung bình hệ thống, A6.3): kém trung bình dưới bc_avg_warn_pp điểm → TOT, dưới bc_avg_bad_pp → CHU_Y,
--   từ bc_avg_bad_pp trở lên → XAU. p_higher_better = false khi số càng cao càng xấu.
-- ---------------------------------------------------------------------------
create or replace function app.bckd_pct(p_num numeric, p_den numeric)
returns numeric
language sql
immutable
set search_path = ''
as $$ select case when coalesce(p_den, 0) = 0 then null else round(p_num * 100 / p_den, 1) end $$; -- allow-number: phần trăm
revoke execute on function app.bckd_pct(numeric, numeric) from public, anon, authenticated;

create or replace function app.bckd_rate_status(p_value numeric, p_n integer, p_good numeric, p_bad numeric, p_higher_better boolean,
                                                p_branch uuid default null)
returns text
language sql
stable
security definer
set search_path = ''
as $$
  select case when p_value is null or p_good is null or p_bad is null then null
              when p_n is not null and p_n < app.get_setting_int('bc_min_sample', p_branch) then null
              when p_higher_better and p_value >= p_good then 'TOT'
              when p_higher_better and p_value >= p_bad then 'CHU_Y'
              when p_higher_better then 'XAU'
              when p_value <= p_good then 'TOT'
              when p_value <= p_bad then 'CHU_Y'
              else 'XAU' end;
$$;
revoke execute on function app.bckd_rate_status(numeric, integer, numeric, numeric, boolean, uuid) from public, anon, authenticated;

create or replace function app.bckd_status_pace(p_value numeric, p_pace_target numeric, p_branch uuid)
returns text
language sql
stable
security definer
set search_path = ''
as $$
  select case when coalesce(p_pace_target, 0) <= 0 then null
              else app.bckd_rate_status(p_value * 100 / p_pace_target, null, app.get_setting_int('bc_pace_good_pct', p_branch), -- allow-number: phần trăm
                                        app.get_setting_int('bc_pace_warn_pct', p_branch), true, p_branch) end;
$$;
revoke execute on function app.bckd_status_pace(numeric, numeric, uuid) from public, anon, authenticated;

-- Chênh so trung bình (điểm %) theo chiều «tốt»: dương = tốt hơn trung bình. Ngưỡng: kém dưới warn điểm vẫn TOT (mốc mở: −warn không tính).
create or replace function app.bckd_status_avg(p_value numeric, p_avg numeric, p_n bigint, p_branch uuid, p_higher_better boolean)
returns text
language sql
stable
security definer
set search_path = ''
as $$
  select case when p_avg is null then null
              else app.bckd_rate_status(case when p_higher_better then p_value - p_avg else p_avg - p_value end, p_n::integer,
                                        0.05 - app.get_setting_int('bc_avg_warn_pp', p_branch), -- allow-number: kém đúng warn điểm thì chú ý
                                        0.05 - app.get_setting_int('bc_avg_bad_pp', p_branch), true, p_branch) end; -- allow-number: như trên
$$;
revoke execute on function app.bckd_status_avg(numeric, numeric, bigint, uuid, boolean) from public, anon, authenticated;

-- (3j) Mục tiêu đến hôm nay và dự báo cuối kỳ (Q-86, ngày lịch). Ngày đã qua = từ đầu kỳ tới min(cuối kỳ, hôm nay giờ Việt Nam).
--   Kỳ chưa bắt đầu → 0 ngày đã qua. Dự báo chỉ có khi hôm nay nằm trong kỳ: số × số ngày của kỳ ÷ ngày đã qua.
create or replace function app.bckd_days(p_from date, p_to date, out days_total integer, out days_elapsed integer, out running boolean)
language sql
stable
set search_path = ''
as $$
  select p_to - p_from + 1,
         greatest(0, least(p_to, (now() at time zone 'Asia/Ho_Chi_Minh')::date) - p_from + 1),
         (now() at time zone 'Asia/Ho_Chi_Minh')::date between p_from and p_to;
$$;
revoke execute on function app.bckd_days(date, date) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- (4a) Số thô phần Kết quả của MỘT kỳ, theo cơ sở. Không cấp cho ai.
-- Cột: doanh số Mới / Tái tục (phiếu) / Tái tục ngoài phiếu (đã trừ huỷ), đã thu, HS mới (dòng ghi danh của đơn Mới, đã trừ huỷ),
--   tổng giá gốc và chiết khấu của dòng ghi danh (bỏ dòng giá gốc 0, ví dụ đơn nạp không giá), số «+n chốt ngoài hệ thống» (L8D).
-- Luật L8D (Q-85): cơ hội lần đầu vào nhóm con L8D trong kỳ (lịch sử giai đoạn) và chưa có đơn đã duyệt.
-- ---------------------------------------------------------------------------
create or replace function app.bckd_kq_raw(p_from date, p_to date, p_branches uuid[])
returns table (branch_id uuid, rev_new bigint, rev_renew bigint, rev_out bigint, paid bigint, hs_new bigint, gross bigint, discount bigint, l8d bigint)
language sql
stable
security definer
set search_path = ''
as $$
  with o as (select * from app.bckd_orders(p_from, p_to, p_branches)),
       l as (select * from app.bckd_lines(p_from, p_to, p_branches) where gross_amount > 0),
       d as (select o2.branch_id, count(*) as n
               from app.opportunity o2
              where o2.branch_id = any (p_branches) and o2.record_status = 'DANG_DUNG' and not o2.is_demo
                and (select min(h.changed_at) from app.opportunity_stage_history h
                      where h.opportunity_id = o2.id and h.to_substage = 'L8D') >= app.bckd_ts(p_from)
                and (select min(h.changed_at) from app.opportunity_stage_history h
                      where h.opportunity_id = o2.id and h.to_substage = 'L8D') < app.bckd_ts(p_to + 1)
                and not exists (select from app.sales_order so where so.opportunity_id = o2.id and so.status_code = 'DA_DUYET'
                                  and not so.is_opening and not so.is_demo)
              group by o2.branch_id)
  select b.id,
         coalesce((select sum(o.sign * o.total_amount) from o where o.branch_id = b.id and o.sale_kind = 'MOI'), 0)::bigint,
         coalesce((select sum(o.sign * o.total_amount) from o where o.branch_id = b.id and o.sale_kind = 'TAI_TUC'), 0)::bigint,
         coalesce((select sum(o.sign * o.total_amount) from o where o.branch_id = b.id and o.sale_kind = 'TAI_TUC_NGOAI'), 0)::bigint,
         coalesce((select sum(o.paid_amount) from o where o.branch_id = b.id), 0)::bigint,
         coalesce((select sum(o.sign * o.line_count) from o where o.branch_id = b.id and o.sale_kind = 'MOI'), 0)::bigint,
         coalesce((select sum(l.sign * l.gross_amount) from l where l.branch_id = b.id), 0)::bigint,
         coalesce((select sum(l.sign * l.discount_amount) from l where l.branch_id = b.id), 0)::bigint,
         coalesce((select d.n from d where d.branch_id = b.id), 0)::bigint
    from unnest(p_branches) as b(id);
$$;
revoke execute on function app.bckd_kq_raw(date, date, uuid[]) from public, anon, authenticated;

-- (4b) Doanh số 12 tháng tới tháng của p_to (chỉ số 1 Tầng 1, chỉ số 3 đường nhỏ). Kết quả: [{month, new, renew, renew_out, hs_new, target}] cũ trước.
create or replace function app.bckd_revenue_12m(p_to date, p_branches uuid[])
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  with mo as (select g.t::date as m0
                from generate_series(date_trunc('month', p_to) - interval '11 months', date_trunc('month', p_to), interval '1 month') as g(t)),
       o as (select * from app.bckd_orders((date_trunc('month', p_to) - interval '11 months')::date,
                                           (date_trunc('month', p_to) + interval '1 month' - interval '1 day')::date, p_branches)),
       t as (select t.target_month, sum(t.value) filter (where t.kind in ('DS_MOI', 'DS_TAI_TUC')) as v
               from app.sales_target t
              where t.branch_id = any (p_branches) and t.target_month >= (date_trunc('month', p_to) - interval '11 months')::date
              group by t.target_month)
  select jsonb_agg(jsonb_build_object(
           'month', mo.m0,
           'new', coalesce((select sum(o.sign * o.total_amount) from o where o.sale_kind = 'MOI' and date_trunc('month', o.event_on) = mo.m0), 0),
           'renew', coalesce((select sum(o.sign * o.total_amount) from o where o.sale_kind = 'TAI_TUC' and date_trunc('month', o.event_on) = mo.m0), 0),
           'renew_out', coalesce((select sum(o.sign * o.total_amount) from o where o.sale_kind = 'TAI_TUC_NGOAI' and date_trunc('month', o.event_on) = mo.m0), 0),
           'hs_new', coalesce((select sum(o.sign * o.line_count) from o where o.sale_kind = 'MOI' and date_trunc('month', o.event_on) = mo.m0), 0),
           'target', nullif(coalesce((select t.v from t where t.target_month = mo.m0), 0), 0))
         order by mo.m0)
    from mo;
$$;
revoke execute on function app.bckd_revenue_12m(date, uuid[]) from public, anon, authenticated;

-- (4c) Doanh số luỹ kế theo ngày của kỳ (chỉ số 1 Tầng 2). Kết quả: [{day, value}] mỗi ngày từ đầu kỳ tới min(cuối kỳ, hôm nay).
create or replace function app.bckd_revenue_daily(p_from date, p_to date, p_branches uuid[])
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  with o as (select event_on, sum(sign * total_amount) as v from app.bckd_orders(p_from, p_to, p_branches) group by event_on),
       days as (select g.t::date as day
                  from generate_series(p_from, least(p_to, (now() at time zone 'Asia/Ho_Chi_Minh')::date), interval '1 day') as g(t))
  select coalesce(jsonb_agg(jsonb_build_object('day', days.day,
                                               'value', coalesce((select sum(o.v) from o where o.event_on <= days.day), 0))
                            order by days.day), '[]'::jsonb)
    from days;
$$;
revoke execute on function app.bckd_revenue_daily(date, date, uuid[]) from public, anon, authenticated;

-- (4d) Chiều chi tiết của phần Kết quả (chỉ Tầng 2). Kết quả: {M01: {kind, staff, source, grade}, M02: {source, staff}, M03: {package, mode},
--   M04: {staff}}; mỗi chiều [{key, name, value, n?, status?}] số lớn trước.
-- Luật chiều khối của doanh số: tổng tiền dòng ghi danh (line_total) theo khối của dòng; tổng các khối có thể khác tổng tiền đơn khi đơn có điều chỉnh.
-- Luật % chiết khấu theo nhân viên: cao hơn % của cả cơ sở từ bc_discount_gap_pp điểm → XAU, còn lại TOT.
-- ---------------------------------------------------------------------------
create or replace function app.bckd_kq_dims(p_from date, p_to date, p_branch uuid)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  with o as (select * from app.bckd_orders(p_from, p_to, array[p_branch])),
       l as (select * from app.bckd_lines(p_from, p_to, array[p_branch])),
       ld as (select * from l where gross_amount > 0),
       avg_disc as (select app.bckd_pct(sum(sign * discount_amount), sum(sign * gross_amount)) as v from ld)
  select jsonb_build_object(
    'M01', jsonb_build_object(
      'kind', (select jsonb_agg(jsonb_build_object('key', k.code, 'value', coalesce((select sum(o.sign * o.total_amount) from o where o.sale_kind = k.code), 0))
                                order by k.ord)
                 from (values ('MOI', 1), ('TAI_TUC', 2), ('TAI_TUC_NGOAI', 3)) as k(code, ord)), -- allow-number: thứ tự hiển thị cố định
      'staff', (select coalesce(jsonb_agg(jsonb_build_object('key', x.k, 'name', u.display_name, 'value', x.v) order by x.v desc), '[]'::jsonb)
                  from (select o.staff_id as k, sum(o.sign * o.total_amount) as v from o group by o.staff_id) x
                  left join app.user_account u on u.id = x.k),
      'source', (select coalesce(jsonb_agg(jsonb_build_object('key', x.k, 'name', i.name, 'value', x.v) order by x.v desc), '[]'::jsonb)
                   from (select o.source_code as k, sum(o.sign * o.total_amount) as v from o group by o.source_code) x
                   left join app.catalog_item i on i.catalog_code = 'SOURCE' and i.code = x.k),
      'grade', (select coalesce(jsonb_agg(jsonb_build_object('key', x.k, 'name', i.name, 'value', x.v) order by x.v desc), '[]'::jsonb)
                  from (select l.grade_code as k, sum(l.sign * l.line_total) as v from l group by l.grade_code) x
                  left join app.catalog_item i on i.catalog_code = 'PRODUCT_GRADE' and i.code = x.k)),
    'M02', jsonb_build_object(
      'source', (select coalesce(jsonb_agg(jsonb_build_object('key', x.k, 'name', i.name, 'value', x.v) order by x.v desc), '[]'::jsonb)
                   from (select o.source_code as k, sum(o.sign * o.line_count) as v from o where o.sale_kind = 'MOI' group by o.source_code) x
                   left join app.catalog_item i on i.catalog_code = 'SOURCE' and i.code = x.k),
      'staff', (select coalesce(jsonb_agg(jsonb_build_object('key', x.k, 'name', u.display_name, 'value', x.v) order by x.v desc), '[]'::jsonb)
                  from (select o.staff_id as k, sum(o.sign * o.line_count) as v from o where o.sale_kind = 'MOI' group by o.staff_id) x
                  left join app.user_account u on u.id = x.k)),
    'M03', jsonb_build_object(
      'package', (select coalesce(jsonb_agg(jsonb_build_object('key', x.k, 'name', x.nm, 'value', round(x.v / nullif(x.n, 0)), 'n', x.n) order by x.n desc), '[]'::jsonb)
                    from (select l.package_code as k, max(l.package_name) as nm, sum(l.sign * l.line_total) as v, sum(l.sign) as n
                            from l where l.sale_kind = 'MOI' group by l.package_code) x),
      'mode', (select coalesce(jsonb_agg(jsonb_build_object('key', x.k, 'name', i.name, 'value', round(x.v / nullif(x.n, 0)), 'n', x.n) order by x.n desc), '[]'::jsonb)
                 from (select l.delivery_mode_code as k, sum(l.sign * l.line_total) as v, sum(l.sign) as n
                         from l where l.sale_kind = 'MOI' group by l.delivery_mode_code) x
                 left join app.catalog_item i on i.catalog_code = 'STUDY_MODE' and i.code = x.k)),
    'M04', jsonb_build_object(
      'staff', (select coalesce(jsonb_agg(jsonb_build_object('key', x.k, 'name', u.display_name, 'value', x.v, 'n', x.n,
                                                             'status', case when x.v is null or a.v is null then null
                                                                            when x.v - a.v >= app.get_setting_int('bc_discount_gap_pp', p_branch) then 'XAU'
                                                                            else 'TOT' end)
                                          order by x.v desc nulls last), '[]'::jsonb)
                  from (select ld.staff_id as k, app.bckd_pct(sum(ld.sign * ld.discount_amount), sum(ld.sign * ld.gross_amount)) as v, sum(ld.sign) as n
                          from ld group by ld.staff_id) x
                  cross join avg_disc a
                  left join app.user_account u on u.id = x.k)));
$$;
revoke execute on function app.bckd_kq_dims(date, date, uuid) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- (4e) Phần KẾT QUẢ (chỉ số 1–4). Không cấp cho ai; app.report_business gọi sau khi kiểm quyền.
-- Đầu vào: tầng, kỳ, kỳ so sánh, cơ sở được tính (T1: mọi cơ sở người xem được; T2: một cơ sở), mọi cơ sở đang hoạt động (system_avg ở T2).
-- Kết quả: {notes, M01_DOANH_SO, M02_HS_MOI, M03_DS_TREN_HS_MOI, M04_CHIET_KHAU} theo khuôn chung.
-- Luật mục tiêu đến hôm nay: mục tiêu × ngày đã qua ÷ số ngày của kỳ (Q-86). Dự báo: số × số ngày ÷ ngày đã qua, chỉ khi kỳ đang chạy.
-- Luật chỉ số 3: DS Mới ÷ HS mới (làm tròn đồng). Chỉ số 4: Σ chiết khấu ÷ Σ giá gốc dòng ghi danh. Hai chỉ số này chưa có ngưỡng (status null).
-- Mỗi tập (số theo cơ sở, chiều, 12 tháng) chỉ tính một lần: CTE dùng nhiều lần được Postgres tính một lần; phần của T1/T2 nằm trong CASE nên
--   tầng kia không tính.
-- ---------------------------------------------------------------------------
create or replace function app.bckd_section_ket_qua(p_tier text, p_from date, p_to date, p_cf date, p_ct date, p_branches uuid[], p_all uuid[])
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  with dy as (select * from app.bckd_days(p_from, p_to)),
       r as materialized (
         select c.branch_id, c.rev_new + c.rev_renew + c.rev_out as rev, c.rev_new, c.rev_renew, c.rev_out, c.paid, c.hs_new as hs,
                c.gross, c.discount as disc, c.l8d,
                p.rev_new + p.rev_renew + p.rev_out as c_rev, p.rev_new as c_new, p.hs_new as c_hs, p.gross as c_gross, p.discount as c_disc,
                coalesce(t.hs_moi, 0) as t_hs, coalesce(t.ds_moi, 0) + coalesce(t.ds_tai_tuc, 0) as t_ds
           from app.bckd_kq_raw(p_from, p_to, p_branches) c
           join app.bckd_kq_raw(p_cf, p_ct, p_branches) p on p.branch_id = c.branch_id
           left join app.bckd_targets(p_from, p_to, p_branches) t on t.branch_id = c.branch_id),
       rr as (select r.*, round(nullif(r.t_ds, 0) * dy.days_elapsed::numeric / dy.days_total) as pace_ds,
                     round(nullif(r.t_hs, 0) * dy.days_elapsed::numeric / dy.days_total, 1) as pace_hs
                from r, dy),
       tot as (select sum(rev) as rev, sum(rev_new) as rev_new, sum(rev_renew) as rev_renew, sum(rev_out) as rev_out, sum(paid) as paid,
                      sum(hs) as hs, sum(gross) as gross, sum(disc) as disc, sum(l8d) as l8d, sum(c_rev) as c_rev, sum(c_new) as c_new,
                      sum(c_hs) as c_hs, sum(c_gross) as c_gross, sum(c_disc) as c_disc,
                      nullif(sum(t_hs), 0) as t_hs, nullif(sum(t_ds), 0) as t_ds
                 from r),
       tt as (select tot.*, round(tot.t_ds * dy.days_elapsed::numeric / dy.days_total) as pace_ds,
                     round(tot.t_hs * dy.days_elapsed::numeric / dy.days_total, 1) as pace_hs,
                     dy.running and dy.days_elapsed > 0 as fc, dy.days_total::numeric / nullif(dy.days_elapsed, 0) as fc_k
                from tot, dy),
       sy as (select case when p_tier = 'T2' then (select jsonb_build_object('rev_new', sum(x.rev_new), 'hs', sum(x.hs_new),
                                                                             'gross', sum(x.gross), 'disc', sum(x.discount))
                                                     from app.bckd_kq_raw(p_from, p_to, p_all) x) end as j),
       dm as (select case when p_tier = 'T2' then app.bckd_kq_dims(p_from, p_to, p_branches[1]) end as j)
  select jsonb_build_object(
    'notes', to_jsonb(array_remove(array[case when tt.t_ds is null and tt.t_hs is null then 'CHUA_CO_MUC_TIEU' end,
                                         case when tt.l8d > 0 then 'L8D' end], null)),
    'M01_DOANH_SO', jsonb_build_object(
      'value', tt.rev, 'cmp', tt.c_rev, 'target', tt.t_ds, 'pace_target', tt.pace_ds,
      'forecast', case when tt.fc then round(tt.rev * tt.fc_k) end,
      'status', app.bckd_status_pace(tt.rev, tt.pace_ds, case when p_tier = 'T2' then p_branches[1] end),
      'parts', jsonb_build_object('new', tt.rev_new, 'renew', tt.rev_renew, 'renew_out', tt.rev_out, 'paid', tt.paid),
      'l8d_count', tt.l8d,
      'by_branch', case when p_tier = 'T1' then (select jsonb_agg(jsonb_build_object(
          'branch_id', x.branch_id, 'value', x.rev, 'cmp', x.c_rev, 'target', nullif(x.t_ds, 0), 'pace_target', x.pace_ds,
          'status', app.bckd_status_pace(x.rev, x.pace_ds, x.branch_id),
          'parts', jsonb_build_object('new', x.rev_new, 'renew', x.rev_renew, 'renew_out', x.rev_out, 'paid', x.paid), 'l8d_count', x.l8d)
          order by array_position(p_branches, x.branch_id)) from rr x) end,
      'by_dim', dm.j -> 'M01',
      'series', jsonb_build_object('daily', case when p_tier = 'T2' then app.bckd_revenue_daily(p_from, p_to, p_branches) end,
                                   'months12', app.bckd_revenue_12m(p_to, p_branches))),
    'M02_HS_MOI', jsonb_build_object(
      'value', tt.hs, 'cmp', tt.c_hs, 'target', tt.t_hs, 'pace_target', tt.pace_hs,
      'forecast', case when tt.fc then round(tt.hs * tt.fc_k) end,
      'status', app.bckd_status_pace(tt.hs, tt.pace_hs, case when p_tier = 'T2' then p_branches[1] end),
      'l8d_count', tt.l8d,
      'by_branch', case when p_tier = 'T1' then (select jsonb_agg(jsonb_build_object(
          'branch_id', x.branch_id, 'value', x.hs, 'cmp', x.c_hs, 'target', nullif(x.t_hs, 0), 'pace_target', x.pace_hs,
          'status', app.bckd_status_pace(x.hs, x.pace_hs, x.branch_id), 'l8d_count', x.l8d)
          order by array_position(p_branches, x.branch_id)) from rr x) end,
      'by_dim', dm.j -> 'M02'),
    'M03_DS_TREN_HS_MOI', jsonb_build_object(
      'value', round(tt.rev_new / nullif(tt.hs, 0)), 'cmp', round(tt.c_new / nullif(tt.c_hs, 0)), 'n', tt.hs, 'status', null,
      'system_avg', round((sy.j ->> 'rev_new')::numeric / nullif((sy.j ->> 'hs')::numeric, 0)),
      'by_branch', case when p_tier = 'T1' then (select jsonb_agg(jsonb_build_object(
          'branch_id', x.branch_id, 'value', round(x.rev_new / nullif(x.hs, 0)), 'cmp', round(x.c_new / nullif(x.c_hs, 0)), 'n', x.hs)
          order by array_position(p_branches, x.branch_id)) from r x) end,
      'by_dim', dm.j -> 'M03'),
    'M04_CHIET_KHAU', jsonb_build_object(
      'value', app.bckd_pct(tt.disc, tt.gross), 'cmp', app.bckd_pct(tt.c_disc, tt.c_gross), 'status', null,
      'system_avg', app.bckd_pct((sy.j ->> 'disc')::numeric, (sy.j ->> 'gross')::numeric),
      'by_branch', case when p_tier = 'T1' then (select jsonb_agg(jsonb_build_object(
          'branch_id', x.branch_id, 'value', app.bckd_pct(x.disc, x.gross), 'cmp', app.bckd_pct(x.c_disc, x.c_gross))
          order by array_position(p_branches, x.branch_id)) from r x) end,
      'by_dim', dm.j -> 'M04'))
    from tt, sy, dm;
$$;
revoke execute on function app.bckd_section_ket_qua(text, date, date, date, date, uuid[], uuid[]) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- (5a) Phễu 5 bước của nhóm cơ hội tạo trong kỳ, theo cơ sở (A6.2): KHACH_MOI = mọi cơ hội của nhóm (L1) → CO_HOI = đạt L4 → HEN_TEST = đạt L5
--   → DA_TEST = đạt L6 → CHOT = có đơn đã duyệt. Luật: cơ hội đã chốt tính đã qua mọi bước trước (như luật đường chuẩn mig 910: vào thẳng L8
--   tính đã qua L4–L7), để phễu không tăng ngược. L8D không vào CHOT (Q-85), đếm riêng; imported = số cơ hội nạp từ Sheet trong nhóm.
-- ---------------------------------------------------------------------------
create or replace function app.bckd_funnel_raw(p_from date, p_to date, p_branches uuid[], p_skip_imported boolean)
returns table (branch_id uuid, n1 bigint, n4 bigint, n5 bigint, n6 bigint, nc bigint, l8d bigint, imported bigint)
language sql
stable
security definer
set search_path = ''
as $$
  select b.id, count(c.opportunity_id),
         count(c.opportunity_id) filter (where c.lvl >= 4 or c.closed), -- allow-number: hạng đường chuẩn L4
         count(c.opportunity_id) filter (where c.lvl >= 5 or c.closed), -- allow-number: hạng đường chuẩn L5
         count(c.opportunity_id) filter (where c.lvl >= 6 or c.closed), -- allow-number: hạng đường chuẩn L6
         count(c.opportunity_id) filter (where c.closed),
         count(c.opportunity_id) filter (where c.is_l8d),
         count(c.opportunity_id) filter (where c.imported)
    from unnest(p_branches) as b(id)
    left join app.bckd_cohort(p_from, p_to, p_branches, p_skip_imported) c on c.branch_id = b.id
   group by b.id;
$$;
revoke execute on function app.bckd_funnel_raw(date, date, uuid[], boolean) from public, anon, authenticated;

-- (5b) Số đạt và tỉ lệ qua từng bước từ 5 số đếm. bckd_steps: [{step, count}]. bckd_rate_obj: {CO_HOI, HEN_TEST, DA_TEST, CHOT} = bước ÷ bước trước.
-- bckd_rates: [{step, value, n, system_avg, status}]; status so trung bình hệ thống (A6.3), mẫu = bước trước.
create or replace function app.bckd_steps(p_n1 numeric, p_n4 numeric, p_n5 numeric, p_n6 numeric, p_nc numeric)
returns jsonb
language sql
immutable
set search_path = ''
as $$
  select jsonb_build_array(jsonb_build_object('step', 'KHACH_MOI', 'count', p_n1), jsonb_build_object('step', 'CO_HOI', 'count', p_n4),
                           jsonb_build_object('step', 'HEN_TEST', 'count', p_n5), jsonb_build_object('step', 'DA_TEST', 'count', p_n6),
                           jsonb_build_object('step', 'CHOT', 'count', p_nc));
$$;
revoke execute on function app.bckd_steps(numeric, numeric, numeric, numeric, numeric) from public, anon, authenticated;

create or replace function app.bckd_rate_obj(p_n1 numeric, p_n4 numeric, p_n5 numeric, p_n6 numeric, p_nc numeric)
returns jsonb
language sql
immutable
set search_path = ''
as $$
  select jsonb_build_object('CO_HOI', app.bckd_pct(p_n4, p_n1), 'HEN_TEST', app.bckd_pct(p_n5, p_n4),
                            'DA_TEST', app.bckd_pct(p_n6, p_n5), 'CHOT', app.bckd_pct(p_nc, p_n6));
$$;
revoke execute on function app.bckd_rate_obj(numeric, numeric, numeric, numeric, numeric) from public, anon, authenticated;

create or replace function app.bckd_rates(p_n1 numeric, p_n4 numeric, p_n5 numeric, p_n6 numeric, p_nc numeric, p_sys jsonb, p_branch uuid)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select jsonb_agg(jsonb_build_object('step', s.step, 'value', app.bckd_pct(s.num, s.den), 'n', s.den,
                                      'system_avg', (p_sys ->> s.step)::numeric,
                                      'status', app.bckd_status_avg(app.bckd_pct(s.num, s.den), (p_sys ->> s.step)::numeric, s.den::bigint, p_branch, true))
                   order by s.ord)
    from (values ('CO_HOI', 1, p_n4, p_n1), ('HEN_TEST', 2, p_n5, p_n4), ('DA_TEST', 3, p_n6, p_n5), ('CHOT', 4, p_nc, p_n6)) as s(step, ord, num, den); -- allow-number: thứ tự hiển thị cố định
$$;
revoke execute on function app.bckd_rates(numeric, numeric, numeric, numeric, numeric, jsonb, uuid) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- (5c) Cơ hội mất của nhóm tạo trong kỳ: mỗi dòng một lượt mất, theo TỪNG lý do (không chia phía mình / phía khách, anh bác 15:41).
-- Luật: KHONG_LIEN_LAC = cơ hội đang ở L2 (theo nhóm con); KHONG_NHU_CAU = đang ở L3 (theo nhóm con); DO_DU = đang dừng ở L7 nhóm con
--   L7D–L7L (Q3 chốt 13:11); HUY_TEST = LƯỢT phiếu test Đã huỷ của cơ hội trong nhóm, theo lý do huỷ (Q4 chốt 13:11).
-- Luật bước rơi: hạng cao nhất từng đạt trên đường chuẩn trước khi rơi (lvl: 7 TU_VAN, 6 DA_TEST, 5 HEN_TEST, 4 CO_HOI, chưa đạt L4 → KHACH_MOI);
--   phiếu test huỷ thì bước rơi là HEN_TEST.
-- ---------------------------------------------------------------------------
create or replace function app.bckd_losses(p_from date, p_to date, p_branches uuid[], p_skip_imported boolean)
returns table (branch_id uuid, grp text, catalog_code text, code text, step text)
language sql
stable
security definer
set search_path = ''
as $$
  with c as (select * from app.bckd_cohort(p_from, p_to, p_branches, p_skip_imported))
  select c.branch_id,
         case c.stage_code when 'L2' then 'KHONG_LIEN_LAC' when 'L3' then 'KHONG_NHU_CAU' else 'DO_DU' end,
         'OPP_SUBSTAGE', c.substage_code,
         case when c.lvl >= 7 then 'TU_VAN' when c.lvl = 6 then 'DA_TEST' when c.lvl = 5 then 'HEN_TEST' -- allow-number: hạng đường chuẩn
              when c.lvl = 4 then 'CO_HOI' else 'KHACH_MOI' end -- allow-number: hạng đường chuẩn
    from c
   where c.substage_code is not null
     and (c.stage_code in ('L2', 'L3') or (c.stage_code = 'L7' and c.substage_code ~ '^L7[D-L]$'))
  union all
  select c.branch_id, 'HUY_TEST', 'TEST_CANCEL_REASON', t.cancel_reason_code, 'HEN_TEST'
    from app.student_test t
    join c on c.opportunity_id = t.opportunity_id
   where t.status_code = 'CANCELLED' and t.cancel_reason_code is not null;
$$;
revoke execute on function app.bckd_losses(date, date, uuid[], boolean) from public, anon, authenticated;

-- (5d) Số HS mới theo cơ sở (đơn Mới, đã trừ huỷ), cho «Tỉ lệ chốt sau test (trong tháng)» = HS mới ÷ HS đã test.
create or replace function app.bckd_hs_new(p_from date, p_to date, p_branches uuid[])
returns table (branch_id uuid, hs bigint)
language sql
stable
security definer
set search_path = ''
as $$
  select b.id, coalesce(sum(o.sign * o.line_count) filter (where o.sale_kind = 'MOI'), 0)::bigint
    from unnest(p_branches) as b(id)
    left join app.bckd_orders(p_from, p_to, p_branches) o on o.branch_id = b.id
   group by b.id;
$$;
revoke execute on function app.bckd_hs_new(date, date, uuid[]) from public, anon, authenticated;

-- (5e) Chiều chi tiết phần Tuyển sinh (chỉ Tầng 2, một cơ sở). Kết quả: {M05: {source}, M06: {staff, source}}; mỗi dòng {key, name, steps|rates}.
-- Q-88: chiều nhân viên hiện đủ đồng nghiệp trong cơ sở.
create or replace function app.bckd_ts_dims(p_from date, p_to date, p_branch uuid, p_skip_imported boolean)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  with c as materialized (select * from app.bckd_cohort(p_from, p_to, array[p_branch], p_skip_imported)),
       g as (select 'source' as dim, c.source_code::text as k, count(*) as n1,
                    count(*) filter (where c.lvl >= 4 or c.closed) as n4, count(*) filter (where c.lvl >= 5 or c.closed) as n5, -- allow-number: hạng đường chuẩn
                    count(*) filter (where c.lvl >= 6 or c.closed) as n6, count(*) filter (where c.closed) as nc -- allow-number: hạng đường chuẩn
               from c group by c.source_code
             union all
             select 'staff', c.owner_id::text, count(*),
                    count(*) filter (where c.lvl >= 4 or c.closed), count(*) filter (where c.lvl >= 5 or c.closed), -- allow-number: hạng đường chuẩn
                    count(*) filter (where c.lvl >= 6 or c.closed), count(*) filter (where c.closed) -- allow-number: hạng đường chuẩn
               from c group by c.owner_id),
       nm as (select g.*, case g.dim when 'source' then (select i.name from app.catalog_item i where i.catalog_code = 'SOURCE' and i.code = g.k)
                                     else (select u.display_name from app.user_account u where u.id::text = g.k) end as name
                from g)
  select jsonb_build_object(
    'M05', jsonb_build_object('source', coalesce((select jsonb_agg(jsonb_build_object('key', k, 'name', name, 'steps', app.bckd_steps(n1, n4, n5, n6, nc))
                                                                    order by n1 desc) from nm where dim = 'source'), '[]'::jsonb)),
    'M06', jsonb_build_object(
      'staff', coalesce((select jsonb_agg(jsonb_build_object('key', k, 'name', name, 'n', n1, 'rates', app.bckd_rate_obj(n1, n4, n5, n6, nc)) order by n1 desc)
                           from nm where dim = 'staff'), '[]'::jsonb),
      'source', coalesce((select jsonb_agg(jsonb_build_object('key', k, 'name', name, 'n', n1, 'rates', app.bckd_rate_obj(n1, n4, n5, n6, nc)) order by n1 desc)
                            from nm where dim = 'source'), '[]'::jsonb)));
$$;
revoke execute on function app.bckd_ts_dims(date, date, uuid, boolean) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- (5f) Phần TUYỂN SINH (chỉ số 5–8). Không cấp cho ai; app.report_business gọi sau khi kiểm quyền.
-- Kết quả: {notes, M05_SO_DAT_BUOC, M06_TI_LE_QUA_BUOC, M07_HS_DA_TEST, M08_CO_HOI_MAT} theo khuôn chung.
-- Luật system_avg: T1 = tổng các cơ sở đang tính; T2 = mọi cơ sở đang hoạt động. Tỉ lệ chấm so system_avg (A6.3).
-- Luật chỉ số 7: «Tỉ lệ chốt sau test (trong tháng)» = HS mới (đơn duyệt trong kỳ) ÷ HS đã test trong kỳ, dùng cho dải phép tính (khác tỉ lệ
--   qua bước CHOT của phễu, tính trên nhóm cơ hội tạo trong kỳ).
-- Ghi chú dữ liệu (notes): NAP_SHEET khi nhóm có cơ hội nạp từ Sheet (A6.6: giao diện có nút «Bỏ dữ liệu nạp»), L8D khi có chốt ngoài hệ thống.
-- ---------------------------------------------------------------------------
create or replace function app.bckd_section_tuyen_sinh(p_tier text, p_from date, p_to date, p_cf date, p_ct date, p_branches uuid[], p_all uuid[],
                                                       p_skip_imported boolean)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  with f as materialized (select * from app.bckd_funnel_raw(p_from, p_to, p_branches, p_skip_imported)),
       fc as (select sum(n1) as n1, sum(n4) as n4, sum(n5) as n5, sum(n6) as n6, sum(nc) as nc
                from app.bckd_funnel_raw(p_cf, p_ct, p_branches, p_skip_imported)),
       ft as (select sum(n1) as n1, sum(n4) as n4, sum(n5) as n5, sum(n6) as n6, sum(nc) as nc, sum(l8d) as l8d, sum(imported) as imported from f),
       fs as (select case when p_tier = 'T2' then (select app.bckd_rate_obj(sum(x.n1), sum(x.n4), sum(x.n5), sum(x.n6), sum(x.nc))
                                                     from app.bckd_funnel_raw(p_from, p_to, p_all, p_skip_imported) x)
                          else (select app.bckd_rate_obj(ft.n1, ft.n4, ft.n5, ft.n6, ft.nc) from ft) end as j),
       te as materialized (select * from app.bckd_tested(p_from, p_to, p_branches)),
       tec as (select count(*) as n from app.bckd_tested(p_cf, p_ct, p_branches)),
       hn as materialized (select * from app.bckd_hs_new(p_from, p_to, p_branches)),
       cr_sys as (select case when p_tier = 'T2' then
                         (select app.bckd_pct((select sum(h.hs) from app.bckd_hs_new(p_from, p_to, p_all) h),
                                              (select count(*) from app.bckd_tested(p_from, p_to, p_all))))
                         else app.bckd_pct((select sum(hs) from hn), (select count(*) from te)) end as v),
       lo as materialized (select * from app.bckd_losses(p_from, p_to, p_branches, p_skip_imported)),
       loc as (select count(*) as n from app.bckd_losses(p_cf, p_ct, p_branches, p_skip_imported)),
       dm as (select case when p_tier = 'T2' then app.bckd_ts_dims(p_from, p_to, p_branches[1], p_skip_imported) end as j),
       one as (select case when p_tier = 'T2' then p_branches[1] end as b)
  select jsonb_build_object(
    'notes', to_jsonb(array_remove(array[case when ft.imported > 0 then 'NAP_SHEET' end, case when ft.l8d > 0 then 'L8D' end], null)),
    'M05_SO_DAT_BUOC', jsonb_build_object(
      'value', app.bckd_steps(ft.n1, ft.n4, ft.n5, ft.n6, ft.nc), 'cmp', app.bckd_steps(fc.n1, fc.n4, fc.n5, fc.n6, fc.nc),
      'l8d_count', ft.l8d, 'imported_count', ft.imported, 'status', null,
      'by_branch', case when p_tier = 'T1' then (select jsonb_agg(jsonb_build_object('branch_id', x.branch_id,
                         'value', app.bckd_steps(x.n1, x.n4, x.n5, x.n6, x.nc), 'l8d_count', x.l8d)
                         order by array_position(p_branches, x.branch_id)) from f x) end,
      'by_dim', dm.j -> 'M05'),
    'M06_TI_LE_QUA_BUOC', jsonb_build_object(
      'value', app.bckd_rates(ft.n1, ft.n4, ft.n5, ft.n6, ft.nc, case when p_tier = 'T2' then fs.j end, one.b),
      'cmp', app.bckd_rate_obj(fc.n1, fc.n4, fc.n5, fc.n6, fc.nc),
      'system_avg', fs.j,
      'by_branch', case when p_tier = 'T1' then (select jsonb_agg(jsonb_build_object('branch_id', x.branch_id,
                         'value', app.bckd_rates(x.n1, x.n4, x.n5, x.n6, x.nc, fs.j, x.branch_id))
                         order by array_position(p_branches, x.branch_id)) from f x) end,
      'by_dim', dm.j -> 'M06'),
    'M07_HS_DA_TEST', jsonb_build_object(
      'value', (select count(*) from te), 'cmp', tec.n, 'status', null,
      'close_rate', jsonb_build_object(
        'value', app.bckd_pct((select sum(hs) from hn), (select count(*) from te)), 'n', (select count(*) from te),
        'system_avg', cr_sys.v,
        'status', case when p_tier = 'T2' then app.bckd_status_avg(app.bckd_pct((select sum(hs) from hn), (select count(*) from te)), cr_sys.v,
                                                                   (select count(*) from te), one.b, true) end),
      'by_branch', case when p_tier = 'T1' then (select jsonb_agg(jsonb_build_object('branch_id', b.id,
                         'value', (select count(*) from te where te.branch_id = b.id),
                         'levels', (select coalesce(jsonb_object_agg(z.level_code, z.n), '{}'::jsonb)
                                      from (select te.level_code, count(*) as n from te where te.branch_id = b.id group by te.level_code) z),
                         'close_rate', app.bckd_pct((select h.hs from hn h where h.branch_id = b.id), (select count(*) from te where te.branch_id = b.id)),
                         'close_status', app.bckd_status_avg(app.bckd_pct((select h.hs from hn h where h.branch_id = b.id),
                                                                          (select count(*) from te where te.branch_id = b.id)),
                                                             cr_sys.v, (select count(*) from te where te.branch_id = b.id), b.id, true))
                         order by b.ord) from unnest(p_branches) with ordinality as b(id, ord)) end,
      'by_dim', case when p_tier = 'T2' then jsonb_build_object('level', (
          select coalesce(jsonb_agg(jsonb_build_object('key', z.level_code, 'name', i.name, 'value', z.n) order by coalesce(i.sort_order, 999999)), '[]'::jsonb) -- allow-number: «Chưa phân loại» xếp cuối
            from (select te.level_code, count(*) as n from te group by te.level_code) z
            left join app.catalog_item i on i.catalog_code = 'OPP_SUBSTAGE' and i.code = z.level_code)) end),
    'M08_CO_HOI_MAT', jsonb_build_object(
      'value', (select count(*) from lo), 'cmp', loc.n, 'status', null,
      'by_branch', case when p_tier = 'T1' then (select jsonb_agg(jsonb_build_object('branch_id', b.id,
                         'value', (select count(*) from lo where lo.branch_id = b.id),
                         'groups', (select coalesce(jsonb_object_agg(z.grp, z.n), '{}'::jsonb)
                                      from (select lo.grp, count(*) as n from lo where lo.branch_id = b.id group by lo.grp) z))
                         order by b.ord) from unnest(p_branches) with ordinality as b(id, ord)) end,
      'by_dim', case when p_tier = 'T2' then jsonb_build_object('reason', (
          select coalesce(jsonb_agg(jsonb_build_object('group', z.grp, 'key', z.code, 'name', i.name, 'value', z.n, 'by_step', z.steps)
                                    order by z.n desc, i.sort_order), '[]'::jsonb)
            from (select lo.grp, lo.catalog_code, lo.code, count(*) as n,
                         (select jsonb_object_agg(s.step, s.n) from (select l2.step, count(*) as n from lo l2
                                                                        where l2.grp = lo.grp and l2.code = lo.code group by l2.step) s) as steps
                    from lo group by lo.grp, lo.catalog_code, lo.code) z
            left join app.catalog_item i on i.catalog_code = z.catalog_code and i.code = z.code)) end))
    from ft, fc, fs, tec, cr_sys, loc, dm, one;
$$;
revoke execute on function app.bckd_section_tuyen_sinh(text, date, date, date, date, uuid[], uuid[], boolean) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- (6) app.report_business(tầng, phần, từ, đến, cơ sở, so với, bỏ dữ liệu nạp) → jsonb. Hàm giao diện gọi, MỘT lần cho MỘT phần.
-- Ai gọi: T1 cần BC_KD_TONG_QUAN · Xem; T2 cần BC_KD_CO_SO · Xem (phạm vi theo app.bckd_scope).
-- Đầu vào: p_tier 'T1' | 'T2'; p_section 'KET_QUA' | 'TUYEN_SINH' | 'TAI_TUC' | 'LOP'; khoảng ngày giờ Việt Nam (bắt buộc, đến ≥ từ);
--   p_branch (T2 bắt buộc, T1 bỏ qua); p_cmp 'prev' (mặc định) | 'yoy'; p_skip_imported (bỏ cơ hội nạp từ Sheet khỏi phễu, A6.6).
-- Kết quả: {meta: {tier, section, from, to, cmp_from, cmp_to, as_of, days_total, days_elapsed, branches: [{id, code, name}], notes}, metrics: {…}}.
-- Lỗi: HMT_KHONG_CO_QUYEN, HMT_BAO_CAO_TANG_SAI, HMT_BAO_CAO_THIEU_CO_SO (từ bckd_scope); HMT_BAO_CAO_KHOANG_NGAY_SAI; HMT_BAO_CAO_SO_SANH_SAI;
--   HMT_BAO_CAO_PHAN_SAI (phần lạ); HMT_BAO_CAO_PHAN_CHUA_CO (TAI_TUC, LOP khi mig 918 chưa có).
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

-- ---------------------------------------------------------------------------
-- (7) Chỉ mục (EXPLAIN trong PR).
-- sales_order_approved_idx: sự kiện +1 lọc theo cơ sở và khoảng ngày duyệt (bckd_orders); chỉ đơn đã từng duyệt.
-- sales_order_cancelled_idx: sự kiện −1 lọc theo cơ sở và khoảng ngày huỷ; chỉ đơn đã huỷ.
-- student_test_completed_idx: HS đã test lọc phiếu Hoàn thành theo khoảng ngày hoàn thành (bckd_tested); student_id để lấy phiếu đầu của em.
-- opportunity_stage_history_substage_idx: mốc lần đầu vào L8D (bckd_kq_raw) và học lực L6C–L6G gần nhất (bckd_tested) theo cơ hội.
-- Cơ hội theo (branch_id, created_at): đã có opportunity_branch_created_idx; lịch sử theo (opportunity_id, changed_at): đã có (mig 910).
-- ---------------------------------------------------------------------------
create index sales_order_approved_idx on app.sales_order (branch_id, approved_at) where approved_at is not null;
create index sales_order_cancelled_idx on app.sales_order (branch_id, cancelled_at) where cancelled_at is not null;
create index student_test_completed_idx on app.student_test (completed_at, branch_id, student_id)
  where status_code in ('COMPLETED', 'COMPLETED_LEGACY');
create index opportunity_stage_history_substage_idx on app.opportunity_stage_history (opportunity_id, to_substage, changed_at);
