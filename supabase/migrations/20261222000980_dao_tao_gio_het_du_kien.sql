-- Migration 980 (Code D, 22/12/2026, Chat cấp số và OK 5 mục lúc 20:52): Soi UX Đào tạo DT-L4 phần máy chủ. Rủi ro CAO (đổi hàm đọc).
-- Không đổi bảng, quyền, dữ liệu. Thân hàm chép bản mới nhất, chỉ thêm đoạn ghi «980».
--   Hết giờ dự kiến MỘT cách cho mọi màn (Chat 20:52): lịch buổi thật trước (app.enrollment_expected_end, mig 712), lịch hiện có chưa đủ giờ
--   thì ước tính theo Time Table (giờ còn / giờ mỗi tuần), không có cả hai thì null (giao diện ghi «Chưa có lịch»).
--   (1) app.enrollment_record (865): hours.adjusted; expected_end_date theo cách trên (GD-02 dòng 29, 34).
--   (2) app.enrollment_list (957): gifted_hours, class_start_date, expected_end, chỉ cho dòng của trang (GD-01 dòng 40).
--   (3) app.list_expiring_enrollments (940): sắp theo Giờ còn (p_filters.sort hours_asc | hours_desc), ngày hiện ra theo cách trên
--       chỉ cho dòng của trang (GD-07 dòng 69, 72). Cờ tình trạng vẫn theo ước tính Time Table của expiring_enrollment_rows (không đổi).
--   (4) app.list_class_students (865): expected_end, below_threshold (LOP-03 dòng 25).
-- Hai hàm mới (nội bộ, gọi trong các hàm trên): app.class_timetable_end, app.enrollment_projected_end, app.class_member_projected_end.

-- app.class_timetable_end: ngày ước tính hết p_hours giờ theo Time Table đang bật của lớp (từ hôm nay). Hàm trong.
create or replace function app.class_timetable_end(p_class_id uuid, p_hours numeric)
returns date
language sql
stable
security definer
set search_path = ''
as $$
  with w as (
    select coalesce(sum(extract(epoch from (s.end_time - s.start_time)) / 3600.0 / s.repeat_weeks), 0) as weekly -- allow-number: 3600 giây một giờ
      from app.class_slot s where s.class_id = p_class_id and s.is_active
  )
  select case when p_hours > 0 and w.weekly > 0
              then (now() at time zone 'Asia/Ho_Chi_Minh')::date + ceil(p_hours / w.weekly * 7)::integer end -- allow-number: 7 ngày một tuần
    from w;
$$;
revoke all on function app.class_timetable_end(uuid, numeric) from public, anon, authenticated;

-- app.class_member_projected_end: hết giờ dự kiến của một em trong một lớp (GD-07, LOP-03), gom mọi ghi danh còn hiệu lực ở lớp.
-- Lịch buổi thật: ngày của ghi danh cuối chuỗi (lớn nhất), chỉ khi mọi ghi danh còn giờ đều tính được; không thì Time Table theo tổng giờ còn.
create or replace function app.class_member_projected_end(p_student_id uuid, p_class_id uuid)
returns date
language sql
stable
security definer
set search_path = ''
as $$
  with es as (
    select e.id, coalesce((select sum(h.hours) from app.hour_ledger h where h.enrollment_id = e.id), 0) as hours
      from app.enrollment e join app.enrollment_class ec on ec.enrollment_id = e.id and ec.end_date is null and ec.class_id = p_class_id
     where e.student_id = p_student_id and e.status_code in ('DA_XEP_LOP', 'DANG_HOC')
  ), r as (
    select es.hours, case when es.hours > 0 then app.enrollment_expected_end(es.id) end as real_end from es
  )
  select case when count(*) filter (where r.hours > 0) > 0 and count(*) filter (where r.hours > 0 and r.real_end is null) = 0
              then max(r.real_end)
              else app.class_timetable_end(p_class_id, greatest(sum(r.hours), 0)) end
    from r;
$$;
-- app.enrollment_projected_end: hết giờ dự kiến của một ghi danh (GD-01, GD-02). Lịch buổi thật trước; chưa đủ thì Time Table của lớp
-- hiện tại với tổng giờ còn của các ghi danh còn hiệu lực của em trong lớp đó (như GD-07). Hàm trong.
create or replace function app.enrollment_projected_end(p_enrollment_id uuid)
returns date
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce(app.enrollment_expected_end(p_enrollment_id),
                  (select app.class_member_projected_end(e.student_id, ec.class_id)
                     from app.enrollment e join app.enrollment_class ec on ec.enrollment_id = e.id and ec.end_date is null
                    where e.id = p_enrollment_id and e.status_code in ('DA_XEP_LOP', 'DANG_HOC')
                    order by ec.start_date desc limit 1));
$$;

revoke all on function app.class_member_projected_end(uuid, uuid) from public, anon, authenticated;
revoke all on function app.enrollment_projected_end(uuid) from public, anon, authenticated;

-- (1) app.enrollment_record (bản 865)
CREATE OR REPLACE FUNCTION app.enrollment_record(p_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_scope text := app.enrollment_read_scope();
  e app.enrollment;
begin
  select * into e from app.enrollment where id = p_id;
  if e.id is null or (v_scope = 'CO_SO' and not app.in_my_branches(e.branch_id)) then
    perform app.raise_error('HMT_KHONG_TIM_THAY', 'Không tìm thấy ghi danh.');
  end if;
  return jsonb_build_object(
    'enrollment', (select jsonb_build_object(
        'id', e.id, 'code', e.code, 'legacy_ref', e.legacy_ref, 'status_code', e.status_code, 'status_name', sn.name,
        'student_id', st.id, 'student_code', st.code, 'student_name', st.full_name,
        'parent_id', pa.id, 'parent_code', pa.code, 'parent_name', pa.full_name,
        'package_code', pk.code, 'package_name', pk.name, 'delivery_mode_code', e.delivery_mode_code, 'delivery_mode_name', dm.name,
        'order_id', e.order_id, 'order_code', so.code, 'branch_code', br.code, 'branch_name', br.name,
        'enrolled_on', (e.created_at at time zone 'Asia/Ho_Chi_Minh')::date, 'start_date', e.start_date,
        'expected_end_date', app.enrollment_projected_end(e.id), -- 980: lịch buổi thật, thiếu thì Time Table
        'package_deadline', null,
        -- GD-02 (canvas GD02_bao_luu, GD02_hoan_phi): ngày bảo lưu đang chạy và mã phiếu chi hoàn phí; chỉ đọc.
        'hold_start', (select h.start_date from app.enrollment_hold h where h.enrollment_id = e.id and h.status_code = 'DANG_BAO_LUU'
                        order by h.created_at desc limit 1),
        'hold_end', (select h.end_date from app.enrollment_hold h where h.enrollment_id = e.id and h.status_code = 'DANG_BAO_LUU'
                      order by h.created_at desc limit 1),
        'refund_voucher_code', (select pv.code from app.refund_request rr join app.payment_voucher pv on pv.refund_request_id = rr.id
                                 where rr.enrollment_id = e.id order by pv.created_at desc limit 1))
      from app.student st, app.parent pa, app.branch br
      left join app.sales_package pk on pk.id = e.package_id
      left join app.catalog_item dm on dm.catalog_code = 'STUDY_MODE' and dm.code = e.delivery_mode_code
      left join app.sales_order so on so.id = e.order_id
      left join app.catalog_item sn on sn.catalog_code = e.status_catalog and sn.code = e.status_code
      where st.id = e.student_id and pa.id = e.parent_id and br.id = e.branch_id),
    'hours', jsonb_build_object(
      'granted', (select coalesce(sum(l.hours), 0) from app.hour_ledger l where l.enrollment_id = e.id and l.entry_type in ('CAP_MUA', 'DAU_KY')),
      'gifted', (select coalesce(sum(l.hours), 0) from app.hour_ledger l where l.enrollment_id = e.id and l.entry_type = 'CAP_TANG'),
      'used', (select coalesce(-sum(l.hours), 0) from app.hour_ledger l where l.enrollment_id = e.id and l.entry_type = 'TRU_BUOI'),
      -- 980 (Soi UX GD-02 dòng 29): giờ điều chỉnh và chuyển phí, để Cấp + Tặng − Học ± Điều chỉnh = Còn lại.
      'adjusted', (select coalesce(sum(l.hours), 0) from app.hour_ledger l where l.enrollment_id = e.id and l.entry_type in ('DIEU_CHINH', 'CHUYEN_PHI')),
      'remaining', app.enrollment_hours_balance(e.id),
      -- GD-02 (canvas GD02_hoc_truoc, R-GD-12): hạn mức âm của «cho học trước» = max_sessions_ahead buổi × giờ một buổi của lớp đang học; null khi ghi danh không học trước.
      'negative_limit_sessions', case when e.pay_later_enabled then app.get_setting_int('max_sessions_ahead', e.branch_id) end,
      'negative_limit_hours', case when e.pay_later_enabled then
         (select app.get_setting_int('max_sessions_ahead', e.branch_id)
                 * max(extract(epoch from (s.end_time - s.start_time)) / 3600.0) -- allow-number: 3600 giây một giờ
            from app.enrollment_class ec join app.class_slot s on s.class_id = ec.class_id and s.is_active
           where ec.enrollment_id = e.id and ec.end_date is null) end),
    'classes', coalesce((
      select jsonb_agg(jsonb_build_object(
               'class_id', ec.class_id, 'class_code', c.code, 'start_date', ec.start_date, 'end_date', ec.end_date, 'end_reason', ec.end_reason,
               'studied_hours', (select coalesce(-sum(l.hours), 0) from app.hour_ledger l join app.class_session s on s.id = l.session_id
                                  where l.enrollment_id = e.id and l.entry_type = 'TRU_BUOI' and s.class_id = ec.class_id))
             order by ec.start_date, ec.created_at)
        from app.enrollment_class ec join app.class c on c.id = ec.class_id where ec.enrollment_id = e.id), '[]'::jsonb),
    'tickets', 0);
end;
$function$;


-- (2) app.enrollment_list (bản 957)
CREATE OR REPLACE FUNCTION app.enrollment_list(p_filters jsonb DEFAULT '{}'::jsonb, p_sort text DEFAULT 'code_desc'::text, p_limit integer DEFAULT NULL::integer, p_offset integer DEFAULT 0)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_scope text := app.enrollment_read_scope();
  v_my_branch uuid := app.current_branch_id();
  v_my_branches uuid[] := (select app.my_branch_ids());
  v_limit integer := least(greatest(coalesce(p_limit, app.get_setting_int('list_page_size_default')), 1), app.get_setting_int('list_page_size_max'));
  v_offset integer := greatest(coalesce(p_offset, 0), 0);
  v_q text := app.fold_text(nullif(btrim(coalesce(p_filters ->> 'q', '')), ''));
  v_status text[] := array(select jsonb_array_elements_text(coalesce(p_filters -> 'status', '[]'::jsonb)));
  v_branch uuid := nullif(p_filters ->> 'branch_id', '')::uuid;
  v_class uuid := nullif(p_filters ->> 'class_id', '')::uuid;
  v_student uuid := nullif(p_filters ->> 'student_id', '')::uuid;
  v_parent uuid := nullif(p_filters ->> 'parent_id', '')::uuid;
  v_order uuid := nullif(p_filters ->> 'order_id', '')::uuid;
  v_off boolean := nullif(p_filters ->> 'schedule_off', '')::boolean; -- 784: lọc «Lệch lịch» (true: chỉ đang lệch; false: không lệch)
  -- E65: hình thức học (mã danh mục STUDY_MODE; chuỗi hoặc mảng) và «chưa có lớp» cho nhóm Group By.
  v_mode text[] := case jsonb_typeof(p_filters -> 'delivery_mode_code') when 'array' then array(select jsonb_array_elements_text(p_filters -> 'delivery_mode_code'))
                        when 'string' then array[p_filters ->> 'delivery_mode_code'] else array[]::text[] end;
  v_no_class boolean := coalesce((p_filters ->> 'no_class')::boolean, false);
  v_fits uuid := nullif(p_filters ->> 'fits_class_id', '')::uuid; -- 957: chỉ ghi danh hợp với lớp này (Xếp thêm, Soi UX LOP-03)
  v_result jsonb;
begin
  -- Luật phạm vi: không phải toàn hệ thống thì chỉ thấy cơ sở của mình.
  with f as not materialized (
    select e.*, st.full_name as student_name, st.code as student_code,
           (select ec.class_id from app.enrollment_class ec where ec.enrollment_id = e.id and ec.end_date is null limit 1) as cur_class_id,
           -- 784: lý do lệch lịch của dòng xếp lớp đang mở (null: không lệch hoặc đã gỡ cờ), cờ lưu sẵn ở mig 781.
           (select ec.schedule_off_reason from app.enrollment_class ec where ec.enrollment_id = e.id and ec.end_date is null
               and ec.schedule_off_at is not null and ec.schedule_off_resolved_at is null limit 1) as off_reason
      from app.enrollment e
      join app.student st on st.id = e.student_id
     where (v_scope = 'TOAN_HE_THONG' or (cardinality(v_my_branches) = 1 and e.branch_id = v_my_branches[1] or cardinality(v_my_branches) > 1 and e.branch_id = any (v_my_branches)))
       and (v_branch is null or e.branch_id = v_branch)
       and (cardinality(v_status) = 0 or e.status_code = any (v_status))
       and (cardinality(v_mode) = 0 or e.delivery_mode_code = any (v_mode))
       and (v_student is null or e.student_id = v_student)
       and (v_parent is null or e.parent_id = v_parent)
       and (v_order is null or e.order_id = v_order)
       and (v_q is null or e.search_text like '%' || v_q || '%' or app.fold_text(st.full_name) like '%' || v_q || '%')
       -- 957: Luật R-GD-06 như hộp Xếp lớp: có gói thì đúng môn, khối của gói; không gói (nạp đầu kỳ) thì đúng môn của ghi danh.
       and (v_fits is null or app.enrollment_fits_class(e.package_id, e.subject_code, v_fits))
  ), g as not materialized (
    select f.*, coalesce((select sum(l.hours) from app.hour_ledger l where l.enrollment_id = f.id), 0)::numeric(6, 2) as remaining_hours
      from f where (v_class is null or f.cur_class_id = v_class) and (not v_no_class or f.cur_class_id is null)
         and (v_off is null or v_off = (f.off_reason is not null))
  ), page as (
    select o.* from (
      select g.*, row_number() over (
        order by case p_sort when 'code_asc' then g.code end asc, case p_sort when 'student_asc' then g.student_name end asc,
                 case p_sort when 'student_desc' then g.student_name end desc, case p_sort when 'remaining_asc' then g.remaining_hours end asc,
                 case p_sort when 'remaining_desc' then g.remaining_hours end desc, g.code desc) as ord
        from g) o
     order by o.ord limit v_limit offset v_offset
  )
  select jsonb_build_object(
           'total', (select count(*) from g),
           'rows', coalesce(jsonb_agg(jsonb_build_object(
             'id', p.id, 'code', p.code, 'student_id', p.student_id, 'student_name', p.student_name, 'student_code', p.student_code,
             'package_code', pk.code, 'package_name', pk.name, 'delivery_mode_code', p.delivery_mode_code, 'delivery_mode_name', dm.name,
             'class_id', p.cur_class_id, 'class_code', cl.code,
             'granted_hours', (select coalesce(sum(l.hours), 0) from app.hour_ledger l where l.enrollment_id = p.id and l.entry_type in ('CAP_MUA', 'CAP_TANG', 'DAU_KY')),
             'used_hours', (select coalesce(-sum(l.hours), 0) from app.hour_ledger l where l.enrollment_id = p.id and l.entry_type = 'TRU_BUOI'),
             -- 980 (Soi UX GD-01 dòng 40): giờ tặng, ngày vào lớp hiện tại, hết giờ dự kiến; chỉ tính cho dòng của trang.
             'gifted_hours', (select coalesce(sum(l.hours), 0) from app.hour_ledger l where l.enrollment_id = p.id and l.entry_type = 'CAP_TANG'),
             'class_start_date', (select ec.start_date from app.enrollment_class ec where ec.enrollment_id = p.id and ec.end_date is null order by ec.start_date desc limit 1),
             'expected_end', app.enrollment_projected_end(p.id),
             'remaining_hours', p.remaining_hours, 'status_code', p.status_code, 'status_name', sn.name,
             'schedule_off', p.off_reason is not null, 'schedule_off_reason', p.off_reason)
             order by p.ord), '[]'::jsonb))
    into v_result
    from page p
    left join app.sales_package pk on pk.id = p.package_id
    left join app.catalog_item dm on dm.catalog_code = 'STUDY_MODE' and dm.code = p.delivery_mode_code
    left join app.class cl on cl.id = p.cur_class_id
    left join app.catalog_item sn on sn.catalog_code = p.status_catalog and sn.code = p.status_code;
  return v_result;
end;
$function$;


-- (3) app.list_expiring_enrollments (bản 940)
create or replace function app.list_expiring_enrollments(p_filters jsonb default '{}'::jsonb, p_limit integer default 50, p_offset integer default 0)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_scope text := app.permission_scope('ENROLLMENT', 'XEM');
  v_limit integer := least(greatest(coalesce(p_limit, app.get_setting_int('list_page_size_default')), 1), app.get_setting_int('list_page_size_max'));
  v_offset integer := greatest(coalesce(p_offset, 0), 0);
  v_status text[] := case when jsonb_typeof(p_filters -> 'status') = 'array'
                          then array(select jsonb_array_elements_text(p_filters -> 'status')) end;
  v_class uuid := nullif(p_filters ->> 'class_id', '')::uuid;
  v_search text := nullif(btrim(coalesce(p_filters ->> 'search', '')), '');
  -- Mig 940 (UX-K02): cơ sở đang xem ở thanh trên (khoá branch_id, như các danh sách khác); lọc theo cơ sở của lớp.
  v_branch uuid := nullif(p_filters ->> 'branch_id', '')::uuid;
  v_today date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
  -- 980 (Soi UX GD-07 dòng 72): sắp theo Giờ còn (mặc định tăng dần). Không sắp theo Hết giờ dự kiến: ngày tính theo lịch buổi thật chỉ cho dòng của trang.
  v_sort text := coalesce(nullif(p_filters ->> 'sort', ''), 'hours_asc');
  v_total bigint;
  v_rows jsonb;
begin
  if v_scope is null or v_scope = 'DUOC_PHAN_CONG' then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền xem danh sách sắp hết giờ.');
  end if;
  -- Cờ theo cơ sở: người có phạm vi cơ sở bị chặn rõ ràng khi tắt; Admin (toàn hệ thống) chỉ thấy các cơ sở đã bật (điều kiện ở base).
  if v_scope <> 'TOAN_HE_THONG' then
    perform app.require_feature('SAP_HET_GIO', app.current_branch_id());
  end if;
  with t as (
    select * from app.expiring_enrollment_rows(v_class, v_scope)
  ), f as (
    select t.* from t
      join app.student st on st.id = t.student_id
      join app.class c on c.id = t.class_id
     where t.status_code is not null
       and (v_status is null or t.status_code = any (v_status))
       and (v_search is null or st.full_name ilike '%' || v_search || '%' or c.code ilike '%' || v_search || '%')
       and (v_branch is null or c.branch_id = v_branch)
  ), page as (
    select * from f
     order by case when v_sort = 'hours_desc' then hours_left end desc, hours_left, student_id
     limit v_limit offset v_offset
  )
  select (select count(*) from f),
         coalesce(jsonb_agg(jsonb_build_object(
           'student_id', p.student_id, 'student_name', st.full_name, 'class_id', p.class_id, 'class_code', c.code,
           'enrollment_codes', to_jsonb(p.enrollment_codes), 'hours_left', p.hours_left,
           -- 980 (mục 5, Chat 20:52): ngày hiện ra tính như GD-02 (lịch buổi thật, thiếu thì Time Table), chỉ cho dòng của trang;
           -- cờ tình trạng vẫn theo ước tính Time Table của expiring_enrollment_rows (tính cho mọi dòng, rẻ).
           'projected_end', app.class_member_projected_end(p.student_id, p.class_id), 'validity_date', p.validity_date, 'status_code', p.status_code,
           'upsale_id', (select u.id from app.upsale_ticket u where u.student_id = p.student_id and u.class_id = p.class_id and u.closed_at is null),
           'upsale_code', (select u.code from app.upsale_ticket u where u.student_id = p.student_id and u.class_id = p.class_id and u.closed_at is null))
           order by case when v_sort = 'hours_desc' then p.hours_left end desc, p.hours_left, p.student_id), '[]'::jsonb)
    into v_total, v_rows
    from page p join app.student st on st.id = p.student_id join app.class c on c.id = p.class_id;
  return jsonb_build_object('total', v_total, 'rows', v_rows);
end;
$$;


-- (4) app.list_class_students (bản 865)
CREATE OR REPLACE FUNCTION app.list_class_students(p_class_id uuid, p_filters jsonb DEFAULT '{}'::jsonb, p_sort text DEFAULT 'name_asc'::text, p_limit integer DEFAULT NULL::integer, p_offset integer DEFAULT 0)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_scope text := app.permission_scope('CLASS', 'XEM');
  c app.class;
  v_limit integer := least(greatest(coalesce(p_limit, app.get_setting_int('list_page_size_default')), 1), app.get_setting_int('list_page_size_max'));
  v_offset integer := greatest(coalesce(p_offset, 0), 0);
  v_q text := nullif(app.fold_text(btrim(coalesce(p_filters ->> 'search', ''))), '');
  v_state text[] := array(select jsonb_array_elements_text(coalesce(p_filters -> 'state', '[]'::jsonb)));
  v_delivery text[] := array(select jsonb_array_elements_text(coalesce(p_filters -> 'delivery', '[]'::jsonb)));
  -- C96: cơ sở phụ trách của ghi danh (canvas LOP09); dùng để mở một nhóm Group By.
  v_branch uuid := nullif(p_filters ->> 'branch_id', '')::uuid;
  v_result jsonb;
begin
  select * into c from app.class where id = p_class_id;
  -- Luật quyền (như app.get_class_record): không thấy lớp thì như không có.
  if c.id is null
     or v_scope is null
     or (v_scope = 'CO_SO' and not app.in_my_branches(c.branch_id))
     or (v_scope = 'DUOC_PHAN_CONG' and not app.is_assigned_to_class(c.id)) then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền xem lớp này hoặc lớp không tồn tại.');
  end if;
  with f as (
    select ec.id as ec_id, ec.start_date, ec.end_date, ec.end_reason,
           e.id as enrollment_id, e.code as enrollment_code, e.status_code as enrollment_status, e.branch_id as enrollment_branch_id,
           e.delivery_mode_code, st.id as student_id, st.code as student_code, st.full_name
      from app.enrollment_class ec
      join app.enrollment e on e.id = ec.enrollment_id
      join app.student st on st.id = e.student_id
     where ec.class_id = c.id
       and (v_q is null or app.fold_text(st.full_name || ' ' || st.code || ' ' || e.code) like '%' || v_q || '%')
       and (cardinality(v_state) = 0
            or ('DANG_HOC' = any (v_state) and ec.end_date is null)
            or ('DA_ROI' = any (v_state) and ec.end_date is not null))
       and (cardinality(v_delivery) = 0 or e.delivery_mode_code = any (v_delivery))
       and (v_branch is null or e.branch_id = v_branch)
  ),
  -- A-23-13 (Đ157): một em có hai ghi danh còn hiệu lực trong cùng lớp (sau chuyển lớp, mua thêm gói) chỉ hiện MỘT dòng (ghi danh cũ nhất); dòng đã rời giữ nguyên làm lịch sử.
  f1 as (
    select f.*, row_number() over (partition by f.student_id, (f.end_date is null) order by f.start_date, f.ec_id) as rn
      from f
  ),
  d as (select * from f1 where end_date is not null or rn = 1),
  h as (
    -- Giờ còn của dòng đang học = tổng giờ còn của mọi ghi danh còn hiệu lực của em trong lớp này.
    select d.*, case when d.end_date is null
                     then (select sum(app.enrollment_hours_balance(x.enrollment_id)) from f x where x.student_id = d.student_id and x.end_date is null)
                     else app.enrollment_hours_balance(d.enrollment_id) end as hours_left
      from d
  ),
  page as (
    select h.* from h
     order by case when p_sort = 'start_desc' then h.start_date end desc,
              case when p_sort = 'hours_asc' then h.hours_left end asc,
              h.full_name, h.ec_id
     limit v_limit offset v_offset
  )
  select jsonb_build_object(
           'total', (select count(*) from d),
           'rows', coalesce(jsonb_agg(jsonb_build_object(
             'id', p.ec_id, 'student_id', p.student_id, 'student_code', p.student_code, 'full_name', p.full_name,
             'enrollment_id', p.enrollment_id, 'enrollment_code', p.enrollment_code, 'enrollment_status', p.enrollment_status,
             'branch_code', (select b.code from app.branch b where b.id = p.enrollment_branch_id),
             'delivery_mode_code', p.delivery_mode_code,
             'start_date', p.start_date, 'end_date', p.end_date, 'end_reason', p.end_reason,
             'hours_left', p.hours_left,
             -- 980 (Soi UX LOP-03 dòng 25): hết giờ dự kiến (như GD-07) và cờ giờ còn ≤ ngưỡng upsale của cơ sở lớp; chỉ dòng đang học của trang.
             'expected_end', case when p.end_date is null then app.class_member_projected_end(p.student_id, c.id) end,
             'below_threshold', p.end_date is null and p.hours_left <= app.get_setting_numeric('upsale_hours_left_threshold', c.branch_id))
             order by case when p_sort = 'start_desc' then p.start_date end desc,
                      case when p_sort = 'hours_asc' then p.hours_left end asc,
                      p.full_name, p.ec_id), '[]'::jsonb))
    into v_result
    from page p;
  return v_result;
end;
$function$;

