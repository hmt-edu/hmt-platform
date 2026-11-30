-- Migration 748 (Code C, 30/11/2026, thẻ C-30-18, Chat chốt 12:20): MỘT hàm đọc cho phần xuất của cổng Giáo viên (khung GV2-02):
-- báo cáo lớp (ảnh dài + PDF, gửi nhóm Zalo lớp) và phiếu từng em (ảnh 1080px, PDF A4 một trang). Giao diện dựng ở PR sau, chỉ đọc hàm này.
-- Luật: R-GV-22 (nội dung báo cáo lớp, phiếu em), R-GV-21 (nhận xét chung cả lớp), R-GV-04 (em vắng không tính điểm, chỉ ghi trạng thái),
-- R-GV-12 (BTVN), R-V2-38 (cờ xuất), R-V2-40 (giáo viên tự xuất, tệp tạo trên trình duyệt).
-- Số nhận xét lấy từ app.session_review_facts (migration 745, Code A): cùng một nơi định nghĩa ô điểm được tính với Chi tiết lớp và báo cáo,
-- để không lệch số. TB trong một buổi = cộng mọi ô được tính rồi chia (không lấy trung bình của trung bình), giống migration 738, 745;
-- «So với N buổi trước» = trung bình các TB từng buổi, cùng cách mũi tên xu hướng ở migration 745.
-- Phiếu em KHÔNG in TB nhóm, Điểm TB (R-GV-22 không liệt kê) — hàm vẫn trả số, giao diện quyết định in hay không (cờ ở giao diện, không đổi DB).

-- C-30-22 (Chat 14:30, RS-30-42): «So với N buổi trước» trên phiếu em, radar dùng tham số RIÊNG (mặc định 4 theo khung GV2-02);
-- teacher_trend_review_window chỉ cho mũi tên xu hướng ở hồ sơ, Chi tiết lớp. QT-09, nhóm «SLA giáo viên», ghi đè theo cơ sở.
select set_config('hmt.migration', 'on', false);
insert into app.setting_def (key, name, value_type, unit, min_value, max_value, value, allow_branch_override, module, legacy_ref, description)
values ('teacher_report_compare_sessions', 'Phiếu nhận xét: số buổi trước để so sánh', 'INT', 'buổi', 1, 12, '4', true, 'SLA_GIAO_VIEN', null,
        'Phiếu từng em: điểm buổi này so với trung bình của bấy nhiêu buổi có nhận xét ngay trước đó (biểu đồ radar, «So với N buổi trước»).')
on conflict (key) do nothing;
select set_config('hmt.migration', '', false);

-- ---------------------------------------------------------------------------
-- Quyền xuất (anh chốt 30/11 12:46): giáo viên, trợ giảng của buổi; CSKH, Quản lý cơ sở, Admin xuất thay. Vai khác (kể cả vai có
-- Điểm danh · Xem như Sales) bị chặn. Phạm vi cơ sở vẫn theo Điểm danh · Xem (app.assert_session_access). Admin cần MFA (has_role_or_admin).
-- Dùng chung cho đọc dữ liệu xuất và hai hàm ghi cờ xuất (báo cáo lớp, phiếu từng em) để ba chỗ không lệch.
-- ---------------------------------------------------------------------------
create or replace function app.assert_session_export_access(p_session_id uuid)
returns app.class_session
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  s app.class_session;
begin
  s := app.assert_session_access(p_session_id, 'ATTENDANCE', 'XEM');
  if (select auth.uid()) is distinct from s.teacher_id and (select auth.uid()) is distinct from s.assistant_id
     and not app.has_role_or_admin(array['CSKH', 'BRANCH_MANAGER']) then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Chỉ giáo viên, trợ giảng của buổi, CSKH, Quản lý cơ sở hoặc Admin được xuất báo cáo, phiếu nhận xét.');
  end if;
  return s;
end;
$$;
revoke execute on function app.assert_session_export_access(uuid) from public, anon, authenticated;

-- app.session_export_students(buổi, buổi trước, số buổi so sánh): phần «students» của app.session_export_data (nội bộ, nơi gọi đã kiểm quyền).
-- Luật từng em: R-GV-04 em vắng chỉ ghi trạng thái; số nhận xét qua app.session_review_facts (745); BTVN buổi trước theo homework_result của
-- bài giao ở buổi trước (R-GV-12), em vắng lúc giao bài thì không có dòng (null).
create or replace function app.session_export_students(p_session_id uuid, p_prev_id uuid, p_window integer)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  s app.class_session;
  v_earlier uuid[];
begin
  select * into s from app.class_session where id = p_session_id;
  -- Buổi trước của lớp có thể có nhận xét (Đã chốt, Done), cũ hơn buổi này.
  select coalesce(array_agg(ps.id), '{}') into v_earlier
    from app.class_session ps
   where ps.class_id = s.class_id and ps.status_code in ('DA_CHOT', 'DONE')
     and (ps.session_date, ps.start_time, ps.id) < (s.session_date, s.start_time, s.id);
  return (
    with v as materialized (select * from app.session_review_facts(array[s.id])),
    roster as (
      select sa.id as attendance_id, sa.student_id, st.full_name, sa.is_trial, sa.teacher_status_code,
             coalesce(sa.teacher_status_code in ('CO_MAT', 'DI_MUON'), false) as present
        from app.session_attendance sa join app.student st on st.id = sa.student_id
       where sa.session_id = s.id and sa.is_active
    ), fe as materialized (
      select f.* from app.session_review_facts(v_earlier) f where f.student_id in (select r.student_id from roster r)
    ), earlier as (
      -- TB từng buổi trước của từng em, rồi đánh số mới nhất trước.
      select e.student_id, e.session_id, e.avg_score,
             row_number() over (partition by e.student_id order by ps.session_date desc, ps.start_time desc, ps.id desc) as rn
        from (select fe.student_id, fe.session_id, avg(fe.score) as avg_score from fe group by fe.student_id, fe.session_id) e
        join app.class_session ps on ps.id = e.session_id
    ), prev_avg as (
      select ea.student_id, avg(ea.avg_score) as avg_score, count(*) as n from earlier ea where ea.rn <= p_window group by ea.student_id
    ), prev_group as (
      -- Biểu đồ radar «so với N buổi trước»: cùng N buổi như prev_avg, TB nhóm từng buổi rồi lấy trung bình theo nhóm.
      select g.student_id, g.group_code, avg(g.avg_score) as avg_score
        from (select fe.student_id, fe.session_id, fe.group_code, avg(fe.score) as avg_score from fe group by fe.student_id, fe.session_id, fe.group_code) g
        join earlier ea on ea.student_id = g.student_id and ea.session_id = g.session_id and ea.rn <= p_window
       group by g.student_id, g.group_code
    )
    select coalesce((
        select jsonb_agg(jsonb_build_object(
                 'student_id', r.student_id, 'full_name', r.full_name, 'is_trial', r.is_trial,
                 'attendance_code', r.teacher_status_code,
                 'attendance_name', (select ci.name from app.catalog_item ci where ci.catalog_code = 'ATTENDANCE_STATUS' and ci.code = r.teacher_status_code),
                 'present', r.present,
                 'comment', case when r.present then sr.teacher_comment end,
                 'improvement', case when r.present then sr.improvement_note end,
                 'scores', case when r.present then coalesce((
                     select jsonb_object_agg(rc.criterion_id::text, sc.score)
                       from app.session_review_score sc join app.session_review_criterion rc on rc.id = sc.session_criterion_id and rc.enabled
                      where sc.attendance_id = r.attendance_id and sc.state = 'DA_DANH_GIA'), '{}'::jsonb) end,
                 'group_avg', case when r.present then coalesce((
                     select jsonb_object_agg(x.group_code, x.avg_score)
                       from (select v.group_code, round(avg(v.score), 2) as avg_score from v where v.student_id = r.student_id group by v.group_code) x), -- allow-number: làm tròn 2 chữ số thập phân của điểm
                     '{}'::jsonb) end,
                 'review_avg', case when r.present then (select round(avg(v.score), 2) from v where v.student_id = r.student_id) end, -- allow-number: làm tròn 2 chữ số thập phân của điểm
                 'prev_avg', case when r.present then (select round(pa.avg_score, 2) from prev_avg pa where pa.student_id = r.student_id) end, -- allow-number: làm tròn 2 chữ số thập phân của điểm
                 'prev_group_avg', case when r.present then coalesce((
                     select jsonb_object_agg(pg.group_code, round(pg.avg_score, 2)) from prev_group pg where pg.student_id = r.student_id), -- allow-number: làm tròn 2 chữ số thập phân của điểm
                     '{}'::jsonb) end,
                 'prev_count', case when r.present then coalesce((select pa.n from prev_avg pa where pa.student_id = r.student_id), 0) end,
                 'prev_homework', case when p_prev_id is null then null else (
                     select jsonb_build_object('status_code', hr.status_code, 'score', hr.score,
                                               'status_name', (select ci.name from app.catalog_item ci
                                                                where ci.catalog_code = 'HOMEWORK_STATUS' and ci.code = hr.status_code))
                       from app.homework_result hr where hr.session_id = p_prev_id and hr.student_id = r.student_id) end)
               order by r.full_name, r.student_id)
          from roster r left join app.session_student_review sr on sr.attendance_id = r.attendance_id), '[]'::jsonb));
end;
$$;
revoke execute on function app.session_export_students(uuid, uuid, integer) from public, anon, authenticated;

-- app.session_export_data(buổi) → jsonb:
--   session {session_id, status_code, type_code, session_no, session_date, start_time, end_time, class_code, subject_name,
--            teacher_name, assistant_name, content_lines[], class_comment, homework_text, next_session{session_no, session_date, start_time}|null}
--   attendance {present, total}: sĩ số «Có mặt x/y» của buổi (em đang trong danh sách buổi, kể cả học thử; Có mặt + Đi muộn).
--   criteria [{criterion_id, name, group_code, levels[5]}]: tiêu chí ĐANG BẬT theo thứ tự, levels là mô tả mức 1..5.
--   class_review {groups[{group_code, avg}], avg}: TB 3 nhóm và TB chung của cả lớp ở buổi này.
--   prev_homework {session_id, session_no, session_date, homework_text}|null: bài giao ở buổi trước (BTVN buổi trước).
--   report_exported {exported_at, exported_by_name, export_count}|null: cờ buổi «Đã xuất báo cáo lớp» (migration 731).
--   trend_window: số buổi so sánh ở «So với N buổi trước» (tham số teacher_report_compare_sessions, riêng cho phiếu, C-30-22).
--   students [{student_id, full_name, is_trial, attendance_code, attendance_name, present, comment, improvement,
--              scores{criterion_id: mức}, group_avg{nhóm: TB}, review_avg, prev_avg, prev_group_avg{nhóm: TB}, prev_count, prev_homework{status_code, status_name, score}|null}]
--   Em vắng (present = false): scores, group_avg, review_avg, prev_avg, lời nhắn là null/rỗng (R-GV-04: chỉ ghi trạng thái).
--   prev_avg: TB của TB từng buổi trong tối đa trend_window buổi gần nhất TRƯỚC buổi này mà em có ô được tính (cùng cách mũi tên xu hướng 745).
-- Ai gọi: app.assert_session_export_access (giáo viên, trợ giảng của buổi; CSKH, Quản lý cơ sở, Admin trong phạm vi buổi). Hàm chỉ đọc, không ghi cờ; giao diện xuất xong gọi mark_class_report_exported / set_review_exported.
create or replace function app.session_export_data(p_session_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  s app.class_session;
  c app.class;
  v_prev app.class_session;
  v_window integer;
begin
  s := app.assert_session_export_access(p_session_id);
  select * into c from app.class where id = s.class_id;
  v_prev := app.previous_session(s.id);
  v_window := app.get_setting_int('teacher_report_compare_sessions', s.branch_id)::integer;

  return (
    with v as materialized (select * from app.session_review_facts(array[s.id])),
    roster as (
      select sa.id as attendance_id, sa.student_id, st.full_name, sa.is_trial, sa.teacher_status_code,
             coalesce(sa.teacher_status_code in ('CO_MAT', 'DI_MUON'), false) as present
        from app.session_attendance sa join app.student st on st.id = sa.student_id
       where sa.session_id = s.id and sa.is_active
    ), crit as (
      select x.value as item, x.ord from jsonb_array_elements(app.session_review_sheet(s.id)) with ordinality x (value, ord)
       where (x.value ->> 'enabled')::boolean
    ), grp as (
      select rc.group_code, min(rc.sort_order) as ord from app.session_review_criterion rc
       where rc.session_id = s.id and rc.enabled group by rc.group_code
    )
    select jsonb_build_object(
      'session', jsonb_build_object(
        'session_id', s.id, 'status_code', s.status_code, 'type_code', s.type_code, 'session_no', s.session_no,
        'session_date', s.session_date, 'start_time', s.start_time, 'end_time', s.end_time, 'class_code', c.code,
        'subject_name', (select ci.name from app.catalog_item ci where ci.catalog_code = 'SUBJECT' and ci.code = c.subject_code),
        'teacher_name', (select u.display_name from app.user_account u where u.id = s.teacher_id),
        'assistant_name', (select u.display_name from app.user_account u where u.id = s.assistant_id),
        'content_lines', coalesce((select jsonb_agg(l.line_text order by l.sort_order) from app.session_content_line l
                                    where l.session_id = s.id and l.is_active), '[]'::jsonb),
        'class_comment', (select sc.class_comment from app.session_content sc where sc.session_id = s.id),
        'homework_text', (select sc.homework_text from app.session_content sc where sc.session_id = s.id),
        -- Hạn nộp BTVN mới = buổi kế tiếp của lớp (BTVN chấm ở buổi kế, R-GV-12); buổi Huỷ không tính.
        'next_session', (select jsonb_build_object('session_no', ns.session_no, 'session_date', ns.session_date, 'start_time', ns.start_time)
                           from app.class_session ns
                          where ns.class_id = s.class_id and ns.status_code in ('NHAP', 'DA_CHOT', 'DONE')
                            and (ns.session_date, ns.start_time, ns.id) > (s.session_date, s.start_time, s.id)
                          order by ns.session_date, ns.start_time, ns.id limit 1)),
      'attendance', jsonb_build_object('present', (select count(*) from roster r where r.present), 'total', (select count(*) from roster)),
      'criteria', coalesce((select jsonb_agg(jsonb_build_object('criterion_id', cr.item -> 'criterion_id', 'name', cr.item -> 'name',
                                                                'group_code', cr.item -> 'group_code', 'levels', cr.item -> 'levels') order by cr.ord)
                              from crit cr), '[]'::jsonb),
      'class_review', jsonb_build_object(
        'groups', coalesce((select jsonb_agg(jsonb_build_object('group_code', g.group_code,
                                                                'avg', (select round(avg(v.score), 2) from v where v.group_code = g.group_code)) -- allow-number: làm tròn 2 chữ số thập phân của điểm
                                             order by g.ord) from grp g), '[]'::jsonb),
        'avg', (select round(avg(v.score), 2) from v)), -- allow-number: làm tròn 2 chữ số thập phân của điểm
      'prev_homework', case when v_prev.id is null then null else (
        select jsonb_build_object('session_id', v_prev.id, 'session_no', v_prev.session_no, 'session_date', v_prev.session_date,
                                  'homework_text', sc.homework_text)
          from app.session_content sc where sc.session_id = v_prev.id and sc.homework_text is not null) end,
      'report_exported', (select jsonb_build_object('exported_at', cr.last_exported_at, 'exported_by_name', app.staff_display_name(cr.last_exported_by),
                                                    'export_count', cr.export_count)
                            from app.session_class_report cr where cr.session_id = s.id),
      'trend_window', v_window,
      'students', app.session_export_students(s.id, v_prev.id, v_window)));
end;
$$;
comment on function app.session_export_data(uuid) is 'Dữ liệu xuất báo cáo lớp và phiếu từng em của một buổi (khung GV2-02, R-GV-22). Chỉ đọc; số nhận xét qua app.session_review_facts.';
revoke execute on function app.session_export_data(uuid) from public, anon, authenticated;
grant execute on function app.session_export_data(uuid) to authenticated;

-- ---------------------------------------------------------------------------
-- Hai hàm ghi cờ xuất: chép nguyên bản (731, 727), chỉ đổi dòng kiểm quyền sang app.assert_session_export_access.
-- ---------------------------------------------------------------------------
-- app.mark_class_report_exported(buổi): xem migration 731.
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

-- app.set_review_exported(buổi, em, bật/tắt): xem migration 727 (R-V2-38: chỉ giữ lần gần nhất, ghi người xuất).
create or replace function app.set_review_exported(p_session_id uuid, p_student_id uuid, p_exported boolean)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  s app.class_session;
  v_att uuid;
  v_on boolean := coalesce(p_exported, false);
begin
  s := app.assert_session_export_access(p_session_id);
  select id into v_att from app.session_attendance where session_id = p_session_id and student_id = p_student_id and is_active;
  if v_att is null then
    perform app.raise_error('HMT_EM_KHONG_TRONG_DANH_SACH', 'Em không nằm trong danh sách buổi này.');
  end if;
  -- Luật BA 11: cờ ghi tên người xuất (CSKH xuất thay được); R-V2-38: chỉ giữ lần gần nhất.
  insert into app.session_student_review (attendance_id, session_id, branch_id, exported, exported_by, exported_at)
  values (v_att, p_session_id, s.branch_id, v_on, case when v_on then auth.uid() end, case when v_on then now() end)
  on conflict (attendance_id) do update set exported = excluded.exported, exported_by = excluded.exported_by, exported_at = excluded.exported_at;
end;
$$;
