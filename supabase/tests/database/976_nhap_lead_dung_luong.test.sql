-- Mig 976: tham số dung lượng tối đa của file nhập lead (giao diện chặn file trước khi đọc).
begin;
create extension if not exists pgtap with schema extensions;
select plan(3);

select is((select value from app.setting_def where key = 'lead_import_max_mb'), '5', 'Tham số lead_import_max_mb có, mặc định 5 MB');
select is(app.get_setting_int('lead_import_max_mb')::int, 5, 'Đọc được qua app.get_setting_int');
select throws_ok($$update app.setting_def set value = '50' where key = 'lead_import_max_mb'$$, null, null,
                 'Chặn: giá trị vượt khoảng 1–20 MB');

select * from finish();
rollback;
