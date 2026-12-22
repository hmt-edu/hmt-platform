-- Mig 983 (Soi UX CSKH Lô 9): lọc nhanh «Đang mở»; Môn của bản ghi phiếu lấy theo lớp trước. Dữ liệu giả. Phần dựng chép từ bài 710.
begin;
-- Buổi giả đặt theo current_date, hàm đọc tính theo ngày Việt Nam: cùng múi giờ để bài không đỏ lúc 00:00 đến 07:00.
set local timezone = 'Asia/Ho_Chi_Minh';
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
create function pg_temp.sudo(p_sql text) returns void language plpgsql security definer as $$ begin execute p_sql; end $$;
create function pg_temp.uid(p_key text) returns uuid language plpgsql stable as $$ begin return (select id from pg_temp.u where key = p_key); end $$;
create function pg_temp.tid(p_code text) returns uuid language sql stable security definer as $$ select id from app.upsale_ticket where code = p_code $$;
create function pg_temp.get(p_code text) returns jsonb language sql stable as $$ select app.get_upsale_ticket(pg_temp.tid(p_code)) $$;
create function pg_temp.row_of(p_code text) returns jsonb language sql stable as $$
  select r from jsonb_array_elements(app.list_upsale_tickets() -> 'rows') r where r ->> 'code' = p_code $$;
grant execute on all functions in schema pg_temp to public;

create temp table u (key text primary key, id uuid not null default gen_random_uuid());
insert into u (key) values ('cskh1'), ('cskh5');
grant select on u to authenticated;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@p983.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@p983.hoamatoan.invalid', (select id from app.branch where code = v.cs), false
  from u join (values ('cskh1', 'CS1'), ('cskh5', 'CS5')) as v (key, cs) on v.key = u.key;
insert into app.user_role (user_id, role_code) select id, 'CSKH' from u;

select pg_temp.sudo($$insert into app.parent (code, full_name, phone, branch_id) values ('PH983', 'Phụ huynh giả 983', '0900983001', (select id from app.branch where code = 'CS1'))$$);
select pg_temp.sudo($$insert into app.student (code, parent_id, full_name, birth_year, branch_id)
  select s.code, p.id, s.name, 2012, p.branch_id from app.parent p, (values ('HS983A', 'Em A'), ('HS983B', 'Em B')) s (code, name) where p.code = 'PH983'$$);
-- Lớp môn khác Toán (môn đầu tiên trong danh mục khác TOAN); ghi danh lại ghi môn Toán (dữ liệu lệch như TT000008 trên staging).
create function pg_temp.other_subject() returns text language sql stable as $$
  select code from app.catalog_item where catalog_code = 'SUBJECT' and is_active and code <> 'TOAN' order by sort_order limit 1 $$;
grant execute on function pg_temp.other_subject() to public;
select pg_temp.sudo($$insert into app.class (code, branch_id, year_code, subject_code, grade_code, class_type_code, level_code, start_date, total_sessions)
  select 'LOP983', id, '2627', pg_temp.other_subject(), 'K09', 'CB', 'A', current_date - 60, 40 from app.branch where code = 'CS1'$$);
select pg_temp.sudo($$insert into app.enrollment (code, student_id, parent_id, branch_id, status_code, subject_code)
  select 'GD983A', s.id, s.parent_id, s.branch_id, 'DANG_HOC', 'TOAN' from app.student s where s.code = 'HS983A'$$);
select pg_temp.sudo($$insert into app.enrollment_class (enrollment_id, class_id, branch_id, start_date)
  select e.id, c.id, c.branch_id, current_date - 30 from app.enrollment e, app.class c where e.code = 'GD983A' and c.code = 'LOP983'$$);
-- Phiếu A đang mở (L1), phiếu B Không tái tục (L5).
select pg_temp.sudo($$insert into app.upsale_ticket (code, branch_id, student_id, parent_id, class_id, stage_code, substage_code, origin_code, closed_at)
  select v.code, s.branch_id, s.id, s.parent_id, c.id, v.st,
         (select i.code from app.catalog_item i join app.catalog_item p on p.id = i.parent_id
           where i.catalog_code = 'UPSALE_SUBSTAGE' and p.code = v.st and i.is_active order by i.sort_order limit 1), 'TAY',
         case when v.st = 'L5' then now() end
    from (values ('TT983001', 'HS983A', 'L1'), ('TT983002', 'HS983B', 'L5')) v (code, sc, st)
    join app.student s on s.code = v.sc, app.class c where c.code = 'LOP983'$$);

set local role authenticated;
select pg_temp.claims(pg_temp.uid('cskh1'), 'aal1');
create function pg_temp.codes(p_filters jsonb) returns text[] language sql stable as $$
  select array(select r ->> 'code' from jsonb_array_elements(app.list_upsale_tickets(p_filters) -> 'rows') r
                where r ->> 'code' like 'TT98300%' order by r ->> 'code') $$;

select is(pg_temp.codes('{}'::jsonb), array['TT983001', 'TT983002'], 'Không lọc: thấy cả phiếu mở và phiếu Không tái tục');
select is(pg_temp.codes('{"open": true}'::jsonb), array['TT983001'], '983: lọc Đang mở bỏ phiếu đã đóng (L5)');
select is(pg_temp.codes('{"open": false}'::jsonb), array['TT983001', 'TT983002'], '983: open = false không lọc');
select is((select e ->> 'subject_code' from jsonb_array_elements(pg_temp.get('TT983001') -> 'enrollments') e where e ->> 'code' = 'GD983A'),
          pg_temp.other_subject(), '983: bản ghi phiếu lấy Môn của lớp, không theo môn ghi danh lệch');
select is(pg_temp.row_of('TT983001') ->> 'subject_code', pg_temp.other_subject(), '983: dòng danh sách và bản ghi cùng một môn');
reset role;
-- Chặn: người ngoài cơ sở không thấy phiếu dù lọc Đang mở.
set local role authenticated;
select pg_temp.claims(pg_temp.uid('cskh5'), 'aal1');
select is(pg_temp.codes('{"open": true}'::jsonb), array[]::text[], '983 chặn: CSKH cơ sở khác không thấy phiếu (RLS giữ nguyên)');
reset role;

select * from finish();
rollback;
