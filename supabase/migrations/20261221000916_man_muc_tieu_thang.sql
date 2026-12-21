-- 12.11 (mig 916): dữ liệu cho màn Cấu hình › Mục tiêu tháng (canvas «HMT Mục tiêu tháng» MT01, MT02; Q-66, Q-89).
-- Màn lưu bằng app.save_sales_targets (mig 911), không đổi. Migration này chỉ thêm hai hàm đọc:
--   (1) app.get_sales_targets(tháng, cơ sở): danh sách nhân viên Tuyển sinh, CSKH của cơ sở + mục tiêu tháng đó
--       + mục tiêu tháng trước (để «Chép từ tháng trước») + số tháng trước đã đạt (chỉ tham khảo).
--   (2) app.list_sales_target_history(cơ sở, …): lịch sử thay đổi mục tiêu (ai, lúc nào, số cũ → số mới).
-- Không đổi bảng, không đổi ma trận quyền: quyền dùng phân hệ SALES_TARGET của mig 911
-- (Admin toàn hệ thống, Trưởng cơ sở cơ sở mình; vai trò khác không vào màn).
-- Không cần chỉ mục mới: sales_target_key_uidx (branch_id, target_month, …) phục vụ (1);
-- audit_log_record_idx (table_id, record_id, at) phục vụ (2), số dòng mục tiêu mỗi cơ sở nhỏ (nhân viên × 3 loại × tháng).

-- ---------------------------------------------------------------------------
-- (1) Đọc mục tiêu tháng của một cơ sở.
-- Ai gọi: người có quyền Mục tiêu tháng · Xem ở cơ sở đó.
-- Đầu vào: p_month (ngày bất kỳ trong tháng), p_branch_id.
-- Kết quả: jsonb {
--   month, prev_month (ngày 1), has_targets (tháng này đã có ô nào chưa), prev_has_targets,
--   last_saved_at, last_saved_by (lần lưu gần nhất của tháng này),
--   rows: [{ user_id, name, role_name, targets {HS_MOI, DS_MOI, DS_TAI_TUC} (null = chưa đặt),
--            prev_targets {…} (mục tiêu tháng trước), achieved {hs_moi, ds_moi, ds_tai_tuc} (tháng trước đã đạt) }]
-- }
-- Luật:
--   Q-66: danh sách là nhân viên Tuyển sinh (SALES) và CSKH đang làm ở cơ sở (cơ sở chính hoặc thành viên),
--         tài khoản không khoá; người mới vào trong tháng tự có dòng. Người đã có mục tiêu tháng này mà nay
--         không còn ở danh sách vẫn hiện (để thấy và sửa số đã đặt).
--   Q-89: «đã đạt» tháng trước tính từ report.sales_revenue (mig 912, đơn đã duyệt theo ngày duyệt, bỏ đơn đầu kỳ, đơn mẫu):
--         HS mới = số dòng ghi danh của đơn Mới; DS mới = tổng tiền đơn Mới; DS tái tục = tổng tiền đơn Tái tục;
--         theo nhân sự phụ trách đơn (staff_id). Chỉ để tham khảo, không lưu.
-- ---------------------------------------------------------------------------
create or replace function app.get_sales_targets(p_month date, p_branch_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_month date := date_trunc('month', p_month)::date;
  v_prev date := (date_trunc('month', p_month) - interval '1 month')::date;
  v_result jsonb;
begin
  -- Luật quyền: Mục tiêu tháng · Xem ở đúng cơ sở.
  perform app.assert_can('SALES_TARGET', 'XEM', p_branch_id);
  if p_month is null then
    perform app.raise_error('HMT_THIEU_THONG_TIN', 'Chọn tháng của mục tiêu.');
  end if;

  with staff as (
    -- Luật Q-66: nhân viên Tuyển sinh, CSKH đang làm ở cơ sở.
    select u.id
      from app.user_account u
     where not u.is_locked and u.student_code is null and u.parent_code is null
       and exists (select from app.user_role r where r.user_id = u.id and r.is_active and r.role_code in ('SALES', 'CSKH'))
       and (u.branch_id = p_branch_id
            or exists (select from app.branch_member m where m.user_id = u.id and m.branch_id = p_branch_id and m.is_active))
    union
    -- Người đã có mục tiêu tháng này ở cơ sở (kể cả đã đổi vai trò, chuyển cơ sở).
    select t.user_id from app.sales_target t where t.branch_id = p_branch_id and t.target_month = v_month
  ),
  tgt as (
    select t.user_id, t.target_month, jsonb_object_agg(t.kind, t.value) as vals
      from app.sales_target t
     where t.branch_id = p_branch_id and t.target_month in (v_month, v_prev)
     group by t.user_id, t.target_month
  ),
  done as (
    -- Luật Q-89: số đã đạt tháng trước, theo nhân sự phụ trách đơn.
    select s.staff_id,
           coalesce(sum(s.line_count) filter (where s.sale_kind = 'MOI'), 0)::bigint as hs_moi,
           coalesce(sum(s.total_amount) filter (where s.sale_kind = 'MOI'), 0)::bigint as ds_moi,
           coalesce(sum(s.total_amount) filter (where s.sale_kind = 'TAI_TUC'), 0)::bigint as ds_tai_tuc
      from report.sales_revenue s
     where s.branch_id = p_branch_id
       and s.approved_on >= v_prev and s.approved_on < v_month
     group by s.staff_id
  ),
  rows as (
    select st.id as user_id,
           app.staff_display_name(st.id) as name,
           (select ro.name from app.user_role r join app.role ro on ro.code = r.role_code
             where r.user_id = st.id and r.is_active and r.role_code in ('SALES', 'CSKH')
             order by ro.sort_order limit 1) as role_name,
           (select vals from tgt where tgt.user_id = st.id and tgt.target_month = v_month) as targets,
           (select vals from tgt where tgt.user_id = st.id and tgt.target_month = v_prev) as prev_targets,
           jsonb_build_object('hs_moi', coalesce(d.hs_moi, 0), 'ds_moi', coalesce(d.ds_moi, 0),
                              'ds_tai_tuc', coalesce(d.ds_tai_tuc, 0)) as achieved
      from staff st
      left join done d on d.staff_id = st.id
  ),
  last_save as (
    select t.updated_at, t.updated_by
      from app.sales_target t
     where t.branch_id = p_branch_id and t.target_month = v_month
     order by t.updated_at desc
     limit 1
  )
  select jsonb_build_object(
           'month', v_month,
           'prev_month', v_prev,
           'has_targets', exists (select from app.sales_target t where t.branch_id = p_branch_id and t.target_month = v_month),
           'prev_has_targets', exists (select from app.sales_target t where t.branch_id = p_branch_id and t.target_month = v_prev),
           'last_saved_at', (select updated_at from last_save),
           'last_saved_by', (select app.staff_display_name(updated_by) from last_save),
           'rows', coalesce((select jsonb_agg(to_jsonb(r) order by r.name, r.user_id) from rows r), '[]'::jsonb))
    into v_result;
  return v_result;
end;
$$;
revoke execute on function app.get_sales_targets(date, uuid) from public, anon;
grant execute on function app.get_sales_targets(date, uuid) to authenticated;

-- ---------------------------------------------------------------------------
-- (2) Lịch sử thay đổi mục tiêu của một cơ sở (nút «Lịch sử thay đổi» trên màn).
-- Ai gọi: người có quyền Mục tiêu tháng · Xem ở cơ sở đó.
-- Đầu vào: p_branch_id; p_limit, p_offset phân trang (mặc định, tối đa theo tham số list_page_size_*).
-- Kết quả: jsonb { total, rows: [{ id, at, actor_name, target_month, staff_name, kind, old_value, new_value }] },
--          mới nhất lên đầu.
-- Luật: mỗi lần đặt hoặc đổi một ô là một dòng (nhật ký ghi theo dòng app.sales_target).
--   Lần đặt đầu (I) chưa có số cũ; số mới = giá trị lúc tạo (= số cũ của lần đổi kế tiếp, không có thì giá trị hiện tại).
-- ---------------------------------------------------------------------------
create or replace function app.list_sales_target_history(
  p_branch_id uuid, p_limit integer default null, p_offset integer default 0)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_limit integer := least(greatest(coalesce(p_limit, app.get_setting_int('list_page_size_default')), 1),
                           app.get_setting_int('list_page_size_max'));
  v_offset integer := greatest(coalesce(p_offset, 0), 0);
  v_table smallint;
  v_result jsonb;
begin
  -- Luật quyền: Mục tiêu tháng · Xem ở đúng cơ sở.
  perform app.assert_can('SALES_TARGET', 'XEM', p_branch_id);
  select id into v_table from app.audited_table where table_name = 'app.sales_target';

  with ev as not materialized (
    select l.id, l.at, l.actor, t.target_month, t.user_id, t.kind,
           case when l.action = 'U' then l.changes -> 'value' ->> 0 end as old_value,
           case when l.action = 'U' then l.changes -> 'value' ->> 1
                else coalesce((select n.changes -> 'value' ->> 0
                                 from app.audit_log n
                                where n.table_id = v_table and n.record_id = l.record_id and n.action = 'U'
                                  and n.changes ? 'value' and (n.at, n.id) > (l.at, l.id)
                                order by n.at, n.id
                                limit 1),
                              t.value::text) end as new_value
      from app.audit_log l
      join app.sales_target t on t.id = l.record_id
     where l.table_id = v_table
       and t.branch_id = p_branch_id
       and (l.action = 'I' or (l.action = 'U' and l.changes ? 'value'))
  ),
  page as (select * from ev order by ev.at desc, ev.id desc limit v_limit offset v_offset)
  select jsonb_build_object(
           'total', (select count(*) from ev),
           'rows', coalesce(jsonb_agg(jsonb_build_object(
             'id', p.id, 'at', p.at, 'actor_name', app.staff_display_name(p.actor),
             'target_month', p.target_month, 'staff_name', app.staff_display_name(p.user_id),
             'kind', p.kind, 'old_value', p.old_value, 'new_value', p.new_value)
             order by p.at desc, p.id desc), '[]'::jsonb))
    into v_result
    from page p;
  return v_result;
end;
$$;
revoke execute on function app.list_sales_target_history(uuid, integer, integer) from public, anon;
grant execute on function app.list_sales_target_history(uuid, integer, integer) to authenticated;
