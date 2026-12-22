-- Migration 938 (lỗi CHẶN Soi UX 22/12): Hoàn tác trên toast chỉ chạy khi bản ghi còn đúng trạng thái thao tác vừa đặt. Dữ liệu giả.
begin;
create extension if not exists pgtap with schema extensions;
select no_plan();

create function pg_temp.err(p_sql text) returns text language plpgsql as $$
declare v_hint text; v_state text;
begin
  execute p_sql;
  return 'KHONG_LOI';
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
grant execute on all functions in schema pg_temp to public;

create temp table u (key text primary key, id uuid not null default gen_random_uuid());
insert into u (key) values ('sales1');
grant select on u to authenticated;
create function pg_temp.uid(p_key text) returns uuid language sql stable as $$ select id from u where key = p_key $$;
grant execute on all functions in schema pg_temp to public;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@ht938.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@ht938.hoamatoan.invalid', (select id from app.branch where code = 'CS1'), false from u;
insert into app.user_role (user_id, role_code) select id, 'SALES' from u;

create temp table t (k text primary key, id uuid);
grant all on t to public;
select pg_temp.claims(pg_temp.uid('sales1'), 'aal1');
set local role authenticated;
insert into t select 'lead', (app.create_lead(jsonb_build_object('parent_name', 'Phụ huynh giả 938', 'parent_phone', '0909380001',
  'student_name', 'Em Giả', 'source_type_code', 'MARKETING', 'source_code', 'FACEBOOK_ADS', 'channel_code', 'FACEBOOK_ADS_LEAD_FORM')) ->> 'id')::uuid;

-- ===== Lead: Hoàn tác đổi giai đoạn =====
-- Kéo C1 → C4 (C4A), toast mời Hoàn tác về C1 với trạng thái mong đợi C4/C4A.
select is(pg_temp.err($$select app.change_lead_stage((select id from t where k = 'lead'), 'C4', 'C4A')$$), 'KHONG_LOI', 'Nền: đổi C1 → C4');
select is(pg_temp.err($$select app.change_lead_stage((select id from t where k = 'lead'), 'C1', null, 'C4', 'C4A')$$), 'KHONG_LOI',
          'Đúng: Hoàn tác khi lead còn đúng giai đoạn vừa đặt');
select is((select stage_code from app.lead where id = (select id from t where k = 'lead')), 'C1', 'Hoàn tác đưa lead về C1');
-- Đổi tiếp sau thao tác (ví dụ tạo cơ hội gắn C4D): toast cũ bấm Hoàn tác phải bị từ chối.
select is(pg_temp.err($$select app.change_lead_stage((select id from t where k = 'lead'), 'C4', 'C4A')$$), 'KHONG_LOI', 'Nền: đổi lại C1 → C4');
reset role;
select pg_temp.sudo($$update app.lead set substage_code = 'C4D' where id = (select id from t where k = 'lead')$$);
set local role authenticated;
select is(pg_temp.err($$select app.change_lead_stage((select id from t where k = 'lead'), 'C1', null, 'C4', 'C4A')$$), 'HMT_HOAN_TAC_DA_DOI',
          'Chặn: lead đã đổi sau thao tác (C4D tạo cơ hội) thì toast cũ không kéo về C1');
select is((select stage_code || '/' || substage_code from app.lead where id = (select id from t where k = 'lead')), 'C4/C4D',
          'Bị chặn thì lead giữ nguyên');
-- Đổi tay hai chiều (không qua Hoàn tác) giữ như R-CRM-09.
select is(pg_temp.err($$select app.change_lead_stage((select id from t where k = 'lead'), 'C2', 'C2A')$$), 'KHONG_LOI',
          'Đổi tay không kèm trạng thái mong đợi vẫn theo luật cũ (R-CRM-09)');

-- ===== Lịch hẹn: Hoàn tác Hoàn thành / Huỷ =====
insert into t select 'appt', app.create_appointment((select id from t where k = 'lead'), 'GOI_DIEN', now() + interval '1 day', 'Gọi lại giả');
reset role;
select pg_temp.sudo($$update app.appointment set status = 'HOAN_THANH', completed_at = now() where id = (select id from t where k = 'appt')$$);
set local role authenticated;
select is(pg_temp.err($$select app.reopen_appointment((select id from t where k = 'appt'), 'HUY')$$), 'HMT_HOAN_TAC_DA_DOI',
          'Chặn: toast Hoàn tác của thao tác Huỷ không mở lại lịch đang ở Hoàn thành');
select is((select status from app.appointment where id = (select id from t where k = 'appt')), 'HOAN_THANH', 'Bị chặn thì lịch giữ nguyên');
select is(pg_temp.err($$select app.reopen_appointment((select id from t where k = 'appt'), 'HOAN_THANH')$$), 'KHONG_LOI',
          'Đúng: Hoàn tác khi lịch còn đúng trạng thái vừa đặt');
select is((select status from app.appointment where id = (select id from t where k = 'appt')), 'CHUA_LAM', 'Hoàn tác đưa lịch về Chưa làm');
reset role;
select pg_temp.sudo($$update app.appointment set status = 'HUY', cancel_reason_code = 'TAO_NHAM', cancelled_at = now() where id = (select id from t where k = 'appt')$$);
set local role authenticated;
select is(pg_temp.err($$select app.reopen_appointment((select id from t where k = 'appt'))$$), 'KHONG_LOI',
          'Nút Mở lại (không kèm trạng thái mong đợi) vẫn như cũ (R-CRM-04)');

select * from finish();
rollback;
