# Đăng nhập và phân quyền (GĐ0 bước 3): bảng, luật, hàm

Spec: `docs/spec/03-dac-ta-giai-doan-0.md` (Đăng nhập, Phân quyền). Migration `20261010000009`…`012`.
Kiểm thử: `supabase/tests/database/007_phan_quyen.test.sql` (pgTAP), `supabase/functions/_shared/login-rules.test.ts`,
`src/lib/auth/claims.test.ts` (Vitest), `e2e/auth.spec.ts` (Playwright). Chốt với anh Trường 10/10/2026.

## Đăng nhập
- Nhân viên: email + mật khẩu. Học sinh: mã HS + mật khẩu; hệ thống đổi thành email nội bộ
  `<mã HS>@hocsinh.hoamatoan.edu.vn`, **không bao giờ gửi thư** tới địa chỉ này (Edge Function `send-email` bỏ qua).
- Trình duyệt không gọi thẳng Supabase Auth để đăng nhập mà gọi Edge Function `login`:
  1. `app.login_precheck(tên đăng nhập)`: tài khoản bị khoá hay đang khoá tạm thì từ chối.
  2. Gọi Supabase Auth (kèm mã Turnstile chống máy, IP thật của người dùng).
  3. `app.login_record(...)`: ghi `app.login_event` (thành công/sai mật khẩu/bị khoá, IP, trình duyệt);
     sai liên tiếp `login_lock_after_failures` lần thì khoá tạm `login_lock_minutes` phút.
- Không lộ tài khoản: sai tên, sai mật khẩu, tài khoản không có, tài khoản bị khoá đều trả cùng câu
  "Tên đăng nhập hoặc mật khẩu không đúng."; khoá tạm trả "Đăng nhập tạm thời bị chặn, thử lại sau.".
  Tên không có tài khoản cũng bị khoá tạm theo cùng luật (đếm trong `app.login_event`). Tài khoản bị khoá vẫn gọi
  Supabase Auth để thời gian trả lời giống sai mật khẩu, nhưng không bao giờ trả phiên. Lý do thật chỉ ở `app.login_event`.
  Luật nằm ở `decideLogin` (`supabase/functions/_shared/login-rules.ts`).
- Lần đầu đăng nhập bằng mật khẩu tạm (Admin cấp): bắt đổi mật khẩu (`/doi-mat-khau`), rồi
  `app.complete_first_password_change()` (chỉ nhận khi mật khẩu đã thật sự khác mật khẩu tạm).
- ADMIN bắt buộc xác thực hai bước (TOTP, `/xac-thuc-hai-buoc`) khi tham số `mfa_required_enabled` bật (từ A-23-27, 24/11/2026 chỉ Admin; Kế toán không bắt); chưa xác thực thì RLS không cho đọc gì.
- Tự đăng xuất khi không thao tác: `staff_idle_logout_minutes`, `teacher_idle_logout_minutes`, `student_idle_logout_minutes`.
- Mật khẩu: tối thiểu `password_min_length`, có chữ và số (`password_require_letter_digit`); Supabase Auth cũng đặt 8 ký tự, chữ + số.
- Quên mật khẩu: code sẵn (`send-email`), chờ cấu hình gửi thư (SMTP/Resend + DNS) mới bật.

## Vai trò và phạm vi
| Vai trò | Phạm vi mặc định | Cổng | Hai bước |
|---|---|---|---|
| ADMIN | Toàn hệ thống | CRM (GV, Học tập: chỉ xem) | Bắt buộc |
| BRANCH_MANAGER | Cơ sở mình | CRM | |
| SALES, CSKH | Cơ sở mình | CRM | |
| ACCOUNTANT | Toàn hệ thống | CRM | Không (A-23-27) |
| TEACHER, TA | Được phân công | Giáo viên | |
| STUDENT | Chính mình | Học tập | |
| PARENT | (chưa cấp quyền, GĐ4) | | |

Phạm vi xếp từ rộng tới hẹp: Toàn hệ thống > Cơ sở > Được phân công > Của tôi > Chính mình.
Người nhiều vai trò lấy phạm vi rộng nhất trong các vai trò có quyền đó.

## Ma trận quyền `app.permission`
- Một dòng = vai trò × phân hệ (`PERM_MODULE`) × hành động (`PERM_ACTION`: Xem, Tạo, Sửa, Huỷ, Duyệt, Xuất, Giao việc) → phạm vi.
  Không có dòng = không có quyền. Admin sửa qua `app.save_permission_matrix` (từ PR 6d; mỗi lần Lưu một phiên bản, xem mục dưới). Phân hệ Quản trị chỉ ADMIN.
- Nạp từ `docs/seed/old_permission_matrix.csv`, đã sửa:
  - "Delete" cũ → Huỷ (không xoá cứng); phạm vi BRANCH → Cơ sở, ALL → Toàn hệ thống.
  - Trưởng cơ sở được Xuất file mọi phân hệ trong cơ sở, **trừ Phụ huynh, Học sinh (chỉ Admin Xuất, R-CRM-29, phiên bản 4)**; mỗi lần xuất ghi `app.export_log`.
  - CSKH giữ quyền lead, cơ hội như cũ.
  - Giáo viên, trợ giảng: phạm vi Được phân công; chấm phiếu test được giao (SALES, BM giao việc).
  - Thêm TA (quyền như giáo viên), STUDENT (Học tập, chính mình).
  - Tách quyền tiền (R-TIEN-01): **chỉ Kế toán** Duyệt phiếu thu (`RECEIPT`) và kế toán (`ACCOUNTING`: khoản tiền vào,
    đảo khoản, phiếu chi); Trưởng cơ sở không duyệt. Từ 26/11 (R-HT-01, migration 683) Admin cũng có hai ô Duyệt này. Trưởng cơ sở chỉ Xem phân hệ Kế toán; vẫn duyệt đơn hàng.
  - Phiếu tái tục (`UPSALE`) không có bước Duyệt; Trưởng cơ sở Xem, Giao việc, Xuất file (danh sách sắp hết giờ của
    cơ sở mình, chốt 11/10/2026). Đơn hàng sinh từ tái tục duyệt như đơn thường (`SALES_ORDER`).
- Số dòng mặc định (sau PR 6e): ADMIN 160 (lúc đó trừ Duyệt tiền, Duyệt tái tục; có Xem, Xuất Tài khoản), BRANCH_MANAGER 122, CSKH 51, SALES 43,
  ACCOUNTANT 16, TEACHER 15, TA 15, STUDENT 3.
- Migration 690 (anh chốt 27/11): Kế toán thêm **Xem Ghi danh** toàn hệ thống (không Tạo, Sửa, Duyệt) để mở màn Ghi danh và
  điều chỉnh giờ (quyền điều chỉnh là Kế toán · Duyệt).

## Tách phân hệ quyền (PR 6e, anh Trường chốt 12/10 và 16/10)
Trước: cả menu Cấu hình và Quản trị dùng chung quyền "Quản trị · Xem", nên chỉ Admin thấy menu Cấu hình. Sau: Quản trị giữ
nguyên (chỉ Admin), thêm bốn phân hệ quyền (danh mục `PERM_MODULE`):

| Phân hệ | Mục menu | Quyền (ngoài ADMIN, ADMIN đủ 7 hành động toàn hệ thống) |
|---|---|---|
| Cấu hình bán hàng `CONFIG_SALES` | Gói bán, Bảng giá, Chiết khấu, Điều khoản thanh toán, Chiến dịch marketing | Xem, toàn hệ thống: Trưởng cơ sở, Kế toán, Tư vấn tuyển sinh, CSKH |
| Cấu hình đào tạo `CONFIG_TRAINING` | Khung chương trình, Rubric | Xem, toàn hệ thống: Trưởng cơ sở, CSKH, giáo viên, trợ giảng |
| Ngày nghỉ lễ `HOLIDAY` | Ngày nghỉ lễ | Trưởng cơ sở: Xem, Tạo, Sửa, Huỷ, cơ sở mình. Tư vấn tuyển sinh, CSKH: Xem, cơ sở mình |
| Lịch hẹn `APPOINTMENT` | Lịch hẹn (nhóm Tuyển sinh) | Trưởng cơ sở: như Cơ hội (đủ 7 hành động, cơ sở mình). Tư vấn tuyển sinh, CSKH: Xem, Tạo, Sửa, Huỷ, cơ sở mình (mở lại tính là Sửa) |

- Giáo viên, trợ giảng, học sinh, phụ huynh không có Lịch hẹn, Ngày nghỉ lễ; học sinh, phụ huynh không có phân hệ mới nào.
- "Người duyệt ticket" (QT-15) vẫn thuộc Quản trị, chỉ Admin.
- Nạp bằng `app.save_permission_matrix`, nên là phiên bản 2 của ma trận, có danh sách 57 ô.
- **Luật khi viết hàm sửa ngày nghỉ lễ (chưa có hàm):** ngày nghỉ chung (không gắn cơ sở) chỉ Admin sửa; Trưởng cơ sở chỉ
  tạo, sửa, huỷ ngày nghỉ của cơ sở mình; mọi vai trò có quyền Xem thấy cả ngày nghỉ chung.
- **Luật mới:** vai trò ADMIN luôn giữ đủ quyền phân hệ Quản trị (7 hành động, toàn hệ thống). Lần lưu nào bỏ hoặc thu hẹp
  thì báo `HMT_ADMIN_GIU_QUYEN_QUAN_TRI`, hoàn tác cả lần lưu; ngay cả sửa trực tiếp bảng quyền cũng bị chặn (trigger).
- Lịch sử phiên bản quyền (`permission_version`, `permission_change`): chặn sửa, xoá, xoá sạch, báo
  `HMT_LICH_SU_QUYEN_CHI_THEM`.

## Ma trận phiên bản 3: Giao việc, Huỷ, Duyệt = gộp trùng (PR P3b1, anh duyệt 17/10)
Nạp 15 ô, phạm vi cơ sở mình, ghi chú của phiên bản: "Duyệt trên Lead, Cơ hội, Phụ huynh, Học sinh = gộp trùng (R-CRM-22)".

| Vai trò | Phân hệ | Hành động thêm |
|---|---|---|
| Tư vấn tuyển sinh | Lead, Cơ hội | Giao việc, Duyệt |
| Tư vấn tuyển sinh | Phụ huynh, Học sinh | Duyệt |
| Tư vấn tuyển sinh | Kiểm tra đầu vào | Huỷ |
| CSKH | Lead, Cơ hội | Giao việc, Duyệt |
| CSKH | Phụ huynh, Học sinh | Duyệt |
| CSKH | Kiểm tra đầu vào | Huỷ, Giao việc |

- **Duyệt** trên Lead, Cơ hội, Phụ huynh, Học sinh = **gộp trùng** (R-CRM-22, R-CRM-25): Tư vấn tuyển sinh, CSKH, Trưởng cơ sở gộp trong cơ sở
  mình; Admin mọi cơ sở; hai hồ sơ khác cơ sở chỉ Admin. Các phân hệ này chưa có luồng duyệt nào khác.
- Giáo viên, trợ giảng vẫn không Huỷ phiếu kiểm tra (xem lại khi làm cổng giáo viên).

## Ma trận phiên bản 4: Phụ huynh, Học sinh dùng chung (anh duyệt TRƯỚC / SAU 18/10, migration `20261018000029`)
Nạp 17 ô theo R-CRM-26, 27, 29. Ghi chú của phiên bản: "R-CRM-26, 27, 29: hồ sơ phụ huynh, học sinh dùng chung toàn hệ thống, không Tạo tay, chỉ Admin Xuất".

| Thay đổi | Vai trò | TRƯỚC | SAU | Số ô |
|---|---|---|---|---|
| Bỏ Tạo (R-CRM-27) | Tư vấn tuyển sinh, CSKH, Trưởng cơ sở, Admin | có Tạo | không | 8 |
| Bỏ Xuất (R-CRM-29) | Trưởng cơ sở | Xuất, cơ sở mình | không (chỉ Admin còn Xuất) | 2 |
| Xem toàn hệ thống (R-CRM-26) | Tư vấn tuyển sinh, CSKH, Trưởng cơ sở | Xem, cơ sở mình | Xem, **toàn hệ thống** (Sửa, Duyệt vẫn cơ sở mình) | 6 |
| Thêm Xem Phụ huynh | Kế toán | không có | Xem, toàn hệ thống | 1 |
| Giữ nguyên | Giáo viên, trợ giảng | Xem Học sinh (được phân công) | không đổi | 0 |

- Hồ sơ phụ huynh, học sinh ở mọi cơ sở đọc được (RLS đọc theo phạm vi của ô Xem); hộp "trùng SĐT" thấy đủ thông tin phụ huynh cơ sở khác. Sửa, Duyệt (gộp trùng) vẫn trong cơ sở mình.
- Hồ sơ chỉ sinh trong hàm nghiệp vụ (R-CRM-27); Admin cũng không còn Tạo ở hai phân hệ này. Luật "ADMIN giữ quyền Quản trị" chỉ bảo vệ phân hệ Quản trị nên không bị ảnh hưởng.
- Kiểm thử: `supabase/tests/database/021_ma_tran_quyen_phien_ban_4.test.sql`; các bài đếm quyền của 017, 018 đã chỉnh theo.


## Ghi bù lịch sử quyền (migration 806, 08/12/2026)
Các migration 626, 683, 690, 704, 709 ghi thẳng bảng quyền nên lịch sử thiếu 11 ô. Migration 806 thêm một phiên bản ghi bù (chỉ thêm dòng lịch sử, không đổi quyền). Từ nay migration đổi quyền phải gọi `app.save_permission_matrix`.

## Kế toán vắng: gán tạm vai trò ACCOUNTANT
Từ 26/11/2026 (R-HT-01, migration 683) Admin duyệt được việc tiền nên tự duyệt thay được, mỗi lần ghi nhật ký Admin duyệt.
Muốn giao cho người khác làm thay khi kế toán vắng:
1. Admin vào quản trị tài khoản, thêm vai trò `ACCOUNTANT` cho người làm thay (giữ vai trò cũ của họ). Người đó phải
   bật xác thực hai bước (ACCOUNTANT bắt buộc) rồi mới duyệt được.
2. Kế toán về: Admin bỏ vai trò `ACCOUNTANT` của người làm thay; mọi phiên của người đó bị đăng xuất, quyền duyệt mất ngay.
3. Cả hai lần gán, bỏ đều ghi nhật ký thao tác (`app.user_role`: ai, lúc nào); phiếu thu (làm ở giai đoạn sau) sẽ ghi người duyệt.

**Chốt lại 12/10/2026 (R-HT-01):** cách này giữ nguyên, thêm yêu cầu gán tạm **có thời hạn** (hết hạn tự tắt vai trò, thu hồi
phiên). Phần thời hạn chưa có trong code, làm ở bước 4 (mục B17 của `docs/nghiep-vu/doi-chieu-luat-1210.md`).

Admin có thể tự gán `ACCOUNTANT` cho mình; luật "giữ ADMIN cuối cùng" vẫn áp: bỏ `ACCOUNTANT` được, bỏ `ADMIN` mà không
còn ADMIN khác thì bị chặn.

## Quản lý trực tiếp và người duyệt (migration `20261019000036`, R-HT-06)
Cột `app.user_account.manager_id`: quản lý trực tiếp của nhân viên (tuỳ chọn). Chỉ Admin (đã qua hai bước) đổi, qua `app.set_manager`; ghi thẳng cột bị chặn (`HMT_LUAT_LOI`). Có nhật ký thao tác. Quản lý nghỉ việc (khoá) thì cột giữ nguyên, Admin duyệt thay đơn.

| Hàm | Việc | Ai gọi |
|---|---|---|
| `app.set_manager(người, quản lý hoặc null)` | Đặt hoặc bỏ quản lý trực tiếp. Chặn: tự làm quản lý (`HMT_QUAN_LY_TU_THAN`), vòng (`HMT_QUAN_LY_VONG`), học sinh hoặc tài khoản khoá (`HMT_QUAN_LY_SAI`) | Admin (màn Người dùng QT-01 khi dựng) |
| `app.approval_route(người lập, cơ sở chứng từ, loại 'DON' hoặc 'PHIEU_THU')` | Đường duyệt lúc trình (migration 083, R-V2-12): Trưởng cơ sở lập → `TU_DUYET` (chính mình); có quản lý → `QUAN_LY`; chưa có quản lý mà cơ sở có Trưởng cơ sở đang hoạt động → `TRUONG_CS` (người duyệt chốt để trống, mọi Trưởng cơ sở của cơ sở duyệt được); cơ sở chưa có Trưởng cơ sở nào → lỗi `HMT_KHONG_CO_QUAN_LY` | Hàm trình đơn, phiếu thu, `get_order` |
| `app.can_approve_as_manager(người lập, loại 'DON' hoặc 'PHIEU_THU', người duyệt đã chốt)` | Người đang đăng nhập có duyệt được ở bước quản lý không: người duyệt đã chốt lúc trình (hoặc tính theo hiện tại nếu chưa chốt); riêng **đơn**, Admin (đã qua hai bước) duyệt thay; **phiếu thu** từ 26/11 Admin duyệt thay được (R-HT-01, migration 683) | Hàm duyệt (P5) |
| `app.is_branch_manager_at(người, mô-đun, cơ sở)` | Có phải Trưởng cơ sở đang hoạt động, có quyền Duyệt ở cơ sở đó không (migration 083). `can_approve_as_manager` nhận thêm route và cơ sở của chứng từ: route `TRUONG_CS` thì mọi Trưởng cơ sở của cơ sở duyệt được; ai duyệt trước thì có hiệu lực, người sau gặp lỗi sai trạng thái. Hàng chờ `list_orders` (waiting_me), `export_orders`, `list_receipts` (waiting_manager) tính cả chứng từ `TRUONG_CS` của cơ sở mình | Hàm duyệt, từ chối, huỷ đơn; duyệt, từ chối phiếu thu |

Người duyệt **chốt lúc trình** (Q-P5, đã vào R-HT-06; phiếu thu: từ 26/11 Admin duyệt thay được, thay Q-P8, R-TIEN-01): hàm trình ghi người duyệt vào đơn; đổi quản lý sau đó không đổi người duyệt đơn đã trình. Chưa có bảng đơn, phiếu thu nên các hàm trên chờ P5 gọi. Kiểm thử: `supabase/tests/database/028_quan_ly_truc_tiep.test.sql`.

## Token và RLS
- Hook `app.custom_access_token_hook` ghi vào token: vai trò, cơ sở, cổng được vào, cổng chỉ xem, cần hai bước,
  phải đổi mật khẩu. Tài khoản bị khoá: hook từ chối cấp token.
- RLS không tin token cho trạng thái khoá: mỗi lần đọc kiểm `app.user_account` → khoá xong token cũ mất tác dụng ngay.
- Thu hồi phiên: token ghi `hmt_session_version`; RLS so với `app.user_account.session_version`. Khoá, bỏ bớt vai trò,
  đổi cơ sở → `app.revoke_user_sessions` tăng số này (mọi token cũ chết ngay) và xoá phiên ở Supabase Auth
  (không làm mới được, phải đăng nhập lại, lúc đó token mang vai trò, cơ sở mới). Chỉ thêm vai trò thì không đăng xuất.
- Luôn còn ít nhất một ADMIN hoạt động (vai trò ADMIN bật, tài khoản không khoá): trigger chặn khoá hay bỏ vai trò
  ADMIN cuối cùng ở mọi đường sửa (`HMT_ADMIN_CUOI_CUNG`).
- Danh mục, Cài đặt, công tắc: người đã đăng nhập (đủ điều kiện) đọc; ghi chỉ qua hàm, cần `ADMIN/SUA`.
- Nhật ký thao tác: chỉ ADMIN đọc. Tài khoản, vai trò, nhật ký đăng nhập: theo quyền `ACCOUNT · Xem` (ADMIN toàn hệ
  thống, Trưởng cơ sở cơ sở mình). Nhật ký xuất file: ADMIN và người có quyền xem Báo cáo. Không ai sửa, xoá nhật ký.
- Xoá cứng: chỉ ADMIN qua `app.admin_hard_delete` (bản ghi nhập nhầm), bắt buộc lý do, nhật ký chép cả dòng + lý do.

| Hàm | Làm gì | Ai gọi |
|---|---|---|
| `app.current_roles()`, `app.current_branch_id()` | Vai trò, cơ sở của người đang gọi | RLS, hàm |
| `app.current_user_active()` / `current_user_ready()` | Còn hoạt động / đủ điều kiện (không khoá, đã đổi mật khẩu, đủ hai bước) | RLS |
| `app.mfa_satisfied()` | Vai trò bắt hai bước đã xác thực hai bước | RLS |
| `app.permission_scope(phân hệ, hành động)` | Phạm vi rộng nhất được cấp | RLS, hàm |
| `app.has_permission(phân hệ, hành động)` | Có quyền không | RLS, hàm |
| `app.can_see_branch(phân hệ, hành động, cơ sở)` | Được thao tác dữ liệu cơ sở đó không | RLS |
| `app.save_permission_matrix(phiên bản đang xem, danh sách ô đổi, [ghi chú])` | Lưu nhiều ô quyền thành MỘT phiên bản mới, hiệu lực ngay (ô: vai trò, phân hệ, hành động, phạm vi hoặc null = bỏ quyền); ghi chú tuỳ chọn của phiên bản | Admin (màn QT-05) |
| `app.permission_current_version()` | Số phiên bản hiện hành | Màn QT-05 |
| `app.set_permission(vai trò, phân hệ, hành động, phạm vi)` | Sửa một ô; **hàm nội bộ**, giao diện không gọi được (từ PR 6d) | Migration, kết nối thẳng DB |
| `app.log_export(phân hệ, bộ lọc, số dòng)` | Ghi nhật ký xuất file | Giao diện trước khi xuất |
| `app.admin_hard_delete(bảng, id, lý do)` | Xoá cứng bản ghi nhập nhầm | Admin |
| `app.login_precheck`, `app.login_record` | Kiểm khoá, ghi lần đăng nhập | Edge Function `login` |
| `app.revoke_user_sessions(người)` | Thu hồi mọi phiên (token cũ chết, xoá phiên Auth) | Hàm quản trị tài khoản |
| `app.active_admin_count()` | Số ADMIN còn hoạt động | Trigger giữ ADMIN cuối cùng |
| `app.remember_temp_password(người)` | Ghi mã băm mật khẩu tạm vào bảng riêng | Hàm quản trị tài khoản |

## Quản trị tài khoản
Edge Function `admin-users` (khoá secret chỉ nằm trong Supabase secrets), gọi bằng token của Admin; mỗi việc gọi hàm DB
kiểm quyền `app.assert_account_admin()`:

| Việc | Hàm DB | Ghi chú |
|---|---|---|
| Tạo tài khoản (có tên đăng nhập, kiểm dạng, trùng; Edge Function sinh mật khẩu tạm trả một lần) | `app.admin_create_account` | Cấp mã NV/GV/TG mới hoặc giữ mã cũ; học sinh bắt buộc mã HS; bắt đổi mật khẩu lần đầu |
| Đổi vai trò | `app.admin_set_roles` | Ít nhất một vai trò; bỏ bớt vai trò thì đăng xuất mọi phiên; không bỏ ADMIN cuối cùng |
| Đổi cơ sở | `app.admin_set_branch` | Đăng xuất mọi phiên |
| Khoá / mở khoá | `app.admin_set_locked` | Bắt buộc lý do; không tự khoá mình; không khoá ADMIN cuối cùng; đăng xuất mọi phiên; Supabase Auth cấm đăng nhập |
| Đặt lại mật khẩu | `app.admin_mark_password_reset` | Bắt đổi lần đầu |
| Thu hồi phiên (24/10, Đ49) | `app.admin_revoke_sessions` | **Gọi thẳng hàm DB bằng token Admin, không qua Edge Function.** Token cũ chết, xoá phiên Auth; không dùng cho chính mình (`HMT_THAO_TAC_CHINH_MINH`, Đ50); không có tài khoản học sinh |
| Đặt lại hai bước (24/10, Đ49) | `app.admin_reset_mfa` | **Gọi thẳng hàm DB bằng token Admin.** Xoá thiết bị hai bước ở `auth.mfa_factors`, thu hồi phiên; ghi `mfa_reset_at`, `mfa_reset_by` (nhật ký thao tác ghi ai, lúc nào). Người thuộc vai trò bắt buộc hai bước (Admin, Kế toán) phải thiết lập lại ở lần đăng nhập sau: chưa xong thì mọi RLS đóng (cần mức xác thực hai bước) và giao diện đưa về `/thiet-lap-hai-buoc` (bài `auth.spec.ts`). Người khác không bị buộc. Không dùng cho chính mình |

Đọc, xuất (QT-01, QT-02; 24/10): `app.list_users` (lọc vai trò, cơ sở, trạng thái, loại NV/GV/TG, tìm tên/email/mã; phân trang ở máy chủ; không có học sinh), `app.get_user` (thông tin, vai trò, quản lý trực tiếp, số thiết bị hai bước, lịch sử đăng nhập gần đây, số dòng theo tham số `user_login_history_rows`), `app.export_users` (**chỉ Admin**, Đ45: mã NV/GV/TG, tên, email đăng nhập, vai trò, cơ sở, trạng thái; không mật khẩu, không dữ liệu hai bước; ghi nhật ký xuất, tối đa `export_max_rows`). Mọi hàm kiểm quyền Quản trị (Xem, Xuất) đã xác thực hai bước.

**Thử quyền ghi bảng Auth trên hmt-staging:** `scripts/staging-probe-auth.sql` chạy trong giao dịch hoàn tác ở bước "Thử quyền ghi bảng Auth" của `deploy-staging.yml` (sau khi áp migration); không đạt thì cảnh báo (không chặn lượt triển khai) để quay lại Edge Function.

Admin đầu tiên của bản chạy thật: anh Trường tạo bằng workflow `bootstrap-admin` ở `hmt-deploy` (xem `deploy/README.md`).

## Thành viên cơ sở (Code C, 13/12/2026, migration 861; PR 1 trong 5, 861–865)
Anh duyệt 13/12 22:53. Nhân sự thiếu nên một người thao tác dữ liệu của nhiều cơ sở (ví dụ sale CS4 gọi số CS2). Mỗi cơ sở là một «kênh»; Admin thêm nhân sự vào kênh, không thời hạn; **vai trò không khác theo cơ sở**. Kiểm thử: `861_thanh_vien_co_so.test.sql`.
- **Bảng** `app.branch_member` (người, cơ sở, Bật/Tắt). Cơ sở chính (`user_account.branch_id`) luôn là thành viên và **không lưu dòng**. Gỡ thành viên là Tắt, không xoá.
- **`app.my_branch_ids()`**: cơ sở chính (theo token) + thành viên Bật còn hoạt động. Tra bảng trực tiếp, **không đưa vào token**: thêm, gỡ có hiệu lực ngay, không phải đăng nhập lại. Gọi dạng `(select app.my_branch_ids())`. `app.current_branch_id()` vẫn là «cơ sở chính» (mặc định khi tạo mới, công tắc tính năng).
- **`app.user_in_branch(người, cơ sở)`**: người thuộc cơ sở (chính hoặc thành viên Bật). Chỉ hàm nghiệp vụ gọi (mig 863 trở đi, danh sách người phụ trách, người duyệt); người đăng nhập không gọi thẳng được.
- **`app.admin_set_branch_members(người, {mã cơ sở})`**: Admin (đã xác thực hai bước) lưu cả danh sách một giao dịch; cơ sở chính trong danh sách bị bỏ qua; chỉ ghi dòng đổi. Lỗi: `HMT_KHONG_TIM_THAY`, `HMT_THANH_VIEN_CHI_NHAN_SU` (tài khoản học sinh, phụ huynh), `HMT_DANH_MUC_KHONG_CO`.
- **`app.get_user_branch_members(người)`**: danh sách thành viên cho hồ sơ QT-02 (Admin xem hoặc chính người đó).
- **Giao diện** QT-02 (hồ sơ người dùng): mục «Thành viên cơ sở» trong Hành động (hộp thoại cạnh «Đổi cơ sở», chọn nhiều bằng ô chọn nhiều có sẵn) và dòng «Thành viên cơ sở» ở phần Phân quyền. Ẩn với tài khoản học sinh, phụ huynh.
- **Mig 862 (PR 2/5): hàm quyền dùng chung và chính sách RLS.**
  - `app.in_my_branches(cơ sở)` thay cho «cơ sở is not distinct from current_branch_id()» (giữ nghĩa null).
  - Viết lại 5 hàm: `can_see_branch`, `can_see_branch_wide`, `test_scope_ok`, `assert_session_access`, `can_submit_receipt`.
  - Đổi **40 chính sách RLS** bằng `alter policy`: «branch_id = (select current_branch_id())» thành «branch_id = any ((select my_branch_ids())::uuid[])». Bản đang chạy lấy từ `pg_policies` (nhiều chính sách đã đổi bằng `alter policy` ở migration sau, không lấy được từ file cũ). Migration tự kiểm: sau khi vá không còn chính sách nào so `current_branch_id` (lệch thì dừng).
  - `in_my_branches` luôn trả đúng/sai chắc chắn (không null) như phép «is not distinct from» cũ.
  - Lưu ý hiệu năng: `= any(mảng)` không dùng được quét chỉ mục có thứ tự như phép so bằng, nên truy vấn thẳng bảng (không qua hàm) của người MỘT cơ sở chậm hơn trên bảng lớn. Màn dùng hàm `rpc` nên chỉ chính sách bị ảnh hưởng; ở mig 863–865 hàm danh sách giữ phép so bằng cho người một cơ sở.
- **Mig 863 (PR 3/5): nhóm CRM** (26 hàm: danh sách, bảng Kanban, đếm nhóm, xuất, chi tiết của lead, cơ hội, lịch hẹn, phiếu test, upsale; gộp trùng; người giao việc, giáo viên chấm, kiểm tra người phụ trách).
  - Thân hàm lấy từ bản đang chạy (`pg_get_functiondef`). «branch_id = cơ sở chính» thành điều kiện trên mảng `v_my_branches`: **một cơ sở thì giữ phép so bằng** (giữ quét chỉ mục), từ hai cơ sở dùng `any`; so «khác cơ sở mình» thành `app.in_my_branches`.
  - Mặc định khi tạo mới, tham số cài đặt theo cơ sở, công tắc tính năng, nhật ký xuất: vẫn là cơ sở chính.
  - Người thuộc cơ sở (chọn người phụ trách, giáo viên chấm, `assert_staff_in_branch`) = cơ sở chính hoặc thành viên (`app.user_in_branch`).
  - Gộp trùng: hai bản ghi phải cùng một cơ sở và thuộc cơ sở mình (như cũ: khác cơ sở thì chỉ Admin gộp).
- **Mig 864 (PR 4/5): Bán hàng, Thu chi, Cấu hình giá** (19 hàm: danh sách, đếm nhóm, xuất của đơn, báo giá, phiếu thu, tiền vào, phiếu chi, công nợ; chi tiết phiếu chi, lịch sử công nợ; «việc chờ duyệt»; người nhận tiền). Cách vá như mig 863. **Chốt tiền không đổi**: không tự duyệt, phiếu thu do Kế toán duyệt, đơn do quản lý trực tiếp duyệt (theo vai trò, người tạo, `manager_id`, không theo cơ sở); Kế toán có phạm vi toàn hệ thống nên không phụ thuộc thành viên.
- **Mig 865 (PR 5/5): Đào tạo, Quản trị, Báo cáo, người thuộc cơ sở** (59 hàm: ghi danh, lớp, buổi, học sinh, ticket, Việc của tôi, bài tập, báo cáo; người duyệt, người nhận việc, giáo viên trong buổi).
  - Cách vá như 863, 864. «Người thuộc cơ sở» (`user_account.branch_id = X`) thành `app.user_in_branch(người, X)`: `user_can_at_branch`, `ticket_task_next_approver`, `user_can_execute_ticket_task`, danh sách người phụ trách ticket, upsale, đổi người dạy trong buổi, tuỳ chọn mở lớp. Nhờ vậy Trưởng cơ sở là thành viên cơ sở khác được tính là người duyệt, người thực hiện ở cơ sở đó.
  - Báo cáo: phạm vi hẹp xem **mọi cơ sở của mình** khi không chọn cơ sở; chọn một cơ sở thì cơ sở đó phải thuộc mình (người một cơ sở giữ nguyên phép so bằng). Báo cáo giờ dạy tháng đã chốt lọc theo mã cơ sở của mình.
  - **Giữ nguyên (cơ sở chính)**: mặc định tạo mới, công tắc tính năng, cổng Giáo viên (`teacher_ticket_*`), hàm cấp tài khoản và đăng nhập.
- Chốt anh 13/12: danh sách mặc định «Tất cả cơ sở của tôi»; Trưởng cơ sở là thành viên cơ sở khác đủ quyền duyệt ở cơ sở đó (luật tách người tạo, người duyệt vẫn giữ); báo cáo, xuất file gồm mọi cơ sở là thành viên.

## Tài khoản giả (thử nghiệm, local, CI)
`npm run db:seed-users` (`scripts/seed-users.ts`): 14 tài khoản `@thu.hoamatoan.invalid` ở CS1 và CS5, mỗi vai trò ít nhất
một (hai Admin: `admin.cs1`, `quantri.cs5`), thêm `kiem.cs5` (BM + SALES), `khoa.cs5` (bị khoá), học sinh `HS900001` (phải đổi mật khẩu). Mật khẩu chung lấy từ
biến `SEED_PASSWORD`, không ghi trong repo. Script từ chối chạy nếu DB không có dữ liệu giả (chặn chạy nhầm trên bản chạy thật).

## Cần chốt ở giai đoạn 3
- **Giáo viên, trợ giảng xem được trường nào của học sinh, phụ huynh.** Ma trận hiện chỉ cho Xem `STUDENT` trong phạm vi
  Được phân công (học sinh lớp mình), chưa chia theo trường; GĐ0 chưa có bảng học sinh, phụ huynh.
  Đề xuất: giáo viên thấy tên, mã HS, lớp, khối, trường học, ghi chú học tập; **không thấy số điện thoại, địa chỉ,
  email của phụ huynh** (liên lạc phụ huynh qua CSKH). Cách làm: giáo viên đọc qua view hoặc hàm chỉ có các trường được
  phép, không đọc thẳng bảng. Anh chốt khi làm GĐ3.

## Soát bảo mật (10/10/2026)
Soát lần 1 trên PR #7. Mỗi lỗi có bài tái hiện trong `supabase/tests/database/008_soat_bao_mat.test.sql`,
`supabase/functions/_shared/cors-rules.test.ts`, `scripts/check-isolation.test.ts` (trước khi sửa đỏ, sau khi sửa xanh).
Sửa ở migration `20261010000014_sua_loi_soat_bao_mat.sql`.

| Mã | Lỗi | Cách sửa |
|---|---|---|
| C1 | Mã băm mật khẩu tạm đọc được qua API (Trưởng cơ sở đọc của nhân viên cùng cơ sở), nằm trong nhật ký thao tác | Bảng riêng `app.user_temp_password`, không ai đọc qua API, không ghi nhật ký; ghi qua `app.remember_temp_password` |
| C2 | Gọi thẳng Supabase Auth thì lách khoá tạm | Hook từ chối cấp token khi đang khoá tạm; bật Turnstile, giới hạn theo IP (`docs/van-hanh/chong-do-mat-khau.md`) |
| T1 | ADMIN chưa xác thực hai bước (Kế toán không còn bắt từ A-23-27) đọc, ghi được ghi chú mọi cơ sở | `can_see_note_target` đòi đủ hai bước như `has_permission` |
| T2 | Tài khoản bị khoá huỷ được ghi chú của mình bằng token cũ | `cancel_note` đòi tài khoản còn dùng được |
| T3 | Hàm mới trong `app` mặc định ai cũng chạy được, kể cả khách | Thu quyền mặc định ở mức toàn cục; hàm nào cần thì `GRANT` rõ |
| T4 | Khi đang khoá tạm, mỗi lời gọi ghi một dòng nhật ký (không qua Turnstile) → làm đầy DB | Mỗi tên đăng nhập chỉ ghi một dòng `KHOA_TAM` mỗi đợt khoá |
| L1 | Quyền xem tài khoản, nhật ký đăng nhập viết cứng vai trò Trưởng cơ sở | Phân hệ mới `ACCOUNT` trong ma trận; policy đọc qua `can_see_branch('ACCOUNT', 'XEM', …)` |
| L4 | Bản chạy thật nhận gọi từ trang xem trước của thử nghiệm | Chỉ bật khi `HMT_ALLOW_STAGING_PREVIEWS=true` (CI đặt cho thử nghiệm) |
| L5 | Bài kiểm cách ly chưa thử token Cloudflare; token hết hạn hay mã project gõ sai vẫn xanh | `scripts/check-isolation.sh`: mỗi khoá thử hai chiều, kiểm mã project có thật |

**S1 (phát hiện trên thử nghiệm sau khi gộp, 10/10/2026).** Edge Function `login` gọi Supabase Auth bằng khoá secret, mà
Supabase Auth bỏ qua Turnstile với lời gọi bằng khoá secret, nên mã chống máy giả vẫn qua. Sửa: Function tự kiểm mã với
Cloudflare (`supabase/functions/_shared/captcha.ts`, gửi kèm IP thật) trước mọi bước khác; mã sai thì dừng, không đếm khoá
tạm, không ghi nhật ký; thiếu khoá `HMT_TURNSTILE_SECRET` thì từ chối đăng nhập. Bài kiểm: `captcha.test.ts`, và bước
"Kiểm Edge Function login chặn mã chống máy giả" trong Deploy staging (gọi bản thử nghiệm thật).

**Khoá tạm là lớp bảo vệ thứ hai.** Khoá công khai (publishable) cho phép gọi thẳng Supabase Auth, không qua Edge
Function `login`, nên lần sai ở đường đó không được đếm, không vào `app.login_event` (gói Free không có hook kiểm mật
khẩu). Lớp chính: **Turnstile** (mỗi lần thử cần một mã chống máy), **giới hạn đăng nhập theo IP** của Supabase Auth, và
**xác thực hai bước** cho ADMIN (Kế toán không bắt từ A-23-27). Hook chặn cấp token khi đang khoá tạm, nên đoán đúng mật khẩu trong lúc khoá
cũng không vào được.

**Chấp nhận (L3):** `get_setting*`, `feature_enabled` là `security definer`, nên tài khoản bị khoá còn token cũ vẫn đọc
được tham số Cài đặt và công tắc. Lý do chấp nhận: đây là tham số vận hành (số ngày, phần trăm, bật/tắt), không có dữ liệu
cá nhân hay tiền của ai; token cũ hết hạn sau tối đa một giờ và không làm mới được; hàm nghiệp vụ dùng các tham số này sẽ
tự kiểm quyền người gọi.

**Còn phải làm:**
- **T5 xong (10/10/2026, thử trên hmt-staging bằng Edge Function `ip-check`).** `cf-connecting-ip` luôn là IP thật; gửi kèm
  `CF-Connecting-IP` giả thì Cloudflare chặn cả yêu cầu (error 1000). `x-forwarded-for` bị hạ tầng viết lại: giá trị giả bị
  bỏ, phần tử đầu là IP thật. `True-Client-IP`, `Forwarded`, `X-Envoy-External-Address` đi nguyên từ người gọi (giả được),
  HMT không dùng. Kết luận: `clientIp` (ưu tiên `cf-connecting-ip`, rồi phần tử đầu `x-forwarded-for`) đúng trên Supabase,
  không cần sửa. `ip-check` giữ lại để thử lại khi Supabase đổi hạ tầng; chỉ trả lời trên thử nghiệm.

## Phiên bản ma trận quyền (PR 6d)
- `app.permission_version` (số phiên bản liền nhau, người lưu, giờ lưu, số ô đổi) và `app.permission_change` (ô đổi: vai trò,
  phân hệ, hành động, phạm vi cũ → mới; rỗng = không có quyền). Chỉ thêm, không sửa, không xoá; chỉ Quản trị đọc.
- Phiên bản 1 là "Khởi tạo" (ma trận lúc triển khai). Mỗi lần Lưu là một phiên bản, có hiệu lực ngay, không hẹn ngày; lịch sử
  chỉ xem, không khôi phục.
- Lưu gửi kèm số phiên bản đang xem. Có người vừa lưu thì báo `HMT_PHIEN_BAN_CU`, không ghi đè. Không có ô đổi thật thì
  `HMT_KHONG_CO_THAY_DOI`, không tạo phiên bản. Một ô sai thì hoàn tác cả lần lưu.
- Admin không bỏ được quyền Quản trị của vai trò ADMIN (luật thêm ở PR 6e, xem mục Tách phân hệ quyền).

## Việc phải làm trước giai đoạn 4 (học sinh, phụ huynh dùng thật)
- **L2.** Hiện mọi người đã đăng nhập (kể cả học sinh, giáo viên) đọc được toàn bộ ma trận quyền, Cài đặt (trần chiết
  khấu, phí hoàn…), phòng mọi cơ sở, ghi chú phòng và cơ sở của cơ sở mình. Trước GĐ4: học sinh, phụ huynh chỉ đọc danh
  mục cần cho cổng Học tập; không đọc ma trận quyền, Cài đặt nội bộ, ghi chú; giáo viên không đọc ghi chú cơ sở trừ khi
  được cấp. Làm bằng policy theo ma trận (như L1), có bài kiểm thử từng vai trò.

## Ma trận phiên bản 5: Xuất báo giá (P5a-DB0, Đ105, migration `20261025000044`)
- Sale, CSKH bỏ Xuất báo giá (2 ô); vẫn Xem (in báo giá của mình, R-TIEN-08).
- Kế toán thêm Xem và Xuất báo giá, toàn hệ thống (2 ô; Xuất đi kèm Xem, chỉ đọc).
- Xuất đơn và phiếu thu đã đúng: chỉ Trưởng cơ sở (cơ sở mình), Kế toán, Admin.
- Bản đồ màn hình ghi BH-01 cho Sale, CSKH có Xuất: vênh, sửa theo Đ105.

## Ma trận phiên bản 6: Huỷ đơn hàng của Sale, CSKH (QĐ-Đ204, migration `20261027000050`)
- Sale, CSKH có Huỷ đơn hàng (`SALES_ORDER`), phạm vi cơ sở (2 ô, từ Không sang Có). Duyệt và Xuất không đổi.
- Hàm huỷ đơn (P5a-DB1b) chỉ cho Sale, CSKH huỷ đơn Nháp do chính mình lập; đơn Đã trình, Đã duyệt do người duyệt đã chốt lúc trình huỷ, Admin thay khi vắng (Đ202).

## T1 (04/11/2026, migration 064; Đ286, spec 04 mục 14)
- **Ba vai trò mới** MARKETER, MARKETING_MANAGER, MARKETING: phạm vi tất cả cơ sở; quyền sao từ SALES (ô phạm vi cơ sở đổi thành tất cả cơ sở), ma trận phiên bản 7. Anh chỉnh quyền sau trong màn Phân quyền. Không có vai trò OPERATIONS.
- **Hồ sơ phụ huynh** (`parent_read`): ai có quyền xem phụ huynh (phạm vi nào cũng được) xem được mọi hồ sơ phụ huynh, không giới hạn theo cơ sở (R-V2-05). Học sinh giữ theo ma trận.
- **CS3** là cơ sở dạy học thường (`app.branch.is_office = false`): có phòng, lớp, học sinh; hiện ở ô chọn cơ sở, tên cơ sở trang đăng nhập và công tắc tính năng. Cơ sở đang có phòng học vẫn không đổi lại thành văn phòng.
- **`app.suggest_username(họ tên)`** (nội bộ, không mở cho API): tên + chữ cái đầu họ và tên đệm, không dấu; trùng thì thêm số (Nguyễn Văn An thành `annv`, `annv1`, `annv2`). Dùng khi tạo tài khoản và nạp Người dùng. Chưa nối vào màn đăng nhập (đăng nhập hiện theo email).
- **Xuất file** không đổi: vẫn do ma trận quyết định (R-V2-06); mặc định chỉ Admin có Xuất Phụ huynh, Học sinh, Lead, Cơ hội; anh cấp thêm trong màn Phân quyền.
- Chưa làm: danh sách cơ sở theo từng người (CS1, CS5…). Quyền theo cơ sở hiện lấy từ một cơ sở chính của tài khoản và phạm vi của vai trò (Toàn hệ thống hoặc Cơ sở); thêm danh sách cơ sở phải sửa nhiều chính sách RLS, làm thành PR riêng sau khi anh duyệt cách làm.


## Tên đăng nhập và Sửa email (migration 074, anh chốt 06/11: Q-M1, Q-M4)

- Cột `app.user_account.username`: viết thường không dấu, duy nhất không phân biệt hoa thường, **không đổi sau khi đã có**; tài khoản đã nạp lấy từ `legacy_ref`. Đăng nhập vẫn bằng email; đăng nhập bằng tên đăng nhập làm sau, chạy song song.
- `app.check_account_fields(tên đăng nhập, email)` (Admin): báo trùng ngay ở ô khi tạo người dùng, sửa email; không ghi gì.
- `app.admin_set_username(user, tên)` (Admin): đặt MỘT lần cho tài khoản chưa có (ví dụ Admin tạo bằng Bootstrap admin). Edge Function `admin-users`, thao tác `set_username`.
- `app.admin_change_email_check` rồi `app.admin_change_email_apply` (Admin): Sửa email của **người khác** (không tự đổi), tài khoản nhân sự (không áp dụng cho học sinh), email mới đúng dạng và không trùng; đổi xong thu hồi mọi phiên, nhật ký ghi email cũ và mới; tên đăng nhập giữ nguyên. Edge Function `admin-users`, thao tác `set_email`: kiểm, đổi ở Supabase Auth, áp dụng ở DB, nếu DB trượt thì trả email cũ cho Auth. Luật chính thức (mã R-HT-12) ghi vào spec ở PR tài liệu.
- `app.get_account_form_defaults()` (Admin): tên miền email quy ước từ tham số `import_user_email_domain` (không viết cứng ở giao diện).
- Tạo người dùng (QT-03): Edge Function `create` không nhận mật khẩu thì sinh mật khẩu tạm (cùng độ dài, chính sách như nạp), trả một lần cho hộp K4g, không lưu, không ghi nhật ký.

## Chốt chặn Admin không duyệt tiền (migration 455, sửa Q1 của Soát)
> **26/11/2026:** luật này đã đổi. Admin hệ thống duyệt được việc tiền (migration 683, xem `admin-du-quyen.md`); các câu «Admin không duyệt» trong tài liệu này là luật cũ. Vai khác không đổi.

Trigger `permission_admin_no_money_approval` trên bảng quyền chặn mọi đường ghi ô ADMIN × Kế toán · Duyệt đang bật (hàm lưu ma trận, `set_permission`, SQL): lỗi `HMT_CHI_KE_TOAN_DUYET_TIEN` (R-HT-01). Admin tạm gán vai trò Kế toán cho người cụ thể vẫn là việc cố ý, không nằm trong ma trận ADMIN.

### Q1b (cập nhật migration 455)

Danh sách cho phép thay cho chặn riêng ADMIN: ô Kế toán · Duyệt chỉ vai trò Kế toán được có (`HMT_CHI_KE_TOAN_DUYET_TIEN`). Thêm chốt cùng người không duyệt cả hai bước của phiếu thu, hoàn phí, dừng học (`HMT_CUNG_NGUOI_DUYET_HAI_BUOC`, R-TIEN-01).

## Học sinh không đọc cấu hình nội bộ (migration 466, Soát R2)

- `app.is_staff()`: người gọi có vai trò mà cổng gồm `crm` hoặc `gv`. Chính sách đọc của `setting_branch`, `code_format`, `room`, `note_target` chỉ nhân viên.
- `permission`, `role`: nhân viên đọc đủ; Học sinh chỉ đọc dòng của chính vai trò mình. `setting_def`: Học sinh chỉ đọc khoá `student_idle_logout_minutes`. `catalog`, `catalog_item`: Học sinh chỉ đọc môn, khối, cấp độ, loại buổi, trạng thái điểm danh (`app.student_visible_catalog`).
- `app.student_portal_config()`: cấu hình tối thiểu cho cổng `/hoc` (giờ tự đăng xuất, các danh mục hiển thị) trong một lần gọi.
- **Giữ nguyên có chủ đích:** `branch`, `academic_year`, `holiday` và `feature_flag` (giao diện nạp công tắc cho mọi cổng; thu hẹp cần sửa giao diện, làm ở đợt cổng Học tập).

### R2b (migration 467): `get_setting` và Học sinh

`app.get_setting` (và `_int`, `_numeric`, `_bool` gọi lại nó) báo `HMT_KHONG_CO_QUYEN` khi phiên là người KHÔNG phải nhân viên (có vai trò, `is_staff()` sai) đọc khoá khác `student_idle_logout_minutes`, `list_page_size`, `list_page_size_default`, `list_page_size_max`. Nhân viên và nơi gọi không có phiên (hook đăng nhập, pg_cron, migration) đọc như cũ. `feature_enabled` giữ nguyên.


## Hai bước chỉ Admin (D41, 19/11/2026; A-23-27, 24/11/2026)

- **A-23-27 (migration 647, anh chốt 24/11/2026):** bắt hai bước chỉ cho ADMIN. Migration chỉ đặt cờ `require_mfa = false` cho ACCOUNTANT; không đổi giá trị tham số `mfa_required_enabled` (giữ tắt, Admin bật ở QT-09: staging sau khi Tester ĐẠT, prod bật riêng). Supabase không «nhớ thiết bị»: mỗi phiên đăng nhập mới là aal1 và phải nhập mã TOTP, kể cả máy đã có thiết bị. Admin chưa có thiết bị vào luồng đăng ký lần đầu `/thiet-lap-hai-buoc`. Kế toán chỉ cần mật khẩu; vì cờ gỡ nên token Kế toán không còn `hmt_mfa_optional` (mục «Hai bước» ở Hồ sơ không hiện cho Kế toán).
- Tham số `mfa_required_enabled` (BOOL, mặc định tắt, toàn hệ thống). Hàm duy nhất `app.mfa_required_for_role(vai_trò)` = cờ `require_mfa` của vai trò và tham số bật; `app.mfa_enforced()` đọc tham số.
- Dùng ở `app.mfa_satisfied()` (kiểm quyền ở DB) và hook token (`hmt_require_mfa`; thêm `hmt_mfa_optional` khi vai trò có cờ nhưng tham số tắt, để Hồ sơ vẫn cho cài thiết bị).
- Tắt: Admin, Kế toán đăng nhập bằng mật khẩu có đủ quyền theo ma trận, giao diện bỏ bước `/xac-thuc-hai-buoc`. Bật: bắt buộc aal2 như cũ. Bài pgTAP 472 kiểm cả hai trạng thái; bài cũ kiểm luật aal2 tự bật tham số.

## Mật khẩu mặc định và hạn mật khẩu tạm (migration 879, 15/12/2026; thẻ C-1512-MAT-KHAU-MAC-DINH bước 1)

- Khoá `default_password` (TEXT, mô-đun ADMIN): mật khẩu mặc định cho tài khoản mới và Đặt lại mật khẩu (anh Trường chốt 15/12: không gửi email). Giá trị đầu là chuỗi giữ chỗ `__CHUA_DAT__` (repo công khai, không để mật khẩu thật); Edge Function (bước 2) từ chối cấp tài khoản khi còn chuỗi giữ chỗ.
- **Chỉ Admin đọc:** chính sách `setting_def_read` loại khoá này với người không có `ADMIN · XEM`; `app.get_setting` báo `HMT_KHONG_CO_QUYEN` cho phiên nhân viên khác (nơi gọi không có phiên, như Edge Function dùng service_role, vẫn đọc được).
- **Nhật ký không chứa giá trị:** `app.tg_audit` ghi `["đã đổi","đã đổi"]` thay cặp cũ/mới; xoá cứng che cột value. Lịch sử QT-09 (`list_setting_history`) vì vậy chỉ hiện «đã đổi».
- Luật độ mạnh khi Admin lưu: theo `password_min_length` và `password_require_letter_digit` (`HMT_MAT_KHAU_YEU`).
- `temp_password_valid_days` (INT, mặc định 7 ngày). `app.temp_password_expired(user_id)`: tài khoản đang bị bắt đổi mật khẩu lần đầu và mật khẩu tạm (`user_temp_password.created_at`, đặt lúc cấp hoặc Đặt lại, xoá khi đổi mật khẩu) quá hạn. Dùng ở `app.login_precheck` (kết quả `HET_HAN_MAT_KHAU_TAM`) và hook `app.custom_access_token_hook` (từ chối cấp token, cả khi gọi thẳng Supabase Auth hay làm mới phiên): hook mới là chỗ chặn thật.

## Hàng chờ thư cấp tài khoản (migration 880, 15/12/2026; thẻ C-1512-MAT-KHAU-APPS-SCRIPT bước 1)

Nhân viên, giáo viên, trợ giảng nhận **liên kết đặt mật khẩu** qua email (Apps Script riêng của HMT); học sinh, phụ huynh không có email thật nên không vào hàng chờ này. Hàng chờ không lưu liên kết, mật khẩu hay địa chỉ email (liên kết sinh lúc gửi; email đọc từ tài khoản).

| Hàm / bảng | Ai gọi | Việc |
|---|---|---|
| `app.email_outbox` | Admin đọc (RLS); không ai ghi trực tiếp | Một dòng mỗi thư: loại `MOI`/`DAT_LAI`, trạng thái `CHO`/`DANG_GUI`/`DA_GUI`/`LOI`, số lần thử, mã lỗi ngắn |
| `app.queue_account_email(user, loại)` | Admin | Xếp thư; tài khoản học sinh, phụ huynh bị `HMT_EMAIL_KHONG_GUI_DUOC`; công tắc `email_outbox_url` TẮT thì bị `HMT_THU_DANG_TAT` (không xếp, để màn không hứa việc không xảy ra); mỗi người một thư đang chờ |
| `app.claim_email_outbox()` | Edge `send-account-link` (service_role) | Lấy thư đến hạn (khoá dòng, không gửi trùng), đánh dấu đang gửi |
| `app.finish_email_outbox(id, ok, lỗi, chờ phút)` | Edge `send-account-link` | Ghi kết quả; lỗi thì thử lại tăng dần, quá `email_outbox_max_attempts` thì dừng chờ Admin Gửi lại |
| `app.email_outbox_tick()` | pg_cron 10 phút | Gọi Function bằng pg_net khi có thư đến hạn; mặc định TẮT (`email_outbox_url = TAT`); mật khẩu dùng chung ở `app.email_outbox_secret` (đặt bằng `app.email_outbox_set_token`, chỉ chủ CSDL) |

Tham số: `email_outbox_url`, `email_outbox_batch` (20), `email_outbox_max_attempts` (5), `email_outbox_retry_minutes` (30).

## Sinh bù tên đăng nhập (migration 881, 15/12/2026; thẻ C-1512-TEN-DANG-NHAP)

- Lỗi sửa: `app.suggest_username` chỉ tránh trùng với `login_name` (email), nay tránh cả `username`.
- `app.backfill_missing_usernames()` (chỉ migration, chạy một lần lúc áp dụng): sinh bù `username` cho tài khoản nhân sự (không phải học sinh, phụ huynh) còn trống, theo R-V2-08. Mỗi tài khoản một lệnh sửa nên hai người trùng họ tên ra `annv1`, `annv2`. Họ tên không có chữ, hoặc tên sinh ra không đúng dạng (a-z đầu, 2 đến 40 ký tự) thì bỏ qua.
- `app.list_accounts_missing_username()` (Admin): danh sách tài khoản nhân sự còn trống để đặt tay bằng `app.admin_set_username` (chỉ đặt được khi đang trống). Chưa có nút «Đặt tên đăng nhập» ở menu Hành động của QT-03 (việc giao diện).

## Tên đăng nhập học sinh, phụ huynh theo số điện thoại (migration 883, 15/12/2026; anh Trường chốt 02:42 và 09:20)

Tài khoản **mới** của học sinh, phụ huynh: tên đăng nhập `HS` hoặc `PH` + số điện thoại của phụ huynh liên hệ chính (`student.parent_id`; phụ huynh thì số của chính họ), ví dụ `HS0968088598`; trùng số (anh chị em) thì thêm `-2`, `-3`. Mật khẩu ban đầu là tham số `default_password` (đọc ở Edge `admin-users`, chỉ Admin), **bắt buộc đổi lần đầu**; Edge không áp chính sách chữ+số cho HS/PH lúc cấp (ngoại lệ có chủ đích, mật khẩu mặc định đã đủ mạnh theo luật đặt tham số). Tài khoản cũ không đổi; đăng nhập bằng mã cũ (`HS000123`) vẫn chạy song song nhờ `app.resolve_external_login` (Edge `login` tra mã → tên đăng nhập thật).

| Hàm | Ai gọi | Việc |
|---|---|---|
| `app.admin_check_student_account(mã HS)`, `app.admin_check_parent_account(mã PH)` | Admin | Như trước, trả thêm `phone` (đã chuẩn hoá `+84`/`84` → `0`); không có số 10 chữ số hợp lệ thì `HMT_THIEU_SDT` (bỏ qua em, không bịa số) |
| `app.next_external_login(tiền tố, số, miền email)` | Admin | Tên đăng nhập chưa ai dùng: `HS0968088598`, rồi `-2`, `-3`… |
| `app.resolve_external_login(mã)` | Edge `login` (service_role) | Mã HS/PH cũ → `login_name` thật của tài khoản |

Đặt lại mật khẩu học sinh, phụ huynh cũng về `default_password` (bắt đổi lần đầu). Nhân viên không đổi.

## Ghi chú lý do khi đổi tham số (migration 974, QT-L3, 22/12)
- `app.set_setting(key, value, branch, note)` và `app.clear_setting_override(key, branch, note)` nhận ghi chú không bắt buộc, tối đa 500 ký tự (`HMT_GHI_CHU_QUA_DAI`).
- Ghi chú lưu ở `app.setting_change_note`, gắn đúng dòng `audit_log` của lần đổi (`audit_id`). Giá trị không đổi thì không có dòng nhật ký mới và không lưu ghi chú. Bảng không đọc thẳng được.
- `app.list_setting_history` trả thêm `note`. Hộp Sửa tham số có ô «Ghi chú lý do»; hộp xác nhận hiện lại ghi chú; lịch sử có cột Ghi chú.
- Kiểm thử: `supabase/tests/database/974_ghi_chu_doi_tham_so.test.sql`.
