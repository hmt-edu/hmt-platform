-- 12.3 (thư Chat 11:50 21/12, mức CAO, mig 911): MỤC TIÊU THÁNG cho Dashboard Tuyển sinh và Doanh số. Chỉ dữ liệu, chưa giao diện.
-- Quyết định: Q-66 (mục tiêu nhập theo TỪNG tư vấn viên, mỗi tháng một số; Trưởng cơ sở nhập ở Cài đặt; tổng cơ sở tự cộng),
--   Q-70 (ba số: học sinh tuyển mới, doanh số tuyển mới, doanh số tái tục), Q-71 (mục tiêu theo cơ sở → nhân sự).
-- Làm gì:
--  (1) Phân hệ quyền mới SALES_TARGET «Mục tiêu tháng»: Admin xem, sửa toàn hệ thống; Trưởng cơ sở xem, sửa cơ sở mình (qua app.save_permission_matrix).
--  (2) Bảng app.sales_target: (tháng, cơ sở, nhân sự, loại, giá trị); mỗi bộ (tháng, cơ sở, nhân sự, loại) một dòng. Khung chung (audit, không xoá cứng).
--  (3) Hàm app.save_sales_targets(tháng, cơ sở, danh sách): lưu nhiều ô một lần (thêm hoặc sửa); bỏ mục tiêu = đặt 0.
--  (4) View report.sales_target_branch: tổng theo tháng, cơ sở, loại (tự cộng từ nhân sự).
-- Loại là LUẬT LÕI (Q-70 chốt đúng ba số, dashboard tính theo từng loại) nên giữ bằng ràng buộc, không làm danh mục mở:
--   HS_MOI = số học sinh tuyển mới (đơn vị: học sinh); DS_MOI = doanh số tuyển mới (đồng); DS_TAI_TUC = doanh số tái tục (đồng). Giá trị bigint.

-- ---------------------------------------------------------------------------
-- (1) Phân hệ quyền
-- ---------------------------------------------------------------------------
-- Danh mục hệ thống chỉ thêm mục được khi chạy migration (cờ hmt.migration), tắt cờ ngay sau.
select set_config('hmt.migration', 'on', false);
insert into app.catalog_item (catalog_code, code, name, sort_order) values
  ('PERM_MODULE', 'SALES_TARGET', 'Mục tiêu tháng (học sinh mới, doanh số mới, doanh số tái tục)', 25);
select set_config('hmt.migration', '', false);

select app.save_permission_matrix(
  app.permission_current_version(),
  (select jsonb_agg(jsonb_build_object('role', v.role, 'module', 'SALES_TARGET', 'action', v.action, 'scope', v.scope))
     from (values
       ('ADMIN', 'XEM', 'TOAN_HE_THONG'),
       ('ADMIN', 'SUA', 'TOAN_HE_THONG'),
       ('BRANCH_MANAGER', 'XEM', 'CO_SO'),
       ('BRANCH_MANAGER', 'SUA', 'CO_SO')
     ) as v(role, action, scope)),
  'Mig 911 (Q-66, Q-70): phân hệ Mục tiêu tháng; Admin toàn hệ thống, Trưởng cơ sở cơ sở mình.');

-- ---------------------------------------------------------------------------
-- (2) Bảng mục tiêu
-- ---------------------------------------------------------------------------
create table app.sales_target (
  id uuid primary key default gen_random_uuid(),
  -- Ngày đầu tháng (giờ Việt Nam); hàm lưu tự đưa về ngày 1.
  target_month date not null check (extract(day from target_month) = 1),
  branch_id uuid not null references app.branch (id),
  user_id uuid not null references app.user_account (id),
  kind text not null check (kind in ('HS_MOI', 'DS_MOI', 'DS_TAI_TUC')),
  value bigint not null check (value >= 0),
  created_at timestamptz not null default now(),
  created_by uuid,
  updated_at timestamptz not null default now(),
  updated_by uuid
);
comment on table app.sales_target is
  'Mục tiêu tháng theo nhân sự (mig 911, Q-66, Q-70): HS_MOI số học sinh, DS_MOI và DS_TAI_TUC tiền đồng. Tổng cơ sở: report.sales_target_branch.';
-- Chỉ mục:
-- Luật mỗi (cơ sở, tháng, nhân sự, loại) một dòng; kiêm chỉ mục cho màn Cài đặt và view tổng lọc theo cơ sở, tháng (RLS lọc branch_id).
create unique index sales_target_key_uidx on app.sales_target (branch_id, target_month, user_id, kind);
-- Khoá ngoại user_id; dashboard xem mục tiêu của một nhân sự theo tháng.
create index sales_target_user_idx on app.sales_target (user_id, target_month);
select app.apply_standard('app.sales_target');

-- RLS: đọc theo phân hệ SALES_TARGET (toàn hệ thống, hoặc cơ sở mình); ghi chỉ qua hàm.
alter table app.sales_target enable row level security;
revoke all on app.sales_target from public, anon, authenticated;
create policy sales_target_read on app.sales_target for select to authenticated
  using (((select app.permission_scope('SALES_TARGET', 'XEM')) = 'TOAN_HE_THONG')
         or ((select app.permission_scope('SALES_TARGET', 'XEM')) = 'CO_SO' and branch_id = any ((select app.my_branch_ids())::uuid[])));
grant select on app.sales_target to authenticated;

-- Công cụ dọn dữ liệu một cơ sở (staging, mig 852): bảng có branch_id phải được phân loại; mục tiêu là dữ liệu của cơ sở → XOA.
insert into app.purge_scope (table_name, action, phase) values ('app.sales_target'::regclass, 'XOA', 1);

-- ---------------------------------------------------------------------------
-- (3) Lưu mục tiêu.
-- Ai gọi: người có quyền Mục tiêu tháng · Sửa ở cơ sở đó (Trưởng cơ sở cơ sở mình, Admin mọi cơ sở).
-- Đầu vào: p_month (ngày bất kỳ trong tháng), p_branch_id, p_rows = [{user_id, kind, value}, ...].
-- Kết quả: số ô đã ghi (thêm hoặc đổi giá trị). Ô giữ nguyên giá trị không ghi (không sinh nhật ký thừa).
-- Luật: Q-66 mỗi nhân sự, mỗi tháng, mỗi loại một số; bỏ mục tiêu = đặt 0 (không xoá cứng).
-- ---------------------------------------------------------------------------
create or replace function app.save_sales_targets(p_month date, p_branch_id uuid, p_rows jsonb)
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_month date := date_trunc('month', p_month)::date;
  v_row jsonb;
  v_user uuid;
  v_kind text;
  v_value bigint;
  v_count integer := 0;
  v_changed integer;
begin
  -- Luật quyền: Mục tiêu tháng · Sửa ở đúng cơ sở.
  perform app.assert_can('SALES_TARGET', 'SUA', p_branch_id);

  -- Luật: phải chọn tháng và có ít nhất một ô.
  if p_month is null then
    perform app.raise_error('HMT_THIEU_THONG_TIN', 'Chọn tháng của mục tiêu.');
  end if;
  if p_rows is null or jsonb_typeof(p_rows) <> 'array' or jsonb_array_length(p_rows) = 0 then
    perform app.raise_error('HMT_KHONG_CO_THAY_DOI', 'Chưa có ô mục tiêu nào để lưu.');
  end if;

  for v_row in select e from jsonb_array_elements(p_rows) e loop
    v_kind := v_row ->> 'kind';
    -- Luật Q-70: chỉ ba loại mục tiêu.
    if v_kind is null or v_kind not in ('HS_MOI', 'DS_MOI', 'DS_TAI_TUC') then
      perform app.raise_error('HMT_MUC_TIEU_SAI_LOAI', 'Loại mục tiêu phải là học sinh mới, doanh số mới hoặc doanh số tái tục.');
    end if;

    -- Luật: giá trị là số nguyên không âm (để trống coi như 0).
    if coalesce(v_row ->> 'value', '') !~ '^[0-9]*$' then
      perform app.raise_error('HMT_MUC_TIEU_SAI_SO', 'Mục tiêu phải là số nguyên không âm.');
    end if;
    v_value := coalesce(nullif(v_row ->> 'value', '')::bigint, 0);

    -- Luật Q-66: mục tiêu của nhân sự đang hoạt động thuộc cơ sở này (cơ sở chính hoặc thành viên cơ sở);
    -- tài khoản học sinh, phụ huynh không phải nhân sự.
    v_user := nullif(v_row ->> 'user_id', '')::uuid;
    if v_user is null or not exists (
         select from app.user_account u
          where u.id = v_user and not u.is_locked and u.student_code is null and u.parent_code is null
            and (u.branch_id = p_branch_id
                 or exists (select from app.branch_member m where m.user_id = u.id and m.branch_id = p_branch_id and m.is_active))) then
      perform app.raise_error('HMT_MUC_TIEU_NGOAI_CO_SO', 'Mục tiêu chỉ đặt cho nhân sự đang hoạt động của cơ sở này.');
    end if;

    insert into app.sales_target (target_month, branch_id, user_id, kind, value)
    values (v_month, p_branch_id, v_user, v_kind, v_value)
    on conflict (branch_id, target_month, user_id, kind)
      do update set value = excluded.value
      where app.sales_target.value is distinct from excluded.value;
    get diagnostics v_changed = row_count;
    v_count := v_count + v_changed;
  end loop;

  return v_count;
end;
$$;
revoke execute on function app.save_sales_targets(date, uuid, jsonb) from public, anon;
grant execute on function app.save_sales_targets(date, uuid, jsonb) to authenticated;

-- ---------------------------------------------------------------------------
-- (4) Tổng theo cơ sở (Q-66: tổng cơ sở tự cộng). security_invoker: chỉ cộng các dòng người đọc xem được.
-- Cột: target_month, branch_id, kind, total_value, staff_count (số nhân sự có mục tiêu > 0).
-- ---------------------------------------------------------------------------
create or replace view report.sales_target_branch with (security_invoker = true) as
select t.target_month, t.branch_id, t.kind,
       sum(t.value)::bigint as total_value,
       count(*) filter (where t.value > 0) as staff_count
  from app.sales_target t
 group by t.target_month, t.branch_id, t.kind;
comment on view report.sales_target_branch is 'Tổng mục tiêu tháng theo cơ sở và loại, cộng từ mục tiêu từng nhân sự (mig 911, Q-66).';
grant select on report.sales_target_branch to authenticated;

