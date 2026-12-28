-- Migration 914 (code-e, 21/12/2026, thẻ 12.7 = M1 + M2 trong HOP-THU/DASHBOARD-VH-DU-LIEU.md; Chat chốt 13:33 21/12).
-- Dashboard Vận hành và Chăm sóc lớp, dải «Việc hôm nay». Chỉ THÊM tham số và hàm đọc; không bảng, cột mới.
-- (M1) Bốn tham số ngưỡng cho dashboard (nhóm «Vận hành lớp» ở QT-09, ghi đè được theo cơ sở): ops_class_fill_low, ops_class_fill_high,
--      ops_learning_attention, ops_exam_low_score. Hàm này chỉ dùng ops_class_fill_low; ba tham số kia cho các thẻ M3, M4 sau.
-- (M2) app.ops_today_tasks(cơ sở, việc, số dòng, bỏ qua): số đếm bốn ô và danh sách của một ô cho ngăn kéo.
--      Bốn ô: Vắng liên tiếp, Sắp hết giờ chưa có phiếu tái tục, Ticket quá hạn, Lớp dưới sĩ số.
-- Ngưỡng vắng liên tiếp: dùng tham số CSKH sẵn có absence_streak_sessions (hồ sơ học sinh 360° đang dùng); cổng Giáo viên vẫn dùng
--   teacher_attention_absent_streak. Chat chưa chốt gộp hai tham số (câu 2 mục 4 DASHBOARD-VH-DU-LIEU.md): ghi ở PR.
-- Sắp hết giờ: dùng đúng luật màn Sắp hết giờ (app.expiring_enrollment_rows: ngưỡng giờ upsale_hours_left_threshold, ngưỡng ngày
--   upsale_days_left_threshold, công tắc SAP_HET_GIO theo cơ sở); đo theo giờ, không theo buổi (câu 1 mục 4, ghi ở PR).
-- Quyền: Báo cáo · Xem, phạm vi như app.report_overview (mig 865): Toàn hệ thống chọn cơ sở tuỳ ý; phạm vi hẹp xem mọi cơ sở của mình,
--   chọn cơ sở khác bị chặn. Danh sách chỉ trả mã học sinh, mã lớp (không tên, không SĐT).
-- Chỉ mục: không thêm. Dùng class_session (class_id), session_attendance (session_id), ticket_branch_status_due_idx,
--   upsale_ticket_class_idx, note_contact_idx, enrollment_class (class_id). EXPLAIN dán ở PR.

select set_config('hmt.migration', 'on', false);
insert into app.setting_def (key, name, value_type, unit, min_value, max_value, value, allow_branch_override, module, legacy_ref, description)
values
  ('ops_class_fill_low', 'Dashboard: lớp dưới sĩ số', 'NUMERIC', '%', 0, 100, '50', true, 'VAN_HANH_LOP', null,
   'Lớp có số học sinh đang xếp dưới tỉ lệ này của sĩ số tối đa thì hiện ở «Lớp dưới sĩ số» và «Lớp cần xếp lại» trên Dashboard Vận hành. Không tính lớp kèm riêng.'),
  ('ops_class_fill_high', 'Dashboard: lớp gần đầy', 'NUMERIC', '%', 0, 200, '90', true, 'VAN_HANH_LOP', null,
   'Lớp có số học sinh đang xếp trên tỉ lệ này của sĩ số tối đa thì hiện ở «Lớp cần xếp lại» trên Dashboard Vận hành.'),
  ('ops_learning_attention', 'Dashboard: ngưỡng chuyên cần, bài tập', 'NUMERIC', '%', 0, 100, '70', true, 'VAN_HANH_LOP', null,
   'Lớp có tỉ lệ chuyên cần hoặc tỉ lệ làm bài tập về nhà dưới mức này thì hiện ở «Lớp cần chú ý» trên Dashboard Vận hành.'),
  ('ops_exam_low_score', 'Dashboard: điểm kiểm tra thấp', 'NUMERIC', 'điểm', 0, 10, '6.5', true, 'VAN_HANH_LOP', null,
   'Điểm kiểm tra trung bình (quy về thang 10) dưới mức này thì đánh dấu thấp ở bảng theo giáo viên trên Dashboard Vận hành.')
on conflict (key) do nothing;
select set_config('hmt.migration', '', false);

-- ---------------------------------------------------------------------------
-- app.ops_report_branches(cơ sở) → uuid[]: các cơ sở người gọi được xem ở Dashboard; null = toàn hệ thống. Nội bộ.
-- Luật quyền (như app.report_overview, mig 865): phải có Báo cáo · Xem (HMT_KHONG_CO_QUYEN nếu không);
--   Toàn hệ thống: không chọn = mọi cơ sở, chọn = đúng cơ sở đó; phạm vi hẹp: không chọn = mọi cơ sở của mình, chọn cơ sở ngoài phạm vi bị chặn.
create function app.ops_report_branches(p_branch_id uuid)
returns uuid[]
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_scope text := app.permission_scope('REPORT', 'XEM');
begin
  if v_scope is null then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền xem báo cáo.');
  end if;
  if v_scope = 'TOAN_HE_THONG' then
    return case when p_branch_id is null then null else array[p_branch_id] end;
  end if;
  if p_branch_id is not null then
    if not app.in_my_branches(p_branch_id) then
      perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn chỉ xem được báo cáo của cơ sở mình.');
    end if;
    return array[p_branch_id];
  end if;
  return coalesce((select app.my_branch_ids()), '{}'::uuid[]);
end;
$$;
revoke execute on function app.ops_report_branches(uuid) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- app.ops_absent_streak_rows(các cơ sở): học sinh vắng liên tiếp ở lớp đang chạy. Nội bộ.
-- Luật (cùng cách đếm với app.teacher_absent_streak_students, mig 831): chuỗi buổi ĐÃ ĐIỂM DANH gần nhất (Đã chốt hoặc Done, ngày ≤ hôm nay)
--   mà em đều vắng (có phép hoặc không phép); học thử không tính; em phải còn xếp lớp (dòng lớp chưa kết thúc).
-- Ngưỡng: absence_streak_sessions theo cơ sở của lớp. Lớp đang chạy = lớp Đã duyệt (chưa đóng).
create function app.ops_absent_streak_rows(p_branches uuid[])
returns table (class_id uuid, class_code text, branch_id uuid, student_id uuid, streak bigint, last_absent_date date)
language sql
stable
security definer
set search_path = ''
as $$
  with cls as (
    select c.id, c.code, c.branch_id, app.get_setting_int('absence_streak_sessions', c.branch_id)::integer as n
      from app.class c
     where c.status_code = 'DA_DUYET'
       and (p_branches is null or c.branch_id = any (p_branches))
  ), m as (
    -- Mỗi (lớp, em, buổi đã điểm danh), mới → cũ; broken = số buổi KHÔNG vắng từ buổi mới nhất tới dòng này (0 = chuỗi chưa đứt).
    select a.*, count(*) filter (where not a.absent)
             over (partition by a.class_id, a.student_id order by a.session_date desc, a.start_time desc, a.session_id) as broken
      from (
        select cls.id as class_id, sa.student_id, s.id as session_id, s.session_date, s.start_time,
               sa.teacher_status_code in ('VANG_CO_PHEP', 'VANG_KHONG_PHEP') as absent
          from cls
          join app.class_session s on s.class_id = cls.id and s.status_code in ('DA_CHOT', 'DONE')
                                  and s.session_date <= (now() at time zone 'Asia/Ho_Chi_Minh')::date
          join app.session_attendance sa on sa.session_id = s.id and sa.is_active and not sa.is_trial and sa.teacher_status_code is not null
      ) a
  ), st as (
    select m.class_id, m.student_id, count(*) as streak, max(m.session_date) as last_absent_date
      from m where m.broken = 0 and m.absent group by m.class_id, m.student_id
  )
  select cls.id, cls.code, cls.branch_id, st.student_id, st.streak, st.last_absent_date
    from st
    join cls on cls.id = st.class_id and st.streak >= cls.n
   where exists (select from app.enrollment_class ec join app.enrollment e on e.id = ec.enrollment_id
                  where ec.class_id = st.class_id and e.student_id = st.student_id and ec.end_date is null);
$$;
revoke execute on function app.ops_absent_streak_rows(uuid[]) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- app.ops_expiring_rows(các cơ sở): học sinh hết giờ hoặc sắp hết giờ mà CHƯA có phiếu tái tục đang mở cho lớp đó. Nội bộ.
-- Luật: «hết giờ / sắp hết giờ» lấy nguyên từ app.expiring_enrollment_rows (màn Sắp hết giờ, GD-07: tham số giờ, ngày, công tắc theo cơ sở);
--   chỉ lấy HET_GIO, SAP_HET_GIO (không lấy «Sắp hết hạn gói», «Quá hạn còn giờ»: còn giờ học).
-- «Chưa có phiếu» = không có app.upsale_ticket chưa đóng của đúng em và lớp đó.
create function app.ops_expiring_rows(p_branches uuid[])
returns table (student_id uuid, class_id uuid, branch_id uuid, hours_left numeric, projected_end date, status_code text)
language sql
stable
security definer
set search_path = ''
as $$
  select t.student_id, t.class_id, t.branch_id, t.hours_left, t.projected_end, t.status_code
    from app.expiring_enrollment_rows(null, 'TOAN_HE_THONG') t
   where t.status_code in ('HET_GIO', 'SAP_HET_GIO')
     and (p_branches is null or t.branch_id = any (p_branches))
     and not exists (select from app.upsale_ticket u
                      where u.student_id = t.student_id and u.class_id = t.class_id and u.closed_at is null);
$$;
revoke execute on function app.ops_expiring_rows(uuid[]) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- app.ops_overdue_ticket_rows(các cơ sở): ticket chưa xử lý xong đã quá hạn xử lý. Nội bộ.
-- Luật: đúng công thức «Quá hạn» của Việc của tôi (app.work_tickets_overdue): trạng thái khác Đã xử lý, Đã đóng, Đã huỷ và hạn xử lý < bây giờ.
create function app.ops_overdue_ticket_rows(p_branches uuid[])
returns table (ticket_id uuid, ticket_code text, ticket_type text, branch_id uuid, resolve_due_at timestamptz, assignee_id uuid)
language sql
stable
security definer
set search_path = ''
as $$
  select t.id, t.code, t.ticket_type, t.branch_id, t.resolve_due_at, t.assignee_id
    from app.ticket t
   where t.status_code not in ('DA_XU_LY', 'DA_DONG', 'DA_HUY')
     and t.resolve_due_at < now()
     and (p_branches is null or t.branch_id = any (p_branches));
$$;
revoke execute on function app.ops_overdue_ticket_rows(uuid[]) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- app.ops_underfilled_rows(các cơ sở): lớp đang chạy có số em đang xếp dưới ngưỡng ops_class_fill_low % sĩ số tối đa. Nội bộ.
-- Luật: lớp Đã duyệt; bỏ lớp kèm riêng (LR) và lớp chưa đặt sĩ số tối đa (0); số em đang xếp = dòng lớp chưa kết thúc
--   (cùng cách đếm sĩ số của report.class_attendance). Ngưỡng theo cơ sở của lớp.
create function app.ops_underfilled_rows(p_branches uuid[])
returns table (class_id uuid, class_code text, branch_id uuid, subject_code text, grade_code text, active_students bigint, max_students integer)
language sql
stable
security definer
set search_path = ''
as $$
  select x.id, x.code, x.branch_id, x.subject_code, x.grade_code, x.active, x.max_students
    from (
      select c.id, c.code, c.branch_id, c.subject_code, c.grade_code, c.max_students,
             (select count(*) from app.enrollment_class ec where ec.class_id = c.id and ec.end_date is null) as active
        from app.class c
       where c.status_code = 'DA_DUYET'
         and c.class_type_code <> 'LR'
         and c.max_students > 0
         and (p_branches is null or c.branch_id = any (p_branches))
    ) x
   where x.active * 100 < x.max_students * app.get_setting_numeric('ops_class_fill_low', x.branch_id); -- allow-number: quy phần trăm
$$;
revoke execute on function app.ops_underfilled_rows(uuid[]) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- app.ops_today_tasks(cơ sở, việc, số dòng, bỏ qua) → jsonb. Ai gọi: người có Báo cáo · Xem (phạm vi xem app.ops_report_branches).
-- Kết quả: {as_of, counts {VANG_LIEN_TIEP, SAP_HET_GIO, TICKET_QUA_HAN, LOP_THIEU_SI_SO}, task, total, rows}.
--   p_task null: chỉ số đếm (rows rỗng). p_task là một trong bốn mã: thêm danh sách của ô đó, phân trang ở DB (mặc định, tối đa theo cài đặt).
--   p_task khác bốn mã: HMT_THAM_SO_SAI.
-- Danh sách chỉ trả mã (học sinh, lớp, ticket) và ngày; không tên, không SĐT học sinh, phụ huynh.
create function app.ops_today_tasks(p_branch_id uuid default null, p_task text default null, p_limit integer default null, p_offset integer default 0)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_branches uuid[] := app.ops_report_branches(p_branch_id);
  v_limit integer := least(greatest(coalesce(p_limit, app.get_setting_int('list_page_size_default')), 1), app.get_setting_int('list_page_size_max'));
  v_offset integer := greatest(coalesce(p_offset, 0), 0);
  v_today date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
  v_counts jsonb;
  v_list jsonb := jsonb_build_object('total', 0, 'rows', '[]'::jsonb);
begin
  if p_task is not null and p_task not in ('VANG_LIEN_TIEP', 'SAP_HET_GIO', 'TICKET_QUA_HAN', 'LOP_THIEU_SI_SO') then
    perform app.raise_error('HMT_THAM_SO_SAI', 'Ô việc không hợp lệ.');
  end if;
  v_counts := jsonb_build_object(
    'VANG_LIEN_TIEP', (select count(*) from app.ops_absent_streak_rows(v_branches)),
    'SAP_HET_GIO', (select count(*) from app.ops_expiring_rows(v_branches)),
    'TICKET_QUA_HAN', (select count(*) from app.ops_overdue_ticket_rows(v_branches)),
    'LOP_THIEU_SI_SO', (select count(*) from app.ops_underfilled_rows(v_branches)));
  if p_task is not null then
    v_list := app.ops_today_task_page(p_task, v_branches, v_limit, v_offset, v_today);
  end if;
  return jsonb_build_object('as_of', v_today, 'counts', v_counts, 'task', p_task,
                            'total', v_list -> 'total', 'rows', v_list -> 'rows');
end;
$$;

-- app.ops_today_task_page(việc, các cơ sở, số dòng, bỏ qua, hôm nay) → {total, rows}: danh sách một ô cho ngăn kéo. Nội bộ.
-- Thứ tự: vắng liên tiếp chuỗi dài trước; sắp hết giờ hết sớm trước (hết giờ, chưa dự báo được đứng đầu); ticket trễ lâu trước; lớp thưa nhất trước.
create function app.ops_today_task_page(p_task text, p_branches uuid[], p_limit integer, p_offset integer, p_today date)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_total bigint := 0;
  v_rows jsonb := '[]'::jsonb;
begin
  if p_task = 'VANG_LIEN_TIEP' then
    -- Lần liên hệ gần nhất: ghi chú có kênh liên hệ trên hồ sơ học sinh hoặc phụ huynh của em (mig 694); chỉ trả thời điểm, không nội dung.
    with r as (select r.*, stu.code as student_code, stu.parent_id
                 from app.ops_absent_streak_rows(p_branches) r join app.student stu on stu.id = r.student_id),
         page as (select * from r order by r.streak desc, r.class_code, r.student_code limit p_limit offset p_offset)
    select (select count(*) from r),
           coalesce(jsonb_agg(jsonb_build_object('student_id', p.student_id, 'student_code', p.student_code, 'class_id', p.class_id,
             'class_code', p.class_code, 'streak', p.streak, 'last_absent_date', p.last_absent_date,
             'last_contact_at', (select max(n.created_at) from app.note n
                                  where n.contact_channel_code is not null and not n.is_cancelled
                                    and ((n.entity_type = 'STUDENT' and n.entity_id = p.student_id)
                                         or (n.entity_type = 'PARENT' and n.entity_id = p.parent_id))))
             order by p.streak desc, p.class_code, p.student_code), '[]'::jsonb)
      into v_total, v_rows from page p;
  elsif p_task = 'SAP_HET_GIO' then
    with r as (select r.*, stu.code as student_code, c.code as class_code
                 from app.ops_expiring_rows(p_branches) r join app.student stu on stu.id = r.student_id join app.class c on c.id = r.class_id),
         page as (select * from r order by r.projected_end nulls first, r.hours_left, r.student_code limit p_limit offset p_offset)
    select (select count(*) from r),
           coalesce(jsonb_agg(jsonb_build_object('student_id', p.student_id, 'student_code', p.student_code, 'class_id', p.class_id,
             'class_code', p.class_code, 'hours_left', p.hours_left, 'projected_end', p.projected_end, 'status_code', p.status_code)
             order by p.projected_end nulls first, p.hours_left, p.student_code), '[]'::jsonb)
      into v_total, v_rows from page p;
  elsif p_task = 'TICKET_QUA_HAN' then
    with r as (select * from app.ops_overdue_ticket_rows(p_branches)),
         page as (select * from r order by r.resolve_due_at, r.ticket_code limit p_limit offset p_offset)
    select (select count(*) from r),
           coalesce(jsonb_agg(jsonb_build_object('ticket_id', p.ticket_id, 'ticket_code', p.ticket_code, 'ticket_type', p.ticket_type,
             'resolve_due_at', p.resolve_due_at, 'days_late', p_today - (p.resolve_due_at at time zone 'Asia/Ho_Chi_Minh')::date,
             'assignee_name', app.staff_display_name(p.assignee_id))
             order by p.resolve_due_at, p.ticket_code), '[]'::jsonb)
      into v_total, v_rows from page p;
  elsif p_task = 'LOP_THIEU_SI_SO' then
    with r as (select r.*, b.code as branch_code from app.ops_underfilled_rows(p_branches) r join app.branch b on b.id = r.branch_id),
         page as (select * from r order by r.active_students::numeric / r.max_students, r.class_code limit p_limit offset p_offset)
    select (select count(*) from r),
           coalesce(jsonb_agg(jsonb_build_object('class_id', p.class_id, 'class_code', p.class_code, 'branch_code', p.branch_code,
             'subject_code', p.subject_code, 'grade_code', p.grade_code, 'active_students', p.active_students, 'max_students', p.max_students)
             order by p.active_students::numeric / p.max_students, p.class_code), '[]'::jsonb)
      into v_total, v_rows from page p;
  end if;
  return jsonb_build_object('total', v_total, 'rows', v_rows);
end;
$$;
revoke execute on function app.ops_today_task_page(text, uuid[], integer, integer, date) from public, anon, authenticated;

revoke execute on function app.ops_today_tasks(uuid, text, integer, integer) from public, anon;
grant execute on function app.ops_today_tasks(uuid, text, integer, integer) to authenticated;
