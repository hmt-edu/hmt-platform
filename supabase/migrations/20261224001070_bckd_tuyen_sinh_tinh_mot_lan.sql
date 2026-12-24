-- Mig 1070 (code-d; Chat cấp số 22:20 23/12, giao ƯU TIÊN 07:08 24/12): Báo cáo KD, Tổng quan phần Tuyển sinh cả năm chậm.
-- Đo trên staging (kiem-staging do-bckd-ts, run 51471447724, lần ấm): report_business('T1','TUYEN_SINH') cả năm 1.369 ms, trong đó
--   app.bckd_online_counts mất 1.242 ms. Nhóm cơ hội (app.bckd_cohort) chỉ 22 ms, phần còn lại của phễu 88 ms.
-- Nguyên nhân: app.bckd_online_counts (mig 936) gọi app.bckd_is_online cho TỪNG cơ hội trong nhóm; hàm đó là security definer nên không
--   được gộp vào câu, và mỗi lần gọi lại đọc tham số bc_online_source_codes bằng app.get_setting.
-- Sửa: đọc tham số MỘT lần cho cả câu (danh sách mã đã viết hoa, bỏ khoảng trắng, bỏ ô trống và KHONG), rồi so mã ngay trong câu.
--   Luật giữ y như app.bckd_is_online (mig 936, hàm vẫn giữ để dùng chỗ khác):
--   - cơ sở gốc (legacy_branch_code), bỏ khoảng trắng, viết hoa, bằng ONLINE; hoặc
--   - mã nguồn hoặc mã kênh (viết hoa) nằm trong danh sách tham số.
--   Cùng chữ ký nên giữ quyền (đã revoke hết ở mig 936). Kết quả y hệt: pgTAP 1070 so với cách đếm cũ từng cơ sở; bước đo do-bckd-ts nạp
--   mig này trong giao dịch hoàn tác và so mã băm kết quả report_business trước, sau.
-- Chỉ mục: không thêm. Câu vẫn đọc nhóm cơ hội đã lọc bằng chỉ mục created_at, branch_id, rồi lấy dòng cơ hội theo khoá chính.

select set_config('hmt.migration', 'on', false);

-- Số cơ hội ONLINE ở bước đầu phễu theo cơ sở. Ai gọi: app.bckd_attach_online. Đầu vào như app.bckd_funnel_raw (mig 917).
-- Kết quả: mỗi cơ sở một dòng (cơ sở không có thì 0). Cùng tập cơ hội của phễu: app.bckd_cohort (tạo trong kỳ, đang dùng, không mẫu).
create or replace function app.bckd_online_counts(p_from date, p_to date, p_branches uuid[], p_skip_imported boolean)
returns table (branch_id uuid, n bigint)
language sql
stable
security definer
set search_path = ''
as $$
  -- Luật mig 936: danh sách mã ONLINE đọc một lần; bỏ ô trống và KHONG («chưa mã nào»).
  with codes as materialized (
    select coalesce(array_agg(upper(btrim(x))), '{}'::text[]) as a
      from unnest(string_to_array(coalesce(app.get_setting('bc_online_source_codes'), ''), ',')) as x
     where btrim(x) <> '' and upper(btrim(x)) <> 'KHONG')
  select b.id, count(o.id)
    from unnest(p_branches) as b(id)
    cross join codes
    left join app.bckd_cohort(p_from, p_to, p_branches, p_skip_imported) c on c.branch_id = b.id
    left join app.opportunity o
           on o.id = c.opportunity_id
          -- Luật mig 936 (như app.bckd_is_online): cơ sở gốc ONLINE, hoặc nguồn, kênh thuộc danh sách tham số.
          and (coalesce(upper(btrim(o.legacy_branch_code)) = 'ONLINE', false)
               or upper(coalesce(o.source_code, '')) = any (codes.a)
               or upper(coalesce(o.channel_code, '')) = any (codes.a))
   group by b.id;
$$;
revoke execute on function app.bckd_online_counts(date, date, uuid[], boolean) from public, anon, authenticated;

select set_config('hmt.migration', '', false);
