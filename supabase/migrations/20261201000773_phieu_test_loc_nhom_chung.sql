-- Migration 773 (Code B, 01/12/2026, B-30-90 PR2, Chat duyệt 16:57): màn Phiếu Test (TS-16) lọc và nhóm đủ trường.
-- 1) Gom điều kiện lọc (trước chép giống nhau ở 4 hàm list_student_tests, student_test_board, student_test_group_counts,
--    export_student_tests, mig 039) vào MỘT hàm nội bộ app.student_test_filtered(bộ lọc, phạm vi, có lọc trạng thái không).
--    Khoá lọc cũ giữ NGUYÊN nghĩa (bài 031 vẫn chạy). Phạm vi do hàm gọi truyền vào: Xem (danh sách, Kanban, nhóm) hoặc Xuất.
-- 2) Khoá lọc mới: grade[] (khối), created_branch_id (cơ sở tạo phiếu), created_by_id (người tạo), exam_name (đúng tên đề,
--    để mở nhóm), exam_q (tên đề chứa chữ, không dấu), suggested_level[], suggested_framework[], cancel_reason[], opp_stage[],
--    opp_substage[] (Stage, Sub-stage của cơ hội gốc), created_from, created_to (ngày tạo; to là mốc loại trừ).
--    Không làm lọc khoảng Điểm, Năm sinh (Chat 16:57: bỏ).
-- 3) Trường nhóm mới của student_test_group_counts: grade, branch (cơ sở cơ hội), created_branch, room, creator, exam,
--    suggested_level, suggested_framework, cancel_reason, opp_stage, opp_substage, test_day, test_week (thứ Hai đầu tuần),
--    created_day (ngày theo giờ Việt Nam, khoá dạng YYYY-MM-DD).
-- 4) Dòng của list_student_tests thêm: created_branch_code, suggested_level_code, suggested_framework_code,
--    opportunity_stage_code, opportunity_substage_code. File xuất thêm created_branch.
-- Không bảng mới, không cột mới, không chỉ mục mới. Quyền mỗi hàm như cũ (create or replace giữ quyền đã cấp).
-- ---------------------------------------------------------------------------

-- Phiếu khớp bộ lọc trong phạm vi p_scope (TOAN_HE_THONG, CO_SO, DUOC_PHAN_CONG; null thì không trả gì).
-- p_with_status = false: bỏ khoá status (Kanban tự chia cột theo trạng thái).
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
       and (v_created_to is null or t.created_at < v_created_to);
end;
$$;

-- ---------------------------------------------------------------------------
-- Danh sách phiếu phân trang ở máy chủ (TS-16). Như mig 039, điều kiện lọc lấy từ app.student_test_filtered.
-- ---------------------------------------------------------------------------
create or replace function app.list_student_tests(
  p_filters jsonb default '{}'::jsonb, p_sort text default 'time_asc',
  p_limit integer default null, p_offset integer default 0)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_scope text := app.permission_scope('STUDENT_TEST', 'XEM');
  v_limit integer := least(greatest(coalesce(p_limit, app.get_setting_int('list_page_size_default')), 1),
                           app.get_setting_int('list_page_size_max'));
  v_offset integer := greatest(coalesce(p_offset, 0), 0);
  v_result jsonb;
begin
  if v_scope is null then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền xem danh sách phiếu kiểm tra.');
  end if;
  with f as materialized (
    select * from app.student_test_filtered(p_filters, v_scope)
  ),
  page as (
    select * from f
     order by case when p_sort = 'time_desc' then f.scheduled_at end desc,
              case when p_sort = 'created_desc' then f.created_at end desc,
              f.scheduled_at asc, f.id
     limit v_limit offset v_offset
  )
  select jsonb_build_object(
           'total', (select count(*) from f),
           'rows', coalesce(jsonb_agg(jsonb_build_object(
             'id', p.id, 'code', p.code, 'opportunity_id', p.opportunity_id, 'opportunity_code', o.code,
             'opportunity_stage_code', o.stage_code, 'opportunity_substage_code', o.substage_code,
             'student_id', p.student_id, 'student_code', s.code, 'student_name', s.full_name,
             'student_birth_year', s.birth_year, 'parent_name', pa.full_name,
             'subject_code', p.subject_code, 'grade_code', p.grade_code, 'mode_code', p.mode_code, 'level_code', p.level_code,
             'exam_name', p.exam_name, 'scheduled_at', p.scheduled_at, 'status_code', p.status_code,
             'branch_code', b.code, 'test_branch_code', tb.code, 'created_branch_code', cb.code,
             'room_id', p.room_id, 'room_name', r.name,
             'grader_id', p.grader_id, 'grader_name', app.staff_display_name(p.grader_id),
             'owner_id', p.owner_id, 'owner_name', app.staff_display_name(p.owner_id),
             'created_by_name', app.staff_display_name(p.created_by),
             'score', p.score, 'suggested_level_code', p.suggested_level_code,
             'suggested_framework_code', p.suggested_framework_code,
             'cancel_reason_code', p.cancel_reason_code, 'created_at', p.created_at)
             order by case when p_sort = 'time_desc' then p.scheduled_at end desc,
                      case when p_sort = 'created_desc' then p.created_at end desc,
                      p.scheduled_at asc, p.id), '[]'::jsonb))
    into v_result
    from page p
    join app.opportunity o on o.id = p.opportunity_id
    join app.student s on s.id = p.student_id
    join app.parent pa on pa.id = s.parent_id
    join app.branch b on b.id = p.branch_id
    join app.branch tb on tb.id = p.test_branch_id
    join app.branch cb on cb.id = p.created_branch_id
    left join app.room r on r.id = p.room_id;
  return v_result;
end;
$$;

-- ---------------------------------------------------------------------------
-- Kanban phiếu (TS-16 K2). Như mig 039 (bỏ khoá status), điều kiện lọc lấy từ app.student_test_filtered.
-- ---------------------------------------------------------------------------
create or replace function app.student_test_board(p_filters jsonb default '{}'::jsonb, p_per_column integer default null)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_scope text := app.permission_scope('STUDENT_TEST', 'XEM');
  v_day_start timestamptz := date_trunc('day', now() at time zone 'Asia/Ho_Chi_Minh') at time zone 'Asia/Ho_Chi_Minh';
  v_day_end timestamptz := (date_trunc('day', now() at time zone 'Asia/Ho_Chi_Minh') + interval '1 day') at time zone 'Asia/Ho_Chi_Minh';
  v_per integer := least(greatest(coalesce(p_per_column, app.get_setting_int('kanban_cards_per_column')), 1),
                         app.get_setting_int('list_page_size_max'));
  v_result jsonb;
begin
  if v_scope is null then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền xem phiếu kiểm tra.');
  end if;
  with f as materialized (
    select * from app.student_test_filtered(p_filters, v_scope, false)
  ),
  counts as (
    select status_code, count(*) as n,
           count(*) filter (where scheduled_at >= v_day_end) as n_upcoming,
           count(*) filter (where scheduled_at >= v_day_start and scheduled_at < v_day_end) as n_today,
           count(*) filter (where status_code = 'DRAFT' and scheduled_at < v_day_start) as n_overdue
      from f group by status_code)
  select coalesce(jsonb_agg(jsonb_build_object(
           'status_code', s.code, 'name', s.name, 'total', coalesce(c.n, 0),
           'bar', jsonb_build_object('upcoming', coalesce(c.n_upcoming, 0), 'today', coalesce(c.n_today, 0),
                                     'overdue', coalesce(c.n_overdue, 0)),
           'rows', cards.rows) order by s.sort_order),
           '[]'::jsonb)
    into v_result
    from app.catalog_item s
    left join counts c on c.status_code = s.code
    cross join lateral (
      select coalesce(jsonb_agg(jsonb_build_object(
               'id', t.id, 'code', t.code, 'student_name', st.full_name, 'parent_name', pa.full_name,
               'subject_code', t.subject_code, 'grade_code', t.grade_code, 'mode_code', t.mode_code, 'level_code', t.level_code,
               'scheduled_at', t.scheduled_at, 'test_branch_code', tb.code, 'room_name', r.name,
               'grader_id', t.grader_id, 'grader_name', app.staff_display_name(t.grader_id),
               'owner_id', t.owner_id, 'owner_name', app.staff_display_name(t.owner_id),
               'created_by', t.created_by, 'created_by_name', app.staff_display_name(t.created_by),
               'score', t.score, 'status_code', t.status_code)
               order by case when s.code in ('COMPLETED', 'CANCELLED') then t.scheduled_at end desc,
                        t.scheduled_at asc, t.id), '[]'::jsonb) as rows
        from (select * from f where f.status_code = s.code
               order by case when s.code in ('COMPLETED', 'CANCELLED') then f.scheduled_at end desc, f.scheduled_at asc, f.id
               limit v_per) t
        join app.student st on st.id = t.student_id
        join app.parent pa on pa.id = st.parent_id
        join app.branch tb on tb.id = t.test_branch_id
        left join app.room r on r.id = t.room_id
    ) cards
   where s.catalog_code = 'TEST_STATUS' and s.is_active;
  return v_result;
end;
$$;

-- ---------------------------------------------------------------------------
-- Tên hiển thị của một giá trị nhóm (Group By) của phiếu; chỗ rỗng là "Chưa có". Hàm nội bộ cho student_test_group_counts.
-- Thêm so với 039: các trường nhóm mới (xem đầu file).
-- ---------------------------------------------------------------------------
create or replace function app.student_test_group_label(p_field text, p_key text)
returns text
language sql
stable
security definer
set search_path = ''
as $$
  select case
    when coalesce(p_key, '') = '' then 'Chưa có'
    when p_field = 'status' then coalesce((select name from app.catalog_item where catalog_code = 'TEST_STATUS' and code = p_key), p_key)
    when p_field = 'subject' then coalesce((select name from app.catalog_item where catalog_code = 'SUBJECT' and code = p_key), p_key)
    when p_field = 'mode' then coalesce((select name from app.catalog_item where catalog_code = 'TEST_MODE' and code = p_key), p_key)
    when p_field = 'level' then coalesce((select name from app.catalog_item where catalog_code = 'TEST_LEVEL' and code = p_key), p_key)
    when p_field = 'grade' then coalesce((select name from app.catalog_item where catalog_code = 'GRADE' and code = p_key), p_key)
    when p_field = 'suggested_level' then coalesce((select name from app.catalog_item where catalog_code = 'LEVEL' and code = p_key), p_key)
    when p_field = 'suggested_framework' then coalesce((select name from app.catalog_item where catalog_code = 'FRAMEWORK_LEVEL' and code = p_key), p_key)
    when p_field = 'cancel_reason' then coalesce((select name from app.catalog_item where catalog_code = 'TEST_CANCEL_REASON' and code = p_key), p_key)
    when p_field = 'opp_stage' then coalesce((select code || ' ' || name from app.catalog_item where catalog_code = 'OPP_STAGE' and code = p_key), p_key)
    when p_field = 'opp_substage' then coalesce((select code || ' ' || name from app.catalog_item where catalog_code = 'OPP_SUBSTAGE' and code = p_key), p_key)
    when p_field in ('owner', 'grader', 'creator') then coalesce(app.staff_display_name(p_key::uuid), p_key)
    when p_field in ('test_branch', 'branch', 'created_branch') then coalesce((select code || ' ' || name from app.branch where id = p_key::uuid), p_key)
    when p_field = 'room' then coalesce((select name from app.room where id = p_key::uuid), p_key)
    when p_field in ('test_day', 'created_day') then to_char(p_key::date, 'DD/MM/YYYY')
    when p_field = 'test_week' then 'Tuần ' || to_char(p_key::date, 'DD/MM') || ' – ' || to_char(p_key::date + 6, 'DD/MM/YYYY') -- allow-number: tuần bảy ngày, thứ Hai tới Chủ nhật
    else p_key end;
$$;

-- ---------------------------------------------------------------------------
-- Đếm nhóm cho Group By của danh sách Phiếu (một đến hai cấp). Như mig 039, thêm các trường nhóm mới; điều kiện lọc lấy từ
-- app.student_test_filtered. Kết quả: {total, groups: [{k1, l1, k2, l2, count}]}. Chỗ rỗng là "Chưa có".
-- ---------------------------------------------------------------------------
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
           f.room_id::text as room, f.created_by::text as creator, f.exam_name as exam,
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

-- ---------------------------------------------------------------------------
-- Xuất danh sách phiếu ra file (CHUNG-18). Như mig 039 (phạm vi theo quyền Xuất, ghi nhật ký trong cùng giao dịch); điều kiện
-- lọc lấy từ app.student_test_filtered; thêm cột created_branch (cơ sở tạo phiếu).
-- ---------------------------------------------------------------------------
create or replace function app.export_student_tests(p_filters jsonb default '{}'::jsonb)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_scope text;
  v_max integer := app.get_setting_int('export_max_rows');
  v_total bigint;
  v_rows jsonb;
  v_count integer;
begin
  -- Phạm vi dòng lấy từ quyền Xuất (không phải Xem).
  v_scope := app.permission_scope('STUDENT_TEST', 'XUAT');
  if v_scope is null then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền xuất danh sách phiếu kiểm tra.');
  end if;
  with a as materialized (
    select * from app.student_test_filtered(p_filters, v_scope)
  ),
  f as (
    select a.* from a
     order by a.scheduled_at desc, a.id
     limit v_max
  )
  select (select count(*) from a),
         coalesce(jsonb_agg(jsonb_build_object(
           'code', f.code, 'opportunity', o.code, 'student_name', s.full_name, 'student_birth_year', s.birth_year,
           'parent_name', pa.full_name, 'parent_phone', pa.phone,
           'subject', su.name, 'grade', gr.name, 'mode', mo.name, 'level', le.name, 'exam_name', f.exam_name,
           'scheduled_at', f.scheduled_at, 'status', st.name,
           'branch', b.code, 'test_branch', tb.code, 'created_branch', cb.code, 'room', r.name,
           'grader', app.staff_display_name(f.grader_id), 'owner', app.staff_display_name(f.owner_id),
           'created_by', app.staff_display_name(f.created_by),
           'score', f.score, 'suggested_level', sl.name, 'suggested_framework', sf.name,
           'cancel_reason', cr.name, 'created_at', f.created_at) order by f.scheduled_at desc, f.id), '[]'::jsonb),
         count(*)::integer
    into v_total, v_rows, v_count
    from f
    join app.opportunity o on o.id = f.opportunity_id
    join app.student s on s.id = f.student_id
    join app.parent pa on pa.id = s.parent_id
    join app.branch b on b.id = f.branch_id
    join app.branch tb on tb.id = f.test_branch_id
    join app.branch cb on cb.id = f.created_branch_id
    left join app.room r on r.id = f.room_id
    left join app.catalog_item st on st.catalog_code = 'TEST_STATUS' and st.code = f.status_code
    left join app.catalog_item su on su.catalog_code = 'SUBJECT' and su.code = f.subject_code
    left join app.catalog_item gr on gr.catalog_code = 'GRADE' and gr.code = f.grade_code
    left join app.catalog_item mo on mo.catalog_code = 'TEST_MODE' and mo.code = f.mode_code
    left join app.catalog_item le on le.catalog_code = 'TEST_LEVEL' and le.code = f.level_code
    left join app.catalog_item sl on sl.catalog_code = 'LEVEL' and sl.code = f.suggested_level_code
    left join app.catalog_item sf on sf.catalog_code = 'FRAMEWORK_LEVEL' and sf.code = f.suggested_framework_code
    left join app.catalog_item cr on cr.catalog_code = 'TEST_CANCEL_REASON' and cr.code = f.cancel_reason_code;
  -- Ghi nhật ký xuất TRƯỚC khi trả dữ liệu (cùng giao dịch): lỗi ở đây thì không có file.
  perform app.log_export('STUDENT_TEST', p_filters, v_count);
  return jsonb_build_object('total', v_total, 'exported', v_count, 'truncated', v_total > v_count, 'rows', v_rows);
end;
$$;

-- Hàm lọc dùng chung là hàm nội bộ: chỉ các hàm trên (security definer) gọi, giao diện không gọi thẳng.
revoke execute on function app.student_test_filtered(jsonb, text, boolean) from public, anon, authenticated;
comment on function app.student_test_filtered(jsonb, text, boolean) is
  'Phiếu Test (TS-16): phiếu khớp bộ lọc trong phạm vi truyền vào. Dùng chung cho list_student_tests, student_test_board, student_test_group_counts, export_student_tests (mig 773).';
