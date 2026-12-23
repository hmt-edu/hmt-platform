-- BTVN «Giao / Không giao» (Code C, 14/12/2026, Chat giao 11:20, anh chốt 11:03 và 11:32). Thay R-V2-35 «không có ô không giao BTVN».
-- Luật: R-V2-35 (sửa), R-GIO-06, R-GV-05, R-GV-11 (buổi trước không giao thì bỏ bước chấm BTVN), R-V2-20 (buổi Kiểm tra không bắt buộc chọn).
-- Làm gì:
--   1. Cột mới app.session_content.homework_mode: GIAO, KHONG_GIAO hoặc null (chưa chọn). Không giao thì không có chữ BTVN; Giao thì chữ BTVN
--      có thể còn trống lúc đang gõ nhưng chưa đủ bước nội dung.
--   2. Dữ liệu cũ: dòng có chữ BTVN = GIAO; dòng không có chữ = KHONG_GIAO (đúng ngữ nghĩa cũ «để trống = không giao»). Buổi chưa có dòng: để chưa chọn.
--   3. app.session_has_content: buổi thường chỉ đủ bước nội dung khi có dòng nội dung VÀ đã chọn (Không giao, hoặc Giao kèm chữ BTVN). Buổi Kiểm tra: như cũ.
--      Mọi nơi dùng hàm này (tiến độ, việc còn thiếu, danh sách buổi) tự theo. Buổi đã Done giữ nguyên, không đòi chọn bù.
--   4. app.save_session_content: nhận p_homework_mode (chép bản 20261209000822, thêm chế độ và hai lỗi có mã).
--   5. app.session_overview_base: has_content theo hàm trên, trả thêm homework_mode (chép bản mới nhất, thêm đúng ba chỗ).
-- Các hàm đọc dùng chữ BTVN (homework_progress, sync_btvn_to_lms…) giữ nguyên: Không giao luôn có chữ BTVN rỗng nên vẫn tính là buổi không giao.
-- Chỉ mục: không cần, cột chỉ đọc theo buổi (khoá chính).

alter table app.session_content add column homework_mode text check (homework_mode is null or homework_mode in ('GIAO', 'KHONG_GIAO'));
alter table app.session_content add constraint session_content_homework_mode_chk check (homework_mode is distinct from 'KHONG_GIAO' or homework_text is null);
comment on column app.session_content.homework_mode is 'Giáo viên chọn Giao hoặc Không giao BTVN của buổi (R-V2-35). Null = chưa chọn. KHONG_GIAO thì homework_text phải trống.';

-- Dữ liệu cũ (xem mục 2 ở đầu tệp).
update app.session_content set homework_mode = case when homework_text is not null then 'GIAO' else 'KHONG_GIAO' end where homework_mode is null;

-- app.session_has_content(buổi): đã đủ bước «Nội dung buổi» chưa. Nội bộ.
create or replace function app.session_has_content(p_session_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (select from app.session_content_line where session_id = p_session_id and is_active)
     and (
       -- Buổi Kiểm tra (form điểm): BTVN tuỳ ý, không bắt buộc chọn (R-V2-20).
       coalesce((select s.review_form = 'DIEM' from app.class_session s where s.id = p_session_id), false)
       -- Buổi đã Done (kể cả buổi cũ chưa có dòng session_content): giữ nguyên, không đòi chọn bù.
       or coalesce((select s.status_code = 'DONE' from app.class_session s where s.id = p_session_id), false)
       -- Buổi thường: phải chọn; Giao thì phải có chữ BTVN.
       or exists (select from app.session_content c where c.session_id = p_session_id
                   and (c.homework_mode = 'KHONG_GIAO' or (c.homework_mode = 'GIAO' and c.homework_text is not null))));
$$;

drop function app.save_session_content(uuid, text[], text, integer, text, boolean);

-- app.save_session_content: xem mục 4 ở đầu tệp. Lỗi mới: HMT_BTVN_CHE_DO_SAI, HMT_BTVN_MAU_THUAN.
create or replace function app.save_session_content(p_session_id uuid, p_lines text[], p_homework text DEFAULT NULL::text, p_expected_version integer DEFAULT NULL::integer, p_class_comment text DEFAULT NULL::text, p_complete boolean DEFAULT true, p_homework_mode text DEFAULT NULL::text)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  s app.class_session;
  v_lines text[];
  v_homework text := nullif(btrim(coalesce(p_homework, '')), '');
  v_current integer;
  v_has_row boolean;
  v_old_comment text;
  v_comment text;
  v_old_mode text;
  v_mode text;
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
  select version, class_comment, homework_mode into v_current, v_old_comment, v_old_mode from app.session_content where session_id = s.id for update;
  v_has_row := found;
  if p_expected_version is not null
     and ((v_has_row and p_expected_version is distinct from v_current) or (not v_has_row and p_expected_version <> 0)) then
    perform app.raise_error('HMT_XUNG_DOT', 'Ô này vừa được người khác sửa, tải lại để xem.');
  end if;
  -- Luật R-V2-35 (14/12, anh chốt): giáo viên chọn Giao hoặc Không giao BTVN.
  -- Không gửi chế độ (null): có chữ BTVN thì là Giao; không có chữ thì giữ «chưa chọn» nếu chưa từng chọn, đã từng chọn thì là Không giao.
  v_mode := coalesce(upper(nullif(btrim(coalesce(p_homework_mode, '')), '')),
                     case when v_homework is not null then 'GIAO' when v_old_mode is not null then 'KHONG_GIAO' end);
  if v_mode is not null and v_mode not in ('GIAO', 'KHONG_GIAO') then
    perform app.raise_error('HMT_BTVN_CHE_DO_SAI', 'BTVN chỉ có hai lựa chọn: Giao hoặc Không giao.');
  end if;
  if v_mode = 'KHONG_GIAO' and v_homework is not null then
    perform app.raise_error('HMT_BTVN_MAU_THUAN', 'Đã chọn Không giao thì không nhập nội dung BTVN.');
  end if;
  -- Luật BA 7.2: nhận xét chung cả lớp không bắt buộc. Không gửi (null) thì giữ giá trị cũ; gửi chuỗi rỗng thì xoá.
  v_comment := case when p_class_comment is null then v_old_comment else nullif(btrim(p_class_comment), '') end;
  insert into app.session_content (session_id, branch_id, homework_text, homework_mode, class_comment) values (s.id, s.branch_id, v_homework, v_mode, v_comment)
  on conflict (session_id) do update set homework_text = excluded.homework_text, homework_mode = excluded.homework_mode, class_comment = excluded.class_comment,
         version = app.session_content.version + 1, updated_at = now(), updated_by = auth.uid();
  -- Không xoá cứng: tắt cả bộ dòng cũ rồi ghi đè theo số thứ tự (dòng nào còn thì bật lại).
  update app.session_content_line set is_active = false where session_id = s.id and is_active;
  insert into app.session_content_line (session_id, branch_id, sort_order, line_text)
  select s.id, s.branch_id, o::integer, t from unnest(v_lines) with ordinality as x (t, o)
  on conflict (session_id, sort_order) do update set line_text = excluded.line_text, is_active = true, updated_at = now(), updated_by = auth.uid();
  -- A-23-12: bước giáo viên vừa lưu có thể là bước cuối; đủ bốn bước và buổi đã kết thúc thì Done ngay (QĐ-Đ21, anh chốt 23/11).
  -- Chat 09/12 02:48: tự lưu gửi p_complete = false, không chốt buổi giữa lúc giáo viên còn gõ.
  if p_complete then
    perform app.complete_session_if_ready(p_session_id);
  end if;
  return cardinality(v_lines);
end;
$function$;

revoke all on function app.save_session_content(uuid, text[], text, integer, text, boolean, text) from public, anon;
grant execute on function app.save_session_content(uuid, text[], text, integer, text, boolean, text) to authenticated;

-- app.session_overview_base: xem mục 5 ở đầu tệp.
create or replace function app.session_overview_base(p_session_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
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
  v_mode text;
begin
  s := app.assert_session_access(p_session_id, 'ATTENDANCE', 'XEM');
  select * into c from app.class where id = s.class_id;
  select count(*), count(teacher_status_code) into v_total, v_marked
    from app.session_attendance where session_id = s.id and is_active;
  select coalesce(jsonb_agg(l.line_text order by l.sort_order), '[]'::jsonb) into v_lines
    from app.session_content_line l where l.session_id = s.id and l.is_active;
  select homework_text, homework_mode into v_homework, v_mode from app.session_content where session_id = s.id;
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
    'content_lines', jsonb_array_length(v_lines), 'has_content', app.session_has_content(s.id),
    'lines', v_lines, 'homework_text', v_homework, 'homework_mode', v_mode,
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
$function$;
