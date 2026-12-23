-- Mig 1023: «Số lớp cần chú ý» (app.bckd_t1_m17) đọc tham số một lần mỗi cơ sở. Kết quả phải BẰNG bản 970.
-- Dữ liệu giả chép từ bài 921 (hai cơ sở giả X = CS9181, Y = CS9182): lớp nhóm, lớp mẫu, kèm riêng, điểm danh, phiếu tái tục.
-- Bản 970 chép nguyên văn vào pg_temp.m17_cu để so; mỗi bộ tham số ghi đè theo cơ sở so JSON hai bản.
begin;
create extension if not exists pgtap with schema extensions;
select no_plan();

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
set local session_replication_role = origin;

-- ================= Bản 970 (nguyên văn, chỉ đổi tên) =================
create function pg_temp.m17_cu(p_branches uuid[])
returns jsonb
language sql
stable
set search_path = ''
as $$
  with td as (select (now() at time zone 'Asia/Ho_Chi_Minh')::date as d),
       -- Lớp đang chạy (cùng luật QUY_MO_LOP, mig 918): Đã duyệt, có ít nhất một em đang học ngày chốt, không phải lớp mẫu.
       -- Mig 970: lớp kèm riêng (loại LR) đánh dấu như QUY_MO_LOP (app.bckd_e_scale_dims, mig 960) để tách mẫu số.
       cls as (select distinct c.id, c.branch_id, coalesce(c.group_id, c.id) as unit_id, c.class_type_code = 'LR' as is_private
                 from td cross join lateral app.bckd_e_active(p_branches, array[td.d]) a
                 join app.class c on c.id = a.class_id
                where c.status_code = 'DA_DUYET' and not c.is_demo),
       fill as (select f.class_id, f.bucket from td cross join lateral app.bckd_e_fill(p_branches, td.d) f),
       -- Cửa sổ chuyên cần theo từng cơ sở: một lần gọi mỗi cơ sở (không theo lớp).
       att as (select a.class_id, app.bckd_pct(sum(a.present), sum(a.marked)) as pct
                 from td cross join unnest(p_branches) as b(id)
                 cross join lateral app.bckd_e_attend(array[b.id], td.d - app.get_setting_int('bc_attend_window_days', b.id)::integer, td.d) a
                group by a.class_id),
       rn as (select t.class_id, app.bckd_pct(count(*) filter (where t.outcome = 'CHOT'), count(*)) as pct, count(*) as n
                from td cross join lateral app.bckd_e_ticket_classes(p_branches) t
               where t.outcome in ('CHOT', 'MAT', 'QUA_HAN')
                 and t.end_date between (td.d - make_interval(months => app.get_setting_int('bc_potential_months', t.branch_id)::integer))::date and td.d
               group by t.class_id),
       rc as (select c.branch_id, c.unit_id, c.is_private,
                    coalesce(f.bucket = 'VANG', false) as fill_bad,
                    coalesce(app.bckd_rate_status(att.pct, null::integer, app.get_setting_int('bc_attend_good_pct', c.branch_id),
                                                  app.get_setting_int('bc_attend_bad_pct', c.branch_id), true, c.branch_id) = 'XAU', false) as attend_bad,
                    coalesce(app.bckd_rate_status(rn.pct, rn.n::integer, app.get_setting_int('bc_renew_good_pct', c.branch_id),
                                                  app.get_setting_int('bc_renew_bad_pct', c.branch_id), true, c.branch_id) = 'XAU', false) as renew_bad
               from cls c
               left join fill f on f.class_id = c.id
               left join att on att.class_id = c.id
               left join rn on rn.class_id = c.id),
       -- Mig 960 (Q-130): một nhóm lớp (Đại + Hình) là MỘT lớp cần chú ý nếu lớp nào trong nhóm có vấn đề; lớp không có nhóm như cũ.
       -- Mig 970: đơn vị lớp là kèm riêng khi mọi lớp trong đơn vị là kèm riêng (bool_and, như QUY_MO_LOP).
       r as (select rc.branch_id, bool_and(rc.is_private) as is_private,
                    bool_or(rc.fill_bad) as fill_bad, bool_or(rc.attend_bad) as attend_bad, bool_or(rc.renew_bad) as renew_bad
               from rc group by rc.branch_id, rc.unit_id),
       g as (select b.id as branch_id, count(r.branch_id) as total,
                    count(r.branch_id) filter (where r.fill_bad or r.attend_bad or r.renew_bad) as bad,
                    count(r.branch_id) filter (where r.fill_bad) as fill_bad, count(r.branch_id) filter (where r.attend_bad) as attend_bad,
                    count(r.branch_id) filter (where r.renew_bad) as renew_bad,
                    -- Mig 970 (Soi UX báo cáo Lô 2 dòng 3): tách lớp nhóm và kèm riêng, cùng mẫu số với thẻ «Lớp đang chạy».
                    count(r.branch_id) filter (where not r.is_private) as group_total,
                    count(r.branch_id) filter (where not r.is_private and (r.fill_bad or r.attend_bad or r.renew_bad)) as group_bad,
                    count(r.branch_id) filter (where r.is_private) as private_total,
                    count(r.branch_id) filter (where r.is_private and (r.fill_bad or r.attend_bad or r.renew_bad)) as private_bad
               from unnest(p_branches) with ordinality as b(id, ord)
               left join r on r.branch_id = b.id
              group by b.id, b.ord)
  select app.bckd_e_pack('T1', (select coalesce(sum(g.bad), 0) from g), null, (select coalesce(sum(g.total), 0) from g)::bigint, null,
           (select jsonb_agg(jsonb_build_object('branch_id', g.branch_id, 'value', g.bad, 'total', g.total, 'fill_bad', g.fill_bad,
                                                'attend_bad', g.attend_bad, 'renew_bad', g.renew_bad,
                                                'group_total', g.group_total, 'group_bad', g.group_bad,
                                                'private_total', g.private_total, 'private_bad', g.private_bad)
                             order by array_position(p_branches, g.branch_id)) from g),
           null, null, null);
$$;

create function pg_temp.giong(p_ten text) returns text language sql as $$
  select is(app.bckd_t1_m17(array[pg_temp.id('X'), pg_temp.id('Y')]), pg_temp.m17_cu(array[pg_temp.id('X'), pg_temp.id('Y')]), p_ten)
$$;
create function pg_temp.dat(p_key text, p_branch text, p_value text) returns void language plpgsql as $$
begin
  set local session_replication_role = replica;
  insert into app.setting_branch (setting_key, branch_id, value) values (p_key, pg_temp.id(p_branch), p_value)
  on conflict (setting_key, branch_id) do update set value = excluded.value, is_active = true;
  set local session_replication_role = origin;
end $$;

-- ================= Luật: kết quả không đổi so với bản 970 =================
select pg_temp.giong('Tham số chung: kết quả bằng bản 970');
select is(app.bckd_t1_m17(array[pg_temp.id('X')]), pg_temp.m17_cu(array[pg_temp.id('X')]), 'Chỉ cơ sở X: kết quả bằng bản 970');

-- Chuyên cần L1 = 4/6 (67%): ngưỡng X cao thì XẤU, Y giữ chung.
select pg_temp.dat('bc_attend_good_pct', 'X', '95');
select pg_temp.dat('bc_attend_bad_pct', 'X', '90');
select pg_temp.giong('Ngưỡng chuyên cần ghi đè ở X: kết quả bằng bản 970');
select ok((app.bckd_t1_m17(array[pg_temp.id('X'), pg_temp.id('Y')]) -> 'by_branch' -> 0 ->> 'attend_bad')::int >= 1,
          'Ngưỡng chuyên cần ghi đè ở X: có lớp chuyên cần XẤU (bộ thử chạm nhánh này)');

-- Tái tục: mẫu tối thiểu 1, ngưỡng cao thì XẤU.
select pg_temp.dat('bc_min_sample', 'X', '1');
select pg_temp.dat('bc_renew_good_pct', 'X', '100');
select pg_temp.dat('bc_renew_bad_pct', 'X', '95');
select pg_temp.giong('Ngưỡng tái tục và mẫu tối thiểu ghi đè ở X: kết quả bằng bản 970');
select ok((app.bckd_t1_m17(array[pg_temp.id('X'), pg_temp.id('Y')]) -> 'by_branch' -> 0 ->> 'renew_bad')::int >= 1,
          'Ngưỡng tái tục ghi đè ở X: có lớp tái tục XẤU (bộ thử chạm nhánh này)');

-- Chặn: mẫu nhỏ hơn mẫu tối thiểu thì không xếp hạng tái tục.
select pg_temp.dat('bc_min_sample', 'X', '999');
select pg_temp.giong('Mẫu tái tục nhỏ hơn mẫu tối thiểu: kết quả bằng bản 970');
select is((app.bckd_t1_m17(array[pg_temp.id('X'), pg_temp.id('Y')]) -> 'by_branch' -> 0 ->> 'renew_bad')::int, 0,
          'Chặn: mẫu tái tục nhỏ hơn mẫu tối thiểu thì không tính tái tục XẤU');

-- Cửa sổ chuyên cần và số tháng tái tục ghi đè khác nhau ở hai cơ sở.
select pg_temp.dat('bc_attend_window_days', 'X', '7');
select pg_temp.dat('bc_potential_months', 'Y', '1');
select pg_temp.dat('bc_attend_good_pct', 'Y', '100');
select pg_temp.dat('bc_attend_bad_pct', 'Y', '100');
select pg_temp.giong('Cửa sổ và số tháng ghi đè khác nhau ở hai cơ sở: kết quả bằng bản 970');
select is(app.bckd_t1_m17(array[pg_temp.id('Y'), pg_temp.id('X')]), pg_temp.m17_cu(array[pg_temp.id('Y'), pg_temp.id('X')]),
          'Đổi thứ tự cơ sở: kết quả bằng bản 970 (giữ thứ tự by_branch)');

-- ================= Quyền =================
select ok(not has_function_privilege('authenticated', 'app.bckd_t1_m17(uuid[])', 'execute'),
          'Chặn: người dùng không gọi thẳng hàm M17');
select ok(not has_function_privilege('anon', 'app.bckd_t1_m17(uuid[])', 'execute'),
          'Chặn: người chưa đăng nhập không gọi thẳng hàm M17');

select * from finish();
rollback;
