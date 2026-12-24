-- MỘT tiến trình của bước đo song song Báo cáo KD Tầng 1 (Chat 07:44 24/12): kiem-staging.yml chạy BỐN tiến trình cùng lúc, mỗi
-- tiến trình một phần (biến psql «phan»), như trình duyệt gửi bốn lệnh song song khi mở Tổng quan. Mỗi vòng các tiến trình chờ tới cùng
-- mốc 10 giây rồi gọi, để bốn lệnh thật sự trùng nhau. Một giao dịch, ROLLBACK. Log chỉ in phần, kỳ, vòng, số mili giây.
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
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', 'do-bckd-ss-' || lower(:'phan') || '@kiem-staging.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả đo song song', 'do-bckd-ss-' || lower(:'phan') || '@kiem-staging.invalid', (select id from app.branch where code = 'CS1'), false from u;
insert into app.user_role (user_id, role_code) select id, 'ADMIN' from u;
select pg_temp.claims((select id from u));

create temp table kq (vong int, ky text, ms numeric);
create temp table k (ky text, d0 date, d1 date);
insert into k values
  ('T12', date '2026-12-01', (now() at time zone 'Asia/Ho_Chi_Minh')::date),
  ('NAM', date '2026-01-01', (now() at time zone 'Asia/Ho_Chi_Minh')::date);
select set_config('hmt.do_phan', :'phan', true);
do $$
declare
  r record;
  t0 timestamptz;
  v jsonb;
  p text := current_setting('hmt.do_phan');
begin
  for vong in 1..3 loop
    for r in select * from k order by k.ky desc loop
      -- Chờ tới mốc 10 giây kế tiếp: bốn tiến trình gọi cùng lúc.
      perform pg_sleep(10 - (extract(epoch from clock_timestamp())::numeric % 10));
      t0 := clock_timestamp();
      v := app.report_business('T1', p, r.d0, r.d1, null, 'prev', false);
      insert into kq values (vong, r.ky, round(extract(epoch from clock_timestamp() - t0)::numeric * 1000, 1));
    end loop;
  end loop;
end $$;
\echo === song song :phan
select :'phan' as phan, ky, vong, ms from kq order by ky, vong;
rollback;
