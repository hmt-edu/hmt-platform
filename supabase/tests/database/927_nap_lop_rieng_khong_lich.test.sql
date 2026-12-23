-- Migration 927: nạp LỚP RIÊNG không có lịch học (tạo lớp Đã duyệt, không sinh buổi, cảnh báo Cần xem); lớp chung vẫn bắt buộc lịch. Dữ liệu giả.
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
create function pg_temp.err(p_sql text) returns text language plpgsql security definer as $$
declare v_hint text; v_state text;
begin
  execute p_sql;
  return 'KHONG_LOI';
exception when others then
  get stacked diagnostics v_hint = pg_exception_hint, v_state = returned_sqlstate;
  return case when v_hint like 'HMT\_%' then v_hint else v_state end;
end $$;
create function pg_temp.j(p_sql text) returns jsonb language plpgsql security definer as $$
declare v jsonb; begin execute p_sql into v; return v; end $$;
create function pg_temp.line(p_res jsonb, p_row integer, p_key text) returns text language sql as
  $$ select r ->> p_key from jsonb_array_elements(p_res -> 'rows') r where (r ->> 'row')::integer = p_row $$;
grant execute on all functions in schema pg_temp to public;

create temp table u (key text primary key, id uuid not null default gen_random_uuid());
insert into u (key) values ('admin');
grant select on u to authenticated;
create function pg_temp.uid(p_key text) returns uuid language sql stable as $$ select id from u where key = p_key $$;
grant execute on all functions in schema pg_temp to public;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@nap927.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@nap927.hoamatoan.invalid', (select id from app.branch where code = 'CS5'), false from u;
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

-- Nền: phụ huynh, học sinh giả.
select is((select app.import_records('PHU_HUYNH', '[{"row":2,"ma_cu":"PH927-1","ho_ten":"Phụ huynh giả","sdt":"0900927001","co_so":"CS5"}]'::jsonb, true, 'ph.csv')
          ->> 'imported'), '1', 'Phụ huynh nền nạp được');
select is((select app.import_records('HOC_SINH', '[
 {"row":2,"ma_cu":"HS927-1","ho_ten":"Em Giả Một","ngay_sinh":"2014-01-01","sdt_ph":"0900927001","khoi":"6","co_so":"CS5"}]'::jsonb, true, 'hs.csv')
          ->> 'imported'), '1', 'Học sinh nền nạp được');

create function pg_temp.lop(p_n integer, p_ref text, p_over jsonb default '{}'::jsonb) returns jsonb language sql as $$
  select jsonb_build_object('row', p_n, 'ma_lop_cu', p_ref, 'loai_lop', 'Lớp riêng', 'mon', 'Toán', 'khoi', '6', 'lich_hoc', '',
    'ngay_khai_giang', '2026-07-18', 'tinh_trang', 'Đang chạy', 'co_so', 'CS5', 'phan_loai', 'CB', 'so_buoi', '10', 'nam_hoc', '2627') || p_over $$;
grant execute on function pg_temp.lop(integer, text, jsonb) to public;
create temp table lr (j jsonb);
grant all on lr to public;
insert into lr select app.import_training_records('LOP', jsonb_build_array(
  pg_temp.lop(2, 'L927-RIENG'),
  pg_temp.lop(3, 'L927-CHUNG', '{"loai_lop":"Lớp chung","trinh_do":"A"}'),
  pg_temp.lop(4, 'L927-RIENG-SAI', '{"lich_hoc":"Thứ 9 sáng"}'),
  pg_temp.lop(5, 'L927-RIENG-CO-LICH', '{"lich_hoc":"Thứ 2 (18h00-19h30)"}')), true, 'lop.csv');

-- Luật mig 927: lớp riêng trống lịch vẫn nạp.
select is(pg_temp.line((select j from lr), 2, 'status'), 'HOP_LE', 'Đúng: lớp riêng không có lịch học vẫn nạp được');
select is((select status_code from app.class where legacy_ref = 'L927-RIENG'), 'DA_DUYET', 'Lớp riêng không lịch ở trạng thái Đã duyệt');
select is((select count(*)::int from app.class_session s join app.class c on c.id = s.class_id where c.legacy_ref = 'L927-RIENG'), 0,
          'Lớp riêng không lịch: không sinh buổi nào');
select is((select count(*)::int from app.class_slot s join app.class c on c.id = s.class_id where c.legacy_ref = 'L927-RIENG'), 0,
          'Lớp riêng không lịch: không có khung giờ');
select ok((select r::text from jsonb_array_elements((select j from lr) -> 'rows') r where (r ->> 'row')::int = 2)
          like '%Cần xem: lớp riêng chưa có lịch, xếp lịch tay.%', 'Lớp riêng không lịch có cảnh báo «Cần xem … xếp lịch tay»');
-- Luật cũ giữ nguyên: lớp chung bắt buộc lịch; lịch ghi sai dạng thì lỗi cả lớp riêng.
select is(pg_temp.line((select j from lr), 3, 'error_code'), 'HMT_NAP_LICH_SAI', 'Chặn: lớp chung không có lịch học vẫn lỗi HMT_NAP_LICH_SAI');
select is(pg_temp.line((select j from lr), 4, 'error_code'), 'HMT_NAP_LICH_SAI', 'Chặn: lớp riêng ghi lịch sai dạng vẫn lỗi');
-- Lớp riêng có lịch: như cũ, Đã duyệt và sinh đủ buổi.
select is((select count(*)::int from app.class_session s join app.class c on c.id = s.class_id where c.legacy_ref = 'L927-RIENG-CO-LICH'), 10,
          'Lớp riêng có lịch: sinh buổi như cũ');

-- Ghi danh vào lớp riêng không lịch nạp bình thường, giờ còn lại giữ theo file.
create temp table gd (j jsonb);
grant all on gd to public;
insert into gd select app.import_training_records('GHI_DANH', jsonb_build_array(jsonb_build_object('row', 2, 'ma_ghi_danh_cu', 'GD927-1',
  'hoc_sinh_ma_cu', 'HS927-1', 'ma_lop_cu', 'L927-RIENG', 'tinh_trang_moi', 'Đang học', 'ngay_vao_lop', '2026-08-01',
  'thoi_luong_buoi', '1.5', 'gio_du_kien', '30', 'gio_da_hoc', '12', 'gio_con_lai', '18', 'hoc_phi_con_du_dong', '1800000')), true, 'gd.csv');
select is(pg_temp.line((select j from gd), 2, 'status'), 'HOP_LE', 'Đúng: ghi danh vào lớp riêng không lịch nạp được');
select is((select ec.class_id from app.enrollment_class ec join app.enrollment e on e.id = ec.enrollment_id where e.legacy_ref = 'GD927-1'),
          (select id from app.class where legacy_ref = 'L927-RIENG'), 'Ghi danh xếp vào đúng lớp riêng không lịch');
select is(app.enrollment_hours_balance((select id from app.enrollment where legacy_ref = 'GD927-1')), 18::numeric,
          'Ghi danh vào lớp riêng không lịch giữ giờ còn lại theo file');

-- Xếp lịch tay sau: lưu thời khoá biểu ở lớp Đã duyệt thì sinh buổi.
select ok((select (app.save_class_timetable((select id from app.class where legacy_ref = 'L927-RIENG'),
          jsonb_build_array(jsonb_build_object('weekday', 1, 'start_time', '18:00', 'end_time', '19:30', 'repeat_weeks', 1,
            -- ngày buổi đầu: thứ Hai đầu tiên từ ngày mai (R-LOP-13 bắt đúng thứ của khung)
            'first_date', (current_date + 1) + ((8 - extract(isodow from current_date + 1)::int) % 7))),
          current_date + 1) ->> 'replaced') is not null),
          'Xếp lịch tay cho lớp riêng không lịch lưu được');
select ok((select count(*) from app.class_session s join app.class c on c.id = s.class_id where c.legacy_ref = 'L927-RIENG') > 0,
          'Xếp lịch tay xong thì lớp có buổi');

select * from finish();
rollback;
