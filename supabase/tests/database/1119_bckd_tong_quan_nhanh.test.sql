-- Migration 1119: Báo cáo KD nhanh hơn mà số liệu KHÔNG đổi. Bài so từng lời gọi của MỌI hàm báo cáo dùng hàm bị vá (report_business,
-- report_cohort, report_sales_breakdown, report_staff_compare) giữa thân mới (1119) và thân cũ (đảo bản vá trong giao dịch): Tầng 1 và Tầng 2
-- từng cơ sở, các kỳ ngày, tuần, tháng, tuỳ chọn qua cuối tháng, so kỳ trước và cùng kỳ năm trước, vai Admin và Trưởng cơ sở; có dữ liệu
-- nằm đúng ranh giới 0 giờ giờ Việt Nam đầu tháng. Hàm mới app.get_settings_numeric chỉ đọc khoá báo cáo. Dữ liệu giả.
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
create function pg_temp.err(p_sql text) returns text language plpgsql as $$
declare v_hint text; v_state text;
begin
  execute p_sql;
  return null;
exception when others then
  get stacked diagnostics v_hint = pg_exception_hint, v_state = returned_sqlstate;
  return case when v_hint like 'HMT\_%' then v_hint else v_state end;
end $$;

create temp table u (key text primary key, id uuid not null default gen_random_uuid());
insert into u (key) values ('admin'), ('bm1'), ('sales1');
grant select on u to authenticated;
create function pg_temp.uid(p_key text) returns uuid language sql stable as $$ select id from u where key = p_key $$;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@d1119.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@d1119.hoamatoan.invalid', (select id from app.branch where code = 'CS1'), false from u;
insert into app.user_role (user_id, role_code) select u.id, case u.key when 'admin' then 'ADMIN' when 'sales1' then 'SALES' else 'BRANCH_MANAGER' end from u;
update app.user_role set is_active = false where role_code = 'ADMIN' and is_active and user_id not in (select id from u);

-- ===== Dữ liệu giả có số (Chat 12:45 26/12: seed CI không có cơ hội, đơn): dựng bằng hàm nghiệp vụ theo khuôn bài 917, môn Toán =====
create function pg_temp.sudo(p_sql text) returns void language plpgsql security definer as $$ begin execute p_sql; end $$;
create function pg_temp.lead_data(p_phone text, p_name text) returns jsonb language sql as $$
  select jsonb_build_object('parent_name', 'Chị Báo Cáo Giả', 'parent_phone', p_phone, 'student_name', p_name, 'student_birth_year', 2012,
                            'source_type_code', 'MARKETING', 'source_code', 'FACEBOOK_ADS', 'channel_code', 'FACEBOOK_ADS_LEAD_FORM') $$;
select pg_temp.sudo($$insert into app.feature_flag (module_code, branch_id, enabled) select 'BAN_HANG', id, true from app.branch where code = 'CS1'
  on conflict (module_code, branch_id) do update set enabled = true$$);
select pg_temp.sudo($$create function pg_temp.pkg(p_code text) returns uuid language sql stable security definer as 'select id from app.sales_package where code = p_code'$$);
select pg_temp.sudo($$create function pg_temp.term(p_code text) returns uuid language sql stable security definer as 'select id from app.payment_term where code = p_code and version = 1'$$);
select pg_temp.sudo($$create function pg_temp.oid(p_phone text) returns uuid language sql stable security definer as 'select o.id from app.opportunity o join app.parent p on p.id = o.parent_id where p.phone = p_phone'$$);
select pg_temp.sudo($$create function pg_temp.lid(p_phone text) returns uuid language sql stable security definer as 'select id from app.lead where parent_phone = p_phone order by code limit 1'$$);
select pg_temp.sudo($$create function pg_temp.ps(p_phone text) returns uuid language sql stable security definer as
  'select ps.id from app.prospect_student ps where ps.opportunity_id = pg_temp.oid(p_phone) and ps.position = 1'$$);
select pg_temp.sudo($$grant execute on function pg_temp.pkg(text), pg_temp.term(text), pg_temp.oid(text), pg_temp.lid(text), pg_temp.ps(text) to public$$);
-- Lập đơn Toán 10 giờ từ cơ hội, trình (sales1), duyệt (bm1).
create function pg_temp.mkorder(p_phone text) returns void language plpgsql as $$
declare v jsonb;
begin
  v := app.create_order_from_opportunity(pg_temp.oid(p_phone), jsonb_build_array(jsonb_build_object('kind', 'ENROL', 'prospect_student_id', pg_temp.ps(p_phone),
         'package_id', pg_temp.pkg('LC-TOAN-K09'), 'delivery_mode_code', 'OFF', 'quantity', 10, 'discounts', '[]'::jsonb)));
  perform app.save_order((v ->> 'id')::uuid, null, pg_temp.term('COC_VA_CHIA_DOT'));
  perform app.submit_order((v ->> 'id')::uuid);
  perform pg_temp.claims(pg_temp.uid('bm1'), 'aal1');
  perform app.approve_order((v ->> 'id')::uuid);
  perform pg_temp.claims(pg_temp.uid('sales1'), 'aal1');
end $$;
grant execute on all functions in schema pg_temp to public;
set local role authenticated;
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');
select app.set_manager(pg_temp.uid('sales1'), pg_temp.uid('bm1'));
select pg_temp.claims(pg_temp.uid('sales1'), 'aal1');
select app.create_lead(pg_temp.lead_data('09001119' || n, 'Em Toán ' || n)) from unnest(array['01', '02', '03', '04']) n;
select pg_temp.sudo($$update app.lead set stage_code = 'C4', substage_code = 'C4C' where stage_code = 'C1' and parent_phone like '09001119%'$$);
select app.create_opportunity(pg_temp.lid('09001119' || n)) from unnest(array['01', '02', '03', '04']) n;
-- Ba cơ hội lên L8 rồi có đơn Đã duyệt; một cơ hội ở L4.
select pg_temp.sudo($$update app.opportunity set stage_code = 'L8', substage_code = 'L8A'
  where id in (pg_temp.oid('0900111901'), pg_temp.oid('0900111902'), pg_temp.oid('0900111903'))$$);
select pg_temp.sudo($$update app.opportunity set stage_code = 'L4', substage_code = 'L4B' where id = pg_temp.oid('0900111904')$$);
select pg_temp.mkorder('09001119' || n) from unnest(array['01', '02', '03']) n;
reset role;
select ok((select count(*) from app.sales_order so join app.opportunity o on o.id = so.opportunity_id join app.parent p on p.id = o.parent_id
            where so.status_code = 'DA_DUYET' and p.phone like '09001119%') = 3, '1119 dữ liệu: dựng được 3 đơn Toán Đã duyệt bằng hàm nghiệp vụ');

-- ===== Dữ liệu ranh giới: 0 giờ VN ngày 1 tháng này và 1 micro giây trước đó (cuối tháng trước) =====
create temp table mo as select date_trunc('month', (now() at time zone 'Asia/Ho_Chi_Minh'))::date as m0;
create function pg_temp.m0() returns date language sql stable as $$ select m0 from mo $$;
create function pg_temp.bien(p_k integer) returns timestamptz language sql stable as $$
  select (pg_temp.m0()::timestamp at time zone 'Asia/Ho_Chi_Minh') - case when p_k = 0 then interval '0' else interval '1 microsecond' end $$;
-- Hai đơn Đã duyệt: duyệt đúng 0 giờ đầu tháng, và ngay trước đó.
alter table app.sales_order disable trigger user; -- như bài 917: chỉ lùi ngày duyệt của đơn giả, trong giao dịch rollback
update app.sales_order so set approved_at = pg_temp.bien(x.k)
  from (select id, (row_number() over (order by code) - 1)::int % 2 as k from app.sales_order where status_code = 'DA_DUYET' order by code limit 2) x
 where so.id = x.id;
alter table app.sales_order enable trigger user;
-- Hai cơ hội: tạo và lên L8D ở hai phía ranh giới.
update app.opportunity o set created_at = pg_temp.bien(x.k)
  from (select id, (row_number() over (order by code) - 1)::int % 2 as k from app.opportunity where record_status = 'DANG_DUNG' order by code limit 2) x
 where o.id = x.id;
insert into app.opportunity_stage_history (opportunity_id, branch_id, from_stage, to_stage, from_substage, to_substage, changed_at, source)
select o.id, o.branch_id, o.stage_code, 'L8', o.substage_code, 'L8D', pg_temp.bien(((row_number() over (order by o.code)) % 2)::int), 'DOI'
  from (select * from app.opportunity where record_status = 'DANG_DUNG' order by code limit 2) o;
select is((select count(*) from app.sales_order where status_code = 'DA_DUYET' and approved_at in (pg_temp.bien(0), pg_temp.bien(1))), 2::bigint,
          '1119 dữ liệu: có đơn Đã duyệt ở hai phía 0 giờ VN đầu tháng');
select diag(format('1119: %s đơn Đã duyệt trong dữ liệu thử', (select count(*) from app.sales_order where status_code = 'DA_DUYET')));
select is((select count(*) from app.opportunity_stage_history where to_substage = 'L8D' and changed_at in (pg_temp.bien(0), pg_temp.bien(1))), 2::bigint,
          '1119 dữ liệu: có cơ hội lên L8D ở hai phía 0 giờ VN đầu tháng');
select diag(format('1119: %s cơ hội đang dùng trong dữ liệu thử', (select count(*) from app.opportunity where record_status = 'DANG_DUNG')));

-- ===== Ma trận lời gọi =====
create temp table ky (k text, f date, t date);
insert into ky
select 'thang', m0, (m0 + interval '1 month - 1 day')::date from mo union all
select 'thang-truoc', (m0 - interval '1 month')::date, m0 - 1 from mo union all
select 'ngay-dau-thang', m0, m0 from mo union all
select 'ngay-cuoi-thang-truoc', m0 - 1, m0 - 1 from mo union all
select 'tuan', date_trunc('week', m0)::date, date_trunc('week', m0)::date + 6 from mo union all
select 'tuy-chon-qua-cuoi-thang', m0 - 6, m0 + 5 from mo;
create temp table pv (tier text, branch uuid, label text);
insert into pv select 'T1', null, 'T1';
insert into pv select 'T2', b.id, 'T2 ' || b.code from app.branch b
 -- CS1 (có dữ liệu giả, Trưởng cơ sở thuộc CS1), CS2 (ngoài phạm vi Trưởng cơ sở: so cả mã lỗi), và cơ sở khác nhiều cơ hội nhất nếu có.
 where b.code in ('CS1', 'CS2')
    or b.id = (select o.branch_id from app.opportunity o join app.branch x on x.id = o.branch_id where x.code not in ('CS1', 'CS2')
                group by 1 order by count(*) desc limit 1);
create temp table calls (id serial, label text, q text);
insert into calls (label, q)
select format('%s %s %s %s%s', p.label, s, k.k, c, case when sk then ' bỏ nạp' else '' end),
       format('select app.report_business(%L, %L, %L::date, %L::date, %L::uuid, %L, %L)::text', p.tier, s, k.f, k.t, p.branch, c, sk)
  from pv p cross join ky k cross join unnest(array['KET_QUA', 'TUYEN_SINH', 'TAI_TUC', 'LOP']) s
  cross join unnest(array['prev', 'yoy']) c cross join unnest(array[false, true]) sk
 where not sk or s = 'TUYEN_SINH';
insert into calls (label, q)
select format('cohort %s %s %s', p.label, t, g), format('select app.report_cohort(%L, %L, %L, %L::uuid)::text', p.tier, t, g, p.branch)
  from pv p cross join unnest(array['CHOT', 'DA_TEST', 'HEN_TEST']) t cross join unnest(array['NGAY', 'TUAN', 'THANG']) g;
insert into calls (label, q)
select format('sales_breakdown %s %s %s', p.label, k.k, c),
       format('select app.report_sales_breakdown(%L, %L::date, %L::date, %L::uuid, %L)::text', p.tier, k.f, k.t, p.branch, c)
  from pv p cross join ky k cross join unnest(array['prev', 'yoy']) c;
insert into calls (label, q)
select format('staff_compare %s %s', p.label, k.k), format('select app.report_staff_compare(%L, %L::date, %L::date, %L::uuid)::text', p.tier, k.f, k.t, p.branch)
  from pv p cross join ky k;
create temp table kq (phase text, who text, id int, v text, primary key (phase, who, id));
-- CI 26/12: mảng theo cơ sở (by_branch) gom không sắp xếp nên thứ tự có thể đổi giữa hai lần chạy (giao diện ghép theo branch_id).
-- So sau khi sắp mảng mà mọi phần tử là đối tượng có branch_id theo branch_id; mọi con số, mọi khoá khác so nguyên.
create function pg_temp.chuan(j jsonb) returns jsonb language plpgsql immutable as $$
declare r jsonb;
begin
  if jsonb_typeof(j) = 'object' then
    select coalesce(jsonb_object_agg(k, pg_temp.chuan(v)), '{}'::jsonb) into r from jsonb_each(j) as e(k, v);
    return r;
  elsif jsonb_typeof(j) = 'array' then
    if jsonb_array_length(j) > 0 and not exists (select from jsonb_array_elements(j) x where jsonb_typeof(x) <> 'object' or not x ? 'branch_id') then
      select jsonb_agg(pg_temp.chuan(x) order by x ->> 'branch_id', x::text) into r from jsonb_array_elements(j) x;
    else
      select coalesce(jsonb_agg(pg_temp.chuan(x) order by n), '[]'::jsonb) into r from jsonb_array_elements(j) with ordinality as t(x, n);
    end if;
    return r;
  end if;
  return j;
end $$;
grant all on calls, kq, ky, pv, mo to public;
create function pg_temp.chay(p_phase text, p_who text) returns void language plpgsql as $$
declare r record; v text;
begin
  for r in select * from calls order by id loop
    begin
      execute r.q into v;
      v := pg_temp.chuan(v::jsonb)::text;
    exception when others then
      v := 'LỖI ' || coalesce(nullif(pg_temp.err(r.q), ''), sqlstate);
    end;
    insert into kq values (p_phase, p_who, r.id, v);
  end loop;
end $$;
grant execute on all functions in schema pg_temp to public;

create function pg_temp.chay_hai_vai(p_phase text) returns void language plpgsql as $$
begin
  perform pg_temp.claims(pg_temp.uid('admin'), 'aal2');
  set local role authenticated; perform pg_temp.chay(p_phase, 'Admin'); reset role;
  perform pg_temp.claims(pg_temp.uid('bm1'), 'aal1');
  set local role authenticated; perform pg_temp.chay(p_phase, 'Trưởng cơ sở CS1'); reset role;
end $$;

-- Thân mới (1119).
select pg_temp.chay_hai_vai('moi');

-- Đảo bản vá trong giao dịch để có thân cũ (bản trước 1119), rồi chạy lại đúng các lời gọi.
create function pg_temp.dao(p_fn regprocedure, p_pairs text[]) returns void language plpgsql as $$
declare v_def text := pg_get_functiondef(p_fn); v_old text := v_def; i int;
begin
  for i in 1 .. array_length(p_pairs, 1) by 2 loop v_def := replace(v_def, p_pairs[i], p_pairs[i + 1]); end loop;
  if v_def = v_old then raise exception 'Bài 1119: không đảo được %', p_fn; end if;
  execute v_def;
end $$;
select pg_temp.dao('app.bckd_cohort_rows(uuid[],text,text,date,integer,integer,date)'::regprocedure, array['  opp as materialized (', '  opp as (']);
select pg_temp.dao(f, array['(select app.bckd_ts(p_from))', 'app.bckd_ts(p_from)', '(select app.bckd_ts(p_to + 1))', 'app.bckd_ts(p_to + 1)'])
  from unnest(array['app.bckd_cohort(date,date,uuid[],boolean)', 'app.bckd_cohort_reach(date,date,uuid[],text)', 'app.bckd_orders(date,date,uuid[])',
                    'app.bckd_sale_staff_test(date,date,uuid[])', 'app.bckd_tested(date,date,uuid[])', 'app.bckd_kq_raw(date,date,uuid[])']::regprocedure[]) f;
select pg_temp.dao('app.bckd_kq_raw(date,date,uuid[])'::regprocedure, array[
  $n$  from (select h.opportunity_id, min(h.changed_at) as at from app.opportunity_stage_history h -- Mig 1119: gom một lần
                      where h.to_substage = 'L8D' group by h.opportunity_id) f
               join app.opportunity o2 on o2.id = f.opportunity_id
              where o2.branch_id = any (p_branches) and o2.record_status = 'DANG_DUNG' and not o2.is_demo
                and f.at >= app.bckd_ts(p_from) and f.at < app.bckd_ts(p_to + 1)$n$,
  $o$  from app.opportunity o2
              where o2.branch_id = any (p_branches) and o2.record_status = 'DANG_DUNG' and not o2.is_demo
                and (select min(h.changed_at) from app.opportunity_stage_history h
                      where h.opportunity_id = o2.id and h.to_substage = 'L8D') >= app.bckd_ts(p_from)
                and (select min(h.changed_at) from app.opportunity_stage_history h
                      where h.opportunity_id = o2.id and h.to_substage = 'L8D') < app.bckd_ts(p_to + 1)$o$]);
select ok(pg_get_functiondef('app.bckd_kq_raw(date,date,uuid[])'::regprocedure) not like '%Mig 1119%', '1119: đảo được thân cũ của bckd_kq_raw');
select pg_temp.chay_hai_vai('cu');

-- Soát chéo Code B 10:44: hai pha đủ số dòng như nhau (thiếu dòng ở pha cũ thì phép nối bên dưới không bắt được).
select is((select count(*) from kq where phase = 'cu'), (select count(*) from kq where phase = 'moi'), '1119: pha cũ và pha mới cùng số lời gọi');
select is((select count(*) from kq where phase = 'moi'), 2 * (select count(*) from calls), '1119: mỗi vai chạy đủ mọi lời gọi');
-- So từng lời gọi: cùng kết quả (cả khi cùng bị chặn, cùng mã lỗi).
select is(m.v, c.v, format('1119 giữ số: %s · %s', m.who, l.label))
  from kq m join kq c on c.phase = 'cu' and c.who = m.who and c.id = m.id join calls l on l.id = m.id
 where m.phase = 'moi' order by m.who, m.id;
-- Soát chéo Code B 11:52: đếm thật lời gọi có giá trị chỉ số là số khác 0 (bản cũ dùng chữ số bất kỳ nên luôn qua).
create temp table co_so as
select count(*) as n from kq
 where phase = 'moi' and v not like 'LỖI%'
   and jsonb_path_exists(v::jsonb, '$.metrics.*.value ? (@.type() == "number" && @ != 0)');
select diag(format('1119: %s lời gọi có chỉ số khác 0 (0 nghĩa là dữ liệu thử rỗng, phép so chỉ có nghĩa trên DB có dữ liệu)', (select n from co_so)));
select ok((select n from co_so) > 0, '1119: có lời gọi trả chỉ số khác 0 (bài so không rỗng, bắt buộc cả trên CI)');

select is((select count(*) from kq where phase = 'moi' and who = 'Admin' and v like 'LỖI%'), 0::bigint,
          '1119: vai Admin chạy được mọi lời gọi (so thật, không phải so hai lỗi)');
select ok((select count(*) from kq where phase = 'moi' and who <> 'Admin' and v like 'LỖI%') > 0,
          '1119: có lời gọi Trưởng cơ sở ngoài phạm vi (so cả mã lỗi)');
select diag(format('1119: %s lời gọi mỗi vai; Trưởng cơ sở bị chặn %s lời gọi (ngoài phạm vi), vẫn so mã lỗi',
                   (select count(*) from calls), (select count(*) from kq where phase = 'moi' and who <> 'Admin' and v like 'LỖI%')));

-- ===== app.get_settings_numeric =====
select pg_temp.claims(pg_temp.uid('bm1'), 'aal1');
set local role authenticated;
select is(app.get_settings_numeric(array['bc_min_sample', 'bc_dropout_bad_pct']) -> 'bc_min_sample',
          to_jsonb(app.get_setting_numeric('bc_min_sample')), '1119: get_settings_numeric trả đúng giá trị chung như get_setting_numeric');
select is(app.get_settings_numeric(array['bc_min_sample', 'bc_dropout_bad_pct']) -> 'bc_dropout_bad_pct',
          to_jsonb(app.get_setting_numeric('bc_dropout_bad_pct')), '1119: get_settings_numeric đọc cả khoá kiểu NUMERIC');
select is(pg_temp.err($$select app.get_settings_numeric(array['bc_min_sample', 'default_password'])$$), 'HMT_KHONG_CO_QUYEN',
          '1119 chặn: khoá ngoài báo cáo (mật khẩu mặc định) không đọc được');
select is(pg_temp.err($$select app.get_settings_numeric(array['class_self_approval_allowed'])$$), 'HMT_KHONG_CO_QUYEN',
          '1119 chặn: khoá nghiệp vụ khác không đọc được');
select is(pg_temp.err($$select app.get_settings_numeric(array['bc_excluded_branches'])$$), 'HMT_KHONG_CO_QUYEN',
          '1119 chặn: khoá báo cáo kiểu chữ không đọc qua hàm số');
select is(app.get_settings_numeric(array[]::text[]), '{}'::jsonb, '1119: danh sách rỗng trả {}');
select is(pg_temp.err($$select app.get_settings_numeric(array['bc_min_sample', null])$$), 'HMT_KHONG_CO_QUYEN',
          '1119 chặn: phần tử rỗng trong danh sách khoá (soát chéo Code B 10:44)');
reset role;
select is(has_function_privilege('anon', 'app.get_settings_numeric(text[])', 'execute'), false, '1119 chặn: anon không gọi được');

select * from finish();
rollback;
