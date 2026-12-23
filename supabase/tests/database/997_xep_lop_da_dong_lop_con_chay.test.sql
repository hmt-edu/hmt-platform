-- Mig 997 (Chat 00:10, 00:36 23/12/2026): ghi danh Dừng, Hoàn thành của lớp CÒN CHẠY có dòng xếp lớp đã đóng; dòng đó không vào danh sách
-- buổi (kể cả qua lịch tự chốt). Dữ liệu giả, mã lớp giả 9Z97.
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
create function pg_temp.sudo(p_sql text) returns void language plpgsql security definer as $$
begin execute p_sql; end $$;
create function pg_temp.line(p_res jsonb, p_row integer, p_key text) returns text language sql as
  $$ select r ->> p_key from jsonb_array_elements(p_res -> 'rows') r where (r ->> 'row')::integer = p_row $$;
create function pg_temp.n(p_sql text) returns numeric language plpgsql security definer as $$ declare v numeric; begin execute p_sql into v; return v; end $$;
create function pg_temp.t(p_sql text) returns text language plpgsql security definer as $$ declare v text; begin execute p_sql into v; return v; end $$;
grant execute on all functions in schema pg_temp to public;

create temp table u (key text primary key, id uuid not null default gen_random_uuid());
insert into u (key) values ('admin');
grant select on u to authenticated;
create function pg_temp.uid(p_key text) returns uuid language sql stable as $$ select id from u where key = p_key $$;
grant execute on all functions in schema pg_temp to public;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@nap997.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@nap997.hoamatoan.invalid', (select id from app.branch where code = 'CS5'), false from u;
insert into app.user_role (user_id, role_code) select id, 'ADMIN' from u;
update app.user_role set is_active = false where role_code = 'ADMIN' and is_active and user_id not in (select id from u);
select pg_temp.sudo($$insert into app.feature_flag (module_code, branch_id, enabled) select 'VAN_HANH_LOP', id, true from app.branch where code = 'CS5'
  on conflict (module_code, branch_id) do update set enabled = true$$);
select pg_temp.sudo($$insert into app.setting_branch (setting_key, branch_id, value, is_active)
  select 'opening_balance_date', id, '2027-01-04', true from app.branch where code = 'CS5'
  on conflict (setting_key, branch_id) do update set value = excluded.value, is_active = true$$);

-- Mig 1012 (R-GV-13): người dùng không còn đọc thẳng cột mã cũ, chữ tìm của học sinh, lớp, ghi danh. Bài này soát kết quả nạp
-- bằng các cột đó nên cấp lại trong giao dịch của bài (rollback là mất). Quyền thật kiểm ở bài 1012.
grant select (legacy_ref, search_text) on app.student, app.class, app.enrollment to authenticated;
set local role authenticated;
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');

create function pg_temp.d(p_off integer) returns text language sql stable as
  $$ select to_char((now() at time zone 'Asia/Ho_Chi_Minh')::date + p_off, 'YYYY-MM-DD') $$;
grant execute on all functions in schema pg_temp to public;

select is((select app.import_records('PHU_HUYNH', '[{"row":2,"ma_cu":"PH997-1","ho_ten":"Phụ huynh giả","sdt":"0900997001","co_so":"CS5"}]'::jsonb, true, 'ph.csv')
          ->> 'imported'), '1', 'Phụ huynh nền nạp được');
select is((select app.import_records('HOC_SINH', '[
 {"row":2,"ma_cu":"HS997-1","ho_ten":"Em Giả Một","ngay_sinh":"2011-01-01","sdt_ph":"0900997001","khoi":"9","co_so":"CS5"},
 {"row":3,"ma_cu":"HS997-2","ho_ten":"Em Giả Hai","ngay_sinh":"2011-01-01","sdt_ph":"0900997001","khoi":"9","co_so":"CS5"},
 {"row":4,"ma_cu":"HS997-3","ho_ten":"Em Giả Ba","ngay_sinh":"2011-01-01","sdt_ph":"0900997001","khoi":"9","co_so":"CS5"},
 {"row":5,"ma_cu":"HS997-4","ho_ten":"Em Giả Bốn","ngay_sinh":"2011-01-01","sdt_ph":"0900997001","khoi":"9","co_so":"CS5"}]'::jsonb, true, 'hs.csv')
          ->> 'imported'), '4', 'Học sinh nền nạp được');

create function pg_temp.c(p_ref text) returns app.class language sql security definer as $$ select * from app.class where legacy_ref = p_ref $$;
create function pg_temp.e(p_ref text) returns app.enrollment language sql security definer as $$ select * from app.enrollment where legacy_ref = p_ref $$;
create function pg_temp.ec(p_ref text) returns text language sql security definer as $$
  select string_agg(ec.start_date::text || '..' || coalesce(ec.end_date::text, '') || '|' || coalesce(ec.end_reason, ''), ',')
    from app.enrollment_class ec where ec.enrollment_id = (select id from app.enrollment where legacy_ref = p_ref) $$;
grant execute on all functions in schema pg_temp to public;

-- ================= Lớp còn chạy =================
select is((select app.import_training_records('LOP', jsonb_build_array(jsonb_build_object('row', 2, 'ma_lop_cu', '9Z97-A', 'loai_lop', 'Lớp riêng',
          'mon', 'Toán', 'khoi', '9', 'lich_hoc', 'Thứ 2 (18h00-19h30)', 'ngay_khai_giang', '2026-03-02', 'tinh_trang', 'Đang chạy', 'co_so', 'CS5',
          'so_buoi', '40', 'so_buoi_da_hoc', '20', 'nam_hoc', '2627')), true, 'lop.csv') ->> 'imported'), '1', 'Lớp còn chạy nạp được');
select is((pg_temp.c('9Z97-A')).status_code, 'DA_DUYET', 'Lớp còn chạy ở Đã duyệt');

-- ================= Ghi danh =================
create function pg_temp.gd(p_n integer, p_hs text, p_over jsonb default '{}'::jsonb) returns jsonb language sql stable as $$
  select jsonb_build_object('row', p_n, 'hoc_sinh_ma_cu', p_hs, 'ma_lop_cu', '9Z97-A', 'tinh_trang_moi', 'Dừng',
    'ngay_vao_lop', pg_temp.d(-7), 'thoi_luong_buoi', '1.5', 'gio_du_kien', '30', 'gio_da_hoc', '30', 'gio_con_lai', '0',
    'hoc_phi_con_du_dong', '0') || p_over $$;
grant execute on all functions in schema pg_temp to public;
create temp table gr (j jsonb);
grant all on gr to public;
insert into gr select app.import_training_records('GHI_DANH', jsonb_build_array(
  pg_temp.gd(2, 'HS997-1', jsonb_build_object('ma_ghi_danh_cu', 'GD997-DUNG', 'ngay_dung', pg_temp.d(7))),
  pg_temp.gd(3, 'HS997-2', jsonb_build_object('ma_ghi_danh_cu', 'GD997-HT', 'tinh_trang_moi', 'Hoàn thành', 'ngay_dung', pg_temp.d(7))),
  pg_temp.gd(4, 'HS997-3', jsonb_build_object('ma_ghi_danh_cu', 'GD997-DH', 'tinh_trang_moi', 'Đang học', 'gio_da_hoc', '0', 'gio_con_lai', '30')),
  pg_temp.gd(5, 'HS997-4', '{"ma_ghi_danh_cu":"GD997-DUNGTHIEU"}'::jsonb),
  pg_temp.gd(6, 'HS997-4', '{"ma_ghi_danh_cu":"GD997-HTTHIEU","tinh_trang_moi":"Hoàn thành","ngay_vao_lop":"","ngay_dung":"2026-05-15"}'::jsonb),
  pg_temp.gd(7, 'HS997-4', jsonb_build_object('ma_ghi_danh_cu', 'GD997-SAI', 'tinh_trang_moi', 'Hoàn thành', 'ngay_dung', pg_temp.d(-30)))
), true, 'gd.csv');

select is(pg_temp.ec('GD997-DUNG'), pg_temp.d(-7) || '..' || pg_temp.d(7) || '|DUNG',
          'Lớp còn chạy, Dừng đủ ngày: dòng xếp lớp đã đóng từ ngày vào tới ngày dừng, lý do Dừng');
select is(pg_temp.ec('GD997-HT'), pg_temp.d(-7) || '..' || pg_temp.d(7) || '|KET_THUC',
          'Lớp còn chạy, Hoàn thành đủ ngày: dòng xếp lớp đã đóng tới ngày dừng của file, lý do Kết thúc');
select is(app.enrollment_hours_balance((pg_temp.e('GD997-DUNG')).id), 0::numeric, 'Dừng: sổ giờ 0 như cũ');
select is(pg_temp.ec('GD997-DUNGTHIEU'), null, 'Không đoán ngày: Dừng thiếu ngày dừng thì không có dòng xếp lớp');
select ok(pg_temp.line((select j from gr), 5, 'warnings') like '%XEP_LOP_THIEU_NGAY%', 'Thiếu ngày: cảnh báo [XEP_LOP_THIEU_NGAY]');
select is(pg_temp.ec('GD997-HTTHIEU'), null,
          'Không đoán ngày: Hoàn thành thiếu ngày vào lớp thì không lấy ngày khai giảng, không có dòng xếp lớp');
select ok(pg_temp.line((select j from gr), 6, 'warnings') like '%XEP_LOP_THIEU_NGAY%', 'Hoàn thành thiếu ngày vào: cảnh báo [XEP_LOP_THIEU_NGAY]');
select is(pg_temp.line((select j from gr), 7, 'error_code'), 'HMT_NAP_NGAY_SAI', 'Chặn: Hoàn thành có ngày dừng trước ngày vào lớp');
select is(pg_temp.n(format('select count(*) from app.enrollment_class where class_id = %L and end_date is null', (pg_temp.c('9Z97-A')).id)), 1::numeric,
          'Sĩ số đang học chỉ đếm dòng đang mở (em Đang học), không đếm dòng đã đóng');

-- ================= Buổi Nháp giữa ngày vào và ngày ra, qua lịch tự chốt =================
reset role;
update app.class_session set session_date = (now() at time zone 'Asia/Ho_Chi_Minh')::date, start_time = '00:00', end_time = '01:30', status_code = 'NHAP'
 where id = (select id from app.class_session where class_id = (pg_temp.c('9Z97-A')).id order by session_date desc limit 1);
create temp table bs as
  select id from app.class_session where class_id = (pg_temp.c('9Z97-A')).id and session_date = (now() at time zone 'Asia/Ho_Chi_Minh')::date;
select is((select count(*)::int from bs), 1, 'Có một buổi Nháp hôm nay của lớp còn chạy');
select app.auto_close_sessions();
select is((select status_code from app.class_session where id = (select id from bs)), 'DA_CHOT', 'Lịch tự chốt đã chốt buổi');
select is((select count(*)::int from app.session_attendance a where a.session_id = (select id from bs) and a.is_active
            and a.enrollment_id = (pg_temp.e('GD997-DH')).id), 1, 'Em Đang học vào danh sách buổi');
select is((select count(*)::int from app.session_attendance a where a.session_id = (select id from bs)
            and a.student_id in ((pg_temp.e('GD997-DUNG')).student_id, (pg_temp.e('GD997-HT')).student_id)), 0,
          'Dòng xếp lớp đã đóng do nạp không vào danh sách buổi (Dừng, Hoàn thành), không giữ chỗ, không trừ giờ');
select is((select count(*)::int from app.hour_ledger where enrollment_id in ((pg_temp.e('GD997-DUNG')).id, (pg_temp.e('GD997-HT')).id)
            and entry_type = 'TRU_BUOI'), 0, 'Sổ giờ của ghi danh Dừng, Hoàn thành không có dòng trừ giờ');

-- Chạy lại: không đổi.
set local role authenticated;
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');
select is((select app.import_training_records('GHI_DANH', jsonb_build_array(pg_temp.gd(2, 'HS997-1',
          jsonb_build_object('ma_ghi_danh_cu', 'GD997-DUNG', 'ngay_dung', pg_temp.d(7)))), true, 'gd.csv') -> 'rows' -> 0 ->> 'status'), 'TRUNG',
          'Nạp lại: dòng trùng, không thêm dòng xếp lớp');
select is(pg_temp.ec('GD997-DUNG'), pg_temp.d(-7) || '..' || pg_temp.d(7) || '|DUNG', 'Nạp lại: vẫn một dòng xếp lớp');

select * from finish();
rollback;
