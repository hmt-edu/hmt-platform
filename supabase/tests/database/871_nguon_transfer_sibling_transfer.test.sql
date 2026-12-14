-- Mig 871: Channel «Transfer» và Medium «Sibling Transfer» dưới Source Marketing (anh chốt 14/12/2026).
begin;
create extension if not exists pgtap with schema extensions;
select no_plan();

select is((select p.code from app.catalog_item c join app.catalog_item p on p.id = c.parent_id where c.catalog_code = 'SOURCE' and c.code = 'TRANSFER'),
          'MARKETING', 'Channel Transfer nằm dưới Source Marketing');
select is((select p.code from app.catalog_item c join app.catalog_item p on p.id = c.parent_id where c.catalog_code = 'SOURCE_CHANNEL' and c.code = 'TRANSFER_SIBLING_TRANSFER'),
          'TRANSFER', 'Medium Sibling Transfer nằm dưới Channel Transfer');
select is((select name from app.catalog_item where catalog_code = 'SOURCE' and code = 'TRANSFER'), 'Transfer', 'Tên Channel: Transfer');
select is((select name from app.catalog_item where catalog_code = 'SOURCE_CHANNEL' and code = 'TRANSFER_SIBLING_TRANSFER'), 'Sibling Transfer', 'Tên Medium: Sibling Transfer');
select is((select bool_and(is_active) from app.catalog_item where code in ('TRANSFER', 'TRANSFER_SIBLING_TRANSFER')), true, 'Cả hai đang dùng');
select is((select sort_order from app.catalog_item where catalog_code = 'SOURCE' and code = 'TRANSFER'),
          (select max(sort_order) from app.catalog_item where catalog_code = 'SOURCE'), 'Channel Transfer đứng cuối danh sách Channel');
select is((select sort_order from app.catalog_item where catalog_code = 'SOURCE_CHANNEL' and code = 'TRANSFER_SIBLING_TRANSFER'),
          (select max(sort_order) from app.catalog_item where catalog_code = 'SOURCE_CHANNEL'), 'Medium Sibling Transfer đứng cuối danh sách Medium');
select is((select count(*)::int from app.catalog_item where catalog_code = 'SOURCE_CHANNEL' and code = 'UPSALE_CROSS_SALE' and is_active), 1, 'Mã cũ (Cross-Sale) không bị đổi');
select is((select count(*)::int from app.catalog_item where catalog_code = 'SOURCE' and code = 'UPSALE' and is_active), 1, 'Mã cũ (Upsale) không bị đổi');

-- Luật nguồn: lead tạo được với Marketing > Transfer > Sibling Transfer (trigger kiểm cha con).
select is((select count(*)::int from app.catalog_item c join app.catalog_item s on s.id = c.parent_id
            where c.catalog_code = 'SOURCE_CHANNEL' and c.code = 'TRANSFER_SIBLING_TRANSFER' and s.catalog_code = 'SOURCE' and s.code = 'TRANSFER'), 1,
          'Medium thuộc đúng Channel (trigger kiểm lead dùng quan hệ này)');

select * from finish();
rollback;
