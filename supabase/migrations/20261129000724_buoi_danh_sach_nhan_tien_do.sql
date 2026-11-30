-- Migration 724 (Code B, 29/11/2026, B-29-01): danh sách buổi trả nhãn + tiến độ và lọc theo nhãn ở máy chủ (BA Cổng Giáo viên bản 1 mục 2, 11).
-- (1) app.teacher_my_sessions (cổng GV): thêm tham số p_labels (mảng mã nhãn) và hai khoá mỗi dòng: labels, progress. Phải bỏ hàm cũ vì đổi chữ ký;
--     tham số mới có mặc định nên mọi lời gọi cũ (gọi theo tên) giữ nguyên. Thân hàm lấy từ migration 109, chỉ thêm lọc và hai khoá.
-- (2) app.session_list (CRM BUOI-01): p_filters.labels (mảng mã) và hai khoá mỗi dòng labels, progress (hợp đồng D-29-01). Thân hàm lấy từ migration 513.
-- (3) app.session_group_counts: cùng bộ lọc nhãn để số đếm nhóm khớp danh sách. Thân hàm lấy từ migration 513.
-- Phân trang, phạm vi quyền giữ nguyên. Nhãn chỉ tính cho trang đang hiện; khi có lọc nhãn thì tính cho các buổi đã qua lọc khác (nên kèm khoảng ngày).
-- Chỉ mục: không thêm; nhãn đọc theo session_id trên các bảng đã có chỉ mục (điểm danh, nhận xét, cờ đã xuất). EXPLAIN dán trong PR.
drop function app.teacher_my_sessions(text, date, date, integer, integer);
create or replace function app.teacher_my_sessions(p_mode text default 'NGAY', p_from date default null, p_to date default null,
                                                   p_limit integer default 50, p_offset integer default 0,
                                                   p_labels text[] default null)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_limit integer := least(greatest(coalesce(p_limit, 50), 1), 100); -- allow-number: trần phân trang theo quy ước hiệu năng
  v_offset integer := greatest(coalesce(p_offset, 0), 0);
  v_from date := coalesce(p_from, (now() at time zone 'Asia/Ho_Chi_Minh')::date);
  v_to date := coalesce(p_to, coalesce(p_from, (now() at time zone 'Asia/Ho_Chi_Minh')::date));
  v_total bigint;
  v_rows jsonb;
begin
  if app.permission_scope('ATTENDANCE', 'XEM') is null then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền xem buổi dạy.');
  end if;
  if p_mode not in ('NGAY', 'CAN_LAM') then
    perform app.raise_error('HMT_THAM_SO_SAI', 'Chế độ xem buổi không hợp lệ.');
  end if;
  with mine as (
    select s.* from app.class_session s
     where auth.uid() in (s.teacher_id, s.assistant_id)
       and s.status_code <> 'DA_THAY'
       and case p_mode
             when 'NGAY' then s.session_date between v_from and v_to and s.status_code in ('NHAP', 'DA_CHOT', 'DONE')
             else s.status_code in ('NHAP', 'DA_CHOT') and app.session_ends_at(s.id) <= now()
           end
       -- B-29-01: lọc theo nhãn (có bất kỳ nhãn nào trong mảng). Chỉ tính nhãn cho mọi dòng khi có lọc.
       and (coalesce(cardinality(p_labels), 0) = 0 or (app.session_labels(s) -> 'codes') ?| p_labels)
  ), page as (
    select m.*, app.session_labels(m::app.class_session) as lb from (select * from mine order by session_date, start_time, id limit v_limit offset v_offset) m
  )
  select (select count(*) from mine),
         coalesce(jsonb_agg(jsonb_build_object(
           'session_id', p.id, 'class_id', p.class_id, 'class_code', c.code,
           'subject_name', (select ci.name from app.catalog_item ci where ci.catalog_code = 'SUBJECT' and ci.code = c.subject_code),
           'session_no', p.session_no, 'session_date', p.session_date, 'start_time', p.start_time, 'end_time', p.end_time,
           'type_code', p.type_code, 'status_code', p.status_code,
           'room_name', (select r.name from app.room r where r.id = coalesce(p.room_id, (select sl.room_id from app.class_slot sl where sl.id = p.slot_id))),
           'level_code', c.level_code,
           'level_name', (select ci.name from app.catalog_item ci where ci.catalog_code = 'LEVEL' and ci.code = c.level_code),
           'class_type_code', c.class_type_code,
           'class_type_name', (select ci.name from app.catalog_item ci where ci.catalog_code = 'CLASS_TYPE' and ci.code = c.class_type_code),
           'session_type_name', (select ci.name from app.catalog_item ci where ci.catalog_code = 'SESSION_TYPE' and ci.code = p.type_code),
           'my_role', case when p.teacher_id = auth.uid() then 'GIAO_VIEN' else 'TRO_GIANG' end,
           'has_content', app.session_has_content(p.id),
           'deadline_at', app.session_ends_at(p.id) + make_interval(hours => app.get_setting_int('teacher_session_complete_hours', p.branch_id)::integer),
           'pending_reason', case when p.status_code = 'DONE' then null else app.session_pending_reason(p.id) end,
           -- B-29-01: nhãn và tiến độ (app.session_labels, cùng hàm với CRM).
           'labels', p.lb -> 'labels', 'progress', p.lb -> 'progress')
           order by p.session_date, p.start_time, p.id), '[]'::jsonb)
    into v_total, v_rows
    from page p join app.class c on c.id = p.class_id;
  return jsonb_build_object('total', v_total, 'rows', v_rows);
end;
$$;

create or replace function app.session_list(
  p_filters jsonb default '{}'::jsonb, p_sort text default 'time_asc', p_limit integer default null, p_offset integer default 0)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_scope text := app.session_read_scope();
  v_my_branch uuid := app.current_branch_id();
  v_limit integer := least(greatest(coalesce(p_limit, app.get_setting_int('list_page_size_default')), 1), app.get_setting_int('list_page_size_max'));
  v_offset integer := greatest(coalesce(p_offset, 0), 0);
  v_from date := nullif(p_filters ->> 'date_from', '')::date;
  v_to date := nullif(p_filters ->> 'date_to', '')::date;
  v_class uuid := nullif(p_filters ->> 'class_id', '')::uuid;
  v_teacher uuid := nullif(p_filters ->> 'teacher_id', '')::uuid;
  v_branch uuid := nullif(p_filters ->> 'branch_id', '')::uuid;
  v_status text[] := array(select jsonb_array_elements_text(coalesce(p_filters -> 'status', '[]'::jsonb)));
  v_q text := app.fold_text(nullif(btrim(coalesce(p_filters ->> 'q', '')), ''));
  v_desc boolean := p_sort = 'time_desc';
  -- E65: loại buổi (mảng mã) và «chưa có giáo viên», dùng khi mở nhóm Group By.
  v_type text[] := array(select jsonb_array_elements_text(coalesce(p_filters -> 'type_code', '[]'::jsonb)));
  v_no_teacher boolean := coalesce((p_filters ->> 'no_teacher')::boolean, false);
  -- B-29-01: lọc theo nhãn (mảng mã, có bất kỳ nhãn nào thì khớp; hợp đồng D-29-01).
  v_labels text[] := array(select jsonb_array_elements_text(coalesce(p_filters -> 'labels', '[]'::jsonb)));
  v_result jsonb;
begin
  with f as not materialized (
    select s.*
      from app.class_session s
      join app.class c on c.id = s.class_id
     where s.status_code <> 'DA_THAY'
       -- Luật phạm vi: không phải toàn hệ thống thì chỉ thấy cơ sở của mình.
       and (v_scope = 'TOAN_HE_THONG' or s.branch_id = v_my_branch)
       and (v_branch is null or s.branch_id = v_branch)
       and (v_from is null or s.session_date >= v_from)
       and (v_to is null or s.session_date <= v_to)
       and (v_class is null or s.class_id = v_class)
       and (v_teacher is null or s.teacher_id = v_teacher)
       and (cardinality(v_status) = 0 or s.status_code = any (v_status))
       and (cardinality(v_type) = 0 or s.type_code = any (v_type))
       and (not v_no_teacher or s.teacher_id is null)
       and (v_q is null or c.search_text like '%' || v_q || '%')
       and (cardinality(v_labels) = 0 or (app.session_labels(s) -> 'codes') ?| v_labels)
  ), page as (
    select * from f
     order by case when v_desc then null else f.session_date end asc, case when v_desc then null else f.start_time end asc,
              case when v_desc then f.session_date end desc, case when v_desc then f.start_time end desc, f.id
     limit v_limit offset v_offset
  )
  select jsonb_build_object(
           'total', (select count(*) from f),
           'rows', coalesce((
             select jsonb_agg(jsonb_build_object(
                      'id', p.id, 'session_date', p.session_date, 'start_time', to_char(p.start_time, 'HH24:MI'), 'end_time', to_char(p.end_time, 'HH24:MI'),
                      'class_id', c.id, 'class_code', c.code, 'subject_name', sub.name, 'branch_code', b.code, 'session_no', p.session_no,
                      'type_code', p.type_code, 'type_name', ty.name, 'teacher_name', t.display_name, 'room_name', r.name,
                      'status_code', p.status_code, 'status_name', st.name,
                      'note', case when p.status_code = 'DA_CHOT' then app.session_pending_reason(p.id)
                                 when p.status_code in ('HUY_CO_PHI', 'HUY_KHONG_PHI') then
                                   (select ci.name || coalesce(' · ' || p.cancel_note, '') from app.catalog_item ci
                                     where ci.catalog_code = 'SESSION_CANCEL_REASON' and ci.code = p.cancel_reason_code) end,
                      -- B-29-01: nhãn và tiến độ (app.session_labels, cùng hàm với cổng Giáo viên).
                      'labels', lb.v -> 'labels', 'progress', lb.v -> 'progress')
                    order by case when v_desc then null else p.session_date end asc, case when v_desc then null else p.start_time end asc,
                             case when v_desc then p.session_date end desc, case when v_desc then p.start_time end desc, p.id)
               from page p
               join app.class c on c.id = p.class_id
               join app.branch b on b.id = p.branch_id
               join app.catalog_item sub on sub.catalog_code = c.subject_catalog and sub.code = c.subject_code
               join app.catalog_item ty on ty.catalog_code = p.type_catalog and ty.code = p.type_code
               join app.catalog_item st on st.catalog_code = p.status_catalog and st.code = p.status_code
               left join app.user_account t on t.id = p.teacher_id
               left join app.room r on r.id = p.room_id
               cross join lateral (select app.session_labels(p::app.class_session) as v) lb), '[]'::jsonb))
    into v_result;
  return v_result;
end;
$$;

create or replace function app.session_group_counts(p_filters jsonb default '{}'::jsonb, p_fields text[] default array[]::text[])
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_scope text := app.session_read_scope();
  v_my_branch uuid := app.current_branch_id();
  v_from date := nullif(p_filters ->> 'date_from', '')::date;
  v_to date := nullif(p_filters ->> 'date_to', '')::date;
  v_class uuid := nullif(p_filters ->> 'class_id', '')::uuid;
  v_teacher uuid := nullif(p_filters ->> 'teacher_id', '')::uuid;
  v_branch uuid := nullif(p_filters ->> 'branch_id', '')::uuid;
  v_status text[] := array(select jsonb_array_elements_text(coalesce(p_filters -> 'status', '[]'::jsonb)));
  v_type text[] := array(select jsonb_array_elements_text(coalesce(p_filters -> 'type_code', '[]'::jsonb)));
  v_no_teacher boolean := coalesce((p_filters ->> 'no_teacher')::boolean, false);
  v_q text := app.fold_text(nullif(btrim(coalesce(p_filters ->> 'q', '')), ''));
  -- B-29-01: cùng bộ lọc nhãn với session_list.
  v_labels text[] := array(select jsonb_array_elements_text(coalesce(p_filters -> 'labels', '[]'::jsonb)));
  v_f1 text := p_fields[1];
  v_f2 text := p_fields[2]; -- allow-number: luật Group By tối đa hai cấp (K1_nhom), không phải số nghiệp vụ cấu hình
  v_result jsonb;
begin
  -- Luật Đ35: chỉ nhóm theo các trường cho phép, tối đa hai cấp, hai cấp khác nhau.
  if coalesce(cardinality(p_fields), 0) not between 1 and 2 -- allow-number: luật Group By tối đa hai cấp (K1_nhom), không phải số nghiệp vụ cấu hình
     or exists (select from unnest(p_fields) x where x not in ('date', 'class', 'branch', 'teacher', 'type', 'status'))
     or (v_f2 is not null and v_f1 = v_f2) then
    perform app.raise_error('HMT_NHOM_SAI', 'Chọn một hoặc hai trường nhóm khác nhau (ngày, lớp, cơ sở, giáo viên, loại buổi, tình trạng).');
  end if;
  with f as not materialized (
    select s.*
      from app.class_session s
      join app.class c on c.id = s.class_id
     where s.status_code <> 'DA_THAY'
       and (v_scope = 'TOAN_HE_THONG' or s.branch_id = v_my_branch)
       and (v_branch is null or s.branch_id = v_branch)
       and (v_from is null or s.session_date >= v_from)
       and (v_to is null or s.session_date <= v_to)
       and (v_class is null or s.class_id = v_class)
       and (v_teacher is null or s.teacher_id = v_teacher)
       and (cardinality(v_status) = 0 or s.status_code = any (v_status))
       and (cardinality(v_type) = 0 or s.type_code = any (v_type))
       and (not v_no_teacher or s.teacher_id is null)
       and (v_q is null or c.search_text like '%' || v_q || '%')
       and (cardinality(v_labels) = 0 or (app.session_labels(s) -> 'codes') ?| v_labels)
  ), keyed as (
    select case v_f1 when 'date' then f.session_date::text when 'class' then f.class_id::text when 'branch' then f.branch_id::text
                     when 'teacher' then f.teacher_id::text when 'type' then f.type_code when 'status' then f.status_code end as k1,
           case v_f2 when 'date' then f.session_date::text when 'class' then f.class_id::text when 'branch' then f.branch_id::text
                     when 'teacher' then f.teacher_id::text when 'type' then f.type_code when 'status' then f.status_code end as k2
      from f
  ), grouped as (select k1, k2, count(*) as n from keyed group by k1, k2)
  select jsonb_build_object(
           'total', (select coalesce(sum(n), 0) from grouped),
           'groups', coalesce(jsonb_agg(jsonb_build_object(
             'k1', coalesce(g.k1, ''), 'l1', app.session_group_label(v_f1, g.k1),
             'k2', case when v_f2 is null then null else coalesce(g.k2, '') end,
             'l2', case when v_f2 is null then null else app.session_group_label(v_f2, g.k2) end,
             'count', g.n) order by g.k1 nulls first, g.k2 nulls first), '[]'::jsonb))
    into v_result
    from grouped g;
  return v_result;
end;
$$;

revoke execute on function app.teacher_my_sessions(text, date, date, integer, integer, text[]) from public, anon, authenticated;
grant execute on function app.teacher_my_sessions(text, date, date, integer, integer, text[]) to authenticated;
