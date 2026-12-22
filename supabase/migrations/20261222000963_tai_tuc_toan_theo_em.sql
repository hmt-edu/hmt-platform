-- Migration 963 (Q-133, anh chốt qua Chat 17:00 và 17:09 22/12; PR a/2): tái tục Toán lớp chung tính theo EM, thay ý «tối đa hai phiếu»
-- của R-GD-13 cho Toán lớp chung.
--   • Đơn vị phiếu: (học sinh, Toán lớp chung) gồm lớp môn DAI, HINH, TOAN không phải kèm riêng (LR), kể cả em Mix hai nhóm khác nhau,
--     kể cả lớp ở cơ sở khác. Tối đa MỘT phiếu đang mở. Môn khác và lớp kèm riêng giữ như cũ (em, lớp).
--   • Phiếu thuộc cơ sở tiếp nhận học sinh (student.branch_id); upsale_ticket.class_id là lớp đại diện (lớp hết sớm hơn) để danh sách,
--     kanban, hồ sơ, đơn từ phiếu chạy như cũ; các lớp của phiếu ở bảng mới app.upsale_ticket_class (giờ còn, ngày hết từng lớp).
--   • Sinh phiếu khi TỔNG giờ còn ≤ ngưỡng giờ, hoặc lớp hết sớm hơn còn ≤ ngưỡng ngày; tháng đến hạn = tháng lớp hết sớm hơn.
--     Tổng giờ cộng theo GHI DANH (một ghi danh xếp cả Đại và Hình không cộng hai lần).
--   • Kết quả theo em: Chốt khi đơn đã duyệt của phiếu có ít nhất một dòng Toán lớp chung (đơn chỉ có môn khác thì Mất); «Một phần» khi
--     còn lớp đang học của phiếu chưa được đơn nào phủ (tính khi đọc). Không gia hạn = Mất; quá hạn, dừng học như cũ (Q-84).
--   • Theo lớp, theo giáo viên (M17, bảng lớp): kết quả TỪNG lớp (app.bckd_e_ticket_classes): gia hạn Đại bỏ Hình thì Đại Chốt, Hình Mất.
--     Số toàn cơ sở (M09–M12) đếm theo phiếu (= em), không cộng từ lớp. Chiều khối của phiếu Toán theo khối HỌC SINH (mig 950).
-- Phiếu cũ (trước mig này) giữ đơn vị LOP như cũ; em đang có phiếu theo lớp còn mở ở một lớp Toán chung thì chưa sinh phiếu theo em.
-- Cần gộp sau mig 950 (app.grade_base_map, app.grade_of) và mig 960 (bản app.bckd_t1_m17, app.report_class_table).

select set_config('hmt.migration', 'on', false);

-- ---------------------------------------------------------------------------
-- (1) Cấu trúc
-- ---------------------------------------------------------------------------
alter table app.upsale_ticket add column unit_code text not null default 'LOP' check (unit_code in ('LOP', 'TOAN_CHUNG'));
comment on column app.upsale_ticket.unit_code is 'Q-133: LOP = phiếu theo (em, lớp); TOAN_CHUNG = phiếu theo em cho mọi lớp Toán lớp chung (các lớp ở app.upsale_ticket_class).';

-- Luật R-GD-13 sửa theo Q-133: tối đa một phiếu đang mở mỗi (em, lớp) với phiếu LOP; mỗi em với phiếu TOAN_CHUNG.
drop index app.upsale_ticket_open_uq;
create unique index upsale_ticket_open_uq on app.upsale_ticket (student_id, class_id)
  where unit_code = 'LOP' and closed_at is null;
create unique index upsale_ticket_math_open_uq on app.upsale_ticket (student_id)
  where unit_code = 'TOAN_CHUNG' and closed_at is null;

create table app.upsale_ticket_class (
  id uuid primary key default gen_random_uuid(),
  ticket_id uuid not null references app.upsale_ticket (id),
  branch_id uuid not null references app.branch (id),
  class_id uuid not null references app.class (id),
  hours_left numeric(6, 2),
  expected_end_date date,
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  created_by uuid,
  updated_at timestamptz not null default now(),
  updated_by uuid,
  unique (ticket_id, class_id)
);
comment on table app.upsale_ticket_class is 'Q-133: các lớp của phiếu tái tục Toán lớp chung theo em. is_active = false khi em không còn học lớp đó (chuyển lớp).';
-- Chỉ mục (lý do): unique (ticket_id, class_id) phục vụ tra theo phiếu; class_id cho báo cáo theo lớp; branch_id cho RLS.
create index upsale_ticket_class_class_idx on app.upsale_ticket_class (class_id);
create index upsale_ticket_class_branch_idx on app.upsale_ticket_class (branch_id);
select app.apply_standard('app.upsale_ticket_class');
alter table app.upsale_ticket_class enable row level security;
revoke all on app.upsale_ticket_class from public, anon, authenticated;
grant select on app.upsale_ticket_class to authenticated;
-- Cùng luật đọc với app.upsale_ticket (mig 862): branch_id là cơ sở của phiếu.
create policy upsale_ticket_class_read on app.upsale_ticket_class for select to authenticated
  using (((select app.permission_scope('UPSALE', 'XEM')) = 'TOAN_HE_THONG')
         or ((select app.permission_scope('UPSALE', 'XEM')) = 'CO_SO' and branch_id = any ((select app.my_branch_ids())::uuid[])));

-- ---------------------------------------------------------------------------
-- (2) Hàm con
-- ---------------------------------------------------------------------------
-- app.is_math_group_class(môn, loại lớp): lớp thuộc «Toán lớp chung» (Q-133). Luật lõi, cùng nhóm môn với luật gói Toán học lớp Đại,
-- Hình (mig 101): DAI, HINH, TOAN, không phải kèm riêng LR.
create or replace function app.is_math_group_class(p_subject text, p_class_type text)
returns boolean
language sql
immutable
as $$
  select coalesce(p_subject in ('DAI', 'HINH', 'TOAN'), false) and coalesce(p_class_type, '') <> 'LR'
$$;

-- app.upsale_has_math_line(phiếu): đơn đã duyệt (không mẫu, không đầu kỳ) của phiếu có ít nhất một dòng Toán lớp chung (Chat 17:09).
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
                    and app.is_math_group_class(coalesce(k.subject_code, l.subject_code), coalesce(k.class_type_code, '')))
$$;

-- app.upsale_class_renewed(phiếu, lớp): lớp đó được một dòng đơn đã duyệt của phiếu phủ: dòng gắn đúng lớp, hoặc dòng cùng môn với lớp,
-- hoặc dòng môn Toán (gói Toán phủ cả Đại và Hình, luật mig 101).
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
                    and (l.class_id = p_class_id or l.subject_code = c.subject_code or l.subject_code = 'TOAN'))
$$;

-- app.upsale_math_agg(): mỗi em đang học ít nhất một lớp Toán lớp chung: tổng giờ còn (theo ghi danh, không cộng trùng), ngày hết sớm
-- nhất, cờ rủi ro, lớp đại diện (hết sớm hơn; không có ngày thì ít giờ hơn), danh sách lớp. Cơ sở = cơ sở tiếp nhận học sinh.
create or replace function app.upsale_math_agg()
returns table (student_id uuid, branch_id uuid, parent_id uuid, hours_left numeric, expected_end_date date, risk_flag boolean,
               class_id uuid, classes jsonb)
language sql
stable
security definer
set search_path = ''
as $$
  with c as materialized (
    select c.* from app.upsale_candidates() c
      join app.class k on k.id = c.class_id
     where app.is_math_group_class(k.subject_code, k.class_type_code)),
  -- Tổng giờ theo ghi danh: một ghi danh xếp cả Đại và Hình chỉ tính một lần.
  h as (
    select e.student_id, sum(coalesce((select sum(l.hours) from app.hour_ledger l where l.enrollment_id = e.id), 0)) as hours
      from app.enrollment e
     where e.status_code in ('DA_XEP_LOP', 'DANG_HOC')
       and e.student_id in (select c.student_id from c)
       and exists (select from app.enrollment_class ec join app.class k on k.id = ec.class_id
                    where ec.enrollment_id = e.id and ec.end_date is null and app.is_math_group_class(k.subject_code, k.class_type_code))
     group by e.student_id)
  select c.student_id, s.branch_id, s.parent_id, coalesce(h.hours, 0), min(c.expected_end_date), bool_or(c.risk_flag),
         (array_agg(c.class_id order by c.expected_end_date nulls last, c.hours_left))[1],
         jsonb_agg(jsonb_build_object('class_id', c.class_id, 'hours_left', c.hours_left, 'expected_end_date', c.expected_end_date))
    from c
    join app.student s on s.id = c.student_id
    left join h on h.student_id = c.student_id
   group by c.student_id, s.branch_id, s.parent_id, h.hours;
$$;

-- app.upsale_math_refresh(): lượt cập nhật phiếu Toán lớp chung (gọi từ app.generate_upsale_tickets). Trả {closed, updated}.
create or replace function app.upsale_math_refresh()
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_closed integer := 0;
  v_updated integer := 0;
  r record;
begin
  -- Luật (a1) theo em: không còn lớp Toán lớp chung nào hiệu lực, có ghi danh Dừng ở một lớp của phiếu: đóng L5 lý do DUNG_HOC (Q-84).
  for r in
    select t.id, t.stage_code from app.upsale_ticket t
     where t.unit_code = 'TOAN_CHUNG' and t.stage_code in ('L1', 'L2', 'L3', 'L4', 'L6')
       and app.get_setting_bool('upsale_auto_generate_enabled', t.branch_id) and app.feature_enabled('BAN_HANG', t.branch_id)
       and not exists (select from app.enrollment e join app.enrollment_class ec on ec.enrollment_id = e.id and ec.end_date is null
                         join app.class k on k.id = ec.class_id
                        where e.student_id = t.student_id and e.status_code in ('DA_XEP_LOP', 'DANG_HOC', 'BAO_LUU')
                          and app.is_math_group_class(k.subject_code, k.class_type_code))
       and exists (select from app.enrollment e join app.enrollment_class ec on ec.enrollment_id = e.id
                     join app.upsale_ticket_class tc on tc.ticket_id = t.id and tc.class_id = ec.class_id
                    where e.student_id = t.student_id and e.status_code = 'DUNG')
     for update of t
  loop
    update app.upsale_ticket set stage_code = 'L5', substage_code = 'L5G', lost_reason_code = 'DUNG_HOC',
           lost_note = 'Học sinh đã dừng học (hệ thống đóng phiếu)', closed_at = now() where id = r.id;
    perform app.upsale_add_event(r.id, 'DOI_GIAI_DOAN', r.stage_code, 'L5', 'Hệ thống đóng phiếu: học sinh đã dừng học');
    v_closed := v_closed + 1;
  end loop;

  -- Luật đồng bộ lớp (gồm chuyển lớp, Q-133 mục 8: phiếu giữ nguyên theo em): lớp đang học thêm hoặc làm mới, lớp đã rời thì is_active = false.
  with now_agg as materialized (select * from app.upsale_math_agg()),
  t as (
    select t.id, t.branch_id, t.student_id from app.upsale_ticket t
     where t.unit_code = 'TOAN_CHUNG' and t.stage_code in ('L1', 'L2', 'L3', 'L4', 'L6')
       and app.get_setting_bool('upsale_auto_generate_enabled', t.branch_id) and app.feature_enabled('BAN_HANG', t.branch_id)),
  cur as (
    select t.id as ticket_id, t.branch_id, x.class_id, x.hours_left, x.expected_end_date
      from t join now_agg a on a.student_id = t.student_id
      cross join lateral jsonb_to_recordset(a.classes) as x (class_id uuid, hours_left numeric, expected_end_date date)),
  up as (
    insert into app.upsale_ticket_class as tc (ticket_id, branch_id, class_id, hours_left, expected_end_date, is_active)
    select cur.ticket_id, cur.branch_id, cur.class_id, cur.hours_left, cur.expected_end_date, true from cur
    on conflict (ticket_id, class_id) do update set hours_left = excluded.hours_left, expected_end_date = excluded.expected_end_date, is_active = true
     where (tc.hours_left, tc.expected_end_date, tc.is_active) is distinct from (excluded.hours_left, excluded.expected_end_date, true)
    returning tc.ticket_id),
  off as (
    update app.upsale_ticket_class tc set is_active = false
      from t
     where tc.ticket_id = t.id and tc.is_active
       and not exists (select from cur where cur.ticket_id = tc.ticket_id and cur.class_id = tc.class_id)
    returning tc.ticket_id),
  -- Số của phiếu: tổng giờ, ngày hết sớm nhất, cờ rủi ro, lớp đại diện (chỉ giai đoạn L1 đến L4 như phiếu theo lớp).
  tot as (
    update app.upsale_ticket u set hours_left = a.hours_left, expected_end_date = a.expected_end_date, risk_flag = a.risk_flag, class_id = a.class_id
      from t join now_agg a on a.student_id = t.student_id
     where u.id = t.id and u.stage_code in ('L1', 'L2', 'L3', 'L4')
       and (u.hours_left, u.expected_end_date, u.risk_flag, u.class_id) is distinct from (a.hours_left, a.expected_end_date, a.risk_flag, a.class_id)
    returning u.id)
  select count(distinct x.id) into v_updated
    from (select ticket_id as id from up union all select ticket_id from off union all select id from tot) x;
  return jsonb_build_object('closed', v_closed, 'updated', v_updated);
end;
$$;

-- app.upsale_math_generate(): sinh phiếu Toán lớp chung theo em (bước (d) của app.generate_upsale_tickets). Trả số phiếu sinh.
create or replace function app.upsale_math_generate()
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_created integer := 0;
  r record;
  v_id uuid;
begin
  for r in
    select a.* from app.upsale_math_agg() a
     where app.get_setting_bool('upsale_auto_generate_enabled', a.branch_id) and app.feature_enabled('BAN_HANG', a.branch_id)
       -- Luật ngưỡng (Q-133 mục 3): TỔNG giờ còn, hoặc lớp hết sớm hơn còn ít ngày.
       and (a.hours_left <= app.get_setting_numeric('upsale_hours_left_threshold', a.branch_id)
            or (a.expected_end_date is not null
                and a.expected_end_date - (now() at time zone 'Asia/Ho_Chi_Minh')::date <= app.get_setting_int('upsale_days_left_threshold', a.branch_id)))
       -- Luật một phiếu mở mỗi em (Q-133 mục 1).
       and not exists (select from app.upsale_ticket t where t.student_id = a.student_id and t.unit_code = 'TOAN_CHUNG' and t.closed_at is null)
       -- R-GD-13 giữ: L5 không tự sinh lại; phiếu theo lớp cũ còn mở ở một lớp Toán chung thì chưa sinh phiếu theo em.
       and not exists (select from app.upsale_ticket t
                        where t.student_id = a.student_id and (t.stage_code = 'L5' or t.closed_at is null)
                          and (t.class_id in (select x.class_id from jsonb_to_recordset(a.classes) as x (class_id uuid))
                               or exists (select from app.upsale_ticket_class tc
                                           where tc.ticket_id = t.id and tc.class_id in (select x.class_id from jsonb_to_recordset(a.classes) as x (class_id uuid)))))
  loop
    insert into app.upsale_ticket (code, branch_id, student_id, parent_id, class_id, unit_code, stage_code, substage_code, origin_code,
                                   hours_left, expected_end_date, risk_flag)
    values (app.issue_upsale_code(), r.branch_id, r.student_id, r.parent_id, r.class_id, 'TOAN_CHUNG', 'L1', 'L1A', 'HE_THONG',
            r.hours_left, r.expected_end_date, r.risk_flag)
    returning id into v_id;
    insert into app.upsale_ticket_class (ticket_id, branch_id, class_id, hours_left, expected_end_date)
    select v_id, r.branch_id, x.class_id, x.hours_left, x.expected_end_date
      from jsonb_to_recordset(r.classes) as x (class_id uuid, hours_left numeric, expected_end_date date);
    perform app.upsale_add_event(v_id, 'TAO', null, 'L1', 'Hệ thống sinh khi tổng giờ Toán hoặc lớp hết sớm hơn chạm ngưỡng');
    v_created := v_created + 1;
  end loop;
  return v_created;
end;
$$;

-- app.create_upsale_math_ticket(học sinh, lớp, ghi chú): tạo tay phiếu Toán lớp chung theo em (gọi từ app.create_upsale_ticket).
-- Quyền: UPSALE · TAO ở cơ sở tiếp nhận học sinh. Lớp có thể ở cơ sở khác (em Mix chéo cơ sở, Q-133 mục 7).
create or replace function app.create_upsale_math_ticket(p_student app.student, p_class app.class, p_note text)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_id uuid;
  v_code text;
begin
  perform app.assert_can('UPSALE', 'TAO', p_student.branch_id);
  perform app.require_feature('BAN_HANG', p_student.branch_id);
  -- Luật R-GD-13: học sinh phải đang học ở lớp này.
  if not exists (select from app.enrollment e join app.enrollment_class ec on ec.enrollment_id = e.id
                  where e.student_id = p_student.id and ec.class_id = p_class.id and ec.end_date is null) then
    perform app.raise_error('HMT_HOC_SINH_KHONG_O_LOP', 'Học sinh này hiện không học ở lớp đã chọn nên chưa tạo được phiếu tái tục.');
  end if;
  -- Luật Q-133: mỗi em tối đa một phiếu Toán đang mở (kể cả phiếu theo lớp cũ ở một lớp Toán chung).
  if exists (select from app.upsale_ticket t
              where t.student_id = p_student.id and t.closed_at is null
                and (t.unit_code = 'TOAN_CHUNG'
                     or exists (select from app.class k where k.id = t.class_id and app.is_math_group_class(k.subject_code, k.class_type_code)))) then
    perform app.raise_error('HMT_DA_CO_PHIEU_TAI_TUC', 'Học sinh này đã có phiếu tái tục Toán đang mở.');
  end if;
  v_code := app.issue_upsale_code();
  insert into app.upsale_ticket (code, branch_id, student_id, parent_id, class_id, unit_code, stage_code, substage_code, origin_code)
  values (v_code, p_student.branch_id, p_student.id, p_student.parent_id, p_class.id, 'TOAN_CHUNG', 'L1', 'L1B', 'TAY')
  returning id into v_id;
  -- Mọi lớp Toán lớp chung em đang học vào phiếu; giờ, ngày điền ở lượt tự sinh kế tiếp.
  insert into app.upsale_ticket_class (ticket_id, branch_id, class_id)
  select distinct v_id, p_student.branch_id, ec.class_id
    from app.enrollment e join app.enrollment_class ec on ec.enrollment_id = e.id and ec.end_date is null
    join app.class k on k.id = ec.class_id
   where e.student_id = p_student.id and e.status_code in ('DA_XEP_LOP', 'DANG_HOC', 'BAO_LUU')
     and app.is_math_group_class(k.subject_code, k.class_type_code);
  perform app.upsale_add_event(v_id, 'TAO', null, 'L1', coalesce(nullif(btrim(coalesce(p_note, '')), ''), 'Tạo thủ công'));
  return jsonb_build_object('id', v_id, 'code', v_code);
end;
$$;

-- ---------------------------------------------------------------------------
-- (3) Hàm báo cáo và hàm nghiệp vụ chép bản mới nhất (tìm grep -i), chỉ đổi chỗ ghi «Mig 963»
-- ---------------------------------------------------------------------------
-- app.bckd_e_tickets thêm cột partial nên phải drop rồi tạo lại (create or replace không đổi được cột trả về).
drop function app.bckd_e_tickets(uuid[]);
-- bckd_e_tickets: bản 20261222000929_bckd_hieu_nang_tai_tuc_lop.sql, chỉ đổi chỗ ghi «Mig 963».
create function app.bckd_e_tickets(p_branches uuid[])
returns table (ticket_id uuid, branch_id uuid, class_id uuid, student_id uuid, grade_code text, substage_code text,
               due_month date, expected_end_date date, outcome text, end_date date, revenue bigint, partial boolean)
language sql
stable
security definer
set search_path = ''
as $$
  with cfg as materialized (
    select b.id as branch_id, app.get_setting_int('upsale_overdue_days', b.id)::integer as overdue
      from app.branch b where p_branches is null or b.id = any (p_branches)),
  -- E3: tiền của chính phiếu = tổng đơn đã duyệt gắn phiếu, bỏ đơn mẫu và đơn đầu kỳ.
  rev as materialized (
    select so.renewal_ticket_id, sum(so.total_amount) as amount
      from app.sales_order so
     where so.renewal_ticket_id is not null and so.status_code = 'DA_DUYET'
       and not coalesce(so.is_demo, false) and not coalesce(so.is_opening, false)
     group by so.renewal_ticket_id),
  -- Mig 963 (Q-133): năm gốc khối mỗi cơ sở, để phiếu Toán lớp chung lấy khối của HỌC SINH (tính từ năm sinh, mig 950).
  gb as materialized (select app.grade_base_map() as m)
  select t.id, t.branch_id, t.class_id, t.student_id,
         case when t.unit_code = 'TOAN_CHUNG'
              then (select 'K' || lpad(app.grade_of((gb.m ->> s.branch_id::text)::int, s.birth_year)::text, 2, '0') -- allow-number: mã khối K01..K12 hai chữ số
                      from app.student s, gb where s.id = t.student_id)
              else c.grade_code end,
         t.substage_code,
         date_trunc('month', t.expected_end_date)::date, t.expected_end_date, o.outcome,
         case o.outcome
           when 'QUA_HAN' then t.expected_end_date + g.overdue
           when 'MO' then null
           else (t.closed_at at time zone 'Asia/Ho_Chi_Minh')::date
         end,
         coalesce(r.amount, 0)::bigint,
         -- Mig 963 (Q-133): «Một phần» = phiếu Toán Chốt mà còn lớp đang học trong phiếu chưa được đơn nào phủ.
         t.unit_code = 'TOAN_CHUNG' and o.outcome = 'CHOT'
           and exists (select from app.upsale_ticket_class tc where tc.ticket_id = t.id and tc.is_active
                        and not app.upsale_class_renewed(t.id, tc.class_id))
    from app.upsale_ticket t
    join app.class c on c.id = t.class_id and not c.is_demo
    join cfg g on g.branch_id = t.branch_id
    left join rev r on r.renewal_ticket_id = t.id
    cross join lateral (
      select case
               -- Mig 963 (Q-133): phiếu Toán lớp chung chỉ Chốt khi đơn của phiếu có ít nhất một dòng Toán lớp chung; không thì Mất.
               when t.stage_code = 'L8' and t.unit_code = 'TOAN_CHUNG' and not app.upsale_has_math_line(t.id) then 'MAT'
               when t.stage_code = 'L8' then 'CHOT'
               -- L5 do dừng học (Q-84): lịch đối soát đóng phiếu với lý do hệ thống DUNG_HOC.
               when t.stage_code = 'L5' and t.lost_reason_code = 'DUNG_HOC' then 'DUNG'
               when t.stage_code = 'L5' then 'MAT'
               -- Q-84: phiếu còn mở quá hạn tính là chưa tái tục.
               when t.closed_at is null and t.expected_end_date is not null
                    and t.expected_end_date + g.overdue < (now() at time zone 'Asia/Ho_Chi_Minh')::date then 'QUA_HAN'
               else 'MO'
             end as outcome) o
   where p_branches is null or t.branch_id = any (p_branches);
$$;


-- app.bckd_e_ticket_classes(cơ sở): kết quả tái tục TỪNG lớp (Q-133 mục 6), cho số theo lớp, theo giáo viên (M17, bảng lớp).
-- Phiếu theo lớp: một dòng như app.bckd_e_tickets. Phiếu Toán theo em: một dòng mỗi lớp đang học của phiếu; phiếu Chốt mà lớp không
-- được đơn nào phủ thì lớp đó Mất. Lọc theo cơ sở CỦA LỚP (em Mix chéo cơ sở vẫn vào số của lớp mình học).
create or replace function app.bckd_e_ticket_classes(p_branches uuid[])
returns table (ticket_id uuid, branch_id uuid, class_id uuid, student_id uuid, outcome text, end_date date, expected_end_date date)
language sql
stable
security definer
set search_path = ''
as $$
  -- Tốc độ (Chat 19:38): không tính phiếu cả hệ thống rồi mới lọc. Lấy cơ sở của phiếu có lớp (lớp đại diện hoặc lớp trong
  -- upsale_ticket_class) thuộc các cơ sở đang xem, rồi chỉ tính phiếu của các cơ sở đó.
  with tb as materialized (
    select case when p_branches is null then null::uuid[] else array(
             select u.branch_id from app.upsale_ticket u join app.class k on k.id = u.class_id where k.branch_id = any (p_branches)
             union
             select u.branch_id from app.upsale_ticket_class tc join app.upsale_ticket u on u.id = tc.ticket_id
               join app.class k on k.id = tc.class_id where k.branch_id = any (p_branches)) end as ids),
  t as materialized (select x.*, u.unit_code from tb, app.bckd_e_tickets(tb.ids) x join app.upsale_ticket u on u.id = x.ticket_id)
  select t.ticket_id, k.branch_id, t.class_id, t.student_id, t.outcome, t.end_date, t.expected_end_date
    from t join app.class k on k.id = t.class_id
   where t.unit_code = 'LOP' and (p_branches is null or k.branch_id = any (p_branches))
  union all
  select t.ticket_id, k.branch_id, tc.class_id, t.student_id,
         case when t.outcome = 'CHOT' and not app.upsale_class_renewed(t.ticket_id, tc.class_id) then 'MAT' else t.outcome end,
         t.end_date, coalesce(tc.expected_end_date, t.expected_end_date)
    from t
    join app.upsale_ticket_class tc on tc.ticket_id = t.ticket_id and tc.is_active
    join app.class k on k.id = tc.class_id and not k.is_demo
   where t.unit_code = 'TOAN_CHUNG' and (p_branches is null or k.branch_id = any (p_branches));
$$;

-- generate_upsale_tickets: bản 20261221000918_bckd_tai_tuc_quy_mo_lop.sql, chỉ đổi chỗ ghi «Mig 963».
create or replace function app.generate_upsale_tickets()
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_created integer := 0;
  v_updated integer := 0;
  v_closed integer := 0;
  v_moved integer := 0;
  r record;
  v_id uuid;
  v_toan jsonb;
begin
  -- Luật: chỉ cron hoặc Admin (hai bước).
  if auth.uid() is not null and not ('ADMIN' = any (app.current_roles()) and app.mfa_satisfied()) then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Chỉ Admin (đã xác thực hai bước) chạy tự sinh phiếu tái tục.');
  end if;
  -- (a1) Dừng học: em không còn ghi danh hiệu lực ở lớp, có ghi danh Dừng ở lớp đó và không còn chỗ nào khác để chuyển theo: đóng phiếu.
  for r in
    select t.id, t.stage_code from app.upsale_ticket t
     where t.unit_code = 'LOP' and t.stage_code in ('L1', 'L2', 'L3', 'L4', 'L6') and app.get_setting_bool('upsale_auto_generate_enabled', t.branch_id)
       and app.feature_enabled('BAN_HANG', t.branch_id)
       and not exists (select from app.enrollment e join app.enrollment_class ec on ec.enrollment_id = e.id and ec.end_date is null
                        where e.student_id = t.student_id and ec.class_id = t.class_id and e.status_code in ('DA_XEP_LOP', 'DANG_HOC', 'BAO_LUU'))
       and not exists (select from app.enrollment e join app.enrollment_class ec on ec.enrollment_id = e.id and ec.end_date is null
                        where e.student_id = t.student_id and e.status_code in ('DA_XEP_LOP', 'DANG_HOC'))
       and exists (select from app.enrollment e
                    join app.enrollment_class ec on ec.enrollment_id = e.id and ec.class_id = t.class_id
                   where e.student_id = t.student_id and e.status_code = 'DUNG')
     for update of t
  loop
    -- Mig 918: lý do hệ thống DUNG_HOC (trước là KHAC kèm chữ trong ghi chú) để báo cáo loại khỏi tỉ lệ tái tục (Q-84).
    update app.upsale_ticket set stage_code = 'L5', substage_code = 'L5G', lost_reason_code = 'DUNG_HOC',
           lost_note = 'Học sinh đã dừng học (hệ thống đóng phiếu)', closed_at = now() where id = r.id;
    perform app.upsale_add_event(r.id, 'DOI_GIAI_DOAN', r.stage_code, 'L5', 'Hệ thống đóng phiếu: học sinh đã dừng học');
    v_closed := v_closed + 1;
  end loop;
  -- (a2) Chuyển lớp: phiếu mở ở lớp cũ, em không còn hiệu lực ở lớp cũ mà đang hiệu lực ở đúng một lớp mới chưa có phiếu mở: chuyển phiếu sang lớp mới.
  for r in
    select t.id, t.class_id as old_class, n.class_id as new_class
      from app.upsale_ticket t
      join lateral (select ec.class_id from app.enrollment e join app.enrollment_class ec on ec.enrollment_id = e.id and ec.end_date is null
                     where e.student_id = t.student_id and e.status_code in ('DA_XEP_LOP', 'DANG_HOC') group by ec.class_id) n on true
     where t.unit_code = 'LOP' and t.stage_code in ('L1', 'L2', 'L3', 'L4', 'L6') and app.get_setting_bool('upsale_auto_generate_enabled', t.branch_id)
       and app.feature_enabled('BAN_HANG', t.branch_id)
       and not exists (select from app.enrollment e join app.enrollment_class ec on ec.enrollment_id = e.id and ec.end_date is null
                        where e.student_id = t.student_id and ec.class_id = t.class_id and e.status_code in ('DA_XEP_LOP', 'DANG_HOC', 'BAO_LUU'))
       and (select count(distinct ec.class_id) from app.enrollment e join app.enrollment_class ec on ec.enrollment_id = e.id and ec.end_date is null
             where e.student_id = t.student_id and e.status_code in ('DA_XEP_LOP', 'DANG_HOC')) = 1
       and exists (select from app.enrollment e join app.enrollment_class ec on ec.enrollment_id = e.id and ec.class_id = t.class_id
                    where e.student_id = t.student_id and e.status_code = 'CHUYEN_LOP')
       and not exists (select from app.upsale_ticket o where o.student_id = t.student_id and o.class_id = n.class_id and o.closed_at is null)
     for update of t
  loop
    update app.upsale_ticket set class_id = r.new_class where id = r.id;
    perform app.upsale_add_event(r.id, 'DOI_GIAI_DOAN', null, null, 'Hệ thống chuyển phiếu theo lớp mới (học sinh chuyển lớp)');
    v_moved := v_moved + 1;
  end loop;
  -- (b) Cập nhật phiếu mở L1 đến L4: giờ còn, ngày hết giờ, cờ rủi ro.
  update app.upsale_ticket t set hours_left = c.hours_left, expected_end_date = c.expected_end_date, risk_flag = c.risk_flag
    from app.upsale_candidates() c
   where t.unit_code = 'LOP' and c.student_id = t.student_id and c.class_id = t.class_id and t.stage_code in ('L1', 'L2', 'L3', 'L4')
     and app.get_setting_bool('upsale_auto_generate_enabled', t.branch_id) and app.feature_enabled('BAN_HANG', t.branch_id)
     and (t.hours_left, t.expected_end_date, t.risk_flag) is distinct from (c.hours_left, c.expected_end_date, c.risk_flag);
  get diagnostics v_updated = row_count;
  -- Mig 963 (Q-133): phiếu Toán lớp chung theo em: đóng khi dừng học, đồng bộ lớp, giờ, ngày (cả khi chuyển lớp).
  v_toan := app.upsale_math_refresh();
  v_closed := v_closed + (v_toan ->> 'closed')::integer;
  v_updated := v_updated + (v_toan ->> 'updated')::integer;
  -- (c) Sinh phiếu mới cho (học sinh, lớp) chạm ngưỡng: chưa có phiếu mở, chưa từng L5 (R-GD-13: L5 không tự sinh lại).
  for r in
    select c.* from app.upsale_candidates() c
     -- Mig 963 (Q-133): lớp Toán lớp chung sinh phiếu theo em ở bước (d), không sinh phiếu theo lớp.
     where not exists (select from app.class k where k.id = c.class_id and app.is_math_group_class(k.subject_code, k.class_type_code))
       and app.get_setting_bool('upsale_auto_generate_enabled', c.branch_id) and app.feature_enabled('BAN_HANG', c.branch_id)
       and (c.hours_left <= app.get_setting_numeric('upsale_hours_left_threshold', c.branch_id)
            or (c.expected_end_date is not null
                and c.expected_end_date - (now() at time zone 'Asia/Ho_Chi_Minh')::date <= app.get_setting_int('upsale_days_left_threshold', c.branch_id)))
       and not exists (select from app.upsale_ticket t where t.student_id = c.student_id and t.class_id = c.class_id
                        and (t.stage_code = 'L5' or t.closed_at is null))
  loop
    insert into app.upsale_ticket (code, branch_id, student_id, parent_id, class_id, stage_code, substage_code, origin_code, hours_left, expected_end_date, risk_flag)
    values (app.issue_upsale_code(), r.branch_id, r.student_id, r.parent_id, r.class_id, 'L1', 'L1A', 'HE_THONG', r.hours_left, r.expected_end_date, r.risk_flag)
    returning id into v_id;
    perform app.upsale_add_event(v_id, 'TAO', null, 'L1', 'Hệ thống sinh khi chạm ngưỡng giờ hoặc ngày');
    v_created := v_created + 1;
  end loop;
  -- (d) Mig 963 (Q-133): phiếu Toán lớp chung theo em.
  v_created := v_created + app.upsale_math_generate();
  return jsonb_build_object('created', v_created, 'updated', v_updated, 'closed', v_closed, 'moved', v_moved);
end;
$$;

-- create_upsale_ticket: bản 20261128000713_tai_tuc_bo_giai_doan_theo_config.sql, chỉ đổi chỗ ghi «Mig 963».
create or replace function app.create_upsale_ticket(p_student_id uuid, p_class_id uuid, p_note text default null)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_class app.class;
  v_student app.student;
  v_id uuid;
  v_code text;
begin
  select * into v_class from app.class where id = p_class_id;
  select * into v_student from app.student where id = p_student_id;
  if v_class.id is null or v_student.id is null then
    perform app.raise_error('HMT_KHONG_TIM_THAY', 'Không tìm thấy học sinh hoặc lớp.');
  end if;
  -- Mig 963 (Q-133): lớp Toán lớp chung tạo phiếu theo em (hàm con).
  if app.is_math_group_class(v_class.subject_code, v_class.class_type_code) then
    return app.create_upsale_math_ticket(v_student, v_class, p_note);
  end if;
  perform app.assert_can('UPSALE', 'TAO', v_class.branch_id);
  perform app.require_feature('BAN_HANG', v_class.branch_id);
  -- Luật (nhắc của Chat 12:25): học sinh cùng cơ sở với lớp.
  if v_student.branch_id is distinct from v_class.branch_id then
    perform app.raise_error('HMT_HOC_SINH_KHAC_CO_SO', 'Học sinh thuộc cơ sở khác với lớp nên chưa tạo được phiếu tái tục.');
  end if;
  -- Luật R-GD-13: học sinh phải đang học ở lớp này.
  if not exists (select from app.enrollment e join app.enrollment_class ec on ec.enrollment_id = e.id
                  where e.student_id = p_student_id and ec.class_id = p_class_id and ec.end_date is null) then
    perform app.raise_error('HMT_HOC_SINH_KHONG_O_LOP', 'Học sinh này hiện không học ở lớp đã chọn nên chưa tạo được phiếu tái tục.');
  end if;
  -- Luật R-GD-13: mỗi học sinh ở mỗi lớp tối đa một phiếu đang mở.
  if exists (select from app.upsale_ticket where student_id = p_student_id and class_id = p_class_id and closed_at is null) then
    perform app.raise_error('HMT_DA_CO_PHIEU_TAI_TUC', 'Học sinh này đã có phiếu tái tục đang mở ở lớp này.');
  end if;
  v_code := app.issue_upsale_code();
  insert into app.upsale_ticket (code, branch_id, student_id, parent_id, class_id, stage_code, substage_code, origin_code)
  values (v_code, v_class.branch_id, p_student_id, v_student.parent_id, p_class_id, 'L1', 'L1B', 'TAY')
  returning id into v_id;
  perform app.upsale_add_event(v_id, 'TAO', null, 'L1', coalesce(nullif(btrim(coalesce(p_note, '')), ''), 'Tạo thủ công'));
  return jsonb_build_object('id', v_id, 'code', v_code);
end;
$$;

-- bckd_e_due: bản 20261222000929_bckd_hieu_nang_tai_tuc_lop.sql, chỉ đổi chỗ ghi «Mig 963».
create or replace function app.bckd_e_due(p_branches uuid[], p_month date)
returns table (branch_id uuid, chot bigint, lost bigint, stopped bigint, open_cnt bigint, no_ticket bigint)
language sql
stable
security definer
set search_path = ''
as $$
  with rows as (
    select t.branch_id, t.outcome from app.bckd_e_tickets(p_branches) t where t.due_month = p_month
    union all
    select c.branch_id, 'CHUA_CO'
      from app.bckd_e_cands(p_branches) c
      join app.class k on k.id = c.class_id and not k.is_demo
     -- Mig 963 (Q-133): lớp Toán lớp chung đếm theo em ở nhánh dưới.
     where not app.is_math_group_class(k.subject_code, k.class_type_code)
       and date_trunc('month', c.expected_end_date)::date = p_month
       and (p_branches is null or c.branch_id = any (p_branches))
       and not exists (select from app.upsale_ticket t where t.student_id = c.student_id and t.class_id = c.class_id
                         and (t.closed_at is null or date_trunc('month', t.expected_end_date)::date = p_month))
    union all
    -- Mig 963 (Q-133): em có lớp Toán lớp chung đến hạn (lớp hết sớm hơn rơi vào tháng) mà chưa có phiếu: MỘT dòng mỗi em, cơ sở tiếp nhận.
    select s.branch_id, 'CHUA_CO'
      from (select c.student_id, min(c.expected_end_date) as d, array_agg(c.class_id) as classes
              -- Tốc độ (Chat 19:38) và ca chéo cơ sở (Tester 19:42): lấy học sinh có cơ sở TIẾP NHẬN thuộc p_branches trước, rồi tính
              -- lớp của các em ở mọi cơ sở (cơ sở của các ghi danh đang học của các em), không tính cả hệ thống.
              from app.bckd_e_cands(case when p_branches is null then null::uuid[] else array(
                     select distinct e.branch_id from app.student st join app.enrollment e on e.student_id = st.id
                      where st.branch_id = any (p_branches) and e.status_code in ('DA_XEP_LOP', 'DANG_HOC')) end) c
              join app.class k on k.id = c.class_id and not k.is_demo
             where app.is_math_group_class(k.subject_code, k.class_type_code)
             group by c.student_id) m
      join app.student s on s.id = m.student_id
     where date_trunc('month', m.d)::date = p_month
       and (p_branches is null or s.branch_id = any (p_branches))
       -- Phiếu của em ở một lớp Toán chung: phiếu theo em (qua upsale_ticket_class) hoặc phiếu theo lớp cũ (class_id).
       and not exists (select from app.upsale_ticket t
                        where t.student_id = m.student_id
                          and (t.class_id = any (m.classes)
                               or exists (select from app.upsale_ticket_class tc where tc.ticket_id = t.id and tc.class_id = any (m.classes)))
                          and (t.closed_at is null or date_trunc('month', t.expected_end_date)::date = p_month)))
  select r.branch_id,
         count(*) filter (where r.outcome = 'CHOT'), count(*) filter (where r.outcome in ('MAT', 'QUA_HAN')),
         count(*) filter (where r.outcome = 'DUNG'), count(*) filter (where r.outcome = 'MO'),
         count(*) filter (where r.outcome = 'CHUA_CO')
    from rows r
   group by grouping sets ((r.branch_id), ());
$$;

-- bckd_e_m10: bản 20261222000929_bckd_hieu_nang_tai_tuc_lop.sql, chỉ đổi chỗ ghi «Mig 963».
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
      select t.*, app.bckd_e_student_attend(t.student_id, t.class_id, t.expected_end_date - v_win, t.expected_end_date) as att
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

-- bckd_t1_m17: bản 20261222000960_bckd_dem_lop_theo_nhom.sql, chỉ đổi chỗ ghi «Mig 963».
create or replace function app.bckd_t1_m17(p_branches uuid[])
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  with td as (select (now() at time zone 'Asia/Ho_Chi_Minh')::date as d),
       -- Lớp đang chạy (cùng luật QUY_MO_LOP, mig 918): Đã duyệt, có ít nhất một em đang học ngày chốt, không phải lớp mẫu.
       cls as (select distinct c.id, c.branch_id, coalesce(c.group_id, c.id) as unit_id
                 from td cross join lateral app.bckd_e_active(p_branches, array[td.d]) a
                 join app.class c on c.id = a.class_id
                where c.status_code = 'DA_DUYET' and not c.is_demo),
       fill as (select f.class_id, f.bucket from td cross join lateral app.bckd_e_fill(p_branches, td.d) f),
       -- Cửa sổ chuyên cần theo từng cơ sở: một lần gọi mỗi cơ sở (không theo lớp).
       att as (select a.class_id, app.bckd_pct(sum(a.present), sum(a.marked)) as pct
                 from td cross join unnest(p_branches) as b(id)
                 cross join lateral app.bckd_e_attend(array[b.id], td.d - app.get_setting_int('bc_attend_window_days', b.id)::integer, td.d) a
                group by a.class_id),
       rn as (select t.class_id, app.bckd_pct(count(*) filter (where t.outcome = 'CHOT'), count(*)) as pct, count(*) as n
                from td cross join lateral app.bckd_e_ticket_classes(p_branches) t
               where t.outcome in ('CHOT', 'MAT', 'QUA_HAN')
                 and t.end_date between (td.d - make_interval(months => app.get_setting_int('bc_potential_months', t.branch_id)::integer))::date and td.d
               group by t.class_id),
       rc as (select c.branch_id, c.unit_id,
                    coalesce(f.bucket = 'VANG', false) as fill_bad,
                    coalesce(app.bckd_rate_status(att.pct, null::integer, app.get_setting_int('bc_attend_good_pct', c.branch_id),
                                                  app.get_setting_int('bc_attend_bad_pct', c.branch_id), true, c.branch_id) = 'XAU', false) as attend_bad,
                    coalesce(app.bckd_rate_status(rn.pct, rn.n::integer, app.get_setting_int('bc_renew_good_pct', c.branch_id),
                                                  app.get_setting_int('bc_renew_bad_pct', c.branch_id), true, c.branch_id) = 'XAU', false) as renew_bad
               from cls c
               left join fill f on f.class_id = c.id
               left join att on att.class_id = c.id
               left join rn on rn.class_id = c.id),
       -- Mig 960 (Q-130): một nhóm lớp (Đại + Hình) là MỘT lớp cần chú ý nếu lớp nào trong nhóm có vấn đề; lớp không có nhóm như cũ.
       r as (select rc.branch_id, bool_or(rc.fill_bad) as fill_bad, bool_or(rc.attend_bad) as attend_bad, bool_or(rc.renew_bad) as renew_bad
               from rc group by rc.branch_id, rc.unit_id),
       g as (select b.id as branch_id, count(r.branch_id) as total,
                    count(r.branch_id) filter (where r.fill_bad or r.attend_bad or r.renew_bad) as bad,
                    count(r.branch_id) filter (where r.fill_bad) as fill_bad, count(r.branch_id) filter (where r.attend_bad) as attend_bad,
                    count(r.branch_id) filter (where r.renew_bad) as renew_bad
               from unnest(p_branches) with ordinality as b(id, ord)
               left join r on r.branch_id = b.id
              group by b.id, b.ord)
  select app.bckd_e_pack('T1', (select coalesce(sum(g.bad), 0) from g), null, (select coalesce(sum(g.total), 0) from g)::bigint, null,
           (select jsonb_agg(jsonb_build_object('branch_id', g.branch_id, 'value', g.bad, 'total', g.total, 'fill_bad', g.fill_bad,
                                                'attend_bad', g.attend_bad, 'renew_bad', g.renew_bad)
                             order by array_position(p_branches, g.branch_id)) from g),
           null, null, null);
$$;

-- report_class_table: bản 20261222000960_bckd_dem_lop_theo_nhom.sql, chỉ đổi chỗ ghi «Mig 963».
create or replace function app.report_class_table(p_branch uuid, p_limit integer default 50, p_offset integer default 0,
                                                   p_class_kind text default null)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_branches uuid[] := app.bckd_scope('T2', p_branch);
  v_today date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
  v_win_from date := (now() at time zone 'Asia/Ho_Chi_Minh')::date - app.get_setting_int('bc_attend_window_days', p_branch)::integer;
  v_renew_from date := ((now() at time zone 'Asia/Ho_Chi_Minh')::date - make_interval(months => app.get_setting_int('bc_potential_months')::integer))::date;
  v_limit integer := least(greatest(coalesce(p_limit, 50), 1), 100); -- allow-number: phân trang mặc định 50, tối đa 100 (luật Hiệu năng)
begin
  -- Mig 936 (Q-118): lọc Lớp nhóm (NHOM) / Kèm riêng (RIENG); trống là mọi lớp.
  if p_class_kind is not null and p_class_kind not in ('NHOM', 'RIENG') then
    perform app.raise_error('HMT_BAO_CAO_LOAI_LOP_SAI', 'Loại lớp không hợp lệ: chọn Lớp nhóm hoặc Kèm riêng.');
  end if;
  return (
    -- Mig 930: em đang học hôm nay tính MỘT lần (trước đây gọi lại app.bckd_e_active cho từng lớp thiếu số lấp đầy).
    with act as materialized (select a.class_id, a.student_id from app.bckd_e_active(v_branches, array[v_today]) a),
    -- Luật mig 930 (Chat 05:24 22/12): bảng lớp CÙNG tập với thẻ «Lớp đang chạy» (app.bckd_t2_head, M17 mig 923):
    -- Đã duyệt, không phải lớp mẫu, có ít nhất một em đang học hôm nay. Lớp chưa có hay không còn em nào không vào bảng.
    cls as (
      select c.id, c.code, c.grade_code, c.class_type_code, c.max_students as class_max, g.display_name as group_name,
             coalesce(c.group_id, c.id) as unit_id
        from app.class c
        left join app.class_group g on g.id = c.group_id
       where c.branch_id = any (v_branches) and c.status_code = 'DA_DUYET' and not c.is_demo
         and exists (select from act where act.class_id = c.id)
         -- Mig 936 (Q-118): kèm riêng là loại lớp LR (cùng luật QUY_MO_LOP, mig 918).
         and (p_class_kind is null or (c.class_type_code = 'LR') = (p_class_kind = 'RIENG'))),
    fill as (select * from app.bckd_e_fill(v_branches, v_today)),
    att as (select a.class_id, app.bckd_pct(sum(a.present), sum(a.marked)) as pct, sum(a.marked) as n
              from app.bckd_e_attend(v_branches, v_win_from, v_today) a group by a.class_id),
    hw as (select h.class_id, app.bckd_pct(sum(h.done_count), sum(h.required_count)) as pct
             from report.homework_summary h
            where h.branch_id = any (v_branches) and h.month_start >= date_trunc('month', v_win_from)::date group by h.class_id),
    rn as (select t.class_id, app.bckd_pct(count(*) filter (where t.outcome = 'CHOT'), count(*)) as pct, count(*) as n
             from app.bckd_e_ticket_classes(v_branches) t
            where t.outcome in ('CHOT', 'MAT', 'QUA_HAN') and t.end_date between v_renew_from and v_today group by t.class_id),
    tc as (select s.class_id, string_agg(distinct u.display_name, ', ') as teacher_name
             from app.class_slot s join app.user_account u on u.id = s.teacher_id
            where s.is_active and s.class_id in (select cls.id from cls)
            group by s.class_id),
    r as (
      select c.id, c.code, c.group_name, tc.teacher_name, c.grade_code, c.class_type_code,
             coalesce(f.students, (select count(distinct act.student_id) from act where act.class_id = c.id)) as students,
             coalesce(f.max_students, c.class_max) as max_students, f.fill_pct, f.bucket, att.pct as attend_pct, hw.pct as homework_pct,
             rn.pct as renew_pct, rn.n as renew_n,
             app.bckd_rate_status(att.pct, null::integer, app.get_setting_int('bc_attend_good_pct', p_branch), app.get_setting_int('bc_attend_bad_pct', p_branch), true, p_branch) as attend_status,
             app.bckd_rate_status(rn.pct, rn.n::integer, app.get_setting_int('bc_renew_good_pct', p_branch), app.get_setting_int('bc_renew_bad_pct', p_branch), true, p_branch) as renew_status
        from cls c left join fill f on f.class_id = c.id left join att on att.class_id = c.id
        left join hw on hw.class_id = c.id left join rn on rn.class_id = c.id left join tc on tc.class_id = c.id),
    s as (
      select r.*, (case when r.bucket = 'VANG' then 1 else 0 end + case when r.attend_status = 'XAU' then 1 else 0 end
                   + case when r.renew_status = 'XAU' then 1 else 0 end) as bad_count
        from r)
    select jsonb_build_object(
      -- Mig 960 (Q-130, Tester 16:23): total đếm lớp theo nhóm (Đại + Hình là một lớp); bảng vẫn mỗi lớp một dòng (8A1-Đ, 8A1-H),
      -- row_total là số dòng để giao diện phân trang.
      'total', (select count(distinct cls.unit_id) from cls),
      'row_total', (select count(*) from s),
      'rows', coalesce((select jsonb_agg(to_jsonb(p) order by p.bad_count desc, p.attend_pct nulls last, p.code)
                          from (select * from s order by s.bad_count desc, s.attend_pct nulls last, s.code limit v_limit offset greatest(coalesce(p_offset, 0), 0)) p), '[]')));
end;
$$;

revoke all on function app.bckd_e_tickets(uuid[]), app.bckd_e_ticket_classes(uuid[]), app.upsale_has_math_line(uuid),
  app.upsale_class_renewed(uuid, uuid), app.upsale_math_agg(), app.upsale_math_refresh(), app.upsale_math_generate(),
  app.create_upsale_math_ticket(app.student, app.class, text), app.is_math_group_class(text, text)
  from public, anon, authenticated;

-- Dọn dữ liệu theo cơ sở (mig 852): bảng mới có branch_id phải được phân loại; xoá cùng phiếu tái tục (pha 1).
insert into app.purge_scope (table_name, action, phase) values ('app.upsale_ticket_class'::regclass, 'XOA', 1);

select set_config('hmt.migration', '', false);
