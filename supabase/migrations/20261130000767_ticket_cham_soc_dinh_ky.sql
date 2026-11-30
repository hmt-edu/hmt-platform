-- Migration 767 (Code B, 30/11/2026, thẻ B-30-31, Chat cấp số 22:58, anh chốt «làm luôn tab Chăm sóc»): ticket chăm sóc định kỳ (R-CRM-30)
-- cho tab «Chăm sóc» của hồ sơ học sinh (canvas 9933 KH05_cham_soc).
-- Làm gì: (1) loại ticket mới CSK «Chăm sóc định kỳ» (mã chứng từ CSK-<CS>-<YYMM>-<STT>; không dùng «CS» để khỏi lẫn mã cơ sở CS1),
--   nhóm CSK_01 / nhóm con CSK_01_01, cột kỳ chăm sóc (ngày đầu tháng), mỗi học sinh một ticket mỗi kỳ (trừ ticket đã huỷ);
--   tham số care_due_day (hạn xử lý: ngày trong tháng của kỳ, mặc định 15, ghi đè theo cơ sở);
-- (2) app.list_student_care_tickets: bảng tab Chăm sóc (Kỳ, Người phụ trách, Cơ sở, Hạn, Trạng thái, Tóm tắt phản hồi, Hài lòng) + kỳ quá hạn;
-- (3) app.create_care_ticket: tạo bằng tay một kỳ; app.record_care_result: ghi tóm tắt, điểm hài lòng 1..5, hoàn thành (đóng ticket).
-- Chưa làm (sau demo): tự sinh ticket hàng tháng bằng pg_cron (R-CRM-30), ghi ở mô tả PR.
-- Quyền: đọc như app.get_student_summary nhưng không cho phạm vi Được phân công (giáo viên không thấy, R-GV-13) và cần Ticket · Xem;
--   tạo, ghi kết quả: CSKH hoặc Quản lý cơ sở của cơ sở ticket, Admin; người được giao ghi kết quả được.
-- Chỉ mục: ticket_care_period_idx (unique một ticket mỗi học sinh mỗi kỳ, cũng phục vụ đọc tab theo học sinh).
select set_config('hmt.migration', 'on', false);

-- (1) Loại, danh mục, cột, tham số.
alter table app.ticket drop constraint ticket_ticket_type_check;
alter table app.ticket add constraint ticket_ticket_type_check check (ticket_type in ('DN', 'KN', 'GV', 'CSK'));
alter table app.ticket_category drop constraint ticket_category_ticket_type_check;
alter table app.ticket_category add constraint ticket_category_ticket_type_check check (ticket_type in ('DN', 'KN', 'GV', 'CSK'));
alter table app.ticket_sla_rule drop constraint ticket_sla_rule_ticket_type_check;
alter table app.ticket_sla_rule add constraint ticket_sla_rule_ticket_type_check check (ticket_type in ('DN', 'KN', 'GV', 'CSK'));

alter table app.ticket add column care_period date;
alter table app.ticket add constraint ticket_care_period_check
  check ((ticket_type = 'CSK') = (care_period is not null) and (care_period is null or extract(day from care_period) = 1));
-- Chỉ mục (lý do): R-CRM-30 mỗi học sinh mỗi kỳ một ticket chăm sóc (trừ ticket đã huỷ); tab Chăm sóc đọc theo học sinh.
create unique index ticket_care_period_idx on app.ticket (student_id, care_period) where care_period is not null and status_code <> 'DA_HUY';
-- Luật #917 (R-GV-25): cột mới cấp quyền đọc theo cột cho authenticated và thêm vào app.ticket_rows_redacted.
grant select (care_period) on app.ticket to authenticated;

-- app.ticket_rows_redacted: chép nguyên bản migration 755, thêm t.care_period ở cuối (cột mới nằm cuối kiểu dòng app.ticket).
create or replace function app.ticket_rows_redacted()
returns setof app.ticket
language sql
stable
set search_path = ''
as $$
  select (t.id, t.code, t.ticket_type, t.branch_id, t.title, t.description, t.channel_code, t.category_code, t.priority_code, t.status_code, t.team_code, t.assignee_id, t.parent_id, t.sender_user_id, t.student_id, t.class_id, t.enrollment_id, null::uuid, t.related_ticket_id, null::smallint, t.resolution, t.cancel_reason, t.response_due_at, t.resolve_due_at, t.first_response_at, t.resolved_at, t.closed_at, t.paused_at, t.created_at, t.created_by, t.updated_at, t.updated_by, t.complaint_date, null::text, null::text, null::text, t.escalation_level, t.escalated_at, t.escalated_by, t.is_demo, t.session_id, t.care_period)::app.ticket from app.ticket t;
$$;


insert into app.catalog_item (catalog_code, code, name, sort_order) values ('DOC_TYPE', 'CSK', 'Ticket chăm sóc định kỳ', 8)
on conflict do nothing;
insert into app.ticket_category (code, name, kind, parent_code, ticket_type, nature_code, default_priority, business_type, resolve_hours_override,
                                 sort_order, default_team, requires_student) values
  ('CSK_01', 'Chăm sóc định kỳ', 'GROUP', null, 'CSK', null, null, null, null, 10, null, false),
  ('CSK_01_01', 'Chăm sóc hàng tháng', 'SUBGROUP', 'CSK_01', 'CSK', null, 'THUONG', null, null, 10, 'CSKH', true)
on conflict (code) do nothing;

insert into app.setting_def (key, name, value_type, unit, min_value, max_value, value, allow_branch_override, module, legacy_ref, description)
values ('care_due_day', 'Chăm sóc định kỳ: hạn xử lý (ngày trong tháng)', 'INT', 'ngày', 1, 28, '15', true, 'CSKH', null,
        'Ticket chăm sóc kỳ tháng M/YYYY có hạn xử lý vào cuối ngày này của tháng M (giờ Việt Nam). Giá trị tạm, anh cài giá trị thật ở màn Cấu hình.')
on conflict (key) do nothing;

-- Quyền đọc tab Chăm sóc (dùng chung cho hàm đọc và hàm ghi): như app.get_student_summary, KHÔNG cho phạm vi Được phân công
-- (giáo viên, trợ giảng không thấy, R-GV-13), cần thêm Ticket · Xem. Hàm trong.
create or replace function app.assert_student_care_read(p_student_id uuid)
returns app.student
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_scope text := app.permission_scope('STUDENT', 'XEM');
  s app.student;
begin
  select * into s from app.student where id = p_student_id;
  if s.id is null then
    perform app.raise_error('HMT_KHONG_TIM_THAY', 'Không tìm thấy học sinh.');
  end if;
  if v_scope is null or v_scope = 'DUOC_PHAN_CONG' or app.permission_scope('TICKET', 'XEM') is null
     or (v_scope <> 'TOAN_HE_THONG' and s.branch_id is distinct from app.current_branch_id()) then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền xem chăm sóc của học sinh này.');
  end if;
  return s;
end;
$$;
revoke execute on function app.assert_student_care_read(uuid) from public, anon, authenticated;

-- Người ghi được ticket chăm sóc ở một cơ sở: Admin; CSKH hoặc Quản lý cơ sở của đúng cơ sở đó. Hàm trong.
create or replace function app.can_write_care(p_branch_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select app.has_role_or_admin('{}')
      or (app.has_role_or_admin(array['CSKH', 'BRANCH_MANAGER']) and p_branch_id is not distinct from app.current_branch_id());
$$;
revoke execute on function app.can_write_care(uuid) from public, anon, authenticated;

-- Cơ sở có lớp chính của học sinh (R-CRM-30): lớp của ghi danh còn hiệu lực vào gần nhất (như get_student_summary); không có thì cơ sở của hồ sơ.
create or replace function app.student_care_branch(p_student_id uuid)
returns uuid
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce(
    (select c.branch_id
       from app.enrollment e join app.enrollment_class ec on ec.enrollment_id = e.id and ec.end_date is null join app.class c on c.id = ec.class_id
      where e.student_id = p_student_id and e.status_code in ('DA_XEP_LOP', 'DANG_HOC')
      order by ec.start_date desc, c.code limit 1),
    (select s.branch_id from app.student s where s.id = p_student_id));
$$;
revoke execute on function app.student_care_branch(uuid) from public, anon, authenticated;

-- (2) app.list_student_care_tickets: tab «Chăm sóc» của hồ sơ học sinh (KH05_cham_soc). Ai gọi: người xem được học sinh (không phải Được phân công)
-- và có Ticket · Xem. → {rows[{id, code, period, period_label, assignee_name, branch_code, due_at, status_code, status_name, overdue,
--    resolved_at, summary, satisfaction}], overdue{period_label, days, assignee_name, branch_code, due_at} | null}. Mới nhất trước.
create or replace function app.list_student_care_tickets(p_student_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_rows jsonb;
  v_over jsonb;
begin
  perform app.assert_student_care_read(p_student_id);
  with t as (
    select t.*, t.status_code not in ('DA_XU_LY', 'DA_DONG', 'DA_HUY') and t.resolve_due_at < now() as overdue
      from app.ticket t
     where t.student_id = p_student_id and t.ticket_type = 'CSK'
  )
  select coalesce(jsonb_agg(jsonb_build_object(
           'id', t.id, 'code', t.code, 'period', t.care_period, 'period_label', to_char(t.care_period, 'MM/YYYY'),
           'assignee_name', app.staff_display_name(t.assignee_id), 'branch_code', (select b.code from app.branch b where b.id = t.branch_id),
           'due_at', t.resolve_due_at, 'status_code', t.status_code,
           'status_name', (select ci.name from app.catalog_item ci where ci.catalog_code = 'TICKET_STATUS' and ci.code = t.status_code),
           'overdue', t.overdue, 'resolved_at', coalesce(t.resolved_at, t.closed_at), 'summary', t.resolution, 'satisfaction', t.satisfaction)
           order by t.care_period desc, t.created_at desc), '[]'::jsonb),
         (select jsonb_build_object('period_label', to_char(o.care_period, 'MM/YYYY'),
                                    'days', ((now() at time zone 'Asia/Ho_Chi_Minh')::date - (o.resolve_due_at at time zone 'Asia/Ho_Chi_Minh')::date),
                                    'assignee_name', app.staff_display_name(o.assignee_id),
                                    'branch_code', (select b.code from app.branch b where b.id = o.branch_id), 'due_at', o.resolve_due_at)
            from t o where o.overdue order by o.care_period desc limit 1)
    into v_rows, v_over
    from t;
  return jsonb_build_object('rows', v_rows, 'overdue', v_over);
end;
$$;
revoke execute on function app.list_student_care_tickets(uuid) from public, anon;
grant execute on function app.list_student_care_tickets(uuid) to authenticated;

-- (3a) app.create_care_ticket: tạo bằng tay ticket chăm sóc kỳ tháng của p_period (R-CRM-30). Ai gọi: Admin; CSKH, Quản lý cơ sở của cơ sở
-- có lớp chính. Người phụ trách: p_assignee_id hoặc người gọi. Hạn: cuối ngày care_due_day của tháng kỳ (giờ Việt Nam).
-- Lỗi: HMT_KHONG_CO_QUYEN; HMT_THIEU_THONG_TIN (học sinh chưa có phụ huynh); HMT_CHAM_SOC_TRUNG_KY (kỳ đã có ticket chưa huỷ). → {id, code}.
create or replace function app.create_care_ticket(p_student_id uuid, p_period date, p_assignee_id uuid default null)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  s app.student;
  v_period date := date_trunc('month', coalesce(p_period, (now() at time zone 'Asia/Ho_Chi_Minh')::date))::date;
  v_branch uuid;
  v_due timestamptz;
  v_code text;
  v_id uuid;
begin
  s := app.assert_student_care_read(p_student_id);
  v_branch := app.student_care_branch(s.id);
  if not app.can_write_care(v_branch) then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Chỉ CSKH, quản lý cơ sở có lớp chính của học sinh hoặc Admin tạo được ticket chăm sóc.');
  end if;
  if s.parent_id is null then
    perform app.raise_error('HMT_THIEU_THONG_TIN', 'Học sinh chưa có phụ huynh nên chưa tạo được ticket chăm sóc.');
  end if;
  -- Luật R-CRM-30: tháng đã có ticket chăm sóc (chưa huỷ) thì không tạo thêm.
  if exists (select from app.ticket t where t.student_id = s.id and t.care_period = v_period and t.status_code <> 'DA_HUY') then
    perform app.raise_error('HMT_CHAM_SOC_TRUNG_KY', 'Học sinh đã có ticket chăm sóc kỳ ' || to_char(v_period, 'MM/YYYY') || '.');
  end if;
  -- Hạn xử lý: cuối ngày care_due_day của tháng kỳ, tham số theo cơ sở.
  v_due := ((v_period + (app.get_setting_int('care_due_day', v_branch)::integer - 1) + 1)::timestamp at time zone 'Asia/Ho_Chi_Minh');
  v_code := app.issue_document_number('CSK', (select b.code from app.branch b where b.id = v_branch));
  insert into app.ticket (code, ticket_type, branch_id, title, description, channel_code, category_code, priority_code, parent_id, student_id,
                          assignee_id, team_code, care_period, response_due_at, resolve_due_at, status_code)
  values (v_code, 'CSK', v_branch, 'Chăm sóc kỳ ' || to_char(v_period, 'MM/YYYY') || ': ' || s.full_name, 'Ticket chăm sóc định kỳ hàng tháng (R-CRM-30).',
          'KHAC', 'CSK_01_01', 'THUONG', s.parent_id, s.id, coalesce(p_assignee_id, auth.uid()), 'CSKH', v_period, v_due, v_due, 'DA_GIAO')
  returning id into v_id;
  insert into app.ticket_event (ticket_id, branch_id, event_type, to_status) values (v_id, v_branch, 'TAO', 'DA_GIAO');
  return jsonb_build_object('id', v_id, 'code', v_code);
end;
$$;
revoke execute on function app.create_care_ticket(uuid, date, uuid) from public, anon;
grant execute on function app.create_care_ticket(uuid, date, uuid) to authenticated;

-- (3b) app.record_care_result: ghi kết quả một kỳ chăm sóc: tóm tắt, phản hồi (bắt buộc), điểm hài lòng 1..5 (tuỳ chọn), hoàn thành thì đóng ticket.
-- Ai gọi: người được giao; Admin; CSKH, Quản lý cơ sở của cơ sở ticket. Ticket đã đóng hoặc huỷ không ghi được.
-- Lỗi: HMT_KHONG_CO_QUYEN, HMT_THIEU_THONG_TIN, HMT_HAI_LONG_SAI, HMT_TICKET_DA_DONG. → {id, status_code}.
create or replace function app.record_care_result(p_ticket_id uuid, p_summary text, p_satisfaction integer default null, p_complete boolean default true)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  t app.ticket;
begin
  select * into t from app.ticket where id = p_ticket_id and ticket_type = 'CSK' for update;
  if t.id is null or not (auth.uid() is not distinct from t.assignee_id or app.can_write_care(t.branch_id)) then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không ghi được kết quả ticket chăm sóc này.');
  end if;
  if t.status_code in ('DA_DONG', 'DA_HUY') then
    perform app.raise_error('HMT_TICKET_DA_DONG', 'Ticket chăm sóc đã đóng hoặc đã huỷ.');
  end if;
  if nullif(btrim(coalesce(p_summary, '')), '') is null then
    perform app.raise_error('HMT_THIEU_THONG_TIN', 'Cần ghi tóm tắt, phản hồi của phụ huynh.');
  end if;
  if p_satisfaction is not null and p_satisfaction not between 1 and 5 then -- allow-number: thang hài lòng 1 đến 5 (R-CS-14)
    perform app.raise_error('HMT_HAI_LONG_SAI', 'Điểm hài lòng từ 1 đến 5.');
  end if;
  update app.ticket set resolution = btrim(p_summary), satisfaction = coalesce(p_satisfaction, satisfaction),
                        first_response_at = coalesce(first_response_at, now()),
                        resolved_at = case when p_complete then now() else resolved_at end
   where id = t.id;
  if p_complete then
    perform app.ticket_move_status(t.id, 'DA_DONG');
  elsif t.status_code in ('MOI', 'DA_GIAO') then
    perform app.ticket_move_status(t.id, 'DANG_XU_LY');
  end if;
  return jsonb_build_object('id', t.id, 'status_code', (select x.status_code from app.ticket x where x.id = t.id));
end;
$$;
revoke execute on function app.record_care_result(uuid, text, integer, boolean) from public, anon;
grant execute on function app.record_care_result(uuid, text, integer, boolean) to authenticated;
