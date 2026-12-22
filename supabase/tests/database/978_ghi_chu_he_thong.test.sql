-- Mig 978 (Soi UX lô C6): ghi chú do hệ thống ghi có cờ is_system; người viết thì không; người dùng không tự đặt cờ qua API. Mỗi luật có ca đúng và ca bị chặn.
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
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@ts.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, student_code, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@ts.hoamatoan.invalid', (select id from app.branch where code = v.cs),
       case when u.key = 'hs' then 'HS999999' end, false
  from u join (values ('admin', 'CS1'), ('bm1', 'CS1'), ('sales1', 'CS1'), ('sales1b', 'CS1'), ('sales5', 'CS5'),
                      ('cskh1', 'CS1'), ('teacher5', 'CS5'), ('hs', 'CS5')) as v (key, cs) on v.key = u.key;
insert into app.user_role (user_id, role_code)
select u.id, v.role from u join (values ('admin', 'ADMIN'), ('bm1', 'BRANCH_MANAGER'), ('sales1', 'SALES'), ('sales1b', 'SALES'),
  ('sales5', 'SALES'), ('cskh1', 'CSKH'), ('teacher5', 'TEACHER'), ('hs', 'STUDENT')) as v (key, role) on v.key = u.key;
-- Chỉ bộ giả này có ADMIN (tài khoản giả khác trong DB local không ảnh hưởng bài).
update app.user_role set is_active = false where role_code = 'ADMIN' and is_active and user_id not in (select id from u);



select pg_temp.sudo($$create function pg_temp.oid(p_phone text) returns uuid language sql stable security definer as 'select o.id from app.opportunity o join app.parent p on p.id = o.parent_id where p.phone = p_phone order by o.code limit 1'$$);
select pg_temp.sudo($$create function pg_temp.lid(p_phone text) returns uuid language sql stable security definer as 'select id from app.lead where parent_phone = p_phone order by code limit 1'$$);
select pg_temp.sudo($$create function pg_temp.apid(p_title text) returns uuid language sql stable security definer as 'select id from app.appointment where title = p_title'$$);
select pg_temp.sudo($$create function pg_temp.tid(p_phone text) returns uuid language sql stable security definer as 'select t.id from app.student_test t where t.opportunity_id = pg_temp.oid(p_phone) order by t.code limit 1'$$);
select pg_temp.sudo($$grant execute on function pg_temp.oid(text), pg_temp.lid(text), pg_temp.apid(text), pg_temp.tid(text) to public$$);
-- Số dòng ghi chú hệ thống chứa một đoạn chữ ở một hồ sơ.
create function pg_temp.notes(p_type text, p_id uuid, p_like text) returns integer language sql stable as $$
  select count(*)::int from app.record_notes(p_type, p_id) n where n.body like p_like $$;
grant execute on function pg_temp.notes(text, uuid, text) to public;

-- ================= Dựng dữ liệu =================
set local role authenticated;
select pg_temp.claims(pg_temp.uid('sales1'), 'aal1');
select app.create_lead(pg_temp.lead_data('0900978002', '{"parent_name": "Chị Hệ Thống", "student_name": "Em Toán", "student_birth_year": 2013}'));
select app.create_appointment(pg_temp.lid('0900978002'), 'GOI_DIEN', now() + interval '2 days', 'Hẹn 978');

-- ================= Ghi chú hệ thống có cờ =================
select is(pg_temp.err($$select app.complete_appointment(pg_temp.apid('Hẹn 978'))$$), null, 'Hoàn thành lịch hẹn: được');
select is((select bool_and(n.is_system) from app.record_notes('LEAD', pg_temp.lid('0900978002')) n where n.body like '%Hoàn thành lịch hẹn%'),
          true, 'C6: dòng «Hoàn thành lịch hẹn» do hệ thống ghi có is_system = true');
select ok(exists (select from app.record_notes('LEAD', pg_temp.lid('0900978002')) n where n.body like '%Hoàn thành lịch hẹn%' and n.author_name = 'Giả sales1'),
          'Dòng hệ thống vẫn ghi người bấm (giao diện hiện «Hệ thống · người bấm»)');

-- ================= Ghi chú người viết không có cờ =================
select app.add_note('LEAD', pg_temp.lid('0900978002'), 'Phụ huynh muốn học Toán buổi tối');
select is((select n.is_system from app.record_notes('LEAD', pg_temp.lid('0900978002')) n where n.body = 'Phụ huynh muốn học Toán buổi tối'),
          false, 'C6: ghi chú người viết có is_system = false');

-- ================= Người dùng không tự đặt cờ =================
select is(pg_temp.err(format($$select app.add_system_note('LEAD', %L, 'Giả làm hệ thống')$$, pg_temp.lid('0900978002'))),
          '42501', 'Chặn: người đăng nhập không gọi thẳng app.add_system_note qua rpc');
select is(pg_temp.err(format($$insert into app.note (entity_type, entity_id, body, is_system) values ('LEAD', %L, 'x', true)$$, pg_temp.lid('0900978002'))),
          '42501', 'Chặn: người đăng nhập không ghi thẳng bảng app.note');
select is((select count(*)::int from app.record_notes('LEAD', pg_temp.lid('0900978002')) n where n.body = 'Giả làm hệ thống'), 0, 'Lần bị chặn không ghi dòng');

-- ================= Ghi chú cũ =================
reset role;
select is((select column_default from information_schema.columns where table_schema = 'app' and table_name = 'note' and column_name = 'is_system'),
          'false', 'Dữ liệu cũ, dòng nạp: mặc định false (không đoán lại)');

select * from finish();
rollback;
