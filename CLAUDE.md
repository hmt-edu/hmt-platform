# HMT Platform: luật làm việc cho Claude Code

Đầu mỗi phiên đọc docs/TIEN-DO.md, docs/quy-trinh-phoi-hop.md, docs/quy-tac-cung-cho-code.md, docs/ke-hoach/ke-hoach-17-11.md, và ba file docs/nhat-ky/ (chat.md, design.md, code.md).

File anh Trường đưa vào nằm trong `_inbox/` (không bao giờ commit; dùng xong thì xoá file). Gói thiết kế hiện hành (P0 khuôn chung, P1 đăng nhập, P2 cấu hình và phân quyền) ở `design/hmt-p0-p2/` (đọc `00_DOC_TRUOC.md` trước). **Canvas chuẩn từ 05/11/2026 (Đ293): `design/hmt-canvas-9933/`** (HMT Platform, **bản hiện hành v152 (23/11/2026)**; trong repo là bản nhập v150, 496 khung, chờ nhập v151, v152 (đổi tên vai trò, sửa khung đăng nhập DN); nền ban đầu v146 bản `1793854902-9933`, thay `6f57`; v146 = v68 anh Trường đã sửa và OK, bỏ hai ô thanh toán khỏi Đơn hàng) cùng **`design/hmt-canvas-abea/`** (HMT Bán hàng & Thu chi · bổ sung, **bản hiện hành v16 (23/11/2026)**; trong repo là bản nhập v15, 64 khung, chờ nhập v16 (đổi tên vai trò); thêm 4 khung BH02_sua kiểu chip, làm ở PR sau: Thu nợ đầu kỳ TC02_no_dau_ky_*; khung BH05 và TC02 về nút Sửa/Lưu/Huỷ, dòng thời gian, dòng chặn trình, Trưởng cơ sở duyệt, Tạo theo khuôn chung, chip Ưu đãi linh hoạt; khung có ở cả hai canvas thì bản bổ sung thắng; chỗ canvas vênh luật thì làm theo luật, xem `GHI_CHU_CHO_CODE.md` trong thư mục đó; số trong khung là số minh hoạ, không chép vào code hay test) cùng **`design/hmt-canvas-dc47/`** (HMT Quản trị và Nạp dữ liệu · bổ sung v2 Version 8, bản `1794124725-dc47`, 08/11/2026, thay `3066` đã xoá, trước đó `ca9b`: QT-18 Nhập dữ liệu, QT-02 Đặt lại mật khẩu, QT-03 Tạo người dùng và Sửa email, QT-07 Danh mục (11 khung), CH-01 Gói bán, CH-03 Bảng giá ô trống, QT-08 Cơ sở và phòng (7 khung), QT-09 Cài đặt tham số nghiệp vụ (9 khung); khung có ở cả hai canvas thì bản bổ sung thắng; chỗ vênh luật thì làm theo luật, xem `GHI_CHU_CHO_CODE.md` trong thư mục đó và `docs/nghiep-vu/doi-chieu-canvas-quan-tri-v2.md`) và **`design/hmt-canvas-9189/`** (Đào tạo và Giáo viên, **bản hiện hành v61 (24/11/2026, thêm CSN06c_hoan_phi_dt, sửa PH-04)**; trong repo là bản nhập v61, 467 khung; ghi chú V61 ở `GHI_CHU_V61_CHO_CODE.md`; nội dung trước đó 362 khung: GV-01..16, GV-07K, GV07X xuất nhận xét, BUOI-03, BUOI-07..09, LOP-08, bộ khuôn KG, Aftersale CSN01..09; **23 khung GV07b_*, GV08b_* là bản NHÁP, CHƯA LÀM: không làm**; GV-02, GV-04, GV-06, GV-08 làm theo luật R-V2-37 (GV-02 không hiện buổi quá hạn) và R-V2-35 (BTVN tuỳ giáo viên, không ô "không giao BTVN"), xem `GHI_CHU_9189_CHO_CODE.md` trong thư mục đó; `design/hmt-canvas-fcd1/` (bản v41 `1793782759-fcd1`, 04/11, thay `8a0d`) giữ để đối chiếu, không còn là bản hiện hành). **`design/hmt-hoc-tap-phu-huynh/`** (cổng Học tập HT 41 khung và Phụ huynh PH 29 khung, đăng từ canvas 9189 v53 đến v60, nhập ở #605; đọc `GHI_CHU_CHO_CODE.md` trong thư mục đó; số trong khung là minh hoạ) và **`design/hmt-canvas-1aab/`** (HMT 6 màn còn thiếu: CHUNG-15, BC-08, BC-09, CH-05, CH-06, CH-07; luật chốt 18/11 xem `GHI_CHU_CHO_CODE.md`; số trong khung là minh hoạ). Khung có ở canvas khác thì bản này thắng; vênh luật thì làm theo luật. Cùng **`design/hmt-canvas-1bcc/`** (HMT Việc của tôi, 27/11/2026: VC01..VC07 thay TS-11 Lịch hẹn; CHUNG14_rut_gon thay Trang chủ cũ K09b, K09c_*) và **`design/hmt-canvas-a8d7/`** (HMT Hồ sơ 360°, 27/11/2026, 33 khung: KH-02, KH-05 dựng theo canvas này, không theo khung KH02, KH05 cũ ở 9933; ảnh chụp ở `anh/`). Cùng **`design/hmt-canvas-muctieu/`** (HMT Mục tiêu tháng, 21/12/2026: MT01, MT02 màn Cấu hình › Mục tiêu tháng CH-10). Ba gói này đọc `GHI_CHU_CHO_CODE.md` trong thư mục; số trong khung là minh hoạ; chưa dựng giao diện khi Chat chưa giao thẻ. Đọc `00_DOC_TRUOC.md` của từng gói. Gói P5 cũ ở `design/hmt-platform/` giữ cạnh bên: chỉ lấy logo và tài sản trong `assets/`, không dựng màn theo P5. Khi các nguồn vênh nhau: quyết định nghiệp vụ anh Trường chốt 04/11/2026 (mục 14 của `docs/spec/04`, Đ285) > luật (`docs/spec/` 04, 02, 06) > `docs/design/quyet-dinh-thiet-ke-13-10.md` (quyết định thiết kế 13/10) > bản canvas anh Trường đã chốt với Design (Đ271) > `docs/design/ban-do-man-hinh.md` > gói thiết kế `design/hmt-p0-p2/`; làm theo luật, ghi chỗ vênh vào PR, không tự chọn. Khi bản canvas anh Trường đã chốt với Design khác gói thiết kế và bản đồ màn hình thì bản canvas thắng; luật và quyết định thiết kế vẫn ở trên.

Đọc file này và `docs/spec/` trước mỗi việc; làm giao diện thì đọc thêm `docs/design/ban-do-man-hinh.md` (bản đồ màn hình). Spec trong `docs/spec/` là chép từ tài liệu gốc của anh Trường; lệch nhau hoặc thiếu thì hỏi, không đoán.

## Người làm việc cùng
- Anh Trường (Trưởng phòng vận hành HMT, Admin hệ thống). Trao đổi bằng tiếng Việt, ngắn gọn, không thuật ngữ thừa.
- **Phân tích và đề xuất trước, anh OK mới code** với mọi thay đổi lớn hơn sửa lỗi nhỏ.
- Đọc code, đọc dữ liệu trước khi kết luận. Không chắc thì nói không chắc.
- Báo cáo cuối việc: làm gì, anh cần kiểm gì, còn gì chưa xong. Không kể lại từng bước.

## Tuyệt đối không
- `git push --force` lên `main`; gộp PR khi kiểm thử trượt.
- Chạy migration hay sửa tay cơ sở dữ liệu **chạy thật**. Chạy thật chỉ được cập nhật qua quy trình duyệt trên GitHub.
- Đưa khoá, mật khẩu, `service_role` key, file `.env*` (trừ `.env.example`) vào repo.
- Đưa khoá secret/`service_role` vào code giao diện; tắt RLS trên bảng nào.
- Đưa dữ liệu thật (tên, số điện thoại học sinh, phụ huynh) vào môi trường thử nghiệm, local, kiểm thử, hay vào log.
- Mang mật khẩu từ hệ thống cũ sang.
- Viết cứng con số hay danh sách nghiệp vụ trong code (xem mục Cấu hình).
- Dùng `alert`, `confirm`, `prompt` của trình duyệt.

## Chi phí
- **Ưu tiên gói miễn phí, kể cả khi chạy thật.** Không thêm dịch vụ, gói trả phí hay thứ gì phát sinh tiền khi chưa hỏi anh Trường.
- Thiết kế để nằm trong giới hạn gói Free: Supabase (DB 500 MB, tải ra 5 GB/tháng, 2 project), Cloudflare Pages, GitHub Free (repo công khai: CI GitHub miễn phí, không giới hạn phút; vẫn giữ CI gọn, có cache).
- Ghi gọn nhật ký thao tác (chỉ trường đổi), không lưu file trong Supabase Storage (file để Cloudflare R2, giai đoạn 4).

## Kiến trúc
- Một ứng dụng **React tĩnh** (Vite, TypeScript strict, React Router), ba cổng: `/crm`, `/gv` (giáo viên), `/hoc` (học tập), đặt trên **Cloudflare Pages**. Không có máy chủ riêng: trình duyệt gọi thẳng Supabase. Một Supabase Postgres.
- Mọi thứ trong code giao diện coi như công khai. Chỉ dùng khoá publishable; khoá secret không bao giờ nằm trong code giao diện hay biến `VITE_*`.
- Việc cần quyền máy chủ (tạo tài khoản, gửi email, đồng bộ Google Sheet, sao lưu): **Supabase Edge Functions** hoặc GitHub Actions. Việc hẹn giờ (tự chốt buổi, nhắc hạn): **pg_cron** trong Postgres.
- Nghiệp vụ tiền, giờ, cấp mã, chuyển trạng thái nằm trong **hàm Postgres** (`security definer` khi cần, kiểm quyền bên trong), mỗi thao tác một giao dịch; giao diện gọi qua `rpc`. Không tính tiền, giờ ở trình duyệt.
- **RLS bật cho mọi bảng.** Quyền đọc từ bảng ma trận quyền qua hàm trợ giúp (ví dụ `app.has_permission(module, action)`, `app.can_see_branch(branch_id)`); không lặp luật quyền rải rác.
- Thay đổi cấu trúc: file trong `supabase/migrations/`, đánh số, chỉ thêm mới, không sửa migration đã gộp. Dữ liệu giả: `supabase/seed.sql`.
- Tiền: `bigint` đồng. Giờ học: `numeric(6,2)`. Thời điểm: `timestamptz` (UTC), hiển thị `Asia/Ho_Chi_Minh`. Ngày học: `date`.
- Bảng nghiệp vụ có: `id uuid`, `created_at`, `created_by`, `updated_at`, `updated_by`, trigger ghi `audit_log` (chỉ thêm, không ai sửa/xoá được). Không xoá cứng: huỷ là đổi trạng thái.
- Bảng nhận dữ liệu từ Sheet có cột `legacy_ref` (mã cũ), có chỉ mục để tìm.
- Mã nghiệp vụ theo `docs/spec/02-chuan-ma-va-danh-muc.md`, cấp bằng hàm + bảng đếm khoá dòng trong DB (không nhảy số), không cho sửa.

## Quy ước viết nghiệp vụ bằng SQL
1. Mỗi hàm một việc, tên nói rõ việc đó; quá ~80 dòng thì tách hàm con.
2. Đầu mỗi hàm có chú thích tiếng Việt: làm gì, ai được gọi, đầu vào, kết quả, các luật áp dụng trỏ về mục trong docs/spec/.
3. Mỗi luật một đoạn code có chú thích riêng; không gộp nhiều luật vào một câu SQL khó đọc.
4. Mỗi luật có kiểm thử pgTAP cho trường hợp đúng và trường hợp bị chặn; tên bài kiểm thử ghi luật bằng tiếng Việt.
5. Lỗi có mã (ví dụ HMT_QUY_GIO_AM) và câu tiếng Việt để giao diện hiện thẳng.
6. Không dùng SQL động trừ khi bắt buộc, có ghi lý do.
7. Luật quá rắc rối cho SQL (nhiều nhánh, tính toán dài, gọi dịch vụ ngoài, chạy lâu): dừng lại, báo anh, đề xuất Edge Function hoặc service riêng.
8. docs/nghiep-vu/ liệt kê các hàm nghiệp vụ, cập nhật trong cùng PR.

## Cấu hình (không viết cứng)
1. **Danh mục**: bảng có `code` (không đổi), `name`, `sort_order`, `is_active`. Không xoá, chỉ Ngừng.
2. **Tham số nghiệp vụ**: bảng cài đặt có `key`, kiểu, đơn vị, `min`/`max`, mô tả, giá trị chung, giá trị ghi đè theo cơ sở. Code đọc qua một hàm (ví dụ `app.get_setting(key, branch_id)`). Cần tham số mới thì thêm migration khai báo kèm giá trị mặc định, không viết số trong code.
3. **Cấu hình có hiệu lực** (giá, gói, chiết khấu, khung, rubric, ma trận quyền): có ngày hiệu lực hoặc phiên bản. **Bản ghi nghiệp vụ chụp lại giá trị lúc tạo** (đơn giá, số giờ, chiết khấu…), không tham chiếu giá trị hiện tại để tính lại.
4. **Luật lõi** (cấu trúc mã, trừ giờ, chuyển trạng thái, tính tiền): trong code, có kiểm thử.
- Công tắc tính năng theo cơ sở: kiểm cả ở giao diện và trong hàm DB.
- Mọi sửa cấu hình ghi nhật ký.
- Migration đổi ma trận quyền phải gọi `app.save_permission_matrix` (tạo phiên bản, có ghi chú), không ghi thẳng bảng `app.permission` (chốt 08/12/2026).

## Kiểm thử
- DB: pgTAP (`supabase test db`) cho RLS và hàm nghiệp vụ. Mỗi vai trò thử đọc, ghi trong và ngoài phạm vi.
- TypeScript: Vitest. Giao diện: Playwright, cỡ máy tính và điện thoại.
- Mỗi lỗi sửa xong phải có bài kiểm thử tái hiện nó.
- CI chạy lint, typecheck, unit, `supabase db reset` + `supabase test db`, Playwright, và bước dò số nghiệp vụ viết cứng. Trượt thì không gộp.

## Hiệu năng (bắt buộc)
- **Chỉ mục:** mỗi bảng nghiệp vụ có chỉ mục cho khoá ngoại và cột lọc, sắp xếp, tìm kiếm. Migration ghi lý do cho từng chỉ mục.
- **Danh sách:** phân trang ở máy chủ, mặc định 50 dòng, tối đa 100. Lọc, sắp xếp, tìm kiếm làm ở DB. Chỉ lấy các cột màn đang hiện. Cấm tải cả bảng về trình duyệt.
- **Gọi dữ liệu:** một màn tải bằng một đến vài lần gọi (rpc hoặc join). Cấm gọi lặp theo từng dòng.
- **RLS:** hàm quyền viết dạng `(select app.has_permission(...))`; cột dùng trong chính sách có chỉ mục. Mỗi PR có bảng mới chạy EXPLAIN cho 2–3 câu chính trên dữ liệu giả lớn và dán kết quả vào PR.
- **Dữ liệu giả lớn:** thêm bộ seed riêng (khoảng 50.000 lead, 20.000 cơ hội) chỉ để thử tốc độ ở local, không nằm trong seed thường, không dùng dữ liệu thật.
- **Giao diện:** tách gói tải theo cổng và theo màn (lazy load). Trang đầu cổng CRM dưới khoảng 250 KB nén. CI có bước dò dung lượng chỉ báo số, không đặt ngưỡng trượt (anh Trường chốt 18/10/2026).
- **Trải nghiệm:** có trạng thái đang tải, khoá nút khi đang lưu, thử lại khi lỗi mạng. Chỉ tải lại phần cần, không tải lại cả trang.
- **Mục tiêu tham chiếu (không phải cứng):** danh sách mở dưới 1 giây, lưu một thao tác dưới 1 giây trên mạng 4G bình thường.
- **Băng thông gói Free:** tải ra 5 GB mỗi tháng. Không lấy cột không dùng.
- **PR:** mẫu mô tả PR thêm dòng "Đã kiểm hiệu năng: chỉ mục, phân trang, EXPLAIN".
- Bước dò dung lượng trong CI: nếu chưa đo được chính xác thì báo anh Trường trước khi đặt ngưỡng, không tự nới.

## Giao diện
- Chữ trên giao diện bằng tiếng Việt; tên biến, bảng, hàm bằng tiếng Anh.
- Ngoại lệ có chủ đích (Đ268, mở rộng anh chốt 23/11/2026): các nhãn tiếng Anh **giữ nguyên, không dịch**: Filters, Group By, Favorites, Save to Favorites (khuôn K03), Stage, Sub-stage, Source, Sub-source, Source type, Medium, Assign, Campaign, Time Table, Done. Danh sách nằm ở MỘT file `config/nhan-tieng-anh-giu-nguyen.json`; mọi script dò chữ giao diện đọc file đó để cho qua. Thêm nhãn mới cần anh chốt.
- Hệ thống thiết kế HMT (Claude Design làm): cam `#EF6925`, nền tối `#211C16`. Chưa có thì dùng component trung tính, không tự chế phong cách.
- Cổng CRM ưu tiên máy tính; cổng Giáo viên ưu tiên laptop (29/11), Học tập ưu tiên điện thoại.

## Quy trình git và đưa lên chạy thật
- Nhánh riêng (`feat/…`, `fix/…`) → PR → CI xanh → gộp `main` → môi trường thử nghiệm tự cập nhật → anh Trường thử. Commit nhỏ, thông điệp rõ.
- **Kiểm và đẩy (luật HANG-DOI L-09, thay Đ281):** CI GitHub chạy pgTAP và Playwright (nhãn `full-ci`, hoặc PR có migration/đụng tiền). Trên Mac chỉ chạy: `npm run format:check`, `lint`, `typecheck`, `test`, `check:hardcode`, và `db:test` cho file pgTAP của mình (lần lượt theo khoá `HOP-THU/LUOT-DB.txt`, xong `npm run db:stop`). Không bật `db:start`, `db:reset`, `e2e` chỉ để thử CI. Đẩy MỘT lần mỗi lần sửa xong; chờ CI thì làm thẻ khác. Mô tả PR ghi «pgTAP/e2e: chờ CI». PR chỉ tài liệu không cần kiểm gì thêm.
- `docs/TIEN-DO.md` phải đúng với hiện trạng nhưng **PR có code KHÔNG sửa file này** (tránh xung đột và bắt anh OK lại; anh chốt 05/11). Mỗi tối gom một PR tài liệu riêng cập nhật `docs/TIEN-DO.md` cho mọi PR đã gộp trong ngày (viết như sau khi PR đã gộp; PR này chỉ sửa tài liệu). Việc phát sinh sau khi gộp ghi vào PR tài liệu kế tiếp.
- Chủ repo `hmt-platform`: **TÀI KHOẢN CHỦ DỰ ÁN** (từ 09/11/2026, Q-165; trước đó là TÀI KHOẢN DEPLOY). Claude Code dùng tài khoản này trên máy Mac. Chủ repo `hmt-deploy`: **TÀI KHOẢN DEPLOY** của anh Trường (đăng ký bằng email anh Trường đưa sau), bật xác thực hai bước, **chỉ dùng trên trình duyệt**, không bao giờ đăng nhập trên máy Mac này (`gh`, git, Keychain); TÀI KHOẢN CHỦ DỰ ÁN không có quyền ở `hmt-deploy`. TÀI KHOẢN GỘP của anh Trường là collaborator của `hmt-platform` (giữ), chỉ dùng trên trình duyệt, không đăng nhập trên máy Mac này; TÀI KHOẢN DEPLOY cũng là collaborator của `hmt-platform` (quyền Write). Commit trong `hmt-platform` ghi tên tác giả bằng email noreply của TÀI KHOẢN CHỦ DỰ ÁN, không dùng email của anh Trường. (Chốt 28/10/2026, Đ278, sửa bởi Đ279; chủ `hmt-platform` đổi ngày 09/11/2026, Q-165.)
- Cloudflare: tài khoản **thử nghiệm** đăng ký bằng `[email vận hành]+staging` (token nằm trong Secrets của `hmt-platform`); tài khoản **chạy thật** đăng ký bằng `[email chạy thật]`, chỉ dùng trên trình duyệt, token nằm trong Secrets của `hmt-deploy`.
- Supabase tách theo môi trường (10/10/2026): `hmt-staging` ở organization **HMT** của TÀI KHOẢN CHỦ DỰ ÁN (đăng nhập bằng GitHub); `hmt-prod` ở organization **HMT Prod** do tài khoản Supabase đăng ký bằng `[email chạy thật]` làm chủ (email + xác thực hai bước, chỉ dùng trên trình duyệt, không đăng nhập trên máy Mac). TÀI KHOẢN CHỦ DỰ ÁN không là thành viên HMT Prod.
- **Không khoá nào trong `hmt-platform` được chạm `hmt-prod`.** CI có bài kiểm chủ động: dùng token của `hmt-platform` thử đọc `hmt-prod`, phải bị từ chối.
- `hmt-deploy` đọc `hmt-platform` bằng `PLATFORM_READ_TOKEN`: token fine-grained do TÀI KHOẢN CHỦ DỰ ÁN tạo trên trình duyệt (chủ repo `hmt-platform`; hết hạn 07/11/2027), chỉ đọc đúng repo `hmt-platform`, dán vào Secrets của `hmt-deploy`.
- **Bản chạy thật chỉ được cập nhật từ repo `hmt-deploy`** mà chỉ anh Trường có quyền: khoá của bản chạy thật nằm ở đó, anh bấm chạy workflow (chọn tag/commit của `hmt-platform` đã qua thử nghiệm). Claude Code không có và không xin khoá chạy thật.
- Sao lưu bản chạy thật mỗi đêm cũng chạy từ `hmt-deploy`: xuất DB, mã hoá, đẩy lên Google Drive của `[email vận hành]`.
- **Khoá chạy thật không bao giờ nằm trên máy Mac**: không `supabase login`, không `wrangler login` bằng tài khoản thật; chuỗi kết nối DB prod và token Cloudflare prod chỉ dán thẳng vào GitHub Secrets của `hmt-deploy` trên web. Lấy token rclone xong thì xoá `~/.config/rclone/rclone.conf`.
- Claude Code không đọc, không xin, không tìm khoá chạy thật trên máy.
- **Gộp PR (từ 13/11/2026, Q-42, thay luật 10/10/2026 và Đ279):** chỉ Chat điều phối soát và gộp PR, toàn quyền, theo `docs/hmt/quy-trinh-lam-viec.md` của repo điều phối: base `main`, mergeable clean, CI xanh, đã đọc diff; PR rủi ro cao (migration, quyền, tiền) phải có comment `TESTER ĐẠT <sha>` đúng commit cuối. Gộp xong Chat comment `OK-CHAT <sha>`. Code và tester không tự gộp. Bản chạy thật vẫn chỉ anh Trường deploy.
- Mục nào trong yêu cầu ghi "anh duyệt trước" / "để anh duyệt" thì **dừng, gửi anh, chờ duyệt rồi mới làm/nạp**; không làm trước rồi báo sau.
- Khôi phục thử bản sao lưu: anh Trường tự chạy vào DB Docker tạm trên máy anh, xong xoá; Claude Code không chạy.

## Lệnh hay dùng
- `npm ci`: cài phụ thuộc (Node 24, Docker Desktop cho Supabase local).
- `npm run dev`: chạy giao diện (cần `.env.local`, xem `README.md`).
- `npm run db:start` / `npm run db:stop`: bật/tắt Supabase local; `npx supabase status` lấy URL, khoá công khai local.
- `npm run db:reset`: dựng lại DB local từ migration + `supabase/seed.sql`.
- `npm run db:test`: pgTAP (RLS, hàm nghiệp vụ).
- `npm run db:seed-users`: tạo tài khoản giả mỗi vai trò (cần `API_URL`, `SECRET_KEY`, `DB_URL`, `SEED_PASSWORD`, xem `README.md`).
- `npm run lint`, `npm run typecheck`, `npm run test`, `npm run check:hardcode`, `npm run format:check`: bộ kiểm tra nhanh như CI.
- `npm run check:all`: cả bộ kiểm như CI trên máy (nhanh ở trên, `db:reset`, `db:test`, `e2e`); **chỉ Tester hoặc ca đêm chạy khi cần**, không chạy trước mỗi lần đẩy (xem mục Kiểm và đẩy). Dừng `check:all` giữa chừng thì tắt `vite preview` còn sót ở cổng 4173 (`pkill -f 'vite preview --port 4173'`); `check:all` tự dừng và báo nếu thấy cổng này đang bị giữ.
- `npm run e2e`: Playwright máy tính + iPhone (lần đầu: `npx playwright install chromium webkit`). Cổng xem trước mặc định 4173; hai thư mục làm việc chạy song song thì đặt `E2E_PREVIEW_PORT` khác nhau (ví dụ 4173 và 4273), và mỗi thư mục có Supabase local riêng (`project_id` và cổng khác nhau trong `supabase/config.toml` cục bộ, không commit).
- `npx supabase migration new <ten>`: tạo file migration mới.

## Khi thiếu khuôn giao diện
- Mọi màn dựng từ thành phần và khuôn dùng chung (khuôn P0 trong `design/hmt-p0-p2/`). Không tự sao chép kiểu dáng vào từng màn, không tự chế kiểu hộp thoại hay khuôn mới.
- Màn chỉ khác khuôn ở trường và chữ: tự làm.
- Màn có cấu trúc hoặc cách tương tác mà không khuôn nào có: DỪNG màn đó, ghi vào mô tả PR (tên màn, mã màn trong `docs/design/ban-do-man-hinh.md`, khuôn gần nhất, chỗ còn thiếu) và báo anh. Phần còn lại của PR vẫn làm tiếp. Anh sẽ nhờ Design vẽ thêm khuôn, rồi mới làm tiếp màn đó.
- Nút, trường, chữ lấy đúng theo gói thiết kế. Không thêm nút hay trường không có trong thiết kế.
