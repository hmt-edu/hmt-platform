-- Danh sách Ngày nghỉ lễ khuôn K03 (migration 1062, Soi UX 2 SOI2_CH06_danh_sach): gộp theo lần thêm, lọc, tìm, sắp xếp, phân trang ở
-- máy chủ. Quyền HOLIDAY · Xem. Dữ liệu giả, ngày thử xa trong tương lai.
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
grant execute on all functions in schema pg_temp to public;

create temp table u (key text primary key, id uuid not null default gen_random_uuid());
insert into u (key) values ('admin'), ('hs');
grant select on u to authenticated;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@p1062.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@p1062.hoamatoan.invalid', (select id from app.branch where code = 'CS1'), false from u;
insert into app.user_role (user_id, role_code) values (pg_temp.uid('admin'), 'ADMIN');

-- Khoảng thử xa trong tương lai; lọc theo khoảng này để không lẫn ngày nghỉ của dữ liệu mẫu.
create temp table d (v date);
grant all on d to public;
insert into d values (current_date + 1200);
create function pg_temp.page(p_extra jsonb default '{}'::jsonb, p_sort text default null, p_limit integer default null, p_offset integer default 0)
returns jsonb language sql as $$
  select app.list_holidays(jsonb_build_object('from', (select v from pg_temp.d), 'to', (select v from pg_temp.d) + 60) || p_extra, p_sort, p_limit, p_offset) $$;
grant execute on function pg_temp.page(jsonb, text, integer, integer) to public;

set local role authenticated;
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');
-- Ba lần thêm: khoảng 3 ngày mọi cơ sở; một ngày lẻ CS1; 2 ngày × CS1, CS5 (sau đó Ngừng).
select app.save_holiday_range((select v from d), (select v from d) + 2, 'Tết thử K03', null);
select app.save_holiday(null, (select v from d) + 10, 'Lẻ thử K03', pg_temp.cs('CS1'));
create temp table b (v uuid);
grant all on b to public;
insert into b select (app.save_holiday_range((select v from d) + 20, (select v from d) + 21, 'Hai cơ sở thử K03', array[pg_temp.cs('CS1'), pg_temp.cs('CS5')]) ->> 'batch_id')::uuid;
select app.set_holiday_batch_active((select v from b), false);

-- ---- Gộp theo lần thêm ----
select is((pg_temp.page() ->> 'total')::int, 3, 'Ba lần thêm hiện ba dòng (gộp theo lần thêm)');
select is(pg_temp.page() -> 'rows' -> 0 ->> 'from', ((select v from d))::text, 'Dòng đầu: từ ngày đầu khoảng');
select is(pg_temp.page() -> 'rows' -> 0 ->> 'to', ((select v from d) + 2)::text, 'Dòng đầu: đến ngày cuối khoảng');
select is((pg_temp.page() -> 'rows' -> 0 ->> 'days')::int, 3, 'Dòng đầu gồm 3 ngày');
select is(pg_temp.page() -> 'rows' -> 0 -> 'branch_ids', '[]'::jsonb, 'Mọi cơ sở: không có cơ sở riêng');
select ok(pg_temp.page() -> 'rows' -> 0 ->> 'batch_id' is not null and pg_temp.page() -> 'rows' -> 0 ->> 'single_id' is null, 'Lần thêm nhiều ngày có batch_id, không single_id');
select ok(pg_temp.page() -> 'rows' -> 1 ->> 'single_id' is not null and pg_temp.page() -> 'rows' -> 1 ->> 'batch_id' is null, 'Ngày thêm lẻ có single_id để Sửa');
select is(jsonb_array_length(pg_temp.page() -> 'rows' -> 2 -> 'branch_ids'), 2, 'Lần thêm hai cơ sở ghi đủ hai cơ sở');

-- ---- Lọc, tìm, sắp xếp, phân trang ----
select is((pg_temp.page('{"status": ["NGUNG"]}') ->> 'total')::int, 1, 'Lọc Ngừng: chỉ lần thêm đã ngừng');
select is((pg_temp.page('{"status": ["DANG_DUNG"]}') ->> 'total')::int, 2, 'Lọc Đang dùng');
select is((pg_temp.page('{"scope": "ALL"}') ->> 'total')::int, 1, 'Áp dụng cho Mọi cơ sở');
select is((pg_temp.page(jsonb_build_object('scope', pg_temp.cs('CS5'))) ->> 'total')::int, 2, 'Áp dụng cho CS5: dòng có CS5 và ngày nghỉ chung');
select is((pg_temp.page(jsonb_build_object('scope', pg_temp.cs('CS1'))) ->> 'total')::int, 3, 'Áp dụng cho CS1: dòng lẻ CS1, dòng hai cơ sở và ngày nghỉ chung');
select is((pg_temp.page(jsonb_build_object('scope', pg_temp.cs('CS4'))) ->> 'total')::int, 1, 'Áp dụng cho CS4: chỉ ngày nghỉ chung');
select is((pg_temp.page('{"q": "lẻ thử"}') ->> 'total')::int, 1, 'Tìm theo tên, không phân biệt hoa thường');
select is(pg_temp.page('{}', 'date_desc') -> 'rows' -> 0 ->> 'name', 'Hai cơ sở thử K03', 'Sắp ngày mới trước');
select is((select count(*)::int from jsonb_array_elements(pg_temp.page('{}', null, 2, 0) -> 'rows')), 2, 'Phân trang: trang đầu 2 dòng');
select is(pg_temp.page('{}', null, 2, 2) -> 'rows' -> 0 ->> 'name', 'Hai cơ sở thử K03', 'Phân trang: trang sau bắt đầu ở dòng thứ ba');
select is((app.list_holidays(jsonb_build_object('from', (select v from d) + 15, 'to', (select v from d) + 25)) ->> 'total')::int, 1,
  'Lọc khoảng ngày: dòng có ngày nghỉ chạm khoảng');

-- ---- Quyền ----
select pg_temp.claims(pg_temp.uid('hs'), 'aal1');
select is(pg_temp.err($$select app.list_holidays('{}'::jsonb, null, null, 0)$$), 'HMT_KHONG_CO_QUYEN', 'Không có quyền xem ngày nghỉ thì chặn');

select * from finish();
rollback;
