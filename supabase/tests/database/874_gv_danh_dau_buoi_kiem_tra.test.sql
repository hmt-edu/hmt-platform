-- Giáo viên đánh dấu buổi Kiểm tra (migration 874): app.set_session_exam_flag.
-- Luật: R-V2-20 (sửa 14/12), R-GV-08, R-GV-23. Dữ liệu giả.
-- KT74 (migration 872): ghi chú điểm danh của giáo viên và ghi chú gửi giáo viên của vận hành.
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
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@ktra.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, case u.key when 'ta1' then 'Lê Thu Hà (giả)' else 'Giả ' || u.key end, u.key || '@ktra.hoamatoan.invalid',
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
select pg_temp.sudo($$insert into app.parent (code, full_name, phone, branch_id) values ('PHK74A', 'Phụ huynh giả KT74', '0900105004', (select id from app.branch where code = 'CS1'))$$);
select pg_temp.sudo($$insert into app.student (code, parent_id, full_name, birth_year, branch_id)
  select 'HSK74' || n, (select id from app.parent where code = 'PHK74A'), 'Em giả KT74 ' || n, 2012, (select id from app.branch where code = 'CS1') from generate_series(1, 3) n$$);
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
select pg_temp.sudo($$insert into se values ('chot', pg_temp.mk(101, 'DA_CHOT', 'CHINH')), ('nhap', pg_temp.mk(102, 'NHAP', 'CHINH', '14:00', '15:30')), ('done', pg_temp.mk(103, 'DONE', 'CHINH', '16:00', '17:30')), ('kt', pg_temp.mk(104, 'DA_CHOT', 'KIEM_TRA', '20:00', '21:30')), ('cc', pg_temp.mk(105, 'NHAP', 'CUNG_CO', '08:00', '09:30')),
  ('bu', pg_temp.mk(106, 'DA_CHOT', 'HOC_BU', '10:00', '11:30')), ('gk', pg_temp.mk(107, 'DA_CHOT', 'KT_GIUA_KY', '12:00', '13:30')),
  ('cham', pg_temp.mk(108, 'DA_CHOT', 'CHINH', '06:00', '07:30')), ('ktd', pg_temp.mk(109, 'DA_CHOT', 'KIEM_TRA', '22:00', '23:30'))$$);
create function pg_temp.sid(p_key text) returns uuid language sql stable as $$ select id from se where key = p_key $$;
create function pg_temp.stid(p_n integer) returns uuid language sql stable security definer as $$ select id from app.student where code = 'HSK74' || p_n $$;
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

-- ================= Giáo viên đánh dấu buổi Kiểm tra (migration 874) =================
create function pg_temp.ty(p_key text) returns text language sql stable security definer as $$ select type_code from app.class_session where id = pg_temp.sid(p_key) $$;
create function pg_temp.fm(p_key text) returns text language sql stable security definer as $$ select review_form from app.class_session where id = pg_temp.sid(p_key) $$;
grant execute on all functions in schema pg_temp to public;
-- Dữ liệu điểm: buổi 'cham' có điểm nhận xét tiêu chí; buổi 'ktd' có điểm kiểm tra đã chấm.
select pg_temp.sudo($$insert into app.session_attendance (session_id, class_id, branch_id, student_id)
  select pg_temp.sid(k), (select id from cl), (select id from app.branch where code = 'CS1'), pg_temp.stid(1) from unnest(array['cham', 'ktd']) k$$);
select pg_temp.sudo($$insert into app.session_review_criterion (session_id, branch_id, criterion_id, group_code, name, sort_order)
  select pg_temp.sid('cham'), (select id from app.branch where code = 'CS1'), rc.id, 'THAI_DO', 'Tiêu chí giả', 1 from app.review_criterion rc limit 1$$);
select pg_temp.sudo($$insert into app.session_review_score (session_id, branch_id, session_criterion_id, attendance_id, state, score)
  select pg_temp.sid('cham'), (select id from app.branch where code = 'CS1'), c.id, a.id, 'DA_DANH_GIA', 4
    from app.session_review_criterion c join app.session_attendance a on a.session_id = c.session_id where c.session_id = pg_temp.sid('cham')$$);
select pg_temp.sudo($$insert into app.exam_score (attendance_id, session_id, branch_id, total_score, graded)
  select a.id, a.session_id, a.branch_id, 8, true from app.session_attendance a where a.session_id = pg_temp.sid('ktd')$$);

select pg_temp.claims(pg_temp.uid('gv1'), 'aal1');
set local role authenticated;
-- Bật dấu Kiểm tra.
select is(app.set_session_exam_flag(pg_temp.sid('chot'), true) ->> 'type_code', 'KIEM_TRA', 'R-V2-20: giáo viên đánh dấu buổi chính là Kiểm tra');
reset role;
select is(pg_temp.fm('chot'), 'DIEM', 'Form nhận xét tự đổi sang điểm');
select is(pg_temp.ty('chot'), 'KIEM_TRA', 'Loại buổi là Kiểm tra');
select is((select base_type_code from app.class_session where id = pg_temp.sid('chot')), 'CHINH', 'Nhớ loại gốc');
select is((select max_score from app.session_exam where session_id = pg_temp.sid('chot')), (select app.get_setting_int('exam_default_max_score', (select id from app.branch where code = 'CS1')))::numeric, 'Cấu hình kiểm tra mặc định theo tham số');
select is((select entry_mode from app.session_exam where session_id = pg_temp.sid('chot')), 'TONG', 'Mặc định nhập Điểm tổng');
select pg_temp.claims(pg_temp.uid('gv1'), 'aal1');
set local role authenticated;
select is(app.set_session_exam_flag(pg_temp.sid('chot'), true) ->> 'type_code', 'KIEM_TRA', 'Bật lần nữa: không làm gì');
-- Bỏ dấu: về đúng loại gốc.
select is(app.set_session_exam_flag(pg_temp.sid('chot'), false) ->> 'type_code', 'CHINH', 'Bỏ dấu quay về buổi chính');
reset role;
select is(pg_temp.fm('chot'), 'TIEU_CHI', 'Form nhận xét về tiêu chí');
select pg_temp.claims(pg_temp.uid('gv1'), 'aal1');
set local role authenticated;
-- Buổi củng cố bật rồi bỏ: về củng cố.
select is(app.set_session_exam_flag(pg_temp.sid('cc'), true) ->> 'type_code', 'KIEM_TRA', 'Buổi củng cố đánh dấu Kiểm tra được');
select is(app.set_session_exam_flag(pg_temp.sid('cc'), false) ->> 'type_code', 'CUNG_CO', 'Bỏ dấu về đúng buổi củng cố');
-- Loại không đổi được.
select is(pg_temp.err($$select app.set_session_exam_flag(pg_temp.sid('bu'), true)$$), 'HMT_SAI_LOAI_BUOI', 'Buổi học bù không đánh dấu Kiểm tra được');
select is(pg_temp.err($$select app.set_session_exam_flag(pg_temp.sid('gk'), false)$$), 'HMT_SAI_LOAI_BUOI', 'Kiểm tra giữa kỳ do vận hành đặt: giáo viên không bỏ dấu');
select is(app.set_session_exam_flag(pg_temp.sid('gk'), true) ->> 'is_exam', 'true', 'Kiểm tra giữa kỳ bật dấu: không làm gì');
-- Đã có điểm: chặn cả hai chiều.
select is(pg_temp.err($$select app.set_session_exam_flag(pg_temp.sid('cham'), true)$$), 'HMT_BUOI_DA_CO_DIEM', 'Đã có điểm nhận xét: không đổi thành Kiểm tra');
select is(pg_temp.err($$select app.set_session_exam_flag(pg_temp.sid('ktd'), false)$$), 'HMT_SAI_LOAI_BUOI', 'Buổi Kiểm tra vận hành xếp (không có loại gốc): giáo viên không bỏ dấu, buổi không đổi thành CHINH');
select is((select type_code from app.class_session where id = pg_temp.sid('ktd')), 'KIEM_TRA', 'Buổi Kiểm tra vận hành xếp vẫn là Kiểm tra sau khi bị chặn');
select pg_temp.sudo($$update app.class_session set base_type_code = 'CHINH' where id = pg_temp.sid('ktd')$$);
select is(pg_temp.err($$select app.set_session_exam_flag(pg_temp.sid('ktd'), false)$$), 'HMT_BUOI_DA_CO_DIEM', 'Buổi giáo viên tự đánh dấu, đã có điểm kiểm tra: không bỏ dấu');
-- Trạng thái, người, tham số.
select is(pg_temp.err($$select app.set_session_exam_flag(pg_temp.sid('done'), true)$$), 'HMT_BUOI_DA_DONE', 'Buổi Done: giáo viên không đổi loại');
select is(pg_temp.err($$select app.set_session_exam_flag(pg_temp.sid('chot'), null)$$), 'HMT_THIEU_THONG_TIN', 'Thiếu tham số: chặn');
reset role;
select pg_temp.claims(pg_temp.uid('gv2'), 'aal1');
set local role authenticated;
select is(pg_temp.err($$select app.set_session_exam_flag(pg_temp.sid('chot'), true)$$), 'HMT_KHONG_CO_QUYEN', 'R-GV-08: giáo viên không được phân công: chặn');
reset role;
-- Không đổi giờ học: buổi chính và kiểm tra cùng trừ giờ, cùng đánh số.
select is((select app.session_type_deducts_hours('CHINH') = app.session_type_deducts_hours('KIEM_TRA') and app.session_type_numbered('CHINH') = app.session_type_numbered('KIEM_TRA')), true, 'Buổi chính và Kiểm tra cùng trừ giờ, cùng đánh số');
-- Trợ giảng của buổi cũng đánh dấu được; nhật ký ghi lại.
select pg_temp.claims(pg_temp.uid('ta1'), 'aal1');
set local role authenticated;
select is(app.set_session_exam_flag(pg_temp.sid('chot'), true) ->> 'is_exam', 'true', 'Trợ giảng của buổi đánh dấu được');
reset role;
select cmp_ok((select count(*) from app.audit_log where action = 'U' and record_id = pg_temp.sid('chot') and changes ? 'type_code'), '>', 0::bigint, 'Đổi loại buổi có nhật ký thao tác (ghi trường type_code)');

select * from finish();
rollback;
