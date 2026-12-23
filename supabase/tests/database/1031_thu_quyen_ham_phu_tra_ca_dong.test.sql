-- Mig 1031 (Chat 12:09 23/12/2026): chín hàm phụ security definer trả cả dòng bảng không còn gọi thẳng được (public, anon, authenticated);
-- các hàm nghiệp vụ gọi chúng vẫn gọi được và vẫn chạy bằng quyền chủ. Luồng thật từng nhóm chạy ở các bài sẵn có trong cùng CI:
-- lịch hẹn 017, 033; báo giá 046, 050; phiếu test 022, 031, 773; buổi học 102, 104, 109, 649, 748.
begin;
create extension if not exists pgtap with schema extensions;
select no_plan();

create temp table helper (name text primary key);
insert into helper values ('appointment_for_update'), ('assert_quotation_helper_access'), ('assert_review_writable'),
  ('assert_session_access'), ('assert_session_export_access'), ('opp_latest_test'), ('previous_session'),
  ('student_test_filtered'), ('test_for_update');

-- Luật (chặn): không vai người dùng nào gọi thẳng được bản nào của chín hàm.
select is((select count(*)::int from pg_proc p join helper h on h.name = p.proname where p.pronamespace = 'app'::regnamespace) >= 9, true,
          'Có đủ chín hàm phụ trong DB');
select is((select string_agg(p.oid::regprocedure::text || ' ' || r.role, ', ' order by 1)
             from pg_proc p join helper h on h.name = p.proname
             cross join (values ('anon'), ('authenticated')) r(role)
            where p.pronamespace = 'app'::regnamespace and has_function_privilege(r.role, p.oid, 'execute')),
          null, 'anon, authenticated không gọi thẳng được hàm phụ nào');
select is((select string_agg(p.oid::regprocedure::text, ', ')
             from pg_proc p join helper h on h.name = p.proname
            where p.pronamespace = 'app'::regnamespace and not p.prosecdef),
          null, 'Chín hàm phụ vẫn là security definer (không đổi thân)');

-- Luật (đúng): hàm nghiệp vụ gọi hàm phụ vẫn gọi được và là security definer (chạy bằng quyền chủ nên không vướng quyền vừa thu).
create temp table caller (name text primary key);
insert into caller values ('cancel_appointment'), ('reschedule_appointment'), ('complete_appointment'), ('reopen_appointment'),
  ('preview_quotation_lines'), ('list_sellable_packages'), ('list_applicable_discount_policies'), ('list_applicable_gift_policies'),
  ('cancel_student_test'), ('complete_student_test'), ('enter_test_result'), ('reschedule_student_test'), ('start_student_test'),
  ('list_student_tests'), ('student_test_board'), ('student_test_group_counts'), ('export_student_tests'),
  ('opportunity_group_counts'), ('session_overview'), ('session_export_data'), ('teacher_my_homework_to_grade'),
  ('open_session_review'), ('set_review_scores'), ('cancel_session'), ('close_session');
select is((select string_agg(c.name, ', ') from caller c
            where not exists (select 1 from pg_proc p where p.pronamespace = 'app'::regnamespace and p.proname = c.name
                                and p.prosecdef and has_function_privilege('authenticated', p.oid, 'execute'))),
          null, 'Hàm nghiệp vụ gọi hàm phụ: authenticated vẫn gọi được, đều là security definer');

-- app.homework_progress là hàm nội bộ (đã thu quyền người dùng), chạy bằng quyền chủ khi hàm khác gọi; không nằm trong danh sách trên.
-- Chặn: hàm invoker duy nhất gọi hàm phụ (app.session_previous) không cấp cho người dùng; chỉ app.session_overview (definer) gọi.
select is(has_function_privilege('authenticated', 'app.session_previous(uuid)', 'execute'), false,
          'app.session_previous (invoker) không cấp cho authenticated');

-- Chặn: gọi thẳng như người dùng thì bị từ chối (42501).
set local role authenticated;
select throws_ok($$select app.previous_session(gen_random_uuid())$$, '42501', null, 'authenticated gọi thẳng previous_session bị từ chối');
select throws_ok($$select app.test_for_update(gen_random_uuid(), 'HUY')$$, '42501', null, 'authenticated gọi thẳng test_for_update bị từ chối');
select throws_ok($$select app.appointment_for_update(gen_random_uuid(), 'HUY')$$, '42501', null,
                 'authenticated gọi thẳng appointment_for_update bị từ chối');
reset role;

select * from finish();
rollback;
