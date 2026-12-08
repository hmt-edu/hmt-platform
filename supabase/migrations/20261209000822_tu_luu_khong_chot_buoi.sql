-- Mig 822 (Code E, Chat cấp 09/12/2026 02:48): tự lưu ở cổng Giáo viên KHÔNG được chốt buổi sang Hoàn thành.
-- Lý do (soát Code C 09/12 02:33, mục 4): sau khi bỏ nút Lưu, tự lưu gọi hàm lưu sau 1,5 giây ngừng gõ; hàm lưu gọi app.complete_session_if_ready
-- nên buổi có thể thành Done khi giáo viên mới gõ dòng nội dung đầu, các dòng gõ tiếp bị chặn HMT_BUOI_DA_DONE.
-- Làm gì: thêm tham số p_complete boolean default true cho app.set_attendance_teacher, app.save_attendance_teacher, app.save_session_content,
-- và (thư Chat 03:14) app.save_review_grading, app.save_homework_grading, app.save_exam_grading.
-- true (mặc định, mọi lời gọi cũ) = như cũ; false = ghi dữ liệu nhưng không chốt buổi. Chốt buổi: giáo viên bấm «Tiếp: Nhận xét»
-- (giao diện gọi app.save_attendance_teacher với danh sách rỗng, p_complete = true), lưu ở màn Nhận xét (như cũ), hoặc pg_cron (như cũ).
-- Thân hàm chép nguyên bản gần nhất (20261126000688, 20261111000111, 20261129000726), chỉ thêm tham số và điều kiện quanh lời gọi chốt buổi.
-- Đổi chữ ký nên phải bỏ bản cũ (giữ một bản, PostgREST không phải đoán bản nào); lời gọi hai tham số vẫn chạy nhờ giá trị mặc định.

drop function app.save_attendance_teacher(uuid, jsonb);
drop function app.set_attendance_teacher(uuid, jsonb);
drop function app.save_session_content(uuid, text[], text, integer, text);

-- app.set_attendance_teacher(buổi, các ô, chốt buổi?): ghi ô điểm danh giáo viên. Luật như bản 20261126000688; p_complete = false thì không chốt buổi.
create or replace function app.set_attendance_teacher(p_session_id uuid, p_entries jsonb, p_complete boolean default true)
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
  s app.class_session;
  e jsonb;
  v_status text;
  v_n integer := 0;
begin
  s := app.assert_session_access(p_session_id, 'ATTENDANCE', 'SUA');
  perform app.assert_teacher_or_proxy(s);
  if s.status_code = 'DONE' then
    perform app.raise_error('HMT_BUOI_DA_DONE', 'Buổi đã Done: giáo viên không sửa điểm danh. Nhờ quản lý cơ sở sửa kèm lý do.');
  end if;
  if s.status_code <> 'DA_CHOT' then
    perform app.raise_error('HMT_BUOI_CHUA_CHOT', 'Buổi chưa chốt danh sách nên chưa điểm danh được.');
  end if;
  for e in select * from jsonb_array_elements(coalesce(p_entries, '[]'::jsonb)) loop
    v_status := nullif(e ->> 'status_code', '');
    if v_status is not null then
      perform app.assert_catalog_code_active('ATTENDANCE_STATUS', v_status);
    end if;
    update app.session_attendance set teacher_status_code = v_status,
           teacher_marked_by = case when v_status is null then null else auth.uid() end,
           teacher_marked_at = case when v_status is null then null else now() end,
           -- DD-04, C1: ô vận hành trống hoặc còn là ô do chép thì đi theo ô giáo viên; vận hành đã tự tích thì không đè.
           ops_status_code = case when ops_status_code is null or ops_source = 'GIAO_VIEN' then v_status else ops_status_code end,
           ops_source = case when ops_status_code is null or ops_source = 'GIAO_VIEN'
                             then case when v_status is null then null else 'GIAO_VIEN' end else ops_source end
     where session_id = p_session_id and student_id = (e ->> 'student_id')::uuid and is_active;
    if not found then
      perform app.raise_error('HMT_EM_KHONG_TRONG_DANH_SACH', 'Có em không nằm trong danh sách buổi này.');
    end if;
    v_n := v_n + 1;
  end loop;
  -- A-23-12: bước giáo viên vừa lưu có thể là bước cuối; đủ bốn bước và buổi đã kết thúc thì Done ngay (QĐ-Đ21, anh chốt 23/11).
  -- Chat 09/12 02:48: tự lưu gửi p_complete = false, không chốt buổi giữa lúc giáo viên còn gõ.
  if p_complete then
    perform app.complete_session_if_ready(p_session_id);
  end if;
  return v_n;
end;
$$;
revoke execute on function app.set_attendance_teacher(uuid, jsonb, boolean) from public, anon, authenticated;
grant execute on function app.set_attendance_teacher(uuid, jsonb, boolean) to authenticated;

-- app.save_attendance_teacher(buổi, các ô, chốt buổi?): lưu điểm danh có kiểm xung đột R-GV-09 (như bản 20261111000111).
-- Bước kiểm quyền đầu gọi với danh sách rỗng và KHÔNG chốt buổi; bước ghi chốt buổi theo p_complete.
-- Gọi với danh sách rỗng và p_complete = true: chỉ chốt buổi nếu đủ điều kiện (nút «Tiếp: Nhận xét»).
create or replace function app.save_attendance_teacher(p_session_id uuid, p_entries jsonb, p_complete boolean default true)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  e jsonb;
  r record;
  v_conflicts jsonb := '[]'::jsonb;
  v_saved integer;
begin
  -- Kiểm quyền và tình trạng buổi trước (cùng lỗi với app.set_attendance_teacher): gọi với danh sách rỗng.
  perform app.set_attendance_teacher(p_session_id, '[]'::jsonb, false);

  -- Luật R-GV-09: khoá các dòng rồi so giờ ghi lúc mở màn với giờ ghi hiện tại.
  for e in select * from jsonb_array_elements(coalesce(p_entries, '[]'::jsonb)) loop
    select sa.teacher_status_code, sa.teacher_marked_at, sa.teacher_marked_by, st.full_name, ua.display_name as marked_by_name
      into r
      from app.session_attendance sa
      join app.student st on st.id = sa.student_id
      left join app.user_account ua on ua.id = sa.teacher_marked_by
     where sa.session_id = p_session_id and sa.student_id = (e ->> 'student_id')::uuid and sa.is_active
     for update of sa;
    -- Em không trong danh sách: để app.set_attendance_teacher báo lỗi ở bước ghi.
    continue when not found;
    if r.teacher_marked_at is distinct from nullif(e ->> 'base_marked_at', '')::timestamptz
       and r.teacher_status_code is distinct from nullif(e ->> 'status_code', '') then
      v_conflicts := v_conflicts || jsonb_build_object(
        'student_id', e ->> 'student_id', 'full_name', r.full_name, 'current_status_code', r.teacher_status_code,
        'marked_by_name', r.marked_by_name, 'marked_at', r.teacher_marked_at);
    end if;
  end loop;
  if jsonb_array_length(v_conflicts) > 0 then
    return jsonb_build_object('saved', 0, 'conflicts', v_conflicts);
  end if;

  v_saved := app.set_attendance_teacher(p_session_id, p_entries, p_complete);
  return jsonb_build_object('saved', v_saved, 'conflicts', '[]'::jsonb);
end;
$$;
revoke all on function app.save_attendance_teacher(uuid, jsonb, boolean) from public, anon;
grant execute on function app.save_attendance_teacher(uuid, jsonb, boolean) to authenticated;

-- app.save_session_content(buổi, các dòng, BTVN, phiên bản, nhận xét chung, chốt buổi?): như bản 20261129000726; p_complete = false thì không chốt buổi.
create or replace function app.save_session_content(p_session_id uuid, p_lines text[], p_homework text default null,
                                                    p_expected_version integer default null, p_class_comment text default null,
                                                    p_complete boolean default true)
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
  -- Chat 09/12 02:48: tự lưu gửi p_complete = false, không chốt buổi giữa lúc giáo viên còn gõ.
  if p_complete then
    perform app.complete_session_if_ready(p_session_id);
  end if;
  return cardinality(v_lines);
end;
$$;
revoke execute on function app.save_session_content(uuid, text[], text, integer, text, boolean) from public, anon, authenticated;
grant execute on function app.save_session_content(uuid, text[], text, integer, text, boolean) to authenticated;

-- ================= Thư Chat 09/12 03:14: ba hàm lưu chấm cũng có p_complete =================
-- Tự lưu ở màn Nhận xét, Chấm BTVN, Chấm kiểm tra gửi false. Chốt buổi khi giáo viên rời màn chấm bằng «‹ Về buổi dạy»
-- (giao diện gọi app.save_attendance_teacher(buổi, '[]', true)) hoặc pg_cron như cũ. Lời gọi cũ (nhập thay app.apply_proxy_entry) như trước.
-- Thân hàm chép bản gần nhất (save_review_grading, save_exam_grading: 20261123000624; save_homework_grading: 20261126000688).
drop function app.save_review_grading(uuid, jsonb, jsonb, jsonb);
drop function app.save_homework_grading(uuid, jsonb);
drop function app.save_exam_grading(uuid, jsonb, jsonb);

-- app.save_review_grading(buổi, tiêu chí, mức, ghi chú, chốt buổi?): như bản 20261123000624; p_complete = false thì không chốt buổi.
create or replace function app.save_review_grading(p_session_id uuid, p_criteria jsonb, p_scores jsonb, p_notes jsonb, p_complete boolean default true)
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
  n jsonb;
  v_count integer := 0;
begin
  perform app.open_session_review(p_session_id);
  if jsonb_array_length(coalesce(p_criteria, '[]'::jsonb)) > 0 then
    v_count := v_count + app.set_review_criteria(p_session_id, p_criteria);
  end if;
  if jsonb_array_length(coalesce(p_scores, '[]'::jsonb)) > 0 then
    v_count := v_count + app.set_review_scores(p_session_id, p_scores);
  end if;
  for n in select * from jsonb_array_elements(coalesce(p_notes, '[]'::jsonb)) loop
    perform app.set_student_review_note(p_session_id, (n ->> 'student_id')::uuid, n ->> 'comment', n ->> 'improvement');
    v_count := v_count + 1;
  end loop;
  -- A-23-12: bước giáo viên vừa lưu có thể là bước cuối; đủ bốn bước và buổi đã kết thúc thì Done ngay (QĐ-Đ21, anh chốt 23/11).
  -- Chat 09/12 03:14: tự lưu gửi p_complete = false, không chốt buổi giữa lúc giáo viên còn chấm.
  if p_complete then
    perform app.complete_session_if_ready(p_session_id);
  end if;
  return v_count;
end;
$$;
revoke execute on function app.save_review_grading(uuid, jsonb, jsonb, jsonb, boolean) from public, anon, authenticated;
grant execute on function app.save_review_grading(uuid, jsonb, jsonb, jsonb, boolean) to authenticated;

-- app.save_homework_grading(buổi, các dòng chấm, chốt buổi?): như bản 20261126000688; p_complete = false thì không chốt buổi.
create or replace function app.save_homework_grading(p_session_id uuid, p_items jsonb, p_complete boolean default true)
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
  s app.class_session;
  v_hw jsonb;
  e jsonb;
  v_student uuid;
  v_status text;
  v_score integer;
  v_prev uuid;
  v_current integer;
  v_expected integer;
  v_n integer := 0;
begin
  s := app.assert_session_access(p_session_id, 'ATTENDANCE', 'SUA');
  perform app.assert_teacher_or_proxy(s);
  if s.status_code = 'DONE' then
    perform app.raise_error('HMT_BUOI_DA_DONE', 'Buổi đã Done: giáo viên không sửa nữa. Bài Nộp sau thì cập nhật ở Cần làm.');
  end if;
  if s.status_code <> 'DA_CHOT' then
    perform app.raise_error('HMT_BUOI_CHUA_CHOT', 'Buổi chưa chốt danh sách nên chưa chấm được.');
  end if;
  v_hw := app.homework_progress(s.id);
  if (v_hw ->> 'state') <> 'CAN_CHAM' then
    perform app.raise_error('HMT_KHONG_CO_BTVN_DE_CHAM', 'Buổi trước không giao BTVN (hoặc đây là buổi đầu của lớp) nên không có gì để chấm.');
  end if;
  v_prev := (v_hw ->> 'prev_session_id')::uuid;
  for e in select * from jsonb_array_elements(coalesce(p_items, '[]'::jsonb)) loop
    v_student := (e ->> 'student_id')::uuid;
    v_status := e ->> 'status_code';
    v_score := nullif(e ->> 'score', '')::integer;
    v_expected := nullif(e ->> 'expected_version', '')::integer;
    perform app.assert_homework_entry(v_status, v_score);
    if v_status not in ('DA_CHAM', 'LAM_CHUA_XONG') then
      v_score := null;
    end if;
    if not exists (select from app.session_attendance sa
                    where sa.session_id = s.id and sa.student_id = v_student and sa.is_active and sa.teacher_status_code in ('CO_MAT', 'DI_MUON')) then
      perform app.raise_error('HMT_EM_KHONG_CO_MAT', 'Chỉ chấm BTVN cho em có mặt trong buổi này.');
    end if;
    select version into v_current from app.homework_result where session_id = v_prev and student_id = v_student for update;
    -- Luật Q-243: dòng đã bị người khác sửa kể từ lúc mở màn thì từ chối, không ghi đè lặng lẽ.
    if v_expected is not null and v_expected is distinct from coalesce(v_current, 0) then
      perform app.raise_error('HMT_XUNG_DOT', 'Ô này vừa được người khác sửa, tải lại để xem.');
    end if;
    insert into app.homework_result (session_id, branch_id, student_id, status_code, score, note, graded_session_id)
    values (v_prev, s.branch_id, v_student, v_status, v_score, nullif(btrim(e ->> 'note'), ''), s.id)
    on conflict (session_id, student_id) do update
      set status_code = excluded.status_code, score = excluded.score, note = excluded.note, graded_session_id = excluded.graded_session_id,
          version = app.homework_result.version + 1;
    v_n := v_n + 1;
  end loop;
  -- A-23-12: bước giáo viên vừa lưu có thể là bước cuối; đủ bốn bước và buổi đã kết thúc thì Done ngay (QĐ-Đ21, anh chốt 23/11).
  -- Chat 09/12 03:14: tự lưu gửi p_complete = false, không chốt buổi giữa lúc giáo viên còn chấm.
  if p_complete then
    perform app.complete_session_if_ready(p_session_id);
  end if;
  return v_n;
end;
$$;
revoke execute on function app.save_homework_grading(uuid, jsonb, boolean) from public, anon, authenticated;
grant execute on function app.save_homework_grading(uuid, jsonb, boolean) to authenticated;

-- app.save_exam_grading(buổi, điểm, nhận xét, chốt buổi?): như bản 20261123000624; p_complete = false thì không chốt buổi.
create or replace function app.save_exam_grading(p_session_id uuid, p_scores jsonb, p_notes jsonb, p_complete boolean default true)
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
  n jsonb;
  v_count integer := 0;
begin
  -- Luôn kiểm buổi (quyền, Đã chốt, đúng loại) dù lô trống.
  perform app.assert_review_writable(p_session_id, true);
  if jsonb_array_length(coalesce(p_scores, '[]'::jsonb)) > 0 then
    v_count := v_count + app.set_exam_scores(p_session_id, p_scores);
  end if;
  for n in select * from jsonb_array_elements(coalesce(p_notes, '[]'::jsonb)) loop
    perform app.set_student_review_note(p_session_id, (n ->> 'student_id')::uuid, n ->> 'comment', n ->> 'improvement');
    v_count := v_count + 1;
  end loop;
  -- A-23-12: bước giáo viên vừa lưu có thể là bước cuối; đủ bốn bước và buổi đã kết thúc thì Done ngay (QĐ-Đ21, anh chốt 23/11).
  -- Chat 09/12 03:14: tự lưu gửi p_complete = false, không chốt buổi giữa lúc giáo viên còn chấm.
  if p_complete then
    perform app.complete_session_if_ready(p_session_id);
  end if;
  return v_count;
end;
$$;
revoke execute on function app.save_exam_grading(uuid, jsonb, jsonb, boolean) from public, anon, authenticated;
grant execute on function app.save_exam_grading(uuid, jsonb, jsonb, boolean) to authenticated;
