begin;
-- Migration 1091 (Q-190), 1095 (câu báo khi mở ảnh đã xoá tay): xoá ảnh bài làm của Phiếu Test (app.delete_test_file) và việc dọn đêm nhận ảnh xoá tay. Dữ liệu giả.
-- Luật: chỉ người Sửa được phiếu, phiếu chưa Huỷ; chỉ ảnh BAI_TEST đang dùng; không xoá cứng; ghi ai xoá, lúc nào, nhật ký;
-- tải lại đúng ảnh đó sau khi xoá được; học sinh, phụ huynh không gọi được; tệp trên Drive do việc dọn đêm xoá (không để mồ côi).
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
create function pg_temp.fid(p_k text) returns uuid language plpgsql security definer as $$
begin return (select id from app.stored_file where storage_key = 'drive-x91-' || p_k); end $$;
create function pg_temp.row_of(p_k text) returns app.stored_file language plpgsql security definer as $$
declare r app.stored_file;
begin select * into r from app.stored_file where storage_key = 'drive-x91-' || p_k; return r; end $$;
create function pg_temp.add(p_k text, p_sha text, p_status text) returns void language plpgsql security definer as $$
begin
  insert into app.stored_file (storage_key, thumb_storage_key, sha256, kind, branch_id, student_test_id, owner_user_id, mime_type, size_bytes, delete_after, status)
  select 'drive-x91-' || p_k, 'drive-x91-' || p_k || 't', repeat(p_sha, 64), 'BAI_TEST', branch_id, id, pg_temp.uid('sales1'), 'image/webp', 150000,
         current_date + 60, p_status from pg_temp.pkt;
end $$;
create function pg_temp.audits(p_id uuid) returns integer language sql stable security definer as
  $$ select count(*)::integer from app.audit_log where record_id = p_id and action = 'U' and changes::text like '%DA_XOA%' $$;
-- Việc dọn đêm (service_role ở bản thật): gọi bằng quyền chủ trong giao dịch này.
create function pg_temp.cleanup_keys() returns text language plpgsql security definer as $$
declare j jsonb;
begin
  update app.file_cleanup_run set started_at = now() - interval '1 hour';
  j := app.file_cleanup_begin();
  perform set_config('hmt.t1091_run', j ->> 'run_id', true);
  return (select string_agg(x ->> 'storage_key', ',' order by x ->> 'storage_key') from jsonb_array_elements(j -> 'files') x
           where x ->> 'storage_key' like 'drive-x91-%');
end $$;
create function pg_temp.cleanup_mark(p_k text) returns void language plpgsql security definer as $$
begin
  perform app.file_cleanup_mark(current_setting('hmt.t1091_run')::uuid, pg_temp.fid(p_k), true);
  perform app.file_cleanup_finish(current_setting('hmt.t1091_run')::uuid);
end $$;
grant execute on all functions in schema pg_temp to public;

create temp table u (key text primary key, id uuid not null default gen_random_uuid());
insert into u (key) values ('admin'), ('sales1'), ('sales5'), ('teacher1'), ('teacher2'), ('ta1'), ('ke1'), ('hs'), ('ph');
grant select on u to authenticated;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@m1091.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@m1091.hoamatoan.invalid', (select id from app.branch where code = v.cs), false
  from u join (values ('admin', 'CS1'), ('sales1', 'CS1'), ('sales5', 'CS5'), ('teacher1', 'CS1'), ('teacher2', 'CS1'), ('ta1', 'CS1'), ('ke1', 'CS1'),
    ('hs', 'CS1'), ('ph', 'CS1')) as v (key, cs) on v.key = u.key;
insert into app.user_role (user_id, role_code)
select u.id, v.role from u join (values ('admin', 'ADMIN'), ('sales1', 'SALES'), ('sales5', 'SALES'), ('teacher1', 'TEACHER'), ('teacher2', 'TEACHER'),
  ('ta1', 'TA'), ('ke1', 'ACCOUNTANT'), ('hs', 'STUDENT'), ('ph', 'PARENT')) as v (key, role) on v.key = u.key;
update app.user_role set is_active = false where role_code = 'ADMIN' and is_active and user_id not in (select id from u);
-- Việc dọn chạy thật trong bài (mặc định chạy thử chỉ ghi sổ).
update app.setting_def set value = 'false' where key = 'file_cleanup_dry_run';

-- ================= Dựng: lead → cơ hội L5 → phiếu (giáo viên chấm teacher1); học sinh, phụ huynh của cơ hội gắn vào tài khoản hs, ph =================
set local role authenticated;
select pg_temp.claims(pg_temp.uid('sales1'), 'aal1');
select app.create_lead(jsonb_build_object('parent_name', 'Chị Thử Xoá Ảnh', 'parent_phone', '0900109101', 'student_name', 'Em Xoá Ảnh',
  'student_birth_year', 2014, 'source_type_code', 'MARKETING', 'source_code', 'FACEBOOK_ADS', 'channel_code', 'FACEBOOK_ADS_LEAD_FORM'));
select pg_temp.sudo($$create temp table ids as select id from app.lead where parent_phone = '0900109101'$$);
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
select ok((select count(*) from pkt) = 1, 'Chuẩn bị: có một phiếu kiểm tra');

-- Ảnh: A1, B1 đang dùng; C1 chưa tải xong.
select pg_temp.add('a1', 'a', 'DANG_DUNG');
select pg_temp.add('b1', 'b', 'DANG_DUNG');
select pg_temp.add('c1', 'c', 'CHO_TAI');

-- ================= Không có quyền: bị chặn, ảnh giữ nguyên =================
select pg_temp.claims(pg_temp.uid('teacher2'), 'aal1');
select is(pg_temp.err($$select app.delete_test_file(pg_temp.fid('a1'))$$), 'HMT_KHONG_CO_QUYEN', '1091 chặn: giáo viên khác (không được phân công) không xoá được');
select pg_temp.claims(pg_temp.uid('sales5'), 'aal1');
select is(pg_temp.err($$select app.delete_test_file(pg_temp.fid('a1'))$$), 'HMT_KHONG_CO_QUYEN', '1091 chặn: tuyển sinh cơ sở khác không xoá được');
select pg_temp.claims(pg_temp.uid('ta1'), 'aal1');
select is(pg_temp.err($$select app.delete_test_file(pg_temp.fid('a1'))$$), 'HMT_KHONG_CO_QUYEN', '1091 chặn: trợ giảng không xoá được');
select pg_temp.claims(pg_temp.uid('ke1'), 'aal1');
select is(pg_temp.err($$select app.delete_test_file(pg_temp.fid('a1'))$$), 'HMT_KHONG_CO_QUYEN', '1091 chặn: kế toán không xoá được');
select pg_temp.claims(pg_temp.uid('hs'), 'aal1');
select is(pg_temp.err($$select app.delete_test_file(pg_temp.fid('a1'))$$), 'HMT_KHONG_CO_QUYEN', '1091 chặn: học sinh của phiếu không gọi được');
select pg_temp.claims(pg_temp.uid('ph'), 'aal1');
select is(pg_temp.err($$select app.delete_test_file(pg_temp.fid('a1'))$$), 'HMT_KHONG_CO_QUYEN', '1091 chặn: phụ huynh của phiếu không gọi được');
select is((pg_temp.row_of('a1')).status, 'DANG_DUNG', '1091: các lần bị chặn không đổi gì');
select is((select has_function_privilege('anon', 'app.delete_test_file(uuid)', 'execute')), false, '1091 chặn: khách (chưa đăng nhập) không gọi được');

-- ================= Người Sửa được phiếu xoá: đổi DA_XOA, ghi ai xoá, lúc nào, nhật ký =================
select pg_temp.claims(pg_temp.uid('sales1'), 'aal1');
select is(pg_temp.err($$select app.delete_test_file(gen_random_uuid())$$), 'HMT_KHONG_CO_QUYEN', '1091 chặn: ảnh không có cùng một lỗi (không lộ)');
select is(pg_temp.err($$select app.delete_test_file(pg_temp.fid('c1'))$$), 'HMT_KHONG_TIM_THAY', '1091 chặn: ảnh chưa tải xong không xoá');
select lives_ok($$select app.delete_test_file(pg_temp.fid('a1'))$$, '1091: người phụ trách phiếu xoá ảnh đang dùng được');
select is((pg_temp.row_of('a1')).status, 'DA_XOA', '1091: ảnh đổi DA_XOA (không xoá cứng)');
select is((pg_temp.row_of('a1')).deleted_by, pg_temp.uid('sales1'), '1091: ghi người xoá');
select ok((pg_temp.row_of('a1')).deleted_at is not null, '1091: ghi lúc xoá');
select ok((pg_temp.row_of('a1')).cleaned_at is null, '1091: chưa cleaned_at (tệp trên Drive để việc dọn đêm xoá)');
select is(pg_temp.audits(pg_temp.fid('a1')), 1, '1091: nhật ký ghi lần đổi DA_XOA');
select is((select count(*)::int from app.list_test_files((select id from pkt))), 1, '1091: danh sách ảnh của phiếu không còn ảnh đã xoá');
select is(pg_temp.err($$select app.delete_test_file(pg_temp.fid('a1'))$$), 'HMT_TEP_DA_XOA', '1091 chặn: xoá lần hai báo đã xoá');
select is(pg_temp.err($$select app.file_authorize_view(pg_temp.fid('a1'))$$), 'HMT_TEP_DA_XOA', '1095: mở ảnh vừa xoá tay báo «đã được xoá», không phải «đã được dọn»');

select pg_temp.claims(pg_temp.uid('teacher1'), 'aal1');
select lives_ok($$select app.delete_test_file(pg_temp.fid('b1'))$$, '1091: giáo viên chấm của phiếu xoá được');

-- ================= Tải lại đúng ảnh đã xoá (cùng mã băm) =================
select lives_ok($$select pg_temp.add('a2', 'a', 'DANG_DUNG')$$, '1091: tải lại đúng ảnh vừa xoá (cùng mã băm) được');
select pg_temp.claims(pg_temp.uid('sales1'), 'aal1');
select is((select count(*)::int from app.list_test_files((select id from pkt))), 1, '1091: ảnh tải lại hiện trong danh sách');

-- ================= Việc dọn đêm nhận ảnh xoá tay, không để tệp mồ côi =================
select is(pg_temp.cleanup_keys(), 'drive-x91-a1,drive-x91-b1', '1091: việc dọn đêm chọn hai ảnh xoá tay (chưa cleaned_at), không chọn ảnh đang dùng');
select pg_temp.cleanup_mark('a1');
select ok((pg_temp.row_of('a1')).cleaned_at is not null and (pg_temp.row_of('a1')).status = 'DA_XOA', '1091: dọn xong ghi cleaned_at, giữ DA_XOA');
select ok((pg_temp.row_of('a1')).deleted_by = pg_temp.uid('sales1'), '1091: dọn xong vẫn giữ người xoá');
select pg_temp.claims(pg_temp.uid('sales1'), 'aal1');
select is(pg_temp.err($$select app.file_authorize_view(pg_temp.fid('a1'))$$), 'HMT_TEP_DA_XOA', '1095: ảnh xoá tay đã dọn Drive vẫn báo «đã được xoá»');
-- Ảnh việc dọn theo hạn lưu trữ (DA_XOA, không có người xoá) vẫn báo «đã được dọn».
select pg_temp.add('d1', 'd', 'DA_XOA');
select pg_temp.sudo($$update app.stored_file set cleaned_at = now() where storage_key = 'drive-x91-d1'$$);
select is(pg_temp.err($$select app.file_authorize_view(pg_temp.fid('d1'))$$), 'HMT_TEP_DA_DON', '1095: ảnh dọn theo hạn lưu trữ vẫn báo «đã được dọn»');
select is(pg_temp.cleanup_keys(), 'drive-x91-b1', '1091: lần dọn sau không chọn lại ảnh đã dọn');

-- ================= Phiếu Huỷ: chỉ xem, không xoá =================
select app.cancel_student_test((select id from pkt), 'L5D');
select is(pg_temp.err($$select app.delete_test_file(pg_temp.fid('a2'))$$), 'HMT_PHIEU_TRANG_THAI_SAI', '1091 chặn: phiếu đã Huỷ không xoá ảnh');
select is((pg_temp.row_of('a2')).status, 'DANG_DUNG', '1091: phiếu Huỷ, ảnh giữ nguyên');

select * from finish();
rollback;
