-- Ngày nghỉ lễ thêm cả khoảng ngày cho mọi cơ sở hoặc nhiều cơ sở (migration 1054, Soi UX 2 SOI2_CH06_them). Luật R-LOP-12; quyền module
-- HOLIDAY (Admin toàn hệ thống; Trưởng cơ sở trong cơ sở mình; Sale chỉ xem). Mỗi luật có ca đúng và ca bị chặn. Dữ liệu giả.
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
create function pg_temp.uid(p_key text) returns uuid language plpgsql stable as $$ begin return (select id from pg_temp.u where key = p_key); end $$;
create function pg_temp.cs(p_code text) returns uuid language sql stable security definer as $$ select id from app.branch where code = p_code $$;
-- Số dòng ngày nghỉ đang dùng trong khoảng ngày thử (đọc thẳng bảng, bỏ qua quyền).
create function pg_temp.nrows(p_batch uuid, p_active boolean default true) returns integer language sql stable security definer as $$
  select count(*)::int from app.holiday where batch_id = p_batch and is_active = p_active $$;
grant execute on all functions in schema pg_temp to public;

-- ---------- Người dùng giả ----------
create temp table u (key text primary key, id uuid not null default gen_random_uuid());
insert into u (key) values ('admin'), ('bm1'), ('sales1');
grant select on u to authenticated;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@p1054.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@p1054.hoamatoan.invalid', (select id from app.branch where code = 'CS1'), false from u;
insert into app.user_role (user_id, role_code)
select u.id, v.role from u join (values ('admin', 'ADMIN'), ('bm1', 'BRANCH_MANAGER'), ('sales1', 'SALES')) as v (key, role) on v.key = u.key;

-- Khoảng ngày thử xa trong tương lai để không đụng ngày nghỉ của dữ liệu mẫu.
create temp table d (v date);
grant all on d to public;
insert into d values (current_date + 900);
create temp table r (k text primary key, v jsonb);
grant all on r to public;

set local role authenticated;

-- ---- Admin thêm khoảng 3 ngày cho mọi cơ sở ----
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');
insert into r select 'chung', app.save_holiday_range((select v from d), (select v from d) + 2, 'Nghỉ Tết thử', null);
select is((select (v ->> 'rows')::int from r where k = 'chung'), 3, 'Thêm khoảng 3 ngày mọi cơ sở: 3 dòng');
select is(pg_temp.nrows((select (v ->> 'batch_id')::uuid from r where k = 'chung')), 3, 'Ba dòng chung một lần thêm (batch_id)');
select is((select count(*)::int from app.holiday where batch_id = (select (v ->> 'batch_id')::uuid from r where k = 'chung') and branch_id is not null), 0,
  'Mọi cơ sở: dòng không gắn cơ sở (branch_id rỗng)');

-- ---- Trùng ngày nghỉ đang dùng: chặn cả lần thêm ----
select is(pg_temp.err($$select app.save_holiday_range((select v from d) + 2, (select v from d) + 4, 'Trùng một ngày', null)$$), 'HMT_NGAY_NGHI_TRUNG',
  'Khoảng có một ngày trùng ngày nghỉ chung đang dùng thì chặn');
select is((select count(*)::int from app.holiday where holiday_date in ((select v from d) + 3, (select v from d) + 4)), 0,
  'Bị chặn thì không thêm ngày nào trong khoảng');

-- ---- Khoảng ngày, tên ----
select is(pg_temp.err($$select app.save_holiday_range((select v from d) + 10, (select v from d) + 9, 'Ngược', null)$$), 'HMT_KHOANG_NGAY', 'Đến ngày trước Từ ngày thì chặn');
select is(pg_temp.err($$select app.save_holiday_range((select v from d) + 10, (select v from d) + 10 + app.get_setting_int('holiday_range_max_days', null)::int, 'Dài', null)$$),
  'HMT_KHOANG_NGAY', 'Khoảng dài hơn tham số holiday_range_max_days thì chặn');
select is(pg_temp.err($$select app.save_holiday_range(null, null, 'Thiếu ngày', null)$$), 'HMT_THIEU_NGAY', 'Thiếu Từ ngày thì chặn');
select is(pg_temp.err($$select app.save_holiday_range((select v from d) + 10, null, '  ', null)$$), 'HMT_THIEU_TEN', 'Thiếu tên thì chặn');
insert into r select 'mot', app.save_holiday_range((select v from d) + 10, null, 'Một ngày', null);
select is((select (v ->> 'rows')::int from r where k = 'mot'), 1, 'Thiếu Đến ngày thì là một ngày');

-- ---- Nhiều cơ sở ----
insert into r select 'nhieu', app.save_holiday_range((select v from d) + 20, (select v from d) + 21, 'Nghỉ hai cơ sở',
  array[pg_temp.cs('CS1'), pg_temp.cs('CS5'), pg_temp.cs('CS1')]);
select is((select (v ->> 'rows')::int from r where k = 'nhieu'), 4, 'Hai ngày × hai cơ sở (CS1 lặp chỉ tính một lần): 4 dòng');

-- ---- Ngừng, dùng lại cả lần thêm ----
select is((app.set_holiday_batch_active((select (v ->> 'batch_id')::uuid from r where k = 'nhieu'), false) ->> 'rows')::int, 4, 'Ngừng cả lần thêm: đổi 4 dòng');
select is(pg_temp.nrows((select (v ->> 'batch_id')::uuid from r where k = 'nhieu'), false), 4, 'Bốn dòng đã Ngừng');
-- Thêm lại đúng các ngày đã Ngừng thì dùng lại dòng cũ, không trùng.
insert into r select 'lai', app.save_holiday_range((select v from d) + 20, (select v from d) + 21, 'Nghỉ lại', array[pg_temp.cs('CS1')]);
select is((select (v ->> 'rows')::int from r where k = 'lai'), 2, 'Thêm lại ngày đã Ngừng: dùng lại 2 dòng cũ');
select is((select count(*)::int from app.holiday where holiday_date between (select v from d) + 20 and (select v from d) + 21 and branch_id = pg_temp.cs('CS1')), 2,
  'Không sinh dòng trùng (ngày, cơ sở)');
select is(pg_temp.err($$select app.set_holiday_batch_active(gen_random_uuid(), true)$$), 'HMT_KHONG_TIM_THAY', 'Lần thêm không có thì báo không tìm thấy');

-- ---- Xem buổi bị ảnh hưởng của cả lần thêm ----
select ok((app.list_holiday_batch_sessions((select (v ->> 'batch_id')::uuid from r where k = 'chung')) ? 'total'), 'Xem buổi bị ảnh hưởng theo lần thêm trả tổng số');

-- ---- Quyền ----
select pg_temp.claims(pg_temp.uid('bm1'), 'aal1');
select is(pg_temp.err($$select app.save_holiday_range((select v from d) + 30, (select v from d) + 31, 'Chung của BM', null)$$), 'HMT_KHONG_CO_QUYEN',
  'Trưởng cơ sở không thêm ngày nghỉ chung');
select is(pg_temp.err($$select app.save_holiday_range((select v from d) + 30, (select v from d) + 31, 'Có CS5', array[pg_temp.cs('CS1'), pg_temp.cs('CS5')])$$), 'HMT_KHONG_CO_QUYEN',
  'Trưởng cơ sở CS1 chọn thêm CS5 thì chặn cả lần thêm');
select is((app.save_holiday_range((select v from d) + 30, (select v from d) + 31, 'Riêng CS1', array[pg_temp.cs('CS1')]) ->> 'rows')::int, 2,
  'Trưởng cơ sở thêm được khoảng ngày cho cơ sở mình');
select is(pg_temp.err($$select app.set_holiday_batch_active((select (v ->> 'batch_id')::uuid from r where k = 'chung'), false)$$), 'HMT_KHONG_CO_QUYEN',
  'Trưởng cơ sở không ngừng được lần thêm ngày nghỉ chung');
select is(pg_temp.nrows((select (v ->> 'batch_id')::uuid from r where k = 'chung')), 3, 'Bị chặn thì không dòng nào đổi');

select pg_temp.claims(pg_temp.uid('sales1'), 'aal1');
select is(pg_temp.err($$select app.save_holiday_range((select v from d) + 40, null, 'Sale thêm', array[pg_temp.cs('CS1')])$$), 'HMT_KHONG_CO_QUYEN', 'Sale không thêm được ngày nghỉ');

select * from finish();
rollback;
