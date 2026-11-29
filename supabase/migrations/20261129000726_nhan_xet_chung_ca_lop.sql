-- C-29-02 (Code C, 29/11/2026, anh OK BA Cổng GV 29/11 mục 7.2): ô «Nhận xét chung cả lớp» của buổi.
-- Luật: BA Cổng GV mục 7.2 (không bắt buộc, dùng cho báo cáo lớp gửi nhóm Zalo, mục 7.5), R-GV-08 (sửa tới khi Done; sau Done không sửa), Q-243 (chặn ghi đè theo phiên bản).
-- Làm gì: thêm cột class_comment vào app.session_content; app.save_session_content nhận thêm tham số p_class_comment
-- (null = giữ nguyên giá trị đang có, để giao diện cũ gọi không làm mất; chuỗi rỗng = xoá); app.session_overview trả thêm 'class_comment'.
-- Không đổi điều kiện Done: ô này không bắt buộc.

alter table app.session_content add column class_comment text check (class_comment is null or btrim(class_comment) <> '');
comment on column app.session_content.class_comment is 'Nhận xét chung cả lớp của buổi (BA Cổng GV 7.2): không bắt buộc, dùng cho báo cáo lớp; sửa tới khi Done.';

-- app.save_session_content(buổi, các dòng, BTVN, phiên bản đã mở, nhận xét chung cả lớp): lưu cả bộ nội dung buổi một lần.
-- Ai gọi: giáo viên, trợ giảng của buổi (Điểm danh · Sửa trong phạm vi buổi). Kết quả: số dòng nội dung đã lưu.
-- Chép bản 20261123000624 (luật R-GV-08, R-V2-35, Q-252, Q-243, A-23-12 giữ nguyên), chỉ thêm ô nhận xét chung cả lớp.
drop function app.save_session_content(uuid, text[], text, integer);
create or replace function app.save_session_content(p_session_id uuid, p_lines text[], p_homework text default null,
                                                    p_expected_version integer default null, p_class_comment text default null)
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
  s app.class_session;
  v_lines text[];
  v_homework text := nullif(btrim(coalesce(p_homework, '')), '');
  v_current integer;
  v_has_row boolean;
  v_old_comment text;
  v_comment text;
begin
  s := app.assert_session_access(p_session_id, 'ATTENDANCE', 'SUA');
  -- Luật R-GV-08: buổi Done, huỷ hoặc đã bị thay thì không sửa nội dung (sửa qua ticket cho vận hành).
  if s.status_code = 'DONE' then
    perform app.raise_error('HMT_BUOI_DA_DONE', 'Buổi đã Done: giáo viên không sửa nội dung buổi. Tạo ticket cho vận hành để sửa kèm lý do.');
  end if;
  if s.status_code not in ('NHAP', 'DA_CHOT') then
    perform app.raise_error('HMT_BUOI_KHONG_SUA', 'Buổi đã huỷ hoặc đã được thay bằng lịch mới nên không lưu nội dung.');
  end if;
  -- Luật R-V2-35: buổi thường cần ít nhất một dòng nội dung (bỏ dòng trống).
  -- Q-252: buổi Kiểm tra không đòi dòng nội dung; BTVN luôn tuỳ giáo viên.
  select coalesce(array_agg(btrim(t) order by o), '{}') into v_lines
    from unnest(coalesce(p_lines, '{}')) with ordinality as x (t, o) where btrim(coalesce(t, '')) <> '';
  if cardinality(v_lines) = 0 and not app.session_is_exam(s) then
    perform app.raise_error('HMT_THIEU_NOI_DUNG', 'Cần ít nhất một dòng nội dung buổi.');
  end if;
  -- Luật Q-243: khoá dòng nội dung của buổi rồi so phiên bản; hai người lưu cùng lúc thì người sau bị từ chối.
  select version, class_comment into v_current, v_old_comment from app.session_content where session_id = s.id for update;
  v_has_row := found;
  if p_expected_version is not null
     and ((v_has_row and p_expected_version is distinct from v_current) or (not v_has_row and p_expected_version <> 0)) then
    perform app.raise_error('HMT_XUNG_DOT', 'Ô này vừa được người khác sửa, tải lại để xem.');
  end if;
  -- Luật BA 7.2: nhận xét chung cả lớp không bắt buộc. Không gửi (null) thì giữ giá trị cũ; gửi chuỗi rỗng thì xoá.
  v_comment := case when p_class_comment is null then v_old_comment else nullif(btrim(p_class_comment), '') end;
  insert into app.session_content (session_id, branch_id, homework_text, class_comment) values (s.id, s.branch_id, v_homework, v_comment)
  on conflict (session_id) do update set homework_text = excluded.homework_text, class_comment = excluded.class_comment,
         version = app.session_content.version + 1, updated_at = now(), updated_by = auth.uid();
  -- Không xoá cứng: tắt cả bộ dòng cũ rồi ghi đè theo số thứ tự (dòng nào còn thì bật lại).
  update app.session_content_line set is_active = false where session_id = s.id and is_active;
  insert into app.session_content_line (session_id, branch_id, sort_order, line_text)
  select s.id, s.branch_id, o::integer, t from unnest(v_lines) with ordinality as x (t, o)
  on conflict (session_id, sort_order) do update set line_text = excluded.line_text, is_active = true, updated_at = now(), updated_by = auth.uid();
  -- A-23-12: bước giáo viên vừa lưu có thể là bước cuối; đủ bốn bước và buổi đã kết thúc thì Done ngay (QĐ-Đ21, anh chốt 23/11).
  perform app.complete_session_if_ready(p_session_id);
  return cardinality(v_lines);
end;
$$;
revoke execute on function app.save_session_content(uuid, text[], text, integer, text) from public, anon, authenticated;
grant execute on function app.save_session_content(uuid, text[], text, integer, text) to authenticated;

-- session_overview: chép bản 20261119000306_a25_review_form_cho_giao_dien.sql, chỉ thêm khoá 'class_comment'.
create or replace function app.session_overview(p_session_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  s app.class_session;
  c app.class;
  v_total integer;
  v_marked integer;
  v_homework text;
  v_lines jsonb;
  v_scored integer;
  v_exam jsonb;
  v_present integer;
  v_graded integer;
  v_missing jsonb;
  v_hw jsonb;
begin
  s := app.assert_session_access(p_session_id, 'ATTENDANCE', 'XEM');
  select * into c from app.class where id = s.class_id;
  select count(*), count(teacher_status_code) into v_total, v_marked
    from app.session_attendance where session_id = s.id and is_active;
  select coalesce(jsonb_agg(l.line_text order by l.sort_order), '[]'::jsonb) into v_lines
    from app.session_content_line l where l.session_id = s.id and l.is_active;
  select homework_text into v_homework from app.session_content where session_id = s.id;
  -- Buổi Kiểm tra: phạm vi kiến thức, điểm tối đa, cách nhập điểm do vận hành đặt (set_exam_config); giáo viên chỉ xem. Chưa đặt thì null.
  select jsonb_build_object('scope_text', e.scope_text, 'max_score', e.max_score, 'entry_mode', e.entry_mode,
                            'max_memory', e.max_memory, 'max_understand', e.max_understand, 'max_apply', e.max_apply)
    into v_exam from app.session_exam e where e.session_id = s.id;
  -- Số ô nhận xét đã chấm: màn GV-06 báo "sửa nội dung sau khi đã chấm" (điểm 9 tiêu chí không đổi khi sửa dòng nội dung, Q-245).
  select count(*) into v_scored from app.session_review_score where session_id = s.id and state <> 'CHUA_DANH_GIA';
  -- Bước chấm của GV-04 (R-GV-04, R-V2-20): em có mặt (Có mặt, Đi muộn) đã chấm đủ. Buổi thường: mọi tiêu chí đang bật đều có điểm hoặc trạng thái khác "Chưa đánh giá".
  -- Buổi Kiểm tra: đã chấm điểm. Kèm tên tối đa 10 em còn thiếu (giáo viên được thấy tên em trong lớp mình, R-GV-13).
  with present as (
    select sa.id, st.full_name,
           case when app.session_is_exam(s) then exists (select from app.exam_score es where es.attendance_id = sa.id and es.graded)
                else exists (select from app.session_review_criterion rc where rc.session_id = sa.session_id and rc.enabled)
                     and not exists (select from app.session_review_criterion rc
                                      where rc.session_id = sa.session_id and rc.enabled
                                        and not exists (select from app.session_review_score sc
                                                         where sc.attendance_id = sa.id and sc.session_criterion_id = rc.id and sc.state <> 'CHUA_DANH_GIA')) end as complete
      from app.session_attendance sa join app.student st on st.id = sa.student_id
     where sa.session_id = s.id and sa.is_active and sa.teacher_status_code in ('CO_MAT', 'DI_MUON')
  )
  select count(*), count(*) filter (where complete),
         coalesce((select jsonb_agg(m.full_name) from (select full_name from present where not complete order by full_name limit 10) m), '[]'::jsonb) -- allow-number: tối đa 10 tên em còn thiếu hiện trên màn
    into v_present, v_graded, v_missing from present;
  -- Bước chấm BTVN buổi trước (GV-04, GV-08, R-V2-35, R-GV-11): tiến độ do app.homework_progress tính (DAU_LOP, KHONG_GIAO: bỏ qua, không chặn).
  v_hw := app.homework_progress(s.id);
  return jsonb_build_object(
    'session_id', s.id, 'status_code', s.status_code, 'type_code', s.type_code, 'review_form', s.review_form,
    'type_name', (select ci.name from app.catalog_item ci where ci.catalog_code = 'SESSION_TYPE' and ci.code = s.type_code),
    'class_code', c.code,
    'subject_name', (select ci.name from app.catalog_item ci where ci.catalog_code = 'SUBJECT' and ci.code = c.subject_code),
    'session_no', s.session_no, 'session_date', s.session_date, 'start_time', s.start_time, 'end_time', s.end_time,
    'attendance_total', v_total, 'attendance_marked', v_marked,
    'content_lines', jsonb_array_length(v_lines), 'has_content', jsonb_array_length(v_lines) > 0,
    'lines', v_lines, 'homework_text', v_homework,
    -- Nhận xét chung cả lớp (BA 7.2), null = chưa viết.
    'class_comment', (select sc.class_comment from app.session_content sc where sc.session_id = s.id), 'review_scored', v_scored, 'exam', v_exam,
    'grading_present', v_present, 'grading_done', v_graded, 'grading_missing', v_missing, 'prev_homework_state', v_hw ->> 'state', 'homework_present', (v_hw ->> 'present')::integer, 'homework_done', (v_hw ->> 'done')::integer,
    'homework_missing', v_hw -> 'missing', 'prev_session_no', (v_hw ->> 'prev_session_no')::integer,
    -- Số phiên bản để chặn ghi đè (Q-243): giao diện gửi lại giá trị này khi lưu; 0 = chưa có nội dung nào.
    'content_version', coalesce((select sc.version from app.session_content sc where sc.session_id = s.id), 0),
    'deadline_at', app.session_ends_at(s.id) + make_interval(hours => app.get_setting_int('teacher_session_complete_hours', s.branch_id)::integer),
    'pending_reason', case when s.status_code = 'DONE' then null else app.session_pending_reason(s.id) end,
    -- Dấu Đúng hạn/Trễ hạn do hệ thống đóng lúc Done (R-GV-05); buổi chưa Done hoặc Done trước khi có cột thì null.
    'completion', case when s.completion_stamped_at is null then null
                       else jsonb_build_object('late', s.completion_late, 'late_hours', s.completion_late_hours, 'stamped_at', s.completion_stamped_at) end);
end;
$$;
