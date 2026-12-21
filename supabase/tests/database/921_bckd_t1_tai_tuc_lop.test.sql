-- Mig 921 (Code B): Tầng 1 theo cơ sở, phần Tái tục và Lớp. Dữ liệu giả chép từ bài 918 (hai cơ sở giả X, Y).
-- Dữ liệu giả ở hai cơ sở giả riêng (CS9181 = X, CS9182 = Y) để số không lẫn với seed. Dựng thẳng bằng quyền chủ, tắt trigger lúc dựng.
-- Kỳ xem: 20 ngày gần nhất (T-20 .. T, T = hôm nay giờ Việt Nam) để không phụ thuộc ngày trong tháng.
-- Quyền: gọi qua hàm chung app.report_business (mig 917) và bảng lớp app.report_class_table, bằng tài khoản giả ở cuối bài.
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
set local session_replication_role = origin;

-- ================= Mig 921: chuỗi theo cơ sở và lớp cần chú ý =================
create temp table rs as select app.bckd_t1_renew_series(pg_temp.t(), array[pg_temp.id('X'), pg_temp.id('Y')]) as j;
create temp table ls as select app.bckd_t1_lop_series(pg_temp.t(), array[pg_temp.id('X'), pg_temp.id('Y')]) as j;
create temp table m17 as select app.bckd_t1_m17(array[pg_temp.id('X'), pg_temp.id('Y')]) as j;
create function pg_temp.bb(p_j jsonb, p_key text) returns jsonb language sql stable as $$
  select x from jsonb_array_elements(p_j -> 'by_branch') x where (x ->> 'branch_id')::uuid = pg_temp.id(p_key) $$;

select is((select jsonb_array_length(j -> pg_temp.id('X')::text -> 'series') from rs), 12, 'Tái tục 12 tháng theo cơ sở');
select is((select j -> pg_temp.id('X')::text -> 'series' -> 11 -> 'value' from rs),
          (select to_jsonb(app.bckd_pct(r.chot, r.chot + r.lost)) from app.bckd_e_renew(array[pg_temp.id('X')], pg_temp.m0(), (pg_temp.m0() + interval '1 month - 1 day')::date) r
            where r.branch_id = pg_temp.id('X')), 'Tái tục tháng này của X lấy dòng của X, không phải dòng tổng');
select is((select (j -> pg_temp.id('X')::text -> 'active' -> 11 ->> 'value')::int from ls), 4, 'Đang học cuối tháng đang chạy ở X (= hôm nay): 4 em (E1)');
select is((select (j -> pg_temp.id('Y')::text -> 'active' -> 11 ->> 'value')::int from ls), 1, 'Đang học ở Y: 1 em, không cộng lẫn X');
select is((select sum((w ->> 'n')::int) from ls, jsonb_array_elements(ls.j -> pg_temp.id('X')::text -> 'attend') w)::int, 6,
          'Chuyên cần 12 tuần ở X: 6 ô đã điểm danh (bỏ học thử, ô không hiệu lực)');
select is((select jsonb_array_length(j -> pg_temp.id('Y')::text -> 'attend') from ls), 12, 'Chuyên cần theo tuần có đủ 12 tuần cả khi không có buổi');

select is((select (pg_temp.bb(j, 'X') ->> 'total')::int from m17), 3, 'Lớp cần chú ý: X có 3 lớp đang chạy (L1, L2, LR1)');
select is((select (pg_temp.bb(j, 'X') ->> 'fill_bad')::int from m17), 1, 'Lớp cần chú ý: L1 lấp đầy dưới ngưỡng (VANG) bị đếm');
select ok((select (pg_temp.bb(j, 'X') ->> 'value')::int between 1 and 3 from m17), 'Lớp cần chú ý: số lớp xấu không quá số lớp');
select is((select (j ->> 'n')::int from m17), 4, 'Lớp cần chú ý: tổng lớp hai cơ sở');
-- Bị chặn
select is((select (pg_temp.bb(j, 'X') ->> 'total')::int from m17), (select count(*)::int from app.class where branch_id = pg_temp.id('X') and not is_demo),
          'Chặn: lớp mẫu (L5) không vào lớp cần chú ý');
select ok(not has_function_privilege('authenticated', 'app.bckd_t1_m17(uuid[])', 'execute'), 'Chặn: hàm lớp cần chú ý không cấp cho người dùng');
select ok(not has_function_privilege('authenticated', 'app.bckd_t1_lop_series(date, uuid[])', 'execute'), 'Chặn: hàm chuỗi lớp theo cơ sở không cấp cho người dùng');
select ok(not has_function_privilege('authenticated', 'app.bckd_t1_enrich(text, jsonb, date, date, date, date, uuid[], boolean)', 'execute'),
          'Chặn: bước làm giàu Tầng 1 không cấp cho người dùng');
-- Gắn vào kết quả phần: bước làm giàu Tầng 1
create temp table en as
select app.bckd_t1_enrich('LOP', app.bckd_section_e('T1', pg_temp.t() - 20, pg_temp.t(), pg_temp.t() - 41, pg_temp.t() - 21,
                                                    array[pg_temp.id('X'), pg_temp.id('Y')], null, array['LOP']),
                          pg_temp.t() - 20, pg_temp.t(), pg_temp.t() - 41, pg_temp.t() - 21, array[pg_temp.id('X'), pg_temp.id('Y')], false) as j;
select ok((select j ? 'M17_LOP_CAN_CHU_Y' from en), 'Phần Lớp ở Tầng 1 có chỉ số mới M17 «Số lớp cần chú ý»');
select ok((select bool_and(x ? 'series') from en, jsonb_array_elements(en.j -> 'M13_DANG_HOC' -> 'by_branch') x), 'M13 ở Tầng 1: mỗi cơ sở có chuỗi 12 tháng');
select ok((select bool_and(x ? 'series') from en, jsonb_array_elements(en.j -> 'M15_CHUYEN_CAN' -> 'by_branch') x), 'M15 ở Tầng 1: mỗi cơ sở có chuỗi 12 tuần');

select * from finish();
rollback;
