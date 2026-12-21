-- Mig 924 (Code E, việc 14.7 mục B): Báo cáo Khối Kinh doanh, bổ sung số cho Chi tiết cơ sở theo bản mẫu, và số ngày của tháng đang chạy.
-- Dữ liệu giả ở cơ sở giả riêng (CS9241 = X, CS9242 = Y) để số không lẫn với seed. Dựng thẳng bằng quyền chủ, tắt trigger lúc dựng.
-- Quyền: gọi qua app.report_business và app.report_class_table bằng tài khoản giả (Trưởng cơ sở X) ở cuối bài.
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
insert into k (key) values ('X'), ('Y'), ('G'), ('L1'), ('L2'), ('LD'), ('LY'), ('gv1'), ('gv2'), ('sa1'), ('sa2'), ('sa3'), ('sy'), ('bm'), ('p1'), ('s1'), ('e1');
create function pg_temp.id(p_key text) returns uuid language sql stable as $$ select id from pg_temp.k where key = p_key $$;
create function pg_temp.t() returns date language sql stable as $$ select (now() at time zone 'Asia/Ho_Chi_Minh')::date $$;
create function pg_temp.m0() returns date language sql stable as $$ select date_trunc('month', pg_temp.t())::date $$;
create function pg_temp.mdays(p date) returns int language sql immutable as $$
  select ((date_trunc('month', p) + interval '1 month')::date - date_trunc('month', p)::date) $$;

-- ================= B1. Số ngày của kỳ =================
select is((select days_total from app.bckd_days(pg_temp.m0(), pg_temp.t())), pg_temp.mdays(pg_temp.t()),
          'B1: kỳ là tháng đang chạy (ngày 1 tới hôm nay) thì số ngày của kỳ = số ngày cả tháng');
select is((select days_elapsed from app.bckd_days(pg_temp.m0(), pg_temp.t())), pg_temp.t() - pg_temp.m0() + 1,
          'B1: ngày đã qua của tháng đang chạy tính tới hôm nay');
select ok((select running from app.bckd_days(pg_temp.m0(), pg_temp.t())), 'B1: tháng đang chạy thì kỳ đang chạy (có dự báo)');
select is((select days_total from app.bckd_days(pg_temp.m0(), (pg_temp.m0() + interval '1 month - 1 day')::date)), pg_temp.mdays(pg_temp.t()),
          'B1: gửi cả tháng đang chạy cũng ra số ngày cả tháng');
-- Bị chặn: kỳ khác tháng đang chạy giữ luật cũ (Q-86).
select is((select days_total from app.bckd_days((pg_temp.m0() - interval '1 month')::date, pg_temp.t() - (pg_temp.t() - pg_temp.m0() + 1))),
          pg_temp.mdays((pg_temp.m0() - interval '1 month')::date),
          'B1 chặn: tháng trước đủ tháng giữ số ngày của kỳ');
select is((select days_elapsed from app.bckd_days((pg_temp.m0() - interval '1 month')::date, pg_temp.m0() - 1)),
          pg_temp.mdays((pg_temp.m0() - interval '1 month')::date), 'B1 chặn: tháng đã qua thì ngày đã qua = cả kỳ');
select is((select days_total from app.bckd_days((pg_temp.m0() - interval '1 month')::date, (pg_temp.m0() - interval '1 month')::date + 9)), 10,
          'B1 chặn: kỳ cùng kỳ tháng trước (10 ngày đầu) giữ 10 ngày, không kéo ra cả tháng');
select is((select days_total from app.bckd_days(pg_temp.t() - 20, pg_temp.t())), 21,
          'B1 chặn: kỳ tuỳ chọn không bắt đầu ngày 1 giữ số ngày của kỳ');
select ok(not (select running from app.bckd_days((pg_temp.m0() - interval '1 month')::date, pg_temp.m0() - 1)),
          'B1 chặn: tháng đã qua không còn đang chạy (không dự báo)');
select ok(not has_function_privilege('authenticated', 'app.bckd_days(date, date)', 'execute'), 'B1 chặn: hàm số ngày không cấp cho người dùng');

-- ================= Dựng dữ liệu (trigger tắt) =================
set local session_replication_role = replica;
insert into app.branch (id, code, name, sort_order, is_office)
values (pg_temp.id('X'), 'CS9241', 'Cơ sở X924', 92, false), (pg_temp.id('Y'), 'CS9242', 'Cơ sở Y924', 93, false);
insert into app.class_group (id, branch_id, grade_code, display_name) values (pg_temp.id('G'), pg_temp.id('X'), 'K02', 'Toán 2 giả');
-- L1 có nhóm, hai giáo viên ở hai khung giờ (một khung ngừng); L2 không nhóm, không khung giờ; LD lớp mẫu; LY ở Y.
insert into app.class (id, code, branch_id, year_code, subject_code, grade_code, class_type_code, level_code, status_code,
                       max_students, start_date, total_sessions, is_demo, group_id)
values
  (pg_temp.id('L1'), 'L924-1', pg_temp.id('X'), '2627', 'TOAN', 'K02', 'CB', 'S', 'DA_DUYET', 12, pg_temp.t() - 100, 40, false, pg_temp.id('G')),
  (pg_temp.id('L2'), 'L924-2', pg_temp.id('X'), '2627', 'TOAN', 'K03', 'CB', 'S', 'DA_DUYET', 15, pg_temp.t() - 100, 40, false, null),
  (pg_temp.id('LD'), 'L924-D', pg_temp.id('X'), '2627', 'TOAN', 'K02', 'CB', 'S', 'DA_DUYET', 10, pg_temp.t() - 100, 40, true, null),
  (pg_temp.id('LY'), 'L924-Y', pg_temp.id('Y'), '2627', 'TOAN', 'K02', 'CB', 'S', 'DA_DUYET', 10, pg_temp.t() - 100, 40, false, null);
insert into auth.users (id, aud, role, email)
select pg_temp.id(v), 'authenticated', 'authenticated', v || '@d924.hoamatoan.invalid' from unnest(array['gv1', 'gv2', 'sa1', 'sa2', 'sa3', 'sy', 'bm']) v;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password, is_locked)
select pg_temp.id(v.k), 'Giả ' || v.k, v.k || '@d924.hoamatoan.invalid', pg_temp.id(v.b), false, v.lk
  from (values ('gv1', 'X', false), ('gv2', 'X', false), ('sa1', 'X', false), ('sa2', 'Y', false), ('sa3', 'X', true),
               ('sy', 'Y', false), ('bm', 'X', false)) as v (k, b, lk);
-- Nhân viên tư vấn của X: sa1 (cơ sở chính X), sa2 (cơ sở chính Y, thành viên X). Bị chặn: sa3 khoá, sy chỉ ở Y, gv1 không phải tư vấn.
insert into app.user_role (user_id, role_code)
values (pg_temp.id('gv1'), 'TEACHER'), (pg_temp.id('gv2'), 'TEACHER'), (pg_temp.id('sa1'), 'SALES'), (pg_temp.id('sa2'), 'SALES'),
       (pg_temp.id('sa3'), 'SALES'), (pg_temp.id('sy'), 'SALES'), (pg_temp.id('bm'), 'BRANCH_MANAGER');
insert into app.branch_member (user_id, branch_id) values (pg_temp.id('sa2'), pg_temp.id('X'));
-- Ngày đầu khớp thứ của khung giờ (ràng buộc bảng): first_date = thứ Hai tuần trước + (thứ − 1).
insert into app.class_slot (class_id, branch_id, weekday, start_time, end_time, teacher_id, first_date, is_active)
select pg_temp.id('L1'), pg_temp.id('X'), v.wd, v.st, v.en, pg_temp.id(v.gv),
       (date_trunc('week', pg_temp.t())::date - 7 + v.wd - 1), v.act
  from (values (2::smallint, '18:00'::time, '19:30'::time, 'gv2', true), (5::smallint, '18:00'::time, '19:30'::time, 'gv1', true),
               (7::smallint, '08:00'::time, '09:30'::time, 'sy', false)) as v (wd, st, en, gv, act);
-- Một em đang học ở L1 (X): L1 là lớp đang chạy; L2 chưa có em nào (Ra soát #1575: không đếm lớp chưa có học sinh).
insert into app.parent (id, code, full_name, phone, branch_id) values (pg_temp.id('p1'), 'PH924-1', 'Phụ huynh giả', '0900000924', pg_temp.id('X'));
insert into app.student (id, code, parent_id, full_name, birth_year, branch_id)
values (pg_temp.id('s1'), 'HS9241', pg_temp.id('p1'), 'Em giả', 2015, pg_temp.id('X'));
insert into app.enrollment (id, code, student_id, parent_id, branch_id, status_code, delivery_mode_code, is_demo)
values (pg_temp.id('e1'), 'GD9241', pg_temp.id('s1'), pg_temp.id('p1'), pg_temp.id('X'), 'DANG_HOC', 'OFF', false);
insert into app.enrollment_class (enrollment_id, class_id, branch_id, start_date, end_date, end_reason)
values (pg_temp.id('e1'), pg_temp.id('L1'), pg_temp.id('X'), pg_temp.t() - 60, null, null);
set local session_replication_role = origin;

-- ================= B4. Số đầu trang =================
select is((app.bckd_t2_head(array[pg_temp.id('X')]) ->> 'classes')::int, 1, 'B4: lớp đang chạy của X: L1 (có em đang học), cùng luật mig 923');
select is((app.bckd_t2_head(array[pg_temp.id('X')]) ->> 'staff')::int, 2, 'B4: nhân viên tư vấn của X: cơ sở chính hoặc thành viên cơ sở');
select is((app.bckd_t2_head(array[pg_temp.id('X')]) ->> 'students')::int, 1, 'B4: học sinh đang học hôm nay ở X');
-- Bị chặn
select is((app.bckd_t2_head(array[pg_temp.id('Y')]) ->> 'staff')::int, 2, 'B4 chặn: nhân viên của Y không lẫn người khoá hay giáo viên (sa2, sy)');
select is((app.bckd_t2_head(array[pg_temp.id('Y')]) ->> 'classes')::int, 0, 'B4 chặn: lớp chưa có học sinh (LY) không đếm là lớp đang chạy');
select ok(not has_function_privilege('authenticated', 'app.bckd_t2_head(uuid[])', 'execute'), 'B4 chặn: hàm số đầu trang không cấp cho người dùng');

-- ================= B7. Học lực =================
select is(jsonb_typeof(app.bckd_t2_levels(pg_temp.m0(), pg_temp.t(), array[pg_temp.id('X')])), 'array', 'B7: học lực trả mảng (rỗng khi chưa có HS test)');
select ok(not has_function_privilege('authenticated', 'app.bckd_t2_levels(date, date, uuid[])', 'execute'), 'B7 chặn: hàm học lực không cấp cho người dùng');
select ok(not has_function_privilege('authenticated', 'app.bckd_t2_enrich(text, jsonb, date, date, date, date, uuid[], uuid[])', 'execute'),
          'Chặn: bước bổ sung Tầng 2 không cấp cho người dùng');

-- ================= Qua hàm chung, bằng Trưởng cơ sở X =================
create function pg_temp.claims(p_user uuid) returns void language plpgsql security definer as $$
declare v_result jsonb;
begin
  v_result := app.custom_access_token_hook(jsonb_build_object('user_id', p_user,
                'claims', jsonb_build_object('sub', p_user, 'role', 'authenticated', 'aal', 'aal1')));
  perform set_config('request.jwt.claims', (v_result -> 'claims')::text, true);
end $$;
create function pg_temp.rb(p_tier text, p_section text, p_branch uuid) returns jsonb language sql as $$
  select app.report_business(p_tier, p_section, pg_temp.m0(), pg_temp.t(), p_branch)
$$;
grant select on k to authenticated;
grant execute on all functions in schema pg_temp to public;
set local role authenticated;
select pg_temp.claims(pg_temp.id('bm'));

create temp table kq as select pg_temp.rb('T2', 'KET_QUA', pg_temp.id('X')) as j;
select is((select (j -> 'meta' ->> 'days_total')::int from kq), pg_temp.mdays(pg_temp.t()), 'B1: meta tháng đang chạy có số ngày cả tháng');
select ok((select j #> '{metrics,M01_DOANH_SO}' ? 'parts_target' and j #> '{metrics,M01_DOANH_SO}' ? 'parts_cmp' from kq),
          'B2: Tầng 2 có mục tiêu và số kỳ so sánh của DS mới, DS tái tục');
select ok((select (j #> '{metrics,M01_DOANH_SO,parts_target}') ?& array['new', 'renew'] from kq), 'B2: mục tiêu tách DS mới và DS tái tục');
select is((select (j #>> '{metrics,HEAD,classes}')::int from kq), 1, 'B4: dòng tiêu đề có số lớp đang chạy của cơ sở (bỏ L2 chưa có em, lớp mẫu)');
select is((select (j #>> '{metrics,HEAD,staff}')::int from kq), 2, 'B4: dòng tiêu đề có số nhân viên tư vấn');
select ok((select (pg_temp.rb('T2', 'TUYEN_SINH', pg_temp.id('X')) #> '{metrics,M07_HS_DA_TEST,by_dim}') ?& array['level', 'level_cmp', 'level_sys']),
          'B7: học lực có kỳ này, kỳ so sánh và hệ thống');
select is((pg_temp.rb('T2', 'TAI_TUC', pg_temp.id('X')) #>> '{metrics,M10_TAI_TUC,threshold}')::int,
          app.get_setting_int('bc_renew_good_pct', pg_temp.id('X'))::int, 'B5: ngưỡng tái tục = tham số ngưỡng tốt của cơ sở');

create temp table ct as select app.report_class_table(pg_temp.id('X')) as j;
create function pg_temp.row(p_code text) returns jsonb language sql as $$
  select r from pg_temp.ct, jsonb_array_elements(ct.j -> 'rows') r where r ->> 'code' = p_code $$;
grant execute on function pg_temp.row(text) to public;
select is(pg_temp.row('L924-1') ->> 'group_name', 'Toán 2 giả', 'B6: bảng lớp có tên nhóm lớp');
select is(pg_temp.row('L924-1') ->> 'teacher_name', 'Giả gv1, Giả gv2', 'B6: giáo viên = các giáo viên của khung giờ đang dùng, theo tên');
select is((pg_temp.row('L924-1') ->> 'max_students')::int, 12, 'B6: sĩ số tối đa lấy từ lớp');
select ok(pg_temp.row('L924-2') ->> 'teacher_name' is null, 'B6: lớp chưa có khung giờ thì không có giáo viên');
-- Bị chặn
select ok(pg_temp.row('L924-1') ->> 'teacher_name' not like '%sy%', 'B6 chặn: khung giờ ngừng không lấy giáo viên');
select is(pg_temp.err(format('select app.report_class_table(%L)', pg_temp.id('Y'))), 'HMT_KHONG_CO_QUYEN', 'Chặn: bảng lớp cơ sở khác');
select is(pg_temp.err(format('select pg_temp.rb(''T2'', ''KET_QUA'', %L)', pg_temp.id('Y'))), 'HMT_KHONG_CO_QUYEN',
          'Chặn: Trưởng cơ sở X không xem Kết quả của Y (phạm vi bckd_scope giữ nguyên)');

select * from finish();
rollback;
