-- Migration 1132: QT-03 Quản trị đặt và sửa tên đăng nhập (app.admin_change_username). Mỗi luật có ca đúng và ca bị chặn. Dữ liệu giả.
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
create temp table u (key text primary key, id uuid not null default gen_random_uuid());
insert into u (key) values ('admin'), ('sales1'), ('nv1'), ('nv2'), ('trong'), ('hs1'), ('ph1');
grant select on u to authenticated;
create function pg_temp.uid(p_key text) returns uuid language sql stable as $$ select id from u where key = p_key $$;
grant execute on all functions in schema pg_temp to public;
insert into auth.users (id, aud, role, email, encrypted_password) select id, 'authenticated', 'authenticated', key || '@u1132.hoamatoan.invalid', 'băm-giả' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password, username, student_code, parent_code)
select id, 'Giả ' || key, key || '@u1132.hoamatoan.invalid', (select id from app.branch where code = 'CS1'), false,
       case key when 'admin' then 'qt.u1132' when 'sales1' then 'sale.u1132' when 'nv1' then 'nv.mot.u1132' when 'nv2' then 'nv.hai.u1132' else null end,
       case key when 'hs1' then 'HS991132' else null end,
       case key when 'ph1' then 'PH991132' else null end
  from u;
insert into app.user_role (user_id, role_code)
select u.id, v.role from u join (values ('admin', 'ADMIN'), ('sales1', 'SALES'), ('nv1', 'SALES'), ('nv2', 'TEACHER'), ('trong', 'SALES'), ('hs1', 'STUDENT'), ('ph1', 'PARENT')) v(k, role) on v.k = u.key;
update app.user_role set is_active = false where role_code = 'ADMIN' and is_active and user_id not in (select id from u);

-- ============ Quyền: chỉ Quản trị ============
select pg_temp.claims(pg_temp.uid('sales1'), 'aal1');
select is(pg_temp.err($$select app.admin_change_username(pg_temp.uid('nv1'), 'ten.moi.u1132')$$), 'HMT_KHONG_CO_QUYEN', 'Chặn: Tuyển sinh không sửa tên đăng nhập');
-- Hai bước: theo tham số bật/tắt (mig 472, mặc định tắt), cùng luật với Sửa email (app.assert_account_admin); không kiểm riêng ở đây.
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');

-- ============ Luật a, b: không tự sửa; chỉ tài khoản nhân sự ============
select is(pg_temp.err($$select app.admin_change_username(pg_temp.uid('admin'), 'qt.moi.u1132')$$), 'HMT_KHONG_TU_DOI_TEN_DANG_NHAP', 'Chặn: Quản trị tự sửa tên đăng nhập của mình');
select is(pg_temp.err($$select app.admin_change_username(pg_temp.uid('hs1'), 'hoc.sinh.u1132')$$), 'HMT_KHONG_TIM_THAY', 'Chặn: tài khoản học sinh');
select is(pg_temp.err($$select app.admin_change_username(pg_temp.uid('ph1'), 'phu.huynh.u1132')$$), 'HMT_KHONG_TIM_THAY', 'Chặn: tài khoản phụ huynh');
select is(pg_temp.err($$select app.admin_change_username(gen_random_uuid(), 'khong.co.u1132')$$), 'HMT_KHONG_TIM_THAY', 'Chặn: tài khoản không có');

-- ============ Luật c: dạng tên (dấu cách, ký tự lạ, chữ có dấu, độ dài, bắt đầu bằng chữ) ============
select is(pg_temp.err($$select app.admin_change_username(pg_temp.uid('nv1'), 'nv mot')$$), 'HMT_TEN_DANG_NHAP_SAI', 'Chặn: có dấu cách ở giữa');
select is(pg_temp.err($$select app.admin_change_username(pg_temp.uid('nv1'), 'nv@mot')$$), 'HMT_TEN_DANG_NHAP_SAI', 'Chặn: ký tự lạ');
select is(pg_temp.err($$select app.admin_change_username(pg_temp.uid('nv1'), 'toán.một')$$), 'HMT_TEN_DANG_NHAP_SAI', 'Chặn: chữ có dấu');
select is(pg_temp.err($$select app.admin_change_username(pg_temp.uid('nv1'), '1nvmot')$$), 'HMT_TEN_DANG_NHAP_SAI', 'Chặn: bắt đầu bằng số');
select is(pg_temp.err($$select app.admin_change_username(pg_temp.uid('nv1'), 'a')$$), 'HMT_TEN_DANG_NHAP_SAI', 'Chặn: ngắn hơn 2 ký tự');
select is(pg_temp.err($$select app.admin_change_username(pg_temp.uid('nv1'), '')$$), 'HMT_TEN_DANG_NHAP_SAI', 'Chặn: để trống');

-- ============ Luật d, e: trùng người khác (không phân biệt hoa thường); trùng tên hiện tại ============
select is(pg_temp.err($$select app.admin_change_username(pg_temp.uid('nv1'), 'NV.Hai.U1132')$$), 'HMT_TEN_DANG_NHAP_TRUNG', 'Chặn: trùng tên của người khác, khác hoa thường');
select is(pg_temp.err($$select app.admin_change_username(pg_temp.uid('nv1'), ' NV.Mot.u1132 ')$$), 'HMT_KHONG_THAY_DOI', 'Chặn: trùng tên hiện tại (khác hoa thường, có khoảng trắng hai đầu)');

-- ============ Đúng: sửa tên đã có; đặt tên cho tài khoản trống ============
insert into auth.sessions (id, user_id) values (gen_random_uuid(), pg_temp.uid('nv1'));
create temp table truoc as
  select session_version, must_change_password, (select encrypted_password from auth.users where id = pg_temp.uid('nv1')) pw
    from app.user_account where id = pg_temp.uid('nv1');
select is(app.admin_change_username(pg_temp.uid('nv1'), '  Toan.Mot.U1132 '), 'nv.mot.u1132', 'Đúng: sửa tên đăng nhập, trả tên cũ');
select is((select username from app.user_account where id = pg_temp.uid('nv1')), 'toan.mot.u1132', 'Tên mới lưu viết thường, bỏ khoảng trắng hai đầu');
select is((select count(*)::int from auth.sessions where user_id = pg_temp.uid('nv1')), 1, 'Không thu hồi phiên: người đang dùng không bị đăng xuất');
select is((select session_version from app.user_account where id = pg_temp.uid('nv1')), (select session_version from truoc), 'Không đổi số phiên bản phiên');
select is((select encrypted_password from auth.users where id = pg_temp.uid('nv1')), (select pw from truoc), 'Không đổi mật khẩu');
select is((select must_change_password from app.user_account where id = pg_temp.uid('nv1')), (select must_change_password from truoc), 'Không bắt đổi mật khẩu');
select is((select login_name from app.user_account where id = pg_temp.uid('nv1')), 'nv1@u1132.hoamatoan.invalid', 'Email đăng nhập giữ nguyên');
select ok(exists (select from app.audit_log where action = 'U' and record_id = pg_temp.uid('nv1')
                    and changes::text like '%username%' and changes::text like '%toan.mot.u1132%'), 'Nhật ký ghi thay đổi tên đăng nhập');
select is(pg_temp.err($$select app.admin_change_username(pg_temp.uid('nv2'), 'nv.mot.u1132')$$), null, 'Đúng: tên cũ đã nhả thì người khác dùng được');
select is(app.admin_change_username(pg_temp.uid('trong'), 'trong.u1132'), null, 'Đúng: đặt tên cho tài khoản chưa có, trả null');
select is((select username from app.user_account where id = pg_temp.uid('trong')), 'trong.u1132', 'Đã lưu tên cho tài khoản trống');

-- ============ Sửa tay vẫn bị chặn; cờ không lọt ra ngoài hàm ============
select is(pg_temp.err($$update app.user_account set username = 'tay.u1132' where id = pg_temp.uid('nv1')$$), 'HMT_TEN_DANG_NHAP_KHONG_DOI', 'Chặn: sửa tay tên đăng nhập bằng UPDATE');
select is(coalesce(current_setting('hmt.username_change', true), ''), '', 'Cờ sửa tên đã tắt sau khi hàm chạy');
select is(pg_temp.err($$select app.admin_set_username(pg_temp.uid('nv2'), 'dat.lai.u1132')$$), 'HMT_TEN_DANG_NHAP_KHONG_DOI', 'Hàm đặt một lần cũ (mig 074) vẫn chặn tài khoản đã có tên');

select * from finish();
rollback;
