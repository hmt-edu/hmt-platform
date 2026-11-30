-- C-30-05 (Code C, 30/11/2026, anh Trường OK 01:30): cờ MỨC BUỔI «Đã xuất báo cáo lớp» (BA Cổng GV 29/11 mục 7.1, 7.5).
-- Luật: báo cáo lớp (gửi nhóm Zalo) xuất một lần cho cả buổi; cờ ghi người xuất, lúc xuất; xuất lại ghi đè lần cuối, mỗi lần xuất giữ một dòng nhật ký.
-- Cờ Đã xuất từng em (app.set_review_exported, R-V2-38) giữ làm theo dõi, KHÔNG dùng tính hạn. Nhãn «Đã xuất báo cáo lớp» / «Chưa gửi PH»
-- (quá teacher_parent_send_due_hours sau giờ kết thúc mà buổi chưa xuất) do Code B dựng từ bảng app.session_class_report (thẻ B-30-02).
-- Ai xuất: giáo viên, trợ giảng của buổi; vận hành cùng cơ sở (CSKH xuất thay) — cùng quyền với set_review_exported (Điểm danh · Xem trong phạm vi buổi).

-- Trạng thái xuất mới nhất của mỗi buổi: một dòng mỗi buổi (session_id duy nhất), không có dòng = chưa xuất.
create table app.session_class_report (
  id uuid primary key default gen_random_uuid(),
  -- Ràng buộc duy nhất cũng là chỉ mục tra theo buổi (khoá ngoại, danh sách buổi chưa gửi PH).
  session_id uuid not null unique references app.class_session (id),
  branch_id uuid not null references app.branch (id),
  last_exported_by uuid not null references app.user_account (id),
  last_exported_at timestamptz not null,
  export_count integer not null default 1 check (export_count >= 1),
  created_at timestamptz not null default now(),
  created_by uuid,
  updated_at timestamptz not null default now(),
  updated_by uuid
);
comment on table app.session_class_report is 'Cờ buổi «Đã xuất báo cáo lớp» (BA Cổng GV 7.5): người, lúc xuất lần cuối, số lần xuất. Ghi chỉ qua app.mark_class_report_exported.';
-- Chỉ mục (lý do): danh sách buổi chưa gửi PH theo cơ sở (CSKH, Việc của tôi) lọc theo branch_id, sắp theo lúc xuất.
create index session_class_report_branch_idx on app.session_class_report (branch_id, last_exported_at);
-- Khoá ngoại người xuất.
create index session_class_report_exported_by_idx on app.session_class_report (last_exported_by);
select app.apply_standard('app.session_class_report');

-- Nhật ký: mỗi lần xuất một dòng (ai, lúc nào). Chỉ thêm: người dùng không có quyền sửa, xoá; hàm chỉ insert.
create table app.session_class_report_export (
  id uuid primary key default gen_random_uuid(),
  session_id uuid not null references app.class_session (id),
  branch_id uuid not null references app.branch (id),
  exported_by uuid not null references app.user_account (id),
  exported_at timestamptz not null default now(),
  created_at timestamptz not null default now(),
  created_by uuid,
  updated_at timestamptz not null default now(),
  updated_by uuid
);
comment on table app.session_class_report_export is 'Nhật ký mỗi lần xuất báo cáo lớp của buổi (BA Cổng GV 7.5, 11). Chỉ thêm.';
-- Chỉ mục (lý do): lịch sử xuất của một buổi, mới nhất trước; cột trong chính sách đọc.
create index session_class_report_export_session_idx on app.session_class_report_export (session_id, exported_at desc);
-- Khoá ngoại người xuất.
create index session_class_report_export_by_idx on app.session_class_report_export (exported_by);
select app.apply_standard('app.session_class_report_export');

alter table app.session_class_report enable row level security;
alter table app.session_class_report_export enable row level security;
grant select on app.session_class_report, app.session_class_report_export to authenticated;
-- Đọc: ai xem được buổi (giáo viên, trợ giảng của buổi; vận hành theo phạm vi Điểm danh · Xem). Ghi chỉ qua hàm.
create policy session_class_report_read on app.session_class_report for select to authenticated
  using ((select app.session_visible(session_id)));
create policy session_class_report_export_read on app.session_class_report_export for select to authenticated
  using ((select app.session_visible(session_id)));

-- app.mark_class_report_exported(buổi) -> {session_id, exported_at, exported_by, exported_by_name, export_count}.
-- Ai gọi: giáo viên, trợ giảng của buổi; vận hành cùng cơ sở (CSKH xuất thay). Gọi mỗi lần xuất báo cáo lớp (PNG hoặc PDF).
-- Luật: xuất lại ghi đè người, lúc xuất lần cuối và cộng số lần; mỗi lần thêm một dòng nhật ký (BA 7.5, 11).
create or replace function app.mark_class_report_exported(p_session_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  s app.class_session;
  v_me uuid := (select auth.uid());
  v_now timestamptz := now();
  r app.session_class_report;
begin
  -- Quyền: như dấu Đã xuất từng em (set_review_exported, R-V2-38).
  s := app.assert_session_access(p_session_id, 'ATTENDANCE', 'XEM');
  -- Cờ này quyết hạn «Chưa gửi PH» (R-GV-22): chỉ nhận buổi Đã chốt hoặc Done và đã tới giờ bắt đầu (giờ Việt Nam).
  -- Buổi Nháp, Huỷ, chưa diễn ra thì chưa có gì để gửi phụ huynh.
  if s.status_code not in ('DA_CHOT', 'DONE') then
    perform app.raise_error('HMT_BUOI_CHUA_XUAT_DUOC', 'Chỉ xuất báo cáo lớp cho buổi đã chốt hoặc đã hoàn tất.');
  end if;
  if (s.session_date + s.start_time) > (v_now at time zone 'Asia/Ho_Chi_Minh') then
    perform app.raise_error('HMT_BUOI_CHUA_XUAT_DUOC', 'Buổi chưa tới giờ học nên chưa xuất báo cáo lớp.');
  end if;
  insert into app.session_class_report_export (session_id, branch_id, exported_by, exported_at)
  values (s.id, s.branch_id, v_me, v_now);
  insert into app.session_class_report (session_id, branch_id, last_exported_by, last_exported_at)
  values (s.id, s.branch_id, v_me, v_now)
  on conflict (session_id) do update
     set last_exported_by = excluded.last_exported_by, last_exported_at = excluded.last_exported_at,
         export_count = app.session_class_report.export_count + 1
  returning * into r;
  return jsonb_build_object('session_id', r.session_id, 'exported_at', r.last_exported_at, 'exported_by', r.last_exported_by,
                            'exported_by_name', app.staff_display_name(r.last_exported_by), 'export_count', r.export_count);
end;
$$;
revoke execute on function app.mark_class_report_exported(uuid) from public, anon, authenticated;
grant execute on function app.mark_class_report_exported(uuid) to authenticated;
