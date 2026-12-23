-- Migration 808 (KHO 2.2, anh chốt 08/12/2026): giáo viên VÀ trợ giảng không được có hai buổi chồng giờ (thay «chỉ cảnh báo» R-LOP-08). Dữ liệu giả.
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
grant execute on all functions in schema pg_temp to public;

create temp table u (key text primary key, id uuid not null default gen_random_uuid());
insert into u (key) values ('admin'), ('bm1'), ('bm5'), ('cskh1'), ('sales1'), ('gv1'), ('gv2'), ('gv3'), ('gv4'), ('tg3');
grant select on u to authenticated;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@d1c.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@d1c.hoamatoan.invalid', (select id from app.branch where code = v.cs), false
  from u join (values ('admin', 'CS1'), ('bm1', 'CS1'), ('bm5', 'CS5'), ('cskh1', 'CS1'), ('sales1', 'CS1'), ('gv1', 'CS1'), ('gv2', 'CS1'), ('gv3', 'CS1'), ('gv4', 'CS1'), ('tg3', 'CS1')) as v (key, cs) on v.key = u.key;
insert into app.user_role (user_id, role_code)
select u.id, v.role from u join (values ('admin', 'ADMIN'), ('bm1', 'BRANCH_MANAGER'), ('bm5', 'BRANCH_MANAGER'), ('cskh1', 'CSKH'),
  ('sales1', 'SALES'), ('gv1', 'TEACHER'), ('gv2', 'TEACHER'), ('gv3', 'TEACHER'), ('gv4', 'TEACHER'), ('tg3', 'TA')) as v (key, role) on v.key = u.key;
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

create function pg_temp.req(p_key text) returns uuid language sql stable security definer as $$ select id from app.session_request where coalesce(reason, note) = p_key $$;
grant execute on function pg_temp.req(text) to public;
-- Từ đây chạy với vai trò đăng nhập thật (RLS và quyền gọi hàm có hiệu lực).

-- Lớp có một khung giờ tuỳ ý (giáo viên, trợ giảng, thứ, giờ, lặp mỗi N tuần), duyệt luôn để sinh buổi.
create function pg_temp.mk(p_key text, p_teacher text, p_assistant text, p_weekday integer, p_start text, p_end text,
                           p_first date, p_total integer, p_repeat integer default 1) returns void language plpgsql as $$
declare v jsonb;
begin
  v := app.create_class(jsonb_build_object('branch_id', pg_temp.cs('CS1'), 'year_code', '2627', 'subject_code', 'TOAN', 'grade_code', 'K08',
    'class_type_code', 'CB', 'level_code', 'A', 'max_students', 0, 'start_date', p_first, 'total_sessions', p_total,
    'slots', jsonb_build_array(jsonb_build_object('weekday', p_weekday, 'start_time', p_start, 'end_time', p_end, 'repeat_weeks', p_repeat,
                                                  'first_date', p_first, 'teacher_id', pg_temp.uid(p_teacher),
                                                  'assistant_id', case when p_assistant is null then null else pg_temp.uid(p_assistant) end))));
  insert into cl values (p_key, (v ->> 'id')::uuid);
  perform app.transition_class((v ->> 'id')::uuid, 'DA_TRINH');
  perform app.transition_class((v ->> 'id')::uuid, 'DA_XAC_NHAN');
  perform app.transition_class((v ->> 'id')::uuid, 'DA_DUYET');
end $$;
create function pg_temp.n(p_key text) returns integer language sql stable security definer as $$
  select count(*)::int from app.class_session where class_id = pg_temp.c(p_key) and status_code in ('NHAP', 'DA_CHOT', 'DONE') $$;
grant execute on all functions in schema pg_temp to public;

select pg_temp.sudo($$insert into app.parent (code, full_name, phone, branch_id) values ('PHD1C01', 'Phụ huynh giả TG', '0900101808', pg_temp.cs('CS1'))$$);
select pg_temp.sudo($$insert into app.student (code, parent_id, full_name, birth_year, branch_id)
  select 'HSD1C0' || n, (select id from app.parent where code = 'PHD1C01'), 'Em giả TG ' || n, 2012, pg_temp.cs('CS1') from generate_series(1, 2) n$$);
select pg_temp.sudo($$insert into app.feature_flag (module_code, branch_id, enabled) select 'YEU_CAU_BUOI', id, true from app.branch where code = 'CS1'
  on conflict (module_code, branch_id) do update set enabled = true$$);

-- Lớp F: giáo viên gv1, thứ Hai 18:00–19:30, 3 buổi từ thứ Hai 2 tuần sau.
select pg_temp.claims(pg_temp.uid('bm1'), 'aal1');
select pg_temp.mk('f', 'gv1', null, 1, '18:00', '19:30', pg_temp.fut(), 3);
select is(pg_temp.n('f'), 3, 'Lớp đầu tiên của giáo viên sinh đủ buổi');

-- Đường 1: duyệt lớp (sinh lịch) trùng giờ giáo viên → chặn, không sinh buổi nào.
select is(pg_temp.err($$select pg_temp.mk('g', 'gv1', null, 1, '19:00', '20:30', pg_temp.fut(), 3)$$), 'HMT_TRUNG_GIO_NGUOI_DAY',
          'Sinh lịch khi duyệt lớp: giáo viên đã có buổi chồng giờ thì bị chặn');
select is((select count(*)::int from cl where key = 'g'), 0, 'Bị chặn thì lớp trùng giờ không được ghi');
-- Chạm đầu mút (19:30 bắt đầu khi buổi kia 19:30 kết thúc) không tính trùng.
select is(pg_temp.err($$select pg_temp.mk('k', 'gv1', null, 1, '19:30', '21:00', pg_temp.fut(), 3)$$), null,
          'Buổi bắt đầu đúng lúc buổi kia kết thúc: không tính trùng');
-- Giáo viên khác cùng giờ: được.
select is(pg_temp.err($$select pg_temp.mk('h', 'gv2', null, 1, '18:00', '19:30', pg_temp.fut(), 3)$$), null,
          'Giáo viên khác dạy cùng giờ: không bị chặn');

-- Trợ giảng: gv1 là trợ giảng ở lớp chồng giờ với buổi gv1 đang dạy chính → chặn.
select is(pg_temp.err($$select pg_temp.mk('a1', 'gv2', 'gv1', 1, '18:30', '19:00', pg_temp.fut() + 7, 1)$$), 'HMT_TRUNG_GIO_NGUOI_DAY',
          'Trợ giảng trùng giờ với buổi người đó dạy chính: bị chặn');

-- Lớp luân phiên Đại/Hình (R-LOP-13): cùng giáo viên, cùng thứ, giờ, lặp mỗi 2 tuần, buổi đầu cách 1 tuần → không trùng.
select is(pg_temp.err($$select pg_temp.mk('lp1', 'gv2', null, 3, '18:00', '19:30', pg_temp.fut() + 2, 3, 2)$$), null, 'Luân phiên: lớp thứ nhất sinh được');
select is(pg_temp.err($$select pg_temp.mk('lp2', 'gv2', null, 3, '18:00', '19:30', pg_temp.fut() + 9, 3, 2)$$), null,
          'Luân phiên Đại/Hình (R-LOP-13) không tính là trùng');

-- gv1 kiêm trợ giảng (vai TA) để thử đường thêm trợ giảng.
select pg_temp.sudo($$insert into app.user_role (user_id, role_code) values (pg_temp.uid('gv1'), 'TA')$$);
-- Đường 2: đổi giáo viên một buổi (dạy thay, BUOI-13).
select is(pg_temp.err($$select app.change_session_staff(pg_temp.s('h', 1), pg_temp.uid('gv1'), null)$$), 'HMT_TRUNG_GIO_NGUOI_DAY',
          'Dạy thay: đổi sang giáo viên đã có buổi chồng giờ thì bị chặn');
select is(pg_temp.err($$select app.change_session_staff(pg_temp.s('h', 1), pg_temp.uid('gv2'), pg_temp.uid('gv1'))$$), 'HMT_TRUNG_GIO_NGUOI_DAY',
          'Dạy thay: thêm trợ giảng đang dạy buổi chồng giờ thì bị chặn');

-- Đường 3: dời buổi (BUOI-05). Buổi 1 lớp K (gv1, 19:30–21:00) dời vào 18:30–20:00 cùng ngày → chồng buổi lớp F.
select is(pg_temp.err($$select app.move_session(pg_temp.s('k', 1), pg_temp.fut(), '18:30', '20:00')$$), 'HMT_TRUNG_GIO_NGUOI_DAY',
          'Dời buổi vào giờ giáo viên đã có buổi: bị chặn');
select is(pg_temp.err($$select app.move_session(pg_temp.s('k', 1), pg_temp.fut() + 1, '18:30', '20:00')$$), null,
          'Dời buổi sang ngày giáo viên rảnh: được');

-- Buổi huỷ không tính: huỷ buổi 2 lớp F rồi dời buổi 2 lớp K vào đúng giờ đó.
select app.cancel_session(pg_temp.s('f', 2), 'HUY_KHONG_PHI', 'TT_THOI_TIET');
select is(pg_temp.err($$select app.move_session(pg_temp.s('k', 2), pg_temp.fut() + 7, '18:00', '19:30')$$), null,
          'Buổi đã huỷ không còn tính là trùng');

-- Đường 4: duyệt yêu cầu buổi (học bù) trùng giờ giáo viên → chặn (trước đây chỉ cảnh báo, migration 642).
select pg_temp.sudo($$select pg_temp.mke('a', 1, true, 10)$$);
select pg_temp.claims(pg_temp.uid('cskh1'), 'aal1');
select app.assign_enrollment_class(pg_temp.e('a'), pg_temp.c('f'), pg_temp.fut());
select app.save_makeup_request(null, pg_temp.c('f'), array[pg_temp.st(1)], pg_temp.fut(), '18:30', '19:00', null, null, 'Trùng giờ gv1');
select app.save_makeup_request(null, pg_temp.c('f'), array[pg_temp.st(1)], pg_temp.fut() + 3, '18:00', '19:30', null, null, 'Không trùng');
select app.submit_session_request(pg_temp.req('Trùng giờ gv1'));
select app.submit_session_request(pg_temp.req('Không trùng'));
select pg_temp.claims(pg_temp.uid('bm1'), 'aal1');
select is(pg_temp.err($$select app.approve_session_request(pg_temp.req('Trùng giờ gv1'))$$), 'HMT_TRUNG_GIO_NGUOI_DAY',
          'Duyệt học bù trùng giờ giáo viên: bị chặn');
select is((select status_code from app.session_request where id = pg_temp.req('Trùng giờ gv1')), 'CHO_DUYET',
          'Bị chặn thì yêu cầu vẫn Chờ duyệt, không sinh buổi');
select ok((app.approve_session_request(pg_temp.req('Không trùng')) ->> 'session_id') is not null, 'Duyệt học bù không trùng giờ: được');

-- Câu lỗi nêu người, lớp, buổi, ngày, giờ.
select pg_temp.claims(pg_temp.uid('bm1'), 'aal1');
create function pg_temp.msg(p_sql text) returns text language plpgsql as $$
begin execute p_sql; return null; exception when others then return sqlerrm; end $$;
grant execute on function pg_temp.msg(text) to public;
select ok(pg_temp.msg($$select app.move_session(pg_temp.s('k', 3), pg_temp.fut() + 14, '18:00', '19:00')$$)
          like 'Giáo viên Giả gv1 đã có buổi % · Buổi % ngày %, 18:00–19:30. Một người không được dạy hai buổi chồng giờ.',
          'Câu lỗi nêu giáo viên, lớp, buổi, ngày, giờ bị trùng');

-- Dữ liệu cũ đã trùng (ghi thẳng, không qua luật) không bị tự sửa; tự chốt, tự hoàn thành vẫn chạy; đổi giờ mà vẫn trùng thì chặn.
create function pg_temp.raw(p_sql text) returns void language plpgsql security definer as $$
begin
  set local session_replication_role = replica; -- ghi thẳng như dữ liệu cũ, bỏ qua trigger
  execute p_sql;
  set local session_replication_role = origin;
end $$;
select pg_temp.raw($$update app.class_session set start_time = '18:00', end_time = '19:30', session_date = pg_temp.fut() + 14 where id = pg_temp.s('k', 3)$$);
select is(pg_temp.err($$select pg_temp.sudo('update app.class_session set status_code = ''DA_CHOT'' where id = pg_temp.s(''k'', 3)')$$), null,
          'Dữ liệu cũ đã trùng: chuyển trạng thái (tự chốt) vẫn chạy, không tự sửa');
select is(pg_temp.err($$select pg_temp.sudo('update app.class_session set end_time = ''19:15'' where id = pg_temp.s(''k'', 3)')$$), 'HMT_TRUNG_GIO_NGUOI_DAY',
          'Dữ liệu cũ đã trùng: đổi giờ mà vẫn chồng giờ thì bị chặn');

-- Trung tâm huỷ → tự thêm buổi cuối lịch (chốt Chat 08/12/2026, Ra soát #1212): người dạy trùng giờ thì buổi vẫn thêm, bỏ người đó, có nhãn.
-- Lớp HX: gv3 dạy, tg3 trợ giảng, thứ Sáu 18:00–19:30, 2 buổi từ thứ Sáu 2 tuần sau. Lớp HY: gv3 dạy đúng ngày, giờ buổi sẽ thêm (thứ Sáu tuần thứ 3).
select pg_temp.claims(pg_temp.uid('bm1'), 'aal1');
select pg_temp.mk('hx', 'gv3', 'tg3', 5, '18:00', '19:30', pg_temp.fut() + 4, 2);
select pg_temp.mk('hy', 'gv3', null, 5, '18:00', '19:30', pg_temp.fut() + 18, 1);
select ok(app.session_cancel_preview(pg_temp.s('hx', 1)) -> 'staff_clash' ->> 0
            like 'Buổi 2 · %: giáo viên Giả gv3 đã có lớp % giờ này. Buổi sẽ được thêm, chưa có giáo viên, vận hành xếp sau.',
          'Xem trước huỷ: buổi thêm cuối trùng giờ giáo viên thì báo trước (không chặn)');
select is(jsonb_array_length(app.session_cancel_preview(pg_temp.s('hx', 1)) -> 'staff_clash'), 1, 'Xem trước huỷ: trợ giảng không trùng thì không báo');
select is(pg_temp.err($$select app.cancel_session(pg_temp.s('hx', 1), 'HUY_KHONG_PHI', 'TT_THOI_TIET')$$), null,
          'Trung tâm huỷ: buổi thêm cuối trùng giờ giáo viên vẫn huỷ được (không bị lùi)');
select is((select row(teacher_id, assistant_id, status_code, staff_note)::text from app.class_session
            where class_id = pg_temp.c('hx') and session_date = pg_temp.fut() + 18),
          row(null::uuid, pg_temp.uid('tg3'), 'NHAP', 'Cần xếp giáo viên (trùng giờ khi thêm buổi bù)')::text,
          'Buổi thêm cuối: bỏ giáo viên bị trùng, giữ trợ giảng, ở Nháp, nhãn «Cần xếp giáo viên»');

-- Lớp HZ: gv4 thứ Năm 18:00–19:30, 2 buổi; buổi sẽ thêm không trùng ai thì giữ người dạy như cũ.
select pg_temp.mk('hz', 'gv4', null, 4, '18:00', '19:30', pg_temp.fut() + 3, 2);
select is(app.session_cancel_preview(pg_temp.s('hz', 1)) -> 'staff_clash', '[]'::jsonb, 'Xem trước huỷ: không trùng thì không báo');
select app.cancel_session(pg_temp.s('hz', 1), 'HUY_KHONG_PHI', 'TT_THOI_TIET');
select is((select row(teacher_id, staff_note)::text from app.class_session where class_id = pg_temp.c('hz') and session_date = pg_temp.fut() + 17),
          row(pg_temp.uid('gv4'), null::text)::text, 'Buổi thêm cuối không trùng: giữ giáo viên, không nhãn');

-- Câu lỗi ghép tên bằng concat_ws: không có hai dấu cách (tên người dạy luôn có, cột display_name bắt buộc khác rỗng).
select ok(pg_temp.msg($$select pg_temp.mk('hw', 'gv4', null, 4, '18:30', '19:00', pg_temp.fut() + 10, 1)$$) not like '%  %',
          'Câu lỗi trùng giờ không có hai dấu cách');

select * from finish();
rollback;
