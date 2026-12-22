-- Mig 993 (Chat 23:44 22/12): ĐO chỗ chậm khi nạp Cơ hội theo lô 50 (staging: CS2 lô 50 mất 9 giây, hết hạn 8 giây ở dòng 600).
-- Bài này chỉ ĐO, in số qua diag() để đọc trong log CI; không chặn gì ngoài việc nạp phải được. Dữ liệu giả, hoàn tác cuối bài.
-- Đo: (1) thời gian từng lô 50 qua 12 lô (có chậm dần không); (2) mỗi lô tắt một trigger để thấy phần đó tốn bao nhiêu;
-- (3) EXPLAIN ANALYZE các câu tra cứu mỗi dòng sau khi đã có dữ liệu.
-- SQL động ở pg_temp.giai_thich: bắt buộc vì EXPLAIN không chạy được như câu SELECT thường (chỉ trong bài kiểm thử).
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
-- Một dòng cơ hội giả giống CS2: cứ 3 dòng chung một SĐT phụ huynh (gắn phụ huynh có sẵn), 2 em, giai đoạn xoay vòng.
create function pg_temp.opp(p_n integer) returns jsonb language sql as $$
  select jsonb_build_object('row', p_n, 'ma_cu', 'MC993-' || p_n, 'ngay_tao', '2026-09-15', 'ho_ten_ph', 'Phụ huynh giả ' || (p_n / 3),
    'sdt_ph', '0900993' || lpad((p_n / 3)::text, 3, '0'), 'danh_sach_em', 'Em Một ' || p_n || '; Em Hai ' || p_n, 'nam_sinh', '2013; 2015',
    'khoi', '7', 'nhu_cau', 'Học Toán', 'nguon_goc', 'Marketing', 'nguon', 'Facebook Ads', 'medium', 'Facebook Ads: Inbox',
    'co_so', 'CS5', 'nguoi_phu_trach', 'sale.cs5.n993', 'tinh_trang_cu', 'Đã hẹn test', 'ghi_chu', 'Ghi chú giả',
    'giai_doan', (array['L1', 'L2', 'L3', 'L4', 'L7'])[1 + p_n % 5]) $$;
create function pg_temp.lo(p_from integer) returns jsonb language sql as $$
  select jsonb_agg(pg_temp.opp(n) order by n) from generate_series(p_from, p_from + 49) n $$;
grant execute on all functions in schema pg_temp to public;

create temp table u (key text primary key, id uuid not null default gen_random_uuid());
insert into u (key) values ('admin'), ('sale5');
grant select on u to authenticated;
create function pg_temp.uid(p_key text) returns uuid language sql stable as $$ select id from u where key = p_key $$;
grant execute on all functions in schema pg_temp to public;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@nap993.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password, legacy_ref)
select u.id, 'Giả ' || u.key, u.key || '@nap993.hoamatoan.invalid', (select id from app.branch where code = 'CS5'), false,
       case u.key when 'sale5' then 'sale.cs5.n993' end from u;
insert into app.user_role (user_id, role_code) select id, case key when 'admin' then 'ADMIN' else 'SALES' end from u;
update app.user_role set is_active = false where role_code = 'ADMIN' and is_active and user_id not in (select id from u);

create temp table do_lo (nhan text, tu integer, ms numeric, nap integer, loi integer);
grant all on do_lo to public;
-- Nạp một lô 50 dòng như import_run_batch gọi (import_records, nạp thật), ghi thời gian.
create function pg_temp.nap(p_nhan text, p_from integer) returns void language plpgsql as $$
declare t0 timestamptz := clock_timestamp(); r jsonb;
begin
  r := app.import_records('CO_HOI', pg_temp.lo(p_from), true, 'do993.csv');
  insert into do_lo values (p_nhan, p_from, round(extract(epoch from clock_timestamp() - t0) * 1000, 1),
                            (r ->> 'imported')::integer, (r ->> 'errors')::integer);
end $$;
grant execute on all functions in schema pg_temp to public;

-- ================= (1) 12 lô liền nhau, đủ trigger =================
set local role authenticated;
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');
select pg_temp.nap('du', n) from generate_series(1, 551, 50) n;
reset role;
select is((select sum(nap)::integer from do_lo where nhan = 'du'), 600, 'Đo 993: 600 dòng cơ hội giả nạp được');
select is((select coalesce(sum(loi), 0)::integer from do_lo where nhan = 'du'), 0, 'Đo 993: không dòng lỗi');
select diag('ĐO 993 lô ' || tu || '..' || (tu + 49) || ': ' || ms || ' ms') from do_lo where nhan = 'du' order by tu;

-- ================= (2) mỗi lô tắt một trigger (tắt bằng chủ bảng, trong giao dịch, hoàn tác cuối bài) =================
create function pg_temp.nap_tat(p_bang text, p_trigger text, p_from integer) returns void language plpgsql as $$
begin
  execute format('alter table %s disable trigger %I', p_bang, p_trigger);
  set local role authenticated;
  perform pg_temp.claims(pg_temp.uid('admin'), 'aal2');
  perform pg_temp.nap('tat ' || p_bang || '.' || p_trigger, p_from);
  reset role;
  execute format('alter table %s enable trigger %I', p_bang, p_trigger);
end $$;
select pg_temp.nap('du_lai', 601);
select pg_temp.nap_tat('app.prospect_student', 'prospect_student_refresh_search', 651);
select pg_temp.nap_tat('app.note', 'note_refresh_activity', 701);
select pg_temp.nap_tat('app.opportunity', 'opportunity_audit', 751);
select pg_temp.nap_tat('app.opportunity', 'opportunity_search_text', 801);
select pg_temp.nap_tat('app.opportunity', 'opportunity_stage_history', 851);
select pg_temp.nap_tat('app.opportunity', 'opportunity_checks', 901);
select pg_temp.nap_tat('app.prospect_student', 'prospect_student_audit', 951);
select pg_temp.nap('du_cuoi', 1001);
select diag('ĐO 993 ' || nhan || ' (lô ' || tu || '): ' || ms || ' ms, nạp ' || nap) from do_lo where nhan <> 'du' order by tu;

-- ================= (3) EXPLAIN ANALYZE các câu tra cứu mỗi dòng =================
create function pg_temp.giai_thich(p_ten text, p_sql text) returns setof text language plpgsql as $$
declare l text;
begin
  return next '--- ' || p_ten;
  for l in execute 'explain (analyze, buffers, costs off) ' || p_sql loop
    return next l;
  end loop;
end $$;
select diag(l) from pg_temp.giai_thich('trùng mã cũ',
  $q$select code from app.opportunity where legacy_ref = 'MC993-500' order by created_at, id limit 1$q$) l;
select diag(l) from pg_temp.giai_thich('phụ huynh theo SĐT',
  $q$select coalesce(p.merged_into_id, p.id), p.code from app.parent p
      where p.phone in ('0900993100', '0900993100') or p.phone_2 in ('0900993100', '0900993100')
      order by (p.record_status = 'DANG_DUNG') desc, p.created_at, p.id limit 1$q$) l;
select diag(l) from pg_temp.giai_thich('người phụ trách',
  $q$select id from app.user_account where (legacy_ref = 'sale.cs5.n993' or lower(username) = lower('sale.cs5.n993'))
      and student_code is null and parent_code is null order by (legacy_ref = 'sale.cs5.n993') desc, created_at, id limit 1$q$) l;
select diag(l) from pg_temp.giai_thich('search_text một cơ hội',
  $q$select app.opportunity_search_text(o) from app.opportunity o where legacy_ref = 'MC993-500'$q$) l;
select diag(l) from pg_temp.giai_thich('nối em với học sinh của phụ huynh',
  $q$select app.import_link_prospect_student(s.id) from app.student s
      where s.parent_id = (select parent_id from app.opportunity where legacy_ref = 'MC993-500')$q$) l;
select diag(l) from pg_temp.giai_thich('cập nhật một cơ hội (như nâng giai đoạn)',
  $q$update app.opportunity set need = need where legacy_ref = 'MC993-500'$q$) l;
select diag('ĐO 993 số chỉ mục trên app.opportunity: ' || count(*)) from pg_indexes where schemaname = 'app' and tablename = 'opportunity';
select diag('ĐO 993 số trigger trên app.opportunity: ' || count(*)) from pg_trigger where tgrelid = 'app.opportunity'::regclass and not tgisinternal;

select * from finish();
rollback;
