-- B-30-23 (migration 761): màn «Lớp học» cổng Giáo viên theo khuôn chung: tìm, lọc, nhóm, phân trang ở DB (GV2-05, Danh sách + Kanban).
-- Luật: R-GV-08 (chỉ lớp của mình), R-GV-13 (không tiền, SĐT, phụ huynh). Dữ liệu giả.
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
insert into u (key) values ('admin'), ('bm1'), ('bm5'), ('cskh1'), ('sales1'), ('gv1'), ('gv2'), ('noone');
grant select on u to authenticated;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@d1c.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@d1c.hoamatoan.invalid', (select id from app.branch where code = v.cs), false
  from u join (values ('admin', 'CS1'), ('bm1', 'CS1'), ('bm5', 'CS5'), ('cskh1', 'CS1'), ('sales1', 'CS1'), ('gv1', 'CS1'), ('gv2', 'CS1'), ('noone', 'CS1')) as v (key, cs) on v.key = u.key;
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
-- Thứ Hai tuần này và tuần trước (giờ Việt Nam).
create function pg_temp.wk() returns date language sql stable as $$ select date_trunc('week', (now() at time zone 'Asia/Ho_Chi_Minh')::date)::date $$;
create temp table cl (key text primary key, id uuid);
grant all on cl to public;
create function pg_temp.c(p_key text) returns uuid language sql stable as $$ select id from cl where key = p_key $$;
create function pg_temp.mkclass(p_key text, p_type text, p_first date, p_total integer, p_teacher text default 'gv1', p_grade text default 'K08',
                                 p_start text default '18:00', p_end text default '19:30') returns void language plpgsql as $$
declare v jsonb;
begin
  v := app.create_class(jsonb_build_object('branch_id', pg_temp.cs('CS1'), 'year_code', '2627', 'subject_code', 'TOAN', 'grade_code', p_grade,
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
grant execute on all functions in schema pg_temp to public;
create function pg_temp.mc(p jsonb) returns jsonb language sql as $$
  select app.teacher_my_classes(coalesce((p ->> 'ended')::boolean, false), coalesce((p ->> 'limit')::int, 50), 0, p ->> 'search', p ->> 'subject',
                                p ->> 'grade', p ->> 'state', null, p ->> 'group') $$;
create function pg_temp.tot(p jsonb) returns integer language sql as $$ select (pg_temp.mc(p) ->> 'total')::int $$;
create function pg_temp.code(p_key text) returns text language sql stable security definer as $$ select code from app.class where id = pg_temp.c(p_key) $$;
-- R-GV-13: chuỗi JSON đã bỏ mọi mã UUID. Mã sinh ngẫu nhiên đôi khi chứa «0900» làm ca dò SĐT đỏ nhầm (Ra soát 01/12 18:44);
-- tên khoá và giá trị chữ khác giữ nguyên để dò.
create function pg_temp.no_uuid(p jsonb) returns text language sql immutable as $$
  select regexp_replace(p::text, '[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}', '', 'gi') $$;
grant execute on all functions in schema pg_temp to public;

-- Từ đây chạy với vai trò đăng nhập thật (RLS và quyền gọi hàm có hiệu lực).
set local role authenticated;

select pg_temp.claims(pg_temp.uid('bm1'), 'aal1');
-- gv1: a Toán K08 đang học; b K09 (đổi sang Vật lý); c K08 chưa khai giảng; d gv2 dạy, gv1 trợ giảng; e đã kết thúc. z: chỉ gv2.
-- (808: tránh trùng giờ giáo viên) a, c, z 18:00–19:30; b 20:00–21:30; d 14:00–15:30; e 16:00–17:30.
select pg_temp.mkclass('a', 'CB', pg_temp.wk() - 14, 3);
select pg_temp.mkclass('b', 'CB', pg_temp.wk() - 14, 3, 'gv1', 'K09', '20:00', '21:30');
select pg_temp.mkclass('c', 'CB', pg_temp.wk() + 14, 3);
select pg_temp.mkclass('d', 'CB', pg_temp.wk() - 14, 3, 'gv2', 'K08', '14:00', '15:30');
select pg_temp.mkclass('e', 'CB', pg_temp.wk() - 14, 3, 'gv1', 'K08', '16:00', '17:30');
select pg_temp.mkclass('z', 'CB', pg_temp.wk() - 14, 3, 'gv2');
select pg_temp.sudo($$update app.class set subject_code = 'LY' where id = pg_temp.c('b')$$);
select pg_temp.sudo($$update app.class_slot set assistant_id = pg_temp.uid('gv1') where class_id = pg_temp.c('d')$$);
select pg_temp.sudo($$update app.class set status_code = 'DA_DONG' where id = pg_temp.c('e')$$);
-- Mig 1025: «Đang học» theo trạng thái vận hành chung với CRM (cần buổi đã dạy): lớp đã khai giảng a, b, d, z coi như đã học (hệ thống cũ).
select pg_temp.sudo($$update app.class set legacy_sessions_done = 1 where id in (pg_temp.c('a'), pg_temp.c('b'), pg_temp.c('d'), pg_temp.c('z'))$$);

select pg_temp.claims(pg_temp.uid('gv1'), 'aal1');
-- ================= Không truyền tham số mới: như cũ =================
select is(pg_temp.tot('{}'), 4, 'Mặc định như cũ: 4 lớp của tôi (gồm lớp trợ giảng), ẩn lớp đã kết thúc');
select is(pg_temp.mc('{}') -> 'groups', '[]'::jsonb, 'Không nhóm thì groups rỗng');
select is(pg_temp.tot('{"ended": true}'), 5, 'Chọn xem lớp đã kết thúc như cũ');
select ok((select bool_and(r ? 'subject_code' and r ? 'grade_code' and r ? 'branch_id') from jsonb_array_elements(pg_temp.mc('{}') -> 'rows') r),
          'Mỗi dòng có mã môn, khối, cơ sở để giao diện nhóm, lọc');
select ok(pg_temp.no_uuid(pg_temp.mc('{"ended": true}')) !~* 'phone|0900|parent|phu_huynh|tuition|hoc_phi', 'R-GV-13: không SĐT, phụ huynh, học phí');
-- Hàm bỏ UUID chỉ bỏ mã, không làm ca trên đạt vì chuỗi rỗng.
select ok(pg_temp.no_uuid(pg_temp.mc('{"ended": true}')) ~ 'subject_code', 'R-GV-13: chuỗi đã bỏ UUID vẫn còn tên khoá để dò');
select is(pg_temp.no_uuid('{"id": "0900a1b2-0000-4000-8000-000000000900", "phone": "0900000000"}'),
          '{"id": "", "phone": "0900000000"}'::text, 'R-GV-13: bỏ UUID có «0900», giữ nguyên SĐT thật');

-- ================= Lọc, tìm =================
select is(pg_temp.tot('{"state": "DA_KET_THUC"}'), 1, 'Lọc trạng thái Đã kết thúc: thấy lớp đã kết thúc dù không bật xem');
select is(pg_temp.tot('{"state": "CHUA_KHAI_GIANG"}'), 1, 'Lọc trạng thái Chưa khai giảng');
select is(pg_temp.tot('{"state": "DANG_HOC"}'), 3, 'Lọc trạng thái Đang học');
select is(pg_temp.tot('{"subject": "LY"}'), 1, 'Lọc theo môn');
select is(pg_temp.tot('{"grade": "K09"}'), 1, 'Lọc theo khối');
select is(pg_temp.tot(jsonb_build_object('search', lower(pg_temp.code('a')))), 1, 'Tìm theo mã lớp (không phân biệt hoa thường)');
select is(pg_temp.tot('{"search": "vat ly"}'), 1, 'Tìm theo tên lớp (môn + khối), không dấu');
select is(pg_temp.tot('{"search": "Vật lý khối 9"}'), 1, 'Tìm theo tên lớp có dấu');
select is(pg_temp.tot('{"search": "khong co lop nay"}'), 0, 'Tìm không thấy');
select is(pg_temp.err($$select pg_temp.mc('{"state": "XYZ"}')$$), 'HMT_THAM_SO_SAI', 'Chặn: trạng thái lớp không hợp lệ');
select is(pg_temp.err($$select pg_temp.mc('{"group": "ABC"}')$$), 'HMT_THAM_SO_SAI', 'Chặn: cách nhóm không hợp lệ');

-- ================= Nhóm (Kanban, Group By) =================
select is(pg_temp.mc('{"group": "GRADE"}') -> 'groups', '[{"key": "K08", "name": "Khối 8", "count": 3}, {"key": "K09", "name": "Khối 9", "count": 1}]'::jsonb,
          'Nhóm theo khối: tên và số lớp mỗi nhóm');
select is(pg_temp.mc('{"group": "STATE"}') -> 'groups', '[{"key": "CHUA_KHAI_GIANG", "name": null, "count": 1}, {"key": "DANG_HOC", "name": null, "count": 3}]'::jsonb,
          'Nhóm theo trạng thái lớp (tên do giao diện đặt)');
select is((select string_agg(g ->> 'key', ',' order by g ->> 'key') from jsonb_array_elements(pg_temp.mc('{"group": "SUBJECT"}') -> 'groups') g), 'LY,TOAN', 'Nhóm theo môn');
select ok((pg_temp.mc('{"group": "BRANCH"}') -> 'groups' -> 0 ->> 'name') is not null and jsonb_array_length(pg_temp.mc('{"group": "BRANCH"}') -> 'groups') = 1,
          'Nhóm theo cơ sở có tên cơ sở');
select is((pg_temp.mc('{"group": "GRADE", "limit": 1}') -> 'rows' -> 0 ->> 'group_key'), 'K08', 'Có nhóm thì xếp theo nhóm');
select is((select sum((g ->> 'count')::int)::int from jsonb_array_elements(pg_temp.mc('{"group": "GRADE", "limit": 1}') -> 'groups') g), 4,
          'Số mỗi nhóm tính trên toàn tập đã lọc, không theo trang');
select is(jsonb_array_length(pg_temp.mc('{"limit": 1}') -> 'rows'), 1, 'Phân trang ở máy chủ');
select is(pg_temp.mc('{"group": "GRADE", "grade": "K09"}') -> 'groups', '[{"key": "K09", "name": "Khối 9", "count": 1}]'::jsonb, 'Nhóm theo tập đã lọc');

-- ================= Quyền (R-GV-08) =================
select is(pg_temp.tot(jsonb_build_object('search', pg_temp.code('z'))), 0, 'Chặn R-GV-08: không thấy lớp của giáo viên khác dù tìm đúng mã');
select pg_temp.claims(pg_temp.uid('gv2'), 'aal1');
select is(pg_temp.tot('{}'), 2, 'gv2 chỉ thấy lớp của mình (d, z)');
select is(pg_temp.tot(jsonb_build_object('search', pg_temp.code('a'))), 0, 'Chặn R-GV-08: gv2 không thấy lớp của gv1');
select pg_temp.claims(pg_temp.uid('noone'), 'aal1');
select is(pg_temp.err($$select pg_temp.mc('{}')$$), 'HMT_KHONG_CO_QUYEN', 'Chặn: người không có quyền xem lớp');

-- ================= EXPLAIN trên dữ liệu giả lớn (50.000 buổi của giáo viên khác) =================
-- (808: tránh trùng giờ giáo viên) mỗi ngày tối đa 34 buổi 15 phút nối nhau từ 00:00 (xong trước 09:00), không chạm buổi d, z.
select pg_temp.sudo($$insert into app.class_session (class_id, branch_id, session_no, session_date, start_time, end_time, teacher_id, status_code)
  select pg_temp.c('z'), pg_temp.cs('CS1'), 100 + n, pg_temp.wk() - (n % 1500),
         time '00:00' + (n / 1500) * interval '15 minutes', time '00:15' + (n / 1500) * interval '15 minutes', pg_temp.uid('gv2'), 'DONE'
    from generate_series(1, 50000) n$$);
select pg_temp.sudo($$analyze app.class_session$$);
select pg_temp.sudo($$analyze app.class_slot$$);
create temp table plan (line text);
grant all on plan to public;
select pg_temp.sudo($x$do $d$ declare r record; begin
  for r in explain (analyze, costs off, timing off, summary on)
    select sl.class_id from app.class_slot sl where sl.is_active and (sl.teacher_id = pg_temp.uid('gv1') or sl.assistant_id = pg_temp.uid('gv1'))
    union
    select s.class_id from app.class_session s where s.teacher_id = pg_temp.uid('gv1') or s.assistant_id = pg_temp.uid('gv1')
  loop insert into plan values (r."QUERY PLAN"); end loop; end $d$$x$);
select diag(string_agg(line, E'\n')) from plan;
select ok((select bool_or(line ~ 'class_session_(teacher|assistant)_idx') from plan), 'EXPLAIN: tập lớp của tôi lấy theo chỉ mục người dạy, không quét bảng buổi');
select pg_temp.claims(pg_temp.uid('gv1'), 'aal1');
select is(pg_temp.tot('{}'), 4, '50.000 buổi của người khác không lẫn vào lớp của tôi');

select * from finish();
rollback;
