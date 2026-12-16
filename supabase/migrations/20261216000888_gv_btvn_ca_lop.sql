-- Migration 888 (Code E, 16/12/2026; Chat cấp số và trả lời 02:00, anh Trường chốt 00:17, 00:19): bước «Chấm BTVN cũ» mở tự do, liệt kê CẢ LỚP.
-- Thẻ «Luồng buổi dạy», PR 1 (máy chủ). PR 2 (giao diện) làm sau.
--   1. app.homework_roster(buổi chấm, buổi giao): danh sách chấm = mọi em trong danh sách buổi chấm (kể cả em vắng hôm nay, em chưa điểm danh),
--      kèm trạng thái đặt sẵn khi chưa có dòng kết quả. Một nguồn cho tiến độ, màn chấm và hàm lưu.
--   2. app.homework_progress: đếm theo cả lớp; em có trạng thái đặt sẵn không tính thiếu (thay bản mig 121).
--   3. app.homework_grading_sheet: thêm khoá `class_students` (cả lớp, có cờ vắng hôm nay và trạng thái đặt sẵn); giữ nguyên `students`,
--      `absent_now` cho màn hiện tại tới khi PR 2 đổi sang khoá mới (thay bản mig 805).
--   4. app.save_homework_grading: chấm được mọi em trong danh sách buổi, kể cả em vắng hôm nay, kể cả khi chưa điểm danh; bỏ chặn
--      HMT_EM_KHONG_CO_MAT, thay bằng HMT_EM_KHONG_TRONG_DANH_SACH (thay bản mig 875).
-- Luật: R-GV-11 (em vắng buổi giao bài đặt sẵn Không áp dụng; em vắng buổi chấm mà có mặt buổi giao bài không bắt buộc chấm trong buổi đó,
--   đưa vào Việc cần làm như Nộp sau). Chat 02:00: hệ thống ĐẶT SẴN «Nộp sau» cho em đó (giáo viên đổi được), nên em đã có trạng thái, không
--   tính thiếu, không treo buổi; khớp app.homework_late_items (mig 805) vốn đã suy ra Nộp sau cho em này.
-- Không đổi: buổi phải Đã chốt mới chấm (R-GIO-08, HMT_BUOI_CHUA_CHOT); buổi Done không sửa; tự Hoàn thành (R-GIO-06) vẫn theo tham số
--   session_done_requires_review (Chat 02:00 câu 2, không đụng). Nút «Đánh dấu đã xong» đòi đủ mọi bước là việc của giao diện (PR 2).
-- Không thêm bảng, cột, chỉ mục: đọc session_attendance theo (session_id) và homework_result theo khoá (session_id, student_id) đã có chỉ mục.

-- ---------------------------------------------------------------------------
-- 1. app.homework_roster(p_session_id, p_prev_id) → bảng
--    Làm gì: danh sách em phải có trạng thái BTVN của buổi giao p_prev_id, chấm ở buổi p_session_id.
--    Ai gọi: nội bộ (hàm đã kiểm quyền gọi); không cấp cho người dùng.
--    Kết quả: mỗi em trong danh sách buổi chấm (dòng đang hiệu lực) một dòng: tên, điểm danh hôm nay, vắng buổi giao bài, vắng hôm nay,
--      trạng thái đặt sẵn (khi chưa có dòng kết quả), đã có dòng kết quả chưa.
-- ---------------------------------------------------------------------------
create or replace function app.homework_roster(p_session_id uuid, p_prev_id uuid)
returns table (
  student_id uuid,
  full_name text,
  attendance_code text,
  absent_at_assignment boolean,
  absent_today boolean,
  default_status text,
  has_result boolean
)
language sql
stable
security definer
set search_path = ''
as $$
  with r as (
    select sa.student_id, st.full_name, sa.teacher_status_code,
           -- Luật R-GV-11: em không có mặt (Có mặt, Đi muộn) ở buổi giao bài thì không có bài phải làm.
           not exists (select from app.session_attendance pa
                        where pa.session_id = p_prev_id and pa.student_id = sa.student_id and pa.is_active
                          and pa.teacher_status_code in ('CO_MAT', 'DI_MUON')) as absent_at_assignment,
           -- Vắng hôm nay: giáo viên đã điểm danh và không phải Có mặt, Đi muộn. Chưa điểm danh thì chưa coi là vắng.
           (sa.teacher_status_code is not null and sa.teacher_status_code not in ('CO_MAT', 'DI_MUON')) as absent_today,
           exists (select from app.homework_result hr where hr.session_id = p_prev_id and hr.student_id = sa.student_id) as has_result
      from app.session_attendance sa
      join app.student st on st.id = sa.student_id
     where sa.session_id = p_session_id and sa.is_active
  )
  select r.student_id, r.full_name, r.teacher_status_code, r.absent_at_assignment, r.absent_today,
         -- Luật trạng thái đặt sẵn (chỉ khi chưa có dòng kết quả): vắng buổi giao bài → Không áp dụng (R-GV-11);
         -- có mặt buổi giao bài mà vắng hôm nay → Nộp sau (Chat 02:00). Còn lại: giáo viên phải chọn.
         case when r.has_result then null
              when r.absent_at_assignment then 'KHONG_AP_DUNG'
              when r.absent_today then 'NOP_SAU' end,
         r.has_result
    from r;
$$;
comment on function app.homework_roster(uuid, uuid) is 'Nội bộ (mig 888): danh sách chấm BTVN buổi giao p_prev_id ở buổi p_session_id = cả danh sách buổi chấm, kèm trạng thái đặt sẵn (Không áp dụng, Nộp sau).';
revoke execute on function app.homework_roster(uuid, uuid) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- 2. app.homework_progress(buổi) → jsonb: như mig 121, đổi cách đếm.
--    `present` giữ tên khoá cũ (các hàm, màn đang đọc) nhưng nay là SỐ EM CẢ LỚP phải có trạng thái; `done`: số em đã có trạng thái (dòng kết
--    quả hoặc trạng thái đặt sẵn); `missing`: tối đa 10 tên em còn thiếu.
-- ---------------------------------------------------------------------------
create or replace function app.homework_progress(p_session_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_prev app.class_session;
  v_hw text;
  v_present integer;
  v_done integer;
  v_missing jsonb;
begin
  v_prev := app.previous_session(p_session_id);
  -- Luật R-V2-35: buổi đầu lớp, buổi trước không giao thì bỏ qua bước này.
  if v_prev.id is null then
    return jsonb_build_object('state', 'DAU_LOP', 'present', 0, 'done', 0, 'missing', '[]'::jsonb, 'prev_session_id', null, 'prev_session_no', null);
  end if;
  select homework_text into v_hw from app.session_content where session_id = v_prev.id;
  if v_hw is null then
    return jsonb_build_object('state', 'KHONG_GIAO', 'present', 0, 'done', 0, 'missing', '[]'::jsonb, 'prev_session_id', v_prev.id, 'prev_session_no', v_prev.session_no);
  end if;
  -- Luật «đủ» (anh chốt 00:17): mỗi em cả lớp có MỘT trạng thái bất kỳ; chỉ em chưa có trạng thái (kể cả đặt sẵn) mới tính thiếu.
  select count(*), count(*) filter (where r.has_result or r.default_status is not null),
         coalesce((select jsonb_agg(m.full_name) from (
                     select x.full_name from app.homework_roster(p_session_id, v_prev.id) x
                      where not x.has_result and x.default_status is null order by x.full_name limit 10) m), '[]'::jsonb) -- allow-number: tối đa 10 tên em còn thiếu hiện trên màn
    into v_present, v_done, v_missing
    from app.homework_roster(p_session_id, v_prev.id) r;
  return jsonb_build_object('state', 'CAN_CHAM', 'present', v_present, 'done', v_done, 'missing', v_missing, 'prev_session_id', v_prev.id, 'prev_session_no', v_prev.session_no);
end;
$$;

-- ---------------------------------------------------------------------------
-- 3. app.homework_grading_sheet(buổi) → jsonb: như mig 805, thêm `class_students`:
--    [{student_id, full_name, attendance_code, attendance_name, absent_at_assignment, absent_today, default_status, result}] theo tên.
--    `students` (em có mặt hôm nay) và `absent_now` giữ nguyên cho màn hiện tại; PR 2 đổi màn sang `class_students`.
-- ---------------------------------------------------------------------------
create or replace function app.homework_grading_sheet(p_session_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  s app.class_session;
  c app.class;
  v_hw jsonb;
  v_prev app.class_session;
  v_text text;
  v_students jsonb;
  v_class jsonb;
  v_absent jsonb;
  v_late jsonb;
begin
  s := app.assert_session_access(p_session_id, 'ATTENDANCE', 'XEM');
  select * into c from app.class where id = s.class_id;
  v_hw := app.homework_progress(s.id);
  if (v_hw ->> 'state') = 'CAN_CHAM' then
    select * into v_prev from app.class_session where id = (v_hw ->> 'prev_session_id')::uuid;
    select homework_text into v_text from app.session_content where session_id = v_prev.id;
    -- Mig 888: cả lớp, em vắng hôm nay có cờ và trạng thái đặt sẵn Nộp sau.
    select coalesce(jsonb_agg(jsonb_build_object(
             'student_id', r.student_id, 'full_name', r.full_name, 'attendance_code', r.attendance_code,
             'attendance_name', (select ci.name from app.catalog_item ci where ci.catalog_code = 'ATTENDANCE_STATUS' and ci.code = r.attendance_code),
             'absent_at_assignment', r.absent_at_assignment, 'absent_today', r.absent_today, 'default_status', r.default_status,
             'result', (select jsonb_build_object('status_code', hr.status_code, 'score', hr.score, 'note', hr.note, 'version', hr.version)
                          from app.homework_result hr where hr.session_id = v_prev.id and hr.student_id = r.student_id))
           order by r.full_name), '[]'::jsonb)
      into v_class
      from app.homework_roster(s.id, v_prev.id) r;
    -- Như mig 805: em có mặt hôm nay.
    select coalesce(jsonb_agg(x order by x ->> 'full_name'), '[]'::jsonb)
      into v_students
      from jsonb_array_elements(v_class) x
     where x ->> 'attendance_code' in ('CO_MAT', 'DI_MUON');
    -- Như mig 805: em vắng hôm nay mà có mặt buổi giao bài.
    select coalesce(jsonb_agg(jsonb_build_object('student_id', x -> 'student_id', 'full_name', x -> 'full_name',
                                                 'attendance_code', x -> 'attendance_code', 'attendance_name', x -> 'attendance_name')
                    order by x ->> 'full_name'), '[]'::jsonb)
      into v_absent
      from jsonb_array_elements(v_class) x
     where (x ->> 'absent_today')::boolean and not (x ->> 'absent_at_assignment')::boolean;
  else
    v_students := '[]'::jsonb;
    v_class := '[]'::jsonb;
    v_absent := '[]'::jsonb;
  end if;
  v_late := app.homework_late_items(s.id);
  return jsonb_build_object(
    'state', v_hw ->> 'state',
    'session', jsonb_build_object('session_id', s.id, 'status_code', s.status_code, 'session_no', s.session_no, 'session_date', s.session_date,
                                  'start_time', s.start_time, 'end_time', s.end_time, 'class_code', c.code,
                                  'subject_name', (select ci.name from app.catalog_item ci where ci.catalog_code = 'SUBJECT' and ci.code = c.subject_code)),
    'prev', case when v_prev.id is null then null
                 else jsonb_build_object('session_id', v_prev.id, 'session_no', v_prev.session_no, 'session_date', v_prev.session_date, 'homework_text', v_text) end,
    'students', v_students, 'class_students', v_class, 'absent_now', v_absent, 'late', v_late,
    'present', (v_hw ->> 'present')::integer, 'done', (v_hw ->> 'done')::integer);
end;
$$;

-- ---------------------------------------------------------------------------
-- 4. app.save_homework_grading: như mig 875, đổi đúng một luật (em được chấm).
-- ---------------------------------------------------------------------------
create or replace function app.save_homework_grading(p_session_id uuid, p_items jsonb, p_complete boolean DEFAULT true)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  s app.class_session;
  v_hw jsonb;
  e jsonb;
  v_student uuid;
  v_status text;
  v_score numeric;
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
    v_score := nullif(e ->> 'score', '')::numeric;
    v_expected := nullif(e ->> 'expected_version', '')::integer;
    perform app.assert_homework_entry(v_status, v_score);
    if v_status not in ('DA_CHAM', 'LAM_CHUA_XONG') then
      v_score := null;
    end if;
    -- Mig 888 (anh chốt 00:17, Chat 02:00): chấm được mọi em trong danh sách buổi, kể cả em vắng hôm nay (có thể đã nộp qua bạn, Zalo)
    -- và khi chưa điểm danh. Em không có trong danh sách buổi thì chặn.
    if not exists (select from app.session_attendance sa where sa.session_id = s.id and sa.student_id = v_student and sa.is_active) then
      perform app.raise_error('HMT_EM_KHONG_TRONG_DANH_SACH', 'Em này không có trong danh sách buổi nên không chấm BTVN ở buổi này.');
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
$function$;
