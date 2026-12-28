-- Mig 1130 (thư Chat 19:31, duyệt hướng 19:55 28/12; Migrate 19:14 dừng việc huỷ 2 ghi danh CS5): huỷ ghi danh NẠP NHẦM.
-- Trước đây ghi danh nạp sai chỉ có Dừng học hoặc Hoàn phí, cả hai làm sai báo cáo (số dừng, tiền hoàn). Lần nạp chính thức cần đường lui
-- (QUY-TRINH 2.7 cấm vá tay).
-- Căn cứ: spec 03 «Không xoá cứng ... Chỉ Admin xoá bản ghi nhập nhầm, vẫn có nhật ký»; cơ chế cờ hmt.hard_delete của app.admin_hard_delete.
-- «Như chưa nạp» = xoá đúng các dòng lần nạp ghi danh đã sinh (app.import_one_enrollment_one): ghi danh, dòng xếp lớp, dòng sổ giờ đầu kỳ,
-- phiếu dừng do nạp sinh, dòng đối chiếu file cũ, đơn đầu kỳ (đơn, dòng, sự kiện), thông báo và hẹn ẩn trỏ tới ghi danh, đơn; cơ hội L8D
-- mà lần nạp đã chuyển L8C thì trả về L8D (Ra soát 20:08).
-- Không thêm tình trạng «Huỷ»: hàng trăm hàm đọc app.enrollment, tình trạng mới sẽ lọt vào đếm và báo cáo.
-- Mã GD, DH đã cấp để trống số (Chat chốt 19:55); mã đã bỏ ghi ở app.legacy_enrollment_void_log.
-- Học sinh, phụ huynh, lớp không đụng (nạp ở tab khác). Không sinh dừng học, tiền hoàn, thông báo.
-- Hàm:
--   app.legacy_enrollment_void_opps(id)      (nội bộ) cơ hội L8D lần nạp đã chuyển L8C (mig 850), để trả về.
--   app.legacy_enrollment_void_blockers(id)  (nội bộ) các luật chặn của một ghi danh.
--   app.legacy_enrollment_void_preview(ids)  Quản trị xem trước, chỉ đọc.
--   app.legacy_enrollment_void(ids, lý do)    Quản trị làm thật: khoá dòng, kiểm lại luật trong cùng giao dịch, cả lô hoặc không gì.

-- ---------------------------------------------------------------------------
-- 1. Nhật ký huỷ nạp nhầm
-- ---------------------------------------------------------------------------
create table app.legacy_enrollment_void_log (
  id uuid primary key default gen_random_uuid(),
  -- Ghi danh đã xoá: không khoá ngoại (dòng gốc không còn).
  enrollment_id uuid not null,
  enrollment_code text not null,
  -- Đơn đầu kỳ đã xoá cùng (ghi danh không có đơn thì trống).
  order_code text,
  legacy_ref text not null,
  -- Cơ sở của ghi danh: để công cụ dọn staging xoá theo cơ sở.
  branch_id uuid not null references app.branch (id),
  reason text not null check (btrim(reason) <> ''),
  -- Bản chụp mọi dòng đã xoá, theo bảng. Có tên học sinh: chỉ Quản trị đọc.
  snapshot jsonb not null,
  created_at timestamptz not null default now(),
  created_by uuid,
  updated_at timestamptz not null default now(),
  updated_by uuid
);
comment on table app.legacy_enrollment_void_log is
  'Mig 1130: mỗi ghi danh nạp nhầm đã huỷ một dòng (mã đã bỏ, lý do, người, lúc, bản chụp các dòng đã xoá). Chỉ thêm; chỉ Quản trị đọc; ghi qua app.legacy_enrollment_void.';
-- Chỉ mục (lý do): tra lại một ghi danh đã huỷ theo id cũ.
create index legacy_enrollment_void_log_enrollment_idx on app.legacy_enrollment_void_log (enrollment_id);
-- Chỉ mục (lý do): công cụ dọn một cơ sở ở staging lọc theo branch_id.
create index legacy_enrollment_void_log_branch_idx on app.legacy_enrollment_void_log (branch_id);
select app.apply_standard('app.legacy_enrollment_void_log');

-- RLS: chỉ Quản trị đọc (Chat 19:55 ý b). Không ai ghi thẳng.
alter table app.legacy_enrollment_void_log enable row level security;
revoke all on app.legacy_enrollment_void_log from public, anon, authenticated;
create policy legacy_enrollment_void_log_admin_read on app.legacy_enrollment_void_log for select to authenticated
  using ((select app.has_permission('ADMIN', 'XEM')));
grant select on app.legacy_enrollment_void_log to authenticated;
insert into app.purge_scope (table_name, action, phase) values ('app.legacy_enrollment_void_log'::regclass, 'XOA', 1);

-- ---------------------------------------------------------------------------
-- 2a. Cơ hội L8D đã bị lần nạp đổi sang L8C (Ra soát 20:08)
-- ---------------------------------------------------------------------------
-- app.legacy_enrollment_void_opps: các cơ hội mà trigger mig 850 (opp_l8d_close_by_opening) đã chuyển L8D sang L8C khi chèn dòng đơn đầu kỳ
-- cho em của ghi danh này. Nhận ra bằng ghi chú hệ thống đúng câu của mig 850, cùng thời điểm (cùng giao dịch) với dòng đơn đầu kỳ.
-- revert: không em nào của cơ hội còn đơn đầu kỳ chưa huỷ (không tính các ghi danh cùng lô p_batch) thì phải trả về L8D.
-- movable: người dùng chưa sửa cơ hội sau lần nạp đó (vẫn L8 · L8C, không dừng chăm sóc, không có lịch sử, dòng sửa mới).
-- Ai gọi: chỉ các hàm của mig này.
create or replace function app.legacy_enrollment_void_opps(p_id uuid, p_batch uuid[] default '{}')
returns table (opportunity_id uuid, note_id uuid, revert boolean, movable boolean)
language sql
stable
security definer
set search_path to ''
as $$
  with e as (select x.id, x.student_id, x.order_line_id from app.enrollment x where x.id = p_id)
  select o.id, n.id,
         -- Ra soát 20:43: xét đơn đầu kỳ còn lại của MỌI em trong cơ hội (anh chị em), không chỉ em của ghi danh này.
         not exists (select from app.prospect_student ps2
                       join app.sales_order_line l2 on l2.student_id = ps2.student_id
                       join app.sales_order o2 on o2.id = l2.order_id
                      where ps2.opportunity_id = o.id and l2.opening_amount is not null and o2.is_opening and o2.status_code <> 'HUY'
                        and l2.id is distinct from e.order_line_id
                        and not exists (select from app.enrollment b where b.id = any (p_batch) and b.order_line_id = l2.id)),
         -- Người dùng chưa sửa cơ hội sau lần nạp (Chat 20:25): vẫn L8 · L8C, không dừng chăm sóc, không có lịch sử giai đoạn
         -- hay dòng sửa trong audit_log sau thời điểm của ghi chú mig 850.
         o.stage_code = 'L8' and o.substage_code = 'L8C' and o.care_status is distinct from 'lost'
         and not exists (select from app.opportunity_stage_history h where h.opportunity_id = o.id and h.changed_at > n.created_at)
         and not exists (select from app.audit_log a join app.audited_table t on t.id = a.table_id
                          where t.table_name = 'app.opportunity' and a.record_id = o.id and a.action = 'U' and a.at > n.created_at)
    from e
    join app.prospect_student ps on ps.student_id = e.student_id
    join app.opportunity o on o.id = ps.opportunity_id
    join app.note n on n.entity_type = 'OPPORTUNITY' and n.entity_id = o.id and n.is_system
                   and n.body = 'Hệ thống chuyển L8C: đã nạp đơn đầu kỳ cho em của cơ hội.'
                   -- Thời điểm dòng đơn đầu kỳ: của ghi danh này, hoặc của ghi danh đã huỷ trước của bất kỳ em nào trong cơ hội (bản chụp
                   -- nhật ký huỷ): trigger mig 850 chỉ chạy ở dòng đầu tiên trong các em của cơ hội.
                   and n.created_at in (
                     select l.created_at from app.sales_order_line l where l.id = e.order_line_id
                     union
                     select (v.snapshot -> 'sales_order_line' -> 0 ->> 'created_at')::timestamptz
                       from app.prospect_student ps3
                       join app.legacy_enrollment_void_log v on (v.snapshot -> 'enrollment' ->> 'student_id')::uuid = ps3.student_id
                      where ps3.opportunity_id = o.id and jsonb_array_length(v.snapshot -> 'sales_order_line') > 0);
$$;
revoke execute on function app.legacy_enrollment_void_opps(uuid, uuid[]) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- 2. Luật chặn của một ghi danh
-- ---------------------------------------------------------------------------
-- app.legacy_enrollment_void_blockers: các lý do không huỷ được, mỗi luật một mục {code, message}; rỗng là huỷ được.
-- Ai gọi: chỉ hai hàm dưới (không cấp cho người dùng). Đầu vào: id ghi danh. Thông báo không có tên, SĐT (Chat 19:55 ý b).
create or replace function app.legacy_enrollment_void_blockers(p_id uuid, p_batch uuid[] default '{}')
returns jsonb
language plpgsql
stable
security definer
set search_path to ''
as $$
declare
  e app.enrollment;
  o app.sales_order;
  v jsonb := '[]'::jsonb;
begin
  select * into e from app.enrollment where id = p_id;
  if e.id is null then
    return jsonb_build_array(jsonb_build_object('code', 'KHONG_TIM_THAY', 'message', 'Không tìm thấy ghi danh.'));
  end if;
  -- Luật: chỉ ghi danh nạp từ hệ cũ (có mã cũ).
  if nullif(btrim(coalesce(e.legacy_ref, '')), '') is null then
    v := v || jsonb_build_object('code', 'KHONG_PHAI_NAP', 'message', 'Ghi danh không do nạp dữ liệu cũ sinh ra.');
  end if;
  -- Luật: chưa điểm danh buổi nào.
  if exists (select from app.session_attendance a where a.enrollment_id = e.id) then
    v := v || jsonb_build_object('code', 'DA_DIEM_DANH', 'message', 'Ghi danh đã có điểm danh.');
  end if;
  -- Luật: sổ giờ chỉ có dòng đầu kỳ của lần nạp.
  if exists (select from app.hour_ledger h where h.enrollment_id = e.id and h.entry_type <> 'DAU_KY') then
    v := v || jsonb_build_object('code', 'SO_GIO_PHAT_SINH', 'message', 'Sổ giờ đã có dòng phát sinh sau khi nạp.');
  end if;
  -- Luật: đơn của ghi danh phải là đơn đầu kỳ chỉ của ghi danh này, chưa có phiếu thu, tiền vào, học trước trả sau, lịch đóng tiền.
  if e.order_id is not null then
    select * into o from app.sales_order where id = e.order_id;
    if not o.is_opening
       or exists (select from app.enrollment x where x.order_id = o.id and x.id <> e.id)
       or exists (select from app.sales_order_line l where l.order_id = o.id and l.id is distinct from e.order_line_id) then
      v := v || jsonb_build_object('code', 'DON_KHONG_DAU_KY', 'message', 'Đơn của ghi danh không phải đơn đầu kỳ riêng của ghi danh này.');
    end if;
    if exists (select from app.receipt r where r.order_id = o.id)
       or exists (select from app.money_in m where m.order_id = o.id)
       or exists (select from app.money_in_allocation m join app.sales_order_line l on l.id = m.order_line_id where l.order_id = o.id)
       or exists (select from app.order_pay_later p where p.order_id = o.id)
       or exists (select from app.sales_order_installment i where i.order_id = o.id)
       or exists (select from app.sales_order_line_discount d join app.sales_order_line l on l.id = d.line_id where l.order_id = o.id) then
      v := v || jsonb_build_object('code', 'DON_CO_PHAT_SINH', 'message', 'Đơn đầu kỳ đã có phiếu thu, tiền vào hoặc lịch đóng tiền.');
    end if;
  end if;
  -- Luật: không có phiếu, hồ sơ phát sinh sau nạp.
  if exists (select from app.ticket t where t.enrollment_id = e.id) then
    v := v || jsonb_build_object('code', 'CO_TICKET', 'message', 'Ghi danh đã có ticket.');
  end if;
  if exists (select from app.class_transfer t where t.enrollment_id = e.id) then
    v := v || jsonb_build_object('code', 'CO_CHUYEN_LOP', 'message', 'Ghi danh đã có phiếu chuyển lớp.');
  end if;
  if exists (select from app.enrollment_hold t where t.enrollment_id = e.id) then
    v := v || jsonb_build_object('code', 'CO_BAO_LUU', 'message', 'Ghi danh đã có phiếu bảo lưu.');
  end if;
  if exists (select from app.refund_request t where t.enrollment_id = e.id) then
    v := v || jsonb_build_object('code', 'CO_HOAN_PHI', 'message', 'Ghi danh đã có phiếu hoàn phí.');
  end if;
  if exists (select from app.customer_balance_entry t where t.enrollment_id = e.id) then
    v := v || jsonb_build_object('code', 'CO_SO_DU', 'message', 'Ghi danh đã có dòng số dư khách hàng.');
  end if;
  -- Phiếu dừng do nạp sinh (app.import_enrollment_stop_create): cùng giao dịch nạp với ghi danh (created_at, created_by trùng ghi danh,
  -- Chat 20:25, Ra soát 20:43), ghi chú «Nạp dữ liệu cũ», không ai duyệt tay. Phiếu khác thì chặn.
  if exists (select from app.enrollment_stop t where t.enrollment_id = e.id
              and not (t.created_at = e.created_at and t.created_by is not distinct from e.created_by
                       and t.note is not distinct from 'Nạp dữ liệu cũ' and t.manager_by is null and t.accountant_by is null)) then
    v := v || jsonb_build_object('code', 'CO_DUNG_HOC', 'message', 'Ghi danh đã có phiếu dừng học lập sau khi nạp.');
  end if;
  -- Ghi chú người dùng viết vào ghi danh hoặc đơn đầu kỳ.
  if exists (select from app.note n where not n.is_system and not n.is_cancelled
              and ((n.entity_type = 'ENROLLMENT' and n.entity_id = e.id) or (n.entity_type = 'SALES_ORDER' and n.entity_id = e.order_id))) then
    v := v || jsonb_build_object('code', 'CO_GHI_CHU', 'message', 'Ghi danh hoặc đơn đầu kỳ đã có ghi chú.');
  end if;
  -- Cơ hội lần nạp đã chuyển L8C mà sau đó đổi tiếp (hoặc đang dừng chăm sóc): không trả về L8D tự động được, để người làm tay.
  if exists (select from app.legacy_enrollment_void_opps(e.id, p_batch) x where x.revert and not x.movable) then
    v := v || jsonb_build_object('code', 'CO_CO_HOI_DA_SUA', 'message', 'Cơ hội của em đã được sửa sau khi nạp; xử lý tay trước.');
  end if;
  if exists (select from app.admin_approval_log t where t.entity_id in (e.id, e.order_id)) then
    v := v || jsonb_build_object('code', 'CO_DUYET', 'message', 'Ghi danh hoặc đơn đầu kỳ đã có nhật ký duyệt.');
  end if;
  return v;
end;
$$;
revoke execute on function app.legacy_enrollment_void_blockers(uuid, uuid[]) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- 3. Xem trước
-- ---------------------------------------------------------------------------
-- app.legacy_enrollment_void_preview: Quản trị xem trước, không ghi gì.
-- Ai gọi: ADMIN · Huỷ (như app.admin_hard_delete). Đầu vào: danh sách id ghi danh.
-- Kết quả: {rows: [{id, code, legacy_ref, branch_code, class_codes, opening_hours, order_code, opening_amount, can_void, blockers}], can_void_all}.
create or replace function app.legacy_enrollment_void_preview(p_ids uuid[])
returns jsonb
language plpgsql
stable
security definer
set search_path to ''
as $$
declare
  v_rows jsonb;
begin
  -- Luật: chỉ Quản trị.
  if not coalesce(app.has_permission('ADMIN', 'HUY'), false) then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Chỉ quản trị viên được huỷ ghi danh nạp nhầm.');
  end if;
  -- Luật: phải chọn ít nhất một ghi danh.
  if coalesce(cardinality(p_ids), 0) = 0 then
    perform app.raise_error('HMT_HUY_NAP_TRONG', 'Chưa chọn ghi danh nào.');
  end if;
  select coalesce(jsonb_agg(r order by r ->> 'code'), '[]'::jsonb) into v_rows
    from (
      select jsonb_build_object(
               'id', i.id,
               'code', e.code,
               'legacy_ref', e.legacy_ref,
               'branch_code', b.code,
               'class_codes', (select coalesce(jsonb_agg(c.code order by ec.start_date), '[]'::jsonb)
                                 from app.enrollment_class ec join app.class c on c.id = ec.class_id where ec.enrollment_id = e.id),
               'opening_hours', (select coalesce(sum(h.hours), 0) from app.hour_ledger h where h.enrollment_id = e.id and h.entry_type = 'DAU_KY'),
               'order_code', o.code,
               'opening_amount', (select coalesce(sum(l.opening_amount), 0) from app.sales_order_line l where l.order_id = o.id),
               'blockers', app.legacy_enrollment_void_blockers(i.id, p_ids),
               'can_void', jsonb_array_length(app.legacy_enrollment_void_blockers(i.id, p_ids)) = 0) as r
        from (select distinct unnest(p_ids) as id) i
        left join app.enrollment e on e.id = i.id
        left join app.branch b on b.id = e.branch_id
        left join app.sales_order o on o.id = e.order_id
    ) t;
  return jsonb_build_object('rows', v_rows,
                            'can_void_all', not exists (select from jsonb_array_elements(v_rows) x where not (x ->> 'can_void')::boolean));
end;
$$;
revoke execute on function app.legacy_enrollment_void_preview(uuid[]) from public, anon;
grant execute on function app.legacy_enrollment_void_preview(uuid[]) to authenticated;

-- ---------------------------------------------------------------------------
-- 4. Chụp và xoá một ghi danh (nội bộ)
-- ---------------------------------------------------------------------------
-- app.legacy_enrollment_void_one: chụp các dòng rồi xoá theo thứ tự khoá ngoại, ghi một dòng nhật ký. Ai gọi: chỉ app.legacy_enrollment_void
-- (đã kiểm quyền, khoá dòng, kiểm luật). Trả số dòng đã xoá theo bảng.
create or replace function app.legacy_enrollment_void_one(p_id uuid, p_reason text, p_batch uuid[])
returns jsonb
language plpgsql
security definer
set search_path to ''
as $$
declare
  e app.enrollment;
  v_order_code text;
  v_snapshot jsonb;
  v_counts jsonb := '{}'::jsonb;
  v_n integer;
  v_prev_mig text := coalesce(current_setting('hmt.migration', true), '');
begin
  select * into e from app.enrollment where id = p_id;
  select o.code into v_order_code from app.sales_order o where o.id = e.order_id;
  v_snapshot := jsonb_build_object(
    'enrollment', to_jsonb(e),
    'enrollment_class', (select coalesce(jsonb_agg(to_jsonb(x)), '[]'::jsonb) from app.enrollment_class x where x.enrollment_id = e.id),
    'hour_ledger', (select coalesce(jsonb_agg(to_jsonb(x)), '[]'::jsonb) from app.hour_ledger x where x.enrollment_id = e.id),
    'enrollment_stop', (select coalesce(jsonb_agg(to_jsonb(x)), '[]'::jsonb) from app.enrollment_stop x where x.enrollment_id = e.id),
    'legacy_enrollment_check', (select coalesce(jsonb_agg(to_jsonb(x)), '[]'::jsonb) from app.legacy_enrollment_check x where x.enrollment_id = e.id),
    'sales_order', (select to_jsonb(x) from app.sales_order x where x.id = e.order_id),
    'sales_order_line', (select coalesce(jsonb_agg(to_jsonb(x)), '[]'::jsonb) from app.sales_order_line x where x.order_id = e.order_id),
    'sales_order_event', (select coalesce(jsonb_agg(to_jsonb(x)), '[]'::jsonb) from app.sales_order_event x where x.order_id = e.order_id),
    'opportunity', (select coalesce(jsonb_agg(jsonb_build_object('id', o.id, 'stage_code', o.stage_code, 'substage_code', o.substage_code,
                                                                  'note', to_jsonb(n), 'revert', x.revert)), '[]'::jsonb)
                      from app.legacy_enrollment_void_opps(e.id, p_batch) x join app.opportunity o on o.id = x.opportunity_id join app.note n on n.id = x.note_id));

  -- Cờ xoá của app.admin_hard_delete (kèm lý do vào audit_log). Cờ hmt.migration chỉ bật trong hàm để qua khoá đơn đầu kỳ đã duyệt
  -- (như mig 928), trả lại ngay sau khi xoá.
  perform set_config('hmt.hard_delete', 'on', true);
  perform set_config('hmt.hard_delete_reason', 'Huỷ ghi danh nạp nhầm: ' || btrim(p_reason), true);
  perform set_config('hmt.migration', 'on', true);

  -- Cơ hội L8D mà lần nạp đã chuyển L8C (mig 850): em không còn đơn đầu kỳ khác thì trả về L8D, bỏ ghi chú hệ thống của lần nạp.
  -- Chỉ đổi nhóm con trong L8: ngày đổi giai đoạn giữ nguyên. Lịch sử giai đoạn chỉ thêm: thêm dòng L8C → L8D, hai dòng cũ giữ.
  update app.opportunity o set substage_code = 'L8D'
    from app.legacy_enrollment_void_opps(e.id, p_batch) x where x.revert and o.id = x.opportunity_id;
  get diagnostics v_n = row_count; v_counts := v_counts || jsonb_build_object('opportunity_l8d', v_n);
  delete from app.note n using app.legacy_enrollment_void_opps(e.id, p_batch) x where x.revert and n.id = x.note_id;
  delete from app.notification n where n.entity_id in (e.id, e.order_id);
  delete from app.work_snooze w where w.entity_id in (e.id, e.order_id);
  delete from app.note n where n.is_system and ((n.entity_type = 'ENROLLMENT' and n.entity_id = e.id)
                                                or (n.entity_type = 'SALES_ORDER' and n.entity_id = e.order_id));
  delete from app.enrollment_class x where x.enrollment_id = e.id;
  get diagnostics v_n = row_count; v_counts := v_counts || jsonb_build_object('enrollment_class', v_n);
  delete from app.hour_ledger x where x.enrollment_id = e.id;
  get diagnostics v_n = row_count; v_counts := v_counts || jsonb_build_object('hour_ledger', v_n);
  delete from app.enrollment_stop x where x.enrollment_id = e.id;
  get diagnostics v_n = row_count; v_counts := v_counts || jsonb_build_object('enrollment_stop', v_n);
  delete from app.legacy_enrollment_check x where x.enrollment_id = e.id;
  get diagnostics v_n = row_count; v_counts := v_counts || jsonb_build_object('legacy_enrollment_check', v_n);
  delete from app.enrollment x where x.id = e.id;
  if e.order_id is not null then
    delete from app.sales_order_event x where x.order_id = e.order_id;
    delete from app.sales_order_line x where x.order_id = e.order_id;
    delete from app.sales_order x where x.id = e.order_id;
    get diagnostics v_n = row_count; v_counts := v_counts || jsonb_build_object('sales_order', v_n);
  end if;

  perform set_config('hmt.migration', v_prev_mig, true);
  perform set_config('hmt.hard_delete', '', true);
  perform set_config('hmt.hard_delete_reason', '', true);

  insert into app.legacy_enrollment_void_log (enrollment_id, enrollment_code, order_code, legacy_ref, branch_id, reason, snapshot)
  values (e.id, e.code, v_order_code, e.legacy_ref, e.branch_id, btrim(p_reason), v_snapshot);
  return jsonb_build_object('id', e.id, 'code', e.code, 'order_code', v_order_code, 'deleted', v_counts);
end;
$$;
revoke execute on function app.legacy_enrollment_void_one(uuid, text, uuid[]) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- 5. Làm thật
-- ---------------------------------------------------------------------------
-- app.legacy_enrollment_void: Quản trị huỷ các ghi danh nạp nhầm. Ai gọi: ADMIN · Huỷ. Đầu vào: danh sách id ghi danh, lý do (bắt buộc).
-- Luật: khoá dòng ghi danh và đơn (for update) rồi kiểm lại mọi luật chặn trong cùng giao dịch, không tin kết quả xem trước (Chat 19:55 ý a);
-- một em vướng thì cả lô dừng, không huỷ nửa chừng. Kết quả: {voided: [{id, code, order_code, deleted}]}.
create or replace function app.legacy_enrollment_void(p_ids uuid[], p_reason text)
returns jsonb
language plpgsql
security definer
set search_path to ''
as $$
declare
  v_ids uuid[];
  v_bad jsonb;
  v_done jsonb := '[]'::jsonb;
  v_id uuid;
begin
  -- Luật: chỉ Quản trị.
  if not coalesce(app.has_permission('ADMIN', 'HUY'), false) then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Chỉ quản trị viên được huỷ ghi danh nạp nhầm.');
  end if;
  -- Luật: bắt buộc lý do.
  if p_reason is null or btrim(p_reason) = '' then
    perform app.raise_error('HMT_THIEU_LY_DO', 'Phải ghi lý do huỷ ghi danh nạp nhầm.');
  end if;
  select coalesce(array_agg(distinct x), '{}') into v_ids from unnest(p_ids) x where x is not null;
  -- Luật: phải chọn ít nhất một ghi danh.
  if cardinality(v_ids) = 0 then
    perform app.raise_error('HMT_HUY_NAP_TRONG', 'Chưa chọn ghi danh nào.');
  end if;

  -- Luật: khoá dòng trước khi kiểm, theo thứ tự id để hai lần gọi song song không khoá chéo.
  perform 1 from app.enrollment e where e.id = any (v_ids) order by e.id for update;
  perform 1 from app.sales_order o where o.id in (select e.order_id from app.enrollment e where e.id = any (v_ids)) order by o.id for update;
  -- Cơ hội L8C do lần nạp đổi (Ra soát 20:08): khoá để không ai đổi giai đoạn giữa lúc kiểm và lúc trả về L8D.
  perform 1 from app.opportunity o where o.id in (select x.opportunity_id from unnest(v_ids) i cross join lateral app.legacy_enrollment_void_opps(i, v_ids) x)
   order by o.id for update;

  -- Luật: kiểm lại trong giao dịch; vướng thì nêu mã ghi danh (hoặc id) kèm mã luật, không tên, SĐT.
  select jsonb_agg(jsonb_build_object('enrollment', coalesce(e.code, i::text), 'blockers', b.v) order by coalesce(e.code, i::text))
    into v_bad
    from unnest(v_ids) i
    left join app.enrollment e on e.id = i
    cross join lateral (select app.legacy_enrollment_void_blockers(i, v_ids) as v) b
   where jsonb_array_length(b.v) > 0;
  if v_bad is not null then
    perform app.raise_error('HMT_HUY_NAP_VUONG',
      'Không huỷ được, chưa huỷ em nào: ' || (select string_agg((x ->> 'enrollment') || ' (' ||
        (select string_agg(y ->> 'message', ' ') from jsonb_array_elements(x -> 'blockers') y) || ')', '; ')
        from jsonb_array_elements(v_bad) x));
  end if;

  foreach v_id in array v_ids loop
    v_done := v_done || app.legacy_enrollment_void_one(v_id, p_reason, v_ids);
  end loop;
  return jsonb_build_object('voided', v_done);
end;
$$;
revoke execute on function app.legacy_enrollment_void(uuid[], text) from public, anon;
grant execute on function app.legacy_enrollment_void(uuid[], text) to authenticated;
