-- Mig 926 (Code E): báo cáo Khối Kinh doanh bỏ các cơ sở ở tham số bc_excluded_branches (mặc định Hội sở CS3).
-- Tài khoản giả: Marketing thuộc Hội sở (phạm vi Toàn hệ thống), Trưởng cơ sở CS3 (phạm vi Cơ sở). Cơ sở lấy từ seed (CS1..CS5).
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
insert into k (key) values ('mkt'), ('bm3');
create function pg_temp.id(p_key text) returns uuid language sql stable as $$ select id from pg_temp.k where key = p_key $$;
create function pg_temp.cs(p_code text) returns uuid language sql stable as $$ select id from app.branch where code = p_code $$;
create function pg_temp.t() returns date language sql stable as $$ select (now() at time zone 'Asia/Ho_Chi_Minh')::date $$;
create function pg_temp.codes(p jsonb) returns text language sql stable as $$
  select string_agg(x ->> 'code', ',' order by o) from jsonb_array_elements(p -> 'meta' -> 'branches') with ordinality as e(x, o) $$;

-- ================= Tham số và hàm cơ sở trong báo cáo =================
select is(app.get_setting('bc_excluded_branches'), 'CS3', 'Tham số bc_excluded_branches mặc định CS3 (anh chốt 00:49 22/12)');
select ok(not (pg_temp.cs('CS3') = any (app.bckd_report_branches())), 'Cơ sở trong báo cáo KD không có CS3');
select ok(pg_temp.cs('CS1') = any (app.bckd_report_branches()) and pg_temp.cs('CS5') = any (app.bckd_report_branches()),
          'Cơ sở trong báo cáo KD vẫn có các cơ sở kinh doanh');
select ok(not has_function_privilege('authenticated', 'app.bckd_report_branches()', 'execute'), 'Chặn: hàm cơ sở trong báo cáo không cấp cho người dùng');

-- ================= Tài khoản giả ở Hội sở CS3 =================
insert into auth.users (id, aud, role, email)
select pg_temp.id(v), 'authenticated', 'authenticated', v || '@d926.hoamatoan.invalid' from unnest(array['mkt', 'bm3']) v;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select pg_temp.id(v), 'Giả ' || v, v || '@d926.hoamatoan.invalid', pg_temp.cs('CS3'), false from unnest(array['mkt', 'bm3']) v;
insert into app.user_role (user_id, role_code) values (pg_temp.id('mkt'), 'MARKETING'), (pg_temp.id('bm3'), 'BRANCH_MANAGER');

create function pg_temp.claims(p_user uuid) returns void language plpgsql security definer as $$
declare v_result jsonb;
begin
  v_result := app.custom_access_token_hook(jsonb_build_object('user_id', p_user,
                'claims', jsonb_build_object('sub', p_user, 'role', 'authenticated', 'aal', 'aal1')));
  perform set_config('request.jwt.claims', (v_result -> 'claims')::text, true);
end $$;
create function pg_temp.rb(p_tier text, p_branch uuid) returns jsonb language sql as $$
  select app.report_business(p_tier, 'KET_QUA', date_trunc('month', pg_temp.t())::date, pg_temp.t(), p_branch)
$$;
grant select on k to authenticated;
grant execute on all functions in schema pg_temp to public;

set local role authenticated;
select pg_temp.claims(pg_temp.id('mkt'));
select is(pg_temp.codes(pg_temp.rb('T1', null)),
          (select string_agg(b.code, ',' order by b.sort_order, b.code) from app.branch b where b.is_active and b.code <> 'CS3'),
          'Marketing ở Hội sở: Tổng quan công ty có đủ cơ sở kinh doanh, không có CS3');
select is(pg_temp.codes(pg_temp.rb('T2', pg_temp.cs('CS1'))), 'CS1', 'Marketing ở Hội sở: xem được Chi tiết cơ sở CS1 (quyền gốc giữ nguyên)');
-- Bị chặn
select is(pg_temp.err(format('select pg_temp.rb(''T2'', %L)', pg_temp.cs('CS3'))), 'HMT_KHONG_CO_QUYEN', 'Chặn: Chi tiết cơ sở CS3 không có trong báo cáo KD');
select is(pg_temp.err(format('select app.report_class_table(%L)', pg_temp.cs('CS3'))), 'HMT_KHONG_CO_QUYEN', 'Chặn: bảng lớp CS3 không có trong báo cáo KD');

select pg_temp.claims(pg_temp.id('bm3'));
select is(pg_temp.err(format('select pg_temp.rb(''T2'', %L)', pg_temp.cs('CS3'))), 'HMT_KHONG_CO_QUYEN',
          'Chặn: Trưởng cơ sở CS3 (phạm vi Cơ sở) cũng không xem Chi tiết cơ sở CS3');
select is(pg_temp.codes(pg_temp.rb('T1', null)) ~ 'CS3', false, 'Chặn: Tổng quan của Trưởng cơ sở CS3 không có cột CS3');

-- ================= Tham số điều khiển, không viết cứng =================
reset role;
update app.setting_def set value = 'KHONG' where key = 'bc_excluded_branches';
select ok(pg_temp.cs('CS3') = any (app.bckd_report_branches()), 'Tham số không có mã CS3 thì CS3 quay lại báo cáo (danh sách lấy từ tham số)');
update app.setting_def set value = ' cs1 , CS3 ' where key = 'bc_excluded_branches';
select ok(not (pg_temp.cs('CS1') = any (app.bckd_report_branches())) and not (pg_temp.cs('CS3') = any (app.bckd_report_branches())),
          'Tham số nhiều mã: bỏ khoảng trắng, không phân biệt hoa thường');

select * from finish();
rollback;
