-- Mig 949 (Code E, CAO; Chat cấp số và chốt luật 15:06 22/12): báo cáo Khối Kinh doanh, bước Chốt ở phễu.
-- Lỗi: bước Chốt của phễu (M05, M06, theo nguồn, theo nhân sự) hiện 0 ở cả 4 cơ sở: app.bckd_cohort (mig 917) chỉ coi là Chốt khi cơ hội
-- có đơn Đã duyệt không phải đơn đầu kỳ; cơ hội nạp từ dữ liệu cũ chỉ có đơn đầu kỳ nên không bao giờ đạt.
-- Luật mới (Chat 15:06 22/12): cơ hội NẠP TỪ DỮ LIỆU CŨ (imported_at có giá trị) đang ở giai đoạn L8 (kể cả nhóm con L8D) tính là Chốt,
-- theo ngày tạo như các bước khác (ngày tạo của cơ hội nạp là ngày gốc trong file, Q-60 mig 909). Cơ hội tạo trên hệ thống giữ luật cũ.
-- Hệ quả: is_l8d (L8D mà chưa Chốt) của cơ hội nạp nay luôn sai, nên ghi chú L8D «chốt ngoài hệ thống» không còn hiện khi chúng đã vào
-- bước Chốt. Nút «Bỏ dữ liệu nạp» (p_skip_imported) vẫn bỏ hẳn các cơ hội này.
-- Chép bản mig 917, chỉ đổi cột closed. Cùng chữ ký nên giữ quyền (đã revoke hết ở mig 917). Không thêm chỉ mục: điều kiện mới chỉ đọc
-- cột của chính dòng cơ hội trong tập đã lọc theo created_at, branch_id.
-- Phần (b) của thư Chat (thẻ «Lớp đang chạy» hiện lại số lớp kèm riêng) chỉ sửa giao diện: app.bckd_e_scale đã trả private_classes (mig 936).

select set_config('hmt.migration', 'on', false);

create or replace function app.bckd_cohort(p_from date, p_to date, p_branches uuid[], p_skip_imported boolean)
returns table (opportunity_id uuid, branch_id uuid, owner_id uuid, source_code text, stage_code text, substage_code text,
               imported boolean, lvl integer, closed boolean, is_l8d boolean)
language sql
stable
security definer
set search_path = ''
as $$
  select o.id, o.branch_id, o.owner_id, o.source_code, o.stage_code, o.substage_code, o.imported_at is not null,
         coalesce(r.lvl, 0), c.closed, o.substage_code = 'L8D' and not c.closed
    from app.opportunity o
    left join lateral (
      select max(case h.to_stage when 'L4' then 4 when 'L5' then 5 when 'L6' then 6 when 'L7' then 7 when 'L8' then 8 end) as lvl -- allow-number: hạng đường chuẩn
        from app.opportunity_stage_history h
       where h.opportunity_id = o.id) r on true
    cross join lateral (
      select
        -- Luật cũ (mig 917): có đơn Đã duyệt, không phải đơn đầu kỳ, không phải dữ liệu thử.
        exists (select from app.sales_order so
                 where so.opportunity_id = o.id and so.status_code = 'DA_DUYET' and not so.is_opening and not so.is_demo)
        -- Mig 949 (Chat 15:06 22/12): cơ hội nạp từ dữ liệu cũ đang ở L8 (kể cả L8D) là Chốt.
        or (o.imported_at is not null and o.stage_code = 'L8') as closed) c
   where o.record_status = 'DANG_DUNG'
     and o.created_at >= app.bckd_ts(p_from) and o.created_at < app.bckd_ts(p_to + 1)
     and not o.is_demo
     and o.branch_id = any (p_branches)
     and (not p_skip_imported or o.imported_at is null);
$$;

select set_config('hmt.migration', '', false);
