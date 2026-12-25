-- Mig 1109 (Q-198, Chat 15:01 25/12): em học hai cơ sở. Nhân viên phạm vi Cơ sở thấy em có ghi danh còn hiệu lực ở cơ sở mình,
-- mở được hồ sơ em có ghi danh ở cơ sở mình; giờ, điểm danh cũ chỉ phần cơ sở mình. Nạp ghi danh không lớp theo co_so; nạp điểm danh
-- cũ ghép em học ở cơ sở của dòng. Dữ liệu giả.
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
create function pg_temp.line(p_res jsonb, p_row integer, p_key text) returns text language sql as
  $$ select r ->> p_key from jsonb_array_elements(p_res -> 'rows') r where (r ->> 'row')::integer = p_row $$;
grant execute on all functions in schema pg_temp to public;

create temp table u (key text primary key, id uuid not null default gen_random_uuid(), cs text not null);
insert into u (key, cs) values ('admin', 'CS5'), ('c5', 'CS5'), ('c4', 'CS4'), ('c1', 'CS1');
grant select on u to authenticated;
create function pg_temp.uid(p_key text) returns uuid language sql stable as $$ select id from u where key = p_key $$;
grant execute on all functions in schema pg_temp to public;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@hcs1109.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@hcs1109.hoamatoan.invalid', (select id from app.branch where code = u.cs), false from u;
insert into app.user_role (user_id, role_code) select id, case key when 'admin' then 'ADMIN' else 'CSKH' end from u;
update app.user_role set is_active = false where role_code = 'ADMIN' and is_active and user_id not in (select id from u);
select pg_temp.sudo($$insert into app.feature_flag (module_code, branch_id, enabled) select 'VAN_HANH_LOP', id, true from app.branch where code in ('CS4', 'CS5')
  on conflict (module_code, branch_id) do update set enabled = true$$);
select pg_temp.sudo($$insert into app.setting_branch (setting_key, branch_id, value, is_active)
  select 'opening_balance_date', id, '2027-01-04', true from app.branch where code in ('CS4', 'CS5')
  on conflict (setting_key, branch_id) do update set value = excluded.value, is_active = true$$);

create function pg_temp.sid(p_ref text) returns uuid language sql stable security definer as
  $$ select id from app.student where legacy_ref = p_ref $$;
create function pg_temp.e(p_ref text) returns app.enrollment language sql security definer as
  $$ select * from app.enrollment where legacy_ref = p_ref $$;
create function pg_temp.bc(p_id uuid) returns text language sql security definer as $$ select code from app.branch where id = p_id $$;
create function pg_temp.bid(p_code text) returns uuid language sql security definer as $$ select id from app.branch where code = p_code $$;
create function pg_temp.mon() returns text language sql security definer as
  $$ select name from app.catalog_item where catalog_code = 'SUBJECT' and is_active order by sort_order limit 1 $$;
-- Mã học sinh trong kết quả danh sách (đọc theo id, không theo tên).
create function pg_temp.list_has(p_res jsonb, p_ref text) returns boolean language sql security definer as
  $$ select exists (select from jsonb_array_elements(p_res -> 'rows') r where (r ->> 'id')::uuid = pg_temp.sid(p_ref)) $$;
create function pg_temp.hours(p_rec jsonb, p_ref text) returns text language sql security definer as
  $$ select r ->> 'hours_left' from jsonb_array_elements(p_rec -> 'enrollments') r where (r ->> 'id')::uuid = (pg_temp.e(p_ref)).id $$;
grant execute on all functions in schema pg_temp to public;

-- Nền (Admin): bốn em hồ sơ CS4 cùng phụ huynh; lớp CS5, CS4.
set local role authenticated;
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');
select is((select app.import_records('PHU_HUYNH', '[{"row":2,"ma_cu":"PH1109-4","ho_ten":"Phụ huynh giả","sdt":"0901109004","co_so":"CS4"}]'::jsonb, true, 'ph.csv')
          ->> 'imported'), '1', 'Phụ huynh nền nạp được');
select is((select app.import_records('HOC_SINH', '[
 {"row":2,"ma_cu":"HS1109-A","ho_ten":"Em Hcs1109 An","ngay_sinh":"2014-01-01","sdt_ph":"0901109004","khoi":"6","co_so":"CS4"},
 {"row":3,"ma_cu":"HS1109-B","ho_ten":"Em Hcs1109 Binh","ngay_sinh":"2013-01-01","sdt_ph":"0901109004","khoi":"7","co_so":"CS4"},
 {"row":4,"ma_cu":"HS1109-C","ho_ten":"Em Hcs1109 Cuc","ngay_sinh":"2012-01-01","sdt_ph":"0901109004","khoi":"8","co_so":"CS4"},
 {"row":5,"ma_cu":"HS1109-D","ho_ten":"Em Hcs1109 Dung","ngay_sinh":"2011-01-01","sdt_ph":"0901109004","khoi":"9","co_so":"CS4"}]'::jsonb, true, 'hs.csv')
          ->> 'imported'), '4', 'Học sinh nền nạp được');
select is((select app.import_training_records('LOP', '[
 {"row":2,"ma_lop_cu":"L1109-5","loai_lop":"Lớp chung","mon":"Toán","khoi":"6","lich_hoc":"Thứ 2 (18h00-19h30)","ngay_khai_giang":"2026-07-18","tinh_trang":"Đang chạy","co_so":"CS5","phan_loai":"CB","trinh_do":"A","so_buoi":"10","nam_hoc":"2627"},
 {"row":3,"ma_lop_cu":"L1109-4","loai_lop":"Lớp chung","mon":"Toán","khoi":"6","lich_hoc":"Thứ 2 (18h00-19h30)","ngay_khai_giang":"2026-07-18","tinh_trang":"Đang chạy","co_so":"CS4","phan_loai":"CB","trinh_do":"A","so_buoi":"10","nam_hoc":"2627"}]'::jsonb, true, 'lop.csv')
          ->> 'imported'), '2', 'Lớp nền nạp được');

create function pg_temp.gd(p_n integer, p_over jsonb default '{}'::jsonb) returns jsonb language sql as $$
  select jsonb_build_object('row', p_n, 'hoc_sinh_ma_cu', 'HS1109-A', 'ma_lop_cu', 'L1109-5', 'tinh_trang_moi', 'Đang học', 'ngay_vao_lop', '2026-08-01',
    'thoi_luong_buoi', '1.5', 'gio_du_kien', '30', 'gio_da_hoc', '12', 'gio_con_lai', '18', 'hoc_phi_con_du_dong', '1800000') || p_over $$;
grant execute on all functions in schema pg_temp to public;
create temp table gd (j jsonb);
grant all on gd to public;
insert into gd select app.import_training_records('GHI_DANH', jsonb_build_array(
  -- Em A: hồ sơ CS4, học lớp CS5 và lớp CS4.
  pg_temp.gd(2, '{"ma_ghi_danh_cu":"GD1109-A5"}'),
  pg_temp.gd(3, '{"ma_ghi_danh_cu":"GD1109-A4","ma_lop_cu":"L1109-4"}'),
  -- Em B: chỉ ghi danh Dừng ở lớp CS5.
  pg_temp.gd(4, '{"ma_ghi_danh_cu":"GD1109-B5","hoc_sinh_ma_cu":"HS1109-B","tinh_trang_moi":"Dừng","ngay_dung":"2026-11-20","ly_do_dung":"Khó khăn tài chính","gio_da_hoc":"30","gio_con_lai":"0","hoc_phi_con_du_dong":"0"}'),
  -- Em D: Chờ xếp lớp không lớp, cột co_so CS5 (N2).
  pg_temp.gd(5, jsonb_build_object('ma_ghi_danh_cu', 'GD1109-D5', 'hoc_sinh_ma_cu', 'HS1109-D', 'ma_lop_cu', '', 'tinh_trang_moi', 'Chờ xếp lớp', 'mon', pg_temp.mon(),
    'thoi_luong_buoi', '', 'gio_du_kien', '', 'gio_da_hoc', '', 'gio_con_lai', '', 'hoc_phi_con_du_dong', '0', 'co_so', 'CS5')),
  -- Bị chặn: co_so sai mã (N2).
  pg_temp.gd(6, jsonb_build_object('ma_ghi_danh_cu', 'GD1109-SAI', 'hoc_sinh_ma_cu', 'HS1109-C', 'ma_lop_cu', '', 'tinh_trang_moi', 'Chờ xếp lớp', 'mon', pg_temp.mon(),
    'thoi_luong_buoi', '', 'gio_du_kien', '', 'gio_da_hoc', '', 'gio_con_lai', '', 'hoc_phi_con_du_dong', '0', 'co_so', 'CS99')),
  -- Em C: Dừng lớp không có, không cột co_so: theo cơ sở học sinh như cũ.
  pg_temp.gd(7, '{"ma_ghi_danh_cu":"GD1109-C","hoc_sinh_ma_cu":"HS1109-C","ma_lop_cu":"L1109-KHONG","tinh_trang_moi":"Dừng","ngay_dung":"2026-11-20","ly_do_dung":"Khó khăn tài chính","gio_da_hoc":"30","gio_con_lai":"0","hoc_phi_con_du_dong":"0"}')),
  true, 'gd.csv');

-- ================= N2: ghi danh không lớp theo cột co_so =================
select is(pg_temp.line((select j from gd), 5, 'status'), 'HOP_LE', 'N2: Chờ xếp lớp không lớp có co_so nạp được');
select is(pg_temp.bc((pg_temp.e('GD1109-D5')).branch_id), 'CS5', 'N2: ghi danh không lớp theo cột co_so của tệp, không theo hồ sơ (CS4)');
select is(pg_temp.line((select j from gd), 6, 'error_code'), 'HMT_NAP_CO_SO_SAI', 'N2 bị chặn: co_so sai mã');
select is(pg_temp.line((select j from gd), 7, 'status'), 'HOP_LE', 'N2: Dừng lớp không có, trống co_so vẫn nạp');
select is(pg_temp.bc((pg_temp.e('GD1109-C')).branch_id), 'CS4', 'N2: trống co_so thì theo cơ sở học sinh như cũ');
select is(pg_temp.bc((pg_temp.e('GD1109-A5')).branch_id), 'CS5', 'N2: có lớp thì vẫn theo cơ sở lớp (mig 947)');

-- ================= N1: nạp Điểm danh cũ ghép em học ở cơ sở của dòng =================
create function pg_temp.b(p_n integer, p_over jsonb default '{}'::jsonb) returns jsonb language sql as $$
  select jsonb_build_object('row', p_n, 'co_so', 'CS5', 'hoc_sinh_ma_cu', 'HS1109-A', 'ngay', '2026-09-10', 'gio_bat_dau', '17:30',
    'mon', 'DAI', 'loai_buoi', 'Học chính', 'giao_vien', 'Cô giả', 'ten_lop_cu', 'Lớp riêng giả', 'ky_hieu', 'x', 'ghi_chu', 'Ghi chú giả') || p_over $$;
grant execute on all functions in schema pg_temp to public;
create temp table dd (j jsonb);
grant all on dd to public;
insert into dd select app.import_legacy_attendance('BUOI', 'dd1109.xlsx', jsonb_build_array(
  pg_temp.b(2),
  pg_temp.b(3, '{"co_so":"CS4","ngay":"2026-09-11"}'),
  pg_temp.b(4, '{"hoc_sinh_ma_cu":"HS1109-C"}')), false);
select is(pg_temp.line((select j from dd), 2, 'status'), 'TAO', 'N1: em hồ sơ CS4 có ghi danh CS5, dòng CS5 ghép được');
select is(pg_temp.line((select j from dd), 3, 'status'), 'TAO', 'N1: dòng cơ sở tiếp nhận vẫn ghép như cũ');
select is(pg_temp.line((select j from dd), 4, 'error_code'), 'HMT_NAP_KHAC_CO_SO', 'N1 bị chặn: em không có ghi danh ở cơ sở của dòng');

-- ================= H1, H2, H3: nhân viên phạm vi Cơ sở =================
select pg_temp.sudo($$update app.permission set scope_code = 'CO_SO' where role_code = 'CSKH' and module_code = 'STUDENT' and action_code = 'XEM'$$);
select pg_temp.claims(pg_temp.uid('c5'), 'aal1');
create temp table r (k text primary key, j jsonb);
grant all on r to public;
insert into r values ('list5', app.list_students('{"search":"hcs1109"}'::jsonb, 'code_asc', 50, 0));
select ok(pg_temp.list_has((select j from r where k = 'list5'), 'HS1109-A'), 'H1: CS5 thấy em hồ sơ CS4 đang học ở CS5');
select ok(pg_temp.list_has((select j from r where k = 'list5'), 'HS1109-D'), 'H1: CS5 thấy em Chờ xếp lớp ở CS5');
select ok(not pg_temp.list_has((select j from r where k = 'list5'), 'HS1109-B'), 'H1 chặn: em chỉ Dừng ở CS5 không vào danh sách');
select ok(not pg_temp.list_has((select j from r where k = 'list5'), 'HS1109-C'), 'H1 chặn: em không học ở CS5 không thấy');
select is((app.student_group_counts('{"search":"hcs1109"}'::jsonb, array['status']) ->> 'total'), '2', 'H1: đếm nhóm cùng phạm vi danh sách');
select ok(pg_temp.sid('HS1109-A') in (select app.search_match_student_ids('hcs1109')), 'H1: ô tìm chung ra em học ở CS5');
select ok(pg_temp.sid('HS1109-C') not in (select app.search_match_student_ids('hcs1109')), 'H1 chặn: ô tìm chung không ra em ngoài cơ sở');
select is((select count(*)::int from app.studying_student_ids(array[pg_temp.bid('CS4')], false)), 0,
  'Chặn dò: nhân sự CS5 hỏi tập em học ở CS4 nhận rỗng (Ra soát 15:31)');
select ok(not app.student_studying_in(pg_temp.sid('HS1109-A'), array[pg_temp.bid('CS4')], false),
  'Chặn dò: nhân sự CS5 hỏi em có học ở CS4 không nhận false');
select ok(pg_temp.sid('HS1109-A') in (select app.studying_student_ids(array[pg_temp.bid('CS5')], true)),
  'Đúng: nhân sự CS5 hỏi tập em học ở CS5 có em A');

select is(pg_temp.err(format('select app.get_student_record(%L)', pg_temp.sid('HS1109-A'))), 'KHONG_LOI', 'H2: CS5 mở được hồ sơ em học ở CS5');
select is(pg_temp.err(format('select app.get_student_record(%L)', pg_temp.sid('HS1109-B'))), 'KHONG_LOI', 'H2: CS5 mở được hồ sơ em Dừng ở CS5');
select is(pg_temp.err(format('select app.get_student_record(%L)', pg_temp.sid('HS1109-C'))), 'HMT_KHONG_CO_QUYEN', 'H2 chặn: em không có ghi danh ở CS5');
select is(pg_temp.err(format('select app.student_summary_base(%L)', pg_temp.sid('HS1109-A'))), 'KHONG_LOI', 'H2: tóm tắt 360 mở được');
select is(pg_temp.err(format('select app.student_summary_base(%L)', pg_temp.sid('HS1109-C'))), 'HMT_KHONG_CO_QUYEN', 'H2 chặn: tóm tắt 360 em ngoài cơ sở');
select ok(app.can_see_note_target('STUDENT', pg_temp.sid('HS1109-A')), 'H2: xem ghi chú em học ở CS5');
select ok(not app.can_see_note_target('STUDENT', pg_temp.sid('HS1109-C')), 'H2 chặn: ghi chú em ngoài cơ sở');
select is((select count(*)::int from app.student where id = pg_temp.sid('HS1109-A')), 1, 'H2: RLS đọc thẳng được em học ở CS5');
select is((select count(*)::int from app.student where id = pg_temp.sid('HS1109-C')), 0, 'H2 chặn: RLS không đọc em ngoài cơ sở');

insert into r values ('rec5', app.get_student_record(pg_temp.sid('HS1109-A')));
select ok(pg_temp.hours((select j from r where k = 'rec5'), 'GD1109-A5') is not null, 'H3: thấy giờ còn lại ghi danh tại CS5');
select is(pg_temp.hours((select j from r where k = 'rec5'), 'GD1109-A4'), null::text, 'H3 chặn: không thấy giờ ghi danh tại CS4');
select is((app.student_legacy_attendance(pg_temp.sid('HS1109-A')) ->> 'total'), '1', 'H3: điểm danh cũ chỉ dòng CS5');
select is((app.student_legacy_attendance_tab(pg_temp.sid('HS1109-A')) -> 'kinds' ->> 'private'), '1', 'H3: tab Điểm danh cũ chỉ dòng CS5');
select is((select count(*)::int from app.legacy_attendance_history where student_id = pg_temp.sid('HS1109-A')), 1, 'H3: RLS điểm danh cũ chỉ dòng CS5');
select is(pg_temp.err(format('select app.student_legacy_attendance(%L)', pg_temp.sid('HS1109-C'))), 'HMT_KHONG_CO_QUYEN', 'H2 chặn: điểm danh cũ em ngoài cơ sở');

-- Cơ sở tiếp nhận (CS4) thấy đủ như cũ.
select pg_temp.claims(pg_temp.uid('c4'), 'aal1');
insert into r values ('rec4', app.get_student_record(pg_temp.sid('HS1109-A')));
select ok(pg_temp.hours((select j from r where k = 'rec4'), 'GD1109-A5') is not null, 'H3: cơ sở tiếp nhận vẫn thấy giờ ghi danh cơ sở khác');
select is((app.student_legacy_attendance(pg_temp.sid('HS1109-A')) ->> 'total'), '2', 'H3: cơ sở tiếp nhận thấy mọi dòng điểm danh cũ');
insert into r values ('list4', app.list_students('{"search":"hcs1109"}'::jsonb, 'code_asc', 50, 0));
select ok(pg_temp.list_has((select j from r where k = 'list4'), 'HS1109-C'), 'H4: cơ sở tiếp nhận vẫn thấy em của mình');

-- Cơ sở không liên quan (CS1) bị chặn.
select pg_temp.claims(pg_temp.uid('c1'), 'aal1');
select is(pg_temp.err(format('select app.get_student_record(%L)', pg_temp.sid('HS1109-A'))), 'HMT_KHONG_CO_QUYEN', 'H2 chặn: cơ sở không có ghi danh không mở được');
insert into r values ('list1', app.list_students('{"search":"hcs1109"}'::jsonb, 'code_asc', 50, 0));
select ok(not pg_temp.list_has((select j from r where k = 'list1'), 'HS1109-A'), 'H1 chặn: cơ sở không có ghi danh không thấy trong danh sách');

-- Admin (toàn hệ thống) lọc cơ sở CS5 thấy em học ở CS5.
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');
insert into r values ('listA', app.list_students(jsonb_build_object('search', 'hcs1109', 'branch_id', pg_temp.bid('CS5')), 'code_asc', 50, 0));
select ok(pg_temp.list_has((select j from r where k = 'listA'), 'HS1109-A'), 'H1: lọc «CS5» tính em hồ sơ cơ sở khác đang học ở CS5');
select ok(not pg_temp.list_has((select j from r where k = 'listA'), 'HS1109-C'), 'H1 chặn: lọc «CS5» không ra em không học ở CS5');

select * from finish();
rollback;
