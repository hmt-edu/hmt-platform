-- Migration 810 (KHO 2.6, anh duyệt 08/12/2026 15:27): rubric nhận xét mới, một bộ cho mọi môn.
-- Kiểm: buổi mở nhận xét sau dùng bộ mới; buổi đã mở trước giữ bộ cũ; môn nào cũng ra cùng 9 tiêu chí; bộ cũ Ngừng, không xoá. Dữ liệu giả.
begin;
create extension if not exists pgtap with schema extensions;
select no_plan();

create function pg_temp.sudo(p_sql text) returns void language plpgsql security definer as $$
begin execute p_sql; end $$;
create function pg_temp.claims(p_user uuid, p_aal text) returns void language plpgsql security definer as $$
declare v_result jsonb;
begin
  v_result := app.custom_access_token_hook(jsonb_build_object('user_id', p_user,
                'claims', jsonb_build_object('sub', p_user, 'role', 'authenticated', 'aal', p_aal)));
  perform set_config('request.jwt.claims', (v_result -> 'claims')::text, true);
end $$;
create temp table u (key text primary key, id uuid not null default gen_random_uuid());
insert into u (key) values ('bm1'), ('gv1');
grant select on u to authenticated;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@r810.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@r810.hoamatoan.invalid', (select id from app.branch where code = 'CS1'), false from u;
insert into app.user_role (user_id, role_code)
select u.id, v.role from u join (values ('bm1', 'BRANCH_MANAGER'), ('gv1', 'TEACHER')) as v (key, role) on v.key = u.key;
select pg_temp.sudo($$insert into app.feature_flag (module_code, branch_id, enabled) select 'VAN_HANH_LOP', id, true from app.branch where code = 'CS1'
  on conflict (module_code, branch_id) do update set enabled = true$$);
create function pg_temp.uid(p_key text) returns uuid language sql stable as $$ select id from u where key = p_key $$;
create function pg_temp.crit(p_code text) returns uuid language sql stable security definer as $$ select id from app.review_criterion where code = p_code $$;
create function pg_temp.ver(p_set text, p_no integer) returns uuid language sql stable security definer as $$
  select id from app.review_rubric_version where subject_set = p_set and version_no = p_no $$;
create temp table cl (key text primary key, id uuid);
grant all on cl to public;
-- Lớp đã duyệt bắt đầu thứ Hai 4 tuần trước; buổi 1 của lớp (đã chốt) dùng để mở nhận xét.
-- 808 (R-LOP-08): một giáo viên không dạy hai buổi chồng giờ, nên mỗi lớp của gv1 một khung giờ riêng (p_start, p_end).
create function pg_temp.mkclass(p_key text, p_subject text, p_start text default '18:00', p_end text default '19:30') returns void language plpgsql as $$
declare v jsonb; v_first date := (date_trunc('week', current_date) - interval '28 days')::date;
begin
  v := app.create_class(jsonb_build_object('branch_id', (select id from app.branch where code = 'CS1'), 'year_code', '2627', 'subject_code', p_subject,
    'grade_code', 'K08', 'class_type_code', 'CB', 'level_code', 'A', 'max_students', 0, 'start_date', v_first, 'total_sessions', 2,
    'slots', jsonb_build_array(jsonb_build_object('weekday', 1, 'start_time', p_start, 'end_time', p_end, 'repeat_weeks', 1,
                                                  'first_date', v_first, 'teacher_id', pg_temp.uid('gv1')))));
  insert into cl values (p_key, (v ->> 'id')::uuid);
  perform app.transition_class((v ->> 'id')::uuid, 'DA_TRINH');
  perform app.transition_class((v ->> 'id')::uuid, 'DA_XAC_NHAN');
  perform app.transition_class((v ->> 'id')::uuid, 'DA_DUYET');
end $$;
create function pg_temp.s(p_key text) returns uuid language sql stable security definer as $$
  select id from app.class_session where class_id = (select id from cl where key = p_key) and session_no = 1 $$;
create function pg_temp.names(p_session uuid) returns text language sql stable security definer as $$
  select string_agg(name, ' | ' order by sort_order) from app.session_review_criterion where session_id = p_session $$;
grant execute on all functions in schema pg_temp to public;

-- ================= Dữ liệu nạp (810) =================
select is((select count(*)::int from app.review_rubric_version where subject_set = 'CHUNG' and status = 'DANG_DUNG'), 1, 'Có đúng một bản rubric CHUNG Đang dùng');
select is((select count(*)::int from app.review_rubric_version where subject_set in ('TOAN', 'MON_PHU') and status = 'DANG_DUNG'), 0, 'Bộ Toán, môn phụ cũ chuyển Ngừng');
select is((select count(*)::int from app.review_rubric_version where subject_set in ('TOAN', 'MON_PHU')), 2, 'Bản cũ vẫn còn (không xoá)');
select is((select count(*)::int from app.review_level_desc where version_id = pg_temp.ver('TOAN', 1)), 45, 'Mô tả của bản Toán cũ giữ nguyên 45 dòng');
select is((select count(*)::int from app.review_criterion where subject_set in ('TOAN', 'MON_PHU') and is_active), 0, '12 tiêu chí riêng bộ cũ chuyển Ngừng');
select is((select count(*)::int from app.review_criterion where subject_set in ('TOAN', 'MON_PHU')), 12, 'Tiêu chí cũ không bị xoá');
select is((select count(*)::int from app.review_level_desc where version_id = pg_temp.ver('CHUNG', 1)), 45, 'Bản CHUNG 1: 9 tiêu chí × 5 mức');
select is((select d.description from app.review_level_desc d where d.version_id = pg_temp.ver('CHUNG', 1) and d.criterion_id = pg_temp.crit('KT_NHO') and d.level = 3),
          'Nhớ đúng kiến thức cơ bản', 'Mô tả mức 3 của «Nhớ» đúng bản anh duyệt');
select is((select d.description from app.review_level_desc d where d.version_id = pg_temp.ver('CHUNG', 1) and d.criterion_id = pg_temp.crit('TD_TU_GIAC') and d.level = 5),
          'Làm xong còn tự kiểm tra, sửa lỗi, làm thêm', 'Tự giác giữ tên, mô tả theo ranh giới mới');
select is((select count(*)::int from app.review_hint where criterion_id in (select id from app.review_criterion where code like 'KT\_%' or code like 'KN\_%')),
          60, 'Gợi ý theo môn: 10 môn × 6 tiêu chí Kiến thức, Kỹ năng');
select is((select h.hint from app.review_hint h where h.criterion_id = pg_temp.crit('KN_THAO_TAC') and h.subject_code = 'DAI'),
          'Tính toán, biến đổi, vẽ hình', 'Đại số dùng gợi ý của dòng Toán');

-- ================= Môn nào cũng 9 tiêu chí =================
select is((select string_agg(code, ',' order by sort_order) from app.review_criteria_for_subject('TOAN')),
          'TD_TAP_TRUNG,TD_CHU_DONG,TD_TU_GIAC,KT_NHO,KT_HIEU,KT_VAN_DUNG,KN_TU_DUY,KN_THAO_TAC,KN_TRINH_BAY', 'Toán: 9 tiêu chí của bộ chung');
select is((select string_agg(code, ',' order by sort_order) from app.review_criteria_for_subject('ANH')),
          (select string_agg(code, ',' order by sort_order) from app.review_criteria_for_subject('TOAN')), 'Tiếng Anh ra cùng 9 tiêu chí với Toán');
select is((select count(distinct x.codes)::int from (
            select string_agg(rc.code, ',' order by rc.sort_order) as codes
              from app.review_subject_set ss cross join lateral app.review_criteria_for_subject(ss.subject_code) rc group by ss.subject_code) x),
          1, 'Mọi môn trong danh sách ra cùng một bộ tiêu chí');
select is((select count(*)::int from app.review_criteria_for_subject('TOAN') where group_code = 'TIEP_THU'), 3, 'Nhóm Kiến thức giữ mã TIEP_THU, 3 tiêu chí');
select is((select count(*)::int from app.review_criteria_for_subject('TOAN') where group_code = 'VAN_DUNG'), 3, 'Nhóm Kỹ năng giữ mã VAN_DUNG, 3 tiêu chí');

-- ================= Buổi: mới dùng bộ mới, cũ giữ bộ cũ =================
select pg_temp.claims(pg_temp.uid('bm1'), 'aal1');
select pg_temp.mkclass('toan', 'TOAN');
select pg_temp.mkclass('ly', 'LY', '15:00', '16:30');
select pg_temp.mkclass('cu', 'TOAN', '20:00', '21:30');
select app.close_session(pg_temp.s('toan'));
select app.close_session(pg_temp.s('ly'));
select app.close_session(pg_temp.s('cu'));
-- Buổi «cu» đã mở nhận xét trước 810: chụp bộ Toán bản 1 (tiêu chí và mô tả cũ).
select pg_temp.sudo($$insert into app.session_review_criterion (session_id, branch_id, criterion_id, group_code, name, sort_order, rubric_version_id, level_descs)
  select s.id, s.branch_id, rc.id, rc.group_code, rc.name, rc.sort_order, pg_temp.ver('TOAN', 1),
         (select jsonb_object_agg(d.level::text, d.description) from app.review_level_desc d where d.version_id = pg_temp.ver('TOAN', 1) and d.criterion_id = rc.id)
    from app.class_session s cross join app.review_criterion rc
   where s.id = pg_temp.s('cu') and (rc.code like 'TD\_%' or rc.code like 'TOAN\_%')$$);

set local role authenticated;
select pg_temp.claims(pg_temp.uid('gv1'), 'aal1');
select is(app.open_session_review(pg_temp.s('toan')), 9, 'Buổi Toán mở sau: 9 tiêu chí');
select is(pg_temp.names(pg_temp.s('toan')), 'Tập trung | Chủ động | Tự giác | Nhớ | Hiểu | Vận dụng | Tư duy | Thao tác | Trình bày', 'Buổi mở sau dùng tiêu chí bộ mới');
select is((select count(*)::int from app.session_review_criterion where session_id = pg_temp.s('toan') and rubric_version_id = pg_temp.ver('CHUNG', 1)), 9, 'Buổi mở sau chụp bản CHUNG 1');
select is(app.session_review_sheet(pg_temp.s('toan')) -> 3 -> 'levels' ->> 0, 'Chưa nhớ kiến thức cơ bản của bài', 'Màn chấm hiện mô tả mới');
select is(app.session_review_sheet(pg_temp.s('toan')) -> 3 ->> 'hint', 'Công thức, định lý, tính chất', 'Màn chấm hiện gợi ý theo môn');
select is(app.open_session_review(pg_temp.s('ly')), 9, 'Buổi Vật lý mở sau: 9 tiêu chí');
select is(pg_temp.names(pg_temp.s('ly')), pg_temp.names(pg_temp.s('toan')), 'Vật lý cùng 9 tiêu chí với Toán');
select is(app.session_review_sheet(pg_temp.s('ly')) -> 3 ->> 'hint', 'Công thức, định luật, đơn vị', 'Vật lý có gợi ý riêng của môn');
select is(app.open_session_review(pg_temp.s('cu')), 9, 'Chặn thêm: buổi đã mở trước, mở lại vẫn 9 tiêu chí (không cộng 6 tiêu chí mới)');
select is(pg_temp.names(pg_temp.s('cu')), 'Tập trung | Chủ động | Tự giác | Ghi nhớ công thức | Hiểu bản chất | Nhận biết dạng toán | Giải bài tập | Tư duy lập luận | Tính toán, trình bày',
          'Buổi cũ giữ tiêu chí bộ cũ');
select is(app.session_review_sheet(pg_temp.s('cu')) -> 0 -> 'levels' ->> 4, 'Tập trung cao, tự ghi chép ý quan trọng', 'Buổi cũ giữ mô tả cũ');
select is(app.open_session_review(pg_temp.s('toan')), 9, 'Mở lại buổi mới không nhân đôi');

select * from finish();
rollback;
