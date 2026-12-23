begin;
-- Migration 782 (A3): ảnh bài làm của Phiếu Test (kind BAI_TEST). Dữ liệu giả.
-- Luật: ai Sửa được phiếu (chưa Huỷ) thì xin tải lên; ai Xem được phiếu thì xem; học sinh, phụ huynh KHÔNG thấy ở mọi đường, kể cả đọc thẳng bảng (R-GV-13 giữ: giáo viên khác phiếu cũng bị chặn);
-- ảnh DA_XOA, CHO_TAI không liệt kê, không đọc thẳng; chặn trùng ảnh trong phiếu; ràng buộc nguồn; hạn xoá theo file_retention_days; đường cũ (bài giao) còn chạy.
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
create function pg_temp.uid(p_key text) returns uuid language plpgsql stable as $$ begin return (select id from pg_temp.u where key = p_key); end $$;
create function pg_temp.fid(p_k text) returns uuid language plpgsql security definer as $$ begin return (select id from app.stored_file where storage_key = 'drive-bt-' || p_k); end $$;
create function pg_temp.linked() returns boolean language plpgsql security definer as $$
begin return (select student_code is not null from app.user_account where id = (select id from pg_temp.u where key = 'hs'))
          and (select parent_code is not null from app.user_account where id = (select id from pg_temp.u where key = 'ph')); end $$;
create function pg_temp.retention() returns integer language plpgsql security definer as $$
begin return (select value::integer from app.setting_def where key = 'file_retention_days'); end $$;
grant execute on all functions in schema pg_temp to public;

create temp table u (key text primary key, id uuid not null default gen_random_uuid());
insert into u (key) values ('admin'), ('sales1'), ('sales5'), ('teacher1'), ('teacher2'), ('ta1'), ('ke1'), ('hs'), ('ph');
grant select on u to authenticated;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@m782.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@m782.hoamatoan.invalid', (select id from app.branch where code = v.cs), false
  from u join (values ('admin', 'CS1'), ('sales1', 'CS1'), ('sales5', 'CS5'), ('teacher1', 'CS1'), ('teacher2', 'CS1'), ('ta1', 'CS1'), ('ke1', 'CS1'),
    ('hs', 'CS1'), ('ph', 'CS1')) as v (key, cs) on v.key = u.key;
insert into app.user_role (user_id, role_code)
select u.id, v.role from u join (values ('admin', 'ADMIN'), ('sales1', 'SALES'), ('sales5', 'SALES'), ('teacher1', 'TEACHER'), ('teacher2', 'TEACHER'),
  ('ta1', 'TA'), ('ke1', 'ACCOUNTANT'), ('hs', 'STUDENT'), ('ph', 'PARENT')) as v (key, role) on v.key = u.key;
update app.user_role set is_active = false where role_code = 'ADMIN' and is_active and user_id not in (select id from u);

-- ================= Dựng: lead → cơ hội L5 → phiếu (giáo viên chấm teacher1); học sinh, phụ huynh thật của cơ hội gắn vào tài khoản hs, ph =================
set local role authenticated;
select pg_temp.claims(pg_temp.uid('sales1'), 'aal1');
select app.create_lead(jsonb_build_object('parent_name', 'Chị Thử Ảnh', 'parent_phone', '0900782001', 'student_name', 'Em Học Toán',
  'student_birth_year', 2014, 'source_type_code', 'MARKETING', 'source_code', 'FACEBOOK_ADS', 'channel_code', 'FACEBOOK_ADS_LEAD_FORM'));
select pg_temp.sudo($$create temp table ids as select id from app.lead where parent_phone = '0900782001'$$);
select pg_temp.sudo($$grant select on ids to authenticated$$);
select pg_temp.sudo($$update app.lead set stage_code = 'C4', substage_code = 'C4C' where id = (select id from ids)$$);
select app.create_opportunity((select id from ids));
select pg_temp.sudo($$create temp table co as select id, parent_id from app.opportunity where lead_id = (select id from ids)$$);
select pg_temp.sudo($$grant select on co to authenticated$$);
select app.change_opportunity_stage((select id from co), 'L5');
select app.create_student_test((select id from co), jsonb_build_object('subject_code', 'TOAN',
  'grade_code', (select code from app.catalog_item where catalog_code = 'GRADE' order by sort_order limit 1),
  'mode_code', 'OFFLINE', 'level_code', 'CO_BAN', 'exam_name', 'Toán cơ bản', 'scheduled_at', now() + interval '3 days',
  'grader_id', pg_temp.uid('teacher1')));
select pg_temp.sudo($$create temp table pkt as select id, branch_id from app.student_test where opportunity_id = (select id from co)$$);
select pg_temp.sudo($$grant select on pkt to authenticated$$);
select pg_temp.sudo($$update app.user_account set student_code = (select s.code from app.prospect_student ps join app.student s on s.id = ps.student_id
  where ps.opportunity_id = (select id from co) and ps.position = 1) where id = pg_temp.uid('hs')$$);
select pg_temp.sudo($$update app.user_account set parent_code = (select code from app.parent where id = (select parent_id from co)) where id = pg_temp.uid('ph')$$);
select ok(pg_temp.linked(),
          'Chuẩn bị: tài khoản học sinh, phụ huynh gắn đúng em và phụ huynh của cơ hội');

-- Ba dòng sổ của phiếu: đang dùng (A1), đã dọn (A2, cùng mã băm: được vì DA_XOA), chưa tải xong (A3).
select pg_temp.sudo($$insert into app.stored_file (storage_key, thumb_storage_key, sha256, kind, branch_id, student_test_id, owner_user_id, mime_type, size_bytes, delete_after, status)
  select 'drive-bt-a1', 'drive-bt-a1t', repeat('a', 64), 'BAI_TEST', branch_id, id, pg_temp.uid('sales1'), 'image/webp', 150000, current_date + 60, 'DANG_DUNG' from pkt$$);
select pg_temp.sudo($$insert into app.stored_file (storage_key, sha256, kind, branch_id, student_test_id, mime_type, size_bytes, delete_after, status)
  select 'drive-bt-a2', repeat('a', 64), 'BAI_TEST', branch_id, id, 'image/webp', 150000, current_date, 'DA_XOA' from pkt$$);
select pg_temp.sudo($$insert into app.stored_file (storage_key, sha256, kind, branch_id, student_test_id, mime_type, size_bytes, delete_after, status)
  select 'drive-bt-a3', repeat('b', 64), 'BAI_TEST', branch_id, id, 'image/webp', 150000, current_date + 60, 'CHO_TAI' from pkt$$);

-- ================= Ràng buộc bảng =================
select is(pg_temp.err($$select pg_temp.sudo($s$insert into app.stored_file (storage_key, sha256, kind, branch_id, student_test_id, mime_type, size_bytes, delete_after)
  select 'drive-bt-dup', repeat('a', 64), 'BAI_TEST', branch_id, id, 'image/webp', 1, current_date from pkt$s$)$$), '23505', 'Cùng phiếu, cùng mã băm: bị chặn (ảnh đang dùng)');
select is(pg_temp.err($$select pg_temp.sudo($s$insert into app.stored_file (storage_key, sha256, kind, branch_id, mime_type, size_bytes, delete_after)
  select 'drive-bt-x1', repeat('c', 64), 'BAI_TEST', branch_id, 'image/webp', 1, current_date from pkt$s$)$$), '23514', 'BAI_TEST không có phiếu: bị chặn');
select is(pg_temp.err($$select pg_temp.sudo($s$insert into app.stored_file (storage_key, sha256, kind, branch_id, student_test_id, student_id, mime_type, size_bytes, delete_after)
  select 'drive-bt-x2', repeat('d', 64), 'BAI_TEST', pkt.branch_id, pkt.id, (select id from app.student limit 1), 'image/webp', 1, current_date from pkt$s$)$$), '23514', 'BAI_TEST có học sinh: bị chặn');
select is(pg_temp.err($$select pg_temp.sudo($s$insert into app.stored_file (storage_key, sha256, kind, branch_id, mime_type, size_bytes, delete_after)
  select 'drive-bt-x3', repeat('e', 64), 'DINH_KEM_GV', branch_id, 'image/webp', 1, current_date from pkt$s$)$$), '23514', 'Loại bài giao thiếu bài giao và lớp: bị chặn');
select is(pg_temp.err($$select pg_temp.sudo($s$insert into app.stored_file (storage_key, sha256, kind, branch_id, student_test_id, mime_type, size_bytes, delete_after)
  select 'drive-bt-x4', repeat('f', 64), 'KHAC', branch_id, id, 'image/webp', 1, current_date from pkt$s$)$$), '23514', 'Loại tệp ngoài danh sách: bị chặn');

-- ================= Xin tải lên (file_authorize_upload) =================
select pg_temp.claims(pg_temp.uid('sales1'), 'aal1');
select is(app.file_authorize_upload('BAI_TEST', p_test_id => (select id from pkt)) ->> 'kind', 'BAI_TEST', 'Người phụ trách phiếu xin tải ảnh lên: được');
select is((app.file_authorize_upload('BAI_TEST', p_test_id => (select id from pkt)) ->> 'delete_after')::date,
          (now() at time zone 'Asia/Ho_Chi_Minh')::date + pg_temp.retention(), 'Hạn xoá = hôm nay + file_retention_days');
select ok((app.file_authorize_upload('BAI_TEST', p_test_id => (select id from pkt)) ->> 'is_color')::boolean = false
          and app.file_authorize_upload('BAI_TEST', p_test_id => (select id from pkt)) ->> 'assignment_id' is null
          and app.file_authorize_upload('BAI_TEST', p_test_id => (select id from pkt)) ->> 'test_id' = (select id::text from pkt), 'Kết quả: ảnh thang xám, không bài giao, mang mã phiếu');
select ok((app.file_authorize_upload('BAI_TEST', p_test_id => (select id from pkt)) -> 'limits' ->> 'max_bytes')::bigint > 0, 'Kèm giới hạn tệp theo tham số');
select is(pg_temp.err($$select app.file_authorize_upload('BAI_TEST')$$), 'HMT_TEP_LOAI_SAI', 'Thiếu mã phiếu: báo lỗi');
select is(pg_temp.err($$select app.file_authorize_upload('BAI_TEST', p_test_id => gen_random_uuid())$$), 'HMT_KHONG_CO_QUYEN', 'Phiếu không có: cùng một lỗi (không lộ)');
select is(pg_temp.err($$select app.file_authorize_upload('BAI_NOP')$$), 'HMT_KHONG_CO_QUYEN', 'Đường cũ (bài nộp) vẫn chạy với chữ ký mới');
select is(pg_temp.err($$select app.file_authorize_upload('DINH_KEM_GV', p_assignment_id => gen_random_uuid())$$) is distinct from '42725', true, 'Đường cũ gọi theo tên tham số không bị mơ hồ giữa hai bản hàm');
select pg_temp.claims(pg_temp.uid('teacher1'), 'aal1');
select is(app.file_authorize_upload('BAI_TEST', p_test_id => (select id from pkt)) ->> 'kind', 'BAI_TEST', 'Giáo viên chấm của phiếu xin tải ảnh lên: được');
select pg_temp.claims(pg_temp.uid('admin'), 'aal1');
select is(app.file_authorize_upload('BAI_TEST', p_test_id => (select id from pkt)) ->> 'kind', 'BAI_TEST', 'Admin: được');
select pg_temp.claims(pg_temp.uid('teacher2'), 'aal1');
select is(pg_temp.err($$select app.file_authorize_upload('BAI_TEST', p_test_id => (select id from pkt))$$), 'HMT_KHONG_CO_QUYEN', 'Giáo viên khác (không được phân công): bị chặn');
select pg_temp.claims(pg_temp.uid('sales5'), 'aal1');
select is(pg_temp.err($$select app.file_authorize_upload('BAI_TEST', p_test_id => (select id from pkt))$$), 'HMT_KHONG_CO_QUYEN', 'Tuyển sinh cơ sở khác: bị chặn');
select pg_temp.claims(pg_temp.uid('ta1'), 'aal1');
select is(pg_temp.err($$select app.file_authorize_upload('BAI_TEST', p_test_id => (select id from pkt))$$), 'HMT_KHONG_CO_QUYEN', 'Trợ giảng: bị chặn');
select pg_temp.claims(pg_temp.uid('ke1'), 'aal1');
select is(pg_temp.err($$select app.file_authorize_upload('BAI_TEST', p_test_id => (select id from pkt))$$), 'HMT_KHONG_CO_QUYEN', 'Kế toán: bị chặn');
select pg_temp.claims(pg_temp.uid('hs'), 'aal1');
select is(pg_temp.err($$select app.file_authorize_upload('BAI_TEST', p_test_id => (select id from pkt))$$), 'HMT_KHONG_CO_QUYEN', 'Học sinh của phiếu: bị chặn');
select pg_temp.claims(pg_temp.uid('ph'), 'aal1');
select is(pg_temp.err($$select app.file_authorize_upload('BAI_TEST', p_test_id => (select id from pkt))$$), 'HMT_KHONG_CO_QUYEN', 'Phụ huynh của phiếu: bị chặn');

-- ================= Xem ảnh (file_authorize_view) =================
select pg_temp.claims(pg_temp.uid('sales1'), 'aal1');
select is(app.file_authorize_view(pg_temp.fid('a1')) ->> 'storage_key', 'drive-bt-a1', 'Người phụ trách xem ảnh: được, nhận khoá tệp');
select is(app.file_authorize_view(pg_temp.fid('a1')) ->> 'thumb_storage_key', 'drive-bt-a1t', 'Kèm khoá ảnh thu nhỏ');
select is(pg_temp.err($$select app.file_authorize_view(pg_temp.fid('a2'))$$), 'HMT_TEP_DA_DON', 'Ảnh đã dọn: không xem, báo đã dọn');
select is(pg_temp.err($$select app.file_authorize_view(pg_temp.fid('a3'))$$), 'HMT_KHONG_TIM_THAY', 'Ảnh chưa tải xong: không xem');
select pg_temp.claims(pg_temp.uid('teacher1'), 'aal1');
select is(app.file_authorize_view(pg_temp.fid('a1')) ->> 'storage_key', 'drive-bt-a1', 'Giáo viên chấm xem ảnh: được');
select pg_temp.claims(pg_temp.uid('admin'), 'aal1');
select is(app.file_authorize_view(pg_temp.fid('a1')) ->> 'storage_key', 'drive-bt-a1', 'Admin xem ảnh: được');
select pg_temp.claims(pg_temp.uid('teacher2'), 'aal1');
select is(pg_temp.err($$select app.file_authorize_view(pg_temp.fid('a1'))$$), 'HMT_KHONG_CO_QUYEN', 'Giáo viên khác: không xem');
select pg_temp.claims(pg_temp.uid('sales5'), 'aal1');
select is(pg_temp.err($$select app.file_authorize_view(pg_temp.fid('a1'))$$), 'HMT_KHONG_CO_QUYEN', 'Cơ sở khác: không xem');
select pg_temp.claims(pg_temp.uid('ta1'), 'aal1');
select is(pg_temp.err($$select app.file_authorize_view(pg_temp.fid('a1'))$$), 'HMT_KHONG_CO_QUYEN', 'Trợ giảng: không xem');
select pg_temp.claims(pg_temp.uid('ke1'), 'aal1');
select is(pg_temp.err($$select app.file_authorize_view(pg_temp.fid('a1'))$$), 'HMT_KHONG_CO_QUYEN', 'Kế toán: không xem');
select pg_temp.claims(pg_temp.uid('hs'), 'aal1');
select is(pg_temp.err($$select app.file_authorize_view(pg_temp.fid('a1'))$$), 'HMT_KHONG_CO_QUYEN', 'Học sinh của phiếu: KHÔNG xem');
select is(pg_temp.err($$select app.file_authorize_view(pg_temp.fid('a2'))$$), 'HMT_KHONG_CO_QUYEN', 'Học sinh: ảnh đã dọn cũng không biết có hay không');
select pg_temp.claims(pg_temp.uid('ph'), 'aal1');
select is(pg_temp.err($$select app.file_authorize_view(pg_temp.fid('a1'))$$), 'HMT_KHONG_CO_QUYEN', 'Phụ huynh của phiếu: KHÔNG xem');

-- ================= Danh sách ảnh của phiếu =================
select pg_temp.claims(pg_temp.uid('sales1'), 'aal1');
select is((select count(*)::int from app.list_test_files((select id from pkt))), 1, 'Danh sách: chỉ ảnh đang dùng (không có ảnh đã dọn, chưa tải xong)');
select is((select has_thumb from app.list_test_files((select id from pkt))), true, 'Danh sách: cho biết có ảnh thu nhỏ');
select is((select uploaded_by_name from app.list_test_files((select id from pkt))), 'Giả sales1', 'Danh sách: tên người tải lên');
select pg_temp.claims(pg_temp.uid('teacher1'), 'aal1');
select is((select count(*)::int from app.list_test_files((select id from pkt))), 1, 'Giáo viên chấm thấy danh sách');
select pg_temp.claims(pg_temp.uid('teacher2'), 'aal1');
select is(pg_temp.err($$select count(*) from app.list_test_files((select id from pkt))$$), 'HMT_KHONG_CO_QUYEN', 'Giáo viên khác: bị chặn danh sách');
select pg_temp.claims(pg_temp.uid('hs'), 'aal1');
select is(pg_temp.err($$select count(*) from app.list_test_files((select id from pkt))$$), 'HMT_KHONG_CO_QUYEN', 'Học sinh: bị chặn danh sách');
select pg_temp.claims(pg_temp.uid('ph'), 'aal1');
select is(pg_temp.err($$select count(*) from app.list_test_files((select id from pkt))$$), 'HMT_KHONG_CO_QUYEN', 'Phụ huynh: bị chặn danh sách');

-- ================= Đọc thẳng bảng (RLS): chỉ người xem được phiếu, chỉ ảnh đang dùng =================
select pg_temp.claims(pg_temp.uid('sales1'), 'aal1');
select is((select count(*)::int from app.stored_file where kind = 'BAI_TEST'), 1, 'RLS: người phụ trách đọc thẳng thấy đúng 1 ảnh đang dùng');
select pg_temp.claims(pg_temp.uid('teacher1'), 'aal1');
select is((select count(*)::int from app.stored_file where kind = 'BAI_TEST'), 1, 'RLS: giáo viên chấm đọc thẳng thấy 1 ảnh');
select pg_temp.claims(pg_temp.uid('teacher2'), 'aal1');
select is((select count(*)::int from app.stored_file where kind = 'BAI_TEST'), 0, 'RLS: giáo viên khác không thấy');
select pg_temp.claims(pg_temp.uid('sales5'), 'aal1');
select is((select count(*)::int from app.stored_file where kind = 'BAI_TEST'), 0, 'RLS: cơ sở khác không thấy');
select pg_temp.claims(pg_temp.uid('ta1'), 'aal1');
select is((select count(*)::int from app.stored_file where kind = 'BAI_TEST'), 0, 'RLS: trợ giảng không thấy');
select pg_temp.claims(pg_temp.uid('ke1'), 'aal1');
select is((select count(*)::int from app.stored_file where kind = 'BAI_TEST'), 0, 'RLS: kế toán không thấy');
select pg_temp.claims(pg_temp.uid('hs'), 'aal1');
select is((select count(*)::int from app.stored_file where kind = 'BAI_TEST'), 0, 'RLS: học sinh của phiếu đọc thẳng bảng KHÔNG thấy');
select pg_temp.claims(pg_temp.uid('ph'), 'aal1');
select is((select count(*)::int from app.stored_file where kind = 'BAI_TEST'), 0, 'RLS: phụ huynh của phiếu đọc thẳng bảng KHÔNG thấy');
select is(pg_temp.err($$update app.stored_file set status = 'DA_XOA' where kind = 'BAI_TEST'$$), '42501', 'Không ai ghi thẳng bảng bằng quyền người dùng');
select is((select has_function_privilege('anon', 'app.list_test_files(uuid)', 'execute')), false, 'Khách (chưa đăng nhập) không gọi được hàm danh sách');
select is((select has_function_privilege('anon', 'app.file_authorize_upload(text, uuid, uuid, uuid)', 'execute')), false, 'Khách không gọi được hàm xin tải lên');

-- ================= Phiếu Huỷ: không tải thêm, vẫn xem được ảnh cũ =================
select pg_temp.claims(pg_temp.uid('sales1'), 'aal1');
select app.cancel_student_test((select id from pkt), 'L5D');
select is(pg_temp.err($$select app.file_authorize_upload('BAI_TEST', p_test_id => (select id from pkt))$$), 'HMT_PHIEU_TRANG_THAI_SAI', 'Phiếu đã Huỷ: không xin tải thêm ảnh');
select is(app.file_authorize_view(pg_temp.fid('a1')) ->> 'storage_key', 'drive-bt-a1', 'Phiếu đã Huỷ: vẫn xem ảnh cũ');

select * from finish();
rollback;
