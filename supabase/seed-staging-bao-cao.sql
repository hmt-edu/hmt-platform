-- Dữ liệu GIẢ cho Báo cáo Kinh doanh 12 tháng, CHỈ cơ sở thử nghiệm CS9 trên hmt-staging (Chat giao 23:14 21/12/2026; thay phần dữ liệu giả CS5 của 13.4,
-- vì CS5 staging sắp nhận dữ liệu THẬT HMT5). Để Tester, Ra soát soi mọi biểu đồ và dòng «Chậm nhịp» ở CS9 mà không cần dữ liệu thật.
-- Trải 12 tháng kết thúc ở tháng hiện tại (tháng 12/2026 thì đúng 01–12/2026):
--   (1) mục tiêu tháng (app.sales_target) HS mới, DS mới, DS tái tục của sale.cs9 cho 12 tháng; tháng đã có mục tiêu (Tester nhập tay) thì giữ nguyên;
--   (2) mỗi tháng 10–15 lead, cơ hội giả (ba nguồn) đi đủ đường chuẩn L2…L8: có phiếu test Hoàn thành / Đã huỷ, lịch sử giai đoạn đúng ngày,
--       cơ hội L8 có đơn Đã duyệt (ngày duyệt trong tháng), một phần ở L8D «chốt ngoài hệ thống»;
--   (3) mỗi tháng 3 phiếu tái tục đã đóng của học sinh đang học CS9: 2 tái tục (L8, có đơn tái tục Đã duyệt), 1 không tái tục (L5, lý do).
-- Tạo bằng HÀM NGHIỆP VỤ với claims giả (sale.cs9 lập, truongcs.cs9 duyệt: đúng luật, cấp mã, nhật ký); chỉ NGÀY được lùi về quá khứ bằng câu sửa trực tiếp:
--   lead, cơ hội: app.import_created_at lúc tạo (mig 909); lịch sử giai đoạn: tắt trigger opportunity_stage_history trong giao dịch, tự ghi dòng có ngày;
--   phiếu test, đơn, phiếu tái tục: sửa cột ngày (scheduled_at, completed_at, cancelled_at, approved_at, closed_at, expected_end_date).
-- Tên ghép giả «(giả)», SĐT 0997xxxxxx giả. KHÔNG DỮ LIỆU THẬT.
-- Cần: CS9 (seed-staging-co-so-thu.sql), gói LC-TOAN-K09 (seed.sql), tài khoản .cs9 (seed-users), học sinh đang học CS9 (seed-staging.sql).
-- Chạy lại KHÔNG nhân đôi: đã có lead giả 0997… ở CS9 thì bỏ qua. Chạy local: npm run db:seed-bao-cao (sau db:seed-staging).
-- Chốt chặn môi trường như seed-staging.sql: chỉ khi DB có khoá STAGING, hoặc lệnh truyền -v cho_phep_local=1. Bản chạy thật không có cả hai: dừng, không ghi gì.
\set ON_ERROR_STOP on
\if :{?cho_phep_local}
\else
select not exists (select from app.deployment_env where env_code = 'STAGING') as not_staging \gset
\if :not_staging
\echo 'seed-staging-bao-cao: DB không có khoá môi trường STAGING, bỏ qua.'
\quit
\endif
\endif
select not exists (select from app.branch where code = 'CS9') as no_cs9 \gset
\if :no_cs9
\echo 'seed-staging-bao-cao: chưa có cơ sở CS9, bỏ qua.'
\quit
\endif
select exists (select from app.lead l join app.branch b on b.id = l.branch_id where b.code = 'CS9' and l.parent_phone like '0997%') as seeded \gset
\if :seeded
\echo 'seed-staging-bao-cao: CS9 đã có dữ liệu giả báo cáo, bỏ qua.'
\quit
\endif

begin;
do $$ begin
  if not exists (select from app.user_account where login_name in ('sale.cs9@thu.hoamatoan.invalid')) then
    raise exception 'Chưa có tài khoản giả .cs9: chạy npm run db:seed-users trước.';
  end if;
  if not exists (select from app.sales_package where code = 'LC-TOAN-K09') then
    raise exception 'Không có gói LC-TOAN-K09 (seed.sql).';
  end if;
end $$;

-- Đặt claims giả của một tài khoản seed (như seed-staging.sql).
create function pg_temp.claims(p_login text, p_aal text default 'aal1') returns void language plpgsql security definer as $$
declare v_id uuid; v_result jsonb;
begin
  select id into v_id from app.user_account where login_name = p_login || '@thu.hoamatoan.invalid';
  if v_id is null then raise exception 'Không có tài khoản giả %: chạy npm run db:seed-users trước.', p_login; end if;
  v_result := app.custom_access_token_hook(jsonb_build_object('user_id', v_id, 'claims', jsonb_build_object('sub', v_id, 'role', 'authenticated', 'aal', p_aal)));
  perform set_config('request.jwt.claims', (v_result -> 'claims')::text, true);
end $$;
grant execute on function pg_temp.claims(text, text) to public;
-- Mốc ngày: base + số ngày, không vượt quá một giờ trước hiện tại (tháng đang chạy).
create function pg_temp.at(p_base timestamptz, p_days integer) returns timestamptz language sql stable as $$
  select least(p_base + make_interval(days => p_days), now() - interval '1 hour') $$;
grant execute on function pg_temp.at(timestamptz, integer) to public;

-- 12 tháng kết thúc ở tháng hiện tại (giờ Việt Nam).
create temp table bc_month as
select k, (date_trunc('month', (now() at time zone 'Asia/Ho_Chi_Minh')::date) - make_interval(months => k))::date as m
  from generate_series(0, 11) k;
grant select on bc_month to public;

-- ===== 1. Mục tiêu tháng của sale.cs9 (Cấu hình › Mục tiêu tháng). Tháng đã có thì giữ (Tester có thể đã nhập tay). =====
insert into app.sales_target (target_month, branch_id, user_id, kind, value)
select bm.m, b.id, u.id, v.kind, v.value + (11 - bm.k) * v.step
  from bc_month bm
 cross join app.branch b
 cross join app.user_account u
 cross join (values ('HS_MOI', 3::bigint, 0::bigint),                  -- allow-number: mục tiêu giả HS mới mỗi tháng
                    ('DS_MOI', 40000000::bigint, 1000000::bigint),     -- allow-number: mục tiêu giả DS mới, tăng dần theo tháng
                    ('DS_TAI_TUC', 15000000::bigint, 500000::bigint))  -- allow-number: mục tiêu giả DS tái tục, tăng dần theo tháng
       as v (kind, value, step)
 where b.code = 'CS9' and u.login_name = 'sale.cs9@thu.hoamatoan.invalid'
on conflict (branch_id, target_month, user_id, kind) do nothing;

-- ===== 2. Lead, cơ hội, phiếu test, đơn mới theo tháng. =====
-- Kiểu cơ hội theo số thứ tự trong tháng (i mod 10): 0 L2 không liên lạc; 1 L3 không nhu cầu; 2 L4 tiềm năng; 3 L5 huỷ test; 4 L6 đã test;
-- 5 L7 tư vấn rồi cân nhắc học phí; 6–8 L8 có đơn Đã duyệt; 9 L8D chốt ngoài hệ thống. Lịch sử giai đoạn ghi tay (trigger tắt trong giao dịch).
create temp table bc_opp (m date, i int, opp_id uuid, ps_id uuid, created timestamptz, kind int, test_id uuid, order_id uuid);
grant all on bc_opp to public;
alter table app.opportunity disable trigger opportunity_stage_history;

do $$
declare
  r record; v_i int; v_n int; v_lead uuid; v_opp jsonb; v_ps uuid; v_created timestamptz; v_src text; v_ch text; v_seq int := 0;
begin
  perform pg_temp.claims('sale.cs9');
  for r in select * from bc_month order by m loop
    -- Tháng đang chạy: chỉ tạo tới hôm qua (không có ngày tương lai).
    v_n := case when r.k = 0 then least(10 + (r.k * 7) % 6, greatest(extract(day from now() at time zone 'Asia/Ho_Chi_Minh')::int - 1, 1))
                else 10 + (r.k * 7) % 6 end; -- allow-number: 10–15 cơ hội giả mỗi tháng
    for v_i in 1..v_n loop
      v_seq := v_seq + 1;
      v_created := pg_temp.at((r.m + ((v_i * 2) % 27))::timestamp at time zone 'Asia/Ho_Chi_Minh' + interval '9 hours', 0); -- allow-number: ngày trong tháng
      v_src := case v_i % 3 when 0 then 'REFERRAL' else 'FACEBOOK_ADS' end;
      v_ch := case v_i % 3 when 0 then 'REFERRAL_BY_CUSTOMER' when 1 then 'FACEBOOK_ADS_LEAD_FORM' else 'FACEBOOK_ADS_INBOX' end;
      perform set_config('app.import_created_at', v_created::text, true);
      set local role authenticated;
      v_lead := (app.create_lead(jsonb_build_object('parent_name', 'Phụ huynh báo cáo ' || v_seq || ' (giả)', 'parent_phone', '0997' || lpad((900000 + v_seq)::text, 6, '0'),
                 'student_name', 'Em báo cáo ' || v_seq || ' (giả)', 'student_birth_year', 2011 + v_seq % 4,
                 'source_type_code', 'MARKETING', 'source_code', v_src, 'channel_code', v_ch)) ->> 'id')::uuid;
      perform app.change_lead_stage(v_lead, 'C4', 'C4C');
      v_opp := app.create_opportunity(v_lead);
      reset role;
      perform set_config('app.import_created_at', '', true);
      select id into v_ps from app.prospect_student where opportunity_id = (v_opp ->> 'id')::uuid and position = 1;
      insert into bc_opp (m, i, opp_id, ps_id, created, kind) values (r.m, v_i, (v_opp ->> 'id')::uuid, v_ps, v_created, v_i % 10);
    end loop;
  end loop;
end $$;

-- Dòng TAO (trigger đã tắt nên tự ghi, đúng ngày tạo).
insert into app.opportunity_stage_history (opportunity_id, branch_id, from_stage, to_stage, from_substage, to_substage, changed_at, changed_by, source)
select o.id, o.branch_id, null, o.stage_code, null, o.substage_code, o.created_at, o.created_by, 'TAO'
  from bc_opp b join app.opportunity o on o.id = b.opp_id;

-- Phiếu test chỉ tạo được từ L5 (R-CRM): đưa cơ hội kiểu 3–9 lên L5A trước (trigger lịch sử tắt; lịch sử ghi tay ở dưới).
update app.opportunity o set stage_code = 'L5', substage_code = 'L5A' from bc_opp b where b.opp_id = o.id and b.kind >= 3;
-- Phiếu test cho kiểu 3–9 (giờ hẹn lùi về 4 ngày sau khi tạo); kiểu 3 huỷ, kiểu 4–9 Hoàn thành (điểm, trình độ). Chỉ sửa trạng thái và ngày bằng câu trực tiếp.
do $$
declare r record; v_t jsonb;
begin
  for r in select * from bc_opp where kind >= 3 order by created loop
    perform pg_temp.claims('sale.cs9');
    set local role authenticated;
    v_t := app.create_student_test(r.opp_id, jsonb_build_object('scheduled_at', now() + interval '1 day', 'subject_code', 'TOAN', 'grade_code', 'K09',
             'mode_code', 'OFFLINE', 'level_code', case when r.i % 2 = 0 then 'CO_BAN' else 'NANG_CAO' end));
    reset role;
    update bc_opp set test_id = (v_t ->> 'id')::uuid where opp_id = r.opp_id;
  end loop;
end $$;
-- Hàm tạo phiếu đòi giờ test ở tương lai: lùi giờ hẹn về 4 ngày sau ngày tạo cơ hội.
update app.student_test t set scheduled_at = pg_temp.at(b.created, 4) from bc_opp b where b.test_id = t.id;
update app.student_test t
   set status_code = 'CANCELLED', cancel_reason_code = case b.i % 2 when 0 then 'L5D' else 'L5H' end,
       cancelled_at = pg_temp.at(b.created, 3), cancel_note = 'Dữ liệu giả báo cáo'
  from bc_opp b where b.test_id = t.id and b.kind = 3;
update app.student_test t
   set status_code = 'COMPLETED', completed_at = pg_temp.at(b.created, 4), score = 5 + (b.i % 5), -- allow-number: điểm giả 5–9
       result_entered_at = pg_temp.at(b.created, 4)
  from bc_opp b where b.test_id = t.id and b.kind >= 4;

-- Lịch sử giai đoạn từ L4 tới giai đoạn cuối, mỗi bước một ngày (L4 +1, L5 +2, L6 +4, L7 +6, L8 +8 ngày sau khi tạo).
create temp table bc_step as
select b.opp_id, s.ord, s.stage, s.sub, pg_temp.at(b.created, s.days) as at
  from bc_opp b
 cross join lateral (values
   (1, case when b.kind = 0 then 'L2' when b.kind = 1 then 'L3' else 'L4' end,
       case when b.kind = 0 then 'L2B' when b.kind = 1 then 'L3E' else 'L4B' end, 1),
   (2, 'L5', case when b.kind = 3 then (case b.i % 2 when 0 then 'L5D' else 'L5H' end) else 'L5A' end, 2),
   (3, 'L6', case b.i % 5 when 0 then 'L6C' when 1 then 'L6D' when 2 then 'L6E' when 3 then 'L6F' else 'L6G' end, 4),
   (4, 'L7', case when b.kind = 5 then 'L7E' else 'L7B' end, 6),
   (5, 'L8', case when b.kind = 9 then 'L8D' else 'L8C' end, 8)) as s (ord, stage, sub, days)
 where s.ord = 1 and b.kind <= 2
    or s.ord <= 2 and b.kind = 3
    or s.ord <= 3 and b.kind = 4
    or s.ord <= 4 and b.kind = 5
    or b.kind >= 6;
grant select on bc_step to public;
insert into app.opportunity_stage_history (opportunity_id, branch_id, from_stage, to_stage, from_substage, to_substage, changed_at, changed_by, source)
select s.opp_id, o.branch_id,
       coalesce(lag(s.stage) over w, 'L1'), s.stage, lag(s.sub) over w, s.sub, s.at, o.created_by, 'DOI'
  from bc_step s join app.opportunity o on o.id = s.opp_id
window w as (partition by s.opp_id order by s.ord);
-- Giai đoạn cuối của cơ hội = bước cuối (trigger lịch sử vẫn tắt nên không sinh dòng giờ hiện tại).
-- L8D cần ngày chốt ngoài hệ thống (mig 850): lấy ngày của bước L8.
update app.opportunity o set stage_code = s.stage, substage_code = s.sub,
       external_order_closed_on = case when s.sub = 'L8D' then (s.at at time zone 'Asia/Ho_Chi_Minh')::date end
  from (select distinct on (opp_id) opp_id, stage, sub, at from bc_step order by opp_id, ord desc) s
 where s.opp_id = o.id;

-- Đơn mới cho kiểu 6–8: sale lập, trình; truongcs duyệt; ngày duyệt lùi về ngày L8. Số giờ khác nhau để doanh số không đều.
do $$
declare r record; v_ord jsonb; v_term uuid;
begin
  select id into v_term from app.payment_term where code = 'CHIA_3_DOT' and version = 1;
  for r in select * from bc_opp where kind between 6 and 8 order by created loop
    perform pg_temp.claims('sale.cs9');
    set local role authenticated;
    v_ord := app.create_order_from_opportunity(r.opp_id,
      jsonb_build_array(jsonb_build_object('kind', 'ENROL', 'prospect_student_id', r.ps_id,
        'package_id', (select id from app.sales_package where code = 'LC-TOAN-K09'), 'delivery_mode_code', 'OFF',
        'quantity', 12 + (r.i % 4) * 6, 'discounts', '[]'::jsonb)), -- allow-number: số giờ giả 12–30
      null, true);
    perform app.save_order((v_ord ->> 'id')::uuid, null, v_term);
    perform app.submit_order((v_ord ->> 'id')::uuid, false);
    reset role;
    perform pg_temp.claims('truongcs.cs9');
    set local role authenticated;
    perform app.approve_order((v_ord ->> 'id')::uuid, false);
    reset role;
    update bc_opp set order_id = (v_ord ->> 'id')::uuid where opp_id = r.opp_id;
  end loop;
end $$;
update app.sales_order so set approved_at = pg_temp.at(b.created, 8)
  from bc_opp b where b.order_id = so.id;
-- Duyệt đơn có thể đã đổi nhóm con cơ hội: đặt lại đúng L8C (trigger lịch sử vẫn tắt).
update app.opportunity o set stage_code = 'L8', substage_code = 'L8C' from bc_opp b where b.opp_id = o.id and b.kind between 6 and 8;
alter table app.opportunity enable trigger opportunity_stage_history;

-- ===== 3. Phiếu tái tục đã đóng theo tháng (học sinh đang học CS9 do seed-staging.sql tạo). =====
-- Mỗi tháng 3 phiếu: phiếu 1 tái tục; phiếu 2 tái tục trừ mỗi tháng thứ ba (tỉ lệ dao động 33–67%); phiếu 3 không tái tục (L5, nhóm con và lý do đổi theo tháng).
-- Có tái tục: L8, đơn tái tục Đã duyệt. Hạn hết giờ giữa tháng, đóng 2 ngày trước hạn.
create temp table bc_tk (m date, j int, ticket_id uuid, end_on date, closed timestamptz, won boolean);
grant all on bc_tk to public;
do $$
declare
  r record; v_j int; v_sc record; v_code text; v_id uuid; v_end date; v_closed timestamptz; v_ord jsonb; v_term uuid;
  v_pool uuid[]; v_cls uuid[]; v_idx int := 0; v_pkg uuid; v_won boolean;
begin
  select id into v_term from app.payment_term where code = 'CHIA_3_DOT' and version = 1;
  select array_agg(e.student_id order by e.code), array_agg(ec.class_id order by e.code) into v_pool, v_cls
    from app.enrollment e
    join app.enrollment_class ec on ec.enrollment_id = e.id and ec.end_date is null
    join app.class c on c.id = ec.class_id and not c.is_demo
    join app.branch b on b.id = e.branch_id
   where b.code = 'CS9' and e.status_code in ('DANG_HOC', 'DA_XEP_LOP');
  if coalesce(array_length(v_pool, 1), 0) = 0 then
    raise notice 'seed-staging-bao-cao: CS9 chưa có học sinh đang học (seed-staging.sql), bỏ qua phiếu tái tục.';
    return;
  end if;
  for r in select * from bc_month order by m loop
    for v_j in 1..3 loop
      v_idx := v_idx + 1;
      v_end := r.m + 14 + v_j; -- allow-number: hạn hết giờ giả giữa tháng
      v_closed := pg_temp.at((v_end - 2)::timestamp at time zone 'Asia/Ho_Chi_Minh' + interval '10 hours', 0);
      -- Tháng đang chạy: phiếu chưa tới ngày đóng thì bỏ (không có ngày tương lai).
      continue when v_closed < (v_end - 2)::timestamp at time zone 'Asia/Ho_Chi_Minh';
      v_won := v_j = 1 or (v_j = 2 and r.k % 3 <> 0);
      select s.id, s.parent_id into v_sc from app.student s where s.id = v_pool[1 + (v_idx - 1) % array_length(v_pool, 1)];
      v_code := app.issue_upsale_code();
      insert into app.upsale_ticket (code, branch_id, student_id, parent_id, class_id, stage_code, substage_code, owner_id, origin_code,
                                     lost_reason_code, lost_note, hours_left, expected_end_date, closed_at)
      values (v_code, (select id from app.branch where code = 'CS9'), v_sc.id, v_sc.parent_id, v_cls[1 + (v_idx - 1) % array_length(v_cls, 1)],
              case when v_won then 'L8' else 'L5' end,
              case when v_won then 'L8C' else (array['L5A', 'L5B', 'L5C', 'L5D'])[1 + (r.k + v_j) % 4] end,
              (select id from app.user_account where login_name = 'sale.cs9@thu.hoamatoan.invalid'), 'HE_THONG',
              case when not v_won then (array['HOC_PHI', 'LICH_HOC', 'CHUYEN_NHA', 'HOC_NOI_KHAC'])[1 + (r.k + v_j) % 4] end,
              case when not v_won then 'Dữ liệu giả báo cáo' end, 0, v_end, v_closed)
      returning id into v_id;
      insert into bc_tk values (r.m, v_j, v_id, v_end, v_closed, v_won);
      if v_won then
        perform pg_temp.claims('sale.cs9');
        set local role authenticated;
        -- Gói đúng môn, khối của lớp (R-GD-08), gói lẻ đầu tiên theo mã.
        select p.id into v_pkg from app.sales_package p join app.class c on c.id = v_cls[1 + (v_idx - 1) % array_length(v_cls, 1)]
         where p.is_active and p.subject_code = c.subject_code and p.grade_from_code = c.grade_code and p.grade_to_code is null
         order by p.code limit 1;
        v_ord := app.create_order_from_upsale_ticket(v_id, jsonb_build_array(jsonb_build_object('kind', 'ENROL',
                   'package_id', v_pkg, 'delivery_mode_code', 'OFF',
                   'quantity', 18 + (v_idx % 3) * 6, 'discounts', '[]'::jsonb)), v_term); -- allow-number: số giờ tái tục giả 18–30
        perform app.save_order((v_ord ->> 'id')::uuid, null, v_term);
        perform app.submit_order((v_ord ->> 'id')::uuid, false);
        reset role;
        perform pg_temp.claims('truongcs.cs9');
        set local role authenticated;
        perform app.approve_order((v_ord ->> 'id')::uuid, false);
        reset role;
        update app.sales_order set approved_at = v_closed where id = (v_ord ->> 'id')::uuid;
      end if;
    end loop;
  end loop;
end $$;

-- Đếm để đọc log deploy.
select to_char(b.m, 'YYYY-MM') as thang, count(*) as co_hoi, count(b.order_id) as don_moi,
       count(*) filter (where b.kind >= 4) as da_test, (select count(*) from bc_tk t where t.m = b.m) as phieu_tai_tuc
  from bc_opp b group by b.m order by b.m;
commit;
