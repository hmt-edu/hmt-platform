begin;
-- Migration 777 (A-30-144): app.get_opportunity trả thêm parent_email; danh sách em trả thêm khoá grade (khối ở hồ sơ học sinh).
-- Luật R-GV-13: giáo viên không được thấy thông tin phụ huynh. Email đi cùng cửa quyền Cơ hội · Xem. Dữ liệu giả, email @example.invalid.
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
create function pg_temp.uid(p_key text) returns uuid language plpgsql stable as $$ begin return (select id from pg_temp.u where key = p_key); end $$;
-- Số hồ sơ phụ huynh có email thử mà người đang đóng vai đọc THẲNG được từ bảng (bị chặn quyền thì tính 0).
create function pg_temp.doc_thang() returns integer language plpgsql as $$
begin
  return (select count(*) from app.parent where email = 'ph777@example.invalid');
exception when insufficient_privilege then
  return 0;
end $$;
grant execute on all functions in schema pg_temp to public;

create temp table u (key text primary key, id uuid not null default gen_random_uuid());
insert into u (key) values ('admin'), ('sales1'), ('sales5'), ('cskh1'), ('teacher1'), ('ta1'), ('ke1'), ('hs'), ('ph');
grant select on u to authenticated;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@m777.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@m777.hoamatoan.invalid', (select id from app.branch where code = v.cs), false
  from u join (values ('admin', 'CS1'), ('sales1', 'CS1'), ('sales5', 'CS5'), ('cskh1', 'CS1'), ('teacher1', 'CS1'), ('ta1', 'CS1'), ('ke1', 'CS1'),
    ('hs', 'CS1'), ('ph', 'CS1')) as v (key, cs) on v.key = u.key;
insert into app.user_role (user_id, role_code)
select u.id, v.role from u join (values ('admin', 'ADMIN'), ('sales1', 'SALES'), ('sales5', 'SALES'), ('cskh1', 'CSKH'), ('teacher1', 'TEACHER'),
  ('ta1', 'TA'), ('ke1', 'ACCOUNTANT'), ('hs', 'STUDENT'), ('ph', 'PARENT')) as v (key, role) on v.key = u.key;
update app.user_role set is_active = false where role_code = 'ADMIN' and is_active and user_id not in (select id from u);

-- ================= Dựng: lead → cơ hội L5 → phiếu kiểm tra (em đầu gắn hồ sơ học sinh), thêm một em chưa có hồ sơ =================
set local role authenticated;
select pg_temp.claims(pg_temp.uid('sales1'), 'aal1');
select app.create_lead(jsonb_build_object('parent_name', 'Chị Thử Email', 'parent_phone', '0900777001', 'student_name', 'Em Khối Chín',
  'student_birth_year', 2012, 'source_type_code', 'MARKETING', 'source_code', 'FACEBOOK_ADS', 'channel_code', 'FACEBOOK_ADS_LEAD_FORM'));
select pg_temp.sudo($$create temp table ids as select id from app.lead where parent_phone = '0900777001'$$);
select pg_temp.sudo($$grant select on ids to authenticated$$);
select pg_temp.sudo($$update app.lead set stage_code = 'C4', substage_code = 'C4C' where id = (select id from ids)$$);
select app.create_opportunity((select id from ids));
select pg_temp.sudo($$create temp table co as select id, parent_id from app.opportunity where lead_id = (select id from ids)$$);
select pg_temp.sudo($$grant select on co to authenticated$$);

select ok(app.get_opportunity((select id from co)) ? 'parent_email', 'Có khoá parent_email kể cả khi phụ huynh chưa có email');
select is(app.get_opportunity((select id from co)) ->> 'parent_email', null, 'Phụ huynh chưa có email thì để trống');
select ok(app.get_opportunity((select id from co)) -> 'students' -> 0 ? 'grade', 'Mỗi em có khoá grade');
select is(app.get_opportunity((select id from co)) -> 'students' -> 0 ->> 'grade', null, 'Em chưa gắn hồ sơ học sinh: khối để trống');

select app.change_opportunity_stage((select id from co), 'L5');
select app.create_student_test((select id from co), jsonb_build_object('subject_code', 'TOAN',
  'grade_code', (select code from app.catalog_item where catalog_code = 'GRADE' order by sort_order limit 1),
  'mode_code', 'OFFLINE', 'level_code', 'CO_BAN', 'exam_name', 'Toán cơ bản', 'scheduled_at', now() + interval '3 days'));

-- Mig 950: khối tính từ năm sinh; cho hồ sơ năm sinh ngoài khối 1..12 để thấy «Khối đang học» không lấy «Khối test».
select pg_temp.sudo($$update app.student set birth_year = 1990 where id = (select student_id from app.prospect_student
  where opportunity_id = (select id from co) and position = 1)$$);
select is(app.get_opportunity((select id from co)) -> 'students' -> 0 ->> 'grade', null,
          '«Khối đang học» không lấy «Khối test»: đã có phiếu nhưng hồ sơ chưa ghi khối thì vẫn trống');

select pg_temp.sudo($$update app.student set birth_year = app.student_birth_year_for_grade(9::smallint, branch_id) where id = (select student_id from app.prospect_student
  where opportunity_id = (select id from co) and position = 1)$$);
select pg_temp.sudo($$update app.parent set email = 'ph777@example.invalid' where id = (select parent_id from co)$$);
select app.add_prospect_student('OPPORTUNITY', (select id from co), '{"full_name": "Em Chưa Hồ Sơ", "birth_year": 2014}');

-- ================= Vai có Cơ hội · Xem ở cơ sở của cơ hội =================
select is(app.get_opportunity((select id from co)) ->> 'parent_email', 'ph777@example.invalid', 'Tuyển sinh cùng cơ sở thấy email phụ huynh');
select is(app.get_opportunity((select id from co)) -> 'students' -> 0 ->> 'grade', '9', 'Khối lấy từ hồ sơ học sinh');
select is(app.get_opportunity((select id from co)) -> 'students' -> 1 ->> 'grade', null, 'Em chưa có hồ sơ không lấy khối của em khác');
select ok(app.get_opportunity((select id from co)) -> 'students' -> 0
            ?& array['id', 'position', 'student_id', 'student_code', 'full_name', 'birth_date', 'birth_year', 'school', 'self_rating', 'goal'],
          'Các khoá cũ của danh sách em còn đủ');
select ok(app.get_lead((select id from ids)) -> 'students' -> 0 ? 'grade', 'get_lead dùng chung danh sách em nên cũng có khoá grade');
select ok(not (app.get_lead((select id from ids)) ? 'parent_email'), 'get_lead không thêm khoá parent_email');
select pg_temp.claims(pg_temp.uid('cskh1'), 'aal1');
select is(app.get_opportunity((select id from co)) ->> 'parent_email', 'ph777@example.invalid', 'CSKH cùng cơ sở thấy email phụ huynh');
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');
select is(app.get_opportunity((select id from co)) ->> 'parent_email', 'ph777@example.invalid', 'Quản trị thấy email phụ huynh');

-- ================= Ngoài phạm vi: không gọi được hàm, nên không thấy email =================
select pg_temp.claims(pg_temp.uid('sales5'), 'aal1');
select is(pg_temp.err($$select app.get_opportunity((select id from co))$$), 'HMT_KHONG_CO_QUYEN', 'Tuyển sinh cơ sở khác bị chặn');
select pg_temp.claims(pg_temp.uid('teacher1'), 'aal1');
select is(pg_temp.err($$select app.get_opportunity((select id from co))$$), 'HMT_KHONG_CO_QUYEN', 'R-GV-13: giáo viên cùng cơ sở không đọc được cơ hội');
select is(pg_temp.doc_thang(), 0, 'R-GV-13: giáo viên đọc thẳng bảng phụ huynh không ra email');
select is(pg_temp.err($$select app.prospect_students_json(null, (select id from co))$$), '42501', 'Giáo viên gọi thẳng hàm danh sách em bị chặn');
select pg_temp.claims(pg_temp.uid('ta1'), 'aal1');
select is(pg_temp.err($$select app.get_opportunity((select id from co))$$), 'HMT_KHONG_CO_QUYEN', 'R-GV-13: trợ giảng không đọc được cơ hội');
select is(pg_temp.doc_thang(), 0, 'R-GV-13: trợ giảng đọc thẳng bảng phụ huynh không ra email');
select pg_temp.claims(pg_temp.uid('ke1'), 'aal2');
select is(pg_temp.err($$select app.get_opportunity((select id from co))$$), 'HMT_KHONG_CO_QUYEN', 'Kế toán (không có Cơ hội · Xem) bị chặn');
select pg_temp.claims(pg_temp.uid('hs'), 'aal1');
select is(pg_temp.err($$select app.get_opportunity((select id from co))$$), 'HMT_KHONG_CO_QUYEN', 'Học sinh bị chặn');
select is(pg_temp.doc_thang(), 0, 'Học sinh đọc thẳng bảng phụ huynh không ra email thử');
select pg_temp.claims(pg_temp.uid('ph'), 'aal1');
select is(pg_temp.err($$select app.get_opportunity((select id from co))$$), 'HMT_KHONG_CO_QUYEN', 'Phụ huynh bị chặn');

select * from finish();
rollback;
