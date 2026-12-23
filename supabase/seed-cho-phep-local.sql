-- Cửa cho máy local và CI (15/12/2026, chốt chặn môi trường của seed.sql): `supabase db reset` chạy file này NGAY TRƯỚC seed.sql
-- (config.toml, [db.seed] sql_paths), cùng một phiên, để seed.sql biết đang ở DB local dựng lại từ đầu.
-- Chỉ đặt một biến của phiên (không ghi bảng nào, hết phiên là mất). KHÔNG chạy file này ở thử nghiệm hay chạy thật:
-- hmt-staging có khoá STAGING (app.deployment_env) nên không cần; bản chạy thật không có seed nào (gói triển khai chặn mọi seed*.sql).
select set_config('hmt.cho_phep_seed_local', 'on', false);
