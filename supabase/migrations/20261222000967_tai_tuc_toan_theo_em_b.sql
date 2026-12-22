-- Migration 967 (Q-133 phần b, Chat 17:26 và 17:42 22/12): tái tục Toán lớp chung theo em, phần hồ sơ, danh sách, đơn, đối chiếu.
--   (1) app.upsale_has_math_line, app.upsale_class_renewed (bản mig 963): chỉ dòng gắn lớp Toán lớp chung, hoặc dòng gói Lớp chung (LC)
--       môn Toán, mới tính là gia hạn Toán lớp chung; dòng gói kèm riêng không gắn lớp không tính (Ra soát: tỉ lệ tái tục cao giả).
--   (2) app.bckd_e_ticket_attend (mới) và app.bckd_e_m10 (bản mig 963): M10 theo chuyên cần lấy chuyên cần gộp Đại + Hình của em.
--   (3) app.upsale_ticket_row (bản 710): cột Lớp của phiếu Toán là mọi lớp đang học, «8A1-Đ, 8A1-H»; thêm unit_code.
--   (4) app.get_upsale_ticket (bản 713): thêm «classes» cho bảng Các lớp của hồ sơ phiếu.
--   (5) app.create_order_from_upsale_ticket (bản 712): dòng ghi danh nhận class_id (một lớp đang học của phiếu); lớp ngoài phiếu bị chặn
--       HMT_LOP_KHONG_THUOC_PHIEU. Giao diện điền sẵn đủ các lớp Toán.
--   (6) app.upsale_reconcile_base (bản 863): Toán lớp chung đối chiếu theo em.
-- Cần gộp sau mig 963 (#1642). Không thêm bảng, không thêm chỉ mục (đọc upsale_ticket_class theo unique (ticket_id, class_id)).

select set_config('hmt.migration', 'on', false);

-- upsale_has_math_line: bản 20261222000963_tai_tuc_toan_theo_em.sql, chỉ đổi chỗ ghi «Mig 967».
create or replace function app.upsale_has_math_line(p_ticket_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (select from app.sales_order so
                   join app.sales_order_line l on l.order_id = so.id
                   left join app.class k on k.id = l.class_id
                  where so.renewal_ticket_id = p_ticket_id and so.status_code = 'DA_DUYET'
                    and not coalesce(so.is_demo, false) and not coalesce(so.is_opening, false)
                    -- Mig 967 (Ra soát, Chat 17:42): chỉ dòng gắn lớp Toán lớp chung, hoặc dòng gói Lớp chung (LC) môn Toán; dòng gói kèm
                    -- riêng (KR, VIP, VNN) không gắn lớp không tính, nếu không tỉ lệ tái tục Toán lớp chung bị cao giả.
                    and (case when k.id is not null then app.is_math_group_class(k.subject_code, k.class_type_code)
                              else l.package_type_code = 'LC' and app.is_math_group_class(l.subject_code, null) end))
$$;

-- upsale_class_renewed: bản 20261222000963_tai_tuc_toan_theo_em.sql, chỉ đổi chỗ ghi «Mig 967».
create or replace function app.upsale_class_renewed(p_ticket_id uuid, p_class_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (select from app.sales_order so
                   join app.sales_order_line l on l.order_id = so.id
                   join app.class c on c.id = p_class_id
                  where so.renewal_ticket_id = p_ticket_id and so.status_code = 'DA_DUYET'
                    and not coalesce(so.is_demo, false) and not coalesce(so.is_opening, false)
                    -- Mig 967: dòng gắn đúng lớp; hoặc dòng gói Lớp chung (LC) không gắn lớp cùng môn hoặc môn Toán (gói kèm riêng không phủ lớp chung).
                    and (l.class_id = p_class_id
                         or (l.class_id is null and l.package_type_code = 'LC' and (l.subject_code = c.subject_code or l.subject_code = 'TOAN'))))
$$;

-- bckd_e_m10: bản 20261222000963_tai_tuc_toan_theo_em.sql, chỉ đổi chỗ ghi «Mig 967».
create or replace function app.bckd_e_m10(p_tier text, p_from date, p_to date, p_cmp_from date, p_cmp_to date, p_branches uuid[])
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_b uuid := case when p_tier = 'T2' then p_branches[1] end;
  v_tot record; v_cmp record; v_sys record;
  v_by_branch jsonb; v_dim jsonb; v_series jsonb; v_win integer := app.get_setting_int('bc_attend_window_days')::integer;
  v_partial bigint;
begin
  select * into v_tot from app.bckd_e_renew(p_branches, p_from, p_to) r where r.branch_id is null;
  -- Mig 963 (Q-133): «trong đó N em một phần» (phiếu Toán Chốt, chỉ gia hạn một phần các lớp đang học).
  select count(*) into v_partial from app.bckd_e_tickets(p_branches) t
   where t.outcome = 'CHOT' and t.partial and t.end_date between p_from and p_to;
  select * into v_cmp from app.bckd_e_renew(p_branches, p_cmp_from, p_cmp_to) r where r.branch_id is null;
  -- T1 không có số chung hệ thống: gán bản ghi toàn null cùng tên cột (không gọi hàm) để câu return đọc được trường.
  select null::uuid as branch_id, null::bigint as chot, null::bigint as lost, null::bigint as revenue into v_sys;
  if p_tier = 'T2' then
    select * into v_sys from app.bckd_e_renew(null, p_from, p_to) r where r.branch_id is null;
  end if;
  select jsonb_agg(jsonb_build_object('branch_id', b, 'value', app.bckd_pct(c.chot, c.chot + c.lost), 'n', c.chot + c.lost,
           'cmp', app.bckd_pct(k.chot, k.chot + k.lost),
           'status', app.bckd_rate_status(app.bckd_pct(c.chot, c.chot + c.lost), (c.chot + c.lost)::integer,
                       app.get_setting_int('bc_renew_good_pct', b), app.get_setting_int('bc_renew_bad_pct', b), true, b)))
    into v_by_branch
    from unnest(p_branches) b
    left join app.bckd_e_renew(p_branches, p_from, p_to) c on c.branch_id = b
    left join app.bckd_e_renew(p_branches, p_cmp_from, p_cmp_to) k on k.branch_id = b;
  if p_tier = 'T2' then
    with t as materialized (
      -- Mig 967 (Chat 17:42): phiếu Toán theo em lấy chuyên cần gộp các lớp của phiếu (Đại + Hình), không riêng lớp đại diện.
      select t.*, app.bckd_e_ticket_attend(t.ticket_id, t.student_id, t.class_id, t.expected_end_date - v_win, t.expected_end_date) as att
        from app.bckd_e_tickets(p_branches) t
       where t.outcome in ('CHOT', 'MAT', 'QUA_HAN') and t.end_date between p_from and p_to)
    select jsonb_build_object(
      -- Mất tái tục hiện theo từng lý do (giai đoạn con L5), không chia «phía mình / phía khách» (anh bác 15:41, thư Chat 15:46).
      'reason', (select coalesce(jsonb_agg(jsonb_build_object('key', x.key, 'name', x.name, 'value', x.n) order by x.n desc), '[]')
                   from (select case when t.outcome = 'QUA_HAN' then 'QUA_HAN' else t.substage_code end as key,
                                case when t.outcome = 'QUA_HAN' then 'Quá hạn chưa chốt' else coalesce(ci.name, t.substage_code) end as name,
                                count(*) as n
                           from t left join app.catalog_item ci on ci.catalog_code = 'UPSALE_SUBSTAGE' and ci.code = t.substage_code
                          where t.outcome <> 'CHOT' group by 1, 2) x), -- allow-number: vị trí cột trong group by
      'grade', (select coalesce(jsonb_agg(jsonb_build_object('key', g.k, 'value', app.bckd_pct(g.c, g.n), 'n', g.n) order by g.k), '[]')
                  from (select coalesce(t.grade_code, '') as k, count(*) filter (where t.outcome = 'CHOT') as c, count(*) as n from t group by 1) g),
      'attendance', (select coalesce(jsonb_agg(jsonb_build_object('key', a.k, 'value', app.bckd_pct(a.c, a.n), 'n', a.n) order by a.k), '[]')
                       from (select coalesce(app.bckd_rate_status(t.att, null::integer, app.get_setting_int('bc_attend_good_pct', t.branch_id),
                                       app.get_setting_int('bc_attend_bad_pct', t.branch_id), true, t.branch_id), 'CHUA_CO') as k,
                                    count(*) filter (where t.outcome = 'CHOT') as c, count(*) as n from t group by 1) a))
      into v_dim from (select 1) one;
  end if;
  select jsonb_agg(jsonb_build_object('month', mo.m, 'value', app.bckd_pct(r.chot, r.chot + r.lost), 'n', coalesce(r.chot + r.lost, 0)) order by mo.k)
    into v_series
    from app.bckd_e_months(p_to, 12) mo -- allow-number: đường 12 tháng (concept mục 6)
    -- 929: một lần quét phiếu cho cả 12 tháng thay 12 lần gọi app.bckd_e_renew.
    left join app.bckd_e_renew_months(p_branches, p_to) r on r.k = mo.k and r.branch_id is null;
  return app.bckd_e_pack(p_tier, app.bckd_pct(v_tot.chot, v_tot.chot + v_tot.lost), app.bckd_pct(v_cmp.chot, v_cmp.chot + v_cmp.lost),
           coalesce(v_tot.chot + v_tot.lost, 0),
           app.bckd_rate_status(app.bckd_pct(v_tot.chot, v_tot.chot + v_tot.lost), (v_tot.chot + v_tot.lost)::integer,
             app.get_setting_int('bc_renew_good_pct', v_b), app.get_setting_int('bc_renew_bad_pct', v_b), true, v_b),
           v_by_branch, app.bckd_pct(v_sys.chot, v_sys.chot + v_sys.lost), v_dim, v_series,
           jsonb_build_object('partial', coalesce(v_partial, 0)));
end;
$$;

-- upsale_ticket_row: bản 20261128000710_tai_tuc_cot_thieu_loc_luc_doc.sql, chỉ đổi chỗ ghi «Mig 967».
create or replace function app.upsale_ticket_row(t app.upsale_ticket)
returns jsonb
language sql
stable
set search_path = ''
as $$
  select jsonb_build_object(
    'id', t.id, 'code', t.code, 'branch_code', b.code,
    'student_id', t.student_id, 'student_name', s.full_name,
    'class_id', t.class_id,
    -- Mig 967 (Q-133): phiếu Toán theo em hiện mọi lớp đang học của phiếu, ví dụ «8A1-Đ, 8A1-H».
    'class_code', case when t.unit_code = 'TOAN_CHUNG'
                       then coalesce((select string_agg(k.code, ', ' order by k.code) from app.upsale_ticket_class tc join app.class k on k.id = tc.class_id
                                       where tc.ticket_id = t.id and tc.is_active), c.code)
                       else c.code end,
    'unit_code', t.unit_code,
    'enrollment_count', (select count(*)::int from app.enrollment e join app.enrollment_class ec on ec.enrollment_id = e.id
                          where e.student_id = t.student_id and ec.class_id = t.class_id and ec.end_date is null),
    'hours_left', v.hours_left, 'expected_end_date', v.expected_end_date,
    'campaign_label', case when v.expected_end_date is null then null else 'Tái tục ' || to_char(v.expected_end_date, 'MM/YYYY') end,
    'stage_code', t.stage_code, 'substage_code', t.substage_code,
    'owner_id', t.owner_id, 'owner_name', app.staff_display_name(t.owner_id),
    'risk_flag', t.risk_flag, 'origin_code', t.origin_code, 'created_at', t.created_at)
    || app.upsale_row_extra(t.id)
  from app.branch b, app.student s, app.class c, app.upsale_ticket_live(t.id) v
 where b.id = t.branch_id and s.id = t.student_id and c.id = t.class_id;
$$;

-- get_upsale_ticket: bản 20261128000713_tai_tuc_bo_giai_doan_theo_config.sql, chỉ đổi chỗ ghi «Mig 967».
create or replace function app.get_upsale_ticket(p_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  t app.upsale_ticket;
  v_open boolean;
begin
  select * into t from app.upsale_ticket where id = p_id;
  if t.id is null then
    perform app.raise_error('HMT_KHONG_TIM_THAY', 'Không tìm thấy phiếu tái tục.');
  end if;
  perform app.assert_can('UPSALE', 'XEM', t.branch_id);
  v_open := t.closed_at is null;
  return jsonb_build_object(
    'ticket', app.upsale_ticket_row(t) || jsonb_build_object(
      'lost_reason_code', t.lost_reason_code, 'lost_note', t.lost_note, 'next_goal', t.next_goal, 'next_roadmap', t.next_roadmap,
      'closed_at', t.closed_at, 'created_by_name', app.staff_display_name(t.created_by),
      'branch_id', t.branch_id), -- cho form báo giá từ phiếu: hạn hiệu lực theo cơ sở của phiếu
    'parent', (select jsonb_build_object('id', p.id, 'code', p.code, 'name', p.full_name, 'phone', p.phone, 'email', p.email)
                 from app.parent p where p.id = t.parent_id),
    'student', (select jsonb_build_object('id', s.id, 'code', s.code, 'name', s.full_name, 'birth_year', s.birth_year)
                  from app.student s where s.id = t.student_id),
    'class', app.upsale_class_info(t),
    -- Mig 967 (Q-133): bảng «Các lớp» của phiếu Toán theo em: từng lớp còn x giờ, ngày hết; phiếu theo lớp trả mảng rỗng.
    'classes', coalesce((select jsonb_agg(jsonb_build_object('class_id', k.id, 'code', k.code, 'subject_code', k.subject_code,
                                                            'branch_code', kb.code, 'hours_left', tc.hours_left,
                                                            'expected_end_date', tc.expected_end_date, 'is_active', tc.is_active)
                                          order by tc.is_active desc, tc.expected_end_date nulls last, k.code)
                           from app.upsale_ticket_class tc join app.class k on k.id = tc.class_id join app.branch kb on kb.id = k.branch_id
                          where tc.ticket_id = t.id), '[]'::jsonb),
    'enrollments', app.upsale_enrollments(t),
    'last_review', app.upsale_last_review(t),
    'hours', app.upsale_hours_info(t),
    'contact', app.upsale_contact_info(t),
    'events', coalesce((select jsonb_agg(jsonb_build_object('id', ev.id, 'event_type', ev.event_type, 'from_stage', ev.from_stage, 'to_stage', ev.to_stage,
                       'note', ev.note, 'created_at', ev.created_at, 'created_by_name', app.staff_display_name(ev.created_by)) order by ev.seq)
                  from app.upsale_ticket_event ev where ev.ticket_id = t.id), '[]'::jsonb),
    'actions', to_jsonb(array_remove(array[
      case when v_open and app.can_see_branch('UPSALE', 'GIAO_VIEC', t.branch_id) then 'giao' end,
      case when app.can_see_branch('UPSALE', 'SUA', t.branch_id) then 'doi_giai_doan' end,
      case when app.can_see_branch('UPSALE', 'SUA', t.branch_id) then 'sua_ghi_chu' end,
      -- Luật R-GD-13 (28/11): tạo báo giá ở mọi giai đoạn; tạo đơn chỉ ở L8 (thu tiền trước, chuyển L8 rồi mới tạo đơn).
      case when app.can_see_branch('UPSALE', 'SUA', t.branch_id) and app.can_see_branch('QUOTATION', 'TAO', t.branch_id) then 'tao_bao_gia' end,
      case when t.stage_code = 'L8' and app.can_see_branch('UPSALE', 'SUA', t.branch_id) and app.can_see_branch('SALES_ORDER', 'TAO', t.branch_id) then 'tao_don' end], null)));
end;
$$;

-- create_order_from_upsale_ticket: bản 20261128000712_tai_tuc_don_o_l8_ngay_het_gio_lich_that.sql, chỉ đổi chỗ ghi «Mig 967».
create or replace function app.create_order_from_upsale_ticket(p_ticket_id uuid, p_lines jsonb, p_payment_term_id uuid default null, p_enrol_start_date date default null)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  t app.upsale_ticket;
  v_branch_code text;
  v_code text;
  v_id uuid;
  v_on date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
  v_start date;
  v_mode text;
  e jsonb;
  d jsonb;
  r jsonb;
  v_n integer := 0;
  v_kind text;
  v_class uuid;
  v_line_id uuid;
begin
  if p_lines is null or jsonb_typeof(p_lines) <> 'array' or jsonb_array_length(p_lines) = 0 then
    perform app.raise_error('HMT_DON_KHONG_DONG', 'Đơn cần ít nhất một dòng.');
  end if;
  select * into t from app.upsale_ticket where id = p_ticket_id for update;
  if t.id is null then
    perform app.raise_error('HMT_KHONG_TIM_THAY', 'Không tìm thấy phiếu tái tục.');
  end if;
  -- Hai quyền, kiểm riêng từng bước (Chat 13:20).
  perform app.assert_can('SALES_ORDER', 'TAO', t.branch_id);
  perform app.assert_can('UPSALE', 'SUA', t.branch_id);
  perform app.require_feature('BAN_HANG', t.branch_id);
  -- Luật R-GD-13 (28/11): chỉ khi phiếu ở L8; không giới hạn số đơn; giai đoạn chỉ đổi bằng tay.
  perform app.assert_upsale_stage_for_order(t.stage_code);
  select c.delivery_mode_code, c.start_date into v_mode, v_start from app.upsale_order_context(t, p_enrol_start_date) c;
  select code into v_branch_code from app.branch where id = t.branch_id;
  v_code := app.issue_document_number('DH', v_branch_code);
  insert into app.sales_order (code, branch_id, renewal_ticket_id, parent_id, priced_on)
  values (v_code, t.branch_id, t.id, t.parent_id, v_on)
  returning id into v_id;
  -- Dòng đơn: học sinh, lớp lấy từ phiếu; giá tính như đơn thường (R-TIEN-13, 14).
  for e in select * from jsonb_array_elements(p_lines) loop
    v_n := v_n + 1;
    v_kind := coalesce(nullif(e ->> 'kind', ''), 'ENROL');
    v_class := case when v_kind = 'ENROL' then t.class_id end;
    -- Mig 967 (Q-133): phiếu Toán theo em: mỗi dòng ghi danh chọn được một lớp đang học của phiếu (giao diện điền sẵn đủ các lớp).
    if v_kind = 'ENROL' and nullif(e ->> 'class_id', '') is not null then
      if t.unit_code <> 'TOAN_CHUNG' and (e ->> 'class_id')::uuid is distinct from t.class_id
         or t.unit_code = 'TOAN_CHUNG' and not exists (select from app.upsale_ticket_class tc
                                                        where tc.ticket_id = t.id and tc.is_active and tc.class_id = (e ->> 'class_id')::uuid) then
        perform app.raise_error('HMT_LOP_KHONG_THUOC_PHIEU', format('Dòng %s: lớp đã chọn không thuộc phiếu tái tục này.', v_n));
      end if;
      v_class := (e ->> 'class_id')::uuid;
    end if;
    r := app.price_line(v_n, v_kind, nullif(e ->> 'package_id', '')::uuid, coalesce(nullif(e ->> 'delivery_mode_code', ''), v_mode),
                        nullif(e ->> 'quantity', '')::numeric, e -> 'discounts', nullif(e ->> 'gift_policy_id', '')::uuid, t.branch_id, v_on);
    perform app.check_order_line_class(v_n, v_class, (r ->> 'package_id')::uuid, t.branch_id);
    insert into app.sales_order_line (
      order_id, branch_id, line_no, line_kind, student_id, package_id, package_code, package_name, package_type_code,
      delivery_mode_code, unit_code, quantity, gifted_quantity, unit_price, gross_amount, discount_percent, gift_percent,
      discount_amount, line_total, over_cap, needs_acknowledgement, gift_policy_id, class_id, enrol_start_date, grade_code, is_gift_line, list_unit_price)
    values (
      v_id, t.branch_id, v_n, v_kind, t.student_id,
      (r ->> 'package_id')::uuid, r ->> 'package_code', r ->> 'package_name', r ->> 'package_type_code',
      r ->> 'delivery_mode_code', r ->> 'unit_code', (r ->> 'quantity')::numeric, (r ->> 'gifted_quantity')::numeric,
      (r ->> 'unit_price')::bigint, (r ->> 'gross_amount')::bigint, (r ->> 'discount_percent')::numeric,
      (r ->> 'gift_percent')::numeric, (r ->> 'discount_amount')::bigint, (r ->> 'line_total')::bigint,
      (r ->> 'over_cap')::boolean, (r ->> 'needs_acknowledgement')::boolean, nullif(r ->> 'gift_policy_id', '')::uuid,
      v_class, case when v_class is not null then v_start end, e ->> 'grade_code',
      (r ->> 'is_gift_line')::boolean, (r ->> 'list_unit_price')::bigint)
    returning id into v_line_id;
    for d in select * from jsonb_array_elements(r -> 'discounts') loop
      insert into app.sales_order_line_discount (line_id, branch_id, policy_id, policy_code, policy_name, kind, applied_value, requires_approval)
      values (v_line_id, t.branch_id, (d ->> 'policy_id')::uuid, d ->> 'policy_code', d ->> 'policy_name', d ->> 'kind',
              (d ->> 'applied_value')::numeric, (d ->> 'requires_approval')::boolean);
    end loop;
  end loop;
  -- Điều khoản thanh toán áp ngay trong cùng giao dịch (Đ260, R-CRM-19); sai thì cả giao dịch lùi.
  if p_payment_term_id is not null then
    perform app.order_apply_term(v_id, p_payment_term_id);
  end if;
  perform app.order_refresh_totals(v_id);
  perform app.order_add_event(v_id, 'TAO', null, 'NHAP', null, null, 'Tạo từ phiếu tái tục ' || t.code);
  return jsonb_build_object('id', v_id, 'code', v_code, 'total_amount', (select total_amount from app.sales_order where id = v_id));
end;
$$;

-- app.bckd_e_ticket_attend(phiếu, em, lớp, từ, đến): chuyên cần của em cho phiếu tái tục (Chat 17:42). Phiếu Toán theo em: gộp mọi lớp
-- đang học của phiếu (Đại + Hình); phiếu theo lớp: chỉ lớp đó (như app.bckd_e_student_attend).
create or replace function app.bckd_e_ticket_attend(p_ticket uuid, p_student uuid, p_class uuid, p_from date, p_to date)
returns numeric
language sql
stable
security definer
set search_path = ''
as $$
  select app.bckd_pct(count(*) filter (where a.teacher_status_code in ('CO_MAT', 'DI_MUON')),
                        count(*) filter (where a.teacher_status_code is not null))
    from app.session_attendance a
    join app.class_session s on s.id = a.session_id and s.status_code = 'DONE' and s.session_date between p_from and p_to
   where a.student_id = p_student and a.is_active and not a.is_trial
     and a.class_id = any (coalesce((select array_agg(tc.class_id) from app.upsale_ticket_class tc where tc.ticket_id = p_ticket and tc.is_active),
                                    array[p_class]));
$$;
revoke all on function app.bckd_e_ticket_attend(uuid, uuid, uuid, date, date) from public, anon, authenticated;

-- app.upsale_reconcile_base (bản 20261213000863_thanh_vien_co_so_crm.sql): đối chiếu tái tục theo tháng. Mig 967 (Q-133, Chat 17:26):
-- Toán lớp chung đối chiếu theo EM (một dòng mỗi em, lớp đại diện = lớp hết sớm hơn, giờ = tổng, ngày = sớm nhất, phiếu = phiếu Toán theo
-- em; cơ sở = cơ sở tiếp nhận học sinh). Môn khác giữ (em, lớp). Cột trả về giữ nguyên.
CREATE OR REPLACE FUNCTION app.upsale_reconcile_base(p_month date, p_branch_id uuid DEFAULT NULL::uuid)
 RETURNS TABLE(student_id uuid, class_id uuid, branch_id uuid, hours_left numeric, expected_end_date date, ticket_id uuid, ticket_code text, ticket_origin text, missing_reason text, enrollment_codes text)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_scope text := app.permission_scope('UPSALE', 'XEM');
  v_first date := date_trunc('month', p_month)::date;
  v_today date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
  v_my_branch uuid := (select app.current_branch_id());
  v_my_branches uuid[] := (select app.my_branch_ids());
begin
  -- Luật quyền: phải có quyền Xem phiếu tái tục; phạm vi toàn hệ thống hoặc cơ sở của mình.
  if v_scope is null then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền thực hiện thao tác này ở cơ sở này.');
  end if;
  return query
  with cand_all as (
    -- Mig 967: lớp không thuộc Toán lớp chung, theo (em, lớp) như cũ.
    select c.student_id, c.class_id, c.branch_id, c.hours_left as cand_hours,
           coalesce(c.expected_end_date, case when c.hours_left <= 0 then v_today end) as cand_end, -- đã hết giờ: tính hôm nay
           false as is_math, array[c.class_id] as classes
      from app.upsale_candidates() c
      join app.class k on k.id = c.class_id
     where not app.is_math_group_class(k.subject_code, k.class_type_code)
    union all
    -- Mig 967: Toán lớp chung theo em.
    select a.student_id, a.class_id, a.branch_id, a.hours_left,
           coalesce(a.expected_end_date, case when a.hours_left <= 0 then v_today end),
           true, array(select x.class_id from jsonb_to_recordset(a.classes) as x (class_id uuid))
      from app.upsale_math_agg() a
  ), cand as (
    select c.* from cand_all c
     where (v_scope = 'TOAN_HE_THONG' or (cardinality(v_my_branches) = 1 and c.branch_id = v_my_branches[1] or cardinality(v_my_branches) > 1 and c.branch_id = any (v_my_branches)))
       and (p_branch_id is null or c.branch_id = p_branch_id)
  ), joined as (
    select c.student_id, c.class_id, c.branch_id, c.is_math, c.classes,
           coalesce(t.hours_left, c.cand_hours) as hours_left,
           coalesce(t.expected_end_date, c.cand_end) as expected_end_date,
           t.id as ticket_id, t.code as ticket_code, t.origin_code as ticket_origin
      from cand c
      left join lateral (
        select t.* from app.upsale_ticket t
         where t.student_id = c.student_id and t.closed_at is null
           and (case when c.is_math then t.unit_code = 'TOAN_CHUNG' or t.class_id = any (c.classes)
                     else t.unit_code = 'LOP' and t.class_id = c.class_id end)
         order by t.created_at limit 1) t on true
  ), inm as (
    -- Lọc tháng TRƯỚC khi tính lý do và mã ghi danh (chỉ làm cho dòng trong tháng).
    select j.* from joined j where j.expected_end_date >= v_first and j.expected_end_date < (v_first + interval '1 month')::date
  )
  select j.student_id, j.class_id, j.branch_id, j.hours_left, j.expected_end_date, j.ticket_id, j.ticket_code, j.ticket_origin,
         case when j.ticket_id is not null then null
              when exists (select from app.upsale_ticket l
                            where l.stage_code = 'L5' and l.student_id = j.student_id
                              and (l.class_id = any (j.classes)
                                   or exists (select from app.upsale_ticket_class tc where tc.ticket_id = l.id and tc.class_id = any (j.classes))))
                then 'CO_PHIEU_L5'
              when not exists (select from app.class_slot s where s.is_active and s.class_id = j.class_id) then 'LOP_CHUA_CO_LICH'
              else 'CHO_QUET_DEM' end,
         codes.codes
    from inm j
    left join lateral (select string_agg(distinct e.code, ', ' order by e.code) as codes
                         from app.enrollment e join app.enrollment_class ec on ec.enrollment_id = e.id and ec.end_date is null
                        where e.student_id = j.student_id and ec.class_id = any (j.classes) and e.status_code in ('DA_XEP_LOP', 'DANG_HOC')) codes on true;
end;
$function$;

select set_config('hmt.migration', '', false);
