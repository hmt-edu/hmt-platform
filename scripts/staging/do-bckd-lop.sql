-- ĐO TỪNG HÀM CON của Báo cáo KD Tầng 1, phần Lớp (Chat 09:16 23/12, bước B1 trước mig 1023).
-- Tổng quan phần Lớp mất khoảng 1,1 giây lúc staging vắng. Đọc code thấy các hàm nặng bị gọi lặp
-- (bckd_e_active 12 ngày cuối tháng, bckd_e_attend 12 tuần, bckd_e_rates_out, bckd_e_fill). Bước này đo
-- từng hàm con để biết bỏ lặp thì được bao nhiêu, trước khi viết mig 1023.
-- Chạy bởi .github/workflows/kiem-staging.yml (ô «buoc» = do-bckd-lop). Mọi câu trong MỘT giao dịch kết thúc bằng ROLLBACK:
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
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', 'do-bckd-lop@kiem-staging.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả đo báo cáo lớp', 'do-bckd-lop@kiem-staging.invalid', (select id from app.branch where code = 'CS1'), false from u;
insert into app.user_role (user_id, role_code) select id, 'ADMIN' from u;
select pg_temp.claims((select id from u));

-- Kỳ như màn gửi ở Tổng quan: tháng 12 (tới hôm nay theo giờ VN), tháng 11, cả năm.
create temp table k (ky text, d0 date, d1 date);
insert into k values
  ('T12', date '2026-12-01', (now() at time zone 'Asia/Ho_Chi_Minh')::date),
  ('T11', date '2026-11-01', date '2026-11-30'),
  ('NAM', date '2026-01-01', (now() at time zone 'Asia/Ho_Chi_Minh')::date);
create temp table kq (lan int, ky text, ham text, ms numeric);

\echo === 1. ms từng hàm con của report_business('T1','LOP'). Lần 1 nguội, lần 2 ấm. Chỉ in thời gian.
-- Hàm con bị thu quyền với authenticated: đo bằng vai đang kết nối (chủ hàm), cùng đầu vào như report_business truyền.
do $$
declare
  r record;
  t0 timestamptz;
  v jsonb;
  n bigint;
  b uuid[];
  cf date;
  ct date;
  today date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
  ds date[];
  w0 date;
begin
  b := app.bckd_scope('T1', null);
  for lan in 1..2 loop
    for r in select * from k order by k.ky loop
      select x.cmp_from, x.cmp_to into cf, ct from app.bckd_compare_range(r.d0, r.d1, 'prev') x;
      ds := array(select least((m.m + interval '1 month - 1 day')::date, today) from app.bckd_e_months(r.d1, 12) m);
      w0 := (date_trunc('week', r.d1) - interval '11 weeks')::date;

      t0 := clock_timestamp(); v := app.report_business('T1', 'LOP', r.d0, r.d1, null, 'prev', false);
      insert into kq values (lan, r.ky, '0 report_business T1 LOP (cả phần)', round(extract(epoch from clock_timestamp() - t0)::numeric * 1000, 1));

      -- Các phần report_business gọi, theo thứ tự.
      t0 := clock_timestamp(); v := app.bckd_e_m13('T1', r.d0, r.d1, cf, ct, b);
      insert into kq values (lan, r.ky, '1 m13 đang học', round(extract(epoch from clock_timestamp() - t0)::numeric * 1000, 1));
      t0 := clock_timestamp(); v := app.bckd_e_m14('T1', r.d0, r.d1, cf, ct, b);
      insert into kq values (lan, r.ky, '2 m14 tỉ lệ rời', round(extract(epoch from clock_timestamp() - t0)::numeric * 1000, 1));
      t0 := clock_timestamp(); v := app.bckd_e_m15('T1', r.d0, r.d1, cf, ct, b);
      insert into kq values (lan, r.ky, '3 m15 chuyên cần', round(extract(epoch from clock_timestamp() - t0)::numeric * 1000, 1));
      t0 := clock_timestamp(); v := app.bckd_e_m16('T1', r.d1, b);
      insert into kq values (lan, r.ky, '4 m16 lấp đầy', round(extract(epoch from clock_timestamp() - t0)::numeric * 1000, 1));
      t0 := clock_timestamp(); v := app.bckd_e_scale('T1', r.d1, b);
      insert into kq values (lan, r.ky, '5 quy mô lớp', round(extract(epoch from clock_timestamp() - t0)::numeric * 1000, 1));
      t0 := clock_timestamp(); v := app.bckd_t1_lop_series(r.d1, b);
      insert into kq values (lan, r.ky, '6 t1_lop_series (đường theo cơ sở)', round(extract(epoch from clock_timestamp() - t0)::numeric * 1000, 1));
      t0 := clock_timestamp(); v := app.bckd_t1_m17(b);
      insert into kq values (lan, r.ky, '7 t1_m17 lớp cần chú ý', round(extract(epoch from clock_timestamp() - t0)::numeric * 1000, 1));

      -- Hàm nặng bị gọi lặp: mỗi lần gọi tốn bao nhiêu.
      t0 := clock_timestamp(); select count(*) into n from app.bckd_e_active(b, ds);
      insert into kq values (lan, r.ky, '8 bckd_e_active 12 ngày cuối tháng', round(extract(epoch from clock_timestamp() - t0)::numeric * 1000, 1));
      t0 := clock_timestamp(); select count(*) into n from app.bckd_e_active(b, array[today]);
      insert into kq values (lan, r.ky, '9 bckd_e_active hôm nay', round(extract(epoch from clock_timestamp() - t0)::numeric * 1000, 1));
      t0 := clock_timestamp(); select count(*) into n from app.bckd_e_attend(b, w0, r.d1);
      insert into kq values (lan, r.ky, '10 bckd_e_attend 12 tuần', round(extract(epoch from clock_timestamp() - t0)::numeric * 1000, 1));
      t0 := clock_timestamp(); select count(*) into n from app.bckd_e_rates_out(b, r.d0, r.d1);
      insert into kq values (lan, r.ky, '11 bckd_e_rates_out kỳ này', round(extract(epoch from clock_timestamp() - t0)::numeric * 1000, 1));
      t0 := clock_timestamp(); select count(*) into n from app.bckd_e_fill(b, today);
      insert into kq values (lan, r.ky, '12 bckd_e_fill hôm nay', round(extract(epoch from clock_timestamp() - t0)::numeric * 1000, 1));
      t0 := clock_timestamp(); select count(*) into n from app.bckd_e_flow(b, r.d0, r.d1);
      insert into kq values (lan, r.ky, '13 bckd_e_flow kỳ này', round(extract(epoch from clock_timestamp() - t0)::numeric * 1000, 1));
      -- Mig 1023 (Chat 11:01 23/12): phiếu tái tục theo lớp mà M17 dùng (gọi upsale_class_renewed theo từng phiếu × lớp).
      t0 := clock_timestamp(); select count(*) into n from app.bckd_e_ticket_classes(b);
      insert into kq values (lan, r.ky, '14 bckd_e_ticket_classes', round(extract(epoch from clock_timestamp() - t0)::numeric * 1000, 1));
    end loop;
  end loop;
end $$;

select ky, ham,
       max(ms) filter (where lan = 1) as ms_lan1,
       max(ms) filter (where lan = 2) as ms_lan2
  from kq group by 1, 2 order by 1, (split_part(ham, ' ', 1))::int;

rollback;
