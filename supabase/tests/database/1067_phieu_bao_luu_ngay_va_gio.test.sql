-- Mig 1067 (Soi UX CSKH dòng 30): app.hold_task_summary cho người duyệt phiếu Bảo lưu thấy ngày bắt đầu, ngày học lại, giờ còn giữ.
-- Dựng nền như bài 1043 (ghi danh đầu kỳ có giờ còn). Dữ liệu giả.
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
grant execute on all functions in schema pg_temp to public;

create temp table u (key text primary key, id uuid not null default gen_random_uuid());
insert into u (key) values ('admin'), ('qlcs5'), ('qlcs1');
grant select on u to authenticated;
create function pg_temp.uid(p_key text) returns uuid language sql stable as $$ select id from u where key = p_key $$;
grant execute on all functions in schema pg_temp to public;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@p1067.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@p1067.hoamatoan.invalid', (select id from app.branch where code = case when u.key = 'qlcs1' then 'CS1' else 'CS5' end), false from u;
insert into app.user_role (user_id, role_code)
select id, case key when 'admin' then 'ADMIN' else 'BRANCH_MANAGER' end from u;
update app.user_role set is_active = false where role_code = 'ADMIN' and is_active and user_id not in (select id from u);
select pg_temp.sudo($$insert into app.feature_flag (module_code, branch_id, enabled) select 'VAN_HANH_LOP', id, true from app.branch where code = 'CS5'
  on conflict (module_code, branch_id) do update set enabled = true$$);
select pg_temp.sudo($$insert into app.setting_branch (setting_key, branch_id, value, is_active)
  select 'opening_balance_date', id, '2027-01-04', true from app.branch where code = 'CS5'
  on conflict (setting_key, branch_id) do update set value = excluded.value, is_active = true$$);
set local role authenticated;
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');

-- Nền: phụ huynh, học sinh, lớp, ghi danh đầu kỳ còn giờ.
select is((select app.import_records('PHU_HUYNH', '[{"row":2,"ma_cu":"PH1067-1","ho_ten":"Phụ huynh giả","sdt":"0900106701","co_so":"CS5"}]'::jsonb, true, 'ph.csv')
          ->> 'imported'), '1', 'Phụ huynh nền nạp được');
select is((select app.import_records('HOC_SINH', '[
 {"row":2,"ma_cu":"HS1067-1","ho_ten":"Em Giả Một","ngay_sinh":"2014-01-01","sdt_ph":"0900106701","khoi":"6","co_so":"CS5"}]'::jsonb, true, 'hs.csv')
          ->> 'imported'), '1', 'Học sinh nền nạp được');
select is((select app.import_training_records('LOP', '[
 {"row":2,"ma_lop_cu":"L1067-A","loai_lop":"Lớp chung","mon":"Toán","khoi":"6","lich_hoc":"Thứ 2 (18h00-19h30)","ngay_khai_giang":"2026-07-18","tinh_trang":"Đang chạy","co_so":"CS5","phan_loai":"CB","trinh_do":"A","so_buoi":"10","nam_hoc":"2627"}]'::jsonb, true, 'lop.csv')
          ->> 'imported'), '1', 'Lớp nền nạp được');
select is((select app.import_training_records('GHI_DANH', '[
 {"row":2,"hoc_sinh_ma_cu":"HS1067-1","ma_lop_cu":"L1067-A","ma_ghi_danh_cu":"GD1067-1","tinh_trang_moi":"Đang học","ngay_vao_lop":"2026-08-01",
  "thoi_luong_buoi":"1.5","gio_du_kien":"30","gio_da_hoc":"12","gio_con_lai":"18","hoc_phi_con_du_dong":"1800000"}]'::jsonb, true, 'gd.csv')
          ->> 'imported'), '1', 'Ghi danh nền nạp được');

-- Ba ticket (mỗi ticket một phiếu mở, ticket_task_one_open_idx) và ba phiếu Bảo lưu (chèn bằng quyền chủ): mang ngày (968), cũ chỉ số tháng, đã thực hiện có bản ghi thật.
reset role;
insert into app.ticket (code, ticket_type, branch_id, title, description, channel_code, category_code, priority_code, status_code,
                        parent_id, student_id, response_due_at, resolve_due_at)
select 'TK1067-' || n, 'DN', b.id, 'Đề nghị giả bảo lưu', 'Giả', 'X',
       (select c.code from app.ticket_category c order by c.code limit 1), 'THUONG', 'DANG_XU_LY',
       (select s.parent_id from app.student s where s.legacy_ref = 'HS1067-1'), (select s.id from app.student s where s.legacy_ref = 'HS1067-1'),
       now() + interval '2 days', now() + interval '2 days'
  from app.branch b, generate_series(1, 3) n where b.code = 'CS5';
create function pg_temp.en() returns uuid language sql stable security definer as $$ select id from app.enrollment where legacy_ref = 'GD1067-1' $$;
insert into app.enrollment_hold (enrollment_id, student_id, branch_id, kind_code, months, start_date, end_date, return_status_code,
                                 reason_code, status_code, approved_at)
select e.id, e.student_id, e.branch_id, 'MOI', 1, date '2027-02-01', date '2027-03-01', 'DANG_HOC',
       (select code from app.catalog_item where catalog_code = 'HOLD_REASON' order by sort_order limit 1), 'DANG_BAO_LUU', now()
  from app.enrollment e where e.legacy_ref = 'GD1067-1';
insert into app.ticket_task (code, ticket_id, branch_id, task_type, status_code, reason, payload, result, levels)
select v.code, t.id, t.branch_id, 'BAO_LUU', v.status, 'Giả', v.payload, v.result, array['TRUONG_CO_SO']
  from app.ticket t,
       (values ('PNV1067-NGAY', 'CHO_DUYET', jsonb_build_object('enrollment_id', pg_temp.en(), 'start_date', '2027-01-11', 'return_date', '2027-02-08'), null::jsonb),
               ('PNV1067-THANG', 'CHO_DUYET', jsonb_build_object('enrollment_id', pg_temp.en(), 'months', 1), null::jsonb),
               ('PNV1067-XONG', 'DA_THUC_HIEN', jsonb_build_object('enrollment_id', pg_temp.en(), 'months', 1),
                jsonb_build_object('hold_id', (select id from app.enrollment_hold where enrollment_id = pg_temp.en()))))
       as v (code, status, payload, result)
 where t.code = 'TK1067-' || case v.code when 'PNV1067-NGAY' then 1 when 'PNV1067-THANG' then 2 else 3 end;
create function pg_temp.pk(p_code text) returns uuid language sql stable security definer as $$ select id from app.ticket_task where code = p_code $$;
create function pg_temp.sm(p_code text) returns jsonb language sql as $$ select app.hold_task_summary(pg_temp.pk(p_code)) $$;
create function pg_temp.bal() returns numeric language sql stable security definer as $$ select app.enrollment_hours_balance(pg_temp.en()) $$;
grant execute on all functions in schema pg_temp to public;
set local role authenticated;

-- ================= R-V2-24: người duyệt thấy đủ ngày và giờ =================
select pg_temp.claims(pg_temp.uid('qlcs5'), 'aal1');
select is(pg_temp.sm('PNV1067-NGAY') ->> 'source', 'PHIEU', 'Phiếu mang ngày (968): ngày lấy từ phiếu');
select is(pg_temp.sm('PNV1067-NGAY') ->> 'start_date', '2027-01-11', 'Phiếu mang ngày: có ngày bắt đầu');
select is(pg_temp.sm('PNV1067-NGAY') ->> 'return_date', '2027-02-08', 'Phiếu mang ngày: có ngày học lại');
select is((pg_temp.sm('PNV1067-NGAY') ->> 'remaining_hours')::numeric, pg_temp.bal(), 'R-GD-09: giờ còn giữ bằng đúng số giờ còn của ghi danh');
select ok((pg_temp.sm('PNV1067-NGAY') ->> 'remaining_hours')::numeric > 0, 'Giờ còn giữ lớn hơn 0 với ghi danh còn giờ');
select is(pg_temp.sm('PNV1067-THANG') ->> 'source', 'SO_THANG', 'Phiếu cũ chỉ có số tháng: nói rõ là chưa có ngày');
select ok(pg_temp.sm('PNV1067-THANG') -> 'start_date' = 'null'::jsonb, 'Phiếu cũ chưa thực hiện: không bịa ngày bắt đầu');
select is(pg_temp.sm('PNV1067-THANG') ->> 'months', '1', 'Phiếu cũ: trả số tháng');
select is(pg_temp.sm('PNV1067-XONG') ->> 'source', 'BAN_GHI', 'Phiếu đã thực hiện: ngày lấy từ bản bảo lưu thật');
select is(pg_temp.sm('PNV1067-XONG') ->> 'start_date', '2027-02-01', 'Phiếu đã thực hiện: ngày bắt đầu của bản ghi');
select is(pg_temp.sm('PNV1067-XONG') ->> 'return_date', '2027-03-01', 'Phiếu đã thực hiện: ngày học lại của bản ghi');
select is(pg_temp.sm('PNV1067-XONG') ->> 'hold_status', 'DANG_BAO_LUU', 'Phiếu đã thực hiện: tình trạng bảo lưu');

-- ================= Chặn: phạm vi và quyền =================
select is(pg_temp.err($$select app.hold_task_summary(gen_random_uuid())$$), 'HMT_KHONG_TIM_THAY', 'Chặn: phiếu không có thì báo không tìm thấy');
select pg_temp.claims(pg_temp.uid('qlcs1'), 'aal1');
select isnt(pg_temp.err($$select pg_temp.sm('PNV1067-NGAY')$$), 'KHONG_LOI', 'Chặn: Trưởng cơ sở khác (CS1) không xem phiếu CS5');

-- ================= Chỉ đọc =================
reset role;
select is((select provolatile::text from pg_proc where oid = 'app.hold_task_summary(uuid)'::regprocedure), 's', 'Hàm chỉ đọc (stable)');
select ok(not has_function_privilege('anon', 'app.hold_task_summary(uuid)', 'execute'), 'Khách chưa đăng nhập không gọi được');

select * from finish();
rollback;
