# Sổ tệp `stored_file` (migration 664, F-23-46 a)

Thiết kế: `docs/ke-hoach/luu-tru-tep-drive.md`. Phần này chỉ có **bảng, RLS, chỉ mục, tham số**; chưa có hàm hay Edge Function (PR sau).

- **Bảng `app.stored_file`:** khoá tệp (`storage_key`, `thumb_storage_key`), mã băm `sha256`, loại (`BAI_NOP`, `DINH_KEM_GV`), cơ sở, lớp, bài giao, bài nộp, học sinh chủ ảnh, loại tệp, cỡ, `is_color`, `delete_after` (chụp lúc tải lên), trạng thái `CHO_TAI`, `DANG_DUNG`, `DA_XOA`. Không lưu nội dung tệp.
- **Chặn nộp trùng:** chỉ mục duy nhất (bài, học sinh, mã băm) khi tệp chưa `DA_XOA`.
- **RLS:** đọc theo `app.lms_assignment_visible(assignment_id)` (cùng luật bảng LMS). Không cấp ghi: chỉ Edge Function bằng khoá dịch vụ. Học sinh, phụ huynh đọc qua Edge Function `file-view-url` (PR sau).
- **Tham số (nhóm HOC_TAP):** `file_retention_days` 60 (quá hạn XOÁ HẲN, không lưu trữ; anh chốt 24/11), `file_retention_after_leave_days` 30, `file_cleanup_dry_run` bật, `file_max_mb` 20 (MB; đổi tên từ `file_max_bytes` vì sai đơn vị), `file_log_keep_days` 180 (dọn dòng DA_XOA cũ), `file_max_count_per_upload` 10, `file_max_total_mb_per_upload` 50, `file_storage_min_free_gb` 3 (chặn tải mới khi dung lượng còn trống của tài khoản kho tệp dưới mức này).
- **Vênh spec:** R-LMS-04 ghi 10 MB và 20 trang; anh chốt 24/11 là 20 MB, 10 tệp, 50 MB. Cần cập nhật R-LMS-04 khi anh duyệt PR.

## Hàm kiểm quyền (migration 665, F-23-49)

- `app.file_authorize_upload(kind, bài giao, học sinh)`: học sinh nộp bài của CHÍNH MÌNH (phụ huynh, em khác, bài không giao cho em đều bị chặn `HMT_KHONG_CO_QUYEN`); giáo viên có quyền Sửa buổi giao đính kèm tệp đề (`DINH_KEM_GV`). Kiểm công tắc HOC_TAP, R-LMS-02 (quá hạn, `HMT_LMS_QUA_HAN`), R-LMS-03 (không cho nộp lại, `HMT_LMS_KHONG_NOP_LAI`), bài đã gỡ (`HMT_LMS_BAI_DA_GO`). `BAI_NOP` tạo hoặc lấy bài nộp NHÁP (chưa `submitted_at`; chốt lần nộp là hàm nộp bài HT-05). Trả cơ sở, lớp, bài nộp, cờ giữ màu, `delete_after` (chụp lúc tải), giới hạn tệp từ tham số.
- `app.file_authorize_view(id tệp)`: nhân viên theo quyền xem bài giao; học sinh chủ ảnh; phụ huynh của em; tệp đề: em được giao bài và phụ huynh của em. Tệp đã dọn: `HMT_TEP_DA_DON`; ảnh người dùng xoá tay (có `deleted_by`, mig 1095): `HMT_TEP_DA_XOA` «Ảnh này đã được xoá.»; chưa tải xong: `HMT_KHONG_TIM_THAY`. Tệp không tồn tại báo cùng lỗi không có quyền (không lộ).
- `app.file_setting_int(khoá, cơ sở)`: nội bộ, chỉ khoá `file_*`, vì `app.get_setting` chặn phiên học sinh đọc tham số (migration 467).

- **Dung lượng DB (F-23-50):** chỉ giữ 5 chỉ mục có lý do (ghi trong migration); dòng `DA_XOA` quá `file_log_keep_days` bị việc dọn xoá hẳn khỏi sổ (việc dọn làm ở PR Edge Function). Ước 0,4 GB/năm của bản đầu giảm rõ nhờ bỏ 4 chỉ mục và dọn dòng cũ; nhật ký `audit_log` vẫn ghi mỗi thao tác (chỉ trường đổi).
- **Hạng 3 (đổi luật):** «hạng 3 xoá thẳng» khác luật 23/11 (lưu trữ rồi xoá). ĐÃ CHỐT 24/11: xoá hẳn sau hạn, không lưu trữ.

## Việc dọn kho tệp hằng đêm (migration 783, G-DON-KHO)

- **Lịch:** pg_cron 20:00 UTC (03:00 giờ Việt Nam) gọi `app.file_cleanup_tick()`; hàm gọi Edge Function `file-cleanup` bằng pg_net. Tham số `file_cleanup_url` còn `TAT` thì không gọi gì (mặc định).
- **Chạy thử là mặc định** (`file_cleanup_dry_run` bật): chỉ ghi sổ «sẽ xoá N tệp, X byte», KHÔNG đổi trạng thái, KHÔNG xoá. Bật xoá thật là việc của Admin sau khi xem sổ.
- **Tệp được dọn (hạng 3):** `DANG_DUNG` có `delete_after` trước hôm nay (giờ Việt Nam); `CHO_TAI` tạo quá 1 giờ; ảnh xoá tay (`DA_XOA` chưa có `cleaned_at`, mig 1091). Mỗi lần tối đa `file_cleanup_batch` (200) tệp. Hạng 1, 2 (theo học sinh Dừng học, kết thúc ghi danh) và xoá hẳn dòng `DA_XOA` quá `file_log_keep_days` CHƯA làm.
- **Hàm:** `file_cleanup_begin()` chọn tệp và mở một dòng sổ (gọi dồn trong 10 phút thì bỏ qua); Function xoá từng tệp ở kho rồi `file_cleanup_mark(lần, tệp, ok, mã lỗi)`; `file_cleanup_finish(lần)`. Chỉ `service_role` gọi.
- **Lỗi một tệp không chặn tệp khác;** tệp lỗi giữ nguyên, đêm sau thử lại. Chạy lại không xoá trùng (tệp đã có `cleaned_at` không được chọn).
- **Quy ước `cleaned_at` (mig 1091):** mọi đường tự đổi `DA_XOA` (việc dọn, tải dở ở Edge Function) đều ghi `cleaned_at`. `DA_XOA` mà `cleaned_at` trống nghĩa là người dùng xoá tay, tệp còn trên Drive: việc dọn đêm xoá rồi ghi `cleaned_at`, giữ `deleted_by`, `deleted_at`.

## Xoá tay ảnh bài làm của phiếu (migration 1091, Q-190)

- **Hàm:** `app.delete_test_file(p_file_id)`. Ai gọi: người có quyền Sửa Phiếu Test (`test_scope_ok('SUA')`), phiếu chưa Huỷ. Học sinh, phụ huynh, khách không gọi được.
- **Luật:** chỉ ảnh `BAI_TEST` đang dùng; đổi `DA_XOA` (không xoá cứng), ghi `deleted_by`, `deleted_at`, nhật ký qua trigger chuẩn; tệp trên Drive để việc dọn đêm xoá. Tải lại đúng ảnh đó được (chỉ mục chặn trùng trừ `DA_XOA`).
- **Lỗi:** `HMT_KHONG_CO_QUYEN` (không quyền, ảnh không có, khác loại), `HMT_PHIEU_TRANG_THAI_SAI` (phiếu Huỷ), `HMT_TEP_DA_XOA` (xoá lần hai), `HMT_KHONG_TIM_THAY` (chưa tải xong).
- **Chỉ mục:** `stored_file_manual_delete_idx (created_at) where status = 'DA_XOA' and cleaned_at is null` cho việc dọn đêm.
- **Sổ `app.file_cleanup_run`:** thời điểm, chạy thử hay thật, số tệp tìm thấy, đã xoá, lỗi, dung lượng, mã lỗi tóm tắt. Không ghi tên tệp hay tên học sinh. Chỉ Admin đọc.
