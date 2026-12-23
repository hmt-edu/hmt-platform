-- Code C (migration 820): nạp Cơ hội SAU Học sinh (thứ tự «Nạp cả bộ», mig 816) vẫn nối «em» với hồ sơ học sinh có sẵn. Dữ liệu giả.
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
grant execute on all functions in schema pg_temp to public;

create temp table u (key text primary key, id uuid not null default gen_random_uuid());
insert into u (key) values ('admin'), ('sale5');
grant select on u to authenticated;
create function pg_temp.uid(p_key text) returns uuid language sql stable as $$ select id from u where key = p_key $$;
grant execute on all functions in schema pg_temp to public;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@nap820.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password, legacy_ref)
select u.id, 'Giả ' || u.key, u.key || '@nap820.hoamatoan.invalid', (select id from app.branch where code = 'CS5'), false,
       case u.key when 'sale5' then 'sale.cs5.n820' end from u;
insert into app.user_role (user_id, role_code) select id, case key when 'admin' then 'ADMIN' else 'SALES' end from u;
update app.user_role set is_active = false where role_code = 'ADMIN' and is_active and user_id not in (select id from u);

-- Mig 1012 (R-GV-13): người dùng không còn đọc thẳng cột mã cũ, chữ tìm của học sinh, lớp, ghi danh. Bài này soát kết quả nạp
-- bằng các cột đó nên cấp lại trong giao dịch của bài (rollback là mất). Quyền thật kiểm ở bài 1012.
grant select (legacy_ref, search_text) on app.student, app.class, app.enrollment to authenticated;
set local role authenticated;
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');

-- Thứ tự «Nạp cả bộ»: Phụ huynh → Học sinh → … → Cơ hội.
select is((select app.import_records('PHU_HUYNH', '[{"row":2,"ma_cu":"PH820-1","ho_ten":"Phụ huynh giả","sdt":"0900820001","co_so":"CS5"}]'::jsonb, true, 'ph.csv')
          ->> 'imported'), '1', 'Phụ huynh nền nạp được');
select is((select app.import_records('HOC_SINH', '[
 {"row":2,"ma_cu":"HS820-1","ho_ten":"Em Giả Nối","ngay_sinh":"2013-03-03","sdt_ph":"0900820001","khoi":"7","co_so":"CS5"},
 {"row":3,"ma_cu":"HS820-2","ho_ten":"Em Giả Khác Năm","ngay_sinh":"2012-01-01","sdt_ph":"0900820001","khoi":"8","co_so":"CS5"}]'::jsonb, true, 'hs.csv')
          ->> 'imported'), '2', 'Học sinh nạp TRƯỚC cơ hội');
select is((select count(*)::int from app.prospect_student ps join app.student s on s.id = ps.student_id where s.legacy_ref like 'HS820-%'), 0,
          'Lúc nạp Học sinh chưa có cơ hội nên chưa nối em nào');

-- Cơ hội nạp SAU: ba em, một em khớp tên và năm sinh, một em khớp tên mà lệch năm sinh, một em không có hồ sơ.
select is((select app.import_records('CO_HOI', jsonb_build_array(jsonb_build_object('row', 2, 'ma_cu', '0900820001', 'ngay_tao', '2026-09-15',
  'ho_ten_ph', 'Phụ huynh giả', 'sdt_ph', '0900820001', 'danh_sach_em', 'em giả  nối; Em Giả Khác Năm; Em Chưa Có Hồ Sơ', 'nam_sinh', '2013;2013;2014',
  'khoi', '7', 'nhu_cau', 'Học Toán', 'nguon_goc', 'Marketing', 'nguon', 'Facebook Ads', 'medium', 'Facebook Ads: Inbox', 'co_so', 'CS5',
  'nguoi_phu_trach', 'sale.cs5.n820', 'tinh_trang_cu', 'Đã hẹn test', 'giai_doan', 'L2')), true, 'ch.csv') ->> 'imported'), '1', 'Cơ hội nạp được');

-- Luật nối em (cùng luật lượt nạp Học sinh, mig 813): cùng phụ huynh, cùng tên chuẩn hoá, năm sinh khớp hoặc trống.
select is((select count(*)::int from app.prospect_student ps join app.student s on s.id = ps.student_id where s.legacy_ref = 'HS820-1'), 1,
          'Nạp Cơ hội sau Học sinh: em trùng tên (khác hoa thường, khoảng trắng) và năm sinh được nối hồ sơ học sinh (mig 820)');
select is((select count(*)::int from app.prospect_student ps join app.student s on s.id = ps.student_id where s.legacy_ref = 'HS820-2'), 0,
          'Chặn: em trùng tên mà lệch năm sinh thì không nối');
select is((select count(*)::int from app.prospect_student ps join app.opportunity o on o.id = ps.opportunity_id
            where o.legacy_ref = '0900820001' and ps.student_id is null), 2, 'Hai em còn lại vẫn là chữ, chờ hồ sơ học sinh');

-- Nạp lại cơ hội: Trùng, không nối thêm hay nối đôi.
select is((select app.import_records('CO_HOI', jsonb_build_array(jsonb_build_object('row', 2, 'ma_cu', '0900820001', 'ngay_tao', '2026-09-15',
  'ho_ten_ph', 'Phụ huynh giả', 'sdt_ph', '0900820001', 'danh_sach_em', 'Em Giả Nối', 'nam_sinh', '2013', 'khoi', '7', 'nhu_cau', 'Học Toán',
  'nguon_goc', 'Marketing', 'nguon', 'Facebook Ads', 'medium', 'Facebook Ads: Inbox', 'co_so', 'CS5', 'nguoi_phu_trach', 'sale.cs5.n820',
  'tinh_trang_cu', 'Đã hẹn test', 'giai_doan', 'L2')), true, 'ch2.csv') ->> 'imported'), '0', 'Nạp lại cơ hội: Trùng');
select is((select count(*)::int from app.prospect_student ps join app.student s on s.id = ps.student_id where s.legacy_ref = 'HS820-1'), 1,
          'Nạp lại không nối đôi');

select * from finish();
rollback;
