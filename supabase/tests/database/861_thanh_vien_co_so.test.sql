-- Mig 861: Thành viên cơ sở (bảng, app.my_branch_ids, app.user_in_branch, app.admin_set_branch_members, app.get_user_branch_members).
-- Phạm vi PR này: nền dữ liệu và hàm gốc. Phạm vi CO_SO của hàm quyền và RLS đổi ở mig 862 trở đi.
begin;
update app.setting_def set value = 'true' where key = 'mfa_required_enabled';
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
grant execute on all functions in schema pg_temp to public;

create temp table u (key text primary key, id uuid not null default gen_random_uuid());
insert into u (key) values ('admin'), ('sale4'), ('sale2'), ('hs'), ('gv'), ('bm4');
grant select on u to authenticated;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@test.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@test.hoamatoan.invalid', (select id from app.branch where code = v.cs), false
  from u join (values ('admin', 'CS1'), ('sale4', 'CS4'), ('sale2', 'CS2'), ('hs', 'CS4'), ('gv', 'CS4'), ('bm4', 'CS4')) as v (key, cs) on v.key = u.key;
insert into app.user_role (user_id, role_code)
select u.id, v.role from u join (values ('admin', 'ADMIN'), ('sale4', 'SALES'), ('sale2', 'SALES'), ('hs', 'STUDENT'), ('gv', 'TEACHER'), ('bm4', 'BRANCH_MANAGER')) as v (key, role) on v.key = u.key;
update app.user_role set is_active = false where role_code = 'ADMIN' and is_active and user_id not in (select id from u);

-- ============ Hàm gốc: my_branch_ids ============
set local role authenticated;
select pg_temp.claims((select id from u where key = 'sale4'), 'aal1');
select is((select app.my_branch_ids()), array[(select id from app.branch where code = 'CS4')],
          'Chưa có thành viên: my_branch_ids chỉ có cơ sở chính (người một cơ sở chạy y nguyên)');
reset role;

-- Admin thêm CS2 và CS1 cho sale4.
set local role authenticated;
select pg_temp.claims((select id from u where key = 'admin'), 'aal2');
select is(app.admin_set_branch_members((select id from u where key = 'sale4'), array['CS2', 'CS1']), array['CS1', 'CS2'],
          'Admin lưu thành viên: trả danh sách mã cơ sở sau khi lưu');
select is(app.admin_set_branch_members((select id from u where key = 'sale4'), array['cs2', 'CS1', 'CS2', 'CS4']), array['CS1', 'CS2'],
          'Mã không phân biệt hoa thường, trùng gộp một, cơ sở chính bị bỏ qua');
reset role;
select is((select count(*)::int from app.branch_member where user_id = (select id from u where key = 'sale4')), 2,
          'Cơ sở chính không lưu dòng thành viên; lưu lặp không nhân đôi dòng');

set local role authenticated;
select pg_temp.claims((select id from u where key = 'sale4'), 'aal1');
select is((select array_agg(x order by x) from unnest(app.my_branch_ids()) x),
          (select array_agg(id order by id) from app.branch where code in ('CS1', 'CS2', 'CS4')),
          'Là thành viên CS1, CS2: my_branch_ids gồm CS4 (chính), CS1, CS2');
select ok((select (select app.my_branch_ids()) @> array[(select id from app.branch where code = 'CS2')]),
          'Thành viên CS2: có hiệu lực ngay, không cần đăng nhập lại');
select ok(not ((select app.my_branch_ids()) @> array[(select id from app.branch where code = 'CS5')]),
          'Không là thành viên CS5: không có CS5');
reset role;

-- Người cơ sở khác không bị ảnh hưởng.
set local role authenticated;
select pg_temp.claims((select id from u where key = 'sale2'), 'aal1');
select is((select app.my_branch_ids()), array[(select id from app.branch where code = 'CS2')],
          'Người khác không thừa hưởng thành viên của sale4');
reset role;

-- Gỡ CS1 (còn CS2): có hiệu lực ngay.
set local role authenticated;
select pg_temp.claims((select id from u where key = 'admin'), 'aal2');
select is(app.admin_set_branch_members((select id from u where key = 'sale4'), array['CS2']), array['CS2'], 'Gỡ CS1: danh sách còn CS2');
select pg_temp.claims((select id from u where key = 'sale4'), 'aal1');
select ok(not ((select app.my_branch_ids()) @> array[(select id from app.branch where code = 'CS1')]), 'Tắt thành viên: mất CS1 ngay');
reset role;
select is((select is_active from app.branch_member where user_id = (select id from u where key = 'sale4')
             and branch_id = (select id from app.branch where code = 'CS1')), false, 'Gỡ = is_active false, không xoá dòng');

-- Bật lại CS1.
set local role authenticated;
select pg_temp.claims((select id from u where key = 'admin'), 'aal2');
select app.admin_set_branch_members((select id from u where key = 'sale4'), array['CS2', 'CS1']);
reset role;
select is((select count(*)::int from app.branch_member where user_id = (select id from u where key = 'sale4') and is_active), 2,
          'Thêm lại CS1: bật lại dòng cũ (không tạo dòng mới)');
select is((select count(*)::int from app.branch_member where user_id = (select id from u where key = 'sale4')), 2, 'Vẫn chỉ 2 dòng');

-- Cơ sở Ngừng không tính.
update app.branch set is_active = false where code = 'CS1';
set local role authenticated;
select pg_temp.claims((select id from u where key = 'sale4'), 'aal1');
select ok(not ((select app.my_branch_ids()) @> array[(select id from app.branch where code = 'CS1')]), 'Cơ sở đã Ngừng không tính vào my_branch_ids');
reset role;
update app.branch set is_active = true where code = 'CS1';

-- ============ user_in_branch ============
select ok(app.user_in_branch((select id from u where key = 'sale4'), (select id from app.branch where code = 'CS4')), 'user_in_branch: cơ sở chính');
select ok(app.user_in_branch((select id from u where key = 'sale4'), (select id from app.branch where code = 'CS2')), 'user_in_branch: thành viên');
select ok(not app.user_in_branch((select id from u where key = 'sale4'), (select id from app.branch where code = 'CS5')), 'user_in_branch: không thuộc');
select ok(not app.user_in_branch((select id from u where key = 'sale2'), (select id from app.branch where code = 'CS4')), 'user_in_branch: người khác không thuộc CS4');

-- ============ Chặn ============
set local role authenticated;
select pg_temp.claims((select id from u where key = 'sale2'), 'aal1');
select is(pg_temp.err($$select app.user_in_branch((select id from u where key = 'sale4'), (select id from app.branch where code = 'CS4'))$$), '42501',
          'Người đăng nhập gọi thẳng user_in_branch bị từ chối (không dò được ai thuộc cơ sở nào)');
reset role;
set local role authenticated;
select pg_temp.claims((select id from u where key = 'admin'), 'aal2');
select is(pg_temp.err($$select app.admin_set_branch_members((select id from u where key = 'hs'), array['CS2'])$$), 'HMT_THANH_VIEN_CHI_NHAN_SU',
          'Tài khoản học sinh không làm thành viên cơ sở');
select is(pg_temp.err($$select app.admin_set_branch_members((select id from u where key = 'sale4'), array['CS99'])$$), 'HMT_DANH_MUC_KHONG_CO',
          'Mã cơ sở không có: báo lỗi, không lưu');
select is(pg_temp.err($$select app.admin_set_branch_members(gen_random_uuid(), array['CS2'])$$), 'HMT_KHONG_TIM_THAY', 'Người không có: báo lỗi');
-- Giáo viên là nhân sự: được thêm (phạm vi DUOC_PHAN_CONG của họ không đổi ở các PR sau).
select is(app.admin_set_branch_members((select id from u where key = 'gv'), array['CS2']), array['CS2'], 'Giáo viên là nhân sự: được ghi thành viên');
select is(pg_temp.err($$select app.admin_set_branch_members((select id from u where key = 'sale4'), array['CS99', 'CS2'])$$), 'HMT_DANH_MUC_KHONG_CO',
          'Một mã sai thì cả danh sách không lưu');
reset role;
select is((select count(*)::int from app.branch_member where user_id = (select id from u where key = 'sale4') and is_active), 2,
          'Lỗi giữa chừng: giao dịch không đổi gì (vẫn 2 thành viên)');

-- Người không phải quản trị viên.
set local role authenticated;
select pg_temp.claims((select id from u where key = 'sale4'), 'aal1');
select is(pg_temp.err($$select app.admin_set_branch_members((select id from u where key = 'sale4'), array['CS5'])$$), 'HMT_KHONG_CO_QUYEN',
          'SALES không tự thêm mình vào cơ sở khác');
select is(pg_temp.err($$insert into app.branch_member (user_id, branch_id) select (select id from u where key = 'sale4'), id from app.branch where code = 'CS5'$$),
          '42501', 'Không ghi thẳng bảng thành viên');
select pg_temp.claims((select id from u where key = 'bm4'), 'aal1');
select is(pg_temp.err($$select app.admin_set_branch_members((select id from u where key = 'sale4'), array['CS5'])$$), 'HMT_KHONG_CO_QUYEN',
          'Trưởng cơ sở không thêm thành viên (chỉ quản trị viên)');
reset role;

-- ============ Đọc ============
set local role authenticated;
select pg_temp.claims((select id from u where key = 'sale4'), 'aal1');
select is((select count(*)::int from app.branch_member), 2, 'Người dùng đọc được thành viên của chính mình');
select is(jsonb_array_length(app.get_user_branch_members((select id from u where key = 'sale4'))), 2, 'get_user_branch_members: xem của chính mình');
select is(pg_temp.err($$select app.get_user_branch_members((select id from u where key = 'sale2'))$$), 'HMT_KHONG_CO_QUYEN', 'Không xem được của người khác');
select pg_temp.claims((select id from u where key = 'sale2'), 'aal1');
select is((select count(*)::int from app.branch_member where user_id = (select id from u where key = 'sale4')), 0, 'Người khác không đọc được dòng thành viên của sale4');
select pg_temp.claims((select id from u where key = 'admin'), 'aal2');
select ok((select count(*)::int from app.branch_member where user_id = (select id from u where key = 'sale4')) = 2, 'Quản trị viên đọc được mọi dòng');
select is((select jsonb_agg(x ->> 'code' order by x ->> 'code') from jsonb_array_elements(app.get_user_branch_members((select id from u where key = 'sale4'))) x),
          '["CS1", "CS2"]'::jsonb, 'get_user_branch_members trả mã cơ sở theo thứ tự');
reset role;

-- Nhật ký: chỉ ghi phần đổi, bảng có trong danh sách bảng ghi nhật ký.
select ok(exists (select from app.audited_table where table_name = 'app.branch_member'), 'Bảng thành viên có ghi nhật ký');
select ok(exists (select from app.audit_log l join app.audited_table t on t.id = l.table_id where t.table_name = 'app.branch_member'),
          'Thêm thành viên đã ghi nhật ký');

select * from finish();
rollback;
