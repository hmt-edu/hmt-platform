-- Mig 963 (Q-133): tái tục Toán lớp chung theo EM. Dữ liệu giả.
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

create temp table k (key text primary key, id uuid not null default gen_random_uuid());
insert into k (key) values ('X'), ('p'), ('G'), ('LD'), ('LH'), ('LV'), ('admin');
insert into k (key) select 's' || lpad(n::text, 2, '0') from generate_series(1, 11) n;
insert into k (key) select 't' || lpad(n::text, 2, '0') from generate_series(1, 11) n;
insert into k (key) values ('s20');
create function pg_temp.id(p_key text) returns uuid language sql stable as $$ select id from pg_temp.k where key = p_key $$;
create function pg_temp.t() returns date language sql stable as $$ select (now() at time zone 'Asia/Ho_Chi_Minh')::date $$;
grant execute on all functions in schema pg_temp to public;
grant select on k to authenticated;

set local session_replication_role = replica;
insert into app.branch (id, code, name, sort_order, is_office) values (pg_temp.id('X'), 'CS9631', 'Cơ sở X963', 96, false);
insert into app.feature_flag (module_code, branch_id, enabled) values ('BAN_HANG', pg_temp.id('X'), true);
insert into app.parent (id, code, full_name, phone, branch_id) values (pg_temp.id('p'), 'PH963', 'Phụ huynh giả', '0900000963', pg_temp.id('X'));
insert into app.class_group (id, branch_id, grade_code, display_name) values (pg_temp.id('G'), pg_temp.id('X'), 'K08', '8A1 giả');
insert into app.class (id, code, branch_id, year_code, subject_code, grade_code, class_type_code, level_code, status_code,
                       max_students, start_date, total_sessions, is_demo, group_id)
values
  (pg_temp.id('LD'), 'L963-D', pg_temp.id('X'), '2627', 'DAI', 'K08', 'CB', 'S', 'DA_DUYET', 20, pg_temp.t() - 200, 40, false, pg_temp.id('G')),
  (pg_temp.id('LH'), 'L963-H', pg_temp.id('X'), '2627', 'HINH', 'K08', 'CB', 'S', 'DA_DUYET', 20, pg_temp.t() - 200, 40, false, pg_temp.id('G')),
  (pg_temp.id('LV'), 'L963-V', pg_temp.id('X'), '2627', 'VAN', 'K08', 'CB', 'S', 'DA_DUYET', 20, pg_temp.t() - 200, 40, false, null);
insert into app.student (id, code, parent_id, full_name, birth_year, branch_id)
select id, 'HS963' || substr(key, 2), pg_temp.id('p'), 'Em ' || key, 2013, pg_temp.id('X') from k where key ~ '^s[0-9]+$';

-- Mười em đến hạn (s01..s10), mỗi em một phiếu Toán theo em có hai lớp Đại, Hình:
--   s01..s07 gia hạn cả hai (đơn hai dòng DAI, HINH), s08 chỉ gia hạn Đại (đơn một dòng DAI), s09, s10 nghỉ (L5).
insert into app.upsale_ticket (id, code, branch_id, student_id, parent_id, class_id, unit_code, stage_code, substage_code, origin_code,
                               lost_reason_code, expected_end_date, closed_at)
select pg_temp.id('t' || substr(s.key, 2)), 'TT963' || substr(s.key, 2), pg_temp.id('X'), s.id, pg_temp.id('p'), pg_temp.id('LD'), 'TOAN_CHUNG',
       case when substr(s.key, 2)::int <= 8 or substr(s.key, 2)::int = 11 then 'L8' else 'L5' end, null, 'HE_THONG',
       case when substr(s.key, 2)::int in (9, 10) then 'HOC_PHI' end, pg_temp.t(), now()
  from k s where s.key ~ '^s(0[1-9]|1[01])$';
insert into app.upsale_ticket_class (ticket_id, branch_id, class_id, expected_end_date)
select t.id, pg_temp.id('X'), c.id, pg_temp.t() from k t, k c where t.key ~ '^t[0-9]+$' and c.key in ('LD', 'LH');
insert into app.sales_order (id, code, branch_id, parent_id, priced_on, status_code, renewal_ticket_id, total_amount)
select t.id, 'DH963' || substr(t.key, 2), pg_temp.id('X'), pg_temp.id('p'), pg_temp.t(), 'DA_DUYET', t.id, 1000000
  from k t where t.key ~ '^t(0[1-8]|11)$';
insert into app.sales_order_line (order_id, branch_id, line_no, student_id, package_code, package_name, package_type_code, quantity, unit_code,
                                  unit_price, gross_amount, line_total, subject_code, opening_amount)
select t.id, pg_temp.id('X'), m.n, pg_temp.id('s' || substr(t.key, 2)), 'GOI', 'Gói giả', 'KHOA', 1, 'GIO', 0, 0, 0, m.subj, 0
  from k t
  join (values (1, 'DAI'), (2, 'HINH')) m (n, subj) on true
 where (t.key ~ '^t0[1-7]$') or (t.key = 't08' and m.subj = 'DAI');
-- s11: phiếu Toán L8 nhưng đơn chỉ có dòng Văn (Chat 17:09: không chốt phiếu Toán).
insert into app.sales_order_line (order_id, branch_id, line_no, student_id, package_code, package_name, package_type_code, quantity, unit_code,
                                  unit_price, gross_amount, line_total, subject_code, opening_amount)
values (pg_temp.id('t11'), pg_temp.id('X'), 1, pg_temp.id('s11'), 'GOI', 'Gói giả', 'KHOA', 1, 'GIO', 0, 0, 0, 'VAN', 0);
set local session_replication_role = origin;

create temp table tk as select * from app.bckd_e_tickets(array[pg_temp.id('X')]);
select is((select outcome from tk where ticket_id = pg_temp.id('t11')), 'MAT', 'Chặn: phiếu Toán L8 mà đơn chỉ có môn khác thì không Chốt');
select is((select count(*)::int from tk where outcome = 'CHOT' and ticket_id <> pg_temp.id('t11')), 8, 'Theo em: 8 em Chốt (7 cả hai, 1 chỉ Đại)');
select is((select string_agg(substr(code, 6), ',') from tk join app.upsale_ticket u on u.id = tk.ticket_id where tk.partial), '08',
          'Một phần: chỉ em gia hạn Đại mà bỏ Hình');
select is((select grade_code from tk where ticket_id = pg_temp.id('t01')),
          'K' || lpad(app.student_grade(2013, pg_temp.id('X'))::text, 2, '0'), 'Chiều khối của phiếu Toán theo khối học sinh (mig 950)');

-- M10 trên 10 em (bỏ s11 khỏi kỳ bằng cách đặt ngày đóng ngoài kỳ).
update app.upsale_ticket set closed_at = now() - interval '400 days' where id = pg_temp.id('t11'); -- allow-number: ngoài kỳ thử
create temp table m10 as select app.bckd_e_m10('T1', pg_temp.t() - 1, pg_temp.t() + 1, pg_temp.t() - 40, pg_temp.t() - 30, array[pg_temp.id('X')]) as j; -- allow-number: kỳ thử
select is((select (j ->> 'value')::numeric from m10), 80.0, 'Q-133: M10 = em Chốt ÷ (Chốt + Mất) = 8/10');
select is((select (j ->> 'partial')::int from m10), 1, 'Q-133: M10 kèm «trong đó 1 em một phần»');

create temp table tcl as select * from app.bckd_e_ticket_classes(array[pg_temp.id('X')]) where ticket_id <> pg_temp.id('t11');
select is((select count(*) filter (where outcome = 'CHOT') || '/' || count(*) from tcl where class_id = pg_temp.id('LD')), '8/10',
          'Theo lớp: lớp Đại Chốt 8/10');
select is((select count(*) filter (where outcome = 'CHOT') || '/' || count(*) from tcl where class_id = pg_temp.id('LH')), '7/10',
          'Theo lớp: lớp Hình Chốt 7/10 (em bỏ Hình là Mất ở lớp Hình)');

-- Tốc độ (Chat 19:38): truyền cơ sở thật thì kết quả như tính cả hệ thống rồi lọc theo cơ sở của lớp.
select set_eq($$select * from app.bckd_e_ticket_classes(array[pg_temp.id('X')])$$,
              $$select * from app.bckd_e_ticket_classes(null) where branch_id = pg_temp.id('X')$$,
              'Theo lớp, lọc cơ sở: như tính cả hệ thống rồi lọc');

-- Sinh phiếu theo em: s20 học Đại, Hình (mỗi lớp một ghi danh, 0 giờ còn) và Văn.
set local session_replication_role = replica;
insert into app.enrollment (id, code, student_id, parent_id, branch_id, status_code)
select gen_random_uuid(), 'GD963-' || c.key, pg_temp.id('s20'), pg_temp.id('p'), pg_temp.id('X'), 'DANG_HOC' from k c where c.key in ('LD', 'LH', 'LV');
insert into app.enrollment_class (enrollment_id, class_id, branch_id, start_date)
select e.id, pg_temp.id(substr(e.code, 7)), pg_temp.id('X'), pg_temp.t() - 30 from app.enrollment e where e.code like 'GD963-%';
set local session_replication_role = origin;
update app.setting_def set value = 'true' where key = 'upsale_auto_generate_enabled';
select ok((app.generate_upsale_tickets() ->> 'created')::int >= 2, 'Tự sinh chạy được');
select is((select count(*)::int from app.upsale_ticket where student_id = pg_temp.id('s20') and unit_code = 'TOAN_CHUNG'), 1,
          'Q-133: em học Đại và Hình chỉ có MỘT phiếu Toán');
select is((select string_agg(c.code, ',' order by c.code) from app.upsale_ticket t join app.upsale_ticket_class tc on tc.ticket_id = t.id
             join app.class c on c.id = tc.class_id where t.student_id = pg_temp.id('s20') and t.unit_code = 'TOAN_CHUNG'),
          'L963-D,L963-H', 'Phiếu Toán liệt kê từng lớp');
select is((select count(*)::int from app.upsale_ticket where student_id = pg_temp.id('s20') and unit_code = 'LOP' and class_id = pg_temp.id('LV')), 1,
          'Môn khác giữ phiếu theo (em, lớp)');
select is((select count(*)::int from app.upsale_ticket where student_id = pg_temp.id('s20') and unit_code = 'LOP' and class_id in (pg_temp.id('LD'), pg_temp.id('LH'))), 0,
          'Không sinh phiếu theo lớp cho lớp Toán chung');
select is((select branch_id from app.upsale_ticket where student_id = pg_temp.id('s20') and unit_code = 'TOAN_CHUNG'), pg_temp.id('X'),
          'Phiếu thuộc cơ sở tiếp nhận học sinh');
select app.generate_upsale_tickets();
select is((select count(*)::int from app.upsale_ticket where student_id = pg_temp.id('s20') and unit_code = 'TOAN_CHUNG'), 1, 'Chạy lại không sinh trùng');
select is(pg_temp.err($$insert into app.upsale_ticket (code, branch_id, student_id, parent_id, class_id, unit_code, origin_code)
                         values ('TT963X', pg_temp.id('X'), pg_temp.id('s20'), pg_temp.id('p'), pg_temp.id('LH'), 'TOAN_CHUNG', 'TAY')$$),
          '23505', 'Chặn: em đã có phiếu Toán mở thì không có phiếu Toán mở thứ hai');

-- Tạo tay: lớp Toán chung đi đường theo em; đã có phiếu mở thì báo lỗi.
insert into auth.users (id, aud, role, email) values (pg_temp.id('admin'), 'authenticated', 'authenticated', 'admin@tt963.hoamatoan.invalid');
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
values (pg_temp.id('admin'), 'Giả admin', 'admin@tt963.hoamatoan.invalid', pg_temp.id('X'), false);
insert into app.user_role (user_id, role_code) values (pg_temp.id('admin'), 'ADMIN');
set local role authenticated;
select pg_temp.claims(pg_temp.id('admin'), 'aal2');
select is(pg_temp.err($$select app.create_upsale_ticket(pg_temp.id('s20'), pg_temp.id('LD'))$$), 'HMT_DA_CO_PHIEU_TAI_TUC',
          'Chặn tạo tay: em đã có phiếu Toán đang mở');
reset role;
update app.upsale_ticket set stage_code = 'L5', lost_reason_code = 'HOC_PHI', closed_at = now()
 where student_id = pg_temp.id('s20') and unit_code = 'TOAN_CHUNG';
set local role authenticated;
select pg_temp.claims(pg_temp.id('admin'), 'aal2');
select ok((app.create_upsale_ticket(pg_temp.id('s20'), pg_temp.id('LH')) ->> 'id') is not null, 'Đúng: tạo tay phiếu Toán theo em');
reset role;
select is((select count(*)::int from app.upsale_ticket t join app.upsale_ticket_class tc on tc.ticket_id = t.id
            where t.student_id = pg_temp.id('s20') and t.unit_code = 'TOAN_CHUNG' and t.origin_code = 'TAY'), 2,
          'Phiếu tạo tay gồm mọi lớp Toán chung em đang học');
select ok(not has_function_privilege('authenticated', 'app.upsale_math_generate()', 'execute'), 'Chặn: người dùng không gọi thẳng hàm sinh phiếu Toán');

-- Ca chéo cơ sở (Tester 19:42): em hồ sơ ở X, lớp Toán chung ở cơ sở Y, ghi danh ở Y, sắp hết giờ, chưa có phiếu: đếm vào X.
reset role;
set local session_replication_role = replica;
insert into k (key) values ('Y'), ('LY'), ('s30');
insert into app.branch (id, code, name, sort_order, is_office) values (pg_temp.id('Y'), 'CS9632', 'Cơ sở Y963', 97, false);
insert into app.class (id, code, branch_id, year_code, subject_code, grade_code, class_type_code, level_code, status_code,
                       max_students, start_date, total_sessions, is_demo)
values (pg_temp.id('LY'), 'L963-Y', pg_temp.id('Y'), '2627', 'DAI', 'K08', 'CB', 'S', 'DA_DUYET', 20, pg_temp.t() - 200, 40, false);
insert into app.student (id, code, parent_id, full_name, birth_year, branch_id)
values (pg_temp.id('s30'), 'HS96330', pg_temp.id('p'), 'Em s30', 2013, pg_temp.id('X'));
insert into app.enrollment (id, code, student_id, parent_id, branch_id, status_code)
values (gen_random_uuid(), 'GD963-Y30', pg_temp.id('s30'), pg_temp.id('p'), pg_temp.id('Y'), 'DANG_HOC');
insert into app.enrollment_class (enrollment_id, class_id, branch_id, start_date)
select e.id, pg_temp.id('LY'), pg_temp.id('Y'), pg_temp.t() - 30 from app.enrollment e where e.code = 'GD963-Y30';
insert into app.hour_ledger (enrollment_id, branch_id, entry_type, hours)
select e.id, pg_temp.id('Y'), 'CAP_MUA', 1.5 from app.enrollment e where e.code = 'GD963-Y30';
insert into app.class_session (class_id, branch_id, session_date, start_time, end_time)
select pg_temp.id('LY'), pg_temp.id('Y'), pg_temp.t() + n, '18:00', '19:30' from generate_series(1, 3) n;
set local session_replication_role = origin;
select ok((select no_ticket from app.bckd_e_due(array[pg_temp.id('X')], date_trunc('month', pg_temp.t() + 1)::date) where branch_id = pg_temp.id('X')) >= 1,
          'Ca chéo cơ sở: em hồ sơ X học lớp Toán ở Y, chưa có phiếu, đếm vào đến hạn của X');
select is((select no_ticket from app.bckd_e_due(array[pg_temp.id('Y')], date_trunc('month', pg_temp.t() + 1)::date) where branch_id = pg_temp.id('Y')), null,
          'Ca chéo cơ sở: không đếm vào cơ sở của lớp (Y)');
select set_eq($$select * from app.bckd_e_due(array[pg_temp.id('X')], date_trunc('month', pg_temp.t() + 1)::date) where branch_id = pg_temp.id('X')$$,
              $$select * from app.bckd_e_due(null, date_trunc('month', pg_temp.t() + 1)::date) where branch_id = pg_temp.id('X')$$,
              'Ca chéo cơ sở: lọc cơ sở như tính cả hệ thống');

-- Tốc độ (Chat 19:38): đến hạn theo cơ sở như tính cả hệ thống rồi lấy dòng của cơ sở đó.
select set_eq($$select * from app.bckd_e_due(array[pg_temp.id('X')], date_trunc('month', pg_temp.t())::date) where branch_id = pg_temp.id('X')$$,
              $$select * from app.bckd_e_due(null, date_trunc('month', pg_temp.t())::date) where branch_id = pg_temp.id('X')$$,
              'Đến hạn, lọc cơ sở: như tính cả hệ thống');

select * from finish();
rollback;
