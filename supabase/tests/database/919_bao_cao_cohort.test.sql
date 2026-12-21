-- Migration 919 (13.3, Code E): cohort chuyển đổi cơ hội theo ngày / tuần / tháng (thiết kế mục B, Chat 15:05). Dữ liệu giả, ngày tính lùi từ hôm nay.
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
create function pg_temp.claims(p_user uuid, p_aal text) returns void language plpgsql security definer as $$
declare v_result jsonb;
begin
  v_result := app.custom_access_token_hook(jsonb_build_object('user_id', p_user,
                'claims', jsonb_build_object('sub', p_user, 'role', 'authenticated', 'aal', p_aal)));
  perform set_config('request.jwt.claims', (v_result -> 'claims')::text, true);
end $$;
create function pg_temp.sudo(p_sql text) returns void language plpgsql security definer as $$
begin execute p_sql; end $$;
create function pg_temp.cs(p_code text) returns uuid language sql stable as $$ select id from app.branch where code = p_code $$;
-- Hôm nay (giờ Việt Nam) lùi n ngày, và mốc giữa trưa của ngày đó.
create function pg_temp.d(p_n integer) returns date language sql stable as $$ select (now() at time zone 'Asia/Ho_Chi_Minh')::date - p_n $$;
create function pg_temp.ts(p_n integer) returns timestamptz language sql stable as
  $$ select (pg_temp.d(p_n) + time '12:00') at time zone 'Asia/Ho_Chi_Minh' $$;

create temp table u (key text primary key, id uuid not null default gen_random_uuid());
insert into u (key) values ('admin'), ('ql5'), ('sale5');
grant select on u to authenticated;
create function pg_temp.uid(p_key text) returns uuid language sql stable as $$ select id from u where key = p_key $$;
grant execute on all functions in schema pg_temp to public;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@c919.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@c919.hoamatoan.invalid', pg_temp.cs('CS5'), false from u;
insert into app.user_role (user_id, role_code)
select id, case key when 'admin' then 'ADMIN' when 'ql5' then 'BRANCH_MANAGER' else 'SALES' end from u;
update app.user_role set is_active = false where role_code = 'ADMIN' and is_active and user_id not in (select id from u);

-- Dữ liệu: dọn cơ hội, lịch sử có sẵn của CS5 khỏi phép đếm bằng cách đặt cơ hội cũ thành mẫu (rollback cuối bài).
select pg_temp.sudo($$alter table app.opportunity disable trigger user$$);
select pg_temp.sudo($$alter table app.opportunity_stage_history disable trigger user$$);
select pg_temp.sudo($$alter table app.sales_order disable trigger user$$);
select pg_temp.sudo($$alter table app.student_test disable trigger user$$);
select pg_temp.sudo($$update app.opportunity set is_demo = true where branch_id = pg_temp.cs('CS5')$$);
select pg_temp.sudo($$delete from app.opportunity_stage_history where branch_id = pg_temp.cs('CS5')$$);
select pg_temp.sudo($$insert into app.parent (code, full_name, phone, branch_id) values ('PH919', 'Phụ huynh giả 919', '0900919000', pg_temp.cs('CS5'))$$);
-- Cơ hội (ngày tạo lùi n ngày): A, B cùng nhóm hôm nay−5; C nạp từ Sheet cùng nhóm (bỏ); D vào trước ngày bắt đầu lịch sử (nhóm «pre»);
-- E L8D chưa có đơn, nhóm hôm nay−6.
select pg_temp.sudo($$insert into app.opportunity (code, parent_id, branch_id, owner_id, source_type_code, source_code, created_at, imported_at, stage_code, substage_code, external_order_closed_on)
  select v.c, (select id from app.parent where code = 'PH919'), pg_temp.cs('CS5'), (select id from pg_temp.u where key = 'sale5'),
         (select code from app.catalog_item where catalog_code = 'SOURCE_TYPE' order by sort_order limit 1),
         (select code from app.catalog_item where catalog_code = 'SOURCE' order by sort_order limit 1),
         pg_temp.ts(v.n), case when v.imp then pg_temp.ts(v.n) end, v.st, v.sub,
         case when v.sub = 'L8D' then pg_temp.d(v.n) end
    from (values ('CH919A', 5, false, 'L8', 'L8A'), ('CH919B', 5, false, 'L6', null), ('CH919C', 5, true, 'L5', null),
                 ('CH919D', 12, false, 'L5', null), ('CH919E', 6, false, 'L8', 'L8D')) v (c, n, imp, st, sub)$$);
create function pg_temp.opp(p_code text) returns uuid language sql stable security definer as $$ select id from app.opportunity where code = p_code $$;
grant execute on function pg_temp.opp(text) to public;
-- Lịch sử: dòng DOI đầu tiên của CS5 ở hôm nay−10 (ngày bắt đầu lịch sử); dòng đổ lại DO_LAI cũ hơn không tính.
-- A: L5 ở −3, L6 ở −1; C (nạp): L5 ngay ngày tạo; D: L5 ở −11.
select pg_temp.sudo($$insert into app.opportunity_stage_history (opportunity_id, branch_id, to_stage, changed_at, source)
  values (pg_temp.opp('CH919D'), pg_temp.cs('CS5'), 'L1', pg_temp.ts(40), 'DO_LAI'),
         (pg_temp.opp('CH919D'), pg_temp.cs('CS5'), 'L4', pg_temp.ts(10), 'DOI'),
         (pg_temp.opp('CH919D'), pg_temp.cs('CS5'), 'L5', pg_temp.ts(9), 'DOI'),
         (pg_temp.opp('CH919A'), pg_temp.cs('CS5'), 'L5', pg_temp.ts(3), 'DOI'),
         (pg_temp.opp('CH919A'), pg_temp.cs('CS5'), 'L6', pg_temp.ts(1), 'DOI'),
         (pg_temp.opp('CH919C'), pg_temp.cs('CS5'), 'L5', pg_temp.ts(5), 'DOI')$$);
-- B: phiếu test Hoàn thành ở −4 (chưa từng vào L6 theo lịch sử) → Đã test ở −4.
select pg_temp.sudo($$insert into app.prospect_student (branch_id, opportunity_id) values (pg_temp.cs('CS5'), pg_temp.opp('CH919B'))$$);
select pg_temp.sudo($$insert into app.student (code, parent_id, full_name, birth_year, branch_id)
  values ('HS919', (select id from app.parent where code = 'PH919'), 'Em giả 919', 2012, pg_temp.cs('CS5'))$$);
select pg_temp.sudo($$insert into app.student_test (code, opportunity_id, student_id, prospect_student_id, branch_id, test_branch_id, created_branch_id,
                                                    subject_code, grade_code, mode_code, level_code, scheduled_at, owner_id, status_code, completed_at)
  select 'PT919', pg_temp.opp('CH919B'), (select id from app.student where code = 'HS919'),
         (select id from app.prospect_student where branch_id = pg_temp.cs('CS5') order by created_at desc limit 1),
         pg_temp.cs('CS5'), pg_temp.cs('CS5'), pg_temp.cs('CS5'),
         (select code from app.catalog_item where catalog_code = 'SUBJECT' order by sort_order limit 1),
         (select code from app.catalog_item where catalog_code = 'GRADE' order by sort_order limit 1),
         (select code from app.catalog_item where catalog_code = 'TEST_MODE' order by sort_order limit 1),
         (select code from app.catalog_item where catalog_code = 'TEST_LEVEL' order by sort_order limit 1),
         pg_temp.ts(4), (select id from pg_temp.u where key = 'sale5'), 'COMPLETED', pg_temp.ts(4)$$);
-- A: đơn đã duyệt ở −2; B: đơn đã huỷ (không tính chốt).
select pg_temp.sudo($$insert into app.sales_order (code, branch_id, parent_id, priced_on, status_code, approved_at, total_amount, opportunity_id)
  values ('DH919A', pg_temp.cs('CS5'), (select id from app.parent where code = 'PH919'), pg_temp.d(2), 'DA_DUYET', pg_temp.ts(2), 1000, pg_temp.opp('CH919A')),
         ('DH919B', pg_temp.cs('CS5'), (select id from app.parent where code = 'PH919'), pg_temp.d(2), 'HUY', pg_temp.ts(2), 1000, pg_temp.opp('CH919B'))$$);

-- ================= Độ trễ theo kiểu kỳ (luật lõi) =================
select is(app.bckd_cohort_lag('NGAY', '2026-12-20', '2026-12-23'), 3, 'Độ trễ ngày: ngày lịch');
select is(app.bckd_cohort_lag('TUAN', '2026-12-20', '2026-12-21'), 1, 'Độ trễ tuần: Chủ nhật sang thứ Hai là tuần sau (tuần bắt đầu thứ Hai)');
select is(app.bckd_cohort_lag('TUAN', '2026-12-21', '2026-12-27'), 0, 'Độ trễ tuần: cùng tuần là 0');
select is(app.bckd_cohort_lag('THANG', '2026-11-30', '2026-12-01'), 1, 'Độ trễ tháng: hiệu số tháng lịch');
select is(app.bckd_cohort_lag('THANG', '2026-12-01', '2027-01-31'), 1, 'Độ trễ tháng: qua năm');
select is(app.bckd_cohort_lag('NGAY', '2026-12-20', '2026-12-18'), 0, 'Độ trễ không âm');

-- ================= Hẹn test, theo ngày (T2) =================
set local role authenticated;
select pg_temp.claims(pg_temp.uid('sale5'), 'aal2');
create temp table hen as select app.report_cohort('T2', 'HEN_TEST', 'NGAY', pg_temp.cs('CS5')) as j;
create function pg_temp.coh(p_j jsonb, p_days integer) returns jsonb language sql stable as
  $$ select c from jsonb_array_elements(p_j -> 'branches' -> 0 -> 'cohorts') c where (c ->> 'start')::date = pg_temp.d(p_days) $$;
grant execute on function pg_temp.coh(jsonb, integer) to public;

select is((select jsonb_array_length(j -> 'branches' -> 0 -> 'cohorts') from hen),
          (select app.get_setting_int('bc_cohort_day_groups'))::integer, 'Ngày: số nhóm theo tham số, nhóm cuối là hôm nay');
select is((select j -> 'branches' -> 0 -> 'cohorts' -> -1 ->> 'start' from hen), pg_temp.d(0)::text, 'Ngày: nhóm xếp cũ đến mới');
select is((select (pg_temp.coh(j, 5) ->> 'n')::integer from hen), 2, 'Gốc nhóm: cơ hội tạo cùng ngày; cơ hội nạp từ Sheet bỏ');
select is((select pg_temp.coh(j, 5) -> 'counts' from hen) -> 0, '0'::jsonb, 'Ô N0: chưa ai hẹn test cùng ngày');
select is((select pg_temp.coh(j, 5) -> 'counts' from hen) -> 2, '1'::jsonb, 'Ô N2: luỹ kế 1 em hẹn test sau 2 ngày');
select is((select pg_temp.coh(j, 5) -> 'vals' from hen) -> 5, '50.0'::jsonb, 'Ô N5: luỹ kế 50% (1/2)');
select is((select pg_temp.coh(j, 5) -> 'vals' from hen) -> 6, 'null'::jsonb, 'Ô N6: kỳ chưa trôi qua → null, khác 0%');
select is((select (pg_temp.coh(j, 5) ->> 'small')::boolean from hen), true, 'Nhóm dưới bc_min_sample: small = true, vẫn có số');
select is((select pg_temp.coh(j, 12) ->> 'pre' from hen), 'true', 'Nhóm vào trước ngày bắt đầu lịch sử của cơ sở: pre');
select is((select pg_temp.coh(j, 12) -> 'vals' -> 0 from hen), 'null'::jsonb, 'Nhóm pre không có số');
select is((select j -> 'branches' -> 0 ->> 'history_start' from hen), pg_temp.d(10)::text,
          'Ngày bắt đầu lịch sử = dòng DOI đầu tiên của cơ sở, không tính dòng đổ lại');
select is((select j -> 'branches' -> 0 -> 'average' -> 2 from hen), '33.3'::jsonb,
          'Trung bình N2 có trọng số theo cỡ nhóm: (1 + 0) ÷ (2 + 1), bỏ nhóm pre');
select is((select j -> 'branches' -> 0 -> 'average_n' -> 2 from hen), '3'::jsonb, 'Trung bình kèm Σ n các nhóm đủ kỳ');

-- ================= Đã test, Chốt =================
create temp table tst as select app.report_cohort('T2', 'DA_TEST', 'NGAY', pg_temp.cs('CS5')) as j;
select is((select pg_temp.coh(j, 5) -> 'counts' from tst) -> 1, '1'::jsonb, 'Đã test: phiếu test Hoàn thành tính dù chưa vào L6 (B ở N1)');
select is((select pg_temp.coh(j, 5) -> 'counts' from tst) -> 4, '2'::jsonb, 'Đã test: lần đầu vào L6 (A ở N4)');
create temp table cht as select app.report_cohort('T2', 'CHOT', 'NGAY', pg_temp.cs('CS5')) as j;
select is((select pg_temp.coh(j, 5) -> 'counts' from cht) -> 3, '1'::jsonb, 'Chốt: đơn đã duyệt đầu tiên (A ở N3)');
select is((select pg_temp.coh(j, 5) -> 'counts' from cht) -> 5, '1'::jsonb, 'Chốt: đơn đã huỷ không tính');
select is((select (pg_temp.coh(j, 6) ->> 'external_l8d')::integer from cht), 1, 'Q-85: L8D chưa có đơn đếm riêng');
select is((select pg_temp.coh(j, 6) -> 'counts' -> 6 from cht), '0'::jsonb, 'Q-85: L8D không vào tử số chốt');

-- ================= Tuần, tháng =================
create temp table wk as select app.report_cohort('T2', 'HEN_TEST', 'TUAN', pg_temp.cs('CS5')) as j;
select is((select jsonb_array_length(j -> 'branches' -> 0 -> 'cohorts' -> 0 -> 'vals') from wk), (select app.get_setting_int('bc_cohort_week_cols'))::integer,
          'Tuần: số cột theo tham số');
select is((select extract(isodow from (j -> 'branches' -> 0 -> 'cohorts' -> -1 ->> 'start')::date)::integer from wk), 1,
          'Tuần: nhóm bắt đầu thứ Hai');
create temp table mo as select app.report_cohort('T2', 'HEN_TEST', 'THANG', pg_temp.cs('CS5')) as j;
select is((select j -> 'branches' -> 0 -> 'cohorts' -> -1 ->> 'start' from mo), date_trunc('month', pg_temp.d(0))::date::text,
          'Tháng: nhóm cuối là tháng này, bắt đầu ngày 1');

-- ================= Quyền, đầu vào =================
select is(pg_temp.err($$select app.report_cohort('T2', 'HEN_TEST', 'NGAY', pg_temp.cs('CS4'))$$), 'HMT_KHONG_CO_QUYEN',
          'Chặn quyền: nhân viên chỉ xem cohort cơ sở mình (Q-88)');
select is(pg_temp.err($$select app.report_cohort('T1', 'HEN_TEST', 'NGAY')$$), 'HMT_KHONG_CO_QUYEN',
          'Chặn quyền: Tuyển sinh không xem Tổng quan công ty');
select is(pg_temp.err($$select app.report_cohort('T2', 'DOANH_SO', 'NGAY', pg_temp.cs('CS5'))$$), 'HMT_BAO_CAO_COHORT_SAI',
          'Chặn: bước đích sai');
select is(pg_temp.err($$select app.report_cohort('T2', 'CHOT', 'QUY', pg_temp.cs('CS5'))$$), 'HMT_BAO_CAO_COHORT_SAI',
          'Chặn: kiểu kỳ sai');
select is(pg_temp.err($$select app.report_cohort('T2', 'CHOT', 'NGAY')$$), 'HMT_BAO_CAO_THIEU_CO_SO', 'Chặn: Chi tiết cơ sở phải chọn cơ sở');
select is(pg_temp.err($$select app.bckd_cohort_reach(current_date, current_date, array[pg_temp.cs('CS5')], 'CHOT')$$), '42501',
          'Chặn: hàm con không cấp cho người dùng');

select pg_temp.claims(pg_temp.uid('ql5'), 'aal2');
create temp table t1 as select app.report_cohort('T1', 'HEN_TEST', 'NGAY') as j;
select ok((select jsonb_array_length(j -> 'branches') > 1 from t1), 'T1: Trưởng cơ sở xem mọi cơ sở trên một trục');
select is((select count(*)::integer from t1, jsonb_array_elements(j -> 'branches') b where b -> 'cohorts' <> 'null'::jsonb), 0,
          'T1: chỉ trả đường trung bình, không trả từng nhóm');
select is((select b -> 'average' -> 2 from t1, jsonb_array_elements(j -> 'branches') b where (b ->> 'id')::uuid = pg_temp.cs('CS5')),
          '33.3'::jsonb, 'T1: đường trung bình của cơ sở trùng T2');
reset role;

select * from finish();
rollback;
