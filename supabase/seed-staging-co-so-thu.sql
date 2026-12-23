-- Cơ sở THỬ NGHIỆM CS9 CHỈ trên hmt-staging (16.3, Chat duyệt 21:14 21/12/2026): CS5 trên staging sắp nhận dữ liệu THẬT của HMT5,
-- nên mọi dữ liệu giả, tài khoản thử .cs9 và việc tải file thử trên staging dồn về CS9 «Thử nghiệm».
-- Chỉ deploy-staging.yml chạy file này (sau seed-staging-demo-flag.sql, trước seed.sql và seed-users), bằng STAGING_DB_URL.
-- Chốt chặn: không có dòng STAGING trong app.deployment_env (bản chạy thật, local, CI) thì không làm gì, trừ khi chạy tay ở local với
-- -v cho_phep_local=1 (để thử các file seed-staging-*.sql ở máy). Chạy lại không nhân đôi.
-- Thứ tự hiện đặt sau mọi cơ sở thật (sort_order lớn hơn cơ sở lớn nhất hiện có).
\set ON_ERROR_STOP on
\if :{?cho_phep_local}
\set cho_local true
\else
\set cho_local false
\endif
begin;
select set_config('hmt.migration', 'on', true);
insert into app.branch (code, name, sort_order, is_office, is_active)
select 'CS9', 'Thử nghiệm', coalesce(max(b.sort_order), 0) + 1, false, true
  from app.branch b
-- Câu gộp luôn trả một dòng kể cả khi bảng rỗng: chốt môi trường đặt ở HAVING để không phải staging (hay local cho phép) thì không chèn gì.
having (:cho_local or exists (select 1 from app.deployment_env e where e.env_code = 'STAGING'))
   and not exists (select 1 from app.branch where code = 'CS9')
on conflict (code) do nothing;
-- 5 phòng tạm như mọi cơ sở dạy học (mig 071): CS9-T1-01 … CS9-T3-01.
insert into app.room (branch_id, code, name, sort_order)
select b.id, b.code || '_' || r.suffix, b.code || '-' || replace(r.suffix, '_', '-'), r.sort_order
  from app.branch b
 cross join (values ('T1_01', 1), ('T1_02', 2), ('T2_01', 3), ('T2_02', 4), ('T3_01', 5)) as r (suffix, sort_order)
 where b.code = 'CS9'
on conflict (branch_id, code) do nothing;
commit;
