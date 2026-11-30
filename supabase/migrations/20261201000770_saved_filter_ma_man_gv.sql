-- Migration 770 (Code B, 01/12/2026, A-30-100, Chat giao lại từ Code A): mở rộng ràng buộc mã màn của app.saved_filter.
-- Lỗi: ràng buộc cũ (mig 016) chỉ nhận «CHỮ-SỐ» (^[A-Z]+-[0-9]+$), nên Favorites ở các màn có mã chữ kèm số hoặc có đuôi bị từ chối
-- khi lưu bộ lọc (check_violation, 23514):
--   GV2-05 Lớp học (/gv/lop), GV2-06 Hỗ trợ (/gv/ho-tro) của cổng Giáo viên v2 (canvas GV2, THIET-KE/gv2-30-11), và mọi mã GV2-xx sau này;
--   QT-12-XUAT (Nhật ký đăng nhập, bảng lịch sử xuất) cũng trái ràng buộc, sửa cùng.
-- Mẫu mới: tiền tố CHỮ IN HOA, có thể kèm số (GV2) · gạch · số · tuỳ chọn một đuôi chữ in hoa (-XUAT).
--   ^[A-Z]+[0-9]*-[0-9]+(-[A-Z]+)?$  → nhận QT-01, CHUNG-15, BUOI-11, GV2-05, QT-12-XUAT; vẫn chặn gv2-05, GV2, GV2-, 05, QT-01-x.
-- Chỉ nới ràng buộc; dữ liệu cũ đều hợp mẫu mới. Không đổi hàm save_filter, quyền, RLS.
-- ---------------------------------------------------------------------------

alter table app.saved_filter drop constraint saved_filter_screen_code_check;
alter table app.saved_filter add constraint saved_filter_screen_code_check
  check (screen_code ~ '^[A-Z]+[0-9]*-[0-9]+(-[A-Z]+)?$');
comment on column app.saved_filter.screen_code is
  'Mã màn danh sách (docs/design/ban-do-man-hinh.md, canvas GV2): CHỮ[số]-SỐ[-ĐUÔI], vd QT-01, GV2-05, QT-12-XUAT.';
