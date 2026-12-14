# Biên bản nạp CS4 Phase 1 (A-1314) — MẪU để Agent Migrate điền
Chỉ ghi số đếm, mã lý do, ref cắt ngắn, 4 số cuối SĐT. Không ghi tên, SĐT đầy đủ, id file.

- Ngày giờ nạp: …
- Người nạp (tên đăng nhập): …
- Môi trường: staging / thật (gạch một)
- Commit công cụ gom (sha main): …
- Phiên bản COT_NGUON: đã xoá và tạo lại có `dong_du_lieu` (Có / Không)

## 1. Đầu vào
| Nguồn | Số tab đọc | Số dòng có dữ liệu | Ghi chú |
|---|---|---|---|
| Lead MKT | | | |
| Hẹn test | | | |
| Các lớp (chỉ SĐT học sinh để loại) | | | |

## 2. Soát khuôn
- Số dòng THIẾU «(bắt buộc)»: … (phải bằng 0)
- Thiếu tiêu đề không bắt buộc (liệt kê tên cột): …

## 3. Kết quả gom (TRUY_VET)
| Kết quả | Số dòng |
|---|---|
| XUAT_CO_HOI | |
| XUAT_PHIEU_TEST | |
| GOP_VAO | |
| BO_QUA (theo lý do: trước tu_ngay / đã là học sinh / không SĐT hợp lệ / cơ sở khác hoặc ONLINE / VALID_FALSE) | |
- CAN_NGUOI_XEM: số dòng theo mức: … (nguồn lạ: liệt kê chữ nguồn gốc và số lượng)

## 4. Đối soát ba lớp
| Lớp | Nội dung | Kết quả (KHỚP/LỆCH) | Ghi chú |
|---|---|---|---|
| 1 | Đếm bản ghi theo bảng (`so_co_hoi`, `so_phieu_test`…) | | |
| 2 | Tổng tiền, tổng giờ | không áp dụng Phase 1 | |
| 3 | Mẫu 20 bản ghi, so từng trường | … trường, lệch … | |
| Toàn bộ | Đối soát từng dòng TRUY_VET ↔ staging | … chỗ lệch | |
Đính kèm `BA_LOP.txt`, `BANG_LECH.csv` (không chứa SĐT, tên).

## 5. Lệch và cách xử lý
| Loại lệch | Số lượng | Nguyên nhân | Xử lý | Người quyết |
|---|---|---|---|---|

## 6. Kết luận
- [ ] Đạt, cho đi tiếp
- [ ] Dừng, chờ anh quyết (lý do): …

Chữ ký/tên đăng nhập người điền: …   Ngày: …
