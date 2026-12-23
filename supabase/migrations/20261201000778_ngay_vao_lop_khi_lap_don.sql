-- Migration 778 (Code D, 01/12/2026, thẻ D1, Chat duyệt và cấp số 23:05): chọn lớp và ngày vào lớp ngay khi lập, sửa dòng đơn.
-- (1) Hai đường ghi dòng đơn kèm lớp (app.create_order_from_opportunity qua app.order_write_priced_lines; app.edit_order «add» qua
--     app.order_add_priced_line) kiểm ngày vào lớp như app.set_order_line_class: lớp đã có buổi thì phải là một buổi sắp tới, chưa có
--     buổi thì đúng thứ có lịch và không trước ngày khai giảng (app.assert_enrol_start_date). Trước đây chỉ kiểm có ngày.
--     Thân hai hàm chép từ migration 676, mỗi hàm thêm đúng một lệnh gọi kiểm.
-- (2) app.enrollment_matching_classes: «upcoming» trả đủ buổi trong một tháng tới (vẫn ít nhất 8 buổi sắp tới như cũ) để lịch chọn
--     ngày đủ dùng. Thân chép từ migration 591, chỉ đổi phần «upcoming». Chữ ký và quyền không đổi.
-- Luật: R-GD-06, R-GD-08.

create or replace function app.order_write_priced_lines(p_order_id uuid, p_opportunity_id uuid, p_branch_id uuid, p_lines jsonb, p_on date)
returns bigint
language plpgsql
security definer
set search_path = ''
as $$
declare
  e jsonb;
  d jsonb;
  r jsonb;
  v_n integer := 0;
  v_total bigint := 0;
  v_line_id uuid;
  v_class uuid;
  v_start date;
begin
  delete from app.sales_order_line_discount where line_id in (select id from app.sales_order_line where order_id = p_order_id);
  delete from app.sales_order_line where order_id = p_order_id;
  for e in select * from jsonb_array_elements(coalesce(p_lines, '[]'::jsonb)) loop
    v_n := v_n + 1;
    -- Luật Đ83: học sinh chọn trong danh sách em của cơ hội.
    perform app.validate_line_student(v_n, p_opportunity_id, nullif(e ->> 'prospect_student_id', '')::uuid);
    v_class := nullif(e ->> 'class_id', '')::uuid;
    v_start := nullif(e ->> 'enrol_start_date', '')::date;
    if v_class is not null and v_start is null then
      perform app.raise_error('HMT_THIEU_NGAY_VAO_LOP', format('Dòng %s: chọn lớp thì cần ngày vào lớp.', v_n));
    end if;
    r := app.price_line(v_n, coalesce(nullif(e ->> 'kind', ''), 'ENROL'), nullif(e ->> 'package_id', '')::uuid,
                        e ->> 'delivery_mode_code', nullif(e ->> 'quantity', '')::numeric, e -> 'discounts',
                        nullif(e ->> 'gift_policy_id', '')::uuid, p_branch_id, p_on);
    perform app.check_order_line_class(v_n, v_class, (r ->> 'package_id')::uuid, p_branch_id);
    -- Luật R-GD-06: có lớp thì ngày vào lớp phải là ngày học được của lớp đó.
    if v_class is not null then
      perform app.assert_enrol_start_date(v_class, v_start, format('Dòng %s', v_n));
    end if;
    insert into app.sales_order_line (
      order_id, line_no, line_kind, prospect_student_id, package_id, package_code, package_name, package_type_code,
      delivery_mode_code, unit_code, quantity, gifted_quantity, unit_price, gross_amount, discount_percent, gift_percent,
      discount_amount, line_total, over_cap, needs_acknowledgement, gift_policy_id, class_id, enrol_start_date, grade_code, is_gift_line, list_unit_price)
    values (
      p_order_id, v_n, coalesce(nullif(e ->> 'kind', ''), 'ENROL'), (e ->> 'prospect_student_id')::uuid,
      (r ->> 'package_id')::uuid, r ->> 'package_code', r ->> 'package_name', r ->> 'package_type_code',
      r ->> 'delivery_mode_code', r ->> 'unit_code', (r ->> 'quantity')::numeric, (r ->> 'gifted_quantity')::numeric,
      (r ->> 'unit_price')::bigint, (r ->> 'gross_amount')::bigint, (r ->> 'discount_percent')::numeric,
      (r ->> 'gift_percent')::numeric, (r ->> 'discount_amount')::bigint, (r ->> 'line_total')::bigint,
      (r ->> 'over_cap')::boolean, (r ->> 'needs_acknowledgement')::boolean, nullif(r ->> 'gift_policy_id', '')::uuid,
      v_class, v_start, e ->> 'grade_code',
      (r ->> 'is_gift_line')::boolean, (r ->> 'list_unit_price')::bigint)
    returning id into v_line_id;
    for d in select * from jsonb_array_elements(r -> 'discounts') loop
      insert into app.sales_order_line_discount (line_id, policy_id, policy_code, policy_name, kind, applied_value, requires_approval)
      values (v_line_id, (d ->> 'policy_id')::uuid, d ->> 'policy_code', d ->> 'policy_name', d ->> 'kind',
              (d ->> 'applied_value')::numeric, (d ->> 'requires_approval')::boolean);
    end loop;
    v_total := v_total + (r ->> 'line_total')::bigint;
  end loop;
  return v_total;
end;
$$;

create or replace function app.order_add_priced_line(p_order_id uuid, p_opportunity_id uuid, p_branch_id uuid, p_spec jsonb, p_on date)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  d jsonb;
  r jsonb;
  v_n integer;
  v_line_id uuid;
  v_class uuid;
  v_start date;
begin
  select coalesce(max(line_no), 0) + 1 into v_n from app.sales_order_line where order_id = p_order_id;
  -- Luật Đ83: học sinh chọn trong danh sách em của cơ hội.
  perform app.validate_line_student(v_n, p_opportunity_id, nullif(p_spec ->> 'prospect_student_id', '')::uuid);
  v_class := nullif(p_spec ->> 'class_id', '')::uuid;
  v_start := nullif(p_spec ->> 'enrol_start_date', '')::date;
  if v_class is not null and v_start is null then
    perform app.raise_error('HMT_THIEU_NGAY_VAO_LOP', format('Dòng %s: chọn lớp thì cần ngày vào lớp.', v_n));
  end if;
  r := app.price_line(v_n, coalesce(nullif(p_spec ->> 'kind', ''), 'ENROL'), nullif(p_spec ->> 'package_id', '')::uuid,
                      p_spec ->> 'delivery_mode_code', nullif(p_spec ->> 'quantity', '')::numeric, p_spec -> 'discounts',
                      nullif(p_spec ->> 'gift_policy_id', '')::uuid, p_branch_id, p_on);
  perform app.check_order_line_class(v_n, v_class, (r ->> 'package_id')::uuid, p_branch_id);
  -- Luật R-GD-06: có lớp thì ngày vào lớp phải là ngày học được của lớp đó.
  if v_class is not null then
    perform app.assert_enrol_start_date(v_class, v_start, format('Dòng %s', v_n));
  end if;
  insert into app.sales_order_line (
    order_id, line_no, line_kind, prospect_student_id, package_id, package_code, package_name, package_type_code,
    delivery_mode_code, unit_code, quantity, gifted_quantity, unit_price, gross_amount, discount_percent, gift_percent,
    discount_amount, line_total, over_cap, needs_acknowledgement, gift_policy_id, class_id, enrol_start_date, grade_code, is_gift_line, list_unit_price)
  values (
    p_order_id, v_n, coalesce(nullif(p_spec ->> 'kind', ''), 'ENROL'), (p_spec ->> 'prospect_student_id')::uuid,
    (r ->> 'package_id')::uuid, r ->> 'package_code', r ->> 'package_name', r ->> 'package_type_code',
    r ->> 'delivery_mode_code', r ->> 'unit_code', (r ->> 'quantity')::numeric, (r ->> 'gifted_quantity')::numeric,
    (r ->> 'unit_price')::bigint, (r ->> 'gross_amount')::bigint, (r ->> 'discount_percent')::numeric,
    (r ->> 'gift_percent')::numeric, (r ->> 'discount_amount')::bigint, (r ->> 'line_total')::bigint,
    (r ->> 'over_cap')::boolean, (r ->> 'needs_acknowledgement')::boolean, nullif(r ->> 'gift_policy_id', '')::uuid,
    v_class, v_start, p_spec ->> 'grade_code',
      (r ->> 'is_gift_line')::boolean, (r ->> 'list_unit_price')::bigint)
  returning id into v_line_id;
  for d in select * from jsonb_array_elements(r -> 'discounts') loop
    insert into app.sales_order_line_discount (line_id, policy_id, policy_code, policy_name, kind, applied_value, requires_approval)
    values (v_line_id, (d ->> 'policy_id')::uuid, d ->> 'policy_code', d ->> 'policy_name', d ->> 'kind',
            (d ->> 'applied_value')::numeric, (d ->> 'requires_approval')::boolean);
  end loop;
  return jsonb_build_object('line_no', v_n, 'package_code', r ->> 'package_code', 'line_total', (r ->> 'line_total')::bigint,
                            'quantity', (r ->> 'quantity')::numeric, 'discount_percent', (r ->> 'discount_percent')::numeric,
                            'gifted_quantity', (r ->> 'gifted_quantity')::numeric, 'over_cap', (r ->> 'over_cap')::boolean);
end;
$$;

create or replace function app.enrollment_matching_classes(p_package_id uuid, p_branch_id uuid default null, p_student_id uuid default null)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_scope text;
  v_branch uuid;
  v_today date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
  p app.sales_package;
  v_result jsonb;
begin
  v_scope := coalesce(app.permission_scope('ENROLLMENT', 'SUA'), app.permission_scope('SALES_ORDER', 'SUA'));
  if v_scope is null or v_scope not in ('TOAN_HE_THONG', 'CO_SO') then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền chọn lớp.');
  end if;
  v_branch := case when v_scope = 'TOAN_HE_THONG' then coalesce(p_branch_id, app.current_branch_id()) else app.current_branch_id() end;
  select * into p from app.sales_package where id = p_package_id;
  if p.id is null then
    perform app.raise_error('HMT_KHONG_TIM_THAY', 'Không tìm thấy gói.');
  end if;

  select coalesce(jsonb_agg(x.j order by x.code), '[]'::jsonb) into v_result
    from (
      select c.code,
             jsonb_build_object(
               'id', c.id, 'code', c.code, 'subject_name', sub.name, 'class_type_name', ct.name, 'level_name', lv.name, 'grade_code', c.grade_code,
               'group_id', c.group_id, 'group_name', g.display_name, 'delivery_mode_code', c.delivery_mode_code,
               'schedule_text', (select string_agg(format('%s %s–%s', app.weekday_label(s.weekday::integer), to_char(s.start_time, 'HH24:MI'), to_char(s.end_time, 'HH24:MI')),
                                                         '; ' order by s.weekday, s.start_time)
                                   from app.class_slot s where s.class_id = c.id and s.is_active),
               'teacher_name', (select ua.display_name from app.class_slot s join app.user_account ua on ua.id = s.teacher_id
                                 where s.class_id = c.id and s.is_active order by s.weekday, s.start_time limit 1),
               'seats_left', app.class_seats_left(c.id),
               'has_sessions', exists (select from app.class_session x where x.class_id = c.id and x.status_code in ('NHAP', 'DA_CHOT', 'DONE')),
               'class_start_date', c.start_date,
               'weekdays', coalesce((select jsonb_agg(distinct s.weekday) from app.class_slot s where s.class_id = c.id and s.is_active), '[]'::jsonb),
               'upcoming', coalesce((select jsonb_agg(jsonb_build_object('date', u.session_date, 'session_no', u.session_no) order by u.session_date, u.start_time)
                                       from (select x.session_date, x.session_no, x.start_time,
                                                    row_number() over (order by x.session_date, x.start_time) as rn
                                               from app.class_session x where x.class_id = c.id and x.status_code in ('NHAP', 'DA_CHOT')
                                                and x.session_date >= v_today) u
                                      where u.rn <= 8 -- allow-number: ít nhất số buổi gợi ý như trước
                                         or u.session_date <= (v_today + interval '1 month')::date), '[]'::jsonb), -- allow-number: lịch chọn ngày vào lớp phủ một tháng
               'clash_sessions', case when p_student_id is null then 0 else (
                 select count(*) from app.enrollment e
                   join app.enrollment_class ec on ec.enrollment_id = e.id and ec.end_date is null and ec.class_id <> c.id
                   join app.class_session b on b.class_id = ec.class_id and b.status_code in ('NHAP', 'DA_CHOT')
                   join app.class_session a on a.class_id = c.id and a.status_code in ('NHAP', 'DA_CHOT') and a.session_date = b.session_date
                        and b.start_time < a.end_time and a.start_time < b.end_time
                  where e.student_id = p_student_id and e.status_code in ('DA_XEP_LOP', 'DANG_HOC') and a.session_date >= v_today) end
               ,
               -- GD-03 (canvas GD03_trung_gio): buổi trùng đầu tiên (ngày, giờ, lớp em đang học) để hiện câu «Trùng buổi …».
               'clash_first', case when p_student_id is null then null else (
                 select jsonb_build_object('date', a.session_date, 'start_time', a.start_time, 'end_time', a.end_time, 'class_code', bc.code)
                   from app.enrollment e
                   join app.enrollment_class ec on ec.enrollment_id = e.id and ec.end_date is null and ec.class_id <> c.id
                   join app.class bc on bc.id = ec.class_id
                   join app.class_session b on b.class_id = ec.class_id and b.status_code in ('NHAP', 'DA_CHOT')
                   join app.class_session a on a.class_id = c.id and a.status_code in ('NHAP', 'DA_CHOT') and a.session_date = b.session_date
                        and b.start_time < a.end_time and a.start_time < b.end_time
                  where e.student_id = p_student_id and e.status_code in ('DA_XEP_LOP', 'DANG_HOC') and a.session_date >= v_today
                  order by a.session_date, a.start_time limit 1) end
             ) as j
        from app.class c
        join app.catalog_item sub on sub.catalog_code = c.subject_catalog and sub.code = c.subject_code
        join app.catalog_item ct on ct.catalog_code = c.class_type_catalog and ct.code = c.class_type_code
        left join app.catalog_item lv on lv.catalog_code = c.level_catalog and lv.code = c.level_code
        left join app.class_group g on g.id = c.group_id
       -- Luật R-GD-08: lớp đã duyệt, đúng cơ sở, còn chỗ; R-GD-06: đúng môn và khối của gói.
       where c.status_code = 'DA_DUYET' and c.branch_id = v_branch
         and app.package_matches_class_subject(p.subject_code, c.subject_code)
         and (p.grade_from_code is null or (c.grade_code >= p.grade_from_code and c.grade_code <= coalesce(p.grade_to_code, p.grade_from_code)))
         and coalesce(app.class_seats_left(c.id), 1) > 0
    ) x;
  return v_result;
end;
$$;
