-- Gợi ý khung trống và cảnh báo trùng giờ giáo viên cho biểu mẫu tạo yêu cầu buổi (migration 1056, Soi UX 2 SOI2_YC02_*).
-- Luật: khung giờ lấy từ Time Table của lớp; ngày từ hôm nay tới hết tháng, bỏ ngày lớp có buổi và ngày nghỉ, bỏ giờ đã qua hôm nay;
-- giáo viên rảnh, còn phòng rảnh; tối đa request_slot_suggest_max. Quyền SESSION · Tạo trong cơ sở của lớp. Dữ liệu giả (seed).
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
create function pg_temp.uid(p_key text) returns uuid language plpgsql stable as $$ begin return (select id from pg_temp.u where key = p_key); end $$;
grant execute on all functions in schema pg_temp to public;

-- ---------- Người dùng giả ----------
create temp table u (key text primary key, id uuid not null default gen_random_uuid());
insert into u (key) values ('admin'), ('bm1'), ('bm_khac');
grant select on u to authenticated;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@p1056.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@p1056.hoamatoan.invalid', (select id from app.branch where code = v.cs), false
  from u join (values ('admin', 'CS1'), ('bm1', 'CS1'), ('bm_khac', 'CS5')) as v (key, cs) on v.key = u.key;
insert into app.user_role (user_id, role_code)
select u.id, v.role from u join (values ('admin', 'ADMIN'), ('bm1', 'BRANCH_MANAGER'), ('bm_khac', 'BRANCH_MANAGER')) as v (key, role) on v.key = u.key;

-- Bật phân hệ Vận hành lớp ở CS1 (CI mặc định tắt), như bài 181.
insert into app.feature_flag (module_code, branch_id, enabled)
select 'VAN_HANH_LOP', id, true from app.branch where code = 'CS1'
on conflict (module_code, branch_id) do update set enabled = true;

-- Lớp thử riêng của bài (dữ liệu mẫu CI không có lớp): CS1, ca thứ Hai 18:00–19:30, giáo viên bm1, buổi đầu hai tuần sau; duyệt thì sinh buổi.
create temp table k (class_id uuid, branch_id uuid, teacher_id uuid, s_date date, s_start time, s_end time);
grant all on k to public;
create function pg_temp.mkclass() returns void language plpgsql as $$
declare v jsonb; v_mon date := (date_trunc('week', current_date) + interval '14 days')::date;
begin
  v := app.create_class(jsonb_build_object('branch_id', (select id from app.branch where code = 'CS1'), 'year_code', '2627', 'subject_code', 'TOAN',
    'grade_code', 'K09', 'class_type_code', 'CB', 'level_code', 'A', 'max_students', 5, 'start_date', v_mon, 'total_sessions', 4,
    'slots', jsonb_build_array(jsonb_build_object('weekday', 1, 'start_time', '18:00', 'end_time', '19:30', 'repeat_weeks', 1,
                                                  'first_date', v_mon, 'teacher_id', pg_temp.uid('bm1')))));
  perform app.transition_class((v ->> 'id')::uuid, 'DA_TRINH');
  perform app.transition_class((v ->> 'id')::uuid, 'DA_XAC_NHAN');
  perform app.transition_class((v ->> 'id')::uuid, 'DA_DUYET');
  insert into pg_temp.k select (v ->> 'id')::uuid, (select id from app.branch where code = 'CS1'), pg_temp.uid('bm1'),
    (select min(session_date) from app.class_session where class_id = (v ->> 'id')::uuid), '18:00', '19:30';
end $$;
grant execute on all functions in schema pg_temp to public;

set local role authenticated;
select pg_temp.claims(pg_temp.uid('bm1'), 'aal1');
select pg_temp.mkclass();
select ok((select s_date from k) is not null, 'Lớp thử đã duyệt, có Time Table và đã sinh buổi của giáo viên');

create temp table r (k text primary key, v jsonb);
grant all on r to public;
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');

-- ---- Trùng giờ giáo viên: báo ngay ở giờ đang chọn ----
insert into r select 'trung', app.session_request_planner((select class_id from k), (select s_date from k), (select teacher_id from k),
  (select s_date from k), (select s_start from k), (select s_end from k));
select ok(jsonb_array_length((select v from r where k = 'trung') -> 'teacher_clash') >= 1, 'Chọn đúng giờ giáo viên đã có buổi thì có câu cảnh báo trùng');
select ok(((select v from r where k = 'trung') -> 'teacher_clash' ->> 0) like 'Giáo viên % đã có buổi %', 'Câu cảnh báo ghi giáo viên và giờ buổi đã có');
select is(jsonb_array_length(app.session_request_planner((select class_id from k), null, (select teacher_id from k), (select s_date from k),
  '00:00'::time, '00:01'::time) -> 'teacher_clash'), 0, 'Giờ giáo viên rảnh thì không cảnh báo');
select is(jsonb_array_length(app.session_request_planner((select class_id from k), null, null, null, null, null) -> 'teacher_clash'), 0,
  'Chưa chọn ngày giờ thì không kiểm trùng');
select is((app.session_request_planner((select class_id from k), null, null, (select s_date from k), null, null) ->> 'teacher_id')::uuid is not null, true,
  'Không chọn giáo viên thì lấy theo Time Table của lớp');

-- ---- Lịch lớp trong tháng ----
select ok(not exists (select from jsonb_array_elements((select v from r where k = 'trung') -> 'sessions') x
                       where date_trunc('month', (x ->> 'date')::date) <> date_trunc('month', (select s_date from k))),
  'Lịch chỉ có buổi trong tháng đã chọn');

-- ---- Gợi ý khung trống ----
insert into r select 'goi_y', app.session_request_planner((select class_id from k), current_date, null, null, null, null);
select ok(jsonb_array_length((select v from r where k = 'goi_y') -> 'suggestions') <= app.get_setting_int('request_slot_suggest_max', null),
  'Số gợi ý không quá tham số request_slot_suggest_max');
select ok(not exists (
  select from jsonb_array_elements((select v from r where k = 'goi_y') -> 'suggestions') x
   where (x ->> 'date')::date < current_date
      or date_trunc('month', (x ->> 'date')::date) <> date_trunc('month', current_date)),
  'Gợi ý từ hôm nay tới hết tháng');
select ok(not exists (
  select from jsonb_array_elements((select v from r where k = 'goi_y') -> 'suggestions') x
   where app.is_holiday((x ->> 'date')::date, (select branch_id from k))
      or exists (select from app.class_session s where s.class_id = (select class_id from k) and s.session_date = (x ->> 'date')::date
                  and s.status_code in ('NHAP', 'DA_CHOT', 'DONE'))),
  'Gợi ý bỏ ngày nghỉ và ngày lớp đã có buổi');
select ok(not exists (
  select from jsonb_array_elements((select v from r where k = 'goi_y') -> 'suggestions') x
   where not exists (select from app.class_slot sl where sl.class_id = (select class_id from k) and sl.is_active
                      and to_char(sl.start_time, 'HH24:MI') = x ->> 'start_time' and to_char(sl.end_time, 'HH24:MI') = x ->> 'end_time')),
  'Giờ gợi ý lấy từ Time Table của lớp');
select ok(not exists (
  select from jsonb_array_elements((select v from r where k = 'goi_y') -> 'suggestions') x
   where (x ->> 'date')::date = app.vn_today()
     and (x ->> 'start_time')::time <= (now() at time zone 'Asia/Ho_Chi_Minh')::time),
  'Hôm nay thì bỏ giờ đã qua');
select ok(not exists (
  select from jsonb_array_elements((select v from r where k = 'goi_y') -> 'suggestions') x
   where x ->> 'room_id' is null
      or exists (select from app.class_session b where b.room_id = (x ->> 'room_id')::uuid and b.session_date = (x ->> 'date')::date
                  and b.start_time < (x ->> 'end_time')::time and (x ->> 'start_time')::time < b.end_time
                  and b.status_code in ('NHAP', 'DA_CHOT', 'DONE'))
      or exists (select from app.class_session b
                  where ((select v from r where k = 'goi_y') ->> 'teacher_id')::uuid in (b.teacher_id, b.assistant_id)
                    and b.session_date = (x ->> 'date')::date
                    and b.start_time < (x ->> 'end_time')::time and (x ->> 'start_time')::time < b.end_time
                    and b.status_code in ('NHAP', 'DA_CHOT', 'DONE'))),
  'Gợi ý có phòng rảnh và giáo viên rảnh');

-- ---- Quyền, lớp không có ----
select is(pg_temp.err($$select app.session_request_planner(gen_random_uuid(), null, null, null, null, null)$$), 'HMT_KHONG_TIM_THAY', 'Lớp không có thì báo không tìm thấy');
select pg_temp.claims(pg_temp.uid('bm_khac'), 'aal1');
select is(pg_temp.err($$select app.session_request_planner((select class_id from k), null, null, null, null, null)$$), 'HMT_KHONG_CO_QUYEN',
  'Trưởng cơ sở khác không xem được lịch, gợi ý của lớp cơ sở này');
-- Hàm con nội bộ (security definer, không tự kiểm quyền): người đăng nhập gọi thẳng qua rpc phải bị từ chối.
select is(pg_temp.err($$select app.request_teacher_busy((select teacher_id from k), current_date, '00:00', '23:59')$$), '42501',
  'Gọi thẳng request_teacher_busy bị từ chối (không lộ buổi của cơ sở khác)');
select is(pg_temp.err($$select app.request_planner_sessions((select class_id from k), current_date - 31, current_date + 31)$$), '42501',
  'Gọi thẳng request_planner_sessions bị từ chối');
select is(pg_temp.err($$select app.request_free_room((select branch_id from k), current_date, '00:00', '01:00', null)$$), '42501',
  'Gọi thẳng request_free_room bị từ chối');
select is(pg_temp.err($$select app.request_planner_clash((select teacher_id from k), current_date, '00:00', '23:59')$$), '42501',
  'Gọi thẳng request_planner_clash bị từ chối');
select is(pg_temp.err($$select app.request_planner_suggestions(c, null, current_date, current_date, current_date, '00:00') from app.class c limit 1$$), '42501',
  'Gọi thẳng request_planner_suggestions bị từ chối');

select * from finish();
rollback;
