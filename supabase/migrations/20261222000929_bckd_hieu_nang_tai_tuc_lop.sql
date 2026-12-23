-- Mig 929 (Code B, CAO, Chat cấp số 03:36 22/12): HIỆU NĂNG báo cáo KD phần Tái tục (TAI_TUC) và Lớp (LOP), KẾT QUẢ KHÔNG ĐỔI.
-- Lỗi: staging có dữ liệu thật (16.2), app.report_business Tầng 1 phần TAI_TUC và LOP chạy quá 8 giây (statement_timeout) nên trả 500.
-- Nguyên nhân (đọc code mig 918/921, đo trên staging ghi ở PR):
--   (a) app.bckd_e_due gọi app.upsale_candidates(): tính cho MỌI ghi danh toàn hệ thống, cột rủi ro vắng không dùng, và lịch lớp
--       (app.class_schedule) nằm trong truy vấn con tương quan nên chạy lại theo từng dòng. M09 + M12 gọi 8 lần mỗi phần.
--   (b) app.bckd_e_exits dựng cửa sổ cộng dồn trên TOÀN sổ giờ của các cơ sở, mỗi lần gọi app.bckd_e_active (khoảng 25 lần ở phần LOP).
--   (c) app.bckd_e_active tìm ngày bắt đầu học đầu tiên bằng truy vấn con cho TỪNG dòng (ngày × ghi danh).
--   (d) app.bckd_e_tickets đọc tham số quá hạn và cộng tiền đơn theo từng phiếu; chuỗi 12 tháng của M10, M11 và tỉ lệ tái tục theo cơ sở
--       gọi nó 12 lần mỗi chuỗi.
--   (e) M13 gọi app.bckd_e_active 13 lần (ngày so sánh + 12 tháng).
-- Sửa (mỗi hàm giữ nguyên chữ ký và kết quả; pgTAP 929 so từng hàm với bản cũ trên cùng dữ liệu):
--   (1) bckd_e_exits: chỉ dựng cửa sổ cho ghi danh có tổng giờ <= 0 (số dư cuối = tổng giờ, nên ghi danh khác không bao giờ vào kết quả).
--   (2) bckd_e_active: ngày rời tính một lần (materialized); ngày bắt đầu đầu tiên gom một lần theo (em, cơ sở).
--   (3) bckd_e_tickets: tham số quá hạn đọc một lần mỗi cơ sở; tiền đơn cộng một lần theo phiếu.
--   (4) bckd_e_cands (mới): ứng viên tái tục như app.upsale_candidates() nhưng chỉ cột cần, lọc theo cơ sở, lịch lớp tính một lần.
--       bckd_e_due dùng hàm này. app.upsale_candidates() (đợt quét sinh phiếu) KHÔNG đổi.
--   (5) bckd_e_renew_months (mới): tái tục 12 tháng một lần quét; M10, M11, bckd_t1_renew_series dùng thay 12 lần app.bckd_e_renew.
--   (6) M13: một lần gọi bckd_e_active cho mọi ngày.
-- Chỉ mục: không thêm. Các cột lọc đã có chỉ mục (hour_ledger(enrollment_id, seq), hour_ledger(branch_id), enrollment_class(enrollment_id, start_date),
--   enrollment_hold(enrollment_id, start_date), sales_order(renewal_ticket_id), upsale_ticket(branch_id, …), class_session(class_id, session_date)).
-- Ai gọi: app.report_business, app.report_class_table qua các hàm trên; không cấp cho người dùng.

-- (1) Ngày rời vì hết giờ (E2 cách a). Như mig 918; chỉ dựng cửa sổ cho ghi danh có tổng giờ <= 0.
create or replace function app.bckd_e_exits(p_branches uuid[])
returns table (enrollment_id uuid, exit_date date)
language sql
stable
security definer
set search_path = ''
as $$
  with cfg as materialized (select app.get_setting_int('bc_hours_out_idle_days')::integer as idle,
                                   (now() at time zone 'Asia/Ho_Chi_Minh')::date as today),
  -- Số dư cuối của ghi danh = tổng giờ; chỉ ghi danh có tổng <= 0 mới có thể đã rời (mig 918: final_bal <= 0).
  neg as materialized (
    select h.enrollment_id from app.hour_ledger h
     where p_branches is null or h.branch_id = any (p_branches)
     group by h.enrollment_id
    having sum(h.hours) <= 0),
  led as (
    select h.enrollment_id,
           coalesce(s.session_date, (h.created_at at time zone 'Asia/Ho_Chi_Minh')::date) as d,
           row_number() over w as rn,
           sum(h.hours) over (w rows between unbounded preceding and current row) as bal
      from app.hour_ledger h
      join neg n on n.enrollment_id = h.enrollment_id
      left join app.class_session s on s.id = h.session_id
     where p_branches is null or h.branch_id = any (p_branches)
    window w as (partition by h.enrollment_id
                 order by coalesce(s.session_date, (h.created_at at time zone 'Asia/Ho_Chi_Minh')::date), h.seq)),
  agg as (
    select l.enrollment_id, coalesce(max(l.rn) filter (where l.bal > 0), 0) as last_pos, (array_agg(l.bal order by l.rn desc))[1] as final_bal
      from led l group by l.enrollment_id),
  zero as (
    -- Ngày số dư về <= 0 lần cuối (sau lần dương cuối cùng), chỉ với ghi danh đang <= 0.
    select l.enrollment_id, min(l.d) as zero_d
      from led l join agg a on a.enrollment_id = l.enrollment_id
     where a.final_bal <= 0 and l.rn > a.last_pos
     group by l.enrollment_id),
  att as (
    select sa.enrollment_id, max(s.session_date) as last_att
      from app.session_attendance sa
      join app.class_session s on s.id = sa.session_id and s.status_code = 'DONE'
     where sa.enrollment_id in (select z.enrollment_id from zero z)
       and sa.teacher_status_code in ('CO_MAT', 'DI_MUON')
     group by sa.enrollment_id)
  select z.enrollment_id, greatest(z.zero_d, a.last_att)
    from zero z
    cross join cfg
    left join att a on a.enrollment_id = z.enrollment_id
   where greatest(z.zero_d, a.last_att) + cfg.idle <= cfg.today;
$$;

-- (2) Em đang học tại các ngày (E1). Như mig 918; ngày rời tính một lần, ngày bắt đầu đầu tiên gom một lần theo (em, cơ sở).
create or replace function app.bckd_e_active(p_branches uuid[], p_dates date[])
returns table (d date, student_id uuid, branch_id uuid, class_id uuid, enrollment_id uuid, grade_code text, first_start date)
language sql
stable
security definer
set search_path = ''
as $$
  with ex as materialized (select * from app.bckd_e_exits(p_branches)),
  base as materialized (
    select x.d, e.student_id, c.branch_id, c.id as class_id, e.id as enrollment_id, c.grade_code
      from unnest(p_dates) as x (d)
      join app.enrollment_class ec on ec.start_date <= x.d and (ec.end_date is null or ec.end_date > x.d)
                                  and ec.end_reason is distinct from 'NHAP_NHAM'
      join app.enrollment e on e.id = ec.enrollment_id and not e.is_demo
      join app.class c on c.id = ec.class_id and not c.is_demo and c.status_code in ('DA_DUYET', 'DA_DONG')
      left join ex on ex.enrollment_id = e.id
     where (p_branches is null or c.branch_id = any (p_branches))
       -- E2: đã rời vì hết giờ trước ngày d thì không còn đang học.
       and not (ex.exit_date is not null and ex.exit_date < x.d)
       -- Đang bảo lưu ngày d thì không tính.
       and not exists (select from app.enrollment_hold h
                        where h.enrollment_id = e.id and h.status_code in ('DANG_BAO_LUU', 'KET_THUC')
                          and h.start_date <= x.d and (h.end_date is null or h.end_date >= x.d))),
  -- Ngày bắt đầu học đầu tiên của em ở cơ sở này (để tính số tháng đã học); cùng luật mig 918 (mọi lớp của em ở cơ sở, bỏ nhập nhầm).
  fs as (
    select fe.student_id, fc.branch_id, min(f.start_date) as first_start
      from app.enrollment_class f
      join app.enrollment fe on fe.id = f.enrollment_id
      join app.class fc on fc.id = f.class_id
     where f.end_reason is distinct from 'NHAP_NHAM'
       and fe.student_id in (select b.student_id from base b)
     group by fe.student_id, fc.branch_id)
  select b.d, b.student_id, b.branch_id, b.class_id, b.enrollment_id, b.grade_code, fs.first_start
    from base b
    left join fs on fs.student_id = b.student_id and fs.branch_id = b.branch_id;
$$;

-- (3) Phiếu tái tục kèm kết cục (chỉ số 9–12). Như mig 918; tham số quá hạn đọc một lần mỗi cơ sở, tiền đơn cộng một lần theo phiếu.
create or replace function app.bckd_e_tickets(p_branches uuid[])
returns table (ticket_id uuid, branch_id uuid, class_id uuid, student_id uuid, grade_code text, substage_code text,
               due_month date, expected_end_date date, outcome text, end_date date, revenue bigint)
language sql
stable
security definer
set search_path = ''
as $$
  with cfg as materialized (
    select b.id as branch_id, app.get_setting_int('upsale_overdue_days', b.id)::integer as overdue
      from app.branch b where p_branches is null or b.id = any (p_branches)),
  -- E3: tiền của chính phiếu = tổng đơn đã duyệt gắn phiếu, bỏ đơn mẫu và đơn đầu kỳ.
  rev as materialized (
    select so.renewal_ticket_id, sum(so.total_amount) as amount
      from app.sales_order so
     where so.renewal_ticket_id is not null and so.status_code = 'DA_DUYET'
       and not coalesce(so.is_demo, false) and not coalesce(so.is_opening, false)
     group by so.renewal_ticket_id)
  select t.id, t.branch_id, t.class_id, t.student_id, c.grade_code, t.substage_code,
         date_trunc('month', t.expected_end_date)::date, t.expected_end_date, o.outcome,
         case o.outcome
           when 'QUA_HAN' then t.expected_end_date + g.overdue
           when 'MO' then null
           else (t.closed_at at time zone 'Asia/Ho_Chi_Minh')::date
         end,
         coalesce(r.amount, 0)::bigint
    from app.upsale_ticket t
    join app.class c on c.id = t.class_id and not c.is_demo
    join cfg g on g.branch_id = t.branch_id
    left join rev r on r.renewal_ticket_id = t.id
    cross join lateral (
      select case
               when t.stage_code = 'L8' then 'CHOT'
               -- L5 do dừng học (Q-84): lịch đối soát đóng phiếu với lý do hệ thống DUNG_HOC.
               when t.stage_code = 'L5' and t.lost_reason_code = 'DUNG_HOC' then 'DUNG'
               when t.stage_code = 'L5' then 'MAT'
               -- Q-84: phiếu còn mở quá hạn tính là chưa tái tục.
               when t.closed_at is null and t.expected_end_date is not null
                    and t.expected_end_date + g.overdue < (now() at time zone 'Asia/Ho_Chi_Minh')::date then 'QUA_HAN'
               else 'MO'
             end as outcome) o
   where p_branches is null or t.branch_id = any (p_branches);
$$;

-- (4) Ứng viên tái tục cho báo cáo: như app.upsale_candidates() (mig 712, luật GD-07: ngày dự kiến hết giờ theo lịch buổi thật),
--     chỉ các cột báo cáo dùng, lọc theo cơ sở của cặp (em, lớp), lịch lớp tính một lần.
create or replace function app.bckd_e_cands(p_branches uuid[])
returns table (student_id uuid, class_id uuid, branch_id uuid, expected_end_date date)
language sql
stable
security definer
set search_path = ''
as $$
  with grp as materialized (
    select e.student_id, ec.class_id, min(e.branch_id::text)::uuid as branch_id,
           sum(coalesce((select sum(h.hours) from app.hour_ledger h where h.enrollment_id = e.id), 0)) as hours_left
      from app.enrollment e
      join app.enrollment_class ec on ec.enrollment_id = e.id and ec.end_date is null
     where e.status_code in ('DA_XEP_LOP', 'DANG_HOC')
     group by e.student_id, ec.class_id
    having p_branches is null or min(e.branch_id::text)::uuid = any (p_branches)),
  plan as materialized (select * from app.class_schedule(array(select distinct g.class_id from grp g))),
  fin as (
    -- Ngày buổi đầu tiên mà giờ cộng dồn của lớp đủ trừ hết số giờ còn (còn giờ > 0 mới có ngày).
    select g.student_id, g.class_id, min(p.session_date) as end_date
      from grp g join plan p on p.class_id = g.class_id and p.hours_through >= g.hours_left
     where g.hours_left > 0
     group by g.student_id, g.class_id)
  select g.student_id, g.class_id, g.branch_id, f.end_date
    from grp g
    left join fin f on f.student_id = g.student_id and f.class_id = g.class_id;
$$;

-- (5) Tái tục 12 tháng (chuỗi M10, M11, tỉ lệ tái tục theo cơ sở): như app.bckd_e_renew cho từng tháng, một lần quét phiếu.
--     Mỗi (tháng, cơ sở) một dòng và mỗi tháng một dòng tổng (branch_id null). Tháng không có phiếu kết thúc thì không có dòng.
create or replace function app.bckd_e_renew_months(p_branches uuid[], p_to date)
returns table (k integer, m date, branch_id uuid, chot bigint, lost bigint, revenue bigint)
language sql
stable
security definer
set search_path = ''
as $$
  with mo as (select x.k, x.m, (x.m + interval '1 month - 1 day')::date as z from app.bckd_e_months(p_to, 12) x), -- allow-number: đường 12 tháng (concept mục 6)
  t as (
    select mo.k, mo.m, t.branch_id, t.outcome, t.revenue
      from app.bckd_e_tickets(p_branches) t
      join mo on t.end_date between mo.m and mo.z
     where t.outcome in ('CHOT', 'MAT', 'QUA_HAN'))
  select t.k, t.m, t.branch_id, count(*) filter (where t.outcome = 'CHOT'), count(*) filter (where t.outcome in ('MAT', 'QUA_HAN')),
         coalesce(sum(t.revenue) filter (where t.outcome = 'CHOT'), 0)::bigint
    from t
   group by grouping sets ((t.k, t.m, t.branch_id), (t.k, t.m));
$$;

-- (6) Phiếu đến lượt theo tháng (chỉ số 9). Như mig 918; ứng viên lấy từ app.bckd_e_cands.
create or replace function app.bckd_e_due(p_branches uuid[], p_month date)
returns table (branch_id uuid, chot bigint, lost bigint, stopped bigint, open_cnt bigint, no_ticket bigint)
language sql
stable
security definer
set search_path = ''
as $$
  with rows as (
    select t.branch_id, t.outcome from app.bckd_e_tickets(p_branches) t where t.due_month = p_month
    union all
    select c.branch_id, 'CHUA_CO'
      from app.bckd_e_cands(p_branches) c
      join app.class k on k.id = c.class_id and not k.is_demo
     where date_trunc('month', c.expected_end_date)::date = p_month
       and (p_branches is null or c.branch_id = any (p_branches))
       and not exists (select from app.upsale_ticket t where t.student_id = c.student_id and t.class_id = c.class_id
                         and (t.closed_at is null or date_trunc('month', t.expected_end_date)::date = p_month)))
  select r.branch_id,
         count(*) filter (where r.outcome = 'CHOT'), count(*) filter (where r.outcome in ('MAT', 'QUA_HAN')),
         count(*) filter (where r.outcome = 'DUNG'), count(*) filter (where r.outcome = 'MO'),
         count(*) filter (where r.outcome = 'CHUA_CO')
    from rows r
   group by grouping sets ((r.branch_id), ());
$$;

-- (7) M10 tỉ lệ tái tục. Như mig 918; chuỗi 12 tháng từ app.bckd_e_renew_months.
create or replace function app.bckd_e_m10(p_tier text, p_from date, p_to date, p_cmp_from date, p_cmp_to date, p_branches uuid[])
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_b uuid := case when p_tier = 'T2' then p_branches[1] end;
  v_tot record; v_cmp record; v_sys record;
  v_by_branch jsonb; v_dim jsonb; v_series jsonb; v_win integer := app.get_setting_int('bc_attend_window_days')::integer;
begin
  select * into v_tot from app.bckd_e_renew(p_branches, p_from, p_to) r where r.branch_id is null;
  select * into v_cmp from app.bckd_e_renew(p_branches, p_cmp_from, p_cmp_to) r where r.branch_id is null;
  -- T1 không có số chung hệ thống: gán bản ghi toàn null cùng tên cột (không gọi hàm) để câu return đọc được trường.
  select null::uuid as branch_id, null::bigint as chot, null::bigint as lost, null::bigint as revenue into v_sys;
  if p_tier = 'T2' then
    select * into v_sys from app.bckd_e_renew(null, p_from, p_to) r where r.branch_id is null;
  end if;
  select jsonb_agg(jsonb_build_object('branch_id', b, 'value', app.bckd_pct(c.chot, c.chot + c.lost), 'n', c.chot + c.lost,
           'cmp', app.bckd_pct(k.chot, k.chot + k.lost),
           'status', app.bckd_rate_status(app.bckd_pct(c.chot, c.chot + c.lost), (c.chot + c.lost)::integer,
                       app.get_setting_int('bc_renew_good_pct', b), app.get_setting_int('bc_renew_bad_pct', b), true, b)))
    into v_by_branch
    from unnest(p_branches) b
    left join app.bckd_e_renew(p_branches, p_from, p_to) c on c.branch_id = b
    left join app.bckd_e_renew(p_branches, p_cmp_from, p_cmp_to) k on k.branch_id = b;
  if p_tier = 'T2' then
    with t as materialized (
      select t.*, app.bckd_e_student_attend(t.student_id, t.class_id, t.expected_end_date - v_win, t.expected_end_date) as att
        from app.bckd_e_tickets(p_branches) t
       where t.outcome in ('CHOT', 'MAT', 'QUA_HAN') and t.end_date between p_from and p_to)
    select jsonb_build_object(
      -- Mất tái tục hiện theo từng lý do (giai đoạn con L5), không chia «phía mình / phía khách» (anh bác 15:41, thư Chat 15:46).
      'reason', (select coalesce(jsonb_agg(jsonb_build_object('key', x.key, 'name', x.name, 'value', x.n) order by x.n desc), '[]')
                   from (select case when t.outcome = 'QUA_HAN' then 'QUA_HAN' else t.substage_code end as key,
                                case when t.outcome = 'QUA_HAN' then 'Quá hạn chưa chốt' else coalesce(ci.name, t.substage_code) end as name,
                                count(*) as n
                           from t left join app.catalog_item ci on ci.catalog_code = 'UPSALE_SUBSTAGE' and ci.code = t.substage_code
                          where t.outcome <> 'CHOT' group by 1, 2) x), -- allow-number: vị trí cột trong group by
      'grade', (select coalesce(jsonb_agg(jsonb_build_object('key', g.k, 'value', app.bckd_pct(g.c, g.n), 'n', g.n) order by g.k), '[]')
                  from (select coalesce(t.grade_code, '') as k, count(*) filter (where t.outcome = 'CHOT') as c, count(*) as n from t group by 1) g),
      'attendance', (select coalesce(jsonb_agg(jsonb_build_object('key', a.k, 'value', app.bckd_pct(a.c, a.n), 'n', a.n) order by a.k), '[]')
                       from (select coalesce(app.bckd_rate_status(t.att, null::integer, app.get_setting_int('bc_attend_good_pct', t.branch_id),
                                       app.get_setting_int('bc_attend_bad_pct', t.branch_id), true, t.branch_id), 'CHUA_CO') as k,
                                    count(*) filter (where t.outcome = 'CHOT') as c, count(*) as n from t group by 1) a))
      into v_dim from (select 1) one;
  end if;
  select jsonb_agg(jsonb_build_object('month', mo.m, 'value', app.bckd_pct(r.chot, r.chot + r.lost), 'n', coalesce(r.chot + r.lost, 0)) order by mo.k)
    into v_series
    from app.bckd_e_months(p_to, 12) mo -- allow-number: đường 12 tháng (concept mục 6)
    -- 929: một lần quét phiếu cho cả 12 tháng thay 12 lần gọi app.bckd_e_renew.
    left join app.bckd_e_renew_months(p_branches, p_to) r on r.k = mo.k and r.branch_id is null;
  return app.bckd_e_pack(p_tier, app.bckd_pct(v_tot.chot, v_tot.chot + v_tot.lost), app.bckd_pct(v_cmp.chot, v_cmp.chot + v_cmp.lost),
           coalesce(v_tot.chot + v_tot.lost, 0),
           app.bckd_rate_status(app.bckd_pct(v_tot.chot, v_tot.chot + v_tot.lost), (v_tot.chot + v_tot.lost)::integer,
             app.get_setting_int('bc_renew_good_pct', v_b), app.get_setting_int('bc_renew_bad_pct', v_b), true, v_b),
           v_by_branch, app.bckd_pct(v_sys.chot, v_sys.chot + v_sys.lost), v_dim, v_series);
end;
$$;

-- (8) M11 doanh số mỗi phiếu chốt. Như mig 918; chuỗi 12 tháng từ app.bckd_e_renew_months.
create or replace function app.bckd_e_m11(p_tier text, p_from date, p_to date, p_cmp_from date, p_cmp_to date, p_branches uuid[])
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_tot record; v_cmp record; v_sys record; v_by_branch jsonb; v_dim jsonb; v_series jsonb;
begin
  select * into v_tot from app.bckd_e_renew(p_branches, p_from, p_to) r where r.branch_id is null;
  select * into v_cmp from app.bckd_e_renew(p_branches, p_cmp_from, p_cmp_to) r where r.branch_id is null;
  -- T1 không có số chung hệ thống: gán bản ghi toàn null cùng tên cột (không gọi hàm) để câu return đọc được trường.
  select null::uuid as branch_id, null::bigint as chot, null::bigint as lost, null::bigint as revenue into v_sys;
  if p_tier = 'T2' then
    select * into v_sys from app.bckd_e_renew(null, p_from, p_to) r where r.branch_id is null;
    select jsonb_build_object('grade', coalesce(jsonb_agg(jsonb_build_object('key', g.k, 'value', round(g.s::numeric / nullif(g.n, 0)), 'n', g.n) order by g.k), '[]'))
      into v_dim
      from (select coalesce(t.grade_code, '') as k, sum(t.revenue) as s, count(*) as n from app.bckd_e_tickets(p_branches) t
             where t.outcome = 'CHOT' and t.end_date between p_from and p_to group by 1) g;
  end if;
  select jsonb_agg(jsonb_build_object('branch_id', b, 'value', round(c.revenue::numeric / nullif(c.chot, 0)), 'n', c.chot,
                                      'cmp', round(k.revenue::numeric / nullif(k.chot, 0))))
    into v_by_branch
    from unnest(p_branches) b
    left join app.bckd_e_renew(p_branches, p_from, p_to) c on c.branch_id = b
    left join app.bckd_e_renew(p_branches, p_cmp_from, p_cmp_to) k on k.branch_id = b;
  select jsonb_agg(jsonb_build_object('month', mo.m, 'value', round(r.revenue::numeric / nullif(r.chot, 0)), 'n', coalesce(r.chot, 0)) order by mo.k)
    into v_series
    from app.bckd_e_months(p_to, 12) mo -- allow-number: đường 12 tháng (concept mục 6)
    -- 929: một lần quét phiếu cho cả 12 tháng thay 12 lần gọi app.bckd_e_renew.
    left join app.bckd_e_renew_months(p_branches, p_to) r on r.k = mo.k and r.branch_id is null;
  return app.bckd_e_pack(p_tier, round(v_tot.revenue::numeric / nullif(v_tot.chot, 0)), round(v_cmp.revenue::numeric / nullif(v_cmp.chot, 0)),
           coalesce(v_tot.chot, 0), null, v_by_branch, round(v_sys.revenue::numeric / nullif(v_sys.chot, 0)), v_dim, v_series);
end;
$$;

-- (9) M13 học sinh đang học. Như mig 918; một lần gọi app.bckd_e_active.
create or replace function app.bckd_e_m13(p_tier text, p_from date, p_to date, p_cmp_from date, p_cmp_to date, p_branches uuid[])
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_today date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
  v_end integer; v_start integer; v_cmp integer; v_flow jsonb; v_by_branch jsonb; v_dim jsonb; v_series jsonb;
begin
  with f as materialized (select * from app.bckd_e_flow(p_branches, p_from, p_to))
  select count(distinct f.student_id) filter (where f.at_end), count(distinct f.student_id) filter (where f.at_start),
         jsonb_build_object(
           'in', (select coalesce(jsonb_object_agg(x.k, x.n), '{}') from (select f2.in_kind as k, count(*) as n from f f2 where f2.in_kind is not null group by 1) x),
           'out', (select coalesce(jsonb_object_agg(x.k, x.n), '{}') from (select f2.out_kind as k, count(*) as n from f f2 where f2.out_kind is not null group by 1) x)),
         (select jsonb_agg(y.j) from (
            select jsonb_build_object('branch_id', b, 'value', count(f2.student_id) filter (where f2.at_end), 'start', count(f2.student_id) filter (where f2.at_start),
                   'in', count(f2.in_kind), 'out', count(f2.out_kind)) as j
              from unnest(p_branches) b left join f f2 on f2.branch_id = b group by b) y),
         jsonb_build_object('grade', (select coalesce(jsonb_agg(jsonb_build_object('key', x.k, 'value', x.n) order by x.k), '[]')
                                        from (select coalesce(f2.grade_code, '') as k, count(*) as n from f f2 where f2.at_end group by 1) x))
    into v_end, v_start, v_flow, v_by_branch, v_dim
    from f;
  -- 929: MỘT lần gọi app.bckd_e_active cho ngày so sánh và 12 ngày cuối tháng (trước đây 13 lần, mỗi lần tính lại ngày rời).
  with mo as (select k.k, k.m, least((k.m + interval '1 month - 1 day')::date, v_today) as d
                from app.bckd_e_months(p_to, 12) k), -- allow-number: đường 12 tháng (concept mục 6)
       a as materialized (select x.d, x.student_id
                            from app.bckd_e_active(p_branches, array(select mo.d from mo) || least(p_cmp_to, v_today)) x)
  select (select count(distinct a.student_id) from a where a.d = least(p_cmp_to, v_today)),
         (select jsonb_agg(jsonb_build_object('month', mo.m, 'value', (select count(distinct a.student_id) from a where a.d = mo.d)) order by mo.k)
            from mo)
    into v_cmp, v_series;
  return app.bckd_e_pack(p_tier, v_end, v_cmp, null, null, v_by_branch,
           case when p_tier = 'T2' then (select count(distinct a.student_id) from app.bckd_e_active(null, array[least(p_to, v_today)]) a) end,
           v_dim, v_series, jsonb_build_object('start', v_start, 'flow', v_flow));
end;
$$;

-- (10) Tỉ lệ tái tục 12 tháng theo cơ sở (mig 921). Như 921; một lần quét phiếu.
create or replace function app.bckd_t1_renew_series(p_to date, p_branches uuid[])
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  with mo as (select * from app.bckd_e_months(p_to, 12)), -- allow-number: đường 12 tháng (concept mục 6)
       -- 929: một lần quét phiếu cho cả 12 tháng thay 12 lần gọi app.bckd_e_renew.
       r as (select x.k, x.m, x.branch_id, x.chot, x.lost from app.bckd_e_renew_months(p_branches, p_to) x where x.branch_id is not null)
  select coalesce(jsonb_object_agg(b.id::text, jsonb_build_object('series', (
           select jsonb_agg(jsonb_build_object('month', mo.m, 'value', app.bckd_pct(r.chot, r.chot + r.lost), 'n', coalesce(r.chot + r.lost, 0))
                            order by mo.k)
             from mo left join r on r.k = mo.k and r.branch_id = b.id))), '{}'::jsonb)
    from unnest(p_branches) as b(id);
$$;

revoke all on function app.bckd_e_exits(uuid[]) from public, anon, authenticated;
revoke all on function app.bckd_e_active(uuid[], date[]) from public, anon, authenticated;
revoke all on function app.bckd_e_tickets(uuid[]) from public, anon, authenticated;
revoke all on function app.bckd_e_cands(uuid[]) from public, anon, authenticated;
revoke all on function app.bckd_e_renew_months(uuid[], date) from public, anon, authenticated;
revoke all on function app.bckd_e_due(uuid[], date) from public, anon, authenticated;
revoke all on function app.bckd_e_m10(text, date, date, date, date, uuid[]) from public, anon, authenticated;
revoke all on function app.bckd_e_m11(text, date, date, date, date, uuid[]) from public, anon, authenticated;
revoke all on function app.bckd_e_m13(text, date, date, date, date, uuid[]) from public, anon, authenticated;
revoke execute on function app.bckd_t1_renew_series(date, uuid[]) from public, anon, authenticated;
