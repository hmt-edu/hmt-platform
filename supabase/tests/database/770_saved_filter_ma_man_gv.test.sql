-- A-30-100 (migration 770): Favorites lưu được ở màn có mã chữ kèm số (GV2-05 Lớp học, GV2-06 Hỗ trợ của cổng Giáo viên)
-- và mã có đuôi (QT-12-XUAT); mã sai dạng vẫn bị chặn. Dữ liệu giả.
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
create function pg_temp.claims(p_user uuid, p_aal text) returns void language plpgsql security definer as $$
declare v_result jsonb;
begin
  v_result := app.custom_access_token_hook(jsonb_build_object('user_id', p_user,
                'claims', jsonb_build_object('sub', p_user, 'role', 'authenticated', 'aal', p_aal)));
  perform set_config('request.jwt.claims', (v_result -> 'claims')::text, true);
end $$;
grant execute on all functions in schema pg_temp to public;

create temp table u (key text primary key, id uuid not null default gen_random_uuid());
insert into u (key) values ('gv1'), ('gv2'), ('admin');
grant select on u to authenticated;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@d770.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@d770.hoamatoan.invalid', (select id from app.branch where code = 'CS1'), false from u;
insert into app.user_role (user_id, role_code)
select u.id, v.role from u join (values ('gv1', 'TEACHER'), ('gv2', 'TEACHER'), ('admin', 'ADMIN')) as v (key, role) on v.key = u.key;
create function pg_temp.uid(p_key text) returns uuid language sql stable as $$ select id from u where key = p_key $$;
grant execute on all functions in schema pg_temp to public;

set local role authenticated;

-- ---------- Giáo viên lưu Favorites ở /gv/lop (GV2-05), /gv/ho-tro (GV2-06) ----------
select pg_temp.claims(pg_temp.uid('gv1'), 'aal1');
select is(pg_temp.err($$select app.save_filter('GV2-05', 'Lớp Toán 8 của tôi', '{"subject":"TOAN"}', false, true)$$), null,
          'Favorites /gv/lop: giáo viên lưu bộ lọc ở màn GV2-05');
select is(pg_temp.err($$select app.save_filter('GV2-06', 'Ticket đang mở', '{"status":"MO"}', false, false)$$), null,
          'Favorites /gv/ho-tro: giáo viên lưu bộ lọc ở màn GV2-06');
select is((select count(*)::int from app.saved_filter where owner_id = pg_temp.uid('gv1') and screen_code in ('GV2-05', 'GV2-06') and not is_cancelled), 2,
          'Favorites /gv: giáo viên đọc lại được hai bộ lọc của mình');
select is((select is_default from app.saved_filter where owner_id = pg_temp.uid('gv1') and screen_code = 'GV2-05'), true,
          'Favorites /gv/lop: đặt mặc định được');
select is(pg_temp.err($$select app.save_filter('GV2-05', 'lớp toán 8 của tôi', '{"subject":"TOAN","grade":"K08"}', false, false)$$), null,
          'Favorites /gv/lop: lưu trùng tên (không phân biệt hoa thường) là ghi đè');
select is((select count(*)::int from app.saved_filter where owner_id = pg_temp.uid('gv1') and screen_code = 'GV2-05' and not is_cancelled), 1,
          'Favorites /gv/lop: ghi đè không sinh dòng thứ hai');
-- Chặn: giáo viên không lưu bộ lọc dùng chung; giáo viên khác không thấy bộ lọc riêng.
select is(pg_temp.err($$select app.save_filter('GV2-05', 'Chung', '{}', true, false)$$), 'HMT_KHONG_CO_QUYEN',
          'Chặn: giáo viên không lưu bộ lọc dùng chung ở GV2-05');
select pg_temp.claims(pg_temp.uid('gv2'), 'aal1');
select is((select count(*)::int from app.saved_filter where owner_id = pg_temp.uid('gv1')), 0,
          'Chặn: giáo viên khác không thấy bộ lọc riêng của gv1');

-- ---------- Mã có đuôi (QT-12-XUAT), mã cũ ----------
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');
select is(pg_temp.err($$select app.save_filter('QT-12-XUAT', 'Xuất tháng này', '{}', false, false)$$), null,
          'Favorites Nhật ký đăng nhập: lưu ở màn QT-12-XUAT');
select is(pg_temp.err($$select app.save_filter('QT-01', 'Đang khoá', '{"status":"locked"}', false, false)$$), null,
          'Mã cũ CHỮ-SỐ vẫn lưu được (QT-01)');
select is(pg_temp.err($$select app.save_filter('CHUNG-15', 'Chờ duyệt', '{}', false, false)$$), null,
          'Mã cũ CHỮ-SỐ vẫn lưu được (CHUNG-15)');

-- ---------- Mã sai dạng vẫn bị chặn ----------
select is(pg_temp.err($$select app.save_filter('gv2-05', 'x', '{}', false, false)$$), '23514', 'Chặn: mã chữ thường');
select is(pg_temp.err($$select app.save_filter('GV2', 'x', '{}', false, false)$$), '23514', 'Chặn: thiếu phần số');
select is(pg_temp.err($$select app.save_filter('GV2-', 'x', '{}', false, false)$$), '23514', 'Chặn: gạch mà không có số');
select is(pg_temp.err($$select app.save_filter('05', 'x', '{}', false, false)$$), '23514', 'Chặn: chỉ có số');
select is(pg_temp.err($$select app.save_filter('QT-01-x', 'x', '{}', false, false)$$), '23514', 'Chặn: đuôi chữ thường');
select is(pg_temp.err($$select app.save_filter('QT-01; drop', 'x', '{}', false, false)$$), '23514', 'Chặn: ký tự lạ');

reset role;
-- Mọi bộ lọc đang có trên DB vẫn hợp mẫu mới (không vỡ dữ liệu cũ).
select is((select count(*)::int from app.saved_filter where screen_code !~ '^[A-Z]+[0-9]*-[0-9]+(-[A-Z]+)?$'), 0,
          'Dữ liệu cũ: mọi mã màn đã lưu hợp mẫu mới');

select * from finish();
rollback;
