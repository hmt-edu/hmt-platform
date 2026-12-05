-- PH-01 (migration 653): trang chủ cổng Phụ huynh. Dữ liệu giả.
-- Luật: phụ huynh chỉ thấy con, việc của mình (kể cả hồ sơ cùng SĐT); nhân viên không dùng; công tắc Học tập tắt thì không hiện con.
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
create function pg_temp.claims(p_user uuid) returns void language plpgsql security definer as $$
declare v_result jsonb;
begin
  v_result := app.custom_access_token_hook(jsonb_build_object('user_id', p_user,
                'claims', jsonb_build_object('sub', p_user, 'role', 'authenticated', 'aal', 'aal1')));
  perform set_config('request.jwt.claims', (v_result -> 'claims')::text, true);
end $$;
create function pg_temp.sudo(p_sql text) returns void language plpgsql security definer as $$ begin execute p_sql; end $$;
create temp table u (key text primary key, id uuid not null default gen_random_uuid());
insert into u (key) values ('ph1'), ('ph1b'), ('ph2'), ('nv');
grant select on u to authenticated;
create function pg_temp.uid(p_key text) returns uuid language sql stable as $$ select id from u where key = p_key $$;
create function pg_temp.sid(p_code text) returns uuid language plpgsql security definer as $$ begin return (select id from app.student where code = p_code); end $$;
create temp table k (key text primary key, id uuid);
grant all on k to public;
create function pg_temp.k(p_key text) returns uuid language sql stable as $$ select id from k where key = p_key $$;
grant execute on all functions in schema pg_temp to public;

insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@f653.hoamatoan.invalid' from u;
-- PH653001 và PH653002 CÙNG SĐT (một tài khoản ph1 thấy con của cả hai); PH653003 SĐT khác (ph2); ph1b là tài khoản của PH653002.
insert into app.parent (code, full_name, phone, branch_id)
select c.code, 'Phụ huynh giả ' || c.code, c.phone, (select id from app.branch where code = 'CS1')
  from (values ('PH653001', '0900653001'), ('PH653002', '0900653001'), ('PH653003', '0900653003')) c (code, phone);
insert into app.user_account (id, display_name, login_name, branch_id, parent_code, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@f653.hoamatoan.invalid', (select id from app.branch where code = 'CS1'),
       case u.key when 'ph1' then 'PH653001' when 'ph1b' then 'PH653002' when 'ph2' then 'PH653003' end, false
  from u;
insert into app.user_role (user_id, role_code) select u.id, case when u.key = 'nv' then 'SALES' else 'PARENT' end from u;
insert into app.student (code, parent_id, full_name, birth_year, branch_id)
select c.code, (select id from app.parent where code = c.ph), c.name, 2012, (select id from app.branch where code = 'CS1')
  from (values ('HS653001', 'PH653001', 'Em 653 Một'), ('HS653002', 'PH653002', 'Em 653 Hai'), ('HS653003', 'PH653003', 'Em 653 Ba')) c (code, ph, name);
insert into app.feature_flag (module_code, branch_id, enabled)
select m, b.id, true from app.branch b, (values ('HOC_TAP'), ('AFTERSALE')) v (m) where b.code = 'CS1'
on conflict (module_code, branch_id) do update set enabled = true;

-- Ticket giả: ph1 có một đề nghị Mới (bước 1), một Đã xử lý (bước 3), một Đã đóng (không hiện); ph2 có một đề nghị Mới.
select pg_temp.sudo($$
  insert into app.ticket (code, ticket_type, branch_id, title, description, channel_code, category_code, priority_code, status_code, parent_id, student_id,
                          response_due_at, resolve_due_at)
  select c.code, 'DN', b.id, 'Giả ' || c.code, 'Nội dung', 'ZALO', 'DN_01_05', 'CAO', c.st,
         (select id from app.parent where code = c.ph), (select id from app.student where code = c.hs), now() + interval '1 day', now() + interval '2 days'
    from app.branch b, (values ('DN-F653-1', 'PH653001', 'HS653001', 'MOI'), ('DN-F653-2', 'PH653002', 'HS653002', 'DA_XU_LY'),
                               ('DN-F653-3', 'PH653001', 'HS653001', 'MOI'), ('DN-F653-9', 'PH653003', 'HS653003', 'MOI')) c (code, ph, hs, st) where b.code = 'CS1';
$$);
select pg_temp.sudo($$update app.ticket set status_code = 'DA_DONG', closed_at = now(), resolved_at = now(), resolution = 'Xong' where code = 'DN-F653-3'$$);


-- Nhận xét mới (mức chặt): em Một có 3 buổi: (a) Done, đã gửi PH → đếm; (b) Done, chưa gửi → đếm (D-1205-07); (c) chưa Done, đã gửi → không đếm.
select pg_temp.sudo($$
  insert into app.class (code, branch_id, year_code, subject_code, grade_code, class_type_code, level_code, start_date, total_sessions)
  select 'LOP653', b.id, '2627', 'TOAN', 'K08', 'CB', 'A', current_date - 30, 10 from app.branch b where b.code = 'CS1';
  insert into app.class_session (class_id, branch_id, session_no, session_date, start_time, end_time, status_code, type_code)
  select c.id, c.branch_id, v.no, current_date - v.no, '18:00', '19:30', v.st, 'CHINH' from app.class c, (values (1, 'DONE'), (2, 'DONE'), (3, 'DA_CHOT')) v (no, st) where c.code = 'LOP653';
  insert into app.session_attendance (session_id, class_id, branch_id, student_id, teacher_status_code)
  select cs.id, cs.class_id, cs.branch_id, (select id from app.student where code = 'HS653001'), 'CO_MAT' from app.class_session cs join app.class c on c.id = cs.class_id and c.code = 'LOP653';
  insert into app.session_student_review (attendance_id, session_id, branch_id, teacher_comment, parent_sent_at)
  select a.id, a.session_id, a.branch_id, 'Nhận xét giả ' || cs.session_no, case when cs.session_no in (1, 3) then now() end
    from app.session_attendance a join app.class_session cs on cs.id = a.session_id join app.class c on c.id = cs.class_id and c.code = 'LOP653';
$$);

-- ===== Phụ huynh ph1 (cùng SĐT với PH653002) =====
select pg_temp.claims(pg_temp.uid('ph1'));
set local role authenticated;
select is(jsonb_array_length(app.ph_home() -> 'children'), 2, 'PH-2, PH-01: hai hồ sơ cùng SĐT, một tài khoản thấy con của cả hai');
select is(app.ph_home() #>> '{children,0,full_name}', 'Em 653 Hai', 'PH-01: các con xếp theo tên');
select is(jsonb_array_length(app.ph_home() -> 'attention'), 2, 'PH-01: việc cần chú ý chỉ đề nghị chưa đóng của mình (đề nghị đã đóng, của nhà khác không hiện)');
select ok(not exists (select 1 from jsonb_array_elements(app.ph_home() -> 'attention') a where a ->> 'title' like '%F653-9' or a ->> 'title' like '%F653-3'), 'Luật quyền riêng: không lộ ticket nhà khác, ticket đã đóng');
select is((select min((a ->> 'step')::int) from jsonb_array_elements(app.ph_home() -> 'attention') a), 1, 'PH-01: ticket Mới ở bước 1');
select is((select max((a ->> 'step')::int) from jsonb_array_elements(app.ph_home() -> 'attention') a), 3, 'PH-01: ticket Đã xử lý ở bước 3');
select is((select (c ->> 'new_reviews')::int from jsonb_array_elements(app.ph_home() -> 'children') c where c ->> 'full_name' = 'Em 653 Một'), 2, 'PH-01, D-1205-07: nhận xét mới đếm mọi buổi Done có nội dung, không cần cờ đã gửi (buổi chưa Done không đếm)');
select is((select c #>> '{last_session,class_code}' from jsonb_array_elements(app.ph_home() -> 'children') c where c ->> 'full_name' = 'Em 653 Một'), 'LOP653', 'PH-01: buổi gần nhất là buổi Done');
select ok(not (app.ph_home() #> '{children,0}' ? 'branch_id'), 'PH-01: không lộ cột nội bộ của học sinh');
reset role;

-- ===== Phụ huynh ph2 chỉ thấy con mình =====
select pg_temp.claims(pg_temp.uid('ph2'));
set local role authenticated;
select is(jsonb_array_length(app.ph_home() -> 'children'), 1, 'Luật quyền riêng: phụ huynh khác chỉ thấy con của mình');
select is(app.ph_home() #>> '{children,0,full_name}', 'Em 653 Ba', 'Luật quyền riêng: đúng con của mình');
reset role;

-- ===== PH-01 «giờ còn» (anh chốt 06/12, C-1205-12): chỉ cộng ghi danh ĐANG HỌC của con, không cộng ghi danh đã dừng, bảo lưu, hoàn thành =====
select pg_temp.sudo($$insert into app.enrollment (code, student_id, parent_id, branch_id, subject_code, status_code)
  select v.code, st.id, st.parent_id, st.branch_id, 'TOAN', v.st
    from app.student st, (values ('GD653A', 'DANG_HOC'), ('GD653B', 'DUNG'), ('GD653C', 'BAO_LUU'), ('GD653D', 'HOAN_THANH')) v (code, st) where st.code = 'HS653003'$$);
select pg_temp.sudo($$insert into app.hour_ledger (enrollment_id, branch_id, entry_type, hours)
  select e.id, e.branch_id, 'CAP_MUA', v.h from app.enrollment e join (values ('GD653A', 10), ('GD653B', 5), ('GD653C', 7), ('GD653D', 3)) v (code, h) on v.code = e.code$$);
select pg_temp.claims(pg_temp.uid('ph2'));
set local role authenticated;
select is((app.ph_home() #>> '{children,0,hours_left}')::numeric, 10::numeric, 'PH-01 giờ còn: chỉ cộng ghi danh Đang học (10), không cộng ghi danh đã dừng, bảo lưu, hoàn thành');
select is((app.ph_hours_orders(pg_temp.sid('HS653003')) ->> 'hours_left')::numeric, 10::numeric, 'PH-03 giờ còn: cùng một nguồn với PH-01, chỉ ghi danh Đang học');
reset role;

-- ===== Công tắc Học tập tắt: không hiện con =====
select pg_temp.sudo($$update app.feature_flag set enabled = false where module_code = 'HOC_TAP' and branch_id = (select id from app.branch where code = 'CS1')$$);
select pg_temp.claims(pg_temp.uid('ph1'));
set local role authenticated;
select is(jsonb_array_length(app.ph_home() -> 'children'), 0, 'Công tắc Học tập tắt thì không hiện con');
reset role;

-- ===== Nhân viên không có gì ở cổng =====
select pg_temp.claims(pg_temp.uid('nv'));
set local role authenticated;
select is(jsonb_array_length(app.ph_home() -> 'children'), 0, 'Nhân viên gọi hàm phụ huynh: không có con');
select is(jsonb_array_length(app.ph_home() -> 'attention'), 0, 'Nhân viên gọi hàm phụ huynh: không có việc');
reset role;

select * from finish();
rollback;
