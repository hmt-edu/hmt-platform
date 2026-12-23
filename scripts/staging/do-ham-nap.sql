-- ĐO HÀM NẠP trên staging (Chat 06:28 23/12): nạp Lớp, Ghi danh, Cơ hội chậm dần khi số lớp tăng (hết giờ 57014 ở lô 25, lô 5).
-- Chạy bởi .github/workflows/kiem-staging.yml (ô «buoc» = do-ham-nap). CHỈ ĐỌC: một giao dịch read only, ROLLBACK.
-- Nguồn: pg_stat_statements (thống kê do Postgres tự gom từ các lượt nạp vừa chạy). Câu đã chuẩn hoá: hằng số thay bằng $n,
-- nên không có tên, SĐT, mã học sinh. Câu lồng trong hàm plpgsql chỉ có khi pg_stat_statements.track = all: bước 1 in giá trị đó.
-- Log Actions repo công khai: chỉ in số lần gọi, mili giây, số dòng, và 300 chữ đầu của câu SQL (mã nguồn hàm, không phải dữ liệu).
\pset pager off
\pset footer off
begin transaction read only;
set local statement_timeout = '60s';

\echo === 1. Cấu hình thống kê
select current_setting('pg_stat_statements.track', true) as track, current_setting('pg_stat_statements.max', true) as max_cau;

\echo === 2. Hàm nạp gọi từ ngoài (mỗi dòng nạp một lần gọi)
select calls, round(mean_exec_time::numeric, 1) as tb_ms, round(max_exec_time::numeric, 1) as max_ms,
       round(total_exec_time::numeric / 1000, 1) as tong_giay, left(regexp_replace(query, '\s+', ' ', 'g'), 160) as cau
  from extensions.pg_stat_statements
 where query ~* 'app\.(import_|import_rows|import_one)'
 order by total_exec_time desc
 limit 15;

\echo === 3. 30 câu tốn nhiều thời gian nhất (lồng trong hàm nếu track = all), bỏ câu của chính bước đo này
select calls, round(mean_exec_time::numeric, 2) as tb_ms, round(max_exec_time::numeric, 1) as max_ms,
       round(total_exec_time::numeric / 1000, 1) as tong_giay, rows,
       shared_blks_read + shared_blks_hit as khoi_doc,
       coalesce('rpc ' || substring(query from '"app"\."([a-z_0-9]+)"\('), left(regexp_replace(query, '\s+', ' ', 'g'), 300)) as cau
  from extensions.pg_stat_statements
 where query !~* 'pg_stat_statements'
 order by total_exec_time desc
 limit 30;

\echo === 4. Câu đọc nhiều khối nhất trên mỗi lần gọi (dấu hiệu quét cả bảng), từ 50 lần gọi trở lên
select calls, round((shared_blks_read + shared_blks_hit)::numeric / greatest(calls, 1), 0) as khoi_moi_lan,
       round(mean_exec_time::numeric, 2) as tb_ms, coalesce('rpc ' || substring(query from '"app"\."([a-z_0-9]+)"\('), left(regexp_replace(query, '\s+', ' ', 'g'), 300)) as cau
  from extensions.pg_stat_statements
 where calls >= 50 and query !~* 'pg_stat_statements'
 order by (shared_blks_read + shared_blks_hit)::numeric / greatest(calls, 1) desc
 limit 20;

\echo === 5. Bảng bị quét tuần tự nhiều (seq_scan, số dòng đọc qua quét tuần tự)
select relname, seq_scan, seq_tup_read, idx_scan, n_live_tup
  from pg_stat_user_tables
 where schemaname = 'app'
 order by seq_tup_read desc
 limit 20;

rollback;
