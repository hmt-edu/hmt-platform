-- Migration 984 (Chat 22:14 22/12, Soi UX Bán hàng BH-L3 dòng 7): chính sách ưu đãi có «Điều kiện áp dụng» bằng chữ, Admin nhập,
-- hộp chọn ưu đãi hiện cạnh tên; không kiểm tự động. Mỗi luật có ca đúng và ca bị chặn. Dữ liệu giả.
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

select pg_temp.sudo($$create function pg_temp.pid(p_code text) returns uuid language sql stable security definer as 'select id from app.discount_policy where code = p_code'$$);
select pg_temp.sudo($$create function pg_temp.note(p_code text) returns text language sql stable security definer as 'select condition_note from app.discount_policy where code = p_code'$$);
select pg_temp.sudo($$create function pg_temp.oidp(p_phone text) returns uuid language sql stable security definer as
  'select o.id from app.opportunity o join app.parent p on p.id = o.parent_id where p.phone = p_phone'$$);
select pg_temp.sudo($$grant execute on function pg_temp.pid(text), pg_temp.note(text), pg_temp.oidp(text) to public$$);
select pg_temp.sudo($$insert into app.feature_flag (module_code, branch_id, enabled) select 'BAN_HANG', id, true from app.branch where code = 'CS1'
  on conflict (module_code, branch_id) do update set enabled = true$$);

-- ================= (1) Admin ghi điều kiện áp dụng; để trống là không có =================
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');
set local role authenticated;
select is(pg_temp.err($$select app.save_discount_policy(pg_temp.pid('GIAM_6_THANG'), '{"condition_note": "  Cơ hội có từ hai em cùng học  "}')$$), null,
          'Điều kiện áp dụng đúng: Admin ghi được chữ điều kiện');
select is(pg_temp.note('GIAM_6_THANG'), 'Cơ hội có từ hai em cùng học', 'Điều kiện áp dụng: bỏ khoảng trắng hai đầu');
select is(pg_temp.err($$select app.save_discount_policy(pg_temp.pid('GIAM_6_THANG'), '{"max_value": 6}')$$), null, 'Điều kiện áp dụng: sửa trường khác');
select is(pg_temp.note('GIAM_6_THANG'), 'Cơ hội có từ hai em cùng học', 'Điều kiện áp dụng: không gửi khoá thì giữ chữ cũ');
select is(pg_temp.err($$select app.save_discount_policy(pg_temp.pid('UU_DAI_LINH_HOAT'), '{"condition_note": "Trưởng cơ sở đồng ý"}')$$), null,
          'Điều kiện áp dụng đúng: ghi được cho chính sách hệ thống Ưu đãi linh hoạt (trigger chặn sửa không chặn cột này)');
select is(pg_temp.err($$select app.save_discount_policy(null, '{"code": "CK_984", "name": "Chiết khấu 984", "kind": "PERCENT", "max_value": 5, "valid_from": "2026-11-01", "package_type_codes": ["LC"], "condition_note": "Tái tục đúng hạn"}')$$), null,
          'Điều kiện áp dụng đúng: tạo mới kèm điều kiện');
select is(pg_temp.note('CK_984'), 'Tái tục đúng hạn', 'Điều kiện áp dụng: tạo mới lưu đúng chữ');
select is(pg_temp.err($$select app.save_discount_policy(pg_temp.pid('CK_984'), '{"condition_note": "   "}')$$), null, 'Điều kiện áp dụng: xoá chữ');
select is(pg_temp.note('CK_984'), null, 'Điều kiện áp dụng: chữ rỗng lưu là không có (null)');

-- ================= (2) Chặn: quá 300 ký tự; người không có quyền Cấu hình bán hàng =================
select is(pg_temp.err($$select app.save_discount_policy(pg_temp.pid('CK_984'), jsonb_build_object('condition_note', repeat('a', 301)))$$),
          'HMT_MO_TA_DIEU_KIEN_DAI', 'Điều kiện áp dụng chặn: quá 300 ký tự');
select is(pg_temp.msg($$select app.save_discount_policy(pg_temp.pid('CK_984'), jsonb_build_object('condition_note', repeat('a', 301)))$$),
          'Điều kiện áp dụng tối đa 300 ký tự.', 'Điều kiện áp dụng chặn: câu lỗi tiếng Việt');
select is(pg_temp.err($$select app.save_discount_policy(pg_temp.pid('CK_984'), jsonb_build_object('condition_note', repeat('a', 300)))$$),
          null, 'Điều kiện áp dụng đúng: đúng 300 ký tự');
select app.save_discount_policy(pg_temp.pid('CK_984'), '{"condition_note": ""}');
reset role;
select pg_temp.claims(pg_temp.uid('sales1'), 'aal1');
set local role authenticated;
select isnt(pg_temp.err($$select app.save_discount_policy(pg_temp.pid('GIAM_6_THANG'), '{"condition_note": "Sale tự sửa"}')$$), null,
            'Điều kiện áp dụng chặn: Sale không sửa được');
reset role;
select is(pg_temp.note('GIAM_6_THANG'), 'Cơ hội có từ hai em cùng học', 'Điều kiện áp dụng: chữ không đổi sau lần Sale bị chặn');

-- ================= (3) Danh sách mời chọn ở Báo giá, Đơn trả điều kiện =================
set local role authenticated;
select pg_temp.claims(pg_temp.uid('sales1'), 'aal1');
select app.create_lead(pg_temp.lead_data('0900009841', '{"student_name": "Em Một", "student_birth_year": 2012}'));
reset role;
select pg_temp.sudo($$update app.lead set stage_code = 'C4', substage_code = 'C4C' where parent_phone = '0900009841'$$);
set local role authenticated;
select pg_temp.claims(pg_temp.uid('sales1'), 'aal1');
select app.create_opportunity((select id from app.lead where parent_phone = '0900009841'));
select is((select x ->> 'condition_note' from jsonb_array_elements(app.list_applicable_discount_policies(pg_temp.oidp('0900009841'))) x where x ->> 'code' = 'GIAM_6_THANG'),
          'Cơ hội có từ hai em cùng học', 'Điều kiện áp dụng: hộp chọn ưu đãi nhận chữ điều kiện');
select ok((select (x ? 'condition_note') and x -> 'condition_note' = 'null'::jsonb from jsonb_array_elements(app.list_applicable_discount_policies(pg_temp.oidp('0900009841'))) x where x ->> 'code' = 'CK_984'),
          'Điều kiện áp dụng: chính sách không có điều kiện trả null');
reset role;

select * from finish();
rollback;
