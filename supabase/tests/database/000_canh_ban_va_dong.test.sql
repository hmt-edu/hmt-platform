-- Bài canh chung: các bản vá ĐỘNG (pg_get_functiondef + replace) không bị mất khi có migration chép lại hàm (Chat giao 23/12/2026, Code F).
-- Mig 616, 697, 759 sửa thân hàm ngay trên DB, nên thân trong file migration cũ KHÔNG có vá. Ai chép «bản mới nhất» từ file sẽ làm mất vá (#1733 dính).
-- Mig 999, 1006, 1009 (ngày Việt Nam), 1011 (R-GV-13), 1012 (tìm chung), 1013 (kết thúc dự kiến), 1014 (Lớp của tôi) cũng vá động. Mig 862–865 ghi nguyên thân hàm vào file; bài này vẫn canh để hàm chép lại không rơi mất phạm vi cơ sở thành viên.
-- Luật: vá hàm bằng pg_get_functiondef/replace thì THÊM MỘT DÒNG canh vào đây. Dò trên file: node scripts/do-va-mat.ts.
begin;
create extension if not exists pgtap with schema extensions;
select plan(12);

-- Thân hàm bỏ chú thích «--», để chữ cũ nằm trong ghi chú không làm bài đỏ.
create function pg_temp.body(p_oid oid) returns text language sql as
  $$ select regexp_replace(prosrc, '--[^\n]*', '', 'g') from pg_proc where oid = p_oid $$;
create function pg_temp.app_funcs() returns table (oid oid, proname name) language sql as
  $$ select p.oid, p.proname from pg_proc p join pg_namespace n on n.oid = p.pronamespace where n.nspname = 'app' and p.prokind = 'f' $$;

-- (a) Mig 616: MỌI chỗ nhận nhân sự bằng «student_code is null» đều kèm «parent_code is null» (đếm từng chỗ; bài 616 chỉ đòi ít nhất một chỗ).
select is((select array_agg(f.proname::text order by f.proname) from pg_temp.app_funcs() f
            where regexp_count(pg_temp.body(f.oid), '\m(\w+\.)?student_code\s+is\s+null')
               <> regexp_count(pg_temp.body(f.oid), '\m(\w+\.)?student_code\s+is\s+null\s+and\s+(\w+\.)?parent_code\s+is\s+null')),
          null, 'Vá 616 còn: mọi chỗ «student_code is null» đều kèm «parent_code is null» (tài khoản phụ huynh không bị coi là nhân sự)');

-- (b) Mig 697: tám hàm không còn câu chữ cũ «chiết khấu».
select is((select array_agg(distinct t.fn order by t.fn) from (values
            ('tg_quotation_child_lock', 'dòng và chiết khấu không sửa được'),
            ('price_apply_discounts', 'chính sách chiết khấu không có'),
            ('price_apply_discounts', 'tổng chiết khấu phần trăm không quá 100'),
            ('save_quotation', 'chiết khấu (gồm giờ tặng) vượt trần'),
            ('preview_quotation_lines', 'chiết khấu (gồm giờ tặng) vượt trần'),
            ('order_line_diff_text', 'chiết khấu %s%% → %s%%'),
            ('edit_order', ', chiết khấu %s%%'),
            ('list_policy_history', 'phải là chiết khấu hoặc quà tặng')) as t(fn, old_text)
            join pg_temp.app_funcs() f on f.proname = t.fn
           where position(t.old_text in pg_temp.body(f.oid)) > 0),
          null, 'Vá 697 còn: tám hàm báo giá, đơn, chính sách không còn chữ cũ «chiết khấu»');
select is((select count(distinct f.proname)::int from pg_temp.app_funcs() f
            where f.proname in ('tg_quotation_child_lock', 'price_apply_discounts', 'save_quotation', 'preview_quotation_lines',
                                'order_line_diff_text', 'edit_order', 'list_policy_history')),
          7, 'Bảy tên hàm của vá 697 vẫn có (đổi tên hàm thì sửa bài canh)'); -- allow-number: số hàm trong danh sách canh

-- (c) Mig 759: nạp cơ hội không còn suy loại nguồn «Ban Giám Đốc».
select is((select count(*)::int from pg_temp.app_funcs() f
            where f.proname = 'import_one_opportunity' and pg_temp.body(f.oid) ~ 'ban giam doc'),
          0, 'Vá 759 còn: nạp cơ hội không suy loại nguồn «BGĐ» (Ban Giám Đốc là Channel của Marketing)');

-- (d) Mig 863–865: 104 hàm danh sách, đếm, xuất, chi tiết, người của cơ sở vẫn dùng cơ sở thành viên.
create temp table canh_thanh_vien (fn text primary key);
insert into canh_thanh_vien (fn) select unnest(array[
    'appointment_group_counts', 'assign_appointments', 'export_appointments', 'export_leads', 'export_opportunities', 'get_opportunity',
    'lead_board', 'lead_group_counts', 'list_appointments', 'list_assignable_staff', 'list_leads', 'list_opportunities', 'list_record_appointments',
    'list_test_graders', 'merge_candidates', 'merge_candidates_people', 'merge_common', 'opportunity_board', 'opportunity_group_counts',
    'student_test_filtered', 'can_see_note_target', 'record_upsale', 'list_record_upsale', 'upsale_live', 'upsale_reconcile_base',
    'assert_staff_in_branch', 'export_orders', 'export_quotations', 'get_customer_balance_history', 'get_payment_voucher', 'list_customer_balances',
    'list_money_in', 'list_orders', 'list_payment_vouchers', 'list_quotations', 'list_receipts', 'list_receivables', 'money_in_group_counts',
    'order_group_counts', 'quotation_group_counts', 'receipt_group_counts', 'receipt_receiver_options', 'receivable_group_counts',
    'voucher_group_counts', 'my_approval_items', 'absent_today_group_counts', 'absent_today_list', 'attendance_rows', 'class_group_counts',
    'class_student_group_counts', 'enrollment_assign_options', 'enrollment_group_counts', 'enrollment_ledger', 'enrollment_list',
    'enrollment_matching_classes', 'enrollment_queue', 'enrollment_record', 'enrollment_same_class_peers', 'expiring_enrollment_rows',
    'get_class_record', 'get_student_record', 'list_class_form_options', 'list_class_students', 'list_classes', 'list_holiday_sessions',
    'list_my_work', 'list_session_requests', 'list_students', 'lms_giveable_sessions', 'lms_list_assignments', 'record_ticket_counts',
    'report_overview', 'report_teacher_late', 'report_teaching_hours', 'session_day_attendance', 'session_group_counts', 'session_list',
    'session_pending_group_counts', 'session_pending_list', 'session_visible', 'snooze_work', 'student_group_counts', 'student_summary_base',
    'teacher_class_tickets', 'teacher_create_ticket', 'teacher_reminders', 'teacher_ticket_list', 'teaching_hours_view', 'ticket_visible',
    'week_sessions', 'work_absent_today', 'work_appointments', 'work_debts_overdue', 'work_renewals', 'work_sessions', 'work_tasks_to_execute',
    'work_tests', 'work_tickets_overdue', 'list_ticket_assignees', 'list_upsale_assignees', 'user_can_at_branch', 'ticket_task_next_approver',
    'user_can_execute_ticket_task', 'change_session_staff']);
select is((select array_agg(c.fn order by c.fn) from canh_thanh_vien c
            where not exists (select from pg_temp.app_funcs() f where f.proname = c.fn)),
          null, 'Đủ 104 hàm của vá 863–865 (đổi tên hàm thì sửa bài canh)');
select is((select array_agg(distinct f.proname::text order by f.proname::text) from pg_temp.app_funcs() f join canh_thanh_vien c on c.fn = f.proname
            where pg_temp.body(f.oid) !~ 'my_branch_ids|in_my_branches|user_in_branch|v_my_branches'),
          null, 'Vá 863–865 còn: hàm phạm vi Cơ sở vẫn xét cơ sở chính + thành viên');

-- (e) Mig 1011 (R-GV-13): giáo viên, trợ giảng (DUOC_PHAN_CONG) không nhận mã cũ chứa SĐT phụ huynh, không tìm theo search_text.
-- Đếm s.search_text (học sinh), c.search_text (lớp); p.search_text (SĐT phụ huynh, mig 1007) đã chặn DUOC_PHAN_CONG riêng.
-- Chỉ canh khi đã có app.legacy_ref_safe (mig 1011 đã chạy); chưa có thì hai bài dưới tự qua.
select is((select array_agg(f.proname::text order by f.proname) from pg_temp.app_funcs() f
            where exists (select from pg_temp.app_funcs() x where x.proname = 'legacy_ref_safe')
              and f.proname in ('list_students', 'get_student_record', 'list_classes', 'get_class_record')
              and pg_temp.body(f.oid) !~ 'legacy_ref_(safe|for_viewer)'), /* mig 1115: che qua legacy_ref_for_viewer */
          null, 'Vá 1011 còn: bốn hàm học sinh, lớp vẫn cắt mã cũ cho giáo viên (legacy_ref_safe)');
select is((select array_agg(f.proname::text order by f.proname) from pg_temp.app_funcs() f
            where exists (select from pg_temp.app_funcs() x where x.proname = 'legacy_ref_safe')
              and f.proname in ('list_students', 'student_group_counts', 'list_classes', 'class_group_counts')
              and regexp_count(pg_temp.body(f.oid), '\m[sc]\.search_text\s+like')
                  <> regexp_count(pg_temp.body(f.oid), 'v_scope\s*<>\s*''DUOC_PHAN_CONG''\s+and\s+[sc]\.search_text\s+like')),
          null, 'Vá 1011 còn: bốn hàm tìm học sinh, lớp không cho giáo viên tìm theo search_text (mã cũ có SĐT)');

-- Migration đã chạy chưa (bài của vá còn ở PR mở chỉ canh sau khi gộp).
create function pg_temp.applied(p_version text) returns boolean language sql as
  $$ select to_regclass('supabase_migrations.schema_migrations') is not null
        and exists (select from supabase_migrations.schema_migrations m where m.version = p_version) $$;

-- (f) Mig 999, 1006, 1009: các hàm tiền, giờ, lớp đã đổi current_date (ngày UTC máy chủ) thành app.vn_today(); chép lại từ file cũ là quay về ngày UTC.
create temp table canh_ngay_vn (version text, fn text);
insert into canh_ngay_vn values
  ('20261223000999', 'create_opening_debt_receipt'), ('20261223000999', 'save_opening_debt_receipt'),
  ('20261223001006', 'approve_opening_debt_receipt'), ('20261223001006', 'import_one_opportunity'),
  ('20261223001006', 'receipt_normalize'), ('20261223001006', 'reverse_money_in'),
  ('20261223001009', 'apply_fee_transfer'), ('20261223001009', 'class_clash_warnings'), ('20261223001009', 'finish_enrollment_stop'),
  ('20261223001009', 'finish_refund_request'), ('20261223001009', 'import_one_student'), ('20261223001009', 'report_overview'),
  ('20261223001009', 'save_class_timetable');
select is((select array_agg(distinct v.fn order by v.fn) from canh_ngay_vn v join pg_temp.app_funcs() f on f.proname = v.fn
            where pg_temp.applied(v.version) and pg_temp.body(f.oid) ~* '\mcurrent_date\M'),
          null, 'Vá 999, 1006, 1009 còn: hàm tiền, giờ, lớp so ngày theo giờ Việt Nam (không còn current_date)');

-- (g) Mig 1013: hồ sơ lớp lấy «Kết thúc dự kiến» qua app.class_projected_end_date khi lớp chưa sinh buổi.
select is((select count(*)::int from pg_temp.app_funcs() f
            where pg_temp.applied('20261223001013') and f.proname = 'get_class_record'
              and pg_temp.body(f.oid) !~ 'class_projected_end_date'),
          0, 'Vá 1013 còn: hồ sơ lớp tính «Kết thúc dự kiến» từ Time Table khi chưa sinh buổi');

-- (h) Mig 1012 (R-GV-13, đường tìm chung): app.search_records tìm học sinh, lớp qua hàm khớp đã lọc phạm vi, không đọc search_text.
select is((select count(*)::int from pg_temp.app_funcs() f
            where pg_temp.applied('20261223001012') and f.proname = 'search_records'
              and not (pg_temp.body(f.oid) ~ 'search_match_student_ids' and pg_temp.body(f.oid) ~ 'search_match_class_ids')),
          0, 'Vá 1012 còn: tìm chung lấy học sinh, lớp qua hàm khớp đã lọc phạm vi (giáo viên không dò được mã cũ có SĐT)');

-- (i) Mig 1014 (R-GV-13): «Lớp của tôi» của giáo viên tìm theo mã, tên lớp, không theo search_text (có mã cũ chứa SĐT).
select is((select count(*)::int from pg_temp.app_funcs() f
            where pg_temp.applied('20261223001014') and f.proname = 'teacher_my_classes'
              and pg_temp.body(f.oid) ~ '\msearch_text\s+like'),
          0, 'Vá 1014 còn: Lớp của tôi không tìm theo search_text');

select * from finish();
rollback;
