-- Migration 880 (thẻ C-1512-MAT-KHAU-APPS-SCRIPT bước 1): hàng chờ thư cấp tài khoản. Dữ liệu giả.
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
create function pg_temp.sudo(p_sql text) returns void language plpgsql security definer as $$
begin execute p_sql; end $$;
create temp table u (key text primary key, id uuid not null default gen_random_uuid());
insert into u (key) values ('admin'), ('sales'), ('tgt'), ('tgt2'), ('stu'), ('par'), ('tgt3');
grant select on u to authenticated;
create function pg_temp.uid(p_key text) returns uuid language sql stable as $$ select id from pg_temp.u where key = p_key $$;
create function pg_temp.st(p_key text) returns text language sql stable security definer as $$
  select status from app.email_outbox where user_id = pg_temp.uid(p_key) order by created_at desc limit 1 $$;
create function pg_temp.at(p_key text) returns integer language sql stable security definer as $$
  select attempts from app.email_outbox where user_id = pg_temp.uid(p_key) order by created_at desc limit 1 $$;
create function pg_temp.cnt(p_key text) returns integer language sql stable security definer as $$
  select count(*)::int from app.email_outbox where user_id = pg_temp.uid(p_key) $$;
create function pg_temp.claim() returns jsonb language sql security definer as $$ select app.claim_email_outbox() $$;
create function pg_temp.finish(p_id uuid, p_ok boolean, p_err text, p_min integer default null) returns void language sql security definer as
  $$ select app.finish_email_outbox(p_id, p_ok, p_err, p_min) $$;
create function pg_temp.tick() returns text language sql security definer as $$ select app.email_outbox_tick() $$;
grant execute on all functions in schema pg_temp to public;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@m880.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password, student_code, parent_code)
select u.id, 'Giả ' || u.key,
       case u.key when 'stu' then 'hs000880@hocsinh.hoamatoan.edu.vn' when 'par' then 'ph000880@phuhuynh.hoamatoan.edu.vn' else u.key || '@m880.hoamatoan.invalid' end,
       (select id from app.branch where code = 'CS1'), false,
       case u.key when 'stu' then 'HS000880' end, case u.key when 'par' then 'PH000880' end
  from u;
insert into app.user_role (user_id, role_code)
select u.id, v.role from u join (values ('admin', 'ADMIN'), ('sales', 'SALES'), ('tgt', 'SALES'), ('tgt2', 'SALES'), ('tgt3', 'SALES'), ('stu', 'STUDENT'), ('par', 'PARENT')) v (key, role) on v.key = u.key;

-- ================= Khai báo =================
select is((select value from app.setting_def where key = 'email_outbox_url'), 'TAT', 'Mặc định TẮT: chưa điền địa chỉ Function thì không gọi gì');
select is(pg_temp.tick(), 'TAT', 'Lịch: tắt thì không gọi');
select ok(exists (select from cron.job where jobname = 'hmt-email-outbox'), 'Có lịch pg_cron hmt-email-outbox');
select ok(not has_table_privilege('authenticated', 'app.email_outbox_secret', 'select') and not has_table_privilege('service_role', 'app.email_outbox_secret', 'select'),
          'Bảng mật khẩu dùng chung không cấp quyền cho ai');

-- ================= Xếp thư: chỉ Admin; chỉ tài khoản có email thật =================
set local role authenticated;
select pg_temp.claims(pg_temp.uid('sales'), 'aal1');
select is(pg_temp.err($$select app.queue_account_email(pg_temp.uid('tgt'), 'MOI')$$), 'HMT_KHONG_CO_QUYEN', 'Sale KHÔNG xếp thư được');
select is((select count(*)::int from app.email_outbox), 0, 'Sale KHÔNG đọc được hàng chờ');
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');
-- Luật: công tắc gửi thư TẮT thì không xếp thư (Ra soát 04:24).
select is(pg_temp.err($$select app.queue_account_email(pg_temp.uid('tgt'), 'MOI')$$), 'HMT_THU_DANG_TAT', 'Công tắc gửi thư TẮT: không xếp thư, báo mã HMT_THU_DANG_TAT');
select is((select count(*)::int from app.email_outbox), 0, 'Công tắc TẮT: không có dòng nào trong hàng chờ');
reset role;
update app.setting_def set value = 'https://thu-nghiem.example/functions/v1/send-account-link' where key = 'email_outbox_url';
set local role authenticated;
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');
select ok(app.queue_account_email(pg_temp.uid('tgt'), 'MOI') is not null, 'Admin xếp thư cấp tài khoản cho nhân viên (công tắc BẬT)');
select is(pg_temp.err($$select app.queue_account_email(pg_temp.uid('stu'), 'MOI')$$), 'HMT_EMAIL_KHONG_GUI_DUOC', 'Học sinh KHÔNG có email thật: bị từ chối');
select is(pg_temp.err($$select app.queue_account_email(pg_temp.uid('par'), 'DAT_LAI')$$), 'HMT_EMAIL_KHONG_GUI_DUOC', 'Phụ huynh KHÔNG có email thật: bị từ chối');
select is(pg_temp.err($$select app.queue_account_email(pg_temp.uid('tgt'), 'KHAC')$$), 'HMT_YEU_CAU_SAI', 'Loại thư sai bị chặn');
select is(pg_temp.err($$select app.queue_account_email(gen_random_uuid(), 'MOI')$$), 'HMT_KHONG_TIM_THAY', 'Người dùng không có bị chặn');
select ok(app.queue_account_email(pg_temp.uid('tgt'), 'DAT_LAI') is not null, 'Bấm lại khi còn chờ: không lỗi');
select is(pg_temp.cnt('tgt'), 1, 'Bấm lại khi còn chờ: không tạo thư thứ hai');
select is((select count(*)::int from app.email_outbox), 1, 'Admin đọc được hàng chờ');
select ok(not exists (select 1 from information_schema.columns where table_schema = 'app' and table_name = 'email_outbox' and column_name ~* '(link|password|email)'),
          'Bảng không có cột liên kết, mật khẩu hay email');
reset role;
select set_config('request.jwt.claims', '', true);

-- ================= Lấy việc, gửi, thử lại =================
select is(jsonb_array_length(pg_temp.claim()), 1, 'Lấy việc: một thư đến hạn');
select is(pg_temp.st('tgt'), 'DANG_GUI', 'Sau khi lấy: đang gửi');
select is(pg_temp.at('tgt'), 1, 'Số lần thử tăng khi lấy');
select is(jsonb_array_length(pg_temp.claim()), 0, 'Lấy lần hai: không lấy trùng thư đang gửi');
select pg_temp.finish((select id from app.email_outbox where user_id = pg_temp.uid('tgt')), false, 'MAIL');
select is(pg_temp.st('tgt'), 'LOI', 'Gửi lỗi: trạng thái Lỗi');
select ok((select next_attempt_at > now() + interval '25 minutes' from app.email_outbox where user_id = pg_temp.uid('tgt')), 'Lỗi lần 1: chờ theo tham số (30 phút), không thử lại ngay');
select is(jsonb_array_length(pg_temp.claim()), 0, 'Chưa tới giờ thử lại: không lấy');
select pg_temp.sudo($$update app.email_outbox set next_attempt_at = now() - interval '1 minute' where user_id = pg_temp.uid('tgt')$$);
select is(jsonb_array_length(pg_temp.claim()), 1, 'Tới giờ: thử lại');
select is(pg_temp.at('tgt'), 2, 'Số lần thử là 2');
select pg_temp.finish((select id from app.email_outbox where user_id = pg_temp.uid('tgt')), false, 'QUOTA', 1440);
select ok((select next_attempt_at > now() + interval '23 hours' from app.email_outbox where user_id = pg_temp.uid('tgt')), 'Hết hạn mức ngày: chờ sang ngày sau (Function truyền số phút)');
select is(pg_temp.at('tgt'), 1, 'Hoãn vì hết hạn mức: TRẢ LẠI lượt thử (lấy 2 lần, hoãn 1 lần: còn đếm 1)');
select pg_temp.sudo($$update app.email_outbox set next_attempt_at = now() - interval '1 minute', attempts = 4 where user_id = pg_temp.uid('tgt')$$);
select pg_temp.claim();
select pg_temp.finish((select id from app.email_outbox where user_id = pg_temp.uid('tgt')), false, 'QUOTA', 1440);
select is(pg_temp.at('tgt'), 4, 'Hoãn vì hạn mức ở lượt cuối: vẫn trả lại lượt, KHÔNG dừng hẳn');
select ok((select next_attempt_at < 'infinity'::timestamptz from app.email_outbox where user_id = pg_temp.uid('tgt')), 'Hoãn vì hạn mức không bao giờ chờ vô hạn');
select pg_temp.sudo($$update app.email_outbox set next_attempt_at = now() - interval '1 minute', attempts = 5 where user_id = pg_temp.uid('tgt')$$);
select is(jsonb_array_length(pg_temp.claim()), 0, 'Quá số lần thử tối đa: không lấy nữa');
select pg_temp.sudo($$update app.email_outbox set attempts = 4 where user_id = pg_temp.uid('tgt')$$);
select is(jsonb_array_length(pg_temp.claim()), 1, 'Còn lượt thử cuối: lấy');
select pg_temp.finish((select id from app.email_outbox where user_id = pg_temp.uid('tgt')), false, 'MAIL');
select is((select next_attempt_at from app.email_outbox where user_id = pg_temp.uid('tgt')), 'infinity'::timestamptz, 'Lỗi ở lượt cuối: dừng hẳn, chờ Admin bấm Gửi lại');
-- Ra soát #1400: Gửi lại khi thư cũ đang Lỗi còn lượt thử thì huỷ lượt thử của thư cũ.
select pg_temp.sudo($$insert into app.email_outbox (user_id, kind, status, attempts, next_attempt_at, last_error) values (pg_temp.uid('tgt3'), 'MOI', 'LOI', 1, now() - interval '1 minute', 'MAIL')$$);
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');
set local role authenticated;
select ok(app.queue_account_email(pg_temp.uid('tgt3'), 'DAT_LAI') is not null, 'Gửi lại khi thư cũ đang Lỗi: xếp thư mới');
reset role;
select is((select next_attempt_at from app.email_outbox where user_id = pg_temp.uid('tgt3') and status = 'LOI'), 'infinity'::timestamptz, 'Thư cũ đang Lỗi bị huỷ lượt thử (không tự thử lại, không thành hai thư)');
select is((select count(*)::int from app.email_outbox where user_id = pg_temp.uid('tgt3') and status in ('CHO', 'DANG_GUI')), 1, 'Người đó chỉ có MỘT thư đang chờ');
-- Không xoá cứng (khuôn chuẩn chặn xoá): chuyển thư của tgt3 sang Đã gửi để dọn chỗ cho phần sau.
select pg_temp.sudo($$update app.email_outbox set status = 'DA_GUI' where user_id = pg_temp.uid('tgt3')$$);
-- Admin bấm Gửi lại: tạo thư mới, gửi thành công.
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');
set local role authenticated;
select ok(app.queue_account_email(pg_temp.uid('tgt'), 'DAT_LAI') is not null, 'Admin bấm Gửi lại sau khi lỗi: xếp thư mới');
reset role;
select is(pg_temp.cnt('tgt'), 2, 'Thư lỗi cũ giữ làm lịch sử, thư mới được thêm');
select is((pg_temp.claim() -> 0 ->> 'email'), 'tgt@m880.hoamatoan.invalid', 'Thư lấy ra mang đúng email (đọc từ tài khoản lúc gửi)');
select pg_temp.finish((select id from app.email_outbox where user_id = pg_temp.uid('tgt') and status = 'DANG_GUI'), true, null);
select is((select count(*)::int from app.email_outbox where user_id = pg_temp.uid('tgt') and status = 'DA_GUI'), 1, 'Gửi được: Đã gửi');
select ok((select sent_at is not null from app.email_outbox where id = (select id from app.email_outbox where user_id = pg_temp.uid('tgt') and status = 'DA_GUI')), 'Ghi giờ gửi');

-- ================= Quyền hàm của máy chủ; kẹt đang gửi =================
select ok(not has_function_privilege('authenticated', 'app.claim_email_outbox()', 'execute'), 'Người dùng KHÔNG gọi được hàm lấy việc');
select ok(not has_function_privilege('authenticated', 'app.finish_email_outbox(uuid, boolean, text, integer)', 'execute'), 'Người dùng KHÔNG gọi được hàm ghi kết quả');
select ok(has_function_privilege('service_role', 'app.claim_email_outbox()', 'execute'), 'Function (service_role) gọi được hàm lấy việc');
-- Khuôn chuẩn luôn đặt updated_at = now(); muốn dựng thư kẹt 20 phút thì tắt trigger điền cột chuẩn trong đúng câu này.
select pg_temp.sudo($$alter table app.email_outbox disable trigger email_outbox_fill_standard$$);
select pg_temp.sudo($$insert into app.email_outbox (user_id, kind, status, attempts, updated_at) values (pg_temp.uid('tgt2'), 'MOI', 'DANG_GUI', 1, now() - interval '20 minutes')$$);
select pg_temp.sudo($$alter table app.email_outbox enable trigger email_outbox_fill_standard$$);
select is(jsonb_array_length(pg_temp.claim()), 1, 'Thư kẹt đang gửi quá 15 phút được lấy lại');

select * from finish();
rollback;
