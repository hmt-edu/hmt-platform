-- ĐẾM ngày tạo bản ghi nạp trên staging, CHỈ ĐỌC (biên bản 16.1, Q-60, 21/12/2026). Chỉ có SELECT và \echo; không ghi gì.
-- Chạy bằng workflow `kiem-staging.yml` (tay). Chỉ in mã cơ sở, tháng và số đếm: không in tên, SĐT, mã bản ghi.
-- Ngày so theo giờ Việt Nam: Q-60 đặt created_at = legacy_created_at lúc 00:00 giờ VN.
\pset pager off

\echo === 1. Lead, cơ hội có legacy_created_at mà ngày tạo (giờ VN) khác ngày gốc, theo cơ sở (phải = 0)
select b.code as co_so,
       t.bang,
       count(*) filter (where t.legacy_created_at is not null) as co_ngay_goc,
       count(*) filter (where t.legacy_created_at is not null
                          and (t.created_at at time zone 'Asia/Ho_Chi_Minh')::date <> t.legacy_created_at) as lech
  from (select 'lead' as bang, branch_id, created_at, legacy_created_at from app.lead
        union all
        select 'opportunity', branch_id, created_at, legacy_created_at from app.opportunity) t
  join app.branch b on b.id = t.branch_id
 where b.code in ('CS1', 'CS2', 'CS4', 'CS5')
 group by b.code, t.bang
 order by b.code, t.bang;

\echo === 2. Cơ hội nạp hôm nay 21/12/2026 (imported_at, giờ VN) theo cơ sở và tháng ngày tạo (giờ VN)
select b.code as co_so, to_char(o.created_at at time zone 'Asia/Ho_Chi_Minh', 'YYYY-MM') as thang_tao, count(*) as so_co_hoi
  from app.opportunity o
  join app.branch b on b.id = o.branch_id
 where b.code in ('CS1', 'CS2', 'CS4', 'CS5')
   and (o.imported_at at time zone 'Asia/Ho_Chi_Minh')::date = date '2026-12-21'
 group by 1, 2
 order by 1, 2;
