-- BTVN Giao / Không giao (migration 873): app.save_session_content, app.session_has_content, app.session_overview.
-- Luật: R-V2-35 (sửa 14/12), R-V2-20, R-GV-08, R-GV-23. Dữ liệu giả.
-- BTVN (migration 872): ghi chú điểm danh của giáo viên và ghi chú gửi giáo viên của vận hành.
-- Luật: R-DD-05, R-GV-08, R-GV-13, R-GV-23. Dữ liệu giả.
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
create function pg_temp.err(p_sql text) returns text language plpgsql as $$
declare v_hint text; v_state text;
begin
  execute p_sql;
  return null;
exception when others then
  get stacked diagnostics v_hint = pg_exception_hint, v_state = returned_sqlstate;
  return case when v_hint like 'HMT\_%' then v_hint else v_state end;
end $$;
grant execute on all functions in schema pg_temp to public;

create temp table u (key text primary key, id uuid not null default gen_random_uuid());
insert into u (key) values ('admin'), ('gv1'), ('ta1'), ('gv2');
grant select on u to authenticated;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@btvn.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, case u.key when 'ta1' then 'Lê Thu Hà (giả)' else 'Giả ' || u.key end, u.key || '@btvn.hoamatoan.invalid',
       (select id from app.branch where code = 'CS1'), false from u;
insert into app.user_role (user_id, role_code)
select u.id, case u.key when 'admin' then 'ADMIN' when 'ta1' then 'TA' else 'TEACHER' end from u;
update app.user_role set is_active = false where role_code = 'ADMIN' and is_active and user_id not in (select id from u);
select pg_temp.sudo($$insert into app.feature_flag (module_code, branch_id, enabled) select 'VAN_HANH_LOP', id, true from app.branch where code = 'CS1'
  on conflict (module_code, branch_id) do update set enabled = true$$);
create function pg_temp.uid(p_key text) returns uuid language sql stable as $$ select id from u where key = p_key $$;
grant execute on all functions in schema pg_temp to public;

-- Lớp (tạo bằng hàm nghiệp vụ, bắt đầu 2 tuần sau để không sinh buổi trong quá khứ), rồi chèn buổi và dòng điểm danh thẳng bằng quyền cao.
create temp table cl (id uuid);
grant all on cl to public;
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');
set local role authenticated;
insert into cl select (app.create_class(jsonb_build_object('branch_id', (select id from app.branch where code = 'CS1'), 'year_code', '2627',
  'subject_code', 'TOAN', 'grade_code', 'K08', 'class_type_code', 'CB', 'level_code', 'A', 'max_students', 0,
  'start_date', (date_trunc('week', current_date) + interval '14 days')::date, 'total_sessions', 5,
  'slots', jsonb_build_array(jsonb_build_object('weekday', 1, 'start_time', '18:00', 'end_time', '19:30', 'repeat_weeks', 1,
     'first_date', (date_trunc('week', current_date) + interval '14 days')::date, 'teacher_id', pg_temp.uid('gv1'))))) ->> 'id')::uuid;
reset role;
select pg_temp.sudo($$insert into app.parent (code, full_name, phone, branch_id) values ('PHB73A', 'Phụ huynh giả BTVN', '0900105003', (select id from app.branch where code = 'CS1'))$$);
select pg_temp.sudo($$insert into app.student (code, parent_id, full_name, birth_year, branch_id)
  select 'HSB73' || n, (select id from app.parent where code = 'PHB73A'), 'Em giả BTVN ' || n, 2012, (select id from app.branch where code = 'CS1') from generate_series(1, 3) n$$);
-- p_start, p_end: giờ buổi; ba buổi cùng ngày cùng người dạy nên để giờ khác nhau (808: tránh trùng giờ giáo viên).
create function pg_temp.mk(p_no integer, p_status text, p_type text, p_start time default '18:00', p_end time default '19:30') returns uuid language plpgsql security definer as $$
declare v_id uuid;
begin
  insert into app.class_session (class_id, branch_id, session_no, session_date, start_time, end_time, teacher_id, assistant_id, status_code, type_code)
  values ((select id from cl), (select id from app.branch where code = 'CS1'), p_no, current_date - 1, p_start, p_end, pg_temp.uid('gv1'), pg_temp.uid('ta1'), p_status, p_type)
  returning id into v_id;
  return v_id;
end $$;
create temp table se (key text primary key, id uuid);
grant all on se to public;
select pg_temp.sudo($$insert into se values ('chot', pg_temp.mk(101, 'DA_CHOT', 'CHINH')), ('nhap', pg_temp.mk(102, 'NHAP', 'CHINH', '14:00', '15:30')), ('done', pg_temp.mk(103, 'DONE', 'CHINH', '16:00', '17:30')), ('kt', pg_temp.mk(104, 'DA_CHOT', 'KIEM_TRA', '20:00', '21:30'))$$);
create function pg_temp.sid(p_key text) returns uuid language sql stable as $$ select id from se where key = p_key $$;
create function pg_temp.stid(p_n integer) returns uuid language sql stable security definer as $$ select id from app.student where code = 'HSB73' || p_n $$;
-- Dòng điểm danh: buổi chốt và buổi done có em 1, 2, 3 (em 3 là học thử); buổi nháp chưa có dòng.
select pg_temp.sudo($$insert into app.session_attendance (session_id, class_id, branch_id, student_id, is_trial)
  select pg_temp.sid(k), (select id from cl), (select id from app.branch where code = 'CS1'), pg_temp.stid(n), n = 3
    from unnest(array['chot', 'done']) k, generate_series(1, 3) n$$);
create function pg_temp.marked(p_n integer) returns text language sql stable security definer as $$
  select teacher_marked_at::text from app.session_attendance where session_id = pg_temp.sid('chot') and student_id = pg_temp.stid(p_n) $$;
create function pg_temp.status(p_n integer) returns text language sql stable security definer as $$
  select teacher_status_code from app.session_attendance where session_id = pg_temp.sid('chot') and student_id = pg_temp.stid(p_n) $$;

grant execute on all functions in schema pg_temp to public;

-- ================= Đọc bảng điểm danh =================
select pg_temp.claims(pg_temp.uid('gv1'), 'aal1');
set local role authenticated;

-- ================= BTVN Giao / Không giao (migration 873) =================
create function pg_temp.mode(p_key text) returns text language sql stable security definer as $$ select homework_mode from app.session_content where session_id = pg_temp.sid(p_key) $$;
create function pg_temp.hw(p_key text) returns text language sql stable security definer as $$ select homework_text from app.session_content where session_id = pg_temp.sid(p_key) $$;
grant execute on all functions in schema pg_temp to public;

select pg_temp.claims(pg_temp.uid('gv1'), 'aal1');
set local role authenticated;
select is(app.save_session_content(pg_temp.sid('chot'), array['Phân số'], null, null, null, false), 1, 'Lưu nội dung chưa chọn BTVN');
reset role;
select is(pg_temp.mode('chot'), null, 'R-V2-35: chưa chọn Giao/Không giao thì chế độ trống');
select pg_temp.claims(pg_temp.uid('gv1'), 'aal1');
set local role authenticated;
select is((app.session_overview(pg_temp.sid('chot')) ->> 'has_content')::boolean, false, 'Buổi thường chưa chọn: chưa đủ bước nội dung');
reset role;
select pg_temp.claims(pg_temp.uid('gv1'), 'aal1');
set local role authenticated;
select is((app.session_overview(pg_temp.sid('chot')) ->> 'has_content')::boolean, false, 'Tổng quan buổi: has_content false khi chưa chọn');
select is(app.save_session_content(pg_temp.sid('chot'), array['Phân số'], null, null, null, false, 'GIAO'), 1, 'Chọn Giao, chưa gõ chữ: lưu nháp được');
reset role;
select is(pg_temp.mode('chot'), 'GIAO', 'Chế độ Giao');
select pg_temp.claims(pg_temp.uid('gv1'), 'aal1');
set local role authenticated;
select is((app.session_overview(pg_temp.sid('chot')) ->> 'has_content')::boolean, false, 'Giao mà chưa có chữ BTVN: chưa đủ bước nội dung');
reset role;
select pg_temp.claims(pg_temp.uid('gv1'), 'aal1');
set local role authenticated;
select is(app.save_session_content(pg_temp.sid('chot'), array['Phân số'], 'Làm bài 1 đến 5', null, null, false, 'GIAO'), 1, 'Giao kèm chữ BTVN');
select is((app.session_overview(pg_temp.sid('chot')) ->> 'homework_mode'), 'GIAO', 'Tổng quan buổi trả homework_mode');
reset role;
select pg_temp.claims(pg_temp.uid('gv1'), 'aal1');
set local role authenticated;
select is((app.session_overview(pg_temp.sid('chot')) ->> 'has_content')::boolean, true, 'Giao kèm chữ BTVN: đủ bước nội dung');
reset role;
select pg_temp.claims(pg_temp.uid('gv1'), 'aal1');
set local role authenticated;
select is(app.save_session_content(pg_temp.sid('chot'), array['Phân số'], null, null, null, false, 'KHONG_GIAO'), 1, 'Chọn Không giao');
reset role;
select is(pg_temp.mode('chot'), 'KHONG_GIAO', 'Chế độ Không giao');
select is(pg_temp.hw('chot'), null, 'Không giao: không có chữ BTVN');
select pg_temp.claims(pg_temp.uid('gv1'), 'aal1');
set local role authenticated;
select is((app.session_overview(pg_temp.sid('chot')) ->> 'has_content')::boolean, true, 'Không giao: đủ bước nội dung');
reset role;
select pg_temp.claims(pg_temp.uid('gv1'), 'aal1');
set local role authenticated;
select is(pg_temp.err($$select app.save_session_content(pg_temp.sid('chot'), array['x'], 'Có chữ', null, null, false, 'KHONG_GIAO')$$), 'HMT_BTVN_MAU_THUAN', 'Không giao mà vẫn nhập chữ BTVN: chặn');
select is(pg_temp.err($$select app.save_session_content(pg_temp.sid('chot'), array['x'], null, null, null, false, 'ABC')$$), 'HMT_BTVN_CHE_DO_SAI', 'Chế độ lạ: chặn');
select is(app.save_session_content(pg_temp.sid('chot'), array['Phân số'], 'Bài 6', null, null, false), 1, 'Gọi kiểu cũ có chữ BTVN');
reset role;
select is(pg_temp.mode('chot'), 'GIAO', 'Kiểu cũ có chữ: tự là Giao');
select pg_temp.claims(pg_temp.uid('gv1'), 'aal1');
set local role authenticated;
select is(app.save_session_content(pg_temp.sid('chot'), array['Phân số'], null, null, null, false), 1, 'Gọi kiểu cũ bỏ chữ BTVN');
reset role;
select is(pg_temp.mode('chot'), 'KHONG_GIAO', 'Kiểu cũ bỏ chữ sau khi từng chọn: Không giao (trống = không giao)');
select throws_ok($$update app.session_content set homework_text = 'x', homework_mode = 'KHONG_GIAO' where session_id = pg_temp.sid('chot')$$, '23514', null, 'Ràng buộc DB: Không giao thì không có chữ BTVN');
select pg_temp.claims(pg_temp.uid('gv1'), 'aal1');
set local role authenticated;
select is(app.save_session_content(pg_temp.sid('kt'), array['Ôn chương 1'], null, null, null, false), 1, 'Buổi Kiểm tra lưu không chọn BTVN');
reset role;
select pg_temp.claims(pg_temp.uid('gv1'), 'aal1');
set local role authenticated;
select is((app.session_overview(pg_temp.sid('kt')) ->> 'has_content')::boolean, true, 'Buổi Kiểm tra: có dòng nội dung là đủ bước, không bắt buộc chọn (R-V2-20)');
reset role;
select pg_temp.claims(pg_temp.uid('gv1'), 'aal1');
set local role authenticated;
select is(pg_temp.err($$select app.save_session_content(pg_temp.sid('done'), array['x'], null, null, null, false, 'KHONG_GIAO')$$), 'HMT_BUOI_DA_DONE', 'Buổi Done: không đổi lựa chọn BTVN');
reset role;
select pg_temp.claims(pg_temp.uid('gv2'), 'aal1');
set local role authenticated;
select is(pg_temp.err($$select app.save_session_content(pg_temp.sid('chot'), array['x'], null, null, null, false, 'KHONG_GIAO')$$), 'HMT_KHONG_CO_QUYEN', 'Giáo viên không được phân công: chặn');
reset role;

-- Buổi Done cũ: có dòng nội dung, chưa có dòng session_content (chưa chọn) vẫn đủ bước nội dung (giữ nguyên, không đòi chọn bù).
select pg_temp.sudo($$insert into app.session_content_line (session_id, branch_id, sort_order, line_text)
  select pg_temp.sid('done'), (select id from app.branch where code = 'CS1'), 1, 'Nội dung buổi cũ'$$);
select pg_temp.sudo($$delete from app.session_content where session_id = pg_temp.sid('done')$$);
select is(app.session_has_content(pg_temp.sid('done')), true, 'Buổi Done cũ không có dòng session_content: vẫn đủ bước nội dung (không làm sai việc còn thiếu)');

select * from finish();
rollback;
