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

-- Lớp thử: lớp đã duyệt có ca đang dùng có giáo viên; một buổi Nháp/Đã chốt sắp tới của chính giáo viên đó để thử trùng giờ.
create temp table k (class_id uuid, branch_id uuid, other_branch uuid, teacher_id uuid, s_date date, s_start time, s_end time);
grant select on k to public;
insert into k
select c.id, c.branch_id, (select b.id from app.branch b where b.id <> c.branch_id order by b.code limit 1), sl.teacher_id,
       s.session_date, s.start_time, s.end_time
  from app.class c
  join app.class_slot sl on sl.class_id = c.id and sl.is_active and sl.teacher_id is not null
  join app.class_session s on s.teacher_id = sl.teacher_id and s.status_code in ('NHAP', 'DA_CHOT') and s.session_date >= current_date
 where c.status_code = 'DA_DUYET'
 order by s.session_date, c.code
 limit 1;
select ok((select class_id from k) is not null, 'Dữ liệu mẫu có lớp đã duyệt, có Time Table và buổi sắp tới của giáo viên');

-- ---------- Người dùng giả ----------
create temp table u (key text primary key, id uuid not null default gen_random_uuid());
insert into u (key) values ('admin'), ('bm_khac');
grant select on u to authenticated;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@p1056.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@p1056.hoamatoan.invalid',
       case when u.key = 'admin' then (select branch_id from k) else (select other_branch from k) end, false from u;
insert into app.user_role (user_id, role_code)
select u.id, v.role from u join (values ('admin', 'ADMIN'), ('bm_khac', 'BRANCH_MANAGER')) as v (key, role) on v.key = u.key;

create temp table r (k text primary key, v jsonb);
grant all on r to public;

set local role authenticated;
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
   where (x ->> 'date')::date = (now() at time zone 'Asia/Ho_Chi_Minh')::date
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
select is(pg_temp.err($$select app.request_teacher_busy(null, current_date, '00:00', '01:00')$$), '42501', 'Hàm nội bộ không gọi thẳng được');

select * from finish();
rollback;
