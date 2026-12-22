-- Mig 936: Q-117 (cơ sở gốc ONLINE của cơ hội nạp, phễu «trong đó ONLINE») và Q-118 (Lớp đang chạy chỉ đếm lớp nhóm, học sinh kèm riêng,
-- Bảng lớp lọc Lớp nhóm / Kèm riêng). Dữ liệu giả.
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
create function pg_temp.msg(p_res jsonb, p_row integer) returns text language sql as
  $$ select r ->> 'message' from jsonb_array_elements(p_res -> 'rows') r where (r ->> 'row')::integer = p_row $$;
create function pg_temp.st(p_res jsonb, p_row integer) returns text language sql as
  $$ select r ->> 'status' from jsonb_array_elements(p_res -> 'rows') r where (r ->> 'row')::integer = p_row $$;
create function pg_temp.opp(p_n integer, p_over jsonb default '{}'::jsonb) returns jsonb language sql as $$
  select jsonb_build_object('row', p_n, 'ma_cu', '09009360' || lpad(p_n::text, 2, '0'), 'ngay_tao', '2026-09-15', 'ho_ten_ph', 'Phụ huynh giả ' || p_n,
    'sdt_ph', '09009360' || lpad(p_n::text, 2, '0'), 'danh_sach_em', 'Em Một', 'nam_sinh', '2013', 'khoi', '7', 'nhu_cau', 'Học Toán',
    'nguon_goc', 'Marketing', 'nguon', 'Facebook Ads', 'medium', 'Facebook Ads: Inbox', 'co_so', 'CS5', 'nguoi_phu_trach', 'sale.cs5.n936',
    'tinh_trang_cu', 'Đã hẹn test', 'giai_doan', 'L2') || p_over $$;
grant execute on all functions in schema pg_temp to public;

create temp table u (key text primary key, id uuid not null default gen_random_uuid());
insert into u (key) values ('admin'), ('sale5'), ('bm');
grant select on u to authenticated;
create function pg_temp.uid(p_key text) returns uuid language sql stable as $$ select id from u where key = p_key $$;
grant execute on all functions in schema pg_temp to public;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@nap936.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password, legacy_ref)
select u.id, 'Giả ' || u.key, u.key || '@nap936.hoamatoan.invalid', (select id from app.branch where code = 'CS5'), false,
       case u.key when 'sale5' then 'sale.cs5.n936' end from u where u.key <> 'bm';
insert into app.user_role (user_id, role_code) select id, case key when 'admin' then 'ADMIN' else 'SALES' end from u where key <> 'bm';
update app.user_role set is_active = false where role_code = 'ADMIN' and is_active and user_id not in (select id from u);

-- ================= Q-117 (4): hàm nạp ghi cơ sở gốc =================
create temp table co (k text, j jsonb);
grant all on co to public;
set local role authenticated;
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');
insert into co select 'a', app.import_records('CO_HOI', jsonb_build_array(pg_temp.opp(1, '{"co_so_goc":" online "}'), pg_temp.opp(2), pg_temp.opp(3)),
                                              true, 'co.csv');
select is((select (j ->> 'imported') || '/' || (j ->> 'errors') from co where k = 'a'), '3/0', 'Q-117: ba dòng cơ hội nạp được');
select is((select legacy_branch_code from app.opportunity where legacy_ref = '0900936001'), 'ONLINE',
          'Q-117: cột co_so_goc ghi vào legacy_branch_code (viết hoa, bỏ khoảng trắng)');
select is((select legacy_branch_code from app.opportunity where legacy_ref = '0900936002'), null, 'Q-117: dòng không có co_so_goc để trống');
select is((select b.code from app.opportunity o join app.branch b on b.id = o.branch_id where o.legacy_ref = '0900936001'), 'CS5',
          'Q-98 giữ: cơ hội ONLINE vẫn thuộc cơ sở trong cột co_so');
-- Dòng trùng: chỉ ghi bổ sung cơ sở gốc khi đang trống; không ghi đè cơ sở gốc đã có; trường khác giữ nguyên.
insert into co select 'b', app.import_records('CO_HOI', jsonb_build_array(pg_temp.opp(2, '{"co_so_goc":"ONLINE","giai_doan":"L4"}'),
                                                                         pg_temp.opp(1, '{"co_so_goc":"CS2"}'), pg_temp.opp(3)), true, 'co2.csv');
select is(pg_temp.st((select j from co where k = 'b'), 2), 'TRUNG', 'Q-117: dòng đã nạp vẫn là TRÙNG');
select is(pg_temp.msg((select j from co where k = 'b'), 2), 'Trùng mã cũ, đã có cơ hội; đã ghi bổ sung cơ sở gốc ONLINE',
          'Q-117: dòng trùng chưa có cơ sở gốc được ghi bổ sung, có câu báo');
select is((select legacy_branch_code from app.opportunity where legacy_ref = '0900936002'), 'ONLINE', 'Q-117: cơ sở gốc đã ghi bổ sung');
select is((select stage_code from app.opportunity where legacy_ref = '0900936002'), 'L2', 'R-V2-30 giữ: dòng trùng không ghi đè giai đoạn');
select is((select legacy_branch_code from app.opportunity where legacy_ref = '0900936001'), 'ONLINE',
          'Q-117 chặn: cơ sở gốc đã có không bị ghi đè');
select is(pg_temp.msg((select j from co where k = 'b'), 1), 'Trùng mã cũ, đã có cơ hội', 'Q-117 chặn: không ghi đè thì câu báo trùng như cũ');
select is(pg_temp.msg((select j from co where k = 'b'), 3), 'Trùng mã cũ, đã có cơ hội', 'Dòng trùng không có co_so_goc: như cũ');

-- ================= Q-117 (3): phễu «trong đó ONLINE» =================
insert into co select 't2', app.report_business('T2', 'TUYEN_SINH', date '2026-09-01', date '2026-09-30', (select id from app.branch where code = 'CS5'));
insert into co select 't1', app.report_business('T1', 'TUYEN_SINH', date '2026-09-01', date '2026-09-30');
reset role;
select is((select (j #>> '{metrics,M05_SO_DAT_BUOC,online_count}')::int from co where k = 't2'),
          (select count(*)::int from app.opportunity o join app.branch b on b.id = o.branch_id
            where b.code = 'CS5' and not o.is_demo and o.record_status = 'DANG_DUNG' and o.legacy_branch_code = 'ONLINE'
              and o.created_at >= timestamptz '2026-09-01 00:00+07' and o.created_at < timestamptz '2026-10-01 00:00+07'),
          'Q-117: T2 phễu có online_count = số cơ hội ONLINE tạo trong kỳ của cơ sở');
select ok((select (j #>> '{metrics,M05_SO_DAT_BUOC,online_count}')::int from co where k = 't2') >= 2, 'Q-117: hai cơ hội ONLINE vừa nạp được đếm');
select ok((select (j #>> '{metrics,M05_SO_DAT_BUOC,online_count}')::int from co where k = 't2')
          <= (select (s ->> 'count')::int from co, jsonb_array_elements(j #> '{metrics,M05_SO_DAT_BUOC,value}') s where k = 't2' and s ->> 'step' = 'KHACH_MOI'),
          'Q-117: số ONLINE nằm trong số Khách mới của cùng thẻ');
select is((select (b ->> 'online_count')::int from co, jsonb_array_elements(j #> '{metrics,M05_SO_DAT_BUOC,by_branch}') b, app.branch br
            where k = 't1' and br.code = 'CS5' and b ->> 'branch_id' = br.id::text),
          (select (j #>> '{metrics,M05_SO_DAT_BUOC,online_count}')::int from co where k = 't2'),
          'Q-117: T1 từng cơ sở có online_count, bằng số của T2');
select ok((select bool_and(b ? 'online_count') from co, jsonb_array_elements(j #> '{metrics,M05_SO_DAT_BUOC,by_branch}') b where k = 't1'),
          'Q-117: mọi cơ sở ở T1 đều có online_count (không có thì 0)');
select ok((select (j #> '{metrics,M05_SO_DAT_BUOC,value}') is not null from co where k = 't2'), 'Q-117: số các bước phễu giữ nguyên khuôn');

-- (2) Tham số nguồn/kênh ONLINE cho dữ liệu mới.
select ok(app.bckd_is_online('online', null, null), 'Q-117: cơ sở gốc ONLINE (không phân biệt hoa thường) là ONLINE');
select ok(not app.bckd_is_online(null, 'FB_X936', 'KENH_X936'), 'Q-117 chặn: tham số mặc định KHONG thì nguồn/kênh không tính ONLINE');
select ok(not app.bckd_is_online('CS2', null, null), 'Q-117 chặn: cơ sở gốc khác ONLINE không tính');
update app.setting_def set value = 'khong, kenh_x936' where key = 'bc_online_source_codes';
select ok(app.bckd_is_online(null, null, 'KENH_X936'), 'Q-117: kênh nằm trong tham số thì tính ONLINE');
select ok(app.bckd_is_online(null, 'kenh_x936', null), 'Q-117: nguồn trùng mã trong tham số cũng tính ONLINE');
select ok(not app.bckd_is_online(null, 'FB_X936', 'KHAC_X936'), 'Q-117 chặn: nguồn, kênh ngoài tham số không tính');

-- ================= Q-118: lớp nhóm / kèm riêng =================
create temp table k (key text primary key, id uuid not null default gen_random_uuid());
insert into k (key) values ('X'), ('p'), ('LA'), ('LR1'), ('LR2'), ('s1'), ('s2'), ('s3'), ('e1'), ('e2'), ('e3'), ('e4');
grant select on k to authenticated;
create function pg_temp.id(p_key text) returns uuid language sql stable as $$ select id from pg_temp.k where key = p_key $$;
create function pg_temp.t() returns date language sql stable as $$ select (now() at time zone 'Asia/Ho_Chi_Minh')::date $$;
grant execute on all functions in schema pg_temp to public;
set local session_replication_role = replica;
insert into app.branch (id, code, name, sort_order, is_office) values (pg_temp.id('X'), 'CS9361', 'Cơ sở X936', 93, false);
insert into app.parent (id, code, full_name, phone, branch_id) values (pg_temp.id('p'), 'PH936', 'Phụ huynh giả', '0900000936', pg_temp.id('X'));
-- LA lớp nhóm có s1, s2. LR1 kèm riêng có s1. LR2 kèm riêng có s3.
insert into app.class (id, code, branch_id, year_code, subject_code, grade_code, class_type_code, level_code, status_code,
                       max_students, start_date, total_sessions, is_demo)
values
  (pg_temp.id('LA'), 'L936-A', pg_temp.id('X'), '2627', 'TOAN', 'K06', 'CB', 'S', 'DA_DUYET', 10, pg_temp.t() - 200, 40, false),
  (pg_temp.id('LR1'), 'L936-R1', pg_temp.id('X'), '2627', 'TOAN', 'K06', 'LR', null, 'DA_DUYET', 1, pg_temp.t() - 200, 40, false),
  (pg_temp.id('LR2'), 'L936-R2', pg_temp.id('X'), '2627', 'TOAN', 'K07', 'LR', null, 'DA_DUYET', 1, pg_temp.t() - 200, 40, false);
insert into app.student (id, code, parent_id, full_name, birth_year, branch_id)
select id, 'HS936' || substr(key, 2), pg_temp.id('p'), 'Em ' || key, 2014, pg_temp.id('X') from k where key ~ '^s[0-9]$';
insert into app.enrollment (id, code, student_id, parent_id, branch_id, status_code, delivery_mode_code, is_demo)
values
  (pg_temp.id('e1'), 'GD936-1', pg_temp.id('s1'), pg_temp.id('p'), pg_temp.id('X'), 'DANG_HOC', 'OFF', false),
  (pg_temp.id('e2'), 'GD936-2', pg_temp.id('s2'), pg_temp.id('p'), pg_temp.id('X'), 'DANG_HOC', 'OFF', false),
  (pg_temp.id('e3'), 'GD936-3', pg_temp.id('s1'), pg_temp.id('p'), pg_temp.id('X'), 'DANG_HOC', 'OFF', false),
  (pg_temp.id('e4'), 'GD936-4', pg_temp.id('s3'), pg_temp.id('p'), pg_temp.id('X'), 'DANG_HOC', 'OFF', false);
insert into app.enrollment_class (enrollment_id, class_id, branch_id, start_date, end_date, end_reason)
values
  (pg_temp.id('e1'), pg_temp.id('LA'), pg_temp.id('X'), pg_temp.t() - 60, null, null),
  (pg_temp.id('e2'), pg_temp.id('LA'), pg_temp.id('X'), pg_temp.t() - 60, null, null),
  (pg_temp.id('e3'), pg_temp.id('LR1'), pg_temp.id('X'), pg_temp.t() - 60, null, null),
  (pg_temp.id('e4'), pg_temp.id('LR2'), pg_temp.id('X'), pg_temp.t() - 60, null, null);
set local session_replication_role = origin;

create temp table sc as select app.bckd_e_scale('T1', pg_temp.t(), array[pg_temp.id('X')]) as j;
select is((select (j ->> 'value')::int from sc), 1, 'Q-118: «Lớp đang chạy» chỉ đếm lớp nhóm (1 lớp nhóm, 2 kèm riêng)');
select is((select (j ->> 'group_classes')::int || '/' || (j ->> 'private_classes') from sc), '1/2', 'Q-118: vẫn trả số lớp nhóm và lớp kèm riêng');
select is((select (j ->> 'private_students')::int from sc), 2, 'Q-118: học sinh đang học kèm đếm em khác nhau (s1, s3)');
select is((select (j ->> 'students')::int from sc), 4, 'Q-118: «Học sinh trong lớp» giữ cả lượt kèm riêng (4 lượt)');
select is((select (j ->> 'avg_size')::numeric from sc), 2.0, 'Sĩ số TB chỉ tính lớp nhóm (giữ)');
select is((select (r ->> 'classes')::int || '/' || (r ->> 'private_classes') from sc, jsonb_array_elements(j #> '{by_dim,branch}') r), '1/2',
          'Q-118: cột Số lớp của từng chiều chỉ đếm lớp nhóm, kèm riêng tách riêng');
select is((select (r ->> 'classes')::int from sc, jsonb_array_elements(j #> '{by_dim,ctype}') r where r ->> 'key' = 'LR'), 0,
          'Q-118: dòng loại lớp Kèm riêng có 0 lớp nhóm');

-- Bảng lớp lọc theo loại lớp (giám đốc cơ sở giả).
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
values (pg_temp.uid('bm'), 'Giả bm', 'bm@nap936.hoamatoan.invalid', pg_temp.id('X'), false);
insert into app.user_role (user_id, role_code) values (pg_temp.uid('bm'), 'BRANCH_MANAGER');
create temp table ct (k text, j jsonb);
grant all on ct to authenticated;
set local role authenticated;
select pg_temp.claims(pg_temp.uid('bm'), 'aal1');
insert into ct select 'all', app.report_class_table(pg_temp.id('X'));
insert into ct select 'nhom', app.report_class_table(pg_temp.id('X'), 50, 0, 'NHOM');
insert into ct select 'rieng', app.report_class_table(pg_temp.id('X'), 50, 0, 'RIENG');
select is(pg_temp.err($$select app.report_class_table(pg_temp.id('X'), 50, 0, 'KHAC')$$), 'HMT_BAO_CAO_LOAI_LOP_SAI', 'Q-118 chặn: loại lớp lạ báo lỗi');
reset role;
select is((select (j ->> 'total')::int from ct where k = 'all'), 3, 'Q-118: không lọc thì bảng có mọi lớp (gọi ba tham số như cũ)');
select is((select (j ->> 'total')::int from ct where k = 'nhom'), 1, 'Q-118: lọc Lớp nhóm chỉ còn lớp nhóm');
select is((select string_agg(r ->> 'code', ',' order by r ->> 'code') from ct, jsonb_array_elements(j -> 'rows') r where k = 'rieng'),
          'L936-R1,L936-R2', 'Q-118: lọc Kèm riêng chỉ còn lớp LR');

-- ================= (8a) Đánh dấu mẫu cơ hội thử và các bản ghi nối với nó (Ra soát 13:09 22/12) =================
-- t1: cơ hội tạo tay (không mã cũ) ở CS5, có báo giá, đơn, phiếu thu, ghi danh. Cơ hội nạp 0900936003 (có mã cũ) cũng có đơn: không đổi.
select pg_temp.sudo($$insert into app.opportunity (code, parent_id, branch_id, owner_id, source_type_code, source_code, channel_code)
  select 'CO-THU-936', parent_id, branch_id, owner_id, source_type_code, source_code, channel_code from app.opportunity where legacy_ref = '0900936001'$$);
insert into k (key) values ('q1'), ('o1'), ('o2'), ('l1'), ('r1'), ('e9'), ('e10'), ('s9');
set local session_replication_role = replica;
insert into app.quotation (id, code, branch_id, parent_id, opportunity_id, priced_on)
select pg_temp.id('q1'), 'BG-THU-936', o.branch_id, o.parent_id, o.id, current_date from app.opportunity o where o.code = 'CO-THU-936';
insert into app.sales_order (id, code, branch_id, parent_id, opportunity_id, priced_on)
select pg_temp.id('o1'), 'DH-THU-936', o.branch_id, o.parent_id, o.id, current_date from app.opportunity o where o.code = 'CO-THU-936';
insert into app.sales_order (id, code, branch_id, parent_id, opportunity_id, priced_on)
select pg_temp.id('o2'), 'DH-NAP-936', o.branch_id, o.parent_id, o.id, current_date from app.opportunity o where o.legacy_ref = '0900936003';
insert into app.student (id, code, parent_id, full_name, birth_year, branch_id)
select pg_temp.id('s9'), 'HS936-9', parent_id, 'Em giả', 2014, branch_id from app.sales_order where id = pg_temp.id('o1');
insert into app.sales_order_line (id, order_id, branch_id, line_no, student_id, package_code, package_name, package_type_code, quantity, unit_code,
                                  unit_price, gross_amount, line_total, opening_amount)
select pg_temp.id('l1'), pg_temp.id('o1'), branch_id, 1, pg_temp.id('s9'), 'GOI', 'Gói giả', 'KHOA', 1, 'GIO', 0, 0, 0, 1000
  from app.sales_order where id = pg_temp.id('o1');
insert into app.receipt (id, code, branch_id, collect_branch_id, parent_id, order_id, amount, payment_method_code)
select pg_temp.id('r1'), 'PT-THU-936', branch_id, branch_id, parent_id, id, 1000, 'TIEN_MAT' from app.sales_order where id = pg_temp.id('o1');
insert into app.enrollment (id, code, student_id, parent_id, branch_id, status_code, delivery_mode_code, is_demo, order_line_id)
select pg_temp.id('e9'), 'GD936-9', pg_temp.id('s9'), parent_id, branch_id, 'DANG_HOC', 'OFF', false, pg_temp.id('l1') from app.sales_order where id = pg_temp.id('o1');
insert into app.enrollment (id, code, student_id, parent_id, branch_id, status_code, delivery_mode_code, is_demo, order_id)
select pg_temp.id('e10'), 'GD936-10', pg_temp.id('s9'), parent_id, branch_id, 'DANG_HOC', 'OFF', false, pg_temp.id('o2') from app.sales_order where id = pg_temp.id('o2');
set local session_replication_role = origin;

select is(app.bckd_mark_demo_opportunities('CS2', array['CO-THU-936']), '{"opportunities": 0, "orders": 0}'::jsonb,
          '(8a) chặn: sai cơ sở thì không đánh dấu gì');
select is(app.bckd_mark_demo_opportunities('CS5', array['CO-THU-936', (select code from app.opportunity where legacy_ref = '0900936003')]),
          '{"opportunities": 1, "orders": 1}'::jsonb, '(8a): chỉ cơ hội không có mã cũ được đánh dấu (cơ hội nạp bỏ qua)');
select ok((select is_demo from app.opportunity where code = 'CO-THU-936'), '(8a): cơ hội thử có dấu mẫu');
select ok((select is_demo from app.quotation where id = pg_temp.id('q1')), '(8a): báo giá của cơ hội thử có dấu mẫu');
select ok((select is_demo from app.sales_order where id = pg_temp.id('o1')), '(8a): đơn của cơ hội thử có dấu mẫu (doanh số lọc theo dấu của đơn)');
select ok((select is_demo from app.receipt where id = pg_temp.id('r1')), '(8a): phiếu thu của đơn đó có dấu mẫu');
select ok((select is_demo from app.enrollment where id = pg_temp.id('e9')), '(8a): ghi danh nối dòng đơn đó có dấu mẫu');
select ok(not (select is_demo from app.sales_order where id = pg_temp.id('o2')), '(8a) chặn: đơn của cơ hội nạp không đổi');
select ok(not (select is_demo from app.enrollment where id = pg_temp.id('e10')), '(8a) chặn: ghi danh của đơn nạp không đổi');
select is(app.bckd_mark_demo_opportunities('CS5', array['CO-THU-936']), '{"opportunities": 1, "orders": 1}'::jsonb, '(8a): chạy lại không lỗi, không đổi gì');
select ok(not has_function_privilege('authenticated', 'app.bckd_mark_demo_opportunities(text, text[])', 'execute'),
          '(8a): hàm đánh dấu mẫu không cấp cho người đăng nhập');

select * from finish();
rollback;
