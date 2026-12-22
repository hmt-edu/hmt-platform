-- Mig 981 (Soi UX Khách hàng dòng 6, 11): kết quả «bắt buộc hẹn lại»; ô đếm Cơ hội và Điểm gần nhất (gồm phiếu test) trên hồ sơ học sinh. Mỗi luật có ca đúng và ca bị chặn.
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
-- Lấy câu lỗi tiếng Việt (MESSAGE) của một lệnh.
create function pg_temp.msg(p_sql text) returns text language plpgsql as $$
begin
  execute p_sql;
  return null;
exception when others then
  return sqlerrm;
end $$;
create function pg_temp.claims(p_user uuid, p_aal text) returns void language plpgsql security definer as $$
declare v_result jsonb;
begin
  v_result := app.custom_access_token_hook(jsonb_build_object('user_id', p_user,
                'claims', jsonb_build_object('sub', p_user, 'role', 'authenticated', 'aal', p_aal)));
  perform set_config('request.jwt.claims', (v_result -> 'claims')::text, true);
end $$;
-- Chạy một câu lệnh với quyền chủ DB (dựng dữ liệu thử khi đang đóng vai người dùng).
create function pg_temp.sudo(p_sql text) returns void language plpgsql security definer as $$
begin execute p_sql; end $$;
create function pg_temp.uid(p_key text) returns uuid language plpgsql stable as $$ begin return (select id from pg_temp.u where key = p_key); end $$;
create function pg_temp.lead_data(p_phone text, p_extra jsonb default '{}'::jsonb) returns jsonb language sql as $$
  select jsonb_build_object('parent_name', 'Chị Thử Một', 'parent_phone', p_phone, 'student_name', 'Em Thử',
                            'source_type_code', 'MARKETING', 'source_code', 'FACEBOOK_ADS',
                            'channel_code', 'FACEBOOK_ADS_LEAD_FORM') || p_extra;
$$;
grant execute on all functions in schema pg_temp to public;

-- ---------- Người dùng giả ----------
create temp table u (key text primary key, id uuid not null default gen_random_uuid());
insert into u (key) values ('admin'), ('bm1'), ('sales1'), ('sales1b'), ('sales5'), ('cskh1'), ('teacher1'), ('teacher5'), ('hs');
grant select on u to authenticated;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@k981.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, student_code, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@k981.hoamatoan.invalid', (select id from app.branch where code = v.cs),
       case when u.key = 'hs' then 'HS999981' end, false
  from u join (values ('admin', 'CS1'), ('bm1', 'CS1'), ('sales1', 'CS1'), ('sales1b', 'CS1'), ('sales5', 'CS5'),
                      ('cskh1', 'CS1'), ('teacher5', 'CS5'), ('hs', 'CS5')) as v (key, cs) on v.key = u.key;
insert into app.user_role (user_id, role_code)
select u.id, v.role from u join (values ('admin', 'ADMIN'), ('bm1', 'BRANCH_MANAGER'), ('sales1', 'SALES'), ('sales1b', 'SALES'),
  ('sales5', 'SALES'), ('cskh1', 'CSKH'), ('teacher5', 'TEACHER'), ('hs', 'STUDENT')) as v (key, role) on v.key = u.key;
-- Chỉ bộ giả này có ADMIN (tài khoản giả khác trong DB local không ảnh hưởng bài).
update app.user_role set is_active = false where role_code = 'ADMIN' and is_active and user_id not in (select id from u);




-- ---------- Hồ sơ giả ----------
insert into app.parent (code, full_name, phone, branch_id)
values ('PHD9811', 'Phụ huynh Giả Liên Hệ', '0991298101', (select id from app.branch where code = 'CS1')),
       ('PHD9812', 'Phụ huynh Giả Đã Gộp', '0991298102', (select id from app.branch where code = 'CS1'));
update app.parent set record_status = 'DA_GOP', merged_into_id = (select id from app.parent where code = 'PHD9811') where code = 'PHD9812';
insert into app.student (code, full_name, birth_year, parent_id, branch_id)
values ('HSD9811', 'Học sinh Giả Liên Hệ', 2012, (select id from app.parent where code = 'PHD9811'), (select id from app.branch where code = 'CS1'));
create temp table ids as
  select (select id from app.parent where code = 'PHD9811') as p, (select id from app.parent where code = 'PHD9812') as gop,
         (select id from app.student where code = 'HSD9811') as s;
grant select on ids to authenticated;

-- Cơ hội giả gắn em (dựng bằng quyền chủ: tạo lead → cơ hội → gắn em vào prospect_student của cơ hội), phiếu test có điểm.
set local role authenticated;
select pg_temp.claims(pg_temp.uid('sales1'), 'aal1');
select app.create_lead(pg_temp.lead_data('0991298105', '{"parent_name": "Chị Cơ Hội 981", "student_name": "Học sinh Giả Liên Hệ", "student_birth_year": 2012}'));
reset role;
update app.lead set stage_code = 'C4', substage_code = 'C4C' where parent_phone = '0991298105';
set local role authenticated;
select pg_temp.claims(pg_temp.uid('sales1'), 'aal1');
select app.create_opportunity((select id from app.lead where parent_phone = '0991298105'));
select app.change_opportunity_stage((select o.id from app.opportunity o join app.lead l on l.id = o.lead_id where l.parent_phone = '0991298105'), 'L5');
select app.create_student_test((select o.id from app.opportunity o join app.lead l on l.id = o.lead_id where l.parent_phone = '0991298105'),
  jsonb_build_object('subject_code', 'TOAN', 'grade_code', (select code from app.catalog_item where catalog_code = 'GRADE' order by sort_order limit 1),
                     'mode_code', 'OFFLINE', 'level_code', 'CO_BAN', 'scheduled_at', now() + interval '1 day'));
reset role;
update app.prospect_student set student_id = (select s from ids)
 where opportunity_id = (select o.id from app.opportunity o join app.lead l on l.id = o.lead_id where l.parent_phone = '0991298105');
update app.student_test set student_id = (select s from ids), score = 7.5, scheduled_at = now() - interval '1 day'
 where opportunity_id = (select o.id from app.opportunity o join app.lead l on l.id = o.lead_id where l.parent_phone = '0991298105');

-- ================= KH dòng 6: kết quả bắt buộc hẹn lại =================
select is((select (extra ->> 'requires_next')::boolean from app.catalog_item where catalog_code = 'CONTACT_RESULT' and code = 'HEN_GOI_LAI'),
          true, 'Danh mục: «Hẹn gọi lại» bật sẵn cờ bắt buộc hẹn lại');
set local role authenticated;
select pg_temp.claims(pg_temp.uid('cskh1'), 'aal1');
select is(pg_temp.err($$select app.log_contact('PARENT', (select p from ids), 'GOI_DIEN', 'HEN_GOI_LAI', 'Hẹn lại không ngày giả')$$),
          'HMT_CAN_HEN_LAN_SAU', 'Chặn: «Hẹn gọi lại» mà không có giờ hẹn lần sau');
select is((select count(*)::int from app.note where body = 'Hẹn lại không ngày giả'), 0, 'Lần bị chặn không ghi liên hệ');
select is(pg_temp.err($$select app.log_contact('PARENT', (select p from ids), 'GOI_DIEN', 'HEN_GOI_LAI', 'Hẹn lại có ngày giả', now() + interval '2 days')$$),
          null, 'Đúng: «Hẹn gọi lại» kèm giờ hẹn lần sau');
select is((select count(*)::int from app.appointment where parent_id = (select p from ids) and title = 'Liên hệ lại'), 1,
          'Có giờ hẹn thì tự tạo lịch hẹn gắn hồ sơ (R-CRM-42)');
select is(pg_temp.err($$select app.log_contact('PARENT', (select p from ids), 'GOI_DIEN', 'NGHE_MAY', 'Nghe máy giả')$$),
          null, 'Kết quả không có cờ: hẹn lần sau vẫn không bắt buộc');

-- ================= KH dòng 11: ô đếm Cơ hội, Điểm gần nhất =================
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');
select is((app.get_student_record((select s from ids)) -> 'counts' ->> 'opportunities')::int, 1, 'Hồ sơ học sinh đếm cơ hội gắn em');
select is(app.get_student_record((select s from ids)) ->> 'last_opportunity_id',
          (select ps.opportunity_id::text from app.prospect_student ps where ps.student_id = (select s from ids) and ps.opportunity_id is not null limit 1), 'Trả id cơ hội gần nhất để ô đếm mở thẳng');
-- student_summary_base là hàm nội bộ của tóm tắt hồ sơ: gọi bằng quyền chủ, vẫn mang danh tính Admin.
reset role;
select is(app.student_summary_base((select s from ids)) -> 'last_score' ->> 'source', 'TEST', 'Điểm gần nhất lấy cả điểm phiếu test, nguồn TEST');
select is((app.student_summary_base((select s from ids)) -> 'last_score' ->> 'score')::numeric, 7.5, 'Điểm phiếu test 7,5');
set local role authenticated;
select pg_temp.claims(pg_temp.uid('teacher5'), 'aal1');
select is(pg_temp.err($$select app.get_student_record((select s from ids))$$), 'HMT_KHONG_CO_QUYEN', 'Chặn: giáo viên cơ sở khác không xem hồ sơ');

select * from finish();
rollback;
