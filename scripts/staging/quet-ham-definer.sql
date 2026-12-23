-- QUÉT QUYỀN GỌI HÀM security definer trên staging (Chat 11:54 23/12, theo Code B 11:48): hàm phụ chạy bằng quyền chủ mà trả CẢ
-- DÒNG BẢNG thì người gọi được nó đọc mọi cột, vượt RLS và quyền cột. Bước này chỉ liệt kê hàm nào authenticated, anon gọi được.
-- Chạy bởi .github/workflows/kiem-staging.yml (ô «buoc» = quet-ham-definer). CHỈ ĐỌC: một giao dịch read only, ROLLBACK.
-- Chỉ đọc danh mục hệ thống (pg_proc, pg_type, pg_class) và has_function_privilege. KHÔNG gọi hàm nào, không đọc bảng nghiệp vụ.
-- Log Actions repo công khai: chỉ in tên hàm, kiểu đầu vào, kiểu trả về, có/không quyền gọi. Không có dữ liệu.
\pset pager off
\pset footer off
begin transaction read only;
set local statement_timeout = '60s';

\echo === 1. Chín hàm Code B nêu 11:48: authenticated, anon có gọi được không
select p.proname as ham, pg_get_function_identity_arguments(p.oid) as dau_vao,
       format_type(p.prorettype, null) || case when p.proretset then ' (nhiều dòng)' else '' end as tra_ve,
       p.prosecdef as definer,
       has_function_privilege('authenticated', p.oid, 'execute') as authenticated_goi,
       has_function_privilege('anon', p.oid, 'execute') as anon_goi
  from pg_proc p
  join pg_namespace n on n.oid = p.pronamespace
 where n.nspname = 'app'
   and p.proname in ('appointment_for_update', 'assert_quotation_helper_access', 'assert_review_writable', 'assert_session_access',
                     'assert_session_export_access', 'opp_latest_test', 'previous_session', 'student_test_filtered', 'test_for_update')
 order by 1, 2;

\echo === 2. MỌI hàm app.* security definer trả kiểu dòng bảng (bảng, view, bảng phân vùng) mà authenticated hoặc anon gọi được
select p.proname as ham, pg_get_function_identity_arguments(p.oid) as dau_vao,
       format_type(p.prorettype, null) || case when p.proretset then ' (nhiều dòng)' else '' end as tra_ve,
       has_function_privilege('authenticated', p.oid, 'execute') as authenticated_goi,
       has_function_privilege('anon', p.oid, 'execute') as anon_goi
  from pg_proc p
  join pg_namespace n on n.oid = p.pronamespace
  join pg_type t on t.oid = p.prorettype
  join pg_class c on c.oid = t.typrelid
 where n.nspname = 'app' and p.prosecdef
   and c.relkind in ('r', 'v', 'p', 'm')
   and (has_function_privilege('authenticated', p.oid, 'execute') or has_function_privilege('anon', p.oid, 'execute'))
 order by 1, 2;

\echo === 3. Đếm: hàm app.* security definer trả kiểu dòng bảng, theo quyền gọi
select count(*) as tong,
       count(*) filter (where has_function_privilege('authenticated', p.oid, 'execute')) as authenticated_goi_duoc,
       count(*) filter (where has_function_privilege('anon', p.oid, 'execute')) as anon_goi_duoc
  from pg_proc p
  join pg_namespace n on n.oid = p.pronamespace
  join pg_type t on t.oid = p.prorettype
  join pg_class c on c.oid = t.typrelid
 where n.nspname = 'app' and p.prosecdef and c.relkind in ('r', 'v', 'p', 'm');

rollback;
