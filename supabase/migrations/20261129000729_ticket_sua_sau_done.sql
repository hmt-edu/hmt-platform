-- C-29-02 (Code C, 29/11/2026, anh OK BA Cổng GV 29/11 mục 7.6, 9, 11; chốt 10): sửa nhận xét, sửa điểm danh sau Done qua ticket giáo viên.
-- Luật: R-V2-21 (sau Done giáo viên không tự sửa; tạo ticket giáo viên), BA 7.6 (giáo viên gửi ticket, quản lý đào tạo duyệt), BA 11 (mọi sửa sau Done
-- ghi nhật ký: ai, lúc nào, cũ/mới, lý do), R-GIO-07 (sửa điểm danh sau Done cần quyền Điểm danh · Duyệt và lý do danh mục), R-GV-08, R-GV-13, AS-05.
-- Luồng:
--   1. Giáo viên, trợ giảng của buổi tạo ticket nhóm con có edit_target (migration 728) qua app.teacher_create_ticket, gắn buổi + học sinh.
--      Hàm tạo kèm một yêu cầu sửa (Chờ duyệt). Mỗi em, mỗi buổi, mỗi loại chỉ một yêu cầu đang mở.
--   2. Quản lý đào tạo (Điểm danh · Duyệt ở cơ sở của buổi, cùng quyền với app.correct_exam_score_after_done) duyệt hoặc từ chối: app.decide_session_edit_request.
--   3. Duyệt xong, giáo viên, trợ giảng của buổi sửa ĐÚNG em đó, ĐÚNG loại đó, một lần: app.apply_session_edit. Mỗi ô đổi ghi một dòng nhật ký cũ/mới/lý do.
-- Ticket vẫn đi theo luồng 7 bước chung (AS-02): người phụ trách đóng ticket như thường; hàm ở đây không tự đổi trạng thái ticket.

-- ---------------------------------------------------------------------------
-- 1. Bảng yêu cầu sửa sau Done
-- ---------------------------------------------------------------------------
create table app.session_edit_request (
  id uuid primary key default gen_random_uuid(),
  ticket_id uuid not null unique references app.ticket (id),
  session_id uuid not null references app.class_session (id),
  attendance_id uuid not null references app.session_attendance (id),
  student_id uuid not null references app.student (id),
  branch_id uuid not null references app.branch (id),
  target text not null check (target in ('NHAN_XET', 'DIEM_DANH')),
  status_code text not null default 'CHO_DUYET' check (status_code in ('CHO_DUYET', 'DA_DUYET', 'TU_CHOI', 'DA_SUA')),
  -- Lý do giáo viên ghi ở ticket (mô tả), chụp lại lúc tạo; dùng làm lý do của nhật ký sửa.
  reason text not null check (btrim(reason) <> ''),
  decided_by uuid references app.user_account (id),
  decided_at timestamptz,
  decision_note text,
  applied_by uuid references app.user_account (id),
  applied_at timestamptz,
  created_at timestamptz not null default now(),
  created_by uuid,
  updated_at timestamptz not null default now(),
  updated_by uuid,
  check ((status_code = 'CHO_DUYET') = (decided_at is null)),
  check ((status_code = 'DA_SUA') = (applied_at is not null)),
  check (status_code <> 'TU_CHOI' or btrim(coalesce(decision_note, '')) <> '')
);
comment on table app.session_edit_request is 'Yêu cầu sửa nhận xét hoặc điểm danh của một em sau khi buổi Done, đi kèm một ticket giáo viên (BA Cổng GV 7.6). Không xoá.';
-- Chỉ mục (lý do): các yêu cầu của một buổi (màn Buổi dạy hiện ô đang được mở sửa); cột trong chính sách đọc (session_id).
create index session_edit_request_session_idx on app.session_edit_request (session_id);
-- Luật mỗi em, mỗi loại chỉ một yêu cầu đang mở: chỉ mục duy nhất từng phần, cũng là khoá ngoại attendance_id.
create unique index session_edit_request_open_uidx on app.session_edit_request (attendance_id, target) where status_code in ('CHO_DUYET', 'DA_DUYET');
create index session_edit_request_attendance_idx on app.session_edit_request (attendance_id);
-- Hàng chờ duyệt theo cơ sở (Việc của tôi của quản lý).
create index session_edit_request_branch_status_idx on app.session_edit_request (branch_id, status_code);
-- Khoá ngoại học sinh (hồ sơ học sinh tra lịch sử sửa).
create index session_edit_request_student_idx on app.session_edit_request (student_id);
select app.apply_standard('app.session_edit_request');

-- Nhật ký sửa sau Done: mỗi ô đổi một dòng (cũ, mới, lý do). Chỉ thêm, không sửa, không xoá.
create table app.session_edit_log (
  id uuid primary key default gen_random_uuid(),
  request_id uuid not null references app.session_edit_request (id),
  session_id uuid not null references app.class_session (id),
  attendance_id uuid not null references app.session_attendance (id),
  branch_id uuid not null references app.branch (id),
  -- DIEM_TIEU_CHI (kèm criterion_id), NHAN_XET_CHUNG, DINH_HUONG, DIEM_DANH.
  field_code text not null check (field_code in ('DIEM_TIEU_CHI', 'NHAN_XET_CHUNG', 'DINH_HUONG', 'DIEM_DANH')),
  criterion_id uuid references app.review_criterion (id),
  old_value text,
  new_value text,
  reason text not null check (btrim(reason) <> ''),
  created_at timestamptz not null default now(),
  created_by uuid,
  updated_at timestamptz not null default now(),
  updated_by uuid,
  check ((field_code = 'DIEM_TIEU_CHI') = (criterion_id is not null))
);
comment on table app.session_edit_log is 'Nhật ký sửa sau Done qua ticket giáo viên (BA Cổng GV 11): ai, lúc nào, ô nào, giá trị cũ, mới, lý do. Chỉ thêm.';
-- Chỉ mục (lý do): nhật ký của một buổi (màn Buổi dạy, CRM); cột trong chính sách đọc; khoá ngoại request_id, attendance_id.
create index session_edit_log_session_idx on app.session_edit_log (session_id, created_at);
create index session_edit_log_request_idx on app.session_edit_log (request_id);
create index session_edit_log_attendance_idx on app.session_edit_log (attendance_id);
select app.apply_standard('app.session_edit_log');

alter table app.session_edit_request enable row level security;
alter table app.session_edit_log enable row level security;
grant select on app.session_edit_request, app.session_edit_log to authenticated;
-- Đọc: ai xem được buổi (giáo viên, trợ giảng của buổi; vận hành cùng cơ sở). Ghi chỉ qua hàm.
create policy session_edit_request_read on app.session_edit_request for select to authenticated
  using ((select app.session_visible(session_id)));
create policy session_edit_log_read on app.session_edit_log for select to authenticated
  using ((select app.session_visible(session_id)));

-- ---------------------------------------------------------------------------
-- 2. Kiểm buổi và em khi tạo yêu cầu (hàm con của teacher_create_ticket)
-- ---------------------------------------------------------------------------
-- app.check_session_edit_target(buổi, em, lớp, loại) -> dòng điểm danh: kiểm luật tạo yêu cầu sửa sau Done. Không cấp cho người dùng.
create or replace function app.check_session_edit_target(p_session_id uuid, p_student_id uuid, p_class_id uuid, p_target text)
returns uuid
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  s app.class_session;
  v_att uuid;
  v_status text;
begin
  if p_session_id is null or p_student_id is null then
    perform app.raise_error('HMT_THIEU_THONG_TIN', 'Ticket sửa sau Done cần chọn buổi và học sinh.');
  end if;
  select * into s from app.class_session where id = p_session_id;
  -- Luật R-GV-08: chỉ buổi của lớp đã chọn, và người tạo là giáo viên hoặc trợ giảng của chính buổi đó.
  if s.id is null or s.class_id is distinct from p_class_id then
    perform app.raise_error('HMT_KHONG_TIM_THAY', 'Buổi không thuộc lớp đã chọn.');
  end if;
  if (select auth.uid()) is distinct from s.teacher_id and (select auth.uid()) is distinct from s.assistant_id then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Chỉ giáo viên, trợ giảng của buổi gửi được yêu cầu sửa buổi này.');
  end if;
  -- Luật R-V2-21: buổi chưa Done thì giáo viên sửa thẳng trên màn Buổi dạy, không cần ticket.
  if s.status_code <> 'DONE' then
    perform app.raise_error('HMT_BUOI_CHUA_DONE', 'Buổi chưa Done: sửa thẳng trên màn Buổi dạy, không cần ticket.');
  end if;
  select id, teacher_status_code into v_att, v_status from app.session_attendance
   where session_id = s.id and student_id = p_student_id and is_active;
  if v_att is null then
    perform app.raise_error('HMT_EM_KHONG_TRONG_DANH_SACH', 'Em không nằm trong danh sách buổi này.');
  end if;
  -- Luật R-V2-19: chỉ em có mặt mới có nhận xét; em vắng muốn có nhận xét thì sửa điểm danh trước.
  if p_target = 'NHAN_XET' and v_status not in ('CO_MAT', 'DI_MUON') then
    perform app.raise_error('HMT_EM_KHONG_CO_MAT', 'Em vắng buổi này nên không có nhận xét. Gửi yêu cầu sửa điểm danh trước.');
  end if;
  -- Luật: mỗi em, mỗi loại chỉ một yêu cầu đang mở (chờ duyệt hoặc đã duyệt chưa sửa).
  if exists (select from app.session_edit_request r where r.attendance_id = v_att and r.target = p_target and r.status_code in ('CHO_DUYET', 'DA_DUYET')) then
    perform app.raise_error('HMT_DA_CO_YEU_CAU_SUA', 'Em này đã có yêu cầu sửa cùng loại đang chờ xử lý ở buổi này.');
  end if;
  return v_att;
end;
$$;
revoke execute on function app.check_session_edit_target(uuid, uuid, uuid, text) from public, anon, authenticated;

-- app.teacher_create_ticket: chép bản 20261126000678, thêm nhánh nhóm con sửa sau Done (gắn buổi + học sinh, tạo yêu cầu sửa Chờ duyệt).
create or replace function app.teacher_create_ticket(p_data jsonb)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_class uuid := nullif(p_data ->> 'class_id', '')::uuid;
  v_student uuid := nullif(p_data ->> 'student_id', '')::uuid;
  v_session uuid := nullif(p_data ->> 'session_id', '')::uuid;
  k app.class;
  v_target text;
  v_att uuid;
  v_result jsonb;
begin
  if not app.has_role_or_admin(array['TEACHER', 'TA']) then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Chỉ giáo viên, trợ giảng tạo được ticket giáo viên.');
  end if;
  if v_class is not null then
    select * into k from app.class where id = v_class;
    -- Luật R-CS-10: lớp phải thuộc cơ sở của người tạo và người tạo được phân công ở lớp đó.
    if k.id is null or (not app.has_role_or_admin('{}')
       and (k.branch_id is distinct from app.current_branch_id() or not app.is_assigned_to_class(k.id))) then
      perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn chỉ tạo ticket cho lớp mình được phân công.');
    end if;
    if v_student is not null and not exists (select from app.enrollment_class ec join app.enrollment e on e.id = ec.enrollment_id
                                              where ec.class_id = k.id and ec.end_date is null and e.student_id = v_student) then
      perform app.raise_error('HMT_EM_KHONG_TRONG_LOP', 'Học sinh này không đang học trong lớp đã chọn.');
    end if;
  elsif v_student is not null then
    perform app.raise_error('HMT_THIEU_THONG_TIN', 'Chọn lớp trước khi chọn học sinh.');
  end if;
  -- Luật BA 7.6: nhóm con «Sửa điểm danh», «Sửa nhận xét» gắn buổi + học sinh; kiểm trước khi tạo ticket.
  select c.edit_target into v_target from app.ticket_category c
   where c.code = nullif(p_data ->> 'category_code', '') and c.kind = 'SUBGROUP' and c.ticket_type = 'GV' and c.is_active;
  if v_target is not null then
    if v_class is null then
      perform app.raise_error('HMT_THIEU_THONG_TIN', 'Ticket sửa sau Done cần chọn lớp, buổi và học sinh.');
    end if;
    v_att := app.check_session_edit_target(v_session, v_student, v_class, v_target);
  end if;
  -- Ticket thuộc cơ sở của lớp (Admin tạo cho lớp cơ sở khác); giáo viên vốn cùng cơ sở nên không đổi.
  v_result := app.create_ticket(p_data || jsonb_build_object('ticket_type', 'GV', 'channel_code', 'GIAO_VIEN_BAO')
    || case when k.id is not null then jsonb_build_object('branch_id', k.branch_id) else '{}'::jsonb end);
  if v_target is not null then
    insert into app.session_edit_request (ticket_id, session_id, attendance_id, student_id, branch_id, target, reason)
    values ((v_result ->> 'id')::uuid, v_session, v_att, v_student, k.branch_id, v_target, btrim(p_data ->> 'description'));
  end if;
  return v_result;
end;
$$;

-- ---------------------------------------------------------------------------
-- 3. Duyệt, từ chối yêu cầu sửa
-- ---------------------------------------------------------------------------
-- app.decide_session_edit_request(ticket, duyệt, ghi chú): quản lý đào tạo duyệt hoặc từ chối mở sửa.
-- Ai gọi: Điểm danh · Duyệt ở cơ sở của buổi (cùng quyền sửa điểm sau Done, R-V2-20 mục 5; R-GIO-07). Từ chối bắt buộc ghi chú.
create or replace function app.decide_session_edit_request(p_ticket_id uuid, p_approve boolean, p_note text default null)
returns text
language plpgsql
security definer
set search_path = ''
as $$
declare
  r app.session_edit_request;
  v_note text := nullif(btrim(coalesce(p_note, '')), '');
  v_status text;
begin
  select * into r from app.session_edit_request where ticket_id = p_ticket_id for update;
  if r.id is null then
    perform app.raise_error('HMT_KHONG_TIM_THAY', 'Ticket này không có yêu cầu sửa sau Done.');
  end if;
  perform app.assert_can('ATTENDANCE', 'DUYET', r.branch_id);
  -- Luật: chỉ duyệt một lần, khi đang chờ duyệt.
  if r.status_code <> 'CHO_DUYET' then
    perform app.raise_error('HMT_YEU_CAU_DA_XU_LY', 'Yêu cầu sửa này đã được xử lý.');
  end if;
  -- Luật: từ chối phải ghi lý do để giáo viên biết.
  if not coalesce(p_approve, false) and v_note is null then
    perform app.raise_error('HMT_CAN_GHI_CHU', 'Từ chối cần ghi lý do.');
  end if;
  v_status := case when p_approve then 'DA_DUYET' else 'TU_CHOI' end;
  update app.session_edit_request set status_code = v_status, decided_by = (select auth.uid()), decided_at = now(), decision_note = v_note
   where id = r.id;
  return v_status;
end;
$$;
revoke execute on function app.decide_session_edit_request(uuid, boolean, text) from public, anon, authenticated;
grant execute on function app.decide_session_edit_request(uuid, boolean, text) to authenticated;

-- ---------------------------------------------------------------------------
-- 4. Giáo viên sửa đúng ô đã được mở
-- ---------------------------------------------------------------------------
-- app.apply_review_edit(yêu cầu, dữ liệu): hàm con, sửa nhận xét một em. Dữ liệu: {scores: [{criterion_id, state, score}], comment?, improvement?}.
-- Ghi nhật ký từng ô đổi. Trả số ô đổi. Không cấp cho người dùng.
create or replace function app.apply_review_edit(p_req app.session_edit_request, p_payload jsonb)
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
  e jsonb;
  v_state text;
  v_score smallint;
  v_crit app.session_review_criterion;
  v_old app.session_review_score;
  v_old_note app.session_student_review;
  v_new text;
  v_n integer := 0;
begin
  for e in select * from jsonb_array_elements(coalesce(p_payload -> 'scores', '[]'::jsonb)) loop
    v_state := e ->> 'state';
    v_score := nullif(e ->> 'score', '')::smallint;
    if v_state is null or v_state not in ('DA_DANH_GIA', 'CHUA_DU_CAN_CU', 'CHUA_DANH_GIA') then
      perform app.raise_error('HMT_TRANG_THAI_CHAM_SAI', 'Trạng thái chấm không hợp lệ.');
    end if;
    -- Luật R-V2-19: Đã đánh giá cần điểm 1 đến 5; các trạng thái khác không có điểm.
    if v_state = 'DA_DANH_GIA' and (v_score is null or v_score not between 1 and 5) then -- allow-number: thang điểm 1 đến 5 cố định (R-V2-19)
      perform app.raise_error('HMT_DIEM_KHONG_HOP_LE', 'Điểm phải từ 1 đến 5.');
    end if;
    if v_state <> 'DA_DANH_GIA' then
      v_score := null;
    end if;
    select * into v_crit from app.session_review_criterion
     where session_id = p_req.session_id and criterion_id = (e ->> 'criterion_id')::uuid and enabled;
    if v_crit.id is null then
      perform app.raise_error('HMT_TIEU_CHI_KHONG_TIM_THAY', 'Tiêu chí không có hoặc đang tắt trong buổi này.');
    end if;
    select * into v_old from app.session_review_score where session_criterion_id = v_crit.id and attendance_id = p_req.attendance_id;
    -- Ô không đổi thì không ghi, không tính.
    if v_old.id is not null and v_old.state = v_state and v_old.score is not distinct from v_score then
      continue;
    end if;
    insert into app.session_review_score (session_id, branch_id, session_criterion_id, attendance_id, state, score)
    values (p_req.session_id, p_req.branch_id, v_crit.id, p_req.attendance_id, v_state, v_score)
    on conflict (session_criterion_id, attendance_id) do update set state = excluded.state, score = excluded.score;
    insert into app.session_edit_log (request_id, session_id, attendance_id, branch_id, field_code, criterion_id, old_value, new_value, reason)
    values (p_req.id, p_req.session_id, p_req.attendance_id, p_req.branch_id, 'DIEM_TIEU_CHI', v_crit.criterion_id,
            case when v_old.id is null then null else coalesce(v_old.score::text, v_old.state) end, coalesce(v_score::text, v_state), p_req.reason);
    v_n := v_n + 1;
  end loop;
  -- Nhận xét chung và định hướng cải thiện (không bắt buộc, R-V2-39): chỉ sửa khoá được gửi lên.
  if p_payload ? 'comment' or p_payload ? 'improvement' then
    select * into v_old_note from app.session_student_review where attendance_id = p_req.attendance_id;
    insert into app.session_student_review (attendance_id, session_id, branch_id) values (p_req.attendance_id, p_req.session_id, p_req.branch_id)
    on conflict (attendance_id) do nothing;
    if p_payload ? 'comment' then
      v_new := nullif(btrim(coalesce(p_payload ->> 'comment', '')), '');
      if v_new is distinct from v_old_note.teacher_comment then
        update app.session_student_review set teacher_comment = v_new where attendance_id = p_req.attendance_id;
        insert into app.session_edit_log (request_id, session_id, attendance_id, branch_id, field_code, old_value, new_value, reason)
        values (p_req.id, p_req.session_id, p_req.attendance_id, p_req.branch_id, 'NHAN_XET_CHUNG', v_old_note.teacher_comment, v_new, p_req.reason);
        v_n := v_n + 1;
      end if;
    end if;
    if p_payload ? 'improvement' then
      v_new := nullif(btrim(coalesce(p_payload ->> 'improvement', '')), '');
      if v_new is distinct from v_old_note.improvement_note then
        update app.session_student_review set improvement_note = v_new where attendance_id = p_req.attendance_id;
        insert into app.session_edit_log (request_id, session_id, attendance_id, branch_id, field_code, old_value, new_value, reason)
        values (p_req.id, p_req.session_id, p_req.attendance_id, p_req.branch_id, 'DINH_HUONG', v_old_note.improvement_note, v_new, p_req.reason);
        v_n := v_n + 1;
      end if;
    end if;
  end if;
  return v_n;
end;
$$;
revoke execute on function app.apply_review_edit(app.session_edit_request, jsonb) from public, anon, authenticated;

-- app.apply_attendance_edit(yêu cầu, dữ liệu): hàm con, sửa điểm danh (cột giáo viên) một em. Dữ liệu: {status_code, reason_code, note?}.
-- Như app.correct_attendance_after_done (R-GIO-07): lý do theo danh mục HOURS_ADJUST_REASON, lý do «Khác» cần ghi chú. Không cấp cho người dùng.
create or replace function app.apply_attendance_edit(p_req app.session_edit_request, p_payload jsonb)
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_status text := nullif(p_payload ->> 'status_code', '');
  v_reason text := nullif(p_payload ->> 'reason_code', '');
  v_note text := nullif(btrim(coalesce(p_payload ->> 'note', '')), '');
  v_old text;
  v_requires_note boolean;
begin
  if v_status is null or v_reason is null then
    perform app.raise_error('HMT_THIEU_THONG_TIN', 'Cần chọn trạng thái điểm danh mới và lý do sửa.');
  end if;
  perform app.assert_catalog_code_active('ATTENDANCE_STATUS', v_status);
  perform app.assert_catalog_code_active('HOURS_ADJUST_REASON', v_reason);
  -- Luật R-GIO-07: lý do «Khác» cần ghi chú.
  select requires_note into v_requires_note from app.catalog_item where catalog_code = 'HOURS_ADJUST_REASON' and code = v_reason;
  if v_requires_note and v_note is null then
    perform app.raise_error('HMT_CAN_GHI_CHU', 'Lý do "Khác" cần ghi chú.');
  end if;
  select teacher_status_code into v_old from app.session_attendance where id = p_req.attendance_id for update;
  if v_old is not distinct from v_status then
    return 0;
  end if;
  update app.session_attendance set teacher_status_code = v_status, teacher_marked_by = (select auth.uid()), teacher_marked_at = now(),
         correction_reason_code = v_reason, correction_note = v_note
   where id = p_req.attendance_id;
  insert into app.session_edit_log (request_id, session_id, attendance_id, branch_id, field_code, old_value, new_value, reason)
  values (p_req.id, p_req.session_id, p_req.attendance_id, p_req.branch_id, 'DIEM_DANH', v_old, v_status,
          p_req.reason || coalesce(' · ' || v_note, ''));
  return 1;
end;
$$;
revoke execute on function app.apply_attendance_edit(app.session_edit_request, jsonb) from public, anon, authenticated;

-- app.apply_session_edit(ticket, dữ liệu): giáo viên, trợ giảng của buổi sửa đúng em, đúng loại đã được duyệt; dùng một lần.
-- Dữ liệu: loại NHAN_XET {scores, comment?, improvement?}; loại DIEM_DANH {status_code, reason_code, note?}. Kết quả: số ô đã đổi.
-- Sau khi sửa yêu cầu chuyển «Đã sửa»; muốn sửa nữa thì gửi ticket mới.
create or replace function app.apply_session_edit(p_ticket_id uuid, p_payload jsonb)
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
  r app.session_edit_request;
  s app.class_session;
  v_n integer;
begin
  select * into r from app.session_edit_request where ticket_id = p_ticket_id for update;
  if r.id is null then
    perform app.raise_error('HMT_KHONG_TIM_THAY', 'Ticket này không có yêu cầu sửa sau Done.');
  end if;
  select * into s from app.class_session where id = r.session_id;
  -- Luật R-GV-08: chỉ giáo viên, trợ giảng của buổi sửa.
  if (select auth.uid()) is distinct from s.teacher_id and (select auth.uid()) is distinct from s.assistant_id then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Chỉ giáo viên, trợ giảng của buổi sửa được.');
  end if;
  -- Luật BA 7.6: chỉ sửa khi quản lý đào tạo đã duyệt, và chỉ một lần.
  if r.status_code = 'CHO_DUYET' then
    perform app.raise_error('HMT_YEU_CAU_CHUA_DUYET', 'Yêu cầu sửa chưa được quản lý đào tạo duyệt.');
  end if;
  if r.status_code <> 'DA_DUYET' then
    perform app.raise_error('HMT_YEU_CAU_DA_XU_LY', 'Yêu cầu sửa này đã bị từ chối hoặc đã sửa xong. Gửi ticket mới nếu cần sửa tiếp.');
  end if;
  if r.target = 'NHAN_XET' then
    v_n := app.apply_review_edit(r, coalesce(p_payload, '{}'::jsonb));
  else
    v_n := app.apply_attendance_edit(r, coalesce(p_payload, '{}'::jsonb));
  end if;
  -- Luật: không đổi gì thì không đóng yêu cầu (giáo viên sửa lại cho đúng).
  if v_n = 0 then
    perform app.raise_error('HMT_KHONG_CO_THAY_DOI', 'Chưa có ô nào thay đổi so với bản đã Done.');
  end if;
  update app.session_edit_request set status_code = 'DA_SUA', applied_by = (select auth.uid()), applied_at = now() where id = r.id;
  return v_n;
end;
$$;
revoke execute on function app.apply_session_edit(uuid, jsonb) from public, anon, authenticated;
grant execute on function app.apply_session_edit(uuid, jsonb) to authenticated;

-- ---------------------------------------------------------------------------
-- 5. Đọc: yêu cầu sửa của một buổi
-- ---------------------------------------------------------------------------
-- app.session_edit_requests(buổi) -> mảng {ticket_id, ticket_code, student_id, target, status_code, decision_note, created_at}.
-- Ai gọi: ai xem được buổi (Điểm danh · Xem trong phạm vi buổi). Màn Buổi dạy dùng để mở đúng ô được sửa.
create or replace function app.session_edit_requests(p_session_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  perform app.assert_session_access(p_session_id, 'ATTENDANCE', 'XEM');
  return coalesce((
    select jsonb_agg(jsonb_build_object('ticket_id', r.ticket_id, 'ticket_code', t.code, 'student_id', r.student_id, 'target', r.target,
                                        'status_code', r.status_code, 'decision_note', r.decision_note, 'created_at', r.created_at)
                     order by r.created_at)
      from app.session_edit_request r join app.ticket t on t.id = r.ticket_id
     where r.session_id = p_session_id), '[]'::jsonb);
end;
$$;
revoke execute on function app.session_edit_requests(uuid) from public, anon, authenticated;
grant execute on function app.session_edit_requests(uuid) to authenticated;
