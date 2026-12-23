-- Migration 774 (Code B, 01/12/2026, B-30-90 PR4, Chat 19:00 (2), số 774 Chat cấp): Phiếu Test (TS-16) mở nhóm «Chưa có» đúng.
-- Trước: nhóm có giá trị rỗng (phòng, đề, trình độ/phân loại đề xuất, lý do huỷ, Sub-stage cơ hội, giáo viên chấm, người tạo) mở ra
-- gửi bộ lọc rỗng nên hiện MỌI phiếu, lệch số đếm nhóm. Nay app.student_test_filtered (mig 773) nhận thêm khoá «để trống», MỖI
-- TRƯỜNG MỘT KHOÁ (để nhóm hai cấp ghép {...cấp 1, ...cấp 2} không ghi đè nhau):
--   grader_empty, room_empty, creator_empty, exam_empty (null hoặc chuỗi rỗng), suggested_level_empty, suggested_framework_empty,
--   cancel_reason_empty, opp_substage_empty (Sub-stage của cơ hội gốc trống). Giá trị true thì chỉ lấy phiếu để trống trường đó.
-- student_test_group_counts: nhóm «Đề test» gộp tên đề rỗng và null vào một nhóm «Chưa có» (khớp exam_empty).
-- Thân hai hàm chép nguyên mig 773, chỉ thêm các dòng trên. Không bảng, cột, chỉ mục mới; không đổi chữ ký; quyền giữ nguyên.
-- ---------------------------------------------------------------------------

create or replace function app.student_test_filtered(p_filters jsonb, p_scope text, p_with_status boolean default true)
returns setof app.student_test
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_my_branch uuid := app.current_branch_id();
  v_me uuid := auth.uid();
  v_q text := app.fold_text(nullif(btrim(coalesce(p_filters ->> 'q', '')), ''));
  v_status text[] := array(select jsonb_array_elements_text(p_filters -> 'status'));
  v_subject text[] := array(select jsonb_array_elements_text(p_filters -> 'subject'));
  v_mode text[] := array(select jsonb_array_elements_text(p_filters -> 'mode'));
  v_level text[] := array(select jsonb_array_elements_text(p_filters -> 'level'));
  v_branch uuid := nullif(p_filters ->> 'branch_id', '')::uuid;
  v_test_branch uuid := nullif(p_filters ->> 'test_branch_id', '')::uuid;
  v_room uuid := nullif(p_filters ->> 'room_id', '')::uuid;
  v_owner uuid := nullif(p_filters ->> 'owner_id', '')::uuid;
  v_grader uuid := nullif(p_filters ->> 'grader_id', '')::uuid;
  v_mine boolean := coalesce((p_filters ->> 'mine')::boolean, false);
  v_created_by_me boolean := coalesce((p_filters ->> 'created_by_me')::boolean, false);
  v_grader_mine boolean := coalesce((p_filters ->> 'grader_mine')::boolean, false);
  v_mine_roles text[] := array(select jsonb_array_elements_text(p_filters -> 'mine_roles'));
  v_when text[] := array(select jsonb_array_elements_text(p_filters -> 'when'));
  v_opp uuid := nullif(p_filters ->> 'opportunity_id', '')::uuid;
  v_student uuid := nullif(p_filters ->> 'student_id', '')::uuid;
  v_from timestamptz := nullif(p_filters ->> 'from', '')::timestamptz;
  v_to timestamptz := nullif(p_filters ->> 'to', '')::timestamptz;
  v_late timestamptz := nullif(p_filters ->> 'late_before', '')::timestamptz;
  -- Khoá mới (mig 773).
  v_grade text[] := array(select jsonb_array_elements_text(p_filters -> 'grade'));
  v_created_branch uuid := nullif(p_filters ->> 'created_branch_id', '')::uuid;
  v_created_by uuid := nullif(p_filters ->> 'created_by_id', '')::uuid;
  v_exam_name text := nullif(p_filters ->> 'exam_name', '');
  v_exam_q text := app.fold_text(nullif(btrim(coalesce(p_filters ->> 'exam_q', '')), ''));
  v_suggested_level text[] := array(select jsonb_array_elements_text(p_filters -> 'suggested_level'));
  v_suggested_framework text[] := array(select jsonb_array_elements_text(p_filters -> 'suggested_framework'));
  v_cancel_reason text[] := array(select jsonb_array_elements_text(p_filters -> 'cancel_reason'));
  v_opp_stage text[] := array(select jsonb_array_elements_text(p_filters -> 'opp_stage'));
  v_opp_substage text[] := array(select jsonb_array_elements_text(p_filters -> 'opp_substage'));
  v_created_from timestamptz := nullif(p_filters ->> 'created_from', '')::timestamptz;
  v_created_to timestamptz := nullif(p_filters ->> 'created_to', '')::timestamptz;
  -- Khoá «để trống» (mig 774): mở nhóm «Chưa có». Mỗi trường một khoá riêng để nhóm hai cấp ghép được.
  v_grader_empty boolean := coalesce((p_filters ->> 'grader_empty')::boolean, false);
  v_room_empty boolean := coalesce((p_filters ->> 'room_empty')::boolean, false);
  v_creator_empty boolean := coalesce((p_filters ->> 'creator_empty')::boolean, false);
  v_exam_empty boolean := coalesce((p_filters ->> 'exam_empty')::boolean, false);
  v_suggested_level_empty boolean := coalesce((p_filters ->> 'suggested_level_empty')::boolean, false);
  v_suggested_framework_empty boolean := coalesce((p_filters ->> 'suggested_framework_empty')::boolean, false);
  v_cancel_reason_empty boolean := coalesce((p_filters ->> 'cancel_reason_empty')::boolean, false);
  v_opp_substage_empty boolean := coalesce((p_filters ->> 'opp_substage_empty')::boolean, false);
  v_day_start timestamptz := date_trunc('day', now() at time zone 'Asia/Ho_Chi_Minh') at time zone 'Asia/Ho_Chi_Minh';
  v_day_end timestamptz := (date_trunc('day', now() at time zone 'Asia/Ho_Chi_Minh') + interval '1 day') at time zone 'Asia/Ho_Chi_Minh';
begin
  if p_scope is null then
    return;
  end if;
  return query
    select t.*
      from app.student_test t
     where (p_scope = 'TOAN_HE_THONG'
            or (p_scope = 'CO_SO' and t.branch_id = v_my_branch)
            or (p_scope = 'DUOC_PHAN_CONG' and (t.grader_id = v_me or t.owner_id = v_me)))
       and (v_q is null or t.search_text like '%' || v_q || '%')
       and (not p_with_status or cardinality(v_status) = 0 or t.status_code = any (v_status))
       and (cardinality(v_subject) = 0 or t.subject_code = any (v_subject))
       and (cardinality(v_mode) = 0 or t.mode_code = any (v_mode))
       and (cardinality(v_level) = 0 or t.level_code = any (v_level))
       and (v_branch is null or t.branch_id = v_branch)
       and (v_test_branch is null or t.test_branch_id = v_test_branch)
       and (v_room is null or t.room_id = v_room)
       and (v_owner is null or t.owner_id = v_owner)
       and (v_grader is null or t.grader_id = v_grader)
       and (not v_mine or t.owner_id = v_me)
       and (not v_created_by_me or t.created_by = v_me)
       and (not v_grader_mine or t.grader_id = v_me)
       and (cardinality(v_mine_roles) = 0
        or ('OWNER' = any (v_mine_roles) and t.owner_id = v_me)
        or ('CREATOR' = any (v_mine_roles) and t.created_by = v_me)
        or ('GRADER' = any (v_mine_roles) and t.grader_id = v_me))
       and (cardinality(v_when) = 0
        or ('OVERDUE' = any (v_when) and t.status_code = 'DRAFT' and t.scheduled_at < v_day_start)
        or ('TODAY' = any (v_when) and t.scheduled_at >= v_day_start and t.scheduled_at < v_day_end)
        or ('UPCOMING' = any (v_when) and t.scheduled_at >= v_day_end))
       and (v_opp is null or t.opportunity_id = v_opp)
       and (v_student is null or t.student_id = v_student)
       and (v_from is null or t.scheduled_at >= v_from)
       and (v_to is null or t.scheduled_at < v_to)
       and (v_late is null or (t.status_code = 'DRAFT' and t.scheduled_at < v_late))
       and (cardinality(v_grade) = 0 or t.grade_code = any (v_grade))
       and (v_created_branch is null or t.created_branch_id = v_created_branch)
       and (v_created_by is null or t.created_by = v_created_by)
       and (v_exam_name is null or t.exam_name = v_exam_name)
       and (v_exam_q is null or app.fold_text(coalesce(t.exam_name, '')) like '%' || v_exam_q || '%')
       and (cardinality(v_suggested_level) = 0 or t.suggested_level_code = any (v_suggested_level))
       and (cardinality(v_suggested_framework) = 0 or t.suggested_framework_code = any (v_suggested_framework))
       and (cardinality(v_cancel_reason) = 0 or t.cancel_reason_code = any (v_cancel_reason))
       and ((cardinality(v_opp_stage) = 0 and cardinality(v_opp_substage) = 0)
        or exists (select from app.opportunity o
                    where o.id = t.opportunity_id
                      and (cardinality(v_opp_stage) = 0 or o.stage_code = any (v_opp_stage))
                      and (cardinality(v_opp_substage) = 0 or o.substage_code = any (v_opp_substage))))
       and (v_created_from is null or t.created_at >= v_created_from)
       and (v_created_to is null or t.created_at < v_created_to)
       and (not v_grader_empty or t.grader_id is null)
       and (not v_room_empty or t.room_id is null)
       and (not v_creator_empty or t.created_by is null)
       and (not v_exam_empty or coalesce(t.exam_name, '') = '')
       and (not v_suggested_level_empty or t.suggested_level_code is null)
       and (not v_suggested_framework_empty or t.suggested_framework_code is null)
       and (not v_cancel_reason_empty or t.cancel_reason_code is null)
       and (not v_opp_substage_empty
        or exists (select from app.opportunity o where o.id = t.opportunity_id and o.substage_code is null));
end;
$$;

create or replace function app.student_test_group_counts(p_filters jsonb default '{}'::jsonb, p_fields text[] default array[]::text[])
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_scope text := app.permission_scope('STUDENT_TEST', 'XEM');
  v_allowed text[] := array['status', 'subject', 'mode', 'level', 'owner', 'grader', 'test_branch',
                            'grade', 'branch', 'created_branch', 'room', 'creator', 'exam', 'suggested_level',
                            'suggested_framework', 'cancel_reason', 'opp_stage', 'opp_substage',
                            'test_day', 'test_week', 'created_day'];
  v_f1 text := p_fields[1];
  v_f2 text := p_fields[2]; -- allow-number: luật Group By tối đa hai cấp (K1_nhom), không phải số nghiệp vụ cấu hình
  v_result jsonb;
begin
  if v_scope is null then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền xem danh sách phiếu kiểm tra.');
  end if;
  -- Luật: chỉ nhóm theo các trường cho phép, tối đa hai cấp, hai cấp khác nhau (Group By K1_nhom).
  if coalesce(cardinality(p_fields), 0) not between 1 and 2 -- allow-number: luật Group By tối đa hai cấp (K1_nhom), không phải số nghiệp vụ cấu hình
     or exists (select from unnest(p_fields) x where x <> all (v_allowed))
     or (v_f2 is not null and v_f1 = v_f2) then
    perform app.raise_error('HMT_NHOM_SAI', 'Chọn một hoặc hai trường nhóm khác nhau trong danh sách trường nhóm của Phiếu Test.');
  end if;
  with f as materialized (
    select * from app.student_test_filtered(p_filters, v_scope)
  ),
  v as (
    select f.status_code as status, f.subject_code as subject, f.mode_code as mode, f.level_code as level,
           f.owner_id::text as owner, f.grader_id::text as grader, f.test_branch_id::text as test_branch,
           f.grade_code as grade, f.branch_id::text as branch, f.created_branch_id::text as created_branch,
           f.room_id::text as room, f.created_by::text as creator, nullif(f.exam_name, '') as exam,
           f.suggested_level_code as suggested_level, f.suggested_framework_code as suggested_framework,
           f.cancel_reason_code as cancel_reason, o.stage_code as opp_stage, o.substage_code as opp_substage,
           to_char((f.scheduled_at at time zone 'Asia/Ho_Chi_Minh')::date, 'YYYY-MM-DD') as test_day,
           to_char(date_trunc('week', f.scheduled_at at time zone 'Asia/Ho_Chi_Minh')::date, 'YYYY-MM-DD') as test_week,
           to_char((f.created_at at time zone 'Asia/Ho_Chi_Minh')::date, 'YYYY-MM-DD') as created_day
      from f
      join app.opportunity o on o.id = f.opportunity_id
  ),
  keyed as (
    select to_jsonb(v) ->> v_f1 as k1,
           case when v_f2 is null then null else to_jsonb(v) ->> v_f2 end as k2
      from v
  ),
  grouped as (select k1, k2, count(*) as n from keyed group by k1, k2)
  select jsonb_build_object(
           'total', (select coalesce(sum(n), 0) from grouped),
           'groups', coalesce(jsonb_agg(jsonb_build_object(
             'k1', coalesce(g.k1, ''), 'l1', app.student_test_group_label(v_f1, g.k1),
             'k2', case when v_f2 is null then null else coalesce(g.k2, '') end,
             'l2', case when v_f2 is null then null else app.student_test_group_label(v_f2, g.k2) end,
             'count', g.n) order by g.k1 nulls first, g.k2 nulls first), '[]'::jsonb))
    into v_result
    from grouped g;
  return v_result;
end;
$$;
