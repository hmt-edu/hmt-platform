-- Migration 884 (Code E, 15/12/2026; số Chat cấp 13:02, anh Trường 09:14 + Chat 09:30): màn Điểm danh nói đúng vì sao bảng trống.
-- app.teacher_attendance_sheet(buổi): chép bản 20261214000872, thêm khoá 'excluded' = số em bị loại khỏi buổi theo lý do
-- (excluded_reason, mig 304: HET_GIO, BAO_LUU, KET_THUC, CHUA_TOI_NGAY_VAO). Chỉ số đếm, không tên em.
-- Ai gọi: như cũ (app.assert_session_access ATTENDANCE XEM).
-- app.mark_class_report_exported(buổi): chép bản 20261130000748, thêm luật chặn buổi không còn em nào (Chat 10:26 15/12): không ghi
-- cờ «đã xuất» cho báo cáo rỗng. Ai gọi: như cũ (app.assert_session_export_access). Không đổi bảng, RLS, quyền. Không thêm chỉ mục: lọc theo session_id
-- dùng chỉ mục của unique (session_id, student_id) (mig 102), mỗi buổi chỉ vài chục dòng.
create or replace function app.teacher_attendance_sheet(p_session_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  s app.class_session;
  v_session jsonb;
  v_statuses jsonb;
begin
  -- Luật R-GV-08, R-GV-13: chỉ người được phân công vào buổi (hoặc người có quyền rộng hơn) xem được.
  s := app.assert_session_access(p_session_id, 'ATTENDANCE', 'XEM');

  select jsonb_build_object(
           'id', s.id, 'status_code', s.status_code, 'type_code', s.type_code, 'session_no', s.session_no,
           'session_date', s.session_date, 'start_time', to_char(s.start_time, 'HH24:MI'), 'end_time', to_char(s.end_time, 'HH24:MI'),
           'class_code', c.code, 'subject_name', sub.name, 'class_type_name', ct.name, 'level_name', lv.name)
    into v_session
    from app.class c
    join app.catalog_item sub on sub.catalog_code = c.subject_catalog and sub.code = c.subject_code
    join app.catalog_item ct on ct.catalog_code = c.class_type_catalog and ct.code = c.class_type_code
    left join app.catalog_item lv on lv.catalog_code = c.level_catalog and lv.code = c.level_code
   where c.id = s.class_id;

  -- Luật R-DD-01: các trạng thái lấy từ danh mục (đổi tên được), không viết cứng ở giao diện.
  select coalesce(jsonb_agg(jsonb_build_object('code', ci.code, 'name', ci.name) order by ci.sort_order), '[]'::jsonb) into v_statuses
    from app.catalog_item ci where ci.catalog_code = 'ATTENDANCE_STATUS' and ci.is_active;

  -- Luật R-GIO-08: chưa Đã chốt thì chưa có danh sách.
  if s.status_code not in ('DA_CHOT', 'DONE') then
    return jsonb_build_object('session', v_session, 'statuses', v_statuses, 'listed', false, 'students', '[]'::jsonb);
  end if;

  return jsonb_build_object('session', v_session, 'statuses', v_statuses, 'listed', true,
    -- Luật R-GIO-03 (anh Trường 09:14 15/12): em bị loại khỏi buổi lúc chốt (hết giờ, bảo lưu, kết thúc, chưa tới ngày vào) không
    -- điểm danh được. Giáo viên không đọc được các dòng này (RLS chỉ dòng is_active) nên trả SỐ EM theo lý do, không tên em
    -- (R-GV-13), để màn Điểm danh nói đúng vì sao bảng trống.
    'excluded', coalesce((
      select jsonb_agg(jsonb_build_object('reason_code', x.reason, 'count', x.n) order by x.reason)
        from (select sa.excluded_reason as reason, count(*)::int as n
                from app.session_attendance sa
               where sa.session_id = s.id and not sa.is_active and sa.excluded_reason is not null
               group by sa.excluded_reason) x), '[]'::jsonb),
    'students', coalesce((
    select jsonb_agg(jsonb_build_object(
             'student_id', st.id, 'student_code', st.code, 'full_name', st.full_name, 'is_trial', sa.is_trial,
             -- Luật R-DD-05: ô phía vận hành chỉ để xem; giáo viên không ghi được (R-DD-02, R-DD-03).
             'ops_status_code', sa.ops_status_code,
             -- Luật R-DD-05: «Ghi chú gửi giáo viên» của vận hành (chỉ xem) và ghi chú của chính giáo viên. KHÔNG trả ops_note, contact_reason_code (R-GV-13).
             'ops_visible_note', sa.ops_visible_note, 'teacher_note', sa.teacher_note,
             'teacher_status_code', sa.teacher_status_code, 'teacher_marked_at', sa.teacher_marked_at,
             'has_review', exists (select from app.session_review_score sc where sc.attendance_id = sa.id and sc.state = 'DA_DANH_GIA')
                           or exists (select from app.exam_score es where es.attendance_id = sa.id and es.graded))
           order by st.full_name, st.id)
      from app.session_attendance sa
      join app.student st on st.id = sa.student_id
     where sa.session_id = s.id and sa.is_active), '[]'::jsonb));
end;
$$;

-- app.mark_class_report_exported(buổi): chép bản 20261130000748, thêm một luật (xem đầu file).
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
  s := app.assert_session_export_access(p_session_id);
  -- Cờ này quyết hạn «Chưa gửi PH» (R-GV-22): chỉ nhận buổi Đã chốt hoặc Done và đã tới giờ bắt đầu (giờ Việt Nam).
  if s.status_code not in ('DA_CHOT', 'DONE') then
    perform app.raise_error('HMT_BUOI_CHUA_XUAT_DUOC', 'Chỉ xuất báo cáo lớp cho buổi đã chốt hoặc đã hoàn tất.');
  end if;
  if (s.session_date + s.start_time) > (v_now at time zone 'Asia/Ho_Chi_Minh') then
    perform app.raise_error('HMT_BUOI_CHUA_XUAT_DUOC', 'Buổi chưa tới giờ học nên chưa xuất báo cáo lớp.');
  end if;
  -- Luật mới (Chat 10:26 15/12, theo anh chốt 09:47): buổi không còn em nào trong danh sách (lớp chưa ghi danh hoặc mọi em bị loại
  -- lúc chốt, R-GIO-03) thì không có báo cáo lớp: không ghi cờ «đã xuất» cho một tờ báo cáo rỗng.
  if not exists (select from app.session_attendance sa where sa.session_id = s.id and sa.is_active) then
    perform app.raise_error('HMT_BUOI_KHONG_CO_HOC_SINH', 'Buổi không có học sinh nào nên không có báo cáo lớp để xuất.');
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
