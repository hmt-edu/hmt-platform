-- C-29-02 (migration 726–729; mục (e): migration 757 của Code B): nhận xét chung cả lớp, cờ Đã xuất ghi người xuất, danh mục ticket giáo viên mục 9.2, ticket sửa sau Done.
-- Luật: BA Cổng GV 29/11 mục 7.2, 7.5, 7.6, 9, 11; R-V2-21, R-V2-38, R-GV-08, R-GIO-07, AS-05, AS-06. Dữ liệu giả.
begin;
create extension if not exists pgtap with schema extensions;
select no_plan();
create function pg_temp.rev_avg(p uuid) returns numeric language sql security definer as $$ select app.review_average(p) $$;
create function pg_temp.rc_count(p text, p_like text default null) returns integer language sql security definer as $$ select count(*)::int from app.review_criteria_for_subject(p) where p_like is null or code like p_like $$;

-- Migration 577: hàm trợ giúp không cấp cho authenticated; bài kiểm gọi qua hàm bọc chạy bằng quyền chủ (pg_temp).
create function pg_temp.session_pending_reason(p uuid) returns text language sql security definer as $$ select app.session_pending_reason(p) $$;
grant execute on function pg_temp.session_pending_reason(uuid) to public;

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
grant execute on all functions in schema pg_temp to public;

create temp table u (key text primary key, id uuid not null default gen_random_uuid());
insert into u (key) values ('admin'), ('bm1'), ('bm5'), ('cskh1'), ('sales1'), ('gv1'), ('gv2');
grant select on u to authenticated;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@d1c.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@d1c.hoamatoan.invalid', (select id from app.branch where code = v.cs), false
  from u join (values ('admin', 'CS1'), ('bm1', 'CS1'), ('bm5', 'CS5'), ('cskh1', 'CS1'), ('sales1', 'CS1'), ('gv1', 'CS1'), ('gv2', 'CS1')) as v (key, cs) on v.key = u.key;
insert into app.user_role (user_id, role_code)
select u.id, v.role from u join (values ('admin', 'ADMIN'), ('bm1', 'BRANCH_MANAGER'), ('bm5', 'BRANCH_MANAGER'), ('cskh1', 'CSKH'),
  ('sales1', 'SALES'), ('gv1', 'TEACHER'), ('gv2', 'TEACHER')) as v (key, role) on v.key = u.key;
update app.user_role set is_active = false where role_code = 'ADMIN' and is_active and user_id not in (select id from u);
select pg_temp.sudo($$insert into app.feature_flag (module_code, branch_id, enabled) select 'VAN_HANH_LOP', id, true from app.branch where code in ('CS1', 'CS5')
  on conflict (module_code, branch_id) do update set enabled = true$$);
-- Q-198: đặt rõ nhánh Bật (không dựa vào mặc định): Done cần nhận xét, điểm.
select pg_temp.sudo($$update app.setting_def set value = 'true' where key = 'session_done_requires_review'$$);
create function pg_temp.uid(p_key text) returns uuid language sql stable as $$ select id from u where key = p_key $$;
create function pg_temp.cs(p_code text) returns uuid language sql stable security definer as $$ select id from app.branch where code = p_code $$;
-- Thứ Hai 4 tuần trước (buổi quá khứ để Done được) và thứ Hai 2 tuần sau (buổi tương lai).
create function pg_temp.past() returns date language sql stable as $$ select (date_trunc('week', current_date) - interval '28 days')::date $$;
create function pg_temp.fut() returns date language sql stable as $$ select (date_trunc('week', current_date) + interval '14 days')::date $$;
create temp table cl (key text primary key, id uuid);
grant all on cl to public;
create function pg_temp.c(p_key text) returns uuid language sql stable as $$ select id from cl where key = p_key $$;
create function pg_temp.mkclass(p_key text, p_type text, p_first date, p_total integer, p_teacher text default 'gv1') returns void language plpgsql as $$
declare v jsonb;
begin
  v := app.create_class(jsonb_build_object('branch_id', pg_temp.cs('CS1'), 'year_code', '2627', 'subject_code', 'TOAN', 'grade_code', 'K08',
    'class_type_code', p_type, 'level_code', case when p_type = 'LR' then null else 'A' end, 'max_students', 0, 'start_date', p_first,
    'total_sessions', p_total,
    'slots', jsonb_build_array(jsonb_build_object('weekday', 1, 'start_time', '18:00', 'end_time', '19:30', 'repeat_weeks', 1,
                                                  'first_date', p_first, 'teacher_id', pg_temp.uid(p_teacher)))));
  insert into cl values (p_key, (v ->> 'id')::uuid);
  perform app.transition_class((v ->> 'id')::uuid, 'DA_TRINH');
  perform app.transition_class((v ->> 'id')::uuid, 'DA_XAC_NHAN');
  perform app.transition_class((v ->> 'id')::uuid, 'DA_DUYET');
end $$;
-- Buổi thứ n (theo ngày) của lớp.
create function pg_temp.s(p_key text, p_n integer) returns uuid language sql stable security definer as $$
  select id from app.class_session where class_id = pg_temp.c(p_key) and session_no = p_n and status_code not in ('HUY_KHONG_PHI', 'DA_THAY') $$;
create temp table en (key text primary key, id uuid);
grant all on en to public;
create function pg_temp.e(p_key text) returns uuid language sql stable as $$ select id from en where key = p_key $$;
create function pg_temp.st(p_n integer) returns uuid language sql stable security definer as $$ select id from app.student where code = 'HSD1C0' || p_n $$;
-- Ghi danh giả; p_old = true thì lùi ngày tạo 60 ngày (tắt tạm trigger điền cột chuẩn) để vào được danh sách buổi quá khứ (R-GIO-02).
create function pg_temp.mke(p_key text, p_n integer, p_old boolean, p_hours numeric) returns void language plpgsql security definer as $$
declare v_id uuid;
begin
  insert into app.enrollment (code, student_id, parent_id, branch_id, subject_code)
  values ('GDC' || p_key, pg_temp.st(p_n), (select parent_id from app.student where id = pg_temp.st(p_n)), pg_temp.cs('CS1'), 'TOAN')
  returning id into v_id;
  if p_old then
    alter table app.enrollment disable trigger enrollment_fill_standard;
    update app.enrollment set created_at = now() - interval '60 days' where id = v_id;
    alter table app.enrollment enable trigger enrollment_fill_standard;
  end if;
  insert into en values (p_key, v_id);
  if p_hours <> 0 then
    perform app.add_opening_hours(v_id, p_hours, 'DOT-D1C');
  end if;
end $$;
grant execute on all functions in schema pg_temp to public;

-- Từ đây chạy với vai trò đăng nhập thật (RLS và quyền gọi hàm có hiệu lực).
-- Mục (f) migration 757: hàm đọc bằng quyền chủ phải tạo trước khi đổi vai (sau đó hàm thuộc vai authenticated).
create function pg_temp.tkt(p uuid) returns app.ticket language sql stable security definer as $$ select * from app.ticket where id = p $$;
grant execute on function pg_temp.tkt(uuid) to public;
create function pg_temp.ops_count(p uuid) returns integer language sql stable security definer as $$ select count(*)::int from app.ticket where session_id = p $$;
grant execute on function pg_temp.ops_count(uuid) to public;
create function pg_temp.sst(p uuid) returns text language sql stable security definer as $$ select status_code from app.class_session where id = p $$;
grant execute on function pg_temp.sst(uuid) to public;
set local role authenticated;

-- ---------- Hồ sơ giả ----------
select pg_temp.sudo($$insert into app.parent (code, full_name, phone, branch_id) values ('PHD1C01', 'Phụ huynh giả C2902', '0900101002', pg_temp.cs('CS1'))$$);
select pg_temp.sudo($$insert into app.student (code, parent_id, full_name, birth_year, branch_id)
  select 'HSD1C0' || n, (select id from app.parent where code = 'PHD1C01'), 'Em giả C2902 ' || n, 2012, pg_temp.cs('CS1') from generate_series(1, 3) n$$);
select pg_temp.sudo($$insert into app.feature_flag (module_code, branch_id, enabled) select 'AFTERSALE', id, true from app.branch where code = 'CS1'
  on conflict (module_code, branch_id) do update set enabled = true$$);
select pg_temp.claims(pg_temp.uid('bm1'), 'aal1');
select pg_temp.mkclass('p', 'CB', pg_temp.past(), 3);
select pg_temp.sudo($$select pg_temp.mke('a', 1, true, 10)$$);
select pg_temp.sudo($$select pg_temp.mke('b', 2, true, 10)$$);
select pg_temp.sudo($$select pg_temp.mke('c', 3, true, 10)$$);
select pg_temp.claims(pg_temp.uid('cskh1'), 'aal1');
select app.assign_enrollment_class(pg_temp.e('a'), pg_temp.c('p'), pg_temp.past());
select app.assign_enrollment_class(pg_temp.e('b'), pg_temp.c('p'), pg_temp.past());
select app.assign_enrollment_class(pg_temp.e('c'), pg_temp.c('p'), pg_temp.past());
select app.close_session(pg_temp.s('p', 1));
select app.close_session(pg_temp.s('p', 2));
select pg_temp.claims(pg_temp.uid('gv1'), 'aal1');
select app.set_attendance_teacher(pg_temp.s('p', 1), jsonb_build_array(jsonb_build_object('student_id', pg_temp.st(1), 'status_code', 'CO_MAT'),
  jsonb_build_object('student_id', pg_temp.st(2), 'status_code', 'DI_MUON'), jsonb_build_object('student_id', pg_temp.st(3), 'status_code', 'VANG_CO_PHEP')));
select app.open_session_review(pg_temp.s('p', 1));
create function pg_temp.crit(p_code text) returns uuid language sql stable security definer as $$ select id from app.review_criterion where code = p_code $$;
grant execute on function pg_temp.crit(text) to public;
select app.set_review_scores(pg_temp.s('p', 1), jsonb_build_array(
  jsonb_build_object('student_id', pg_temp.st(1), 'criterion_id', pg_temp.crit('TD_TAP_TRUNG'), 'state', 'DA_DANH_GIA', 'score', 3),
  jsonb_build_object('student_id', pg_temp.st(2), 'criterion_id', pg_temp.crit('TD_TAP_TRUNG'), 'state', 'DA_DANH_GIA', 'score', 4)));
select app.set_student_review_note(pg_temp.s('p', 1), pg_temp.st(1), 'Nhận xét giả ban đầu');
-- Buổi 1 Done (đặt thẳng: bài này không kiểm điều kiện Done, đã có bài riêng).
select pg_temp.sudo($$update app.class_session set status_code = 'DONE' where id = pg_temp.s('p', 1)$$);

-- ================= (a) Nhận xét chung cả lớp (BA 7.2) =================
select is(app.save_session_content(pg_temp.s('p', 2), array['Phân số'], null, null, '  Cả lớp tập trung tốt  '), 1, 'Đúng: giáo viên lưu nội dung kèm nhận xét chung cả lớp');
select is(app.session_overview(pg_temp.s('p', 2)) ->> 'class_comment', 'Cả lớp tập trung tốt', 'Đúng: màn Buổi dạy đọc được nhận xét chung (cắt khoảng trắng)');
select app.save_session_content(pg_temp.s('p', 2), array['Phân số', 'Số thập phân'], null, null);
select is(app.session_overview(pg_temp.s('p', 2)) ->> 'class_comment', 'Cả lớp tập trung tốt', 'Không gửi ô nhận xét chung (giao diện cũ) thì giữ nguyên, không mất');
select app.save_session_content(pg_temp.s('p', 2), array['Phân số'], null, null, '');
select is(app.session_overview(pg_temp.s('p', 2)) ->> 'class_comment', null, 'Gửi chuỗi rỗng thì xoá nhận xét chung (không bắt buộc)');
select is(pg_temp.err($$select app.save_session_content(pg_temp.s('p', 1), array['Sửa'], null, null, 'Sửa sau Done')$$), 'HMT_BUOI_DA_DONE', 'Chặn: sau Done không sửa nhận xét chung cả lớp (R-GV-08)');
select pg_temp.claims(pg_temp.uid('gv2'), 'aal1');
select is(pg_temp.err($$select app.save_session_content(pg_temp.s('p', 2), array['x'], null, null, 'x')$$), 'HMT_KHONG_CO_QUYEN', 'Chặn: giáo viên không được phân công không lưu nhận xét chung (R-GV-08)');

-- ================= (b) Cờ Đã xuất ghi người xuất, lúc xuất (R-V2-38, BA 11) =================
select is(pg_temp.err($$select app.set_review_exported(pg_temp.s('p', 1), pg_temp.st(1), true)$$), 'HMT_KHONG_CO_QUYEN', 'Chặn: giáo viên khác không đặt cờ Đã xuất');
select pg_temp.claims(pg_temp.uid('cskh1'), 'aal1');
select lives_ok($$select app.set_review_exported(pg_temp.s('p', 1), pg_temp.st(1), true)$$, 'Đúng: CSKH xuất thay được sau Done (BA 11)');
select is((select m ->> 'exported_by_name' from jsonb_array_elements(app.review_export_marks(pg_temp.s('p', 1))) m where (m ->> 'student_id')::uuid = pg_temp.st(1)),
          'Giả cskh1', 'Cờ Đã xuất ghi tên người xuất (CSKH xuất thay)');
select ok((select (m ->> 'exported_at') is not null from jsonb_array_elements(app.review_export_marks(pg_temp.s('p', 1))) m where (m ->> 'student_id')::uuid = pg_temp.st(1)),
          'Cờ Đã xuất ghi lúc xuất');
select pg_temp.claims(pg_temp.uid('gv1'), 'aal1');
select app.set_review_exported(pg_temp.s('p', 1), pg_temp.st(1), true);
select is((select m ->> 'exported_by_name' from jsonb_array_elements(app.review_export_marks(pg_temp.s('p', 1))) m where (m ->> 'student_id')::uuid = pg_temp.st(1)),
          'Giả gv1', 'Xuất lại: chỉ giữ người xuất gần nhất (không lịch sử, R-V2-38)');
select app.set_review_exported(pg_temp.s('p', 1), pg_temp.st(1), false);
select is(jsonb_array_length(app.review_export_marks(pg_temp.s('p', 1))), 0, 'Bỏ cờ thì không còn trong danh sách đã xuất');
select is((select count(*)::int from app.session_student_review where session_id = pg_temp.s('p', 1) and not exported and (exported_at is not null or exported_by is not null)),
          0, 'Bỏ cờ thì xoá người xuất, lúc xuất');

-- ================= (c) Danh mục ticket giáo viên mục 9.2 (AS-05, AS-06) =================
create function pg_temp.opt() returns jsonb language sql as $$ select app.teacher_ticket_options() -> 'categories' $$;
grant execute on function pg_temp.opt() to public;
select set_eq($$select distinct c ->> 'group_name' from jsonb_array_elements(pg_temp.opt()) c$$,
              array['Buổi học', 'Học sinh', 'Cơ sở vật chất, học liệu', 'Công việc của tôi', 'Sửa sau Done'], 'Form tạo ticket: 5 nhóm của mục 9.2 (mig 755 có ô Buổi nên hiện lại nhóm Sửa sau Done)');
select is((select count(*)::int from jsonb_array_elements(pg_temp.opt()) c where c ->> 'code' in ('GV_11_01', 'GV_11_02')), 2,
          'Form tạo ticket có ô Buổi (mig 755) nên hiện nhóm con Sửa điểm danh, Sửa nhận xét');
select is((select c ->> 'group_name' from jsonb_array_elements(pg_temp.opt()) with ordinality x (c, o) order by o limit 1), 'Buổi học', 'Nhóm Buổi học đứng đầu form');
select is((select count(*)::int from jsonb_array_elements(pg_temp.opt())), 18, 'Form hiện đủ 18 nhóm con của mục 9.2');
select is((select c ->> 'nature_code' from jsonb_array_elements(pg_temp.opt()) c where c ->> 'name' = 'Học kém'), 'PHAN_ANH', 'Nhóm Học sinh mang tính chất Phản ánh (AS-05)');
select is((select nature_code from app.ticket_category where code = 'GV_11_02'), 'HO_TRO', 'Nhóm Sửa sau Done mang tính chất Cần hỗ trợ (AS-05)');
select is((select default_priority from app.ticket_category where code = 'GV_01_08'), 'KHAN', 'An toàn, sức khoẻ mặc định Khẩn (AS-08)');
select is((select (c ->> 'requires_student')::boolean from jsonb_array_elements(pg_temp.opt()) c where c ->> 'name' = 'Nghỉ nhiều'), true, 'Nghỉ nhiều vẫn bắt buộc học sinh');
select is((select count(*)::int from app.ticket_category where code = 'GV_03_01' and not is_active), 1, 'Nhóm con cũ ngoài mục 9.2 chỉ Ngừng, không xoá (AS-06)');
select is(pg_temp.err($$select app.teacher_create_ticket(jsonb_build_object('category_code', 'GV_03_01', 'title', 'x', 'description', 'x'))$$) is not null, true, 'Chặn: không tạo được ticket bằng nhóm con đã Ngừng');

-- ================= (d) Ticket sửa sau Done (R-V2-21, BA 7.6, 11) =================
create function pg_temp.mk(p_cat text, p_session uuid, p_student uuid, p_desc text default 'Chấm nhầm em') returns jsonb language sql as $$
  select app.teacher_create_ticket(jsonb_build_object('category_code', p_cat, 'class_id', pg_temp.c('p'), 'session_id', p_session,
    'student_id', p_student, 'title', 'Xin sửa', 'description', p_desc, 'reason_code', 'KHAC')) $$;
grant execute on function pg_temp.mk(text, uuid, uuid, text) to public;
create temp table tk (key text primary key, id uuid);
grant all on tk to public;
create function pg_temp.t(p_key text) returns uuid language sql stable as $$ select id from tk where key = p_key $$;
grant execute on function pg_temp.t(text) to public;

select is(pg_temp.err($$select pg_temp.mk('GV_11_02', null, pg_temp.st(1))$$), 'HMT_THIEU_THONG_TIN', 'Chặn: ticket sửa nhận xét phải gắn buổi');
select is(pg_temp.err($$select pg_temp.mk('GV_11_02', pg_temp.s('p', 2), pg_temp.st(1))$$), 'HMT_BUOI_CHUA_DONE', 'Chặn: buổi chưa Done thì sửa thẳng, không cần ticket (R-V2-21)');
select is(pg_temp.err($$select pg_temp.mk('GV_11_02', pg_temp.s('p', 1), pg_temp.st(3))$$), 'HMT_EM_KHONG_CO_MAT', 'Chặn: em vắng không có nhận xét để sửa');
insert into tk select 'nx1', (pg_temp.mk('GV_11_02', pg_temp.s('p', 1), pg_temp.st(1)) ->> 'id')::uuid;
select is((select status_code from app.session_edit_request where ticket_id = pg_temp.t('nx1')), 'CHO_DUYET', 'Đúng: giáo viên của buổi gửi ticket sửa nhận xét, yêu cầu Chờ duyệt');
select is((select reason from app.session_edit_request where ticket_id = pg_temp.t('nx1')), 'Chấm nhầm em', 'Yêu cầu chụp lý do từ mô tả ticket');
select is(pg_temp.err($$select pg_temp.mk('GV_11_02', pg_temp.s('p', 1), pg_temp.st(1))$$), 'HMT_DA_CO_YEU_CAU_SUA', 'Chặn: mỗi em mỗi loại chỉ một yêu cầu đang mở');
select is(pg_temp.err($$select app.apply_session_edit(pg_temp.t('nx1'), jsonb_build_object('comment', 'Sửa'))$$), 'HMT_YEU_CAU_CHUA_DUYET', 'Chặn: chưa duyệt thì giáo viên chưa sửa được');
select is(jsonb_array_length(app.session_edit_requests(pg_temp.s('p', 1))), 1, 'Giáo viên thấy yêu cầu sửa của buổi mình');
select pg_temp.claims(pg_temp.uid('gv2'), 'aal1');
select is(pg_temp.err($$select pg_temp.mk('GV_11_02', pg_temp.s('p', 1), pg_temp.st(2))$$), 'HMT_KHONG_CO_QUYEN', 'Chặn: giáo viên khác không gửi yêu cầu sửa lớp không phân công');
select is((select count(*)::int from app.session_edit_request), 0, 'RLS: giáo viên khác không đọc được yêu cầu sửa');
select pg_temp.claims(pg_temp.uid('cskh1'), 'aal1');
select is(pg_temp.err($$select app.decide_session_edit_request(pg_temp.t('nx1'), true)$$), 'HMT_KHONG_CO_QUYEN', 'Chặn: CSKH không duyệt mở sửa (chỉ quản lý đào tạo)');
select pg_temp.claims(pg_temp.uid('bm5'), 'aal1');
select is(pg_temp.err($$select app.decide_session_edit_request(pg_temp.t('nx1'), true)$$), 'HMT_KHONG_CO_QUYEN', 'Chặn: quản lý cơ sở khác không duyệt');
select pg_temp.claims(pg_temp.uid('bm1'), 'aal1');
select is(pg_temp.err($$select app.decide_session_edit_request(pg_temp.t('nx1'), false)$$), 'HMT_CAN_GHI_CHU', 'Chặn: từ chối phải ghi lý do');
select is(app.decide_session_edit_request(pg_temp.t('nx1'), true), 'DA_DUYET', 'Đúng: quản lý đào tạo (Điểm danh · Duyệt) duyệt mở sửa');
select is(pg_temp.err($$select app.decide_session_edit_request(pg_temp.t('nx1'), true)$$), 'HMT_YEU_CAU_DA_XU_LY', 'Chặn: không duyệt lại yêu cầu đã xử lý');
select is(pg_temp.err($$select app.apply_session_edit(pg_temp.t('nx1'), jsonb_build_object('comment', 'Sửa'))$$), 'HMT_KHONG_CO_QUYEN', 'Chặn: người duyệt không tự sửa thay giáo viên');
select pg_temp.claims(pg_temp.uid('gv1'), 'aal1');
select is(pg_temp.err($$select app.apply_session_edit(pg_temp.t('nx1'), jsonb_build_object('comment', 'Nhận xét giả ban đầu'))$$), 'HMT_KHONG_CO_THAY_DOI', 'Chặn: không đổi ô nào thì không đóng yêu cầu');
select is(pg_temp.err($$select app.apply_session_edit(pg_temp.t('nx1'), jsonb_build_object('scores', jsonb_build_array(jsonb_build_object('criterion_id', pg_temp.crit('TD_TAP_TRUNG'), 'state', 'DA_DANH_GIA', 'score', 6))))$$),
          'HMT_DIEM_KHONG_HOP_LE', 'Chặn: điểm sửa ngoài 1 đến 5 (R-V2-19)');
select is(app.apply_session_edit(pg_temp.t('nx1'), jsonb_build_object('comment', 'Nhận xét giả đã sửa',
          'scores', jsonb_build_array(jsonb_build_object('criterion_id', pg_temp.crit('TD_TAP_TRUNG'), 'state', 'DA_DANH_GIA', 'score', 5)))), 2,
          'Đúng: giáo viên sửa đúng em đã được duyệt (một điểm, một nhận xét)');
select is((select sc.score::int from app.session_review_score sc join app.session_attendance a on a.id = sc.attendance_id
            where a.session_id = pg_temp.s('p', 1) and a.student_id = pg_temp.st(1) and sc.session_criterion_id =
                  (select id from app.session_review_criterion where session_id = pg_temp.s('p', 1) and criterion_id = pg_temp.crit('TD_TAP_TRUNG'))), 5, 'Điểm đã đổi sau Done');
select is((select sc.score::int from app.session_review_score sc join app.session_attendance a on a.id = sc.attendance_id
            where a.session_id = pg_temp.s('p', 1) and a.student_id = pg_temp.st(2) and sc.session_criterion_id =
                  (select id from app.session_review_criterion where session_id = pg_temp.s('p', 1) and criterion_id = pg_temp.crit('TD_TAP_TRUNG'))), 4, 'Em khác không bị đổi');
select is((select old_value || '→' || new_value || ' · ' || reason from app.session_edit_log where request_id = (select id from app.session_edit_request where ticket_id = pg_temp.t('nx1')) and field_code = 'DIEM_TIEU_CHI'),
          '3→5 · Chấm nhầm em', 'Nhật ký ghi cũ, mới, lý do (BA 11)');
select is((select created_by from app.session_edit_log where request_id = (select id from app.session_edit_request where ticket_id = pg_temp.t('nx1')) and field_code = 'NHAN_XET_CHUNG'),
          pg_temp.uid('gv1'), 'Nhật ký ghi người sửa');
select is((select status_code from app.session_edit_request where ticket_id = pg_temp.t('nx1')), 'DA_SUA', 'Sửa xong: yêu cầu Đã sửa');
select is(pg_temp.err($$select app.apply_session_edit(pg_temp.t('nx1'), jsonb_build_object('comment', 'Lần hai'))$$), 'HMT_YEU_CAU_DA_XU_LY', 'Chặn: mỗi yêu cầu chỉ sửa một lần');
select is(pg_temp.err($$select app.set_student_review_note(pg_temp.s('p', 1), pg_temp.st(1), 'Sửa thẳng')$$), 'HMT_BUOI_DA_DONE', 'Chặn: ngoài luồng ticket giáo viên vẫn không sửa thẳng sau Done');

-- Sửa điểm danh qua ticket: giáo viên chỉ gửi yêu cầu, quản lý cơ sở sửa (R-GIO-07, R-GV-23, anh chốt 30/11).
insert into tk select 'dd3', (pg_temp.mk('GV_11_01', pg_temp.s('p', 1), pg_temp.st(3), 'Em có đi học, chấm nhầm vắng') ->> 'id')::uuid;
select is((select status_code from app.session_edit_request where ticket_id = pg_temp.t('dd3')), 'CHO_DUYET', 'Đúng: giáo viên gửi ticket sửa điểm danh, yêu cầu Chờ duyệt');
select is(pg_temp.err($$select app.apply_session_edit(pg_temp.t('dd3'), jsonb_build_object('status_code', 'CO_MAT', 'reason_code', 'SUA_SAI_DANH_SACH_DIEM_DANH'))$$),
          'HMT_DIEM_DANH_QUAN_LY_SUA', 'Chặn R-GV-23: giáo viên không tự ghi điểm danh sau Done');
select pg_temp.claims(pg_temp.uid('bm1'), 'aal1');
select is(pg_temp.err($$select app.decide_session_edit_request(pg_temp.t('dd3'), true)$$), 'HMT_DIEM_DANH_QUAN_LY_SUA',
          'Chặn R-GV-23: không «duyệt mở sửa» điểm danh cho giáo viên; quản lý sửa thẳng');
select is(pg_temp.err($$select app.correct_attendance_after_done(pg_temp.s('p', 1), pg_temp.st(3), 'CO_MAT', null)$$) is not null, true,
          'Chặn R-GIO-07: quản lý sửa điểm danh sau Done phải chọn lý do');
select lives_ok($$select app.correct_attendance_after_done(pg_temp.s('p', 1), pg_temp.st(3), 'CO_MAT', 'SUA_SAI_DANH_SACH_DIEM_DANH')$$,
          'Đúng R-GV-23: quản lý cơ sở sửa điểm danh sau Done');
select is((select teacher_status_code || ' · ' || correction_reason_code from app.session_attendance where session_id = pg_temp.s('p', 1) and student_id = pg_temp.st(3)),
          'CO_MAT · SUA_SAI_DANH_SACH_DIEM_DANH', 'Điểm danh đổi, ghi lý do như sửa sau Done (R-GIO-07)');
select is((select status_code || ' · ' || (applied_by = pg_temp.uid('bm1'))::text from app.session_edit_request where ticket_id = pg_temp.t('dd3')), 'DA_SUA · true',
          'Yêu cầu của giáo viên đóng «Đã sửa», người sửa là quản lý');
select is((select old_value || '→' || new_value from app.session_edit_log where field_code = 'DIEM_DANH'), 'VANG_CO_PHEP→CO_MAT', 'Nhật ký điểm danh ghi cũ, mới (BA 11)');
select is((select created_by from app.session_edit_log where field_code = 'DIEM_DANH'), pg_temp.uid('bm1'), 'Nhật ký điểm danh ghi người sửa là quản lý');
select matches((select reason from app.session_edit_log where field_code = 'DIEM_DANH'), '^Em có đi học, chấm nhầm vắng · .+', 'Nhật ký điểm danh ghi lý do giáo viên và lý do danh mục');
select pg_temp.claims(pg_temp.uid('gv1'), 'aal1');

-- Từ chối.
insert into tk select 'nx2', (pg_temp.mk('GV_11_02', pg_temp.s('p', 1), pg_temp.st(1), 'Muốn sửa tiếp') ->> 'id')::uuid;
select pg_temp.claims(pg_temp.uid('bm1'), 'aal1');
select is(app.decide_session_edit_request(pg_temp.t('nx2'), false, 'Nhận xét đã đúng'), 'TU_CHOI', 'Đúng: quản lý đào tạo từ chối kèm lý do');
select pg_temp.claims(pg_temp.uid('gv1'), 'aal1');
select is(pg_temp.err($$select app.apply_session_edit(pg_temp.t('nx2'), jsonb_build_object('comment', 'x'))$$), 'HMT_YEU_CAU_DA_XU_LY', 'Chặn: yêu cầu bị từ chối thì không sửa được');
-- Vòng đời ticket (Ra soát RS-30-01): ticket huỷ thì yêu cầu đóng theo; duyệt, sửa đều kiểm ticket còn mở.
insert into tk select 'nx3', (pg_temp.mk('GV_11_02', pg_temp.s('p', 1), pg_temp.st(1), 'Sửa lần ba') ->> 'id')::uuid;
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');
select app.change_ticket_status(pg_temp.t('nx3'), 'DA_HUY', 'Gửi nhầm');
select is((select status_code from app.session_edit_request where ticket_id = pg_temp.t('nx3')), 'DA_DONG', 'Ticket huỷ: yêu cầu Chờ duyệt đóng theo');
select pg_temp.claims(pg_temp.uid('bm1'), 'aal1');
select is(pg_temp.err($$select app.decide_session_edit_request(pg_temp.t('nx3'), true)$$), 'HMT_TICKET_DA_DONG', 'Chặn: không duyệt yêu cầu của ticket đã huỷ');
select pg_temp.claims(pg_temp.uid('gv1'), 'aal1');
insert into tk select 'nx4', (pg_temp.mk('GV_11_02', pg_temp.s('p', 1), pg_temp.st(1), 'Sửa lần bốn') ->> 'id')::uuid;
select is((select status_code from app.session_edit_request where ticket_id = pg_temp.t('nx4')), 'CHO_DUYET', 'Ticket huỷ nhả chỗ: gửi được yêu cầu mới cùng em, cùng loại');
select pg_temp.claims(pg_temp.uid('bm1'), 'aal1');
select app.decide_session_edit_request(pg_temp.t('nx4'), true);
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');
select app.change_ticket_status(pg_temp.t('nx4'), 'DA_HUY', 'Không cần sửa nữa');
select is((select status_code from app.session_edit_request where ticket_id = pg_temp.t('nx4')), 'DA_DONG', 'Ticket huỷ: yêu cầu Đã duyệt chưa sửa cũng đóng theo');
select pg_temp.claims(pg_temp.uid('gv1'), 'aal1');
select is(pg_temp.err($$select app.apply_session_edit(pg_temp.t('nx4'), jsonb_build_object('comment', 'Sửa muộn'))$$), 'HMT_TICKET_DA_DONG', 'Chặn: ticket đã huỷ thì giáo viên không sửa được nữa');
select is((select count(*)::int from app.session_edit_log), 3, 'Giáo viên của buổi đọc được nhật ký sửa (3 ô)');
select pg_temp.claims(pg_temp.uid('gv2'), 'aal1');
select is((select count(*)::int from app.session_edit_log), 0, 'RLS: giáo viên khác không đọc được nhật ký sửa');

-- ================= (e) Migration 757: hộp thoại «Gửi ticket sửa nhận xét hoặc điểm danh» (GV2-01 v10) =================
-- Từ 757 ticket sửa sau Done nhận lý do danh mục SESSION_EDIT_REASON (pg_temp.mk gửi «Khác»); hộp thoại GV2-01 bắt buộc, form GV-14 (755) không có ô.
create function pg_temp.eo(p uuid) returns jsonb language sql as $$ select app.teacher_session_edit_options(p) $$;
grant execute on function pg_temp.eo(uuid) to public;
create function pg_temp.mk2(p_student uuid, p_reason text) returns jsonb language sql as $$
  select app.teacher_create_ticket(jsonb_build_object('category_code', 'GV_11_02', 'class_id', pg_temp.c('p'), 'session_id', pg_temp.s('p', 1),
    'student_id', p_student, 'title', 'Xin sửa', 'description', 'Tiêu chí Tập trung chấm mức 4, xin sửa thành mức 3', 'reason_code', p_reason)) $$;
grant execute on function pg_temp.mk2(uuid, text) to public;
select is(pg_temp.err($$select pg_temp.eo(pg_temp.s('p', 1))$$), 'HMT_KHONG_CO_QUYEN', '757 Chặn R-GV-08: giáo viên không dạy buổi không mở được hộp thoại ticket sửa');
select pg_temp.claims(pg_temp.uid('cskh1'), 'aal1');
select is(pg_temp.err($$select pg_temp.eo(pg_temp.s('p', 1))$$), 'HMT_KHONG_CO_QUYEN', '757 Chặn: CSKH không dùng hộp thoại ticket sửa của giáo viên');
select pg_temp.claims(pg_temp.uid('gv1'), 'aal1');
select is(pg_temp.err($$select pg_temp.eo(gen_random_uuid())$$), 'HMT_KHONG_TIM_THAY', '757 Chặn: buổi không có');
select is(pg_temp.err($$select pg_temp.eo(pg_temp.s('p', 2))$$), 'HMT_BUOI_CHUA_DONE', '757 Chặn R-V2-21: buổi chưa Done thì sửa thẳng, không mở hộp thoại ticket sửa');
select is((select string_agg((c ->> 'code') || ':' || (c ->> 'edit_target'), ',' order by c ->> 'code') from jsonb_array_elements(pg_temp.eo(pg_temp.s('p', 1)) -> 'categories') c),
          'GV_11_01:DIEM_DANH,GV_11_02:NHAN_XET', '757 Đúng: hộp thoại nhận hai nhóm con sửa sau Done kèm loại sửa từ máy chủ (giao diện không viết cứng mã)');
select is((select string_agg(r ->> 'name', ' | ' order by o) from jsonb_array_elements(pg_temp.eo(pg_temp.s('p', 1)) -> 'reasons') with ordinality x (r, o)),
          'Chấm nhầm mức tiêu chí | Nhận xét có lỗi chữ hoặc sai tên | Nhập nhầm em | Khác', '757 Ô «Lý do»: 4 lựa chọn đúng khung laptop, theo thứ tự danh mục');
select is((select s ->> 'status_code' from jsonb_array_elements(pg_temp.eo(pg_temp.s('p', 1)) -> 'students') s where (s ->> 'id')::uuid = pg_temp.st(3)),
          'CO_MAT', '757 Ô «Chọn em»: danh sách em của buổi kèm điểm danh hiện tại');
select is(pg_temp.err($$select pg_temp.mk2(pg_temp.st(2), 'KHONG_CO_MA_NAY')$$), 'HMT_DANH_MUC_KHONG_CO', '757 Chặn: lý do ngoài danh mục');
select pg_temp.sudo($$update app.catalog_item set is_active = false where catalog_code = 'SESSION_EDIT_REASON' and code = 'KHAC'$$);
select is(pg_temp.err($$select pg_temp.mk2(pg_temp.st(2), 'KHAC')$$), 'HMT_DANH_MUC_KHONG_CO', '757 Chặn AS-06: lý do đã Ngừng không chọn được');
select is(jsonb_array_length(pg_temp.eo(pg_temp.s('p', 1)) -> 'reasons'), 3, '757 Admin Ngừng lý do thì hộp thoại không còn lựa chọn đó');
select pg_temp.sudo($$update app.catalog_item set is_active = true where catalog_code = 'SESSION_EDIT_REASON' and code = 'KHAC'$$);
select is((select count(*)::int from app.session_edit_request where student_id = pg_temp.st(2)), 0, '757 Gửi bị chặn thì không tạo yêu cầu sửa');
insert into tk select 'nx5', (pg_temp.mk2(pg_temp.st(2), 'NHAP_NHAM_EM') ->> 'id')::uuid;
select is((select reason_code || ' · ' || reason || ' · ' || status_code from app.session_edit_request where ticket_id = pg_temp.t('nx5')),
          'NHAP_NHAM_EM · Tiêu chí Tập trung chấm mức 4, xin sửa thành mức 3 · CHO_DUYET', '757 Đúng: giáo viên của buổi gửi ticket kèm lý do danh mục và nội dung cần sửa');
select is((select s -> 'open_targets' from jsonb_array_elements(pg_temp.eo(pg_temp.s('p', 1)) -> 'students') s where (s ->> 'id')::uuid = pg_temp.st(2)),
          '["NHAN_XET"]'::jsonb, '757 Em đang có yêu cầu mở thì hộp thoại biết loại sửa đó (mỗi em mỗi loại một yêu cầu mở)');
select is((select r ->> 'reason_name' from jsonb_array_elements(app.session_edit_requests(pg_temp.s('p', 1))) r where (r ->> 'ticket_id')::uuid = pg_temp.t('nx5')),
          'Nhập nhầm em', '757 Danh sách yêu cầu sửa của buổi trả tên lý do');
insert into tk select 'dd6', (app.teacher_create_ticket(jsonb_build_object('category_code', 'GV_11_01', 'class_id', pg_temp.c('p'), 'session_id', pg_temp.s('p', 1),
  'student_id', pg_temp.st(2), 'title', 'Xin sửa', 'description', 'Em có mặt, chấm nhầm')) ->> 'id')::uuid;
select is((select coalesce(reason_code, 'trống') || ' · ' || status_code from app.session_edit_request where ticket_id = pg_temp.t('dd6')), 'trống · CHO_DUYET',
          '757 Form GV-14 (755) chưa có ô Lý do: vẫn gửi được, lý do danh mục để trống');

-- ================= (f) Migration 757: «Báo vận hành» khi tới giờ học mà danh sách chưa chốt (GV2-01 v10, Chat chốt 30/11 16:00) =================
-- Buổi 3 của lớp p: Nháp (chưa chốt danh sách), ngày đã qua. Buổi 2 Đã chốt, buổi 1 Done.
create function pg_temp.ops(p uuid, p_note text default null) returns jsonb language sql as $$ select app.teacher_report_session_ops(p, p_note) $$;
grant execute on function pg_temp.ops(uuid, text) to public;
select is(pg_temp.sst(pg_temp.s('p', 3)), 'NHAP', '757 Dữ liệu giả: buổi 3 còn Nháp');
select pg_temp.claims(pg_temp.uid('gv2'), 'aal1');
select is(pg_temp.err($$select pg_temp.ops(pg_temp.s('p', 3))$$), 'HMT_KHONG_CO_QUYEN', '757 Chặn R-GV-08: giáo viên không dạy buổi không báo vận hành được');
select pg_temp.claims(pg_temp.uid('cskh1'), 'aal1');
select is(pg_temp.err($$select pg_temp.ops(pg_temp.s('p', 3))$$), 'HMT_KHONG_CO_QUYEN', '757 Chặn: CSKH không báo vận hành thay giáo viên');
select pg_temp.claims(pg_temp.uid('gv1'), 'aal1');
select is(pg_temp.err($$select pg_temp.ops(pg_temp.s('p', 2))$$), 'HMT_BUOI_DA_CHOT', '757 Chặn: buổi đã chốt danh sách thì không cần báo vận hành');
select is(pg_temp.err($$select pg_temp.ops(pg_temp.s('p', 1))$$), 'HMT_BUOI_DA_CHOT', '757 Chặn: buổi Done không báo vận hành');
select pg_temp.sudo($$update app.class_session set session_date = current_date + 14 where id = pg_temp.s('p', 3)$$);
select is(pg_temp.err($$select pg_temp.ops(pg_temp.s('p', 3))$$), 'HMT_CHUA_TOI_GIO_HOC', '757 Chặn: chưa tới giờ học thì chưa báo vận hành');
select pg_temp.sudo($$update app.class_session set session_date = pg_temp.past() + 14 where id = pg_temp.s('p', 3)$$);
insert into tk select 'op1', (pg_temp.ops(pg_temp.s('p', 3), '  Lớp đã vào phòng, có 8 em  ') ->> 'id')::uuid;
select is((select concat_ws(' · ', t.ticket_type, t.category_code, t.priority_code, coalesce(t.team_code, 'chưa gán đội'), t.status_code, (t.session_id = pg_temp.s('p', 3))::text,
                  (t.class_id = pg_temp.c('p'))::text, (t.sender_user_id = pg_temp.uid('gv1'))::text) from pg_temp.tkt(pg_temp.t('op1')) t),
          'GV · GV_10_07 · CAO · chưa gán đội · MOI · true · true · true', '757 Đúng: giáo viên của buổi báo vận hành thành ticket giáo viên, mức Cao, Mới, chưa gán đội (anh chốt 16:05), gắn buổi');
-- Anh chốt 16:05: CSKH, Quản lý cơ sở, Admin đều thấy trong phạm vi cơ sở; ai nhận thì giao cho mình.
select pg_temp.claims(pg_temp.uid('cskh1'), 'aal1');
select is((select count(*)::int from app.ticket where id = pg_temp.t('op1')), 1, '757 CSKH cơ sở của buổi thấy báo vận hành');
select pg_temp.claims(pg_temp.uid('bm5'), 'aal1');
select is((select count(*)::int from app.ticket where id = pg_temp.t('op1')), 0, '757 Quản lý cơ sở khác không thấy báo vận hành');
select pg_temp.claims(pg_temp.uid('bm1'), 'aal1');
select is((select count(*)::int from app.ticket where id = pg_temp.t('op1')), 1, '757 Quản lý cơ sở của buổi thấy báo vận hành');
select pg_temp.claims(pg_temp.uid('cskh1'), 'aal1');
select lives_ok($$select app.assign_ticket(pg_temp.t('op1'), 'CSKH', pg_temp.uid('cskh1'))$$, '757 CSKH nhận báo vận hành, giao cho mình');
select is((select status_code || ' · ' || team_code from pg_temp.tkt(pg_temp.t('op1'))), 'DA_GIAO · CSKH', '757 Nhận xong: Đã giao, đội của người nhận');
select pg_temp.claims(pg_temp.uid('gv1'), 'aal1');
select is((select description from pg_temp.tkt(pg_temp.t('op1'))), E'Đã tới giờ học, danh sách học sinh chưa chốt\nGhi chú thêm: Lớp đã vào phòng, có 8 em',
          '757 Nội dung điền sẵn theo khung, thêm ghi chú (cắt khoảng trắng)');
select is((select resolve_due_at - created_at from pg_temp.tkt(pg_temp.t('op1'))), interval '1 hour', '757 Hạn xử lý theo tham số ops_report_resolve_hours (mặc định 1 giờ)');
select ok((select response_due_at <= resolve_due_at from pg_temp.tkt(pg_temp.t('op1'))), '757 Hạn phản hồi không muộn hơn hạn xử lý');
select is((select (pg_temp.ops(pg_temp.s('p', 3)) ->> 'id')::uuid), pg_temp.t('op1'), '757 Chống trùng: gửi lần hai trả báo đang mở');
select is((pg_temp.ops(pg_temp.s('p', 3)) ->> 'existing')::boolean, true, '757 Chống trùng: kết quả báo là báo đã có');
select is(pg_temp.ops_count(pg_temp.s('p', 3)), 1, '757 Chống trùng: buổi chỉ có một báo vận hành');
select is((select count(*)::int from jsonb_array_elements(pg_temp.opt()) c where c ->> 'code' = 'GV_10_07'), 0, '757 Form tạo ticket GV-14 không hiện nhóm con Báo vận hành (cần buổi)');
select is(pg_temp.err(format($q$select app.teacher_create_ticket(jsonb_build_object('category_code', 'GV_10_07', 'class_id', %L, 'session_id', %L,
  'title', 'Báo vận hành gửi thẳng', 'description', 'x'))$q$, pg_temp.c('p'), pg_temp.s('p', 3))), 'HMT_TICKET_NHOM_SAI',
  '757 Chặn: gọi thẳng teacher_create_ticket với nhóm con Báo vận hành bị từ chối (chỉ gửi qua teacher_report_session_ops)');
select is(pg_temp.ops_count(pg_temp.s('p', 3)), 1, '757 Chặn: gọi thẳng không tạo thêm báo vận hành');
-- Báo đã huỷ thì gửi được báo mới; hạn đọc lại tham số (không viết số trong code).
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');
select app.change_ticket_status(pg_temp.t('op1'), 'DA_HUY', 'Đã chốt tay');
select pg_temp.sudo($$update app.setting_def set value = '3' where key = 'ops_report_resolve_hours'$$);
select pg_temp.claims(pg_temp.uid('gv1'), 'aal1');
insert into tk select 'op2', (pg_temp.ops(pg_temp.s('p', 3)) ->> 'id')::uuid;
select isnt(pg_temp.t('op2'), pg_temp.t('op1'), '757 Báo cũ đã huỷ thì gửi được báo mới');
select is((select resolve_due_at - created_at from pg_temp.tkt(pg_temp.t('op2'))), interval '3 hours', '757 Admin đổi tham số thì báo mới theo hạn mới');
select is((select description from pg_temp.tkt(pg_temp.t('op2'))), 'Đã tới giờ học, danh sách học sinh chưa chốt', '757 Không có ghi chú thì chỉ nội dung điền sẵn');

select * from finish();
rollback;
