-- Migration 799 (C-1205-16, VỪA): bài LMS có trạng thái NHAP (Lưu nháp ở GV-17). Chồng trên 597, 612, 795, 796.
-- Luật: R-LMS-01 (Giao: hạn mặc định giờ vào buổi sau, tối thiểu 1 em đang học); Q2 (sửa, gỡ); bài cũ giữ DANG_GIAO. Nháp ẩn hẳn với học sinh, phụ huynh
-- vì mọi đường cổng (portal_assignment(s), nộp bài, kiểm quyền tệp, bài tự tạo từ BTVN) đã lọc status = 'DANG_GIAO'; không đổi các hàm đó.
-- Gồm: (1) status thêm NHAP, due_at và mô tả được trống khi NHAP (và khi nháp bị gỡ: DA_GO); (2) app.lms_resolve_recipients (người nhận theo đối tượng, dùng cho sửa nháp và giao);
-- (3) lms_create_assignment nhận draft=true; (4) app.lms_list_assignments trả thêm draft_student_ids; (5) lms_update_assignment sửa nháp lỏng, đổi được người nhận; (6) app.lms_publish_assignment: NHAP → DANG_GIAO, kiểm đủ như giao thật.
select set_config('hmt.migration', 'on', false);

alter table app.lms_assignment drop constraint lms_assignment_status_check;
alter table app.lms_assignment add constraint lms_assignment_status_check check (status in ('NHAP', 'DANG_GIAO', 'DA_GO'));
alter table app.lms_assignment alter column due_at drop not null;
-- Người nhận của bản nháp (chọn em): lưu tạm ở đây; bảng người nhận chỉ ghi lúc Giao (chụp lại lúc giao, không xoá cứng được).
alter table app.lms_assignment add column draft_student_ids uuid[];
comment on column app.lms_assignment.draft_student_ids is 'Em được chọn khi còn là bản nháp (NHAP, đối tượng CHON_EM); xoá khi Giao, lúc đó ghi lms_assignment_target.';
alter table app.lms_assignment add constraint lms_assignment_due_check check (status in ('NHAP', 'DA_GO') or due_at is not null);
alter table app.lms_assignment drop constraint lms_assignment_description_check;
alter table app.lms_assignment add constraint lms_assignment_description_check check (status in ('NHAP', 'DA_GO') or length(btrim(description)) > 0);

-- app.lms_resolve_recipients(lớp, đối tượng, danh sách em): em nhận bài. CA_LOP: mọi em đang học trong lớp; CHON_EM: danh sách đã chọn, mỗi em phải đang học trong lớp (Q11).
create function app.lms_resolve_recipients(p_class_id uuid, p_audience text, p_student_ids jsonb)
returns uuid[]
language plpgsql
stable
security definer
set search_path = ''
as $f$
declare
  v_students uuid[];
begin
  if p_audience not in ('CA_LOP', 'CHON_EM') then
    perform app.raise_error('HMT_THAM_SO_SAI', 'Đối tượng giao bài không hợp lệ.');
  end if;
  if p_audience = 'CA_LOP' then
    select coalesce(array_agg(distinct e.student_id), '{}') into v_students
      from app.enrollment_class ec join app.enrollment e on e.id = ec.enrollment_id
     where ec.class_id = p_class_id and ec.end_date is null;
  else
    select coalesce(array_agg(distinct x.sid), '{}') into v_students
      from (select (j.value #>> '{}')::uuid as sid from jsonb_array_elements(coalesce(p_student_ids, '[]'::jsonb)) j) x;
    if exists (select from unnest(v_students) u (sid)
                where not exists (select from app.enrollment_class ec join app.enrollment e on e.id = ec.enrollment_id
                                   where ec.class_id = p_class_id and ec.end_date is null and e.student_id = u.sid)) then
      perform app.raise_error('HMT_LMS_EM_KHONG_TRONG_LOP', 'Chỉ giao cho em đang học trong lớp.');
    end if;
  end if;
  return v_students;
end;
$f$;
revoke execute on function app.lms_resolve_recipients(uuid, text, jsonb) from public, anon, authenticated;

create or replace function app.lms_create_assignment(p_data jsonb)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  s app.class_session;
  v_title text := btrim(coalesce(p_data ->> 'title', ''));
  v_desc text := btrim(coalesce(p_data ->> 'description', ''));
  v_audience text := coalesce(p_data ->> 'audience', 'CA_LOP');
  v_due timestamptz := nullif(p_data ->> 'due_at', '')::timestamptz;
  v_next uuid;
  v_students uuid[];
  v_id uuid;
  v_draft boolean := coalesce((p_data ->> 'draft')::boolean, false);
begin
  s := app.assert_session_access((p_data ->> 'session_id')::uuid, 'ATTENDANCE', 'SUA');
  perform app.require_feature('HOC_TAP', s.branch_id);

  -- Luật: buổi giao phải là buổi thật của lớp (không phải buổi bị thay hoặc huỷ).
  if s.status_code not in ('NHAP', 'DA_CHOT', 'DONE') then
    perform app.raise_error('HMT_LMS_BUOI_KHONG_GIAO_DUOC', 'Buổi này đã huỷ hoặc bị thay nên không giao bài được.');
  end if;
  if v_title = '' then
    perform app.raise_error('HMT_LMS_THIEU_TIEU_DE', 'Nhập tiêu đề bài giao.');
  end if;
  -- Bài giao thật cần mô tả; bản nháp được để trống (Lưu nháp, mig 799).
  if v_desc = '' and not v_draft then
    perform app.raise_error('HMT_LMS_THIEU_MO_TA', 'Nhập mô tả bài giao (chưa bật đính kèm tệp).');
  end if;
  if v_audience not in ('CA_LOP', 'CHON_EM') then
    perform app.raise_error('HMT_THAM_SO_SAI', 'Đối tượng giao bài không hợp lệ.');
  end if;

  -- Luật R-LMS-01, Q10: hạn mặc định = giờ vào buổi sau; không có buổi sau thì bắt buộc nhập hạn.
  if v_due is null and not v_draft then
    select ns.id into v_next
      from app.class_session ns
     where ns.class_id = s.class_id and ns.status_code in ('NHAP', 'DA_CHOT', 'DONE')
       and (ns.session_date, ns.start_time, ns.id) > (s.session_date, s.start_time, s.id)
     order by ns.session_date, ns.start_time, ns.id
     limit 1;
    if v_next is null then
      perform app.raise_error('HMT_LMS_CAN_HAN_NOP', 'Lớp chưa có buổi sau: hãy chọn hạn nộp.');
    end if;
    v_due := app.session_starts_at(v_next);
  end if;
  if v_due <= now() and not v_draft then
    perform app.raise_error('HMT_LMS_HAN_TRONG_QUA_KHU', 'Hạn nộp phải sau thời điểm giao bài.');
  end if;

  -- Luật Q11: người nhận chỉ là em đang học trong lớp; cả lớp thì lấy tất cả em đang học; tối thiểu 1 em.
  if v_audience = 'CA_LOP' then
    select coalesce(array_agg(distinct e.student_id), '{}') into v_students
      from app.enrollment_class ec join app.enrollment e on e.id = ec.enrollment_id
     where ec.class_id = s.class_id and ec.end_date is null;
  else
    select coalesce(array_agg(distinct x.sid), '{}') into v_students
      from (select (j.value #>> '{}')::uuid as sid from jsonb_array_elements(coalesce(p_data -> 'student_ids', '[]'::jsonb)) j) x;
    if exists (select from unnest(v_students) u (sid)
                where not exists (select from app.enrollment_class ec join app.enrollment e on e.id = ec.enrollment_id
                                   where ec.class_id = s.class_id and ec.end_date is null and e.student_id = u.sid)) then
      perform app.raise_error('HMT_LMS_EM_KHONG_TRONG_LOP', 'Chỉ giao cho em đang học trong lớp.');
    end if;
  end if;
  if coalesce(array_length(v_students, 1), 0) = 0 and not v_draft then
    perform app.raise_error('HMT_LMS_CHUA_CHON_EM', 'Chọn ít nhất một em đang học để giao bài.');
  end if;

  insert into app.lms_assignment (class_id, session_id, branch_id, title, description, due_at, allow_resubmit, allow_late, audience, status)
  values (s.class_id, s.id, s.branch_id, v_title, v_desc, v_due,
          coalesce((p_data ->> 'allow_resubmit')::boolean, true),  -- Q4: mặc định Cho nộp lại bật
          coalesce((p_data ->> 'allow_late')::boolean, false),     -- Q4: mặc định Nhận bài muộn tắt
          v_audience, case when v_draft then 'NHAP' else 'DANG_GIAO' end)
  returning id into v_id;
  if v_draft then
    update app.lms_assignment set draft_student_ids = case when v_audience = 'CHON_EM' then v_students end where id = v_id;
  else
    insert into app.lms_assignment_target (assignment_id, student_id) select v_id, u from unnest(v_students) u;
  end if;
  return jsonb_build_object('id', v_id);
end;
$$;

create or replace function app.lms_update_assignment(p_id uuid, p_data jsonb, p_version integer)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  a app.lms_assignment;
  v_has boolean;
  v_title text;
  v_desc text;
  v_due timestamptz;
  v_students uuid[];
begin
  a := app.lms_assert_assignment(p_id, 'SUA');
  select * into a from app.lms_assignment where id = p_id for update;
  if a.status = 'DA_GO' then
    perform app.raise_error('HMT_LMS_DA_GO', 'Bài này đã gỡ, không sửa được.');
  end if;
  -- Luật Q-243: người khác vừa sửa thì từ chối, không ghi đè lặng lẽ.
  if p_version is distinct from a.version then
    perform app.raise_error('HMT_XUNG_DOT', 'Bài này vừa được người khác sửa, tải lại để xem.');
  end if;
  select exists (select from app.lms_submission m where m.assignment_id = a.id and m.submitted_at is not null) into v_has;

  -- Luật Q2: có bài nộp thì khoá nội dung bài.
  if v_has and (p_data ? 'title' or p_data ? 'description') then
    perform app.raise_error('HMT_LMS_DA_CO_BAI_NOP', 'Đã có em nộp bài: không sửa tiêu đề, mô tả. Chỉ đổi hạn nộp hoặc công tắc.');
  end if;
  v_title := case when p_data ? 'title' then btrim(coalesce(p_data ->> 'title', '')) else a.title end;
  v_desc := case when p_data ? 'description' then btrim(coalesce(p_data ->> 'description', '')) else a.description end;
  if v_title = '' then
    perform app.raise_error('HMT_LMS_THIEU_TIEU_DE', 'Nhập tiêu đề bài giao.');
  end if;
  v_due := case when p_data ? 'due_at' then nullif(p_data ->> 'due_at', '')::timestamptz else a.due_at end;
  -- Bản nháp (mig 799): mô tả, hạn có thể để trống, hạn quá khứ vẫn lưu được; kiểm đủ ở bước Giao (lms_publish_assignment).
  if a.status = 'DANG_GIAO' then
    if v_desc = '' then
      perform app.raise_error('HMT_LMS_THIEU_MO_TA', 'Nhập mô tả bài giao (chưa bật đính kèm tệp).');
    end if;
    if v_due is null or (v_due is distinct from a.due_at and v_due <= now()) then
      perform app.raise_error('HMT_LMS_HAN_TRONG_QUA_KHU', 'Hạn nộp phải sau thời điểm hiện tại.');
    end if;
  end if;

  update app.lms_assignment
     set title = v_title, description = v_desc, due_at = v_due,
         allow_resubmit = coalesce((p_data ->> 'allow_resubmit')::boolean, allow_resubmit),
         allow_late = coalesce((p_data ->> 'allow_late')::boolean, allow_late),
         audience = case when a.status = 'NHAP' and p_data ? 'audience' then p_data ->> 'audience' else audience end,
         version = version + 1
   where id = a.id;
  -- Bản nháp: đổi người nhận (cả lớp hoặc chọn em) được; kiểm em thuộc lớp. Bảng người nhận chỉ ghi lúc Giao. Bài đang giao không đổi người nhận.
  if a.status = 'NHAP' and (p_data ? 'audience' or p_data ? 'student_ids') then
    select audience into v_title from app.lms_assignment where id = a.id;
    v_students := app.lms_resolve_recipients(a.class_id, v_title, p_data -> 'student_ids');
    update app.lms_assignment set draft_student_ids = case when v_title = 'CHON_EM' then v_students end where id = a.id;
  end if;
  return jsonb_build_object('id', a.id, 'version', a.version + 1, 'has_submissions', v_has);
end;
$$;

-- app.lms_publish_assignment(p_id, p_version) -> jsonb {id, version}
-- Ai được gọi: giáo viên hoặc trợ giảng của buổi giao (ATTENDANCE Sửa), phân hệ HOC_TAP bật. Chỉ bài NHAP.
-- Luật R-LMS-01, Q10, Q11: như giao thật: có mô tả; hạn trống thì lấy giờ vào buổi sau (không có buổi sau thì bắt buộc nhập hạn); hạn sau thời điểm giao;
--   người nhận chụp lại lúc giao (cả lớp: em đang học lúc này), tối thiểu 1 em. Version chống ghi đè (HMT_XUNG_DOT).
create function app.lms_publish_assignment(p_id uuid, p_version integer)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  a app.lms_assignment;
  s app.class_session;
  v_due timestamptz;
  v_next uuid;
  v_students uuid[];
begin
  a := app.lms_assert_assignment(p_id, 'SUA');
  select * into a from app.lms_assignment where id = p_id for update;
  if a.status <> 'NHAP' then
    perform app.raise_error('HMT_LMS_KHONG_PHAI_NHAP', 'Chỉ bài nháp mới giao được từ đây.');
  end if;
  if p_version is distinct from a.version then
    perform app.raise_error('HMT_XUNG_DOT', 'Bài này vừa được người khác sửa, tải lại để xem.');
  end if;
  select * into s from app.class_session where id = a.session_id;
  if s.status_code not in ('NHAP', 'DA_CHOT', 'DONE') then
    perform app.raise_error('HMT_LMS_BUOI_KHONG_GIAO_DUOC', 'Buổi này đã huỷ hoặc bị thay nên không giao bài được.');
  end if;
  if btrim(a.description) = '' then
    perform app.raise_error('HMT_LMS_THIEU_MO_TA', 'Nhập mô tả bài giao (chưa bật đính kèm tệp).');
  end if;
  v_due := a.due_at;
  if v_due is null then
    select ns.id into v_next
      from app.class_session ns
     where ns.class_id = s.class_id and ns.status_code in ('NHAP', 'DA_CHOT', 'DONE')
       and (ns.session_date, ns.start_time, ns.id) > (s.session_date, s.start_time, s.id)
     order by ns.session_date, ns.start_time, ns.id
     limit 1;
    if v_next is null then
      perform app.raise_error('HMT_LMS_CAN_HAN_NOP', 'Lớp chưa có buổi sau: hãy chọn hạn nộp.');
    end if;
    v_due := app.session_starts_at(v_next);
  end if;
  if v_due <= now() then
    perform app.raise_error('HMT_LMS_HAN_TRONG_QUA_KHU', 'Hạn nộp phải sau thời điểm giao bài.');
  end if;
  -- Người nhận chụp lại lúc giao: cả lớp lấy em đang học lúc này; chọn em thì giữ danh sách đã chọn nếu vẫn đang học.
  v_students := app.lms_resolve_recipients(a.class_id, a.audience,
    to_jsonb(coalesce(a.draft_student_ids, '{}'::uuid[])));
  if coalesce(array_length(v_students, 1), 0) = 0 then
    perform app.raise_error('HMT_LMS_CHUA_CHON_EM', 'Chọn ít nhất một em đang học để giao bài.');
  end if;
  insert into app.lms_assignment_target (assignment_id, student_id) select a.id, u from unnest(v_students) u;
  update app.lms_assignment set status = 'DANG_GIAO', due_at = v_due, draft_student_ids = null, version = version + 1 where id = a.id;
  return jsonb_build_object('id', a.id, 'version', a.version + 1);
end;
$$;
revoke execute on function app.lms_publish_assignment(uuid, integer) from public, anon, authenticated;
grant execute on function app.lms_publish_assignment(uuid, integer) to authenticated;


-- app.lms_list_assignments: thân chép từ migration 597, chỉ thêm khoá draft_student_ids (em đã chọn của bản nháp) để màn Sửa bản nháp dựng lại danh sách chọn.
create or replace function app.lms_list_assignments(p_class_id uuid, p_limit integer default 50, p_offset integer default 0)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  c app.class;
  v_scope text;
  v_limit integer := least(greatest(coalesce(p_limit, 50), 1), 100); -- allow-number: trần phân trang theo quy ước hiệu năng
  v_offset integer := greatest(coalesce(p_offset, 0), 0);
  v_total bigint;
  v_rows jsonb;
begin
  select * into c from app.class where id = p_class_id;
  v_scope := app.permission_scope('ATTENDANCE', 'XEM');
  -- Luật R-GV-08: lớp không tồn tại, lớp của người khác, thiếu quyền: cùng một lỗi (không lộ sự tồn tại).
  if c.id is null or v_scope is null
     or (v_scope = 'CO_SO' and c.branch_id is distinct from app.current_branch_id())
     or (v_scope = 'DUOC_PHAN_CONG' and not app.is_assigned_to_class(c.id)) then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền xem bài giao của lớp này.');
  end if;
  perform app.require_feature('HOC_TAP', c.branch_id);
  select count(*) into v_total from app.lms_assignment a where a.class_id = c.id;
  select coalesce(jsonb_agg(jsonb_build_object(
           'id', x.id, 'title', x.title, 'description', x.description, 'due_at', x.due_at, 'status', x.status, 'version', x.version,
           'audience', x.audience, 'allow_resubmit', x.allow_resubmit, 'allow_late', x.allow_late, 'session_id', x.session_id,
           'session_no', x.session_no, 'created_at', x.created_at,
           'targets', x.targets, 'submitted', x.submitted, 'graded', x.graded, 'draft_student_ids', to_jsonb(x.draft_student_ids)) order by x.created_at desc, x.id), '[]'::jsonb)
    into v_rows
    from (
      select a.*, sn.session_no,
             (select count(*) from app.lms_assignment_target t where t.assignment_id = a.id) as targets,
             (select count(*) from app.lms_submission m where m.assignment_id = a.id and m.submitted_at is not null) as submitted,
             (select count(*) from app.lms_submission m where m.assignment_id = a.id and m.graded_at is not null) as graded
        from app.lms_assignment a join app.class_session sn on sn.id = a.session_id
       where a.class_id = c.id
       order by a.created_at desc, a.id
       limit v_limit offset v_offset
    ) x;
  return jsonb_build_object('total', v_total, 'rows', v_rows);
end;
$$;
