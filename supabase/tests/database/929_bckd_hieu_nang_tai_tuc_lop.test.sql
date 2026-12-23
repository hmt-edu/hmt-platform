-- Mig 929: hiệu năng báo cáo KD phần Tái tục, Lớp. KẾT QUẢ KHÔNG ĐỔI: so từng hàm viết lại với bản mig 918 (chép vào pg_temp)
-- trên dữ liệu giả của bài 918 (cơ sở giả CS9181, CS9182) thêm sổ giờ dương và lịch buổi sắp tới cho ứng viên tái tục.
begin;
create extension if not exists pgtap with schema extensions;
select no_plan();

create function pg_temp.err(p_sql text) returns text language plpgsql as $$
declare v_hint text; v_state text;
begin
  execute p_sql;
  return null;
exception when others then
  get stacked diagnostics v_hint = pg_exception_hint, v_state = returned_sqlstate;
  return case when v_hint like 'HMT\_%' then v_hint else v_state end;
end $$;

create temp table k (key text primary key, id uuid not null default gen_random_uuid());
insert into k (key) values
  ('X'), ('Y'), ('own'), ('L1'), ('L2'), ('L5'), ('LY'), ('LR1'),
  ('s1'), ('s2'), ('s3'), ('s4'), ('s5'), ('s8'), ('s10'), ('s11'),
  ('e1'), ('e2'), ('e4'), ('e5'), ('e6'), ('e8'), ('e9'), ('e11'), ('e12'),
  ('ss3'), ('ss10'), ('ss15'), ('tk1'), ('tk2'), ('tk3'), ('tk4'), ('tk5'), ('tk6'), ('ty1'), ('ty2'),
  ('sales'), ('bm'), ('ke'), ('p6');
create function pg_temp.id(p_key text) returns uuid language sql stable as $$ select id from pg_temp.k where key = p_key $$;
create function pg_temp.t() returns date language sql stable as $$ select (now() at time zone 'Asia/Ho_Chi_Minh')::date $$;
create function pg_temp.m0() returns date language sql stable as $$ select date_trunc('month', pg_temp.t())::date $$;

-- ================= Dựng dữ liệu (trigger tắt) =================
set local session_replication_role = replica;
insert into app.branch (id, code, name, sort_order, is_office)
values (pg_temp.id('X'), 'CS9181', 'Cơ sở X918', 90, false), (pg_temp.id('Y'), 'CS9182', 'Cơ sở Y918', 91, false);
-- Phụ huynh có thật (dữ liệu giả) cho các phiếu tái tục: lịch đối soát cập nhật phiếu nên khoá ngoại parent_id được kiểm lại.
insert into app.parent (id, code, full_name, phone, branch_id) values (pg_temp.id('p6'), 'PH918-6', 'Phụ huynh giả', '0900000918', pg_temp.id('X'));

-- L1 lớp nhóm tối đa 10; L2 lớp nhóm chưa đặt tối đa (0); L5 lớp mẫu (bỏ); LY ở cơ sở Y; LR1 lớp riêng (kèm riêng) tối đa 2.
insert into app.class (id, code, branch_id, year_code, subject_code, grade_code, class_type_code, level_code, status_code,
                       max_students, start_date, total_sessions, is_demo)
values
  (pg_temp.id('L1'), 'L918-1', pg_temp.id('X'), '2627', 'TOAN', 'K02', 'CB', 'S', 'DA_DUYET', 10, pg_temp.t() - 200, 40, false),
  (pg_temp.id('L2'), 'L918-2', pg_temp.id('X'), '2627', 'TOAN', 'K03', 'NC', 'A', 'DA_DUYET', 0, pg_temp.t() - 200, 40, false),
  (pg_temp.id('L5'), 'L918-5', pg_temp.id('X'), '2627', 'TOAN', 'K02', 'CB', 'S', 'DA_DUYET', 10, pg_temp.t() - 200, 40, true),
  (pg_temp.id('LY'), 'L918-Y', pg_temp.id('Y'), '2627', 'TOAN', 'K02', 'CB', 'S', 'DA_DUYET', 10, pg_temp.t() - 200, 40, false),
  (pg_temp.id('LR1'), 'L918-R', pg_temp.id('X'), '2627', 'TOAN', 'K02', 'LR', null, 'DA_DUYET', 2, pg_temp.t() - 200, 40, false);

insert into app.student (id, code, parent_id, full_name, birth_year, branch_id)
select id, 'HS918' || substr(key, 2), pg_temp.id('p6'), 'Em ' || key, 2015, pg_temp.id(case when key = 's8' then 'Y' else 'X' end)
  from k where key ~ '^s[0-9]+$';

insert into app.enrollment (id, code, student_id, parent_id, branch_id, status_code, delivery_mode_code, is_demo)
select pg_temp.id(v.e), 'GD918' || v.e, pg_temp.id(v.s), pg_temp.id('p6'), pg_temp.id(v.b), v.st, 'OFF', false
  from (values ('e1', 's1', 'X', 'DANG_HOC'), ('e2', 's2', 'X', 'DANG_HOC'), ('e4', 's3', 'X', 'DANG_HOC'),
               ('e5', 's4', 'X', 'DUNG'), ('e6', 's5', 'X', 'BAO_LUU'), ('e8', 's1', 'X', 'DANG_HOC'),
               ('e9', 's8', 'Y', 'DANG_HOC'), ('e11', 's10', 'X', 'DANG_HOC'), ('e12', 's11', 'X', 'DANG_HOC')) as v (e, s, b, st);

-- s1: L1 từ lâu (đang học đầu và cuối kỳ), thêm lớp mẫu L5 (bỏ). s2: vào L1 hôm nay (vào mới).
-- s3: L1 rồi chuyển sang L2 hôm nay (chuyển lớp cùng cơ sở: không vào, không rời). s4: dừng hôm nay (rời, có đơn dừng đã duyệt).
-- s5: bảo lưu từ T-10 (rời vì bảo lưu). s10: L2, hết giờ ở buổi T-15 rồi không học (rời vì hết giờ, E2). s8: cơ sở Y.
-- s11: lớp riêng LR1 từ lâu (đang học, không vào sĩ số TB và % lấp đầy).
insert into app.enrollment_class (enrollment_id, class_id, branch_id, start_date, end_date, end_reason)
values
  (pg_temp.id('e1'), pg_temp.id('L1'), pg_temp.id('X'), pg_temp.t() - 120, null, null),
  (pg_temp.id('e8'), pg_temp.id('L5'), pg_temp.id('X'), pg_temp.t() - 120, null, null),
  (pg_temp.id('e2'), pg_temp.id('L1'), pg_temp.id('X'), pg_temp.t(), null, null),
  (pg_temp.id('e4'), pg_temp.id('L1'), pg_temp.id('X'), pg_temp.t() - 120, pg_temp.t(), 'CHUYEN_LOP'),
  (pg_temp.id('e4'), pg_temp.id('L2'), pg_temp.id('X'), pg_temp.t(), null, null),
  (pg_temp.id('e5'), pg_temp.id('L1'), pg_temp.id('X'), pg_temp.t() - 120, pg_temp.t(), 'DUNG'),
  (pg_temp.id('e6'), pg_temp.id('L1'), pg_temp.id('X'), pg_temp.t() - 120, null, null),
  (pg_temp.id('e11'), pg_temp.id('L2'), pg_temp.id('X'), pg_temp.t() - 120, null, null),
  (pg_temp.id('e9'), pg_temp.id('LY'), pg_temp.id('Y'), pg_temp.t() - 120, null, null),
  (pg_temp.id('e12'), pg_temp.id('LR1'), pg_temp.id('X'), pg_temp.t() - 120, null, null);

insert into app.enrollment_hold (enrollment_id, student_id, branch_id, kind_code, months, reason_code, start_date, end_date, status_code)
values (pg_temp.id('e6'), pg_temp.id('s5'), pg_temp.id('X'), 'MOI', 2, 'KHAC', pg_temp.t() - 10, null, 'DANG_BAO_LUU');

insert into app.enrollment_stop (enrollment_id, student_id, parent_id, branch_id, reason_code, hours_left, hours_paid_left, hours_cancelled,
                                 unit_price_net, balance_amount, status_code)
values (pg_temp.id('e5'), pg_temp.id('s4'), gen_random_uuid(), pg_temp.id('X'), 'KHAC', 0, 0, 0, 0, 0, 'DA_DUYET');

-- Buổi Done trong kỳ: L1 ngày T-3, T-10; L2 ngày T-15 (buổi cuối của s10).
insert into app.class_session (id, class_id, branch_id, session_date, start_time, end_time, status_code)
values
  (pg_temp.id('ss3'), pg_temp.id('L1'), pg_temp.id('X'), pg_temp.t() - 3, '18:00', '19:30', 'DONE'),
  (pg_temp.id('ss10'), pg_temp.id('L1'), pg_temp.id('X'), pg_temp.t() - 10, '18:00', '19:30', 'DONE'),
  (pg_temp.id('ss15'), pg_temp.id('L2'), pg_temp.id('X'), pg_temp.t() - 15, '18:00', '19:30', 'DONE');

-- Điểm danh: 6 ô tính, 4 có mặt/đi muộn; một ô học thử và một ô không hiệu lực bị bỏ.
insert into app.session_attendance (session_id, class_id, branch_id, student_id, enrollment_id, is_active, is_trial, teacher_status_code)
values
  (pg_temp.id('ss3'), pg_temp.id('L1'), pg_temp.id('X'), pg_temp.id('s1'), pg_temp.id('e1'), true, false, 'CO_MAT'),
  (pg_temp.id('ss3'), pg_temp.id('L1'), pg_temp.id('X'), pg_temp.id('s3'), pg_temp.id('e4'), true, false, 'VANG_KHONG_PHEP'),
  (pg_temp.id('ss10'), pg_temp.id('L1'), pg_temp.id('X'), pg_temp.id('s1'), pg_temp.id('e1'), true, false, 'DI_MUON'),
  (pg_temp.id('ss10'), pg_temp.id('L1'), pg_temp.id('X'), pg_temp.id('s3'), pg_temp.id('e4'), true, false, 'CO_MAT'),
  (pg_temp.id('ss10'), pg_temp.id('L1'), pg_temp.id('X'), pg_temp.id('s4'), pg_temp.id('e5'), true, false, 'VANG_CO_PHEP'),
  (pg_temp.id('ss10'), pg_temp.id('L1'), pg_temp.id('X'), pg_temp.id('s2'), null, true, true, 'CO_MAT'),
  (pg_temp.id('ss10'), pg_temp.id('L1'), pg_temp.id('X'), pg_temp.id('s5'), pg_temp.id('e6'), false, false, 'CO_MAT'),
  (pg_temp.id('ss15'), pg_temp.id('L2'), pg_temp.id('X'), pg_temp.id('s10'), pg_temp.id('e11'), true, false, 'CO_MAT');

-- s10: mua 10 giờ, trừ hết ở buổi T-15.
insert into app.hour_ledger (enrollment_id, branch_id, entry_type, hours, session_id, created_at)
values (pg_temp.id('e11'), pg_temp.id('X'), 'CAP_MUA', 10, null, now() - interval '120 days'),
       (pg_temp.id('e11'), pg_temp.id('X'), 'TRU_BUOI', -10, pg_temp.id('ss15'), now() - interval '15 days');

-- Phiếu tái tục ở X (lớp L1), kết thúc trong kỳ:
--  tk1 L8 chốt (có đơn 6.000.000 đã duyệt, thêm một đơn mẫu bị bỏ); tk2 L5 Học phí (mất); tk3 L5 của em đã dừng học (bỏ khỏi tỉ lệ);
--  tk4 còn mở, quá hạn (hết giờ T-30, quá 14 ngày → mất ngày T-16); tk5 còn mở, chưa đến hạn.
insert into app.upsale_ticket (id, code, branch_id, student_id, parent_id, class_id, stage_code, substage_code, origin_code,
                               lost_reason_code, expected_end_date, closed_at)
values
  (pg_temp.id('tk1'), 'TT918-1', pg_temp.id('X'), pg_temp.id('s1'), pg_temp.id('p6'), pg_temp.id('L1'), 'L8', 'L8C', 'TAY', null, pg_temp.t() - 4, now() - interval '5 days'),
  (pg_temp.id('tk2'), 'TT918-2', pg_temp.id('X'), pg_temp.id('s3'), pg_temp.id('p6'), pg_temp.id('L1'), 'L5', 'L5A', 'TAY', 'HOC_PHI', pg_temp.t() - 2, now() - interval '3 days'),
  (pg_temp.id('tk3'), 'TT918-3', pg_temp.id('X'), pg_temp.id('s4'), pg_temp.id('p6'), pg_temp.id('L1'), 'L5', 'L5G', 'HE_THONG', 'DUNG_HOC', pg_temp.t() - 2, now() - interval '2 days'),
  (pg_temp.id('tk4'), 'TT918-4', pg_temp.id('X'), pg_temp.id('s5'), pg_temp.id('p6'), pg_temp.id('L1'), 'L2', 'L2A', 'HE_THONG', null, pg_temp.t() - 30, null),
  (pg_temp.id('tk5'), 'TT918-5', pg_temp.id('X'), pg_temp.id('s2'), pg_temp.id('p6'), pg_temp.id('L1'), 'L1', 'L1A', 'HE_THONG', null, pg_temp.t() + 10, null),
-- Ở Y: ty1 còn mở, đến lượt tháng sau; ty2 đã chốt, đến lượt tháng này.
  (pg_temp.id('ty1'), 'TT918-Y1', pg_temp.id('Y'), pg_temp.id('s8'), pg_temp.id('p6'), pg_temp.id('LY'), 'L4', 'L4A', 'HE_THONG', null, pg_temp.m0() + 40, null),
  (pg_temp.id('ty2'), 'TT918-Y2', pg_temp.id('Y'), pg_temp.id('s8'), pg_temp.id('p6'), pg_temp.id('LY'), 'L8', 'L8C', 'TAY', null, pg_temp.m0() + 2, now());

insert into app.sales_order (code, branch_id, renewal_ticket_id, parent_id, status_code, priced_on, total_amount, approved_at, is_demo, is_opening)
values ('DH918-1', pg_temp.id('X'), pg_temp.id('tk1'), gen_random_uuid(), 'DA_DUYET', pg_temp.t() - 6, 6000000, now() - interval '6 days', false, false),
       ('DH918-2', pg_temp.id('X'), pg_temp.id('tk1'), gen_random_uuid(), 'DA_DUYET', pg_temp.t() - 6, 9000000, now() - interval '6 days', true, false);
-- Thêm cho bài 929: sổ giờ dương (không bao giờ rời vì hết giờ) và buổi sắp tới của L1 (ngày dự kiến hết giờ của ứng viên).
insert into app.hour_ledger (enrollment_id, branch_id, entry_type, hours, session_id, created_at)
values (pg_temp.id('e1'), pg_temp.id('X'), 'CAP_MUA', 2, null, now() - interval '100 days'),
       (pg_temp.id('e2'), pg_temp.id('X'), 'CAP_MUA', 9, null, now() - interval '1 days'),
       (pg_temp.id('e9'), pg_temp.id('Y'), 'CAP_MUA', 4, null, now() - interval '50 days');
insert into app.class_session (class_id, branch_id, session_date, start_time, end_time, status_code, type_code)
select c.id, c.branch_id, pg_temp.t() + 7 * g, '18:00', '19:30', 'NHAP', 'CHINH'
  from app.class c cross join generate_series(1, 4) g
 where c.id in (pg_temp.id('L1'), pg_temp.id('LY'));
set local session_replication_role = origin;

-- ================= Bản cũ (mig 918) để so =================
create function pg_temp.old_bckd_e_exits(p_branches uuid[])
returns table (enrollment_id uuid, exit_date date)
language sql
stable
as $$
  with led as (
    select h.enrollment_id,
           coalesce(s.session_date, (h.created_at at time zone 'Asia/Ho_Chi_Minh')::date) as d,
           row_number() over w as rn,
           sum(h.hours) over (w rows between unbounded preceding and current row) as bal
      from app.hour_ledger h
      left join app.class_session s on s.id = h.session_id
     where p_branches is null or h.branch_id = any (p_branches)
    window w as (partition by h.enrollment_id
                 order by coalesce(s.session_date, (h.created_at at time zone 'Asia/Ho_Chi_Minh')::date), h.seq)),
  agg as (
    select l.enrollment_id, coalesce(max(l.rn) filter (where l.bal > 0), 0) as last_pos, (array_agg(l.bal order by l.rn desc))[1] as final_bal
      from led l group by l.enrollment_id),
  zero as (
    -- Ngày số dư về ≤ 0 lần cuối (sau lần dương cuối cùng), chỉ với ghi danh đang ≤ 0.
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
    left join att a on a.enrollment_id = z.enrollment_id
   where greatest(z.zero_d, a.last_att) + app.get_setting_int('bc_hours_out_idle_days')::integer
         <= (now() at time zone 'Asia/Ho_Chi_Minh')::date;
$$;

create function pg_temp.old_bckd_e_active(p_branches uuid[], p_dates date[])
returns table (d date, student_id uuid, branch_id uuid, class_id uuid, enrollment_id uuid, grade_code text, first_start date)
language sql
stable
as $$
  with ex as (select * from pg_temp.old_bckd_e_exits(p_branches))
  select x.d, e.student_id, c.branch_id, c.id, e.id, c.grade_code,
         -- Ngày bắt đầu học đầu tiên của em ở cơ sở này (để tính số tháng đã học).
         (select min(f.start_date) from app.enrollment_class f join app.enrollment fe on fe.id = f.enrollment_id
           join app.class fc on fc.id = f.class_id
           where fe.student_id = e.student_id and fc.branch_id = c.branch_id and f.end_reason is distinct from 'NHAP_NHAM')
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
                        and h.start_date <= x.d and (h.end_date is null or h.end_date >= x.d));
$$;

create function pg_temp.old_bckd_e_tickets(p_branches uuid[])
returns table (ticket_id uuid, branch_id uuid, class_id uuid, student_id uuid, grade_code text, substage_code text,
               due_month date, expected_end_date date, outcome text, end_date date, revenue bigint)
language sql
stable
as $$
  select t.id, t.branch_id, t.class_id, t.student_id, c.grade_code, t.substage_code,
         date_trunc('month', t.expected_end_date)::date, t.expected_end_date, o.outcome,
         case o.outcome
           when 'QUA_HAN' then t.expected_end_date + app.get_setting_int('upsale_overdue_days', t.branch_id)::integer
           when 'MO' then null
           else (t.closed_at at time zone 'Asia/Ho_Chi_Minh')::date
         end,
         -- E3: tiền của chính phiếu = tổng đơn đã duyệt gắn phiếu, bỏ đơn mẫu và đơn đầu kỳ.
         coalesce((select sum(so.total_amount) from app.sales_order so
                    where so.renewal_ticket_id = t.id and so.status_code = 'DA_DUYET'
                      and not coalesce(so.is_demo, false) and not coalesce(so.is_opening, false)), 0)::bigint
    from app.upsale_ticket t
    join app.class c on c.id = t.class_id and not c.is_demo
    cross join lateral (
      select case
               when t.stage_code = 'L8' then 'CHOT'
               -- L5 do dừng học (Q-84): lịch đối soát đóng phiếu với lý do hệ thống DUNG_HOC (mục 1b dưới).
               when t.stage_code = 'L5' and t.lost_reason_code = 'DUNG_HOC' then 'DUNG'
               when t.stage_code = 'L5' then 'MAT'
               -- Q-84: phiếu còn mở quá hạn tính là chưa tái tục.
               when t.closed_at is null and t.expected_end_date is not null
                    and t.expected_end_date + app.get_setting_int('upsale_overdue_days', t.branch_id)::integer
                        < (now() at time zone 'Asia/Ho_Chi_Minh')::date then 'QUA_HAN'
               else 'MO'
             end as outcome) o
   where p_branches is null or t.branch_id = any (p_branches);
$$;

create function pg_temp.days() returns date[] language sql stable as $$
  select array[pg_temp.t() - 20, pg_temp.t() - 15, pg_temp.t() - 10, pg_temp.t() - 3, pg_temp.t()] $$;
create function pg_temp.br() returns uuid[] language sql stable as $$ select array[pg_temp.id('X'), pg_temp.id('Y')] $$;

-- ================= Ngày rời vì hết giờ =================
select ok((select count(*) from app.bckd_e_exits(pg_temp.br())) > 0, 'Dữ liệu thử có ghi danh rời vì hết giờ (không so hai tập rỗng)');
select set_eq('select * from app.bckd_e_exits(pg_temp.br())', 'select * from pg_temp.old_bckd_e_exits(pg_temp.br())',
              'Ngày rời vì hết giờ: chỉ dựng cửa sổ cho ghi danh tổng giờ <= 0, kết quả như mig 918');
select set_eq('select * from app.bckd_e_exits(null)', 'select * from pg_temp.old_bckd_e_exits(null)',
              'Ngày rời vì hết giờ, mọi cơ sở: như mig 918');

-- ================= Em đang học =================
select ok((select count(*) from app.bckd_e_active(pg_temp.br(), pg_temp.days())) > 0, 'Dữ liệu thử có em đang học');
select set_eq('select * from app.bckd_e_active(pg_temp.br(), pg_temp.days())',
              'select * from pg_temp.old_bckd_e_active(pg_temp.br(), pg_temp.days())',
              'Em đang học nhiều ngày: ngày bắt đầu đầu tiên gom một lần, kết quả như mig 918');
select set_eq('select * from app.bckd_e_active(null, array[pg_temp.t()])', 'select * from pg_temp.old_bckd_e_active(null, array[pg_temp.t()])',
              'Em đang học hôm nay, mọi cơ sở: như mig 918');

-- ================= Phiếu tái tục =================
-- Mig 963 thêm cột partial: so các cột cũ (dữ liệu thử không có phiếu Toán theo em nên kết quả cũ giữ nguyên).
select ok((select count(*) from app.bckd_e_tickets(pg_temp.br())) > 0, 'Dữ liệu thử có phiếu tái tục');
select set_eq('select ticket_id, branch_id, class_id, student_id, grade_code, substage_code, due_month, expected_end_date, outcome, end_date, revenue from app.bckd_e_tickets(pg_temp.br())', 'select * from pg_temp.old_bckd_e_tickets(pg_temp.br())',
              'Phiếu kèm kết cục và tiền: tham số quá hạn đọc một lần mỗi cơ sở, kết quả như mig 918');
select set_eq('select ticket_id, branch_id, class_id, student_id, grade_code, substage_code, due_month, expected_end_date, outcome, end_date, revenue from app.bckd_e_tickets(null)', 'select * from pg_temp.old_bckd_e_tickets(null)',
              'Phiếu kèm kết cục và tiền, mọi cơ sở: như mig 918');

-- ================= Ứng viên tái tục =================
select ok((select count(*) from app.bckd_e_cands(pg_temp.br()) where expected_end_date is not null) > 0,
          'Dữ liệu thử có ứng viên có ngày dự kiến hết giờ theo lịch buổi');
select set_eq('select * from app.bckd_e_cands(null)',
              'select student_id, class_id, branch_id, expected_end_date from app.upsale_candidates()',
              'Ứng viên cho báo cáo trùng app.upsale_candidates() (luật GD-07) ở các cột báo cáo dùng');
select set_eq('select * from app.bckd_e_cands(pg_temp.br())',
              'select student_id, class_id, branch_id, expected_end_date from app.upsale_candidates() where branch_id = any (pg_temp.br())',
              'Ứng viên lọc theo cơ sở như lọc sau trên app.upsale_candidates()');

-- ================= Tái tục 12 tháng =================
select ok((select count(*) from app.bckd_e_renew_months(pg_temp.br(), pg_temp.t())) > 0, 'Dữ liệu thử có phiếu kết thúc trong 12 tháng');
select set_eq('select k, m, branch_id, chot, lost, revenue from app.bckd_e_renew_months(pg_temp.br(), pg_temp.t())',
              $$select mo.k, mo.m, r.branch_id, r.chot, r.lost, r.revenue
                  from app.bckd_e_months(pg_temp.t(), 12) mo
                  cross join lateral app.bckd_e_renew(pg_temp.br(), mo.m, (mo.m + interval '1 month - 1 day')::date) r
                 where r.chot + r.lost > 0$$,
              'Tái tục 12 tháng một lần quét = từng tháng gọi app.bckd_e_renew (bỏ tháng trống)');
select is(app.bckd_e_m10('T1', pg_temp.m0(), pg_temp.t(), pg_temp.m0() - 30, pg_temp.m0() - 1, pg_temp.br()) -> 'series',
          (select jsonb_agg(jsonb_build_object('month', mo.m, 'value', app.bckd_pct(r.chot, r.chot + r.lost), 'n', coalesce(r.chot + r.lost, 0)) order by mo.k)
             from app.bckd_e_months(pg_temp.t(), 12) mo
             cross join lateral app.bckd_e_renew(pg_temp.br(), mo.m, (mo.m + interval '1 month - 1 day')::date) r where r.branch_id is null),
          'M10: chuỗi 12 tháng như mig 918');
select is(app.bckd_e_m11('T1', pg_temp.m0(), pg_temp.t(), pg_temp.m0() - 30, pg_temp.m0() - 1, pg_temp.br()) -> 'series',
          (select jsonb_agg(jsonb_build_object('month', mo.m, 'value', round(r.revenue::numeric / nullif(r.chot, 0)), 'n', coalesce(r.chot, 0)) order by mo.k)
             from app.bckd_e_months(pg_temp.t(), 12) mo
             cross join lateral app.bckd_e_renew(pg_temp.br(), mo.m, (mo.m + interval '1 month - 1 day')::date) r where r.branch_id is null),
          'M11: chuỗi 12 tháng như mig 918');

-- ================= M13 =================
select is(app.bckd_e_m13('T1', pg_temp.m0(), pg_temp.t(), pg_temp.m0() - 30, pg_temp.t() - 20, pg_temp.br()) -> 'series',
          (select jsonb_agg(jsonb_build_object('month', mo.m, 'value', (select count(distinct a.student_id)
                     from pg_temp.old_bckd_e_active(pg_temp.br(), array[least((mo.m + interval '1 month - 1 day')::date, pg_temp.t())]) a)) order by mo.k)
             from app.bckd_e_months(pg_temp.t(), 12) mo),
          'M13: chuỗi 12 tháng một lần gọi, số như mig 918');
select is((app.bckd_e_m13('T1', pg_temp.m0(), pg_temp.t(), pg_temp.m0() - 30, pg_temp.t() - 20, pg_temp.br()) ->> 'cmp')::int,
          (select count(distinct a.student_id)::int from pg_temp.old_bckd_e_active(pg_temp.br(), array[pg_temp.t() - 20]) a),
          'M13: số so sánh như mig 918');

-- ================= Chặn =================
select ok(not has_function_privilege('authenticated', 'app.bckd_e_cands(uuid[])', 'execute'),
          'Chặn: người dùng không gọi thẳng được hàm ứng viên báo cáo');
select ok(not has_function_privilege('authenticated', 'app.bckd_e_renew_months(uuid[], date)', 'execute'),
          'Chặn: người dùng không gọi thẳng được hàm tái tục 12 tháng');
select ok(not has_function_privilege('anon', 'app.bckd_e_active(uuid[], date[])', 'execute'),
          'Chặn: khách không gọi được hàm em đang học');

select * from finish();
rollback;
