-- Anh Trường chốt 14/12/2026 09:28: khách «Chuyển ngang» (chuyển học phí cho anh chị em) có Source Marketing, Channel «Transfer», Medium «Sibling Transfer»
-- (không dùng Upsale hay Cross-Sale).
-- Tên trên màn: Source = SOURCE_TYPE, Channel = SOURCE, Medium = SOURCE_CHANNEL (tên cột và mã trong DB giữ nguyên; spec 06 mục 1.1).
-- Làm gì: thêm hai mục danh mục mới (mã mới, không đổi mã cũ): Channel TRANSFER dưới Source MARKETING, Medium TRANSFER_SIBLING_TRANSFER dưới Channel TRANSFER.
-- Thứ tự = cuối danh mục (lớn nhất hiện có cộng một, không viết số cứng). Đang dùng (is_active). legacy_ref theo kiểu có sẵn: «Transfer», «Transfer: Sibling Transfer».
-- Nhật ký cấu hình: bảng danh mục đã gắn trigger nhật ký thao tác, hai dòng thêm mới tự ghi.
-- Chạy lại được (idempotent): đã có thì bỏ qua. Không thêm bảng, cột, chỉ mục, quyền.

select set_config('hmt.migration', 'on', false);

do $$
declare
  v_marketing uuid;
  v_channel uuid;
begin
  select id into v_marketing from app.catalog_item where catalog_code = 'SOURCE_TYPE' and code = 'MARKETING';
  if v_marketing is null then
    raise exception 'Mig 871: không có Source MARKETING.';
  end if;

  -- Channel «Transfer» dưới Source Marketing.
  insert into app.catalog_item (catalog_code, code, name, sort_order, parent_id, legacy_ref)
  select 'SOURCE', 'TRANSFER', 'Transfer',
         (select coalesce(max(c.sort_order), 0) + 1 from app.catalog_item c where c.catalog_code = 'SOURCE'),
         v_marketing, 'Transfer'
   where not exists (select from app.catalog_item where catalog_code = 'SOURCE' and code = 'TRANSFER');

  select id into v_channel from app.catalog_item where catalog_code = 'SOURCE' and code = 'TRANSFER';

  -- Medium «Sibling Transfer» dưới Channel «Transfer».
  insert into app.catalog_item (catalog_code, code, name, sort_order, parent_id, legacy_ref)
  select 'SOURCE_CHANNEL', 'TRANSFER_SIBLING_TRANSFER', 'Sibling Transfer',
         (select coalesce(max(c.sort_order), 0) + 1 from app.catalog_item c where c.catalog_code = 'SOURCE_CHANNEL'),
         v_channel, 'Transfer: Sibling Transfer'
   where not exists (select from app.catalog_item where catalog_code = 'SOURCE_CHANNEL' and code = 'TRANSFER_SIBLING_TRANSFER');
end;
$$;

select set_config('hmt.migration', '', false);
