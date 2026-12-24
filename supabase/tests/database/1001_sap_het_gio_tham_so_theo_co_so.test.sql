-- Migration 1001: app.expiring_enrollment_rows tính tham số, cờ, phạm vi một lần cho mỗi cơ sở (Soi UX Đào tạo dòng 71, GD-07).
-- Luật: kết quả phải TRÙNG TỪNG DÒNG với bản 865 (chép lại ở đây thành pg_temp.old_expiring_rows), kể cả khi cơ sở ghi đè ngưỡng,
-- cơ sở tắt Sắp hết giờ, và phạm vi cơ sở. Dữ liệu giả (ghi danh, giờ, xếp lớp chèn thẳng trong giao dịch huỷ).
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

-- Bản 865 (trước 1001), để so.
CREATE FUNCTION pg_temp.old_expiring_rows(p_class uuid, p_scope text)
 RETURNS TABLE(student_id uuid, class_id uuid, branch_id uuid, hours_left numeric, enrollment_codes text[], projected_end date, validity_date date, status_code text)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_today date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
begin
  return query
  with base as (
    -- Mỗi ghi danh còn hiệu lực gắn với lớp hiện tại (dòng ghi danh vào lớp chưa kết thúc), kèm giờ còn của chính ghi danh đó.
    select e.student_id, ec.class_id, e.id as enrollment_id, e.code as enrollment_code, e.branch_id, ec.start_date,
           coalesce((select sum(h.hours) from app.hour_ledger h where h.enrollment_id = e.id), 0) as hours_left
      from app.enrollment e
      join app.enrollment_class ec on ec.enrollment_id = e.id and ec.end_date is null
     where e.status_code in ('DA_XEP_LOP', 'DANG_HOC')
       and (p_scope = 'TOAN_HE_THONG' or app.in_my_branches(e.branch_id))
       and app.feature_enabled('SAP_HET_GIO', e.branch_id)
       and (p_class is null or ec.class_id = p_class)
  ), grp as (
    select b.student_id, b.class_id, min(b.branch_id::text)::uuid as branch_id,
           sum(b.hours_left) as hours_left,
           array_agg(b.enrollment_code order by b.enrollment_code) as enrollment_codes,
           max(b.start_date) as last_start
      from base b group by b.student_id, b.class_id
  ), calc as (
    select g.*,
           coalesce((select sum(extract(epoch from (s.end_time - s.start_time)) / 3600.0 / s.repeat_weeks) -- allow-number: 3600 giây một giờ
                       from app.class_slot s where s.class_id = g.class_id and s.is_active), 0) as weekly_hours,
           (g.last_start + make_interval(months => app.get_setting_int('package_default_validity_months', g.branch_id)::integer))::date as validity_date
      from grp g
  ), est as (
    select c.*,
           case when c.hours_left > 0 and c.weekly_hours > 0
                then v_today + ceil(c.hours_left / c.weekly_hours * 7)::integer end as projected_end -- allow-number: 7 ngày một tuần
      from calc c
  ), tagged as (
    select e.*,
           case when e.hours_left <= 0 then 'HET_GIO'
                when e.hours_left <= app.get_setting_numeric('upsale_hours_left_threshold', e.branch_id)
                  or (e.projected_end is not null and e.projected_end - v_today <= app.get_setting_int('upsale_days_left_threshold', e.branch_id)) then 'SAP_HET_GIO'
                -- Anh Trường chốt 20/11 (theo canvas GD07): «Sắp hết hạn gói» khi giờ còn nhiều nhưng hạn gói (dự báo) còn trong ngưỡng ngày; chỉ để dự báo, KHÔNG chặn gì (R-GD-07).
                when e.validity_date >= v_today
                     and e.validity_date - v_today <= app.get_setting_int('upsale_days_left_threshold', e.branch_id) then 'SAP_HET_HAN_GOI'
                when e.validity_date < v_today then 'QUA_HAN_CON_GIO' end as status_code
      from est e

  )
  select t.student_id, t.class_id, t.branch_id, t.hours_left, t.enrollment_codes, t.projected_end, t.validity_date, t.status_code
    from tagged t where t.status_code is not null;
end;
$function$;


-- Người dùng giả: Trưởng cơ sở CS1 (phạm vi cơ sở).
create temp table u (key text primary key, id uuid not null default gen_random_uuid());
insert into u (key) values ('qlcs1');
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@sh1001.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@sh1001.hoamatoan.invalid', (select id from app.branch where code = 'CS1'), false from u;
insert into app.user_role (user_id, role_code) select id, 'BRANCH_MANAGER' from u;

-- Cờ: bật CS1, CS5; tắt CS2. Ngưỡng: CS5 ghi đè cao hơn mặc định để nhiều dòng thành «Sắp hết giờ».
select pg_temp.sudo($$insert into app.feature_flag (module_code, branch_id, enabled) select 'SAP_HET_GIO', id, code <> 'CS2' from app.branch where code in ('CS1', 'CS2', 'CS5')
  on conflict (module_code, branch_id) do update set enabled = excluded.enabled$$);
-- 1086: bài này so bản 1001 với bản chép 865 (một ngưỡng); cho ba ngưỡng mới bằng ngưỡng cũ để vẫn so từng dòng được.
select pg_temp.sudo($$update app.setting_def set value = (select d.value from app.setting_def d where d.key = 'upsale_hours_left_threshold')
                      where key in ('renew_hours_private', 'renew_hours_group_low', 'renew_hours_group_high')$$);
select pg_temp.sudo($$insert into app.setting_branch (setting_key, branch_id, value) select k, b.id, '40' from app.branch b, unnest(array['upsale_hours_left_threshold', 'renew_hours_private', 'renew_hours_group_low', 'renew_hours_group_high']) k where b.code = 'CS5'
  on conflict (setting_key, branch_id) do update set value = excluded.value, is_active = true$$);
select pg_temp.sudo($$insert into app.setting_branch (setting_key, branch_id, value) select 'upsale_days_left_threshold', id, '120' from app.branch where code = 'CS5'
  on conflict (setting_key, branch_id) do update set value = excluded.value, is_active = true$$);

-- Mỗi cơ sở CS1, CS2, CS5: một lớp giả có lịch, 30 ghi danh đang học với số giờ khác nhau (có em hết giờ).
select pg_temp.sudo($$insert into app.class (code, branch_id, year_code, subject_code, grade_code, class_type_code, level_code, max_students, start_date, total_sessions, status_code)
  select 'LOP1001-' || b.code, b.id, '2627', 'TOAN', 'K08', 'CB', 'A', 50, current_date - 60, 40, 'DA_DUYET' from app.branch b where b.code in ('CS1', 'CS2', 'CS5')$$);
select pg_temp.sudo($$insert into app.class_slot (class_id, branch_id, weekday, start_time, end_time, repeat_weeks, first_date, is_active)
  select c.id, c.branch_id, extract(isodow from c.start_date)::int, '18:00', '19:30', 1, c.start_date, true from app.class c where c.code like 'LOP1001-%'$$);
select pg_temp.sudo($$insert into app.parent (code, full_name, phone, branch_id) select 'PH1001' || b.code, 'Phụ huynh giả 1001', '090100100' || right(b.code, 1), b.id from app.branch b where b.code in ('CS1', 'CS2', 'CS5')$$);
select pg_temp.sudo($$insert into app.student (code, parent_id, full_name, birth_year, grade, branch_id)
  select 'HS1001' || p.branch_id::text || n, p.id, 'Em giả 1001 ' || n, 2012, 8, p.branch_id from app.parent p cross join generate_series(1, 30) n where p.code like 'PH1001%'$$);
select pg_temp.sudo($$insert into app.enrollment (code, student_id, parent_id, branch_id, subject_code, delivery_mode_code, status_code, purchased_hours)
  select 'GD1001' || st.code, st.id, st.parent_id, st.branch_id, 'TOAN', 'OFF', 'DANG_HOC', 30 from app.student st where st.code like 'HS1001%'$$);
select pg_temp.sudo($$insert into app.enrollment_class (enrollment_id, class_id, branch_id, start_date)
  select e.id, c.id, e.branch_id, current_date - (abs(hashtext(e.code)) % 400) from app.enrollment e join app.class c on c.branch_id = e.branch_id and c.code like 'LOP1001-%' where e.code like 'GD1001%'$$);
-- Phần lớn có giờ mua 1..40; một phần năm chỉ có dòng đầu kỳ 0 giờ (hết giờ).
select pg_temp.sudo($$insert into app.hour_ledger (enrollment_id, entry_type, hours, branch_id)
  select e.id, case when abs(hashtext(e.code)) % 5 = 0 then 'DAU_KY' else 'CAP_MUA' end,
         case when abs(hashtext(e.code)) % 5 = 0 then 0 else (1 + abs(hashtext(e.code)) % 40) end::numeric, e.branch_id
    from app.enrollment e where e.code like 'GD1001%'$$);

create function pg_temp.lech(p_scope text) returns int language sql as $$
  select count(*)::int from (
    (select * from pg_temp.old_expiring_rows(null, p_scope) except all select * from app.expiring_enrollment_rows(null, p_scope))
    union all
    (select * from app.expiring_enrollment_rows(null, p_scope) except all select * from pg_temp.old_expiring_rows(null, p_scope))) d $$;
create function pg_temp.n_new(p_scope text) returns int language sql as $$
  select count(*)::int from app.expiring_enrollment_rows(null, p_scope) where student_id in (select id from app.student where code like 'HS1001%') $$;
grant execute on all functions in schema pg_temp to public;

select ok(pg_temp.n_new('TOAN_HE_THONG') > 0, '1001: dữ liệu giả có dòng sắp hết giờ để so');
select is(pg_temp.lech('TOAN_HE_THONG'), 0, '1001: toàn hệ thống: trùng từng dòng với bản 865');
select is((select count(*)::int from app.expiring_enrollment_rows(null, 'TOAN_HE_THONG') where branch_id = (select id from app.branch where code = 'CS2')), 0,
  '1001: chặn: cơ sở tắt Sắp hết giờ không có dòng nào');
select ok((select count(*) from app.expiring_enrollment_rows(null, 'TOAN_HE_THONG') r join app.branch b on b.id = r.branch_id where b.code = 'CS5')
        > (select count(*) from app.expiring_enrollment_rows(null, 'TOAN_HE_THONG') r join app.branch b on b.id = r.branch_id where b.code = 'CS1'),
  '1001: ngưỡng ghi đè theo cơ sở (CS5 cao hơn) vẫn áp đúng cơ sở');
select is((select count(*)::int from app.expiring_enrollment_rows((select id from app.class where code = 'LOP1001-CS1'), 'TOAN_HE_THONG')
            where class_id <> (select id from app.class where code = 'LOP1001-CS1')), 0, '1001: lọc theo lớp giữ như cũ');

select pg_temp.claims((select id from u where key = 'qlcs1'), 'aal1');
select is(pg_temp.lech('CO_SO'), 0, '1001: phạm vi cơ sở: trùng từng dòng với bản 865');
select is((select count(*)::int from app.expiring_enrollment_rows(null, 'CO_SO') r join app.branch b on b.id = r.branch_id where b.code <> 'CS1'), 0,
  '1001: chặn: phạm vi cơ sở không thấy cơ sở khác');

select * from finish();
rollback;
