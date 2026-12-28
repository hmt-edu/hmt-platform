-- Mig 1128: app.bckd_e_renew_future, app.bckd_e_renew_future_staff dò một lần cho hai tháng (app.bckd_e_due_months). Kết quả phải y cách cũ
-- (lateral app.bckd_e_due từng tháng, mig 1074, 1088). Dữ liệu giả: chép phần dựng của bài 1074 (hai cơ sở giả X, Y, phiếu và em đến lượt tháng tới).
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
  ('sales'), ('bm'), ('ke'), ('p6'), ('LF'), ('u20'), ('e20'), ('tf1'), ('tf2'), ('tf3'), ('tf4'), ('sf1'), ('sf2');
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
set local session_replication_role = origin;

-- ================= Mig 1074 =================
create function pg_temp.fx(p_k integer) returns record language sql stable as $$
  select f.chot, f.due from app.bckd_e_renew_future(array[pg_temp.id('X')], pg_temp.t()) f where f.k = p_k and f.branch_id = pg_temp.id('X') $$;
create temp table b0 as
  select f.k, f.chot, f.due from app.bckd_e_renew_future(array[pg_temp.id('X')], pg_temp.t()) f where f.branch_id = pg_temp.id('X');

-- Tháng tới (m0 + 40 ngày luôn rơi vào tháng sau; m0 + 70 vào tháng sau nữa):
--  tf1 đã chốt sớm (L8); tf2 còn mở; tf3 dừng học (không vào mẫu); s20 chưa có phiếu, hết giờ ở buổi m0 + 38 (lớp LF, 2 buổi × 1,5 giờ = 3 giờ);
--  tf4 còn mở ở tháng sau nữa.
set local session_replication_role = replica;
insert into app.class (id, code, branch_id, year_code, subject_code, grade_code, class_type_code, level_code, status_code,
                       max_students, start_date, total_sessions, is_demo)
values (pg_temp.id('LF'), 'L1074-F', pg_temp.id('X'), '2627', 'VAN', 'K02', 'CB', 'S', 'DA_DUYET', 10, pg_temp.t() - 30, 40, false);
insert into app.student (id, code, parent_id, full_name, birth_year, branch_id)
values (pg_temp.id('u20'), 'HS1074-20', pg_temp.id('p6'), 'Em s20', 2015, pg_temp.id('X'));
insert into app.enrollment (id, code, student_id, parent_id, branch_id, status_code, delivery_mode_code, is_demo)
values (pg_temp.id('e20'), 'GD1074-20', pg_temp.id('u20'), pg_temp.id('p6'), pg_temp.id('X'), 'DANG_HOC', 'OFF', false);
insert into app.enrollment_class (enrollment_id, class_id, branch_id, start_date) values (pg_temp.id('e20'), pg_temp.id('LF'), pg_temp.id('X'), pg_temp.t() - 30);
insert into app.hour_ledger (enrollment_id, branch_id, entry_type, hours, created_at) values (pg_temp.id('e20'), pg_temp.id('X'), 'CAP_MUA', 3, now() - interval '30 days');
insert into app.class_session (id, class_id, branch_id, session_date, start_time, end_time, status_code)
values (pg_temp.id('sf1'), pg_temp.id('LF'), pg_temp.id('X'), pg_temp.m0() + 35, '18:00', '19:30', 'NHAP'),
       (pg_temp.id('sf2'), pg_temp.id('LF'), pg_temp.id('X'), pg_temp.m0() + 38, '18:00', '19:30', 'NHAP');
insert into app.upsale_ticket (id, code, branch_id, student_id, parent_id, class_id, stage_code, substage_code, origin_code,
                               lost_reason_code, expected_end_date, closed_at)
values
  (pg_temp.id('tf1'), 'TT1074-1', pg_temp.id('X'), pg_temp.id('s10'), pg_temp.id('p6'), pg_temp.id('L2'), 'L8', 'L8C', 'TAY', null, pg_temp.m0() + 40, now()),
  (pg_temp.id('tf2'), 'TT1074-2', pg_temp.id('X'), pg_temp.id('s11'), pg_temp.id('p6'), pg_temp.id('LR1'), 'L2', 'L2A', 'HE_THONG', null, pg_temp.m0() + 45, null),
  (pg_temp.id('tf3'), 'TT1074-3', pg_temp.id('X'), pg_temp.id('s3'), pg_temp.id('p6'), pg_temp.id('L2'), 'L5', 'L5G', 'HE_THONG', 'DUNG_HOC', pg_temp.m0() + 45, now()),
  (pg_temp.id('tf4'), 'TT1074-4', pg_temp.id('X'), pg_temp.id('s1'), pg_temp.id('p6'), pg_temp.id('L2'), 'L2', 'L2A', 'HE_THONG', null, pg_temp.m0() + 70, null);
set local session_replication_role = origin;

-- ================= Mig 1128: so với cách cũ =================
-- Cách cũ (mig 1074): mỗi tháng một lần app.bckd_e_due, chỉ tháng còn ở tương lai.
create function pg_temp.old_future(p_branches uuid[], p_to date)
returns table (k integer, m date, branch_id uuid, chot bigint, due bigint) language sql stable as $$
  with mo as (
    select 11 + i as k, (date_trunc('month', p_to::timestamp) + make_interval(months => i))::date as m from generate_series(1, 2) i)
  select mo.k, mo.m, d.branch_id, d.chot, d.chot + d.lost + d.open_cnt + d.no_ticket
    from mo cross join lateral app.bckd_e_due(p_branches, mo.m) d
   where mo.m > date_trunc('month', (now() at time zone 'Asia/Ho_Chi_Minh'))::date $$;
-- Cách cũ (mig 1088) của bảng theo người phụ trách.
create function pg_temp.old_staff(p_branches uuid[], p_to date)
returns table (k integer, m date, owner_id uuid, due bigint, chot bigint) language sql stable as $$
  with mo as (select f.k, f.m from pg_temp.old_future(p_branches, p_to) f where f.branch_id is null),
  tk as (select mo.k, mo.m, u.owner_id, t.outcome from app.bckd_e_tickets(p_branches) t join mo on mo.m = t.due_month
           join app.upsale_ticket u on u.id = t.ticket_id where t.outcome <> 'DUNG'),
  parts as (select tk.k, tk.m, tk.owner_id, count(*) as due, count(*) filter (where tk.outcome = 'CHOT') as chot from tk group by 1, 2, 3
            union all
            select mo.k, mo.m, null::uuid, d.no_ticket, 0::bigint from mo cross join lateral app.bckd_e_due(p_branches, mo.m) d
             where d.branch_id is null and d.no_ticket > 0)
  select p.k, p.m, p.owner_id, sum(p.due)::bigint, sum(p.chot)::bigint from parts p group by 1, 2, 3 $$;

-- Các kỳ: tháng này, tháng trước, 4 tháng trước (không còn tháng tương lai), tháng sau (cả hai tháng tới đều ở tương lai).
-- Các bộ cơ sở: X, Y, X và Y, mọi cơ sở (trống).
create temp table ca (p_to date, br uuid[], ten text);
insert into ca
select d.p_to, b.br, d.ten || ' · ' || b.ten
  from (values (pg_temp.t(), 'tháng này'), ((pg_temp.m0() - interval '1 month')::date, 'tháng trước'),
               ((pg_temp.m0() - interval '4 months')::date, '4 tháng trước'), ((pg_temp.m0() + interval '1 month')::date, 'tháng sau')) d (p_to, ten)
  cross join (values (array[pg_temp.id('X')], 'X'), (array[pg_temp.id('Y')], 'Y'), (array[pg_temp.id('X'), pg_temp.id('Y')], 'X, Y'),
                     (null::uuid[], 'mọi cơ sở')) b (br, ten);

select ok((select count(*) from app.bckd_e_renew_future(array[pg_temp.id('X')], pg_temp.t())) > 0,
          '1128: dữ liệu giả có tháng tới để so (bài không so trên tập rỗng)');
select ok((select count(*) from app.bckd_e_renew_future_staff(array[pg_temp.id('X')], pg_temp.t())) > 0,
          '1128: dữ liệu giả có dòng theo người phụ trách để so');

select results_eq(
  format('select k, m, branch_id, chot, due from app.bckd_e_renew_future(%L::uuid[], %L::date) order by k, branch_id nulls last', c.br, c.p_to),
  format('select k, m, branch_id, chot, due from pg_temp.old_future(%L::uuid[], %L::date) order by k, branch_id nulls last', c.br, c.p_to),
  '1128: hai tháng tới y cách cũ (' || c.ten || ')')
  from ca c;

select results_eq(
  format('select k, m, owner_id, due, chot from app.bckd_e_renew_future_staff(%L::uuid[], %L::date) order by k, owner_id nulls last', c.br, c.p_to),
  format('select k, m, owner_id, due, chot from pg_temp.old_staff(%L::uuid[], %L::date) order by k, owner_id nulls last', c.br, c.p_to),
  '1128: bảng theo người phụ trách y cách cũ (' || c.ten || ')')
  from ca c;

-- Luật lọc tháng: kỳ 4 tháng trước không còn tháng tương lai nào.
select is((select count(*)::integer from app.bckd_e_renew_future(array[pg_temp.id('X')], (pg_temp.m0() - interval '4 months')::date)), 0,
          '1128: tháng đã qua và tháng hiện tại không vào hai tháng tới');

-- Quyền giữ như cũ (create or replace không cấp lại).
select ok(not has_function_privilege('authenticated', 'app.bckd_e_renew_future(uuid[], date)', 'execute'),
          '1128 chặn: người dùng không gọi thẳng hàm hai tháng tới');
select ok(not has_function_privilege('authenticated', 'app.bckd_e_renew_future_staff(uuid[], date)', 'execute'),
          '1128 chặn: người dùng không gọi thẳng hàm theo người phụ trách');

select * from finish();
rollback;
