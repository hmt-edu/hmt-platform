begin;
-- Migration 779: app.complete_student_test chỉ còn đòi điểm (anh Trường 01/12); giáo viên chấm, nhận xét để trống vẫn Hoàn thành được.
-- Luật R-CRM-11 (người nhập khác giáo viên chấm ghi "nhập thay"), R-CRM-13 (Hoàn thành thì cơ hội lên L6B). Dữ liệu giả.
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
grant execute on all functions in schema pg_temp to public;

create temp table u (key text primary key, id uuid not null default gen_random_uuid());
insert into u (key) values ('admin'), ('sales1'), ('ke1');
grant select on u to authenticated;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@m779.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@m779.hoamatoan.invalid', (select id from app.branch where code = 'CS1'), false from u;
insert into app.user_role (user_id, role_code)
select u.id, v.role from u join (values ('admin', 'ADMIN'), ('sales1', 'SALES'), ('ke1', 'ACCOUNTANT')) as v (key, role) on v.key = u.key;
update app.user_role set is_active = false where role_code = 'ADMIN' and is_active and user_id not in (select id from u);

-- ================= Dựng: lead → cơ hội L5 → phiếu Chờ giáo viên chấm, chưa có giáo viên chấm =================
set local role authenticated;
select pg_temp.claims(pg_temp.uid('sales1'), 'aal1');
select app.create_lead(jsonb_build_object('parent_name', 'Chị Thử Điểm', 'parent_phone', '0900779001', 'student_name', 'Em Học Toán',
  'student_birth_year', 2014, 'source_type_code', 'MARKETING', 'source_code', 'FACEBOOK_ADS', 'channel_code', 'FACEBOOK_ADS_LEAD_FORM'));
select pg_temp.sudo($$create temp table ids as select id from app.lead where parent_phone = '0900779001'$$);
select pg_temp.sudo($$grant select on ids to authenticated$$);
select pg_temp.sudo($$update app.lead set stage_code = 'C4', substage_code = 'C4C' where id = (select id from ids)$$);
select app.create_opportunity((select id from ids));
select pg_temp.sudo($$create temp table co as select id from app.opportunity where lead_id = (select id from ids)$$);
select pg_temp.sudo($$grant select on co to authenticated$$);
select app.change_opportunity_stage((select id from co), 'L5');
select app.create_student_test((select id from co), jsonb_build_object('subject_code', 'TOAN',
  'grade_code', (select code from app.catalog_item where catalog_code = 'GRADE' order by sort_order limit 1),
  'mode_code', 'OFFLINE', 'level_code', 'CO_BAN', 'exam_name', 'Toán cơ bản', 'scheduled_at', now() + interval '3 days'));
select pg_temp.sudo($$create temp table pkt as select id from app.student_test where opportunity_id = (select id from co)$$);
select pg_temp.sudo($$grant select on pkt to authenticated$$);
select app.start_student_test((select id from pkt));
select app.submit_student_test((select id from pkt));

-- ================= Thiếu điểm vẫn bị chặn =================
select is(pg_temp.err($$select app.complete_student_test((select id from pkt))$$), 'HMT_THIEU_KET_QUA', 'Chưa nhập gì: bị chặn');
select app.enter_test_result((select id from pkt), null, 'Có nhận xét nhưng chưa có điểm');
select is(pg_temp.err($$select app.complete_student_test((select id from pkt))$$), 'HMT_THIEU_KET_QUA', 'Có nhận xét, thiếu điểm: vẫn bị chặn');

-- ================= Chỉ có điểm =================
select app.enter_test_result((select id from pkt), 8, null);
select pg_temp.claims(pg_temp.uid('ke1'), 'aal1');
select is(pg_temp.err($$select app.complete_student_test((select id from pkt))$$), 'HMT_KHONG_CO_QUYEN',
          'Vai không có quyền Sửa phiếu (kế toán) vẫn bị chặn');
select pg_temp.claims(pg_temp.uid('sales1'), 'aal1');
select is(pg_temp.err($$select app.complete_student_test((select id from pkt))$$), null,
          'Có điểm, không giáo viên chấm, không nhận xét: Hoàn thành được');

reset role;
select is((select array[status_code, score::text, (grader_id is null)::text, (result_note is null)::text] from app.student_test
            where id = (select id from pkt)), array['COMPLETED', '8.0', 'true', 'true'], 'Phiếu Hoàn thành, hai ô vẫn trống');
select is((select array[result_on_behalf::text, result_entered_by::text] from app.student_test where id = (select id from pkt)),
          array['true', pg_temp.uid('sales1')::text], 'R-CRM-11: người nhập khác giáo viên chấm thì ghi "nhập thay"');
select is((select array[stage_code, substage_code] from app.opportunity where id = (select id from co)), array['L6', 'L6B'],
          'R-CRM-13: cơ hội chuyển L6B');
set local role authenticated;
select pg_temp.claims(pg_temp.uid('sales1'), 'aal1');
select ok((select count(*) > 0 from app.record_history('STUDENT_TEST', (select id from pkt)) h where h.changes::text like '%result_on_behalf%'),
          'Lịch sử của phiếu có dòng "nhập thay"');

select * from finish();
rollback;
