-- 13.2 (mig 918): Báo cáo Khối Kinh doanh phần E, chỉ số 9–16 (app.bckd_section_e) và các luật nền.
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

-- ================= Luật nền =================
select is(app.bckd_e_tenure_label(5), '4–6', 'Nhóm số tháng đã học theo mốc tham số');
select is(app.bckd_e_tenure_label(9), 'Trên 6', 'Nhóm số tháng đã học: trên mốc cuối');
select is((select (extra ->> 'system')::boolean from app.catalog_item where catalog_code = 'RENEWAL_LOST_REASON' and code = 'DUNG_HOC'), true,
          'Lý do «Học sinh dừng học» là mục hệ thống (ô chọn tay ẩn đi)');
select ok(not exists (select from app.catalog_item where catalog_code = 'UPSALE_SUBSTAGE' and extra ? 'fault_side'),
          'Không chia lý do mất «phía mình / phía khách» (anh bác 15:41)');
select is((select module from app.setting_def where key = 'bc_renew_good_pct'), 'BAO_CAO', 'Tham số ngưỡng phần E nằm nhóm Báo cáo như mig 917');
select is((select count(*)::int from app.setting_def where key in ('upsale_overdue_days', 'bc_hours_out_idle_days', 'bc_renew_good_pct', 'bc_min_sample')), 4,
          'Tham số Q-84, Q-87, E2 đã khai báo');

select is((select exit_date from app.bckd_e_exits(array[pg_temp.id('X')]) where enrollment_id = pg_temp.id('e11')), pg_temp.t() - 15,
          'E2: hết giờ ở buổi T-15, không học thêm 14 ngày thì rời ngày đó');
select is((select count(*)::int from app.bckd_e_active(array[pg_temp.id('X')], array[pg_temp.t()])), 4,
          'E1: đang học hôm nay ở X = s1 (L1), s2 (vào hôm nay), s3 (L2), s11 (lớp riêng); bỏ lớp mẫu, bảo lưu, đã dừng, đã hết giờ');

-- ================= Gọi phần E =================
create temp table r2 as
select app.bckd_section_e('T2', pg_temp.t() - 20, pg_temp.t(), pg_temp.t() - 41, pg_temp.t() - 21, array[pg_temp.id('X')], pg_temp.id('X')) as j;
create temp table r1 as
select app.bckd_section_e('T1', pg_temp.t() - 20, pg_temp.t(), pg_temp.t() - 41, pg_temp.t() - 21, array[pg_temp.id('X'), pg_temp.id('Y')], null) as j;

select is((select jsonb_object_keys_count from (select count(*)::int as jsonb_object_keys_count from jsonb_object_keys((select j from r2))) x), 9,
          'Phần E trả đủ 8 chỉ số 9–16 và khối Quy mô lớp trong một lần gọi');
select is((select jsonb_object_keys_count from (select count(*)::int as jsonb_object_keys_count
              from jsonb_object_keys(app.bckd_section_e('T2', pg_temp.t() - 20, pg_temp.t(), pg_temp.t() - 41, pg_temp.t() - 21,
                                                        array[pg_temp.id('X')], pg_temp.id('X'), array['TAI_TUC']))) x), 4,
          'Chỉ xin phần TAI_TUC thì chỉ trả 4 chỉ số tái tục');

-- Chỉ số 10, 11
select is((select (j -> 'M10_TAI_TUC' ->> 'value')::numeric from r2), 33.3,
          'Tỉ lệ tái tục = chốt ÷ (chốt + mất + quá hạn); L5 do dừng học bị loại (Q-84)');
select is((select (j -> 'M10_TAI_TUC' ->> 'n')::int from r2), 3, 'Tỉ lệ tái tục: cỡ mẫu 3 phiếu kết thúc trong kỳ');
select is((select j -> 'M10_TAI_TUC' ->> 'status' from r2), null, 'Tỉ lệ tái tục: dưới 20 phiếu thì không chấm (chưa đủ mẫu)');
select ok((select j -> 'M10_TAI_TUC' -> 'by_dim' -> 'reason' @> '[{"key": "QUA_HAN", "value": 1}, {"key": "L5A", "value": 1}]' from r2)
          and not (select j -> 'M10_TAI_TUC' -> 'by_dim' -> 'reason' -> 0 ? 'side' from r2),
          'Lý do mất: phiếu quá hạn đếm riêng, còn lại theo từng giai đoạn con, không chia phía');
select is((select jsonb_array_length(j -> 'M10_TAI_TUC' -> 'series') from r2), 12, 'Tỉ lệ tái tục: đường 12 tháng');
select ok((select j -> 'M10_TAI_TUC' ? 'system_avg' and not (j -> 'M10_TAI_TUC' ? 'by_branch') from r2), 'T2 có số trung bình hệ thống, không có từng cơ sở');
select is((select (j -> 'M11_DS_MOI_PHIEU' ->> 'value')::numeric from r2), 6000000::numeric,
          'DS mỗi phiếu chốt = tiền đơn đã duyệt của chính phiếu L8 (E3), bỏ đơn mẫu');

-- Chỉ số 9 (cơ sở Y, T1)
select ok((select j -> 'M09_PHIEU_DEN_LUOT' -> 'by_branch' @> jsonb_build_array(jsonb_build_object('branch_id', pg_temp.id('Y'),
             'this_month', jsonb_build_object('chot', 1), 'next_month', jsonb_build_object('open_cnt', 1))) from r1),
          'Phiếu đến lượt theo tháng hết giờ dự kiến: tháng này 1 đã chốt, tháng sau 1 còn mở');
select ok((select j -> 'M09_PHIEU_DEN_LUOT' ? 'by_branch' and not (j -> 'M09_PHIEU_DEN_LUOT' ? 'by_dim') from r1), 'T1 có từng cơ sở, không có chiều chi tiết');

-- Chỉ số 13, 14
select is((select (j -> 'M13_DANG_HOC' ->> 'value')::int from r2), 4, 'Đang học cuối kỳ ở X: 4 em');
select is((select (j -> 'M13_DANG_HOC' ->> 'start')::int from r2), 6, 'Đang học đầu kỳ ở X: s1, s3, s4, s5, s10, s11');
select is((select j -> 'M13_DANG_HOC' -> 'flow' from r2), '{"in": {"MOI": 1}, "out": {"DUNG": 1, "BAO_LUU": 1, "HET_GIO": 1}}'::jsonb,
          'Thác nước: vào mới 1; rời vì dừng, bảo lưu, hết giờ; chuyển lớp cùng cơ sở không tính');
select is((select (j -> 'M13_DANG_HOC' ->> 'value')::int from r1), 5, 'T1: đếm theo em trên các cơ sở được xem (X 4 + Y 1)');
select is((select (j -> 'M14_TI_LE_ROI' ->> 'value')::numeric from r2), 50.0, 'Tỉ lệ rời = 3 rời ÷ 6 đầu kỳ');
select is((select (j -> 'M14_TI_LE_ROI' ->> 'dropout')::numeric from r2), 16.7, 'Dừng giữa chừng chỉ tính lý do Dừng học (1 ÷ 6)');

-- Chỉ số 15, 16
select is((select (j -> 'M15_CHUYEN_CAN' ->> 'value')::numeric from r2), 66.7,
          'Chuyên cần = (có mặt + đi muộn) ÷ ô đã điểm danh, bỏ học thử và ô không hiệu lực (R-DD-02)');
select is((select (j -> 'M15_CHUYEN_CAN' ->> 'n')::int from r2), 6, 'Chuyên cần: 6 ô');
select is((select jsonb_array_length(j -> 'M15_CHUYEN_CAN' -> 'series') from r2), 12, 'Chuyên cần: đường 12 tuần');
select is((select (j -> 'M16_LAP_DAY' ->> 'value')::numeric from r2), 20.0, 'Lấp đầy lớp nhóm: L1 có 2 em ÷ 10');
select is((select j -> 'M16_LAP_DAY' -> 'buckets' from r2), '{"VANG": 1, "CHUA_DAT": 1}'::jsonb,
          'Lấp đầy: L1 dưới 50% là vắng; L2 chưa đặt sĩ số tối đa đếm riêng; lớp mẫu và lớp riêng bỏ');

-- Quy mô lớp theo chiều (thư Chat 15:52)
-- Mig 936 (Q-118): «Lớp đang chạy» chỉ đếm lớp nhóm; cột Số lớp của từng chiều cũng vậy (kèm riêng ở private_classes).
select is((select j -> 'QUY_MO_LOP' -> 'value' from r2), '2'::jsonb, 'Quy mô: lớp đang chạy ở X = L1, L2 (lớp nhóm; bỏ kèm riêng LR1 và lớp mẫu)');
select is((select jsonb_build_object('g', j -> 'QUY_MO_LOP' -> 'group_classes', 'p', j -> 'QUY_MO_LOP' -> 'private_classes',
                                     's', j -> 'QUY_MO_LOP' -> 'students') from r2), '{"g": 2, "p": 1, "s": 4}'::jsonb,
          'Quy mô: 2 lớp nhóm, 1 kèm riêng, 4 lượt học sinh');
select is((select (j -> 'QUY_MO_LOP' ->> 'avg_size')::numeric from r2), 1.5, 'Sĩ số TB chỉ tính lớp nhóm: 3 lượt ÷ 2 lớp (kèm riêng không vào)');
select is((select (j -> 'QUY_MO_LOP' ->> 'fill_pct')::numeric from r2), 20.0,
          '% lấp đầy chỉ lớp nhóm đã đặt sĩ số tối đa: L1 2 ÷ 10 (L2 chưa đặt, kèm riêng không vào)');
select ok((select j -> 'QUY_MO_LOP' -> 'by_dim' -> 'ctype' @> '[{"key": "LR", "classes": 0, "private_classes": 1, "students": 1, "avg_size": null, "fill_pct": null}]' from r2),
          'Theo loại lớp: hàng kèm riêng có 0 lớp nhóm, 1 lớp kèm riêng, số lượt, không có sĩ số TB và % lấp đầy');
select ok((select j -> 'QUY_MO_LOP' -> 'by_dim' -> 'grade' @> '[{"key": "K02", "classes": 1, "private_classes": 1, "students": 3}, {"key": "K03", "classes": 1, "students": 1}]' from r2),
          'Theo khối: K02 gồm L1 (lớp nhóm) và LR1 (kèm riêng), K03 là L2');
select ok((select j -> 'QUY_MO_LOP' -> 'by_dim' -> 'mode' @> '[{"key": "OFF", "students": 4, "avg_size": null, "fill_pct": null}]' from r2),
          'Theo hình thức (lấy từ ghi danh): không có sĩ số TB và % lấp đầy');
select ok((select (j -> 'QUY_MO_LOP' -> 'by_dim') ?& array['grade', 'subject', 'ctype', 'level', 'mode'] and not (j -> 'QUY_MO_LOP' -> 'by_dim' ? 'branch') from r2),
          'T2: đủ năm chiều cố định, không có chiều cơ sở');
select ok((select j -> 'QUY_MO_LOP' -> 'by_dim' -> 'branch' @> jsonb_build_array(jsonb_build_object('key', pg_temp.id('Y')::text, 'label', 'Cơ sở Y918', 'classes', 1)) from r1),
          'T1: thêm chiều cơ sở, nhãn là tên cơ sở');
select is((select j -> 'QUY_MO_LOP' -> 'value' from r1), '3'::jsonb, 'T1: lớp đang chạy (lớp nhóm) cộng các cơ sở được xem (X 2 + Y 1)');

-- ================= Lịch đối soát đóng phiếu do dừng học (mục 1b) =================
-- tk6: phiếu mở của s4 ở L1; s4 đã Dừng ở L1 và không còn học lớp nào → hệ thống đóng L5 với lý do DUNG_HOC.
-- tk5: phiếu mở của s2 vẫn đang học L1 → không bị đóng.
set local session_replication_role = replica;
insert into app.upsale_ticket (id, code, branch_id, student_id, parent_id, class_id, stage_code, substage_code, origin_code, expected_end_date)
values (pg_temp.id('tk6'), 'TT918-6', pg_temp.id('X'), pg_temp.id('s4'), pg_temp.id('p6'), pg_temp.id('L1'), 'L2', 'L2A', 'HE_THONG', pg_temp.t() + 5);
set local session_replication_role = origin;
update app.setting_def set value = 'true' where key = 'upsale_auto_generate_enabled';
insert into app.feature_flag (module_code, branch_id, enabled) values ('BAN_HANG', pg_temp.id('X'), true)
  on conflict (module_code, branch_id) do update set enabled = true;
select ok((app.generate_upsale_tickets() ->> 'closed')::int >= 1, 'Lịch đối soát chạy được và đóng phiếu của em đã dừng học');
select is((select stage_code || ':' || lost_reason_code from app.upsale_ticket where id = pg_temp.id('tk6')), 'L5:DUNG_HOC',
          'Đóng phiếu do dừng học ghi lý do hệ thống DUNG_HOC (báo cáo loại khỏi tỉ lệ tái tục, Q-84)');
select is((select stage_code from app.upsale_ticket where id = pg_temp.id('tk5')), 'L1', 'Chặn: em còn đang học thì phiếu không bị đóng');

-- ================= Lỗi và quyền =================
select is(pg_temp.err($$select app.bckd_section_e('T2', current_date - 20, current_date, current_date - 41, current_date - 21,
            array[gen_random_uuid(), gen_random_uuid()], null)$$), 'HMT_BC_CAN_MOT_CO_SO', 'Chi tiết cơ sở cần đúng một cơ sở');
select is(pg_temp.err($$select app.bckd_section_e('T3', current_date - 20, current_date, current_date - 41, current_date - 21, null, null)$$),
          'HMT_BC_TANG_SAI', 'Tầng báo cáo chỉ T1 hoặc T2');
select ok(not has_function_privilege('authenticated', 'app.bckd_section_e(text, date, date, date, date, uuid[], uuid, text[])', 'execute'),
          'Phần E là hàm nội bộ: người đăng nhập không gọi thẳng được (chỉ qua hàm chung kiểm quyền)');
select ok(not has_function_privilege('authenticated', 'app.bckd_e_tickets(uuid[])', 'execute'), 'Hàm con phiếu tái tục không cấp cho ai');
select ok(has_function_privilege('authenticated', 'app.report_class_table(uuid, integer, integer, text)', 'execute'),
          'Bảng lớp Tầng 2 cấp cho người đăng nhập (hàm tự kiểm quyền)');
select ok(not has_function_privilege('anon', 'app.report_class_table(uuid, integer, integer, text)', 'execute'), 'Khách chưa đăng nhập không gọi được bảng lớp');

-- ---------- Quyền qua hàm chung (mig 917): tài khoản giả ở cơ sở X ----------
create function pg_temp.claims(p_user uuid) returns void language plpgsql security definer as $$
declare v_result jsonb;
begin
  v_result := app.custom_access_token_hook(jsonb_build_object('user_id', p_user,
                'claims', jsonb_build_object('sub', p_user, 'role', 'authenticated', 'aal', 'aal1')));
  perform set_config('request.jwt.claims', (v_result -> 'claims')::text, true);
end $$;
create function pg_temp.rb(p_tier text, p_section text, p_branch uuid) returns jsonb language sql as $$
  select app.report_business(p_tier, p_section, pg_temp.t() - 20, pg_temp.t(), p_branch)
$$;
insert into auth.users (id, aud, role, email)
select pg_temp.id(v), 'authenticated', 'authenticated', v || '@d918.hoamatoan.invalid' from unnest(array['sales', 'bm', 'ke']) v;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select pg_temp.id(v), 'Giả ' || v, v || '@d918.hoamatoan.invalid', pg_temp.id('X'), false from unnest(array['sales', 'bm', 'ke']) v;
insert into app.user_role (user_id, role_code)
values (pg_temp.id('sales'), 'SALES'), (pg_temp.id('bm'), 'BRANCH_MANAGER'), (pg_temp.id('ke'), 'ACCOUNTANT');
grant select on k to authenticated;
grant execute on all functions in schema pg_temp to public;

set local role authenticated;
select pg_temp.claims(pg_temp.id('sales'));
select ok(pg_temp.rb('T2', 'LOP', pg_temp.id('X')) -> 'metrics' ? 'QUY_MO_LOP', 'Quyền Tuyển sinh: xem phần Lớp của cơ sở mình qua hàm chung');
select ok(pg_temp.rb('T2', 'TAI_TUC', pg_temp.id('X')) -> 'metrics' ? 'M10_TAI_TUC', 'Quyền Tuyển sinh: xem phần Tái tục của cơ sở mình (Q-88)');
select is(pg_temp.err(format('select pg_temp.rb(''T2'', ''LOP'', %L)', pg_temp.id('Y'))), 'HMT_KHONG_CO_QUYEN', 'Chặn: nhân viên xem phần Lớp của cơ sở khác');
select is(pg_temp.err('select pg_temp.rb(''T1'', ''TAI_TUC'', null)'), 'HMT_KHONG_CO_QUYEN', 'Chặn: nhân viên xem Tổng quan công ty phần Tái tục');
select is((app.report_class_table(pg_temp.id('X')) ->> 'total')::int, 3, 'Bảng lớp cơ sở mình: L1, L2, LR1 (bỏ lớp mẫu)');
select is(pg_temp.err(format('select app.report_class_table(%L)', pg_temp.id('Y'))), 'HMT_KHONG_CO_QUYEN', 'Chặn: bảng lớp của cơ sở khác');
select is(pg_temp.err(format('select app.bckd_section_e(''T2'', current_date - 20, current_date, current_date - 41, current_date - 21, array[%L]::uuid[], null)', pg_temp.id('Y'))),
          '42501', 'Chặn: người đăng nhập gọi thẳng hàm phần E để né kiểm quyền');
select pg_temp.claims(pg_temp.id('bm'));
select ok(pg_temp.rb('T1', 'LOP', null) -> 'metrics' -> 'QUY_MO_LOP' -> 'by_dim' ? 'branch', 'Quyền Trưởng cơ sở: Tổng quan công ty phần Lớp có chiều cơ sở');
-- Lý do hệ thống không chọn tay (Tester 17:03): đưa phiếu về L5 với DUNG_HOC bị chặn kể cả khi gọi thẳng rpc; lý do thường vẫn được.
select is(pg_temp.err(format('select app.change_upsale_stage(%L, ''L5'', ''DUNG_HOC'', null, ''L5G'')', pg_temp.id('tk5'))), 'HMT_LY_DO_HE_THONG',
          'Chặn: chọn tay lý do hệ thống «Học sinh dừng học» khi đóng phiếu tái tục');
select is(app.change_upsale_stage(pg_temp.id('tk5'), 'L5', 'HOC_PHI', null, 'L5A') ->> 'stage_code', 'L5',
          'Đóng phiếu tay với lý do thường (Học phí) vẫn được');
select pg_temp.claims(pg_temp.id('ke'));
select is(pg_temp.err(format('select pg_temp.rb(''T2'', ''LOP'', %L)', pg_temp.id('X'))), 'HMT_KHONG_CO_QUYEN', 'Chặn: Kế toán không có quyền Báo cáo Kinh doanh');
reset role;

select * from finish();
rollback;
