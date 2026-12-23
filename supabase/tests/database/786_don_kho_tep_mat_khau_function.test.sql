-- G-DON-KHO PR3, migration 786: mật khẩu dùng chung giữa lịch dọn kho và Function. Dữ liệu giả; không gọi mạng thật (địa chỉ 127.0.0.1:1).
begin;
create extension if not exists pgtap with schema extensions;
select no_plan();

-- Quyền: bảng mật khẩu không ai đọc/ghi (kể cả service_role, authenticated); hàm đặt token không ai chạy (chỉ chủ cơ sở dữ liệu).
select ok(not has_table_privilege('authenticated', 'app.file_cleanup_secret', 'select')
          and not has_table_privilege('service_role', 'app.file_cleanup_secret', 'select')
          and not has_table_privilege('anon', 'app.file_cleanup_secret', 'select')
          and not has_table_privilege('authenticated', 'app.file_cleanup_secret', 'insert')
          and not has_table_privilege('service_role', 'app.file_cleanup_secret', 'insert'), 'Bảng mật khẩu: không vai trò nào đọc hay ghi');
select ok((select relrowsecurity from pg_class where oid = 'app.file_cleanup_secret'::regclass), 'Bảng mật khẩu bật RLS');
select ok(not has_function_privilege('anon', 'app.file_cleanup_set_token(text)', 'execute')
          and not has_function_privilege('authenticated', 'app.file_cleanup_set_token(text)', 'execute')
          and not has_function_privilege('service_role', 'app.file_cleanup_set_token(text)', 'execute'), 'Đặt mật khẩu: chỉ chủ cơ sở dữ liệu');

-- Đặt mật khẩu: quá ngắn bị chặn, đủ dài lưu một dòng, đặt lại thay giá trị (vẫn một dòng).
select throws_ok($$select app.file_cleanup_set_token('ngan')$$, 'P0001', 'Mật khẩu quá ngắn.', 'Mật khẩu ngắn hơn 32 ký tự bị chặn');
select throws_ok($$select app.file_cleanup_set_token(null)$$, 'P0001', 'Mật khẩu quá ngắn.', 'Mật khẩu rỗng bị chặn');
select is((select count(*)::int from app.file_cleanup_secret), 0, 'Chưa có dòng mật khẩu');

-- Lịch: thứ tự kiểm TAT → DIA_CHI_SAI → CHUA_CO_TOKEN → DA_GOI.
select is(app.file_cleanup_tick(), 'TAT', 'Chưa điền địa chỉ: tắt');
update app.setting_def set value = 'https://evil.example/functions/v1/login' where key = 'file_cleanup_url';
select is(app.file_cleanup_tick(), 'DIA_CHI_SAI', 'Địa chỉ sai: không gọi (kể cả khi đã có mật khẩu)');
update app.setting_def set value = 'http://127.0.0.1:1/functions/v1/file-cleanup' where key = 'file_cleanup_url';
select is(app.file_cleanup_tick(), 'CHUA_CO_TOKEN', 'Địa chỉ đúng, chưa có mật khẩu: không gọi, không gửi gì');
select is((select count(*)::int from net.http_request_queue), 0, 'Chưa có mật khẩu thì không có yêu cầu nào vào hàng đợi mạng');
select lives_ok($$select app.file_cleanup_set_token(repeat('k', 40))$$, 'Đặt mật khẩu đủ dài');
select is((select count(*)::int from app.file_cleanup_secret), 1, 'Có đúng một dòng mật khẩu');
select is(app.file_cleanup_tick(), 'DA_GOI', 'Có mật khẩu: gọi');
select is((select count(*)::int from net.http_request_queue
           where headers ->> 'x-file-cleanup-token' = repeat('k', 40)), 1, 'Yêu cầu gửi đi mang header x-file-cleanup-token đúng mật khẩu');
select lives_ok($$select app.file_cleanup_set_token(repeat('z', 40))$$, 'Đổi mật khẩu');
select is((select count(*)::int from app.file_cleanup_secret), 1, 'Đổi mật khẩu vẫn một dòng');
select is((select token from app.file_cleanup_secret), repeat('z', 40), 'Mật khẩu mới thay mật khẩu cũ');

select * from finish();
rollback;
