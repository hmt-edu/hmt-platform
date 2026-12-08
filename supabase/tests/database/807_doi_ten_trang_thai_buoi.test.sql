begin;
-- Migration 807 (KHO 2.1, anh chốt 08/12/2026): tên trạng thái buổi học mới, mã giữ nguyên.
create extension if not exists pgtap with schema extensions;
select no_plan();

create temp view st as select code, name, extra from app.catalog_item where catalog_code = 'SESSION_STATUS';

select is((select name from st where code = 'NHAP'), 'Nháp', 'Buổi Nháp giữ tên Nháp');
select is((select name from st where code = 'DA_CHOT'), 'Chốt lịch', 'Buổi DA_CHOT đổi tên thành Chốt lịch');
select is((select name from st where code = 'DONE'), 'Hoàn thành', 'Buổi DONE đổi tên thành Hoàn thành');
select is((select name from st where code = 'HUY_KHONG_PHI'), 'Huỷ · Được tạo lại', 'Huỷ không tính phí hiện là Huỷ, sub-stage Được tạo lại');
select is((select name from st where code = 'HUY_CO_PHI'), 'Huỷ · Không tạo lại', 'Huỷ có tính phí hiện là Huỷ, sub-stage Không tạo lại');
select is((select extra ->> 'sub_stage' from st where code = 'HUY_KHONG_PHI'), 'Được tạo lại', 'Sub-stage Được tạo lại lưu riêng');
select is((select extra ->> 'sub_stage' from st where code = 'HUY_CO_PHI'), 'Không tạo lại', 'Sub-stage Không tạo lại lưu riêng');
select is((select count(*)::int from st where extra ->> 'stage' = 'Huỷ'), 2, 'Hai mã huỷ cùng stage Huỷ');
select is((select count(*)::int from st), 6, 'Không thêm, không bớt mã trạng thái buổi');
select is((select count(*)::int from app.catalog_item where catalog_code = 'CLASS_STATUS' and name = 'Chốt lịch'), 0,
          'Không đổi tên trạng thái của lớp');

select * from finish();
rollback;
