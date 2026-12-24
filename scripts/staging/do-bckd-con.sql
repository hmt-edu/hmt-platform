-- ĐO TỪNG HÀM CON Báo cáo KD Tầng 1, phần Kết quả và Tái tục (Chat 07:44 24/12: tìm chỗ tốn nhất kế tiếp sau mig 1070).
-- Chạy bởi .github/workflows/kiem-staging.yml (ô «buoc» = do-bckd-song-song, bước 1, trước khi đo song song). Một giao dịch, ROLLBACK.
-- Log Actions công khai: CHỈ in kỳ, tên hàm, số mili giây. Không in kết quả hàm.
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
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', 'do-bckd-con@kiem-staging.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả đo hàm con KQ TT', 'do-bckd-con@kiem-staging.invalid', (select id from app.branch where code = 'CS1'), false from u;
insert into app.user_role (user_id, role_code) select id, 'ADMIN' from u;
select pg_temp.claims((select id from u));

create temp table k (ky text, d0 date, d1 date);
insert into k values
  ('T12', date '2026-12-01', (now() at time zone 'Asia/Ho_Chi_Minh')::date),
  ('NAM', date '2026-01-01', (now() at time zone 'Asia/Ho_Chi_Minh')::date);
create temp table kq (lan int, ky text, ham text, ms numeric);

\echo === 1. Tuần tự: ms từng hàm con phần Kết quả, Tái tục (T1). Lần 1 nguội, lần 2 ấm.
do $$
declare
  r record;
  t0 timestamptz;
  v jsonb;
  b uuid[] := app.bckd_scope('T1', null);
  a uuid[] := app.bckd_report_branches();
  cf date;
  ct date;
begin
  for lan in 1..2 loop
    for r in select * from k order by k.ky loop
      select x.cmp_from, x.cmp_to into cf, ct from app.bckd_compare_range(r.d0, r.d1, 'prev') x;
      t0 := clock_timestamp(); v := app.report_business('T1', 'KET_QUA', r.d0, r.d1, null, 'prev', false);
      insert into kq values (lan, r.ky, '10 KQ report_business (cả phần)', round(extract(epoch from clock_timestamp() - t0)::numeric * 1000, 1));
      t0 := clock_timestamp(); v := app.bckd_section_ket_qua('T1', r.d0, r.d1, cf, ct, b, a);
      insert into kq values (lan, r.ky, '11 KQ section_ket_qua', round(extract(epoch from clock_timestamp() - t0)::numeric * 1000, 1));
      t0 := clock_timestamp(); v := app.bckd_t1_ket_qua(r.d0, r.d1, cf, ct, b);
      insert into kq values (lan, r.ky, '12 KQ t1_ket_qua (theo cơ sở)', round(extract(epoch from clock_timestamp() - t0)::numeric * 1000, 1));
      t0 := clock_timestamp(); v := app.report_business('T1', 'TAI_TUC', r.d0, r.d1, null, 'prev', false);
      insert into kq values (lan, r.ky, '20 TT report_business (cả phần)', round(extract(epoch from clock_timestamp() - t0)::numeric * 1000, 1));
      t0 := clock_timestamp(); v := app.bckd_e_m09('T1', r.d1, b);
      insert into kq values (lan, r.ky, '21 TT m09 phiếu đến lượt', round(extract(epoch from clock_timestamp() - t0)::numeric * 1000, 1));
      t0 := clock_timestamp(); v := app.bckd_e_m10('T1', r.d0, r.d1, cf, ct, b);
      insert into kq values (lan, r.ky, '22 TT m10 tỉ lệ tái tục', round(extract(epoch from clock_timestamp() - t0)::numeric * 1000, 1));
      t0 := clock_timestamp(); v := app.bckd_e_m11('T1', r.d0, r.d1, cf, ct, b);
      insert into kq values (lan, r.ky, '23 TT m11 doanh số mỗi phiếu', round(extract(epoch from clock_timestamp() - t0)::numeric * 1000, 1));
      t0 := clock_timestamp(); v := app.bckd_e_m12('T1', r.d1, b);
      insert into kq values (lan, r.ky, '24 TT m12 tiềm năng', round(extract(epoch from clock_timestamp() - t0)::numeric * 1000, 1));
      t0 := clock_timestamp(); v := app.bckd_t1_renew_series(r.d1, b);
      insert into kq values (lan, r.ky, '25 TT t1_renew_series (12 tháng theo cơ sở)', round(extract(epoch from clock_timestamp() - t0)::numeric * 1000, 1));
    end loop;
  end loop;
end $$;

select ky, ham,
       max(ms) filter (where lan = 1) as ms_lan1,
       max(ms) filter (where lan = 2) as ms_lan2
  from kq group by 1, 2 order by 1, (split_part(ham, ' ', 1))::int;

rollback;
