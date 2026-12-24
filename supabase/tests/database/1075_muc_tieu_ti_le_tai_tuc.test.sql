-- Mig 1075 (BC-3): loại mục tiêu TI_LE_TAI_TUC (phần nghìn), mức cơ sở là trung bình có trọng số theo phiếu đến lượt. Dữ liệu giả;
-- phần dựng tài khoản chép từ bài 916.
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

create temp table u (key text primary key, id uuid not null default gen_random_uuid());
insert into u (key) values ('admin'), ('ql5'), ('ql4'), ('sale5'), ('cskh5'), ('sale4'), ('khoa5'), ('gv5'), ('doi5');
grant select on u to authenticated;
create function pg_temp.uid(p_key text) returns uuid language sql stable as $$ select id from u where key = p_key $$;
create function pg_temp.row(p_key text, p_kind text, p_value text) returns jsonb language sql stable as
  $$ select jsonb_build_object('user_id', pg_temp.uid(p_key), 'kind', p_kind, 'value', p_value) $$;
-- Dòng của một nhân viên trong kết quả get_sales_targets.
create function pg_temp.r(p_res jsonb, p_key text) returns jsonb language sql stable as
  $$ select e from jsonb_array_elements(p_res -> 'rows') e where (e ->> 'user_id')::uuid = pg_temp.uid(p_key) $$;
grant execute on all functions in schema pg_temp to public;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@mt1075.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@mt1075.hoamatoan.invalid',
       pg_temp.cs(case when u.key in ('ql4', 'sale4') then 'CS4' else 'CS5' end), false from u;
insert into app.user_role (user_id, role_code)
select id, case key when 'admin' then 'ADMIN' when 'ql5' then 'BRANCH_MANAGER' when 'ql4' then 'BRANCH_MANAGER'
                    when 'cskh5' then 'CSKH' when 'gv5' then 'TEACHER' else 'SALES' end from u;
update app.user_role set is_active = false where role_code = 'ADMIN' and is_active and user_id not in (select id from u);
select pg_temp.sudo($$update app.user_account set is_locked = true where id = (select id from pg_temp.u where key = 'khoa5')$$);


-- Nền: lớp, học sinh, phiếu tái tục ở CS5 (dựng thẳng, tắt trigger). Người phụ trách: cskh5, sale5.
--  Tháng 02/2027: cskh5 có t1 đã chốt sớm, t2 còn mở, t3 dừng học (không tính) → trọng số 2; sale5 có t4 còn mở → trọng số 1.
--  Tháng 01/2027: cskh5 có t5 đã chốt, t6 mất → đã đạt 1/2 = 500 phần nghìn.
create temp table k (key text primary key, id uuid not null default gen_random_uuid());
insert into k (key) values ('p'), ('c'), ('h1'), ('h2'), ('h3'), ('h4'), ('h5'), ('h6');
grant select on k to public;
create function pg_temp.k(p_key text) returns uuid language sql stable as $$ select id from k where key = p_key $$;
grant execute on all functions in schema pg_temp to public;
set local session_replication_role = replica;
  insert into app.parent (id, code, full_name, phone, branch_id) values (pg_temp.k('p'), 'PH1075', 'Phụ huynh giả 1075', '0900107500', pg_temp.cs('CS5'));
  insert into app.class (id, code, branch_id, year_code, subject_code, grade_code, class_type_code, level_code, status_code, max_students, start_date, total_sessions, is_demo)
  values (pg_temp.k('c'), 'L1075', pg_temp.cs('CS5'), '2627', 'VAN', 'K06', 'CB', 'S', 'DA_DUYET', 10, '2026-09-01', 40, false);
  insert into app.student (id, code, parent_id, full_name, birth_year, branch_id)
  select pg_temp.k(key), 'HS1075' || key, pg_temp.k('p'), 'Em giả ' || key, 2014, pg_temp.cs('CS5') from k where key like 'h%';
  insert into app.upsale_ticket (code, branch_id, student_id, parent_id, class_id, stage_code, substage_code, origin_code, lost_reason_code,
                                 expected_end_date, closed_at, owner_id)
  values
    ('TT1075-1', pg_temp.cs('CS5'), pg_temp.k('h1'), pg_temp.k('p'), pg_temp.k('c'), 'L8', 'L8C', 'TAY', null, '2027-02-10', now(), pg_temp.uid('cskh5')),
    ('TT1075-2', pg_temp.cs('CS5'), pg_temp.k('h2'), pg_temp.k('p'), pg_temp.k('c'), 'L2', 'L2A', 'HE_THONG', null, '2027-02-15', null, pg_temp.uid('cskh5')),
    ('TT1075-3', pg_temp.cs('CS5'), pg_temp.k('h3'), pg_temp.k('p'), pg_temp.k('c'), 'L5', 'L5G', 'HE_THONG', 'DUNG_HOC', '2027-02-15', now(), pg_temp.uid('cskh5')),
    ('TT1075-4', pg_temp.cs('CS5'), pg_temp.k('h4'), pg_temp.k('p'), pg_temp.k('c'), 'L2', 'L2A', 'HE_THONG', null, '2027-02-20', null, pg_temp.uid('sale5')),
    ('TT1075-5', pg_temp.cs('CS5'), pg_temp.k('h5'), pg_temp.k('p'), pg_temp.k('c'), 'L8', 'L8C', 'TAY', null, '2027-01-10', now(), pg_temp.uid('cskh5')),
    ('TT1075-6', pg_temp.cs('CS5'), pg_temp.k('h6'), pg_temp.k('p'), pg_temp.k('c'), 'L5', 'L5A', 'TAY', 'HOC_PHI', '2027-01-12', now(), pg_temp.uid('cskh5'));
set local session_replication_role = origin;

-- Tổng mục tiêu doanh số tháng 01/2027 trước khi có mục tiêu tỉ lệ (để chứng minh không đổi).
create temp table before_ds as select * from app.bckd_targets('2027-01-01', '2027-01-31', array[pg_temp.cs('CS5')]);

set local role authenticated;
select pg_temp.claims(pg_temp.uid('ql5'), 'aal2');
-- Đúng: lưu tỉ lệ phần nghìn.
select is(app.save_sales_targets('2027-02-01', pg_temp.cs('CS5'),
  jsonb_build_array(pg_temp.row('cskh5', 'TI_LE_TAI_TUC', '855'), pg_temp.row('sale5', 'TI_LE_TAI_TUC', '700'))), 2, '1075: lưu mục tiêu tỉ lệ tái tục');
select is(app.save_sales_targets('2027-01-01', pg_temp.cs('CS5'), jsonb_build_array(pg_temp.row('cskh5', 'TI_LE_TAI_TUC', '800'))), 1,
          '1075: lưu mục tiêu tỉ lệ tháng 01');
select is(app.save_sales_targets('2027-02-01', pg_temp.cs('CS5'), jsonb_build_array(pg_temp.row('cskh5', 'TI_LE_TAI_TUC', '1000'))), 1,
          '1075: 100% (1000) lưu được');
select app.save_sales_targets('2027-02-01', pg_temp.cs('CS5'), jsonb_build_array(pg_temp.row('cskh5', 'TI_LE_TAI_TUC', '855')));
-- Chặn.
select is(pg_temp.err($$select app.save_sales_targets('2027-02-01', pg_temp.cs('CS5'), jsonb_build_array(pg_temp.row('cskh5', 'TI_LE_TAI_TUC', '1001')))$$),
          'HMT_MUC_TIEU_TI_LE_SAI', '1075 chặn: tỉ lệ quá 100%');
select is(pg_temp.err($$select app.save_sales_targets('2027-02-01', pg_temp.cs('CS5'), jsonb_build_array(pg_temp.row('cskh5', 'TI_LE_TAI_TUC', '85,5')))$$),
          'HMT_MUC_TIEU_SAI_SO', '1075 chặn: không nhận số lẻ dạng chữ (giao diện gửi phần nghìn)');
select is(pg_temp.err($$select app.save_sales_targets('2027-02-01', pg_temp.cs('CS5'), jsonb_build_array(pg_temp.row('cskh5', 'TI_LE', '500')))$$),
          'HMT_MUC_TIEU_SAI_LOAI', '1075 chặn: loại lạ');
select pg_temp.claims(pg_temp.uid('sale5'), 'aal2');
select is(pg_temp.err($$select app.save_sales_targets('2027-02-01', pg_temp.cs('CS5'), jsonb_build_array(pg_temp.row('sale5', 'TI_LE_TAI_TUC', '500')))$$),
          'HMT_KHONG_CO_QUYEN', '1075 chặn: Sale không có quyền Sửa thì không ghi được loại mới');
reset role;
select is(pg_temp.err($$insert into app.sales_target (target_month, branch_id, user_id, kind, value)
                        values ('2027-03-01', pg_temp.cs('CS5'), pg_temp.uid('cskh5'), 'TI_LE_TAI_TUC', 1500)$$), '23514',
          '1075 chặn: ràng buộc bảng, tỉ lệ ≤ 1000');

-- Mức cơ sở: trung bình có trọng số, không cộng %.
select is((select target_pct from app.bckd_renew_rate_target('2027-02-01', '2027-02-28', array[pg_temp.cs('CS5')]) where branch_id = pg_temp.cs('CS5')),
          80.3, '1075: mức cơ sở = (85,5 × 2 + 70 × 1) ÷ 3 = 80,3% (trọng số phiếu đến lượt, bỏ dừng học)');
select is((select due from app.bckd_renew_rate_target('2027-02-01', '2027-02-28', array[pg_temp.cs('CS5')]) where branch_id is null), 3::bigint,
          '1075: dòng tổng có tổng trọng số');
select is((select target_pct from app.bckd_renew_rate_target('2027-01-01', '2027-02-28', array[pg_temp.cs('CS5')]) where branch_id = pg_temp.cs('CS5')),
          round((800 * 2 + 855 * 2 + 700 * 1) / 5.0 / 10, 1), '1075: kỳ nhiều tháng, trọng số theo từng (nhân viên, tháng)');
select is((select total_value from report.sales_target_branch where branch_id = pg_temp.cs('CS5') and target_month = '2027-02-01' and kind = 'TI_LE_TAI_TUC'),
          null::bigint, '1075: view tổng không cộng %');
-- Mục tiêu doanh số không đổi khi có mục tiêu tỉ lệ.
select is((select row(t.*)::text from app.bckd_targets('2027-01-01', '2027-01-31', array[pg_temp.cs('CS5')]) t),
          (select row(b.*)::text from before_ds b), '1075: tổng mục tiêu doanh số không đổi');

-- Màn Mục tiêu tháng: trọng số và tỉ lệ đã đạt tháng trước.
set local role authenticated;
select pg_temp.claims(pg_temp.uid('ql5'), 'aal2');
create temp table res as select app.get_sales_targets('2027-02-01', pg_temp.cs('CS5')) as j;
select is((select pg_temp.r(j, 'cskh5') -> 'renew' from res), '{"due": 2, "prev_due": 2, "prev_chot": 1}'::jsonb,
          '1075: nhân viên có trọng số tháng này và số chốt / đến lượt tháng trước');
select is((select pg_temp.r(j, 'cskh5') -> 'achieved' ->> 'ti_le_tai_tuc' from res), '500', '1075: tháng trước đạt 1/2 = 500 phần nghìn');
select is((select pg_temp.r(j, 'sale5') -> 'achieved' -> 'ti_le_tai_tuc' from res), 'null'::jsonb, '1075: không có phiếu tháng trước thì null');
select is((select pg_temp.r(j, 'cskh5') -> 'targets' ->> 'TI_LE_TAI_TUC' from res), '855', '1075: mục tiêu tỉ lệ trả phần nghìn');
reset role;
select ok(not has_function_privilege('authenticated', 'app.bckd_renew_rate_target(date, date, uuid[])', 'execute'), '1075 chặn: hàm trong không cấp cho người dùng');

select * from finish();
rollback;
