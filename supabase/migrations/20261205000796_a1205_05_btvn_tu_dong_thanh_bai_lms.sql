-- Migration 796 (Code A, 05/12/2026, A-1205-05): BTVN ghi ở Nội dung buổi (GV-06) TỰ THÀNH bài LMS (GV-17).
-- Anh Trường chốt 05/12: giáo viên chỉ ghi BTVN một nơi; lớp ở cơ sở có bật Học tập thì bài LMS tự tạo, học sinh nộp ở Cổng học tập.
-- Chat chốt 6 điểm (21:12 05/12): (1) dùng công tắc HOC_TAP của cơ sở; (2) đã có em nộp thì sửa BTVN KHÔNG đổi bài LMS (GV-06 cảnh báo);
-- (3) xoá BTVN khi đã có em nộp thì giữ bài LMS; (4) buổi cuối không có buổi sau thì không tự tạo, nhắc vào GV-17 chọn hạn;
-- (5) tạo/cập nhật khi lưu Nội dung buổi nhưng ẩn với học sinh tới giờ vào buổi (cột visible_from); (6) buổi đã có bài giao tay (GV-17) thì không tự tạo trùng.
-- Luật: R-LMS-01 (hạn mặc định giờ vào buổi sau, cả lớp), R-V2-35 (BTVN trống = không giao), R-GV-08, Q2 (đã có em nộp thì khoá nội dung bài).

-- 1. Cột. origin: bài giao tay (GV-17) hay tự tạo từ BTVN buổi; visible_from: học sinh chỉ thấy từ thời điểm này (null = thấy ngay).
alter table app.lms_assignment add column origin text not null default 'GIAO_RIENG' check (origin in ('GIAO_RIENG', 'TU_BTVN_BUOI'));
alter table app.lms_assignment add column visible_from timestamptz;
comment on column app.lms_assignment.origin is 'GIAO_RIENG: giáo viên giao ở GV-17; TU_BTVN_BUOI: tự tạo từ BTVN của Nội dung buổi (A-1205-05).';
comment on column app.lms_assignment.visible_from is 'Học sinh chỉ thấy bài từ thời điểm này (giờ vào buổi giao); null = thấy ngay (A-1205-05, điểm 5).';
-- Chỉ mục (lý do): mỗi buổi tối đa một bài tự tạo; hàm đồng bộ tra theo buổi.
create unique index lms_assignment_btvn_buoi_uq on app.lms_assignment (session_id) where origin = 'TU_BTVN_BUOI';

-- 2. app.sync_btvn_to_lms(p_session_id uuid) -> void
-- Làm gì: đưa BTVN của buổi sang bài LMS tự tạo theo 6 điểm Chat chốt. Chạy trong giao dịch lưu Nội dung buổi (trigger bên dưới), không gọi trực tiếp.
-- Ai được gọi: không cấp quyền cho ai; chỉ trigger của bảng session_content (security definer, quyền đã kiểm ở app.save_session_content).
create or replace function app.sync_btvn_to_lms(p_session_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  s app.class_session;
  v_hw text;
  a app.lms_assignment;
  v_next uuid;
  v_due timestamptz;
  v_id uuid;
begin
  select * into s from app.class_session where id = p_session_id;
  -- Luật điểm 1: chỉ khi cơ sở bật Học tập; buổi phải là buổi thật (không huỷ, không bị thay).
  if s.id is null or not app.feature_enabled('HOC_TAP', s.branch_id) or s.status_code not in ('NHAP', 'DA_CHOT') then
    return;
  end if;
  select homework_text into v_hw from app.session_content where session_id = s.id;
  select * into a from app.lms_assignment where session_id = s.id and origin = 'TU_BTVN_BUOI';

  -- Luật điểm 6: buổi đã có bài giao tay đang giao thì giữ bài giao tay, không tự tạo trùng.
  if exists (select from app.lms_assignment g where g.session_id = s.id and g.origin = 'GIAO_RIENG' and g.status = 'DANG_GIAO') then
    return;
  end if;
  -- Luật điểm 2, 3: đã có em nộp bài tự tạo thì giữ nguyên bản LMS (sửa hay xoá BTVN ở GV-06 không đổi bài).
  if a.id is not null and exists (select from app.lms_submission m where m.assignment_id = a.id and m.submitted_at is not null) then
    return;
  end if;

  -- Luật R-V2-35: BTVN trống = buổi không giao: gỡ bài tự tạo (chưa em nào nộp, đã kiểm ở trên).
  if v_hw is null then
    if a.id is not null and a.status = 'DANG_GIAO' then
      update app.lms_assignment set status = 'DA_GO', version = version + 1, updated_at = now(), updated_by = auth.uid() where id = a.id;
    end if;
    return;
  end if;

  if a.id is not null then
    -- Cập nhật bài tự tạo: nội dung theo BTVN; hạn giữ nguyên (giáo viên có thể đã đổi ở GV-17); bật lại nếu đang gỡ.
    update app.lms_assignment
       set description = v_hw, title = 'BTVN buổi ' || coalesce(s.session_no::text, to_char(s.session_date, 'DD/MM')),
           status = 'DANG_GIAO', version = version + 1, updated_at = now(), updated_by = auth.uid()
     where id = a.id and (description is distinct from v_hw or status <> 'DANG_GIAO');
    v_id := a.id;
  else
    -- Luật điểm 4, R-LMS-01: hạn = giờ vào buổi sau; không có buổi sau thì không tự tạo (giao diện nhắc giáo viên vào GV-17).
    select ns.id into v_next
      from app.class_session ns
     where ns.class_id = s.class_id and ns.status_code in ('NHAP', 'DA_CHOT', 'DONE')
       and (ns.session_date, ns.start_time, ns.id) > (s.session_date, s.start_time, s.id)
     order by ns.session_date, ns.start_time, ns.id
     limit 1;
    if v_next is null then
      return;
    end if;
    v_due := app.session_starts_at(v_next);
    if v_due <= now() then
      return;
    end if;
    -- Luật Q11: cả lớp = các em đang học trong lớp; lớp chưa có em nào thì chưa tạo.
    if not exists (select from app.enrollment_class ec where ec.class_id = s.class_id and ec.end_date is null) then
      return;
    end if;
    insert into app.lms_assignment (class_id, session_id, branch_id, title, description, due_at, allow_resubmit, allow_late, audience, origin, visible_from)
    values (s.class_id, s.id, s.branch_id, 'BTVN buổi ' || coalesce(s.session_no::text, to_char(s.session_date, 'DD/MM')), v_hw, v_due,
            true, false, 'CA_LOP', 'TU_BTVN_BUOI', app.session_starts_at(s.id))  -- Q4: mặc định Cho nộp lại bật, Nhận muộn tắt (như GV-17)
    returning id into v_id;
  end if;

  -- Người nhận: thêm các em đang học trong lớp chưa có trong bài (em vào lớp sau khi tạo cũng được thêm); không bớt em đã có.
  insert into app.lms_assignment_target (assignment_id, student_id)
  select distinct v_id, e.student_id
    from app.enrollment_class ec join app.enrollment e on e.id = ec.enrollment_id
   where ec.class_id = s.class_id and ec.end_date is null
  on conflict (assignment_id, student_id) do nothing;
end;
$$;
revoke execute on function app.sync_btvn_to_lms(uuid) from public, anon, authenticated;

-- 3. Trigger: mỗi lần BTVN của buổi đổi (thêm mới hoặc sửa) thì đồng bộ sang LMS.
create or replace function app.session_content_sync_btvn()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform app.sync_btvn_to_lms(new.session_id);
  return new;
end;
$$;
revoke execute on function app.session_content_sync_btvn() from public, anon, authenticated;
create trigger session_content_sync_btvn after insert or update of homework_text on app.session_content
  for each row execute function app.session_content_sync_btvn();

-- 4. Cổng học tập: ẩn bài chưa tới giờ vào buổi (điểm 5). portal_assignments chép bản 20261123000639 (chưa ai đổi sau đó);
-- portal_assignment chép bản MỚI NHẤT 20261205000795_lms_noi_kho_tep.sql (#1169, tệp đề qua kho tệp). Cả hai chỉ thêm điều kiện visible_from.
create or replace function app.portal_assignments(p_student_id uuid, p_group text, p_limit integer default null, p_offset integer default 0)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_limit integer := least(greatest(coalesce(p_limit, app.get_setting_int('list_page_size_default')), 1), app.get_setting_int('list_page_size_max'));
  v_offset integer := greatest(coalesce(p_offset, 0), 0);
  v_counts jsonb;
  v_total integer;
  v_rows jsonb;
begin
  -- Luật quyền riêng và công tắc Học tập.
  perform app.portal_require_student(p_student_id);
  if p_group not in ('CAN_LAM', 'DA_NOP', 'DA_CHAM') then
    perform app.raise_error('HMT_THAM_SO_SAI', 'Nhóm bài tập không hợp lệ.');
  end if;

  -- Đếm ba nhóm một lần: nhóm theo bài nộp của em (đã chấm > đã nộp > cần làm).
  select jsonb_build_object('CAN_LAM', count(*) filter (where g.grp = 'CAN_LAM'), 'DA_NOP', count(*) filter (where g.grp = 'DA_NOP'),
                            'DA_CHAM', count(*) filter (where g.grp = 'DA_CHAM')),
         count(*) filter (where g.grp = p_group)
    into v_counts, v_total
    from (
      select case when m.graded_at is not null then 'DA_CHAM' when m.submitted_at is not null then 'DA_NOP' else 'CAN_LAM' end as grp
        from app.lms_assignment_target t
        join app.lms_assignment a on a.id = t.assignment_id and a.status = 'DANG_GIAO' and (a.visible_from is null or a.visible_from <= now())
        left join app.lms_submission m on m.assignment_id = a.id and m.student_id = t.student_id
       where t.student_id = p_student_id
    ) g;

  select coalesce(jsonb_agg(x.j order by x.ord1, x.ord2 desc), '[]'::jsonb) into v_rows
    from (
      select case when p_group = 'CAN_LAM' then mine.due_at end as ord1, mine.created_at as ord2,
             jsonb_build_object(
               'assignment_id', mine.id, 'title', mine.title, 'due_at', mine.due_at, 'class_code', c.code, 'subject_name', sub.name,
               'is_overdue', mine.due_at < now(), 'allow_late', mine.allow_late,
               'submitted_at', mine.submitted_at, 'is_late', coalesce(mine.is_late, false),
               'grade_status_code', hr.status_code, 'grade_status_name', gs.name, 'score', hr.score) as j
        from (
          select a.id, a.title, a.due_at, a.allow_late, a.class_id, a.session_id, a.created_at, m.submitted_at, m.is_late, m.graded_at,
                 case when m.graded_at is not null then 'DA_CHAM' when m.submitted_at is not null then 'DA_NOP' else 'CAN_LAM' end as grp
            from app.lms_assignment_target t
            join app.lms_assignment a on a.id = t.assignment_id and a.status = 'DANG_GIAO' and (a.visible_from is null or a.visible_from <= now())
            left join app.lms_submission m on m.assignment_id = a.id and m.student_id = t.student_id
           where t.student_id = p_student_id
        ) mine
        join app.class c on c.id = mine.class_id
        left join app.catalog_item sub on sub.catalog_code = c.subject_catalog and sub.code = c.subject_code
        -- Luật lộ điểm: chỉ lấy kết quả khi bài đã chấm (graded_at); bài Đã nộp chưa chấm không lộ điểm của bài khác cùng buổi.
        left join app.homework_result hr on mine.graded_at is not null and hr.session_id = mine.session_id and hr.student_id = p_student_id
        left join app.catalog_item gs on gs.catalog_code = 'HOMEWORK_STATUS' and gs.code = hr.status_code
       where mine.grp = p_group
       order by 1 nulls last, mine.created_at desc
       limit v_limit offset v_offset
    ) x;
  return jsonb_build_object('total', v_total, 'counts', v_counts, 'rows', v_rows);
end;
$$;
comment on function app.portal_assignments(uuid, text, integer, integer) is 'HT-02: bài tập của học sinh theo nhóm Cần làm, Đã nộp, Đã chấm; chỉ đọc; quyền theo app.portal_require_student.';

-- app.portal_assignment(p_student_id, p_assignment_id)
-- Làm gì: chi tiết một bài giao cho học sinh (HT-03) kèm kết quả chấm khi đã chấm (HT-05).
-- Kết quả: {assignment, window_state, can_submit, submission, result, files}.
--   window_state: CON_HAN | QUA_HAN_NHAN_MUON | QUA_HAN_KHONG_NHAN (R-LMS-02); can_submit: còn nộp được (chưa chấm, còn hạn hoặc nhận muộn, nộp lại theo công tắc R-LMS-03).
--   result chỉ có sau khi chấm; files là tên tệp đề (chưa có liên kết tải vì kho R2 chưa có).
create or replace function app.portal_assignment(p_student_id uuid, p_assignment_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  a app.lms_assignment;
  m app.lms_submission;
  hr app.homework_result;
  v_overdue boolean;
  v_state text;
  v_can boolean;
  v_class_code text;
  v_subject text;
  v_files jsonb;
begin
  perform app.portal_require_student(p_student_id);
  -- Luật: chỉ bài giao cho em này (cả lớp hay chọn em đều đã chụp vào bảng target) và còn đang giao; ngoài ra báo như không thấy.
  select a2.* into a
    from app.lms_assignment a2
    join app.lms_assignment_target t on t.assignment_id = a2.id and t.student_id = p_student_id
   where a2.id = p_assignment_id and a2.status = 'DANG_GIAO' and (a2.visible_from is null or a2.visible_from <= now());
  if a.id is null then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền xem dữ liệu này.');
  end if;
  select * into m from app.lms_submission where assignment_id = a.id and student_id = p_student_id;
  select * into hr from app.homework_result where session_id = a.session_id and student_id = p_student_id;
  select c.code, s.name into v_class_code, v_subject
    from app.class c left join app.catalog_item s on s.catalog_code = c.subject_catalog and s.code = c.subject_code
   where c.id = a.class_id;

  -- Luật R-LMS-02: còn hạn, quá hạn nhận muộn, quá hạn không nhận.
  v_overdue := a.due_at < now();
  v_state := case when not v_overdue then 'CON_HAN' when a.allow_late then 'QUA_HAN_NHAN_MUON' else 'QUA_HAN_KHONG_NHAN' end;
  -- Luật R-LMS-03: chấm rồi thì khoá; đã nộp thì nộp lại chỉ khi công tắc bật.
  v_can := m.graded_at is null and v_state <> 'QUA_HAN_KHONG_NHAN' and (m.submitted_at is null or a.allow_resubmit);

  -- Mig 795: tệp đề do giáo viên đính kèm nằm ở sổ tệp (stored_file, loại DINH_KEM_GV, còn dùng); trả mã để mở qua file-view.
  select coalesce(jsonb_agg(jsonb_build_object('id', f.id, 'byte_size', f.size_bytes, 'mime_type', f.mime_type, 'has_thumb', f.thumb_storage_key is not null) order by f.created_at), '[]'::jsonb)
    into v_files from app.stored_file f where f.assignment_id = a.id and f.kind = 'DINH_KEM_GV' and f.status = 'DANG_DUNG';

  return jsonb_build_object(
    'assignment', jsonb_build_object('id', a.id, 'title', a.title, 'description', a.description, 'due_at', a.due_at,
                                     'class_code', v_class_code, 'subject_name', v_subject,
                                     'allow_resubmit', a.allow_resubmit, 'allow_late', a.allow_late),
    'window_state', v_state,
    'can_submit', v_can,
    'submission', case when m.id is null then null
                       else jsonb_build_object('submitted_at', m.submitted_at, 'is_late', m.is_late, 'attempt_count', m.attempt_count, 'graded_at', m.graded_at) end,
    -- Kết quả chỉ lộ sau khi chấm (graded_at có giá trị).
    'result', case when m.graded_at is null or hr.id is null then null
                   else jsonb_build_object('status_code', hr.status_code,
                                      'status_name', (select ci.name from app.catalog_item ci where ci.catalog_code = 'HOMEWORK_STATUS' and ci.code = hr.status_code),
                                      'score', hr.score, 'note', hr.note) end,
    'files', v_files);
end;
$$;

revoke execute on function app.portal_assignments(uuid, text, integer, integer), app.portal_assignment(uuid, uuid) from public, anon;
grant execute on function app.portal_assignments(uuid, text, integer, integer), app.portal_assignment(uuid, uuid) to authenticated;

-- 5. app.session_btvn_lms_state(p_session_id uuid) -> jsonb {state}
-- Làm gì: cho GV-06 biết BTVN của buổi sẽ ra sao trên LMS, để hiện chú thích đúng (Chat chốt điểm 2, 4, 6; chữ do Design duyệt sau).
-- Ai được gọi: người có quyền Điểm danh · Xem với buổi (giáo viên, trợ giảng của buổi; vận hành theo cơ sở). Chỉ đọc.
-- state: TAT (cơ sở chưa bật Học tập: không chú thích) | SAN_SANG (sẽ tự tạo khi lưu) | DA_TAO (bài đã tạo, chưa em nộp) | DA_CO_EM_NOP (đã có em nộp:
--   sửa BTVN không đổi bài LMS) | GIAO_TAY (buổi đã có bài giao ở GV-17) | KHONG_CO_BUOI_SAU (buổi cuối: vào GV-17 chọn hạn).
create or replace function app.session_btvn_lms_state(p_session_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  s app.class_session;
  a app.lms_assignment;
  v_state text;
begin
  s := app.assert_session_access(p_session_id, 'ATTENDANCE', 'XEM');
  if not app.feature_enabled('HOC_TAP', s.branch_id) then
    return jsonb_build_object('state', 'TAT');
  end if;
  select * into a from app.lms_assignment where session_id = s.id and origin = 'TU_BTVN_BUOI' and status = 'DANG_GIAO';
  if a.id is not null then
    v_state := case when exists (select from app.lms_submission m where m.assignment_id = a.id and m.submitted_at is not null)
                    then 'DA_CO_EM_NOP' else 'DA_TAO' end;
  elsif exists (select from app.lms_assignment g where g.session_id = s.id and g.origin = 'GIAO_RIENG' and g.status = 'DANG_GIAO') then
    v_state := 'GIAO_TAY';
  elsif not exists (select from app.class_session ns
                     where ns.class_id = s.class_id and ns.status_code in ('NHAP', 'DA_CHOT', 'DONE')
                       and (ns.session_date, ns.start_time, ns.id) > (s.session_date, s.start_time, s.id)) then
    v_state := 'KHONG_CO_BUOI_SAU';
  else
    v_state := 'SAN_SANG';
  end if;
  return jsonb_build_object('state', v_state);
end;
$$;
revoke execute on function app.session_btvn_lms_state(uuid) from public, anon;
grant execute on function app.session_btvn_lms_state(uuid) to authenticated;
