-- Migration 721–724 (B-29-01): tham số SLA giáo viên, giờ xong từng việc, hàm nhãn buổi dùng chung, danh sách buổi trả nhãn và lọc theo nhãn.
-- BA Cổng Giáo viên bản 1 mục 2, 3, 11 (anh Trường OK 29/11). Dữ liệu giả; phần dựng chép từ bài 686.
begin;
create extension if not exists pgtap with schema extensions;
select no_plan();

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
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@p721.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@p721.hoamatoan.invalid', (select id from app.branch where code = v.cs), false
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
create function pg_temp.past() returns date language sql stable as $$ select (date_trunc('week', (now() at time zone 'Asia/Ho_Chi_Minh')::date) - interval '28 days')::date $$;
create function pg_temp.fut() returns date language sql stable as $$ select (date_trunc('week', (now() at time zone 'Asia/Ho_Chi_Minh')::date) + interval '14 days')::date $$;
create temp table cl (key text primary key, id uuid);
grant all on cl to public;
create function pg_temp.c(p_key text) returns uuid language sql stable as $$ select id from cl where key = p_key $$;
create function pg_temp.mkclass(p_key text, p_type text, p_first date, p_total integer, p_teacher text default 'gv1',
                                 p_start text default '18:00', p_end text default '19:30') returns void language plpgsql as $$
declare v jsonb;
begin
  v := app.create_class(jsonb_build_object('branch_id', pg_temp.cs('CS1'), 'year_code', '2627', 'subject_code', 'TOAN', 'grade_code', 'K08',
    'class_type_code', p_type, 'level_code', case when p_type = 'LR' then null else 'A' end, 'max_students', 0, 'start_date', p_first,
    'total_sessions', p_total,
    'slots', jsonb_build_array(jsonb_build_object('weekday', 1, 'start_time', p_start, 'end_time', p_end, 'repeat_weeks', 1,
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
-- D2 (migration 103): Done cần nhận xét 9 tiêu chí. Hàm giả này chụp tiêu chí, chấm mức 3 cho mọi em có mặt và thêm một dòng nội dung buổi (Q-231), để các bài D1c thử Done và trừ giờ.
create function pg_temp.fillreview(p_session uuid) returns void language plpgsql security definer as $$
begin
  insert into app.session_review_criterion (session_id, branch_id, criterion_id, group_code, name, sort_order)
  select s.id, s.branch_id, rc.id, rc.group_code, rc.name, rc.sort_order
    from app.class_session s join app.class c on c.id = s.class_id
    join lateral app.review_criteria_for_subject(c.subject_code) rc on true
   where s.id = p_session
  on conflict do nothing;
  insert into app.session_review_score (session_id, branch_id, session_criterion_id, attendance_id, state, score)
  select sa.session_id, sa.branch_id, rc.id, sa.id, 'DA_DANH_GIA', 3
    from app.session_attendance sa join app.session_review_criterion rc on rc.session_id = sa.session_id
   where sa.session_id = p_session and sa.is_active and sa.teacher_status_code in ('CO_MAT', 'DI_MUON')
  on conflict do nothing;
  -- GV (migration 107, Q-231): buổi thường cần ít nhất một dòng nội dung buổi mới Done được.
  insert into app.session_content_line (session_id, branch_id, sort_order, line_text)
  select s.id, s.branch_id, 1, 'Nội dung buổi giả' from app.class_session s where s.id = p_session
  on conflict do nothing;
  -- Mig 873 (14/12): buổi thường phải chọn Giao / Không giao BTVN mới đủ bước nội dung; bài này không bàn về BTVN nên chọn Không giao.
  insert into app.session_content (session_id, branch_id, homework_mode)
  select s.id, s.branch_id, 'KHONG_GIAO' from app.class_session s where s.id = p_session
  on conflict (session_id) do update set homework_mode = case when app.session_content.homework_text is null then 'KHONG_GIAO' else 'GIAO' end;
end $$;
grant execute on all functions in schema pg_temp to public;

-- Từ đây chạy với vai trò đăng nhập thật (RLS và quyền gọi hàm có hiệu lực).
set local role authenticated;
-- ---------- Hồ sơ giả ----------
select pg_temp.sudo($$insert into app.parent (code, full_name, phone, branch_id) values ('PHD1C01', 'Phụ huynh giả D1c', '0900101002', pg_temp.cs('CS1'))$$);
select pg_temp.sudo($$insert into app.student (code, parent_id, full_name, birth_year, branch_id)
  select 'HSD1C0' || n, (select id from app.parent where code = 'PHD1C01'), 'Em giả D1c ' || n, 2012, pg_temp.cs('CS1') from generate_series(1, 6) n$$);

-- ---------- Lớp quá khứ P (4 buổi thứ Hai), lớp tương lai F, lớp riêng L ----------
select pg_temp.claims(pg_temp.uid('bm1'), 'aal1');
select pg_temp.mkclass('p', 'CB', pg_temp.past(), 4);
select pg_temp.mkclass('f', 'CB', pg_temp.fut(), 4);
select pg_temp.mkclass('l', 'LR', pg_temp.fut(), 3, 'gv1', '20:00', '21:30');  -- lệch giờ lớp F (808: tránh trùng giờ giáo viên)
-- Ghi danh: ea (em 1, 4 giờ), ea2 (em 1, ghi danh thứ hai vào sau), eb (em 2, 0 giờ), ec (em 3, bảo lưu), ed (em 4, vào lớp muộn), ee (em 5, tạo hôm nay).
select pg_temp.sudo($$select pg_temp.mke('a', 1, true, 4)$$);
select pg_temp.sudo($$select pg_temp.mke('a2', 1, true, 4)$$);
select pg_temp.sudo($$select pg_temp.mke('b', 2, true, 0)$$);
select pg_temp.sudo($$select pg_temp.mke('c', 3, true, 4)$$);
select pg_temp.sudo($$select pg_temp.mke('d', 4, true, 4)$$);
select pg_temp.sudo($$select pg_temp.mke('e', 5, false, 4)$$);
select pg_temp.claims(pg_temp.uid('cskh1'), 'aal1');
select app.assign_enrollment_class(pg_temp.e('a'), pg_temp.c('p'), pg_temp.past());
select app.assign_enrollment_class(pg_temp.e('a2'), pg_temp.c('p'), pg_temp.past() + 7);
select app.assign_enrollment_class(pg_temp.e('b'), pg_temp.c('p'), pg_temp.past());
select app.assign_enrollment_class(pg_temp.e('c'), pg_temp.c('p'), pg_temp.past());
select app.assign_enrollment_class(pg_temp.e('d'), pg_temp.c('p'), pg_temp.past() + 14);
select app.assign_enrollment_class(pg_temp.e('e'), pg_temp.c('p'), pg_temp.past() + 7);
select pg_temp.sudo($$update app.enrollment set status_code = 'BAO_LUU' where id = pg_temp.e('c')$$);

-- Hàm bọc security definer phải do postgres làm chủ (tạo dưới vai authenticated thì không gọi được hàm app đã thu quyền).
reset role;
-- Mọi em trong danh sách một buổi cùng một trạng thái.
create function pg_temp.all_entries(p_n integer, p_status text) returns jsonb language sql stable security definer as $$
  select jsonb_agg(jsonb_build_object('student_id', student_id, 'status_code', p_status))
    from app.session_attendance where session_id = pg_temp.s('p', p_n) and is_active $$;
create function pg_temp.gvall(p_n integer, p_status text) returns integer language sql as $$
  select app.set_attendance_teacher(pg_temp.s('p', p_n), pg_temp.all_entries(p_n, p_status)) $$;
create function pg_temp.vhall(p_n integer, p_status text) returns integer language sql as $$
  select app.set_attendance_ops(pg_temp.s('p', p_n), pg_temp.all_entries(p_n, p_status)) $$;
-- «tình trạng|cách Done|cờ thiếu nhận xét|đã đóng dấu|trễ hạn».
create function pg_temp.ses(p_n integer) returns text language sql stable security definer as $$
  select concat_ws('|', status_code, coalesce(done_mode, '-'), done_missing_review::text, (completion_stamped_at is not null)::text,
                   coalesce(completion_late::text, '-'))
    from app.class_session where id = pg_temp.s('p', p_n) $$;
-- Số dòng trừ giờ của buổi và số em được trừ.
create function pg_temp.deducted(p_n integer) returns text language sql stable security definer as $$
  select count(*)::text || '|' || count(distinct enrollment_id)::text from app.hour_ledger
   where session_id = pg_temp.s('p', p_n) and entry_type = 'TRU_BUOI' $$;
create function pg_temp.bulk(p_ns integer[], p_reason text) returns jsonb language sql as $$
  select app.bulk_finish_sessions((select array_agg(pg_temp.s('p', n)) from unnest(p_ns) n), p_reason) $$;
grant execute on all functions in schema pg_temp to public;


-- Nhãn của buổi thật, hoặc của buổi thật với vài trường giả lập (giờ, tình trạng, dấu) để thử từng luật mà không phải chờ đồng hồ.
create function pg_temp.lab(p_id uuid, p_over jsonb default '{}') returns jsonb language sql stable security definer as $$
  select app.session_labels(jsonb_populate_record(s, p_over)) from app.class_session s where s.id = p_id $$;
create function pg_temp.codes(p_id uuid, p_over jsonb default '{}') returns text language sql stable security definer as $$
  select coalesce(string_agg(x, ',' order by x), '') from jsonb_array_elements_text(pg_temp.lab(p_id, p_over) -> 'codes') x $$;
create function pg_temp.ltext(p_id uuid, p_code text, p_over jsonb default '{}') returns text language sql stable security definer as $$
  select l ->> 'text' from jsonb_array_elements(pg_temp.lab(p_id, p_over) -> 'labels') l where l ->> 'code' = p_code $$;
-- Giờ Việt Nam lệch so với bây giờ: ngày và giờ để giả lập buổi đang diễn ra.
create function pg_temp.vn(p_shift interval) returns jsonb language sql stable as $$
  select jsonb_build_object('session_date', ((now() + p_shift) at time zone 'Asia/Ho_Chi_Minh')::date,
                            'time', to_char((now() + p_shift) at time zone 'Asia/Ho_Chi_Minh', 'HH24:MI:SS')) $$;
-- Buổi không vắt qua nửa đêm: khung giả lập vắt qua 0 giờ (chạy bài lúc gần nửa đêm giờ Việt Nam) thì cắt về một ngày:
-- bây giờ ở ngày bắt đầu (khung đang hoặc sắp diễn ra) thì kết thúc 23:59:59; còn lại (bây giờ ở ngày kết thúc, hoặc khung đã qua
-- như «73 đến 71 giờ trước») thì bắt đầu từ 00:00 và GIỮ giờ kết thúc, để bài hạn hoàn tất tính từ giờ kết thúc vẫn đúng.
-- Bài «quá 20 phút chưa điểm danh» không dựng được trong 20 phút đầu ngày: các bài đó dùng pg_temp.win20_ok() để bỏ qua.
create function pg_temp.at(p_start interval, p_end interval) returns jsonb language sql stable as $$
  with w as (select (now() + p_start) at time zone 'Asia/Ho_Chi_Minh' as a, (now() + p_end) at time zone 'Asia/Ho_Chi_Minh' as b,
                    now() at time zone 'Asia/Ho_Chi_Minh' as n)
  select case
    when a::date = b::date then jsonb_build_object('session_date', a::date, 'start_time', to_char(a, 'HH24:MI:SS'), 'end_time', to_char(b, 'HH24:MI:SS'))
    when n::date = a::date then jsonb_build_object('session_date', a::date, 'start_time', to_char(a, 'HH24:MI:SS'), 'end_time', '23:59:59')
    else jsonb_build_object('session_date', b::date, 'start_time', '00:00:00', 'end_time', to_char(b, 'HH24:MI:SS'))
  end from w $$;
-- Khung «bắt đầu 20 phút trước, kết thúc sau 60 phút» vắt qua 0 giờ khi chạy bài trong 20 phút đầu ngày giờ Việt Nam,
-- mà buổi không vắt qua nửa đêm: các bài cần khung này tự bỏ qua (skip) trong khoảng đó, không đỏ giả.
create function pg_temp.win20_ok() returns boolean language sql stable as $$
  select (now() at time zone 'Asia/Ho_Chi_Minh')::time >= time '00:21' $$;
create function pg_temp.col(p_id uuid, p_col text) returns boolean language plpgsql stable security definer as $$
declare v boolean;
begin execute format('select %I is not null from app.class_session where id = $1', p_col) into v using p_id; return v; end $$;
grant execute on all functions in schema pg_temp to public;
set local role authenticated;

-- ---------- (a) Tham số SLA (mục 3) ----------
select is((select string_agg(key || '=' || value || '|' || module, ',' order by key) from app.setting_def where key in
  ('teacher_attendance_due_minutes', 'teacher_attendance_remind_minutes', 'teacher_complete_remind_hours', 'teacher_parent_send_due_hours', 'teacher_late_homework_due')),
  'teacher_attendance_due_minutes=15|SLA_GIAO_VIEN,teacher_attendance_remind_minutes=10|SLA_GIAO_VIEN,teacher_complete_remind_hours=2|SLA_GIAO_VIEN,teacher_late_homework_due=1|SLA_GIAO_VIEN,teacher_parent_send_due_hours=12|SLA_GIAO_VIEN',
  'SLA: năm tham số mới có giá trị mặc định theo BA, nhóm SLA giáo viên');
-- Đếm tham số THIẾU min, max hoặc ghi đè (không đếm tổng: nhóm SLA giáo viên còn thêm tham số ở migration sau, vd 739).
select is((select count(*)::integer from app.setting_def where module = 'SLA_GIAO_VIEN' and (min_value is null or max_value is null or not allow_branch_override)), 0,
  'SLA: tham số có min, max và cho ghi đè theo cơ sở');
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');
select is(pg_temp.err($$select app.set_setting('teacher_attendance_due_minutes', '999', null)$$) is not null, true, 'SLA chặn: giá trị ngoài khoảng min/max');

-- ---------- (b) Nhãn buổi Nháp, Huỷ, Đã chốt chưa tới giờ ----------
select is(pg_temp.codes(pg_temp.s('f', 1)), '', 'Nhãn: buổi Nháp chưa tới giờ không có nhãn');
select is(pg_temp.codes(pg_temp.s('f', 1), '{"session_date": "2026-01-05"}'), 'CHUA_CHOT_DS', 'Nhãn «Chưa chốt danh sách»: tới giờ mà vẫn Nháp');
select is(pg_temp.codes(pg_temp.s('p', 4), '{"status_code": "HUY_CO_PHI"}'), '', 'Nhãn: buổi Huỷ không có nhãn');
select is(pg_temp.lab(pg_temp.s('p', 4)) -> 'progress', 'null'::jsonb, 'Nhãn: buổi Nháp chưa có tiến độ');

select pg_temp.claims(pg_temp.uid('cskh1'), 'aal1');
select app.close_session(pg_temp.s('p', 3));
select is(pg_temp.col(pg_temp.s('p', 3), 'closed_at'), true, 'Giờ xong: chốt danh sách thì ghi lúc chốt');
-- Lúc chốt ghi bằng now() của giao dịch thử (bằng «bây giờ»); xoá để giả lập buổi chốt đúng giờ trước khi có cột.
select pg_temp.sudo($$update app.class_session set closed_at = null where id = pg_temp.s('p', 3)$$);
select is(pg_temp.codes(pg_temp.s('p', 3), jsonb_build_object('session_date', ((now() at time zone 'Asia/Ho_Chi_Minh')::date + 30)::text)), '',
  'Nhãn: buổi Đã chốt chưa tới giờ KHÔNG có nhãn (bỏ «Cần hoàn tất» cho buổi tương lai)');
select is(pg_temp.codes(pg_temp.s('p', 3), pg_temp.at('-5 minutes', '60 minutes')), 'DANG_DIEN_RA', 'Nhãn «Đang diễn ra»: trong giờ, chưa quá hạn điểm danh');
select case when pg_temp.win20_ok() then is(pg_temp.codes(pg_temp.s('p', 3), pg_temp.at('-20 minutes', '60 minutes')), 'CHUA_DIEM_DANH,DANG_DIEN_RA',
  'Nhãn «Chưa điểm danh»: quá teacher_attendance_due_minutes mà giáo viên chưa điểm danh đủ') else skip('dựng khung «bắt đầu 20 phút trước» không được trong 20 phút đầu ngày giờ Việt Nam', 1) end;
select is(pg_temp.codes(pg_temp.s('p', 3), pg_temp.at('-20 minutes', '60 minutes') || jsonb_build_object('closed_at', now() - interval '5 minutes')), 'DANG_DIEN_RA',
  'Nhãn «Chưa điểm danh» chặn: chốt muộn thì hạn điểm danh tính từ lúc chốt');
select is(pg_temp.codes(pg_temp.s('p', 3), pg_temp.at('-3 hours', '-1 hours')), 'CHUA_DIEM_DANH,CON_THIEU', 'Nhãn «Còn thiếu»: hết giờ, chưa quá hạn hoàn tất');
select ok(pg_temp.ltext(pg_temp.s('p', 3), 'CON_THIEU', pg_temp.at('-3 hours', '-1 hours')) like 'Còn thiếu: Điểm danh 0/%, Nội dung',
  'Nhãn «Còn thiếu»: ghi rõ việc thiếu kèm số đếm');
select is(pg_temp.codes(pg_temp.s('p', 3)), 'CHUA_DIEM_DANH,CHUA_GUI_PH,QUA_HAN', 'Nhãn «Quá hạn»: quá hạn hoàn tất mà phần giáo viên chưa đủ; buổi Đã chốt quá hạn gửi cũng «Chưa gửi PH» (B-30-02)');
select is(pg_temp.codes(pg_temp.s('p', 3), '{"completion_stamped_at": "2026-01-01T00:00:00Z"}'), 'CHUA_DIEM_DANH,CHUA_GUI_PH',
  'Nhãn «Quá hạn» chặn: phần giáo viên đã đóng dấu thì không Quá hạn');
select is(pg_temp.codes(pg_temp.s('p', 3), jsonb_build_object('session_date', ((now() at time zone 'Asia/Ho_Chi_Minh')::date + 30)::text, 'teacher_id', pg_temp.uid('gv2'))), 'DAY_THAY',
  'Nhãn «Dạy thay»: giáo viên của buổi khác giáo viên của khung giờ');

-- ---------- (c) Buổi 1: giờ xong từng việc, Lệch điểm danh, Trễ hạn, Đã gửi PH ----------
select app.close_session(pg_temp.s('p', 1));
select pg_temp.claims(pg_temp.uid('gv1'), 'aal1');
select is(pg_temp.col(pg_temp.s('p', 1), 'attendance_done_at'), false, 'Giờ xong chặn: chưa điểm danh thì chưa ghi');
select pg_temp.gvall(1, 'CO_MAT');
select is(pg_temp.col(pg_temp.s('p', 1), 'attendance_done_at'), true, 'Giờ xong: giáo viên điểm danh đủ thì ghi giờ điểm danh');
select is(pg_temp.col(pg_temp.s('p', 1), 'review_done_at'), false, 'Giờ xong chặn: chưa nhận xét thì chưa ghi');
select pg_temp.claims(pg_temp.uid('cskh1'), 'aal1');
select pg_temp.vhall(1, 'VANG_KHONG_PHEP');
select pg_temp.sudo($$select pg_temp.fillreview(pg_temp.s('p', 1))$$);
select is(pg_temp.col(pg_temp.s('p', 1), 'review_done_at'), true, 'Giờ xong: nhận xét đủ các em có mặt thì ghi giờ nhận xét');
select pg_temp.sudo($$select app.complete_session_if_ready(pg_temp.s('p', 1))$$);
select is(pg_temp.codes(pg_temp.s('p', 1)), 'CHUA_GUI_PH,LECH_DIEM_DANH', 'Nhãn «Lệch điểm danh»: hai cột khác nhau ở buổi chưa Done (R-DD-06)');
select pg_temp.vhall(1, 'CO_MAT');
select is((select status_code from app.class_session where id = pg_temp.s('p', 1)), 'DONE', 'Buổi 1 Done sau khi hai cột khớp');
select is(pg_temp.codes(pg_temp.s('p', 1)), 'CHUA_GUI_PH,TRE_HAN', 'Nhãn Done: Trễ hạn, Chưa gửi PH (quá hạn gửi mà buổi chưa xuất báo cáo lớp)');
select ok(pg_temp.ltext(pg_temp.s('p', 1), 'TRE_HAN') ~ '^Trễ hạn [0-9.]+h$', 'Nhãn «Trễ hạn Xh»: ghi số giờ trễ');
select is(pg_temp.ltext(pg_temp.s('p', 1), 'CHUA_GUI_PH'), 'Chưa xuất báo cáo lớp', 'Nhãn hạn báo cáo lớp ghi «Chưa xuất báo cáo lớp» (B-30-07, R-GV-16)');
select is((select l ->> 'tone' from jsonb_array_elements(pg_temp.lab(pg_temp.s('p', 1)) -> 'labels') l where l ->> 'code' = 'CHUA_GUI_PH'), 'warning',
  'Nhãn «Chưa xuất báo cáo lớp» màu warning theo canvas GV2 v7 (B-30-11)');
select is(pg_temp.codes(pg_temp.s('p', 1), '{"completion_late": false}'), 'CHUA_GUI_PH,DUNG_HAN', 'Nhãn «Đúng hạn»: dấu đúng hạn');
select is(pg_temp.codes(pg_temp.s('p', 1), '{"completion_stamped_at": null, "done_missing_review": true}'), 'CHUA_GUI_PH,THIEU_NHAN_XET',
  'Nhãn «Thiếu nhận xét»: Done hàng loạt còn thiếu (R-GIO-12); Done chưa có dấu thì không Đúng/Trễ');
select pg_temp.claims(pg_temp.uid('gv1'), 'aal1');
select app.set_review_exported(pg_temp.s('p', 1), (select student_id from app.session_attendance where session_id = pg_temp.s('p', 1) and is_active order by student_id limit 1), true);
select is((pg_temp.lab(pg_temp.s('p', 1)) -> 'progress' ->> 'exported_done')::integer, 1, 'Tiến độ: cờ Đã xuất từng em vẫn đếm để theo dõi (R-V2-38)');
select is(pg_temp.codes(pg_temp.s('p', 1)), 'CHUA_GUI_PH,TRE_HAN', 'Nhãn «Chưa gửi PH» không tính cờ từng em: xuất một em vẫn Chưa gửi PH (B-30-02)');
select app.set_review_exported(pg_temp.s('p', 1), a.student_id, true) from app.session_attendance a where a.session_id = pg_temp.s('p', 1) and a.is_active;
select is(pg_temp.col(pg_temp.s('p', 1), 'parent_sent_at'), false, 'Giờ xong chặn: xuất đủ từng em mà chưa xuất báo cáo lớp thì chưa ghi giờ gửi phụ huynh');
select is(pg_temp.codes(pg_temp.s('p', 1)), 'CHUA_GUI_PH,TRE_HAN', 'Nhãn «Chưa gửi PH»: xuất đủ từng em mà chưa xuất báo cáo lớp vẫn còn nhãn');
select is(pg_temp.codes(pg_temp.s('p', 1), pg_temp.at('-3 hours', '-1 hours')), 'TRE_HAN', 'Nhãn «Chưa gửi PH» chặn: chưa quá teacher_parent_send_due_hours sau giờ kết thúc');
select is(pg_temp.lab(pg_temp.s('p', 1)) -> 'progress' -> 'class_report_exported_at', 'null'::jsonb, 'Tiến độ báo cáo lớp: chưa xuất thì lúc xuất null');
select ok((pg_temp.lab(pg_temp.s('p', 1)) -> 'progress' ->> 'class_report_due_at') is not null, 'Tiến độ báo cáo lớp: có hạn gửi');
select app.mark_class_report_exported(pg_temp.s('p', 1));
select is(pg_temp.codes(pg_temp.s('p', 1)), 'DA_XUAT_BAO_CAO_LOP,TRE_HAN', 'Nhãn «Đã xuất báo cáo lớp» theo cờ buổi; hết «Chưa gửi PH» (B-30-02)');
select is(pg_temp.ltext(pg_temp.s('p', 1), 'DA_XUAT_BAO_CAO_LOP'), 'Đã xuất báo cáo lớp', 'Nhãn «Đã xuất báo cáo lớp»: chữ tiếng Việt dựng sẵn');
select is((select l ->> 'tone' from jsonb_array_elements(pg_temp.lab(pg_temp.s('p', 1)) -> 'labels') l where l ->> 'code' = 'DA_XUAT_BAO_CAO_LOP'), 'neutral',
  'Nhãn «Đã xuất báo cáo lớp» trung tính, không success (canvas GV2 v7)');
select is(pg_temp.col(pg_temp.s('p', 1), 'parent_sent_at'), true, 'Giờ xong: xuất báo cáo lớp thì ghi giờ gửi phụ huynh, cả sau Done');
select is(pg_temp.lab(pg_temp.s('p', 1)) -> 'progress' ->> 'class_report_exported_by_name', 'Giả gv1', 'Tiến độ báo cáo lớp: tên người xuất');
select is((select parent_sent_at from app.class_session where id = pg_temp.s('p', 1)) = (pg_temp.lab(pg_temp.s('p', 1)) -> 'progress' ->> 'class_report_exported_at')::timestamptz,
  true, 'Giờ gửi phụ huynh = lúc xuất báo cáo lớp');
select is((pg_temp.lab(pg_temp.s('p', 1)) -> 'progress' ->> 'attendance_done') = (pg_temp.lab(pg_temp.s('p', 1)) -> 'progress' ->> 'attendance_total'), true,
  'Tiến độ: điểm danh x/y');

-- ---------- (d) Danh sách trả nhãn, lọc theo nhãn ----------
select is((app.teacher_my_sessions('NGAY', pg_temp.past(), pg_temp.past() + 28, 50, 0, array['TRE_HAN']) ->> 'total')::integer, 1,
  'teacher_my_sessions: lọc theo nhãn ở máy chủ');
select ok(app.teacher_my_sessions('NGAY', pg_temp.past(), pg_temp.past() + 28) -> 'rows' -> 0 ? 'labels', 'teacher_my_sessions: mỗi dòng có nhãn');
select ok(app.teacher_my_sessions('NGAY', pg_temp.past(), pg_temp.past() + 28) -> 'rows' -> 0 ? 'progress', 'teacher_my_sessions: mỗi dòng có tiến độ');
select is((app.teacher_my_sessions('NGAY', pg_temp.past(), pg_temp.past() + 28, 50, 0, null) ->> 'total')::integer, 4, 'teacher_my_sessions: không lọc nhãn thì như cũ');
select pg_temp.claims(pg_temp.uid('gv2'), 'aal1');
select is((app.teacher_my_sessions('NGAY', pg_temp.past(), pg_temp.past() + 28, 50, 0, array['TRE_HAN']) ->> 'total')::integer, 0,
  'teacher_my_sessions chặn: giáo viên khác không thấy buổi (R-GV-08)');
select is(pg_temp.err($$select app.teacher_my_sessions('XXX')$$), 'HMT_THAM_SO_SAI', 'teacher_my_sessions chặn: chế độ sai');
select pg_temp.claims(pg_temp.uid('bm1'), 'aal1');
select is((app.session_list(jsonb_build_object('class_id', pg_temp.c('p'), 'labels', jsonb_build_array('TRE_HAN', 'QUA_HAN'))) ->> 'total')::integer, 2,
  'session_list: lọc theo nhãn (có bất kỳ nhãn nào)');
select is(app.session_list(jsonb_build_object('class_id', pg_temp.c('p'), 'labels', jsonb_build_array('TRE_HAN'))) -> 'rows' -> 0 -> 'labels' -> 0 ->> 'code', 'TRE_HAN',
  'session_list: dòng trả nhãn');
select ok(app.session_list(jsonb_build_object('class_id', pg_temp.c('p'))) -> 'rows' -> 0 ? 'progress', 'session_list: dòng trả tiến độ');
select is((app.session_group_counts(jsonb_build_object('class_id', pg_temp.c('p'), 'labels', jsonb_build_array('TRE_HAN', 'QUA_HAN')), array['status']) ->> 'total')::integer, 2,
  'session_group_counts: cùng bộ lọc nhãn với danh sách');
-- B-30-15 (migration 751): GV2-08 cột «Hạn hoàn tất» và khối «Báo cáo lớp và phiếu từng em» ở chi tiết buổi.
create temp table r751 as
  select app.session_list(jsonb_build_object('class_id', pg_temp.c('p'), 'labels', jsonb_build_array('TRE_HAN'))) -> 'rows' -> 0 as row;
select ok((select row ->> 'complete_due_at' from r751) is not null, 'session_list (751): buổi Đã chốt/Done có hạn hoàn tất');
select is((select (row ->> 'complete_due_at')::timestamptz - ((row ->> 'session_date')::date + (row ->> 'end_time')::time)::timestamp at time zone 'Asia/Ho_Chi_Minh' from r751),
          make_interval(hours => app.get_setting_int('teacher_session_complete_hours', pg_temp.cs('CS1'))::integer),
  'session_list (751): hạn hoàn tất = giờ kết thúc + teacher_session_complete_hours');
select is((app.session_record((select (row ->> 'id')::uuid from r751)) ->> 'complete_due_at')::timestamptz, (select (row ->> 'complete_due_at')::timestamptz from r751),
  'session_record (751): hạn hoàn tất khớp danh sách');
select is(app.session_record((select (row ->> 'id')::uuid from r751)) -> 'labels', (select row -> 'labels' from r751),
  'session_record (751): nhãn cùng hàm với danh sách');
select ok(app.session_record((select (row ->> 'id')::uuid from r751)) -> 'progress' ?& array['exported_done', 'exported_total', 'class_report_exported_at', 'class_report_due_at'],
  'session_record (751): tiến độ có phiếu từng em, báo cáo lớp và hạn xuất');
select is(app.session_record(pg_temp.s('p', 1)) -> 'session' ->> 'id', pg_temp.s('p', 1)::text, 'session_record (751): khoá cũ giữ nguyên');
select pg_temp.claims(pg_temp.uid('bm5'), 'aal1');
select is((app.session_list(jsonb_build_object('class_id', pg_temp.c('p'), 'labels', jsonb_build_array('TRE_HAN'))) ->> 'total')::integer, 0,
  'session_list chặn: quản lý cơ sở khác không thấy (phạm vi cơ sở)');
select is(pg_temp.err(format('select app.session_record(%L)', (select (row ->> 'id') from r751))), 'HMT_KHONG_CO_QUYEN',
  'session_record (751) chặn: quản lý cơ sở khác không mở được buổi');
select is(pg_temp.err($$select app.session_labels(null::app.class_session)$$), '42501', 'session_labels chặn: không gọi thẳng từ trình duyệt');

-- ========== B-30-05 (migration 736–737): «BTVN treo» và «ai cần nhắc» (R-GV-16, R-GV-11) ==========
reset role;
-- Hàm bọc quyền chủ: gọi hàm nội bộ với buổi thật (có thể giả lập vài trường).
create function pg_temp.late(p_id uuid) returns integer language sql stable security definer as $$
  select app.late_homework_overdue(s) from app.class_session s where s.id = p_id $$;
create function pg_temp.rem(p_id uuid, p_over jsonb default '{}') returns jsonb language sql stable security definer as $$
  select app.session_reminders(jsonb_populate_record(s, p_over)) from app.class_session s where s.id = p_id $$;
create function pg_temp.remkinds(p_id uuid, p_over jsonb default '{}') returns text language sql stable as $$
  select coalesce(string_agg((x ->> 'kind') || ':' || (x ->> 'overdue'), ',' order by x ->> 'kind'), '') from jsonb_array_elements(pg_temp.rem(p_id, p_over)) x $$;
-- Người đăng nhập không có vai trò nào (không có quyền ATTENDANCE·XEM).
create function pg_temp.nobody() returns void language sql as $$
  select set_config('request.jwt.claims', jsonb_build_object('sub', gen_random_uuid(), 'role', 'authenticated', 'aal', 'aal1')::text, true) $$;
-- Việc nhắc của một người trong danh sách teacher_reminders: «mã việc:quá hạn» của buổi.
create function pg_temp.mine(p_teacher uuid, p_session uuid) returns text language sql as $$
  select coalesce(string_agg((i ->> 'kind') || ':' || (i ->> 'overdue'), ',' order by i ->> 'kind'), '')
    from jsonb_array_elements(app.teacher_reminders()) g, jsonb_array_elements(g -> 'items') i
   where (g ->> 'teacher_id')::uuid = p_teacher and (i ->> 'session_id')::uuid = p_session $$;
grant execute on all functions in schema pg_temp to public;
set local role authenticated;

-- (a) BTVN treo: bài Nộp sau chấm ở buổi 3 (Đã chốt), giao ở buổi 2; buổi kế (buổi 4) đã qua hạn hoàn tất.
-- Buổi 4 đã qua giờ: chốt (như tự chốt) để có danh sách học sinh.
select pg_temp.claims(pg_temp.uid('cskh1'), 'aal1');
select app.close_session(pg_temp.s('p', 4));
select pg_temp.sudo($$insert into app.homework_result (session_id, branch_id, student_id, status_code, graded_session_id)
  select pg_temp.s('p', 2), pg_temp.cs('CS1'), a.student_id, 'NOP_SAU', pg_temp.s('p', 3)
    from app.session_attendance a where a.session_id = pg_temp.s('p', 3) and a.is_active order by a.student_id limit 1
  on conflict (session_id, student_id) do update set status_code = 'NOP_SAU', score = null, graded_session_id = excluded.graded_session_id$$);
select is(pg_temp.late(pg_temp.s('p', 3)), 1, 'BTVN treo: bài Nộp sau quá hạn hoàn tất của buổi kế tiếp (teacher_late_homework_due = 1)');
select pg_temp.claims(pg_temp.uid('bm1'), 'aal1');
select is((select l ->> 'text' from jsonb_array_elements(app.session_list(jsonb_build_object('class_id', pg_temp.c('p'), 'labels', jsonb_build_array('BTVN_TREO'))) -> 'rows' -> 0 -> 'labels') l
            where l ->> 'code' = 'BTVN_TREO'), 'BTVN treo 1 bài', 'Nhãn «BTVN treo n bài» ở danh sách buổi, lọc được theo nhãn');
select is(pg_temp.late(pg_temp.s('p', 4)), 0, 'BTVN treo chặn: buổi không có bài Nộp sau chấm ở buổi đó');
select pg_temp.sudo($$update app.setting_def set value = '5' where key = 'teacher_late_homework_due'$$);
select is(pg_temp.late(pg_temp.s('p', 3)), 0, 'BTVN treo chặn: lớp chưa có buổi thứ teacher_late_homework_due sau buổi chấm thì chưa treo');
select pg_temp.sudo($$update app.setting_def set value = '2' where key = 'teacher_late_homework_due'$$);
select pg_temp.sudo($$insert into app.homework_result (session_id, branch_id, student_id, status_code, graded_session_id)
  select pg_temp.s('p', 1), pg_temp.cs('CS1'), hr.student_id, 'NOP_SAU', pg_temp.s('p', 2)
    from app.homework_result hr where hr.graded_session_id = pg_temp.s('p', 3) and hr.status_code = 'NOP_SAU'
  on conflict (session_id, student_id) do update set status_code = 'NOP_SAU', score = null, graded_session_id = excluded.graded_session_id$$);
select is(pg_temp.late(pg_temp.s('p', 2)), 1, 'BTVN treo: teacher_late_homework_due = 2 và lớp đủ buổi thì tính hạn ở buổi thứ hai sau buổi chấm');
select is(pg_temp.late(pg_temp.s('p', 3)), 0, 'BTVN treo chặn: teacher_late_homework_due = 2 mà lớp chưa có buổi thứ hai sau buổi chấm');
select pg_temp.sudo($$update app.homework_result set status_code = 'DA_CHAM', score = 4 where graded_session_id = pg_temp.s('p', 2) and status_code = 'NOP_SAU'$$);
select pg_temp.sudo($$update app.setting_def set value = '1' where key = 'teacher_late_homework_due'$$);
select pg_temp.sudo($$update app.session_attendance set is_active = false
  where session_id in (pg_temp.s('p', 4)) and student_id in (select student_id from app.homework_result where graded_session_id = pg_temp.s('p', 3) and status_code = 'NOP_SAU')$$);
select is(pg_temp.late(pg_temp.s('p', 3)), 0, 'BTVN treo chặn: em không còn trong lớp ở buổi sau (nghỉ, chuyển lớp) thì không treo');
select pg_temp.sudo($$update app.session_attendance set is_active = true
  where session_id in (pg_temp.s('p', 4)) and student_id in (select student_id from app.homework_result where graded_session_id = pg_temp.s('p', 3) and status_code = 'NOP_SAU')$$);
select is(pg_temp.late(pg_temp.s('p', 3)), 1, 'BTVN treo: em còn trong lớp thì vẫn treo');
select pg_temp.sudo($$update app.homework_result set status_code = 'DA_CHAM', score = 4 where graded_session_id = pg_temp.s('p', 3) and status_code = 'NOP_SAU'$$);
select is(pg_temp.late(pg_temp.s('p', 3)), 0, 'BTVN treo chặn: bài đã cập nhật (không còn Nộp sau) thì hết treo');

-- (b) Nhắc một buổi (buổi 3 Đã chốt, chưa điểm danh, chưa có nội dung).
select is(pg_temp.remkinds(pg_temp.s('p', 3), pg_temp.at('-5 minutes', '60 minutes')), '', 'Nhắc chặn: chưa tới phút teacher_attendance_remind_minutes');
-- Khung «bắt đầu 12 phút trước» cũng vắt qua 0 giờ trong 12 phút đầu ngày giờ Việt Nam (buổi bị cắt về 00:00, chưa tới phút nhắc): bỏ qua trong khoảng đó.
select case when (now() at time zone 'Asia/Ho_Chi_Minh')::time >= time '00:13'
  then is(pg_temp.remkinds(pg_temp.s('p', 3), pg_temp.at('-12 minutes', '60 minutes')), 'DIEM_DANH:false', 'Nhắc điểm danh: từ phút nhắc, chưa quá hạn')
  else skip('dựng khung «bắt đầu 12 phút trước» không được trong 12 phút đầu ngày giờ Việt Nam', 1) end;
select case when pg_temp.win20_ok() then is(pg_temp.remkinds(pg_temp.s('p', 3), pg_temp.at('-20 minutes', '60 minutes')), 'DIEM_DANH:true', 'Nhắc điểm danh: quá teacher_attendance_due_minutes thì quá hạn') else skip('dựng khung «bắt đầu 20 phút trước» không được trong 20 phút đầu ngày giờ Việt Nam', 1) end;
select is(pg_temp.remkinds(pg_temp.s('p', 3), pg_temp.at('-20 minutes', '60 minutes') || jsonb_build_object('closed_at', now() - interval '5 minutes')), '',
  'Nhắc điểm danh chặn: chốt muộn thì mốc nhắc tính từ lúc chốt');
select is(pg_temp.remkinds(pg_temp.s('p', 3), pg_temp.at('-6 hours', '-4 hours')), 'DIEM_DANH:true', 'Nhắc hoàn tất chặn: chưa tới hạn hoàn tất − teacher_complete_remind_hours');
select is(pg_temp.remkinds(pg_temp.s('p', 3), pg_temp.at('-9 hours', '-7 hours')), 'DIEM_DANH:true,HOAN_TAT:false', 'Nhắc hoàn tất: trong teacher_complete_remind_hours trước hạn');
select ok((select x ->> 'text' from jsonb_array_elements(pg_temp.rem(pg_temp.s('p', 3), pg_temp.at('-9 hours', '-7 hours'))) x where x ->> 'kind' = 'HOAN_TAT') like 'Còn thiếu: %Nội dung%',
  'Nhắc hoàn tất: ghi rõ việc còn thiếu');
select is(pg_temp.remkinds(pg_temp.s('p', 3), '{"status_code": "DONE"}'), '', 'Nhắc chặn: buổi không ở Đã chốt thì không nhắc');

-- (c) Danh sách «ai cần nhắc»: buổi 3 dời về hôm nay, vừa bắt đầu 20 phút.
select pg_temp.sudo($$update app.class_session s set session_date = (w ->> 'session_date')::date, start_time = (w ->> 'start_time')::time, end_time = (w ->> 'end_time')::time
  from (select pg_temp.at('-20 minutes', '60 minutes') as w) x where s.id = pg_temp.s('p', 3)$$);
select pg_temp.claims(pg_temp.uid('gv1'), 'aal1');
select case when pg_temp.win20_ok() then is(pg_temp.mine(pg_temp.uid('gv1'), pg_temp.s('p', 3)), 'DIEM_DANH:true', 'teacher_reminders: giáo viên thấy việc nhắc buổi của mình') else skip('dựng khung «bắt đầu 20 phút trước» không được trong 20 phút đầu ngày giờ Việt Nam', 1) end;
select pg_temp.claims(pg_temp.uid('gv2'), 'aal1');
select is(jsonb_array_length(app.teacher_reminders()), 0, 'teacher_reminders chặn: giáo viên khác không thấy việc của người khác');
select pg_temp.sudo($$update app.class_session set assistant_id = pg_temp.uid('gv2') where id = pg_temp.s('p', 3)$$);
select case when pg_temp.win20_ok() then is(pg_temp.mine(pg_temp.uid('gv2'), pg_temp.s('p', 3)), 'DIEM_DANH:true', 'teacher_reminders: trợ giảng của buổi cũng được nhắc') else skip('dựng khung «bắt đầu 20 phút trước» không được trong 20 phút đầu ngày giờ Việt Nam', 1) end;
select is(pg_temp.mine(pg_temp.uid('gv1'), pg_temp.s('p', 3)), '', 'teacher_reminders chặn: trợ giảng không thấy việc của giáo viên chính');
select pg_temp.sudo($$update app.class_session set assistant_id = null where id = pg_temp.s('p', 3)$$);
-- Cửa sổ quét theo hạn hoàn tất lớn nhất (RS-30-04): hạn 72 giờ, buổi kết thúc 71 giờ trước còn 1 giờ tới hạn.
select pg_temp.claims(pg_temp.uid('gv1'), 'aal1');
select pg_temp.sudo($$update app.setting_def set value = '72' where key = 'teacher_session_complete_hours'$$);
select pg_temp.sudo($$update app.class_session s set session_date = (w ->> 'session_date')::date, start_time = (w ->> 'start_time')::time, end_time = (w ->> 'end_time')::time
  from (select pg_temp.at('-73 hours', '-71 hours') as w) x where s.id = pg_temp.s('p', 3)$$);
select is(pg_temp.mine(pg_temp.uid('gv1'), pg_temp.s('p', 3)), 'DIEM_DANH:true,HOAN_TAT:false', 'teacher_reminders: hạn hoàn tất 72 giờ vẫn nhắc hoàn tất buổi ba ngày trước');
select pg_temp.sudo($$update app.setting_def set value = '48' where key = 'teacher_session_complete_hours'$$);
select pg_temp.sudo($$update app.class_session s set session_date = (w ->> 'session_date')::date, start_time = (w ->> 'start_time')::time, end_time = (w ->> 'end_time')::time
  from (select pg_temp.at('-49 hours', '-47 hours') as w) x where s.id = pg_temp.s('p', 3)$$);
select is(pg_temp.mine(pg_temp.uid('gv1'), pg_temp.s('p', 3)), 'DIEM_DANH:true,HOAN_TAT:false', 'teacher_reminders: hạn hoàn tất 48 giờ vẫn nhắc hoàn tất buổi hai ngày trước');
select pg_temp.sudo($$update app.setting_def set value = '8' where key = 'teacher_session_complete_hours'$$);
select pg_temp.sudo($$update app.class_session s set session_date = (w ->> 'session_date')::date, start_time = (w ->> 'start_time')::time, end_time = (w ->> 'end_time')::time
  from (select pg_temp.at('-20 minutes', '60 minutes') as w) x where s.id = pg_temp.s('p', 3)$$);
select pg_temp.claims(pg_temp.uid('cskh1'), 'aal1');
select case when pg_temp.win20_ok() then is(pg_temp.mine(pg_temp.uid('gv1'), pg_temp.s('p', 3)), 'DIEM_DANH:true', 'teacher_reminders: vận hành cùng cơ sở thấy để nhắc giáo viên') else skip('dựng khung «bắt đầu 20 phút trước» không được trong 20 phút đầu ngày giờ Việt Nam', 1) end;
select pg_temp.claims(pg_temp.uid('bm5'), 'aal1');
select is(pg_temp.mine(pg_temp.uid('gv1'), pg_temp.s('p', 3)), '', 'teacher_reminders chặn: quản lý cơ sở khác không thấy (phạm vi cơ sở)');
select pg_temp.nobody();
select is(pg_temp.err($$select app.teacher_reminders()$$), 'HMT_KHONG_CO_QUYEN', 'teacher_reminders chặn: người không có quyền xem điểm danh');
select is(pg_temp.err($$select app.session_reminders(null::app.class_session)$$), '42501', 'session_reminders chặn: không gọi thẳng từ trình duyệt');
select is(pg_temp.err($$select app.late_homework_overdue(null::app.class_session)$$), '42501', 'late_homework_overdue chặn: không gọi thẳng từ trình duyệt');

select * from finish();
rollback;
