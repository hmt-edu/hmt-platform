-- Mig 1088: màn «Tái tục, xem trước T+2»: app.report_renew_preview (12 tháng + 2 tháng tới, bảng theo nhân viên phụ trách phiếu).
-- Dữ liệu giả: phần dựng chép từ bài 1074 (chép từ 921). So theo độ chênh trước/sau để không phụ thuộc ngày chạy.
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
  ('sales'), ('bm'), ('ke'), ('p6'), ('LF'), ('u20'), ('e20'), ('tf1'), ('tf2'), ('tf3'), ('tf4'), ('sf1'), ('sf2'), ('o1'), ('o2'), ('mgr');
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

-- Người phụ trách: tf1 (đã chốt sớm), tf2 (còn mở) của o1; tf4 (tháng sau nữa) của o2; tf3 dừng học (không tính).
create temp table s0 as select * from app.bckd_e_renew_future_staff(array[pg_temp.id('X')], pg_temp.t());
set local session_replication_role = replica;
insert into auth.users (id, aud, role, email) select pg_temp.id(x), 'authenticated', 'authenticated', x || '@bc1088.hoamatoan.invalid' from unnest(array['o1', 'o2', 'mgr']) x;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select pg_temp.id(x), 'Giả ' || x, x || '@bc1088.hoamatoan.invalid', pg_temp.id('X'), false from unnest(array['o1', 'o2', 'mgr']) x;
insert into app.user_role (user_id, role_code) values (pg_temp.id('o1'), 'CSKH'), (pg_temp.id('o2'), 'CSKH'), (pg_temp.id('mgr'), 'BRANCH_MANAGER');
update app.upsale_ticket set owner_id = pg_temp.id('o1') where id in (pg_temp.id('tf1'), pg_temp.id('tf2'), pg_temp.id('tf3'));
update app.upsale_ticket set owner_id = pg_temp.id('o2') where id = pg_temp.id('tf4');
set local session_replication_role = origin;
create temp table s1 as select * from app.bckd_e_renew_future_staff(array[pg_temp.id('X')], pg_temp.t());

select is((select due from s1 where owner_id = pg_temp.id('o1') and k = 12), 2::bigint, '1088: tháng tới, người phụ trách có 2 em đến lượt (bỏ phiếu dừng học)');
select is((select chot from s1 where owner_id = pg_temp.id('o1') and k = 12), 1::bigint, '1088: tháng tới, đã chốt sớm 1');
select is((select due from s1 where owner_id = pg_temp.id('o2') and k = 13), 1::bigint, '1088: tháng sau nữa tính cho người phụ trách phiếu');
-- Các dòng (kể cả em chưa có phiếu) cộng lại bằng dòng cơ sở.
select is((select sum(due) from s1 where k = 12)::bigint,
          (select f.due from app.bckd_e_renew_future(array[pg_temp.id('X')], pg_temp.t()) f where f.k = 12 and f.branch_id = pg_temp.id('X')),
          '1088: cộng các dòng nhân viên = em đến lượt của cơ sở');
select is((select sum(due) from s1 where k = 12 and owner_id is null)::bigint - coalesce((select sum(due) from s0 where k = 12 and owner_id is null), 0)::bigint,
          -2::bigint, '1088: phiếu đã gắn người thì rời dòng «chưa phân công»');

-- Hàm của màn: quyền và hình kết quả.
select set_config('request.jwt.claims', (app.custom_access_token_hook(jsonb_build_object('user_id', pg_temp.id('mgr'),
  'claims', jsonb_build_object('sub', pg_temp.id('mgr'), 'role', 'authenticated', 'aal', 'aal2'))) -> 'claims')::text, true);
grant select on pg_temp.k to authenticated;
grant execute on all functions in schema pg_temp to authenticated;
grant select on s1 to authenticated;
set local role authenticated;
create temp table rv as select app.report_renew_preview('T2', pg_temp.id('X'), pg_temp.t()) as j;
select is((select jsonb_array_length(j -> 'series') from rv), 14, '1088: chuỗi 12 tháng + 2 tháng tới');
select is((select count(*)::integer from rv, jsonb_array_elements(j -> 'series') e where (e ->> 'future')::boolean), 2, '1088: hai điểm cuối là tháng tới');
select is((select (j -> 'series' -> 12 ->> 'chot')::bigint from rv), (select sum(chot) from s1 where k = 12)::bigint, '1088: tháng tới lấy số đã chốt sớm');
select is((select (e -> 'months' -> 0 ->> 'due')::bigint from rv, jsonb_array_elements(j -> 'staff') e where (e ->> 'owner_id')::uuid = pg_temp.id('o1')),
          2::bigint, '1088: bảng nhân viên có dòng người phụ trách');
select is((select e ->> 'name' from rv, jsonb_array_elements(j -> 'staff') e where (e ->> 'owner_id')::uuid = pg_temp.id('o1')), 'Giả o1', '1088: dòng có tên nhân viên');
select ok((select (j ->> 'threshold_pct') is not null from rv), '1088: có vạch ngưỡng từ tham số');
-- T1 (Tổng quan công ty): cộng dồn các cơ sở trong phạm vi Tổng quan của người xem; tầng lạ bị chặn.
select is((select jsonb_array_length(app.report_renew_preview('T1', null, pg_temp.t()) -> 'series')), 14,
          '1088: Tổng quan công ty cũng có 12 tháng + 2 tháng tới');
select ok((select (app.report_renew_preview('T1', null, pg_temp.t()) -> 'series' -> 12 ->> 'due')::bigint >= (select (j -> 'series' -> 12 ->> 'due')::bigint from rv)),
          '1088: Tổng quan cộng dồn các cơ sở trong phạm vi (không ít hơn một cơ sở)');
select is(pg_temp.err($$select app.report_renew_preview('T9', pg_temp.id('X'), pg_temp.t())$$), 'HMT_BAO_CAO_TANG_SAI', '1088 chặn: loại báo cáo lạ');
select is(pg_temp.err($$select app.report_renew_preview('T2', pg_temp.id('Y'), pg_temp.t())$$), 'HMT_KHONG_CO_QUYEN', '1088 chặn: Trưởng cơ sở không xem cơ sở khác');
reset role;
select ok(not has_function_privilege('authenticated', 'app.bckd_e_renew_future_staff(uuid[], date)', 'execute'), '1088 chặn: hàm trong không cấp cho người dùng');
-- T1 ở vai máy chủ không có phiên thì không dùng được; kiểm phần cộng dồn qua hàm trong: hai cơ sở = tổng từng cơ sở.
select is((select sum(due) from app.bckd_e_renew_future_staff(array[pg_temp.id('X'), pg_temp.id('Y')], pg_temp.t()) where k = 12)::bigint,
          (select f.due from app.bckd_e_renew_future(array[pg_temp.id('X'), pg_temp.id('Y')], pg_temp.t()) f where f.k = 12 and f.branch_id is null),
          '1088: nhiều cơ sở (Tổng quan) cộng các dòng = tổng các cơ sở');

-- Chat 14:42: phiếu CHƯA GIAO AI và em CHƯA CÓ PHIẾU cùng tháng phải gộp MỘT dòng (owner_id null), không ra hai phần tử cùng tháng.
-- s0 dựng lúc chưa gắn người: tf1, tf2 chưa giao + s20 chưa có phiếu đều ở tháng tới.
select is((select count(*)::integer from s0 where k = 12 and owner_id is null), 1, '1088: chưa giao và chưa có phiếu cùng tháng là một dòng');
select is((select due from s0 where k = 12 and owner_id is null),
          (select f.due from app.bckd_e_renew_future(array[pg_temp.id('X')], pg_temp.t()) f where f.k = 12 and f.branch_id = pg_temp.id('X')),
          '1088: dòng chưa giao + chưa có phiếu cộng đủ em đến lượt khi chưa ai được giao');
-- Trên màn: bỏ người phụ trách của tf2 (còn mở) → tháng tới có cả phiếu chưa giao và em chưa có phiếu.
set local session_replication_role = replica;
update app.upsale_ticket set owner_id = null where id = pg_temp.id('tf2');
set local session_replication_role = origin;
set local role authenticated;
create temp table rv2 as select app.report_renew_preview('T2', pg_temp.id('X'), pg_temp.t()) as j;
reset role;
select is((select count(*)::integer from rv2, jsonb_array_elements(j -> 'staff') e, jsonb_array_elements(e -> 'months') mth
            where e ->> 'owner_id' is null and mth ->> 'month' = (select j -> 'series' -> 12 ->> 'month' from rv2)), 1,
          '1088: dòng chưa giao / chưa có phiếu có đúng một phần tử mỗi tháng');
select is((select sum((mth ->> 'due')::bigint) from rv2, jsonb_array_elements(j -> 'staff') e, jsonb_array_elements(e -> 'months') mth
            where mth ->> 'month' = (select j -> 'series' -> 12 ->> 'month' from rv2))::bigint,
          (select (j -> 'series' -> 12 ->> 'due')::bigint from rv2),
          '1088: trên màn, cộng các dòng nhân viên = dòng cả cơ sở (có phiếu chưa giao và em chưa có phiếu)');
select is((select count(*)::integer from rv2, jsonb_array_elements(j -> 'staff') e where e ->> 'owner_id' is null), 1,
          '1088: chỉ một dòng không người phụ trách');

select * from finish();
rollback;
