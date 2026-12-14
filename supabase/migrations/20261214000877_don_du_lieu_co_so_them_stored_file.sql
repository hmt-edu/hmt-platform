-- Dọn dữ liệu một cơ sở (staging): thêm app.stored_file vào phạm vi XOA (Code C, 14/12/2026; Chat giao 20:10, rút gọn 20:12; rủi ro CAO).
-- Lỗi gặp: xem trước CS4 trên staging hỏng ở khoá ngoại stored_file_student_test_id_fkey: tệp ảnh bài test (BAI_TEST, mig 782) trỏ vào
--   phiếu test của cơ sở nhưng stored_file nằm NGOÀI phạm vi dọn (mig 852 xếp GIU), nên xoá phiếu test bị chặn và cả giao dịch hỏng.
-- Làm gì: đổi dòng app.purge_scope của app.stored_file từ GIU sang XOA. Hàm dọn (mig 853) tự suy phạm vi từ bảng này:
--   stored_file có cột branch_id nên điều kiện là «branch_id = cơ sở đang dọn», không đụng tệp của cơ sở khác; thứ tự xoá tự đặt bảng con
--   (stored_file, bảng trỏ về nó) trước bảng cha (student_test, lms_assignment...), xem trước đếm cả stored_file như mọi bảng XOA.
-- Staging toàn dữ liệu giả (anh Trường 20:08): không ghi lại khoá tệp, không dọn tệp thật.
-- Luật: mig 852, 853 (chỉ staging, hai bước xem trước và chạy thật). Chỉ mục: không cần.
update app.purge_scope set action = 'XOA', note = null where table_name = 'app.stored_file'::regclass;
