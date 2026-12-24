-- ĐO TỪNG HÀM CON của Báo cáo KD Tầng 1, phần Tuyển sinh (Chat 07:08 24/12, trước và sau mig 1070).
-- Tổng quan phần Tuyển sinh cả năm là lệnh chậm nhất của Báo cáo KD (run 51470608436: 1,4 giây ấm trong DB). Đọc code thấy nhóm cơ hội
-- (app.bckd_cohort) bị tính lại 6 lần trong một lệnh. Bước này đo từng hàm con, rồi nạp mig 1070 NGAY TRONG giao dịch (hoàn tác ở cuối),
-- đo lại và so mã băm kết quả trước, sau của từng lần gọi: kết quả phải y hệt.
-- Chạy bởi .github/workflows/kiem-staging.yml (ô «buoc» = do-bckd-ts). Mọi câu trong MỘT giao dịch kết thúc bằng ROLLBACK:
-- người dùng giả (miền .invalid) và bảng tạm không để lại gì. Không sửa dữ liệu nghiệp vụ.
-- Log Actions của repo công khai: CHỈ in kỳ, tên hàm, số mili giây. Không in kết quả hàm (không số tiền, không tên, không SĐT).
\pset pager off
\pset footer off

begin;
set local statement_timeout = '600s';

create function pg_temp.claims(p_user uuid) returns void language plpgsql security definer as $$
declare v_result jsonb;
begin
  v_result := app.custom_access_token_hook(jsonb_build_object('user_id', p_user,
                'claims', jsonb_build_object('sub', p_user, 'role', 'authenticated', 'aal', 'aal2')));
  perform set_config('request.jwt.claims', (v_result -> 'claims')::text, true);
end $$;

-- Người dùng giả vai Admin (phạm vi Toàn hệ thống), như tài khoản xem báo cáo thật.
create temp table u (id uuid primary key default gen_random_uuid());
insert into u default values;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', 'do-bckd-ts@kiem-staging.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả đo báo cáo tuyển sinh', 'do-bckd-ts@kiem-staging.invalid', (select id from app.branch where code = 'CS1'), false from u;
insert into app.user_role (user_id, role_code) select id, 'ADMIN' from u;
select pg_temp.claims((select id from u));


create temp table k (ky text, d0 date, d1 date);
insert into k values
  ('T12', date '2026-12-01', (now() at time zone 'Asia/Ho_Chi_Minh')::date),
  ('T11', date '2026-11-01', date '2026-11-30'),
  ('NAM', date '2026-01-01', (now() at time zone 'Asia/Ho_Chi_Minh')::date);
create temp table kq (dot text, lan int, ky text, ham text, ms numeric);
-- Mã băm kết quả từng lần gọi report_business (không in kết quả): so trước và sau mig 1070.
create temp table bam (dot text, goi text, h text);

-- Đo một đợt: «dot» = truoc | sau. Hàm con bị thu quyền với authenticated: đo bằng vai đang kết nối (chủ hàm), cùng đầu vào report_business.
create function pg_temp.do_dot(p_dot text) returns void language plpgsql as $$
declare
  r record;
  t0 timestamptz;
  v jsonb;
  n bigint;
  b uuid[] := app.bckd_scope('T1', null);
  cf date;
  ct date;
begin
  for lan in 1..2 loop
    for r in select * from k order by k.ky loop
      select x.cmp_from, x.cmp_to into cf, ct from app.bckd_compare_range(r.d0, r.d1, 'prev') x;
      t0 := clock_timestamp(); v := app.report_business('T1', 'TUYEN_SINH', r.d0, r.d1, null, 'prev', false);
      insert into kq values (p_dot, lan, r.ky, '0 report_business T1 TUYEN_SINH', round(extract(epoch from clock_timestamp() - t0)::numeric * 1000, 1));
      t0 := clock_timestamp(); v := app.bckd_section_tuyen_sinh('T1', r.d0, r.d1, cf, ct, b, b, false);
      insert into kq values (p_dot, lan, r.ky, '1 section_tuyen_sinh', round(extract(epoch from clock_timestamp() - t0)::numeric * 1000, 1));
      t0 := clock_timestamp(); v := app.bckd_t1_losses(r.d0, r.d1, b, false);
      insert into kq values (p_dot, lan, r.ky, '2 t1_losses', round(extract(epoch from clock_timestamp() - t0)::numeric * 1000, 1));
      t0 := clock_timestamp(); select count(*) into n from app.bckd_online_counts(r.d0, r.d1, b, false);
      insert into kq values (p_dot, lan, r.ky, '3 online_counts', round(extract(epoch from clock_timestamp() - t0)::numeric * 1000, 1));
      t0 := clock_timestamp(); select count(*) into n from app.bckd_cohort(r.d0, r.d1, b, false);
      insert into kq values (p_dot, lan, r.ky, '4 bckd_cohort kỳ này (một lần)', round(extract(epoch from clock_timestamp() - t0)::numeric * 1000, 1));
      t0 := clock_timestamp(); select count(*) into n from app.bckd_cohort(cf, ct, b, false);
      insert into kq values (p_dot, lan, r.ky, '5 bckd_cohort kỳ so (một lần)', round(extract(epoch from clock_timestamp() - t0)::numeric * 1000, 1));
      t0 := clock_timestamp(); select count(*) into n from app.bckd_losses(r.d0, r.d1, b, false);
      insert into kq values (p_dot, lan, r.ky, '6 bckd_losses kỳ này', round(extract(epoch from clock_timestamp() - t0)::numeric * 1000, 1));
      t0 := clock_timestamp(); select count(*) into n from app.bckd_tested(r.d0, r.d1, b);
      insert into kq values (p_dot, lan, r.ky, '7 bckd_tested kỳ này', round(extract(epoch from clock_timestamp() - t0)::numeric * 1000, 1));
      t0 := clock_timestamp(); select count(*) into n from app.bckd_hs_new(r.d0, r.d1, b);
      insert into kq values (p_dot, lan, r.ky, '8 bckd_hs_new kỳ này', round(extract(epoch from clock_timestamp() - t0)::numeric * 1000, 1));
    end loop;
  end loop;
  -- Mã băm: T1 cả ba kỳ; T2 bốn cơ sở; so kỳ trước và cùng kỳ năm trước; có và không bỏ dữ liệu nạp.
  for r in
    select t.tang, bb.code, bb.id as bid, k.ky, k.d0, k.d1, c.cmp, s.skip
      from (values ('T1'), ('T2')) t (tang)
      cross join k
      cross join (values ('prev'), ('yoy')) c (cmp)
      cross join (values (false), (true)) s (skip)
      join lateral (select 'TOAN' as code, null::uuid as id where t.tang = 'T1'
                    union all
                    select x.code, x.id from app.branch x where t.tang = 'T2' and x.code in ('CS1', 'CS2', 'CS4', 'CS5', 'CS9')) bb on true
  loop
    v := app.report_business(r.tang, 'TUYEN_SINH', r.d0, r.d1, r.bid, r.cmp, r.skip);
    -- Bỏ «as_of» khỏi so sánh không cần: cùng giao dịch, cùng ngày.
    insert into bam values (p_dot, concat_ws(' ', r.tang, r.code, r.ky, r.cmp, case when r.skip then 'bo_nap' end), md5(v::text));
  end loop;
end $$;

\echo === 1. Trước mig 1070: ms từng hàm con của report_business('T1','TUYEN_SINH'). Lần 1 nguội, lần 2 ấm. Chỉ in thời gian.
select pg_temp.do_dot('truoc');
select ky, ham,
       max(ms) filter (where lan = 1) as ms_lan1,
       max(ms) filter (where lan = 2) as ms_lan2
  from kq where dot = 'truoc' group by 1, 2 order by 1, (split_part(ham, ' ', 1))::int;

\if :{?mig}
\echo === 2. Nạp mig 1070 trong giao dịch này (hoàn tác ở cuối), đo lại.
\ir ../../supabase/migrations/20261224001070_bckd_tuyen_sinh_tinh_mot_lan.sql
select pg_temp.do_dot('sau');
select ky, ham,
       max(ms) filter (where dot = 'truoc' and lan = 2) as ms_truoc,
       max(ms) filter (where dot = 'sau' and lan = 2) as ms_sau
  from kq group by 1, 2 order by 1, (split_part(ham, ' ', 1))::int;
\echo === 3. Kết quả trước và sau có y hệt không (so mã băm từng lần gọi; chỉ in số lần gọi và số lần khác)
select count(*) as so_lan_goi, count(*) filter (where t.h is distinct from s.h) as so_lan_khac
  from bam t left join bam s on s.goi = t.goi and s.dot = 'sau' where t.dot = 'truoc';
select t.goi as lan_goi_khac from bam t join bam s on s.goi = t.goi and s.dot = 'sau' where t.dot = 'truoc' and t.h <> s.h order by 1;
\endif

rollback;
