-- Mig 852 (Chat giao 13/12 22:53, duyệt thiết kế 00:15; rủi ro CAO): công cụ «Dọn dữ liệu một cơ sở» CHỈ cho STAGING (bảng, phạm vi). Hàm ở mig 853.
-- Mục đích: trước khi nạp dữ liệu thật của một cơ sở lên staging, xoá sạch dữ liệu nghiệp vụ THUỘC cơ sở đó (lead, cơ hội, báo giá, đơn, phiếu thu,
-- lớp, buổi, ghi danh, điểm danh, giờ, CSKH, ghi chú…). GIỮ: danh mục, tham số, tài khoản, vai trò, ma trận quyền, cơ sở/phòng, gói, bảng giá, rubric,
-- nhật ký (audit_log chỉ thêm, không xoá), dữ liệu cơ sở khác.
-- Ngoại lệ xoá cứng (chỉ staging, chỉ qua hàm của mig 853): luật «không xoá cứng» của CLAUDE.md áp cho nghiệp vụ chạy thật; ở đây xoá cứng có chủ đích,
-- có khoá môi trường, mã xác nhận và biên bản.

-- ---------------------------------------------------------------------------
-- app.purge_scope: mỗi bảng của schema app được phân loại XOA hoặc GIU.
--   phase 0 = bảng tham chiếu lỏng (ghi chú, thông báo trỏ về bản ghi bằng entity_type + entity_id): xoá TRƯỚC các bảng nó trỏ tới.
--   phase 1 = còn lại; thứ tự xoá trong phase lấy từ khoá ngoại ngay lúc chạy (con trước cha).
-- Phạm vi hàng xoá KHÔNG viết ở đây: hàm mig 853 tự suy ra (cột branch_id; bảng con thì theo khoá ngoại về bảng cha đã xác định).
-- ---------------------------------------------------------------------------
create table app.purge_scope (
  table_name regclass primary key,
  action text not null check (action in ('XOA', 'GIU')),
  phase smallint not null default 1 check (phase in (0, 1)), -- allow-number: hai pha xoá
  note text
);
comment on table app.purge_scope is 'Phân loại bảng cho công cụ dọn dữ liệu một cơ sở (staging): XOA = dữ liệu nghiệp vụ của cơ sở bị xoá, GIU = cấu hình, tài khoản, nhật ký. Bảng mới chưa có dòng được báo ở bước xem trước.';
alter table app.purge_scope enable row level security;
revoke all on app.purge_scope from public, anon, authenticated, service_role;

-- Bảng nghiệp vụ XOA (pha 1). Danh sách theo schema đến mig 851.
insert into app.purge_scope (table_name, action, phase)
select ('app.' || t)::regclass, 'XOA', 1
  from unnest(array[
    'appointment', 'class', 'class_event', 'class_group', 'class_session', 'class_slot', 'class_transfer', 'customer_balance_entry',
    'enrollment', 'enrollment_class', 'enrollment_hold', 'enrollment_stop', 'exam_score', 'grade_promotion_batch', 'grade_promotion_item',
    'homework_result', 'hour_ledger', 'lead', 'lead_import_log', 'legacy_attendance_record', 'legacy_enrollment_check', 'legacy_session_record',
    'lms_assignment', 'lms_assignment_file', 'lms_assignment_target', 'lms_submission', 'lms_submission_file', 'money_in', 'money_in_allocation',
    'opportunity', 'order_pay_later', 'parent', 'payment_voucher', 'prospect_student', 'quotation', 'quotation_line', 'quotation_line_discount',
    'receipt', 'receipt_event', 'refund_request', 'sales_order', 'sales_order_event', 'sales_order_installment', 'sales_order_line',
    'sales_order_line_discount', 'session_attendance', 'session_auto_done_error', 'session_class_report', 'session_class_report_export',
    'session_content', 'session_content_line', 'session_edit_log', 'session_edit_request', 'session_exam', 'session_proxy_entry', 'session_request',
    'session_request_student', 'session_review_criterion', 'session_review_score', 'session_student_review', 'student', 'student_test',
    'ticket', 'ticket_event', 'ticket_task', 'ticket_task_event', 'upsale_ticket', 'upsale_ticket_event', 'admin_approval_log'
  ]) t;

-- Pha 0: ghi chú, thông báo, nhắc tên trong ghi chú.
insert into app.purge_scope (table_name, action, phase)
values ('app.note_mention', 'XOA', 0), ('app.notification', 'XOA', 0), ('app.note', 'XOA', 0);

-- ---------------------------------------------------------------------------
-- app.purge_log: biên bản mỗi lần xem trước, chạy thật (không xoá, không sửa được; có nhật ký thao tác do khung chuẩn ghi).
-- ---------------------------------------------------------------------------
create table app.purge_log (
  id uuid primary key default gen_random_uuid(),
  -- Thứ tự thật của biên bản (created_at trùng nhau khi nhiều dòng cùng một giao dịch): «lần xem trước gần nhất» chọn theo seq.
  seq bigint generated always as identity,
  kind text not null check (kind in ('XEM_TRUOC', 'CHAY_THAT')),
  branch_id uuid not null references app.branch (id),
  confirm_code text,
  requested_by text not null,
  ok boolean not null,
  total_rows bigint not null default 0 check (total_rows >= 0),
  result jsonb not null,
  created_at timestamptz not null default now(),
  created_by uuid,
  updated_at timestamptz not null default now(),
  updated_by uuid
);
comment on table app.purge_log is 'Biên bản dọn dữ liệu một cơ sở (staging): ai yêu cầu, giờ, số dòng từng bảng. Chỉ thêm.';
-- Chỉ mục: tìm lần xem trước gần nhất của một cơ sở trước khi cho chạy thật (branch_id + loại + thứ tự seq).
create index purge_log_branch_idx on app.purge_log (branch_id, kind, seq desc);
alter table app.purge_log enable row level security;
revoke all on app.purge_log from public, anon, authenticated, service_role;
select app.apply_standard('app.purge_log');
-- Biên bản không sửa được (khung chuẩn đã chặn xoá).
create trigger purge_log_no_update before update on app.purge_log
  for each row execute function app.tg_audit_log_immutable();

-- Đặt CUỐI file (sau khi tạo purge_log): mọi bảng còn lại của schema app hiện có: GIU (cấu hình, tài khoản, nhật ký, bộ đếm mã, danh mục…).
insert into app.purge_scope (table_name, action, phase, note)
select c.oid::regclass, 'GIU', 1, 'Giữ (cấu hình, tài khoản, nhật ký hoặc dùng chung)'
  from pg_class c
 where c.relnamespace = 'app'::regnamespace and c.relkind in ('r', 'p')
   and not exists (select from app.purge_scope s where s.table_name = c.oid::regclass);
