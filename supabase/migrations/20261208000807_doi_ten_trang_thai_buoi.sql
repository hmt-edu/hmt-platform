-- Migration 807 (KHO 2.1, anh chốt 08/12/2026 14:36): đổi TÊN trạng thái BUỔI HỌC một lượt mọi cổng.
-- Chỉ đổi chữ danh mục SESSION_STATUS; mã giữ nguyên (NHAP, DA_CHOT, DONE, HUY_KHONG_PHI, HUY_CO_PHI), không đổi luật trừ giờ, chuyển trạng thái.
-- Mọi hàm đọc tên qua danh mục (status_name: mig 513, 760, 788) tự theo chữ mới. Không đụng Nháp của đơn, phiếu, lớp (danh mục khác).

-- (1) Tên mới: Nháp · Chốt lịch · Hoàn thành · Huỷ.
-- Huỷ có sub-stage (anh OK 14:37): HUY_KHONG_PHI «Được tạo lại», HUY_CO_PHI «Không tạo lại». Tên hiện ghép «Huỷ · <sub-stage>» để danh sách,
-- Group By, cổng GV phân biệt được hai mã; extra giữ riêng stage và sub_stage cho chỗ cần hiện tách hai phần.
update app.catalog_item set name = v.name, extra = catalog_item.extra || v.extra
  from (values
    ('NHAP', 'Nháp', '{}'::jsonb),
    ('DA_CHOT', 'Chốt lịch', '{}'::jsonb),
    ('DONE', 'Hoàn thành', '{}'::jsonb),
    ('HUY_KHONG_PHI', 'Huỷ · Được tạo lại', '{"stage": "Huỷ", "sub_stage": "Được tạo lại"}'::jsonb),
    ('HUY_CO_PHI', 'Huỷ · Không tạo lại', '{"stage": "Huỷ", "sub_stage": "Không tạo lại"}'::jsonb)
  ) v (code, name, extra)
 where catalog_item.catalog_code = 'SESSION_STATUS' and catalog_item.code = v.code;

-- (2) Thứ tự hiện: Huỷ · Được tạo lại trước Huỷ · Không tạo lại (như thứ tự anh chốt). DA_THAY giữ cuối.
update app.catalog_item set sort_order = 4 where catalog_code = 'SESSION_STATUS' and code = 'HUY_KHONG_PHI';
update app.catalog_item set sort_order = 5 where catalog_code = 'SESSION_STATUS' and code = 'HUY_CO_PHI';

-- (3) Mô tả danh mục theo tên mới.
update app.catalog set description = 'Nháp, Chốt lịch, Hoàn thành; Huỷ có sub-stage Được tạo lại (HUY_KHONG_PHI, không tính phí, xếp buổi bù) và Không tạo lại (HUY_CO_PHI, có tính phí) (R-BUOI-02, anh chốt tên 08/12/2026). DA_THAY là mã kỹ thuật: buổi Nháp bị thay khi sinh lại lịch (R-LOP-10), không hiện trong danh sách.'
 where code = 'SESSION_STATUS';
