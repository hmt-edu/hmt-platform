-- Mig 967 (Q-133 phần b): dòng gói kèm riêng không chốt Toán lớp chung; chuyên cần gộp; cột Lớp hai mã; bảng Các lớp; đơn từ phiếu chặn
-- lớp ngoài phiếu; đối chiếu theo em. Dữ liệu giả.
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
insert into k (key) values ('X'), ('p'), ('LD'), ('LH'), ('LV'), ('s1'), ('s2'), ('t1'), ('t2'), ('admin'), ('ss1'), ('ss2');
create function pg_temp.id(p_key text) returns uuid language sql stable as $$ select id from pg_temp.k where key = p_key $$;
create function pg_temp.t() returns date language sql stable as $$ select (now() at time zone 'Asia/Ho_Chi_Minh')::date $$;
grant execute on all functions in schema pg_temp to public;
grant select on k to authenticated;

set local session_replication_role = replica;
insert into app.branch (id, code, name, sort_order, is_office) values (pg_temp.id('X'), 'CS9671', 'Cơ sở X967', 96, false);
insert into app.feature_flag (module_code, branch_id, enabled) values ('BAN_HANG', pg_temp.id('X'), true);
insert into app.parent (id, code, full_name, phone, branch_id) values (pg_temp.id('p'), 'PH967', 'Phụ huynh giả', '0900000967', pg_temp.id('X'));
insert into app.class (id, code, branch_id, year_code, subject_code, grade_code, class_type_code, level_code, status_code,
                       max_students, start_date, total_sessions, is_demo)
values
  (pg_temp.id('LD'), 'L967-D', pg_temp.id('X'), '2627', 'DAI', 'K08', 'CB', 'S', 'DA_DUYET', 20, pg_temp.t() - 200, 40, false),
  (pg_temp.id('LH'), 'L967-H', pg_temp.id('X'), '2627', 'HINH', 'K08', 'CB', 'S', 'DA_DUYET', 20, pg_temp.t() - 200, 40, false),
  (pg_temp.id('LV'), 'L967-V', pg_temp.id('X'), '2627', 'VAN', 'K08', 'CB', 'S', 'DA_DUYET', 20, pg_temp.t() - 200, 40, false);
insert into app.student (id, code, parent_id, full_name, birth_year, branch_id)
select id, 'HS967' || substr(key, 2), pg_temp.id('p'), 'Em ' || key, 2013, pg_temp.id('X') from k where key in ('s1', 's2');
-- t1: phiếu Toán L8 của s1, đơn chỉ có dòng gói Kèm riêng môn Toán, không gắn lớp. t2: phiếu Toán L1 của s2.
insert into app.upsale_ticket (id, code, branch_id, student_id, parent_id, class_id, unit_code, stage_code, origin_code, expected_end_date, closed_at)
values (pg_temp.id('t1'), 'TT9671', pg_temp.id('X'), pg_temp.id('s1'), pg_temp.id('p'), pg_temp.id('LD'), 'TOAN_CHUNG', 'L8', 'HE_THONG', pg_temp.t(), now()),
       (pg_temp.id('t2'), 'TT9672', pg_temp.id('X'), pg_temp.id('s2'), pg_temp.id('p'), pg_temp.id('LD'), 'TOAN_CHUNG', 'L8', 'HE_THONG', pg_temp.t(), null);
insert into app.upsale_ticket_class (ticket_id, branch_id, class_id, hours_left, expected_end_date)
select t.id, pg_temp.id('X'), c.id, 3, pg_temp.t() from k t, k c where t.key in ('t1', 't2') and c.key in ('LD', 'LH');
insert into app.sales_order (id, code, branch_id, parent_id, priced_on, status_code, renewal_ticket_id, total_amount)
values (pg_temp.id('t1'), 'DH9671', pg_temp.id('X'), pg_temp.id('p'), pg_temp.t(), 'DA_DUYET', pg_temp.id('t1'), 1000000);
insert into app.sales_order_line (order_id, branch_id, line_no, student_id, package_code, package_name, package_type_code, quantity, unit_code,
                                  unit_price, gross_amount, line_total, subject_code, opening_amount)
values (pg_temp.id('t1'), pg_temp.id('X'), 1, pg_temp.id('s1'), 'GOI', 'Gói giả', 'KR', 1, 'GIO', 0, 0, 0, 'TOAN', 0);
-- Chuyên cần s2: Đại có mặt 1 buổi, Hình vắng 1 buổi → gộp 50%.
insert into app.class_session (id, class_id, branch_id, session_date, start_time, end_time, status_code)
values (pg_temp.id('ss1'), pg_temp.id('LD'), pg_temp.id('X'), pg_temp.t() - 3, '18:00', '19:30', 'DONE'),
       (pg_temp.id('ss2'), pg_temp.id('LH'), pg_temp.id('X'), pg_temp.t() - 2, '18:00', '19:30', 'DONE');
insert into app.session_attendance (session_id, class_id, branch_id, student_id, teacher_status_code)
values (pg_temp.id('ss1'), pg_temp.id('LD'), pg_temp.id('X'), pg_temp.id('s2'), 'CO_MAT'),
       (pg_temp.id('ss2'), pg_temp.id('LH'), pg_temp.id('X'), pg_temp.id('s2'), 'VANG_KHONG_PHEP');
-- s2 đang học cả hai lớp Toán của phiếu t2 (đơn từ phiếu đòi em đang học lớp của phiếu). Mỗi ghi danh chỉ một lớp đang mở
-- (chỉ mục enrollment_class_open_uq) nên hai ghi danh: Đại và Hình.
insert into app.enrollment (id, code, student_id, parent_id, branch_id, status_code)
values (gen_random_uuid(), 'GD967-2D', pg_temp.id('s2'), pg_temp.id('p'), pg_temp.id('X'), 'DANG_HOC'),
       (gen_random_uuid(), 'GD967-2H', pg_temp.id('s2'), pg_temp.id('p'), pg_temp.id('X'), 'DANG_HOC');
insert into app.enrollment_class (enrollment_id, class_id, branch_id, start_date)
select e.id, case e.code when 'GD967-2D' then pg_temp.id('LD') else pg_temp.id('LH') end, pg_temp.id('X'), pg_temp.t() - 60
  from app.enrollment e where e.code in ('GD967-2D', 'GD967-2H');
-- Buổi sắp tới (Nháp) của hai lớp Toán: đơn từ phiếu lấy ngày vào lớp là buổi sắp tới (HMT_NGAY_VAO_LOP_SAI nếu không có).
insert into app.class_session (class_id, branch_id, session_date, start_time, end_time, status_code)
select c.cid, pg_temp.id('X'), pg_temp.t() + 7, '18:00', '19:30', 'NHAP'
  from (values (pg_temp.id('LD')), (pg_temp.id('LH'))) c (cid);
set local session_replication_role = origin;

select ok(not app.upsale_has_math_line(pg_temp.id('t1')), 'Chặn: dòng gói Kèm riêng môn Toán không gắn lớp không chốt Toán lớp chung');
select is((select outcome from app.bckd_e_tickets(array[pg_temp.id('X')]) where ticket_id = pg_temp.id('t1')), 'MAT',
          'Phiếu Toán chỉ có dòng kèm riêng là Mất (không làm tỉ lệ tái tục cao giả)');
select ok(not app.upsale_class_renewed(pg_temp.id('t1'), pg_temp.id('LD')), 'Chặn: dòng kèm riêng không phủ lớp Đại lớp chung');
-- Đơn giả đã trình: trigger khoá dòng chặn sửa, nên đổi loại gói khi tắt trigger (chỉ dựng dữ liệu thử).
set local session_replication_role = replica;
update app.sales_order_line set package_type_code = 'LC' where order_id = pg_temp.id('t1');
set local session_replication_role = origin;
select ok(app.upsale_has_math_line(pg_temp.id('t1')), 'Đúng: dòng gói Lớp chung môn Toán chốt Toán lớp chung');
select ok(app.upsale_class_renewed(pg_temp.id('t1'), pg_temp.id('LH')), 'Đúng: gói Lớp chung môn Toán phủ cả lớp Hình');

select is(app.bckd_e_ticket_attend(pg_temp.id('t2'), pg_temp.id('s2'), pg_temp.id('LD'), pg_temp.t() - 30, pg_temp.t()), app.bckd_pct(1, 2),
          'Chuyên cần phiếu Toán gộp Đại + Hình (1/2), không riêng lớp đại diện');
select is(app.bckd_e_student_attend(pg_temp.id('s2'), pg_temp.id('LD'), pg_temp.t() - 30, pg_temp.t()), app.bckd_pct(1, 1),
          'Đối chứng: riêng lớp đại diện là 100%');


insert into auth.users (id, aud, role, email) values (pg_temp.id('admin'), 'authenticated', 'authenticated', 'admin@tt967.hoamatoan.invalid');
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
values (pg_temp.id('admin'), 'Giả admin', 'admin@tt967.hoamatoan.invalid', pg_temp.id('X'), false);
insert into app.user_role (user_id, role_code) values (pg_temp.id('admin'), 'ADMIN');
create temp table g (j jsonb);
grant all on g to authenticated;
set local role authenticated;
select pg_temp.claims(pg_temp.id('admin'), 'aal2');
-- Cột Lớp đọc qua upsale_row_extra (lọc can_see_branch) nên chạy khi đã có phiên Admin.
select is((select app.upsale_ticket_row(t) ->> 'class_code' from app.upsale_ticket t where t.id = pg_temp.id('t2')), 'L967-D, L967-H',
          'Cột Lớp của phiếu Toán hiện hai mã lớp');
insert into g select app.get_upsale_ticket(pg_temp.id('t2'));
select is(pg_temp.err($$select app.create_order_from_upsale_ticket(pg_temp.id('t2'),
            jsonb_build_array(jsonb_build_object('kind', 'ENROL', 'class_id', pg_temp.id('LV'))))$$),
          'HMT_LOP_KHONG_THUOC_PHIEU', 'Chặn: đơn từ phiếu Toán không nhận lớp ngoài phiếu');
reset role;
select is((select string_agg(c ->> 'code', ',' order by c ->> 'code') from g, jsonb_array_elements(j -> 'classes') c), 'L967-D,L967-H',
          'Hồ sơ phiếu có bảng Các lớp');
select is((select (c ->> 'hours_left')::numeric from g, jsonb_array_elements(j -> 'classes') c where c ->> 'code' = 'L967-H'), 3::numeric,
          'Bảng Các lớp có giờ còn từng lớp');

select * from finish();
rollback;
