-- Mig 1078 (Chat 09:56 24/12): cấu hình phòng học theo cơ sở và theo phòng. Dữ liệu giả (phòng giả 9P78 ở CS5).
begin;
create extension if not exists pgtap with schema extensions;
select no_plan();

create function pg_temp.claims(p_user uuid, p_aal text) returns void language plpgsql security definer as $$
declare v_result jsonb;
begin
  v_result := app.custom_access_token_hook(jsonb_build_object('user_id', p_user,
                'claims', jsonb_build_object('sub', p_user, 'role', 'authenticated', 'aal', p_aal)));
  perform set_config('request.jwt.claims', (v_result -> 'claims')::text, true);
end $$;
create temp table u (key text primary key, id uuid not null default gen_random_uuid());
insert into u (key) values ('admin'), ('gv78');
grant select on u to authenticated;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@t1078.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@t1078.hoamatoan.invalid', (select id from app.branch where code = 'CS5'), false from u;
insert into app.user_role (user_id, role_code)
select u.id, v.role from u join (values ('admin', 'ADMIN'), ('gv78', 'TEACHER')) as v (key, role) on v.key = u.key;
create function pg_temp.uid(p_key text) returns uuid language sql stable as $$ select id from u where key = p_key $$;
create function pg_temp.cs5() returns uuid language sql stable security definer as $$ select id from app.branch where code = 'CS5' $$;
create function pg_temp.room(p_code text) returns uuid language sql stable security definer as
  $$ select id from app.room where branch_id = pg_temp.cs5() and code = p_code $$;
create function pg_temp.b() returns app.branch language sql stable security definer as $$ select * from app.branch where code = 'CS5' $$;
create function pg_temp.r(p_code text) returns app.room language sql stable security definer as
  $$ select * from app.room where branch_id = pg_temp.cs5() and code = p_code $$;
grant execute on all functions in schema pg_temp to public;
insert into app.room (branch_id, code, name, capacity) values
  ((select id from app.branch where code = 'CS5'), '9P78A', 'Phòng giả A', 12),
  ((select id from app.branch where code = 'CS5'), '9P78B', 'Phòng giả B', null);

set local role authenticated;
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');

-- P1: mặc định trống; mức lớp riêng theo tham số.
select is((app.get_branch_room_rules(pg_temp.cs5()) ->> 'min_group_size'), null, 'Sĩ số tối thiểu chưa điền: trống (không có mức chung)');
select is((app.get_branch_room_rules(pg_temp.cs5()) ->> 'private_per_room_max_effective')::int, app.get_setting_int('room_private_max_default')::int,
  'Lớp riêng tối đa mỗi phòng chưa điền: theo tham số mặc định');
select is((select r ->> 'usage_code' from jsonb_array_elements(app.get_branch_room_rules(pg_temp.cs5()) -> 'rooms') r where r ->> 'code' = '9P78A'),
  'CA_HAI', 'Phòng mới mặc định dùng cho cả hai');

select lives_ok($$select app.save_branch_room_rules(pg_temp.cs5(), '{"min_group_size":"5","private_per_room_max":"3",
  "weekday_open":"14:00","weekday_close":"21:30","weekend_open":"08:00","weekend_close":"21:30"}')$$, 'Lưu cấu hình cơ sở');
select is((pg_temp.b()).min_group_size, 5, 'Sĩ số tối thiểu lớp nhóm lưu theo cơ sở');
select is((pg_temp.b()).weekday_open, '14:00'::time, 'Giờ mở cửa ngày thường');
select is((app.get_branch_room_rules(pg_temp.cs5()) ->> 'weekend_close'), '21:30', 'Giờ đóng cửa cuối tuần trả dạng HH:MM');
select is(app.branch_private_per_room_max(pg_temp.cs5()), 3, 'Mức cơ sở thay mức mặc định');

-- P2: theo phòng.
select lives_ok(format($$select app.save_room_usage(%L, '{"capacity":"","usage_code":"RIENG","private_max":"2"}')$$, pg_temp.room('9P78B')),
  'Lưu phòng: số chỗ để trống được (Q-174), dùng cho lớp riêng, tối đa 2');
select is((pg_temp.r('9P78B')).capacity, null, 'Số chỗ trống');
select is(app.room_private_max(pg_temp.room('9P78B')), 2, 'Mức phòng có hiệu lực');
select lives_ok(format($$select app.save_room_usage(%L, '{"capacity":"16","usage_code":"NHOM"}')$$, pg_temp.room('9P78A')), 'Phòng chỉ lớp nhóm');
select is(app.room_private_max(pg_temp.room('9P78A')), 0, 'Phòng chỉ lớp nhóm: không nhận lớp riêng');
-- P3: hạ mức cơ sở dưới mức phòng thì mức phòng có hiệu lực lấy số nhỏ hơn, số đã lưu giữ nguyên.
select app.save_branch_room_rules(pg_temp.cs5(), '{"min_group_size":"5","private_per_room_max":"1"}');
select is(app.room_private_max(pg_temp.room('9P78B')), 1, 'Mức cơ sở hạ xuống: mức phòng có hiệu lực theo cơ sở');
select is((pg_temp.r('9P78B')).private_max, 2, 'Số đã lưu của phòng không bị sửa ngầm');
select is((pg_temp.b()).weekday_open, null, 'Để trống giờ: xoá về chưa đặt');

-- Bị chặn.
select throws_like(format($$select app.save_room_usage(%L, '{"usage_code":"RIENG","private_max":"5"}')$$, pg_temp.room('9P78B')),
  '%không vượt mức cơ sở%', 'Chặn: lớp riêng tối đa của phòng vượt mức cơ sở');
select throws_like(format($$select app.save_room_usage(%L, '{"usage_code":"NHOM","private_max":"2"}')$$, pg_temp.room('9P78A')),
  '%không nhận lớp riêng%', 'Chặn: phòng chỉ lớp nhóm mà nhận lớp riêng');
select throws_like(format($$select app.save_room_usage(%L, '{"usage_code":"KHAC"}')$$, pg_temp.room('9P78A')), '%lớp nhóm, lớp riêng hoặc cả hai%',
  'Chặn: dùng cho sai mã');
select throws_like($$select app.save_branch_room_rules(pg_temp.cs5(), '{"weekday_open":"21:00","weekday_close":"14:00"}')$$, '%mở cửa phải trước%',
  'Chặn: giờ mở sau giờ đóng');
select throws_like($$select app.save_branch_room_rules(pg_temp.cs5(), '{"weekday_open":"14:00"}')$$, '%cả giờ mở và giờ đóng%', 'Chặn: thiếu giờ đóng');
select throws_like($$select app.save_branch_room_rules(pg_temp.cs5(), '{"min_group_size":"0"}')$$, '%từ 1 trở lên%', 'Chặn: sĩ số tối thiểu 0');
select throws_like($$select app.save_branch_room_rules(pg_temp.cs5(), '{"weekend_open":"8h","weekend_close":"21:00"}')$$, '%giờ:phút%', 'Chặn: giờ sai dạng');
select pg_temp.claims(pg_temp.uid('gv78'), 'aal2');
select throws_like($$select app.save_branch_room_rules(pg_temp.cs5(), '{"min_group_size":"6"}')$$, '%quyền%', 'Chặn: giáo viên không sửa cấu hình');
select throws_like($$select app.get_branch_room_rules(pg_temp.cs5())$$, '%quyền%', 'Chặn: giáo viên không xem cấu hình');

select * from finish();
rollback;
