-- Mig 899 (Code A, đợt 7, Chat giao 13:43 và cấp số 13:52 ngày 19/12/2026): Phiếu Test (TS-16) nhóm «Ngày test», «Ngày tạo» có mức gom
-- Ngày, Tuần, Tháng, Quý, Năm như Lead và Cơ hội (Ra soát nghiệm thu V1, lệch L3).
--  1. app.student_test_group_counts thêm tham số p_date_levels (có mặc định: lời gọi hai tham số của giao diện cũ vẫn chạy) và hai
--     trường nhóm test_at, created_at; gom bằng hàm chung của mig 893 (group_key_values, group_label).
--  2. Ba trường cũ test_day, test_week, created_day giữ nguyên: bản giao diện đang mở lúc cập nhật vẫn nhóm được.
-- Phạm vi quyền, bộ lọc (student_test_filtered) và các trường nhóm khác giữ nguyên bản mig 890. Không đổi bảng, không thêm chỉ mục:
-- hàm đã quét đúng tập phiếu theo bộ lọc, gom thêm mức không thêm lần đọc nào.

-- Đổi số tham số nên phải bỏ bản cũ (giữ cả hai bản thì lời gọi hai tham số bị mơ hồ), rồi cấp lại quyền gọi như trước.
drop function app.student_test_group_counts(jsonb, text[]);

-- Đếm phiếu test theo nhóm (Group By) cho màn Phiếu Test.
-- Ai gọi: người có STUDENT_TEST · XEM. Vào: bộ lọc của danh sách, các trường nhóm theo thứ tự cấp, mức gom của trường ngày
-- (ví dụ {"test_at": "quy"}). Ra: jsonb {total, groups, tree}. Luật: R-CRM-07, Group By nhiều cấp (docs/nghiep-vu/group-by-nhieu-cap.md).
create function app.student_test_group_counts(
  p_filters jsonb default '{}'::jsonb, p_fields text[] default array[]::text[], p_date_levels jsonb default '{}'::jsonb)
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
                            'test_day', 'test_week', 'created_day', 'test_at', 'created_at'];
  v_result jsonb;
begin
  if v_scope is null then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền xem danh sách phiếu kiểm tra.');
  end if;
  -- Luật Group By nhiều cấp (mig 890): số cấp tối đa lấy từ tham số list_group_by_max_levels; cấm nhóm theo tên, SĐT.
  -- Luật mức gom (mig 893): Ngày test, Ngày tạo gom theo ngày, tuần, tháng, quý, năm; thiếu mức thì tháng.
  perform app.assert_group_by_fields(p_fields, v_allowed, array['test_at', 'created_at'], p_date_levels);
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
           to_char((f.created_at at time zone 'Asia/Ho_Chi_Minh')::date, 'YYYY-MM-DD') as created_day,
           f.scheduled_at as test_at, f.created_at as created_at
      from f
      join app.opportunity o on o.id = f.opportunity_id
  ),
  grouped as (
    select app.group_key_values(to_jsonb(v), p_fields, p_date_levels) as ks, count(*) as n from v group by 1
  )
  select app.group_counts_result('STUDENT_TEST', p_fields, p_date_levels,
           coalesce(jsonb_agg(jsonb_build_object('ks', to_jsonb(g.ks), 'n', g.n)), '[]'::jsonb))
    into v_result
    from grouped g;
  return v_result;
end;
$$;

revoke execute on function app.student_test_group_counts(jsonb, text[], jsonb) from public, anon;
grant execute on function app.student_test_group_counts(jsonb, text[], jsonb) to authenticated;
