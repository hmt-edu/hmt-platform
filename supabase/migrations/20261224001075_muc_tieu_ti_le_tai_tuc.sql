-- Migration 1075 (code-b, 24/12/2026; Chat 09:39 cấp số; anh yêu cầu 09:37, BC-3): loại mục tiêu tháng thứ tư TI_LE_TAI_TUC «Tỉ lệ tái tục».
-- Anh đã duyệt giao diện «4 mục tiêu» (thư Chat 09:56). Rà ảnh hưởng: HOP-THU/C-RA-MUC-TIEU-THU-TU-24-12.md (Code C).
-- Luật (thư Chat 09:39):
--   • Giá trị 0–100%, một chữ số lẻ. LƯU PHẦN NGHÌN số nguyên (85,5% → 855) để cột value bigint giữ nguyên kiểu (cách (a) của bản rà):
--     không phải đổi kiểu mọi chỗ ép ::bigint; giao diện đổi % ↔ phần nghìn. Ràng buộc: loại này value ≤ 1000.
--   • Mức cơ sở = trung bình có TRỌNG SỐ theo số phiếu đến lượt của từng nhân viên (người phụ trách phiếu tái tục), KHÔNG cộng %.
--     Nhân viên không có phiếu đến lượt (trọng số 0) không vào trung bình. Kỳ nhiều tháng: trọng số theo từng (nhân viên, tháng).
--   • Phiếu đến lượt của tháng = phiếu tái tục có tháng đến hạn đó, trừ phiếu dừng học (L5 DUNG_HOC, Q-84), như chuỗi tái tục mig 1074.
-- Làm gì:
--   (1) app.sales_target: nhận loại TI_LE_TAI_TUC; loại này value ≤ 1000 (phần nghìn).
--   (2) app.save_sales_targets (vá thân đang chạy, mig 911): nhận loại mới; tỉ lệ quá 100% thì HMT_MUC_TIEU_TI_LE_SAI.
--   (3) report.sales_target_branch: loại tỉ lệ không cộng (total_value = null); tổng cơ sở đọc qua app.bckd_renew_rate_target.
--   (4) app.get_sales_targets (vá thân đang chạy, mig 916): mỗi nhân viên thêm renew {due: phiếu đến lượt tháng này (trọng số),
--       prev_chot, prev_due: tháng trước đã chốt / đến lượt}; achieved thêm ti_le_tai_tuc (phần nghìn, null khi không có phiếu).
--   (5) app.bckd_renew_rate_target(p_from, p_to, p_branches) (mới, nội bộ): mục tiêu tỉ lệ của kỳ theo cơ sở và tổng (trung bình có trọng số).
--   (6) app.bckd_targets: chỉ đọc ba loại cũ (cơ sở chỉ có mục tiêu tỉ lệ không sinh dòng 0).
-- Các hàm cộng mục tiêu doanh số (bckd_targets, bckd_revenue_12m, bckd_t1_ket_qua, bckd_e_potential) lọc theo loại nên không đổi (pgTAP kiểm).
-- Quyền: như cũ (phân hệ SALES_TARGET). Nhật ký: trigger audit chung của bảng.
-- Chỉ mục: không thêm. Đọc phiếu qua app.bckd_e_tickets (lọc cơ sở, chỉ mục upsale_ticket của mig 929); sales_target theo sales_target_key_uidx.

select set_config('hmt.migration', 'on', false);

-- (1) Bảng: loại mới và giới hạn tỉ lệ.
alter table app.sales_target drop constraint sales_target_kind_check;
alter table app.sales_target add constraint sales_target_kind_check
  check (kind in ('HS_MOI', 'DS_MOI', 'DS_TAI_TUC', 'TI_LE_TAI_TUC'));
-- Luật: tỉ lệ tái tục lưu phần nghìn, tối đa 1000 (= 100%).
alter table app.sales_target add constraint sales_target_rate_check
  check (kind <> 'TI_LE_TAI_TUC' or value <= 1000); -- allow-number: 100% = 1000 phần nghìn
comment on column app.sales_target.value is
  'HS_MOI: số học sinh; DS_MOI, DS_TAI_TUC: tiền đồng; TI_LE_TAI_TUC: tỉ lệ PHẦN NGHÌN (85,5% = 855), 0–1000 (mig 1075).';

drop function if exists pg_temp.patch_fn(regprocedure, text[]);
create function pg_temp.patch_fn(p_fn regprocedure, p_pairs text[]) returns void language plpgsql as $f$
declare
  v_def text := pg_get_functiondef(p_fn);
  v_n int;
begin
  for i in 1 .. array_length(p_pairs, 1) / 2 loop -- allow-number: mảng xếp cặp (chữ cũ, chữ mới)
    v_n := (length(v_def) - length(replace(v_def, p_pairs[2 * i - 1], ''))) / length(p_pairs[2 * i - 1]); -- allow-number: chữ cũ ở vị trí lẻ
    if v_n <> 1 then
      raise exception 'Mig 1075: % chỗ thay thứ % khớp % lần (phải đúng 1): thân hàm đã khác, xem lại', p_fn, i, v_n;
    end if;
    v_def := replace(v_def, p_pairs[2 * i - 1], p_pairs[2 * i]); -- allow-number: chữ mới ở vị trí chẵn
  end loop;
  execute v_def;
end $f$;

-- (2) Lưu: nhận loại mới; tỉ lệ ≤ 100%.
select pg_temp.patch_fn('app.save_sales_targets(date,uuid,jsonb)'::regprocedure, array[
  $o1$    if v_kind is null or v_kind not in ('HS_MOI', 'DS_MOI', 'DS_TAI_TUC') then
      perform app.raise_error('HMT_MUC_TIEU_SAI_LOAI', 'Loại mục tiêu phải là học sinh mới, doanh số mới hoặc doanh số tái tục.');$o1$,
  $n1$    -- Mig 1075 (BC-3): thêm loại thứ tư Tỉ lệ tái tục.
    if v_kind is null or v_kind not in ('HS_MOI', 'DS_MOI', 'DS_TAI_TUC', 'TI_LE_TAI_TUC') then
      perform app.raise_error('HMT_MUC_TIEU_SAI_LOAI', 'Loại mục tiêu phải là học sinh mới, doanh số mới, tỉ lệ tái tục hoặc doanh số tái tục.');$n1$,
  $o2$    v_value := coalesce(nullif(v_row ->> 'value', '')::bigint, 0);$o2$,
  $n2$    v_value := coalesce(nullif(v_row ->> 'value', '')::bigint, 0);
    -- Mig 1075 (BC-3): tỉ lệ tái tục gửi PHẦN NGHÌN (85,5% = 855), từ 0 đến 1000.
    if v_kind = 'TI_LE_TAI_TUC' and v_value > 1000 then -- allow-number: 100% = 1000 phần nghìn
      perform app.raise_error('HMT_MUC_TIEU_TI_LE_SAI', 'Tỉ lệ tái tục mục tiêu từ 0 đến 100%, tối đa một chữ số lẻ.');
    end if;$n2$]);

-- (3) View tổng: tỉ lệ không cộng.
create or replace view report.sales_target_branch with (security_invoker = true) as
select t.target_month, t.branch_id, t.kind,
       -- Mig 1075: tỉ lệ tái tục không cộng % (tổng cơ sở là trung bình có trọng số: app.bckd_renew_rate_target).
       case when t.kind = 'TI_LE_TAI_TUC' then null else sum(t.value)::bigint end as total_value,
       count(*) filter (where t.value > 0) as staff_count
  from app.sales_target t
 group by t.target_month, t.branch_id, t.kind;

-- (4) Màn Mục tiêu tháng: trọng số và tỉ lệ đã đạt tháng trước của từng nhân viên.
select pg_temp.patch_fn('app.get_sales_targets(date,uuid)'::regprocedure, array[
  $o3$  rows as (
    select st.id as user_id,$o3$,
  $n3$  -- Mig 1075 (BC-3): phiếu tái tục đến lượt theo người phụ trách (trừ dừng học), tháng này và tháng trước.
  rn as (
    select u.owner_id as staff_id,
           count(*) filter (where t.due_month = v_month and t.outcome <> 'DUNG') as due,
           count(*) filter (where t.due_month = v_prev and t.outcome = 'CHOT') as prev_chot,
           count(*) filter (where t.due_month = v_prev and t.outcome <> 'DUNG') as prev_due
      from app.bckd_e_tickets(array[p_branch_id]) t
      join app.upsale_ticket u on u.id = t.ticket_id
     where t.due_month in (v_prev, v_month) and u.owner_id is not null
     group by u.owner_id
  ),
  rows as (
    select st.id as user_id,$n3$,
  $o4$                              'ds_tai_tuc', coalesce(d.ds_tai_tuc, 0)) as achieved
      from staff st
      left join done d on d.staff_id = st.id$o4$,
  $n4$                              'ds_tai_tuc', coalesce(d.ds_tai_tuc, 0),
                              -- Mig 1075: phần nghìn, null khi tháng trước không có phiếu đến lượt.
                              'ti_le_tai_tuc', round(1000.0 * r.prev_chot / nullif(r.prev_due, 0))) as achieved, -- allow-number: phần nghìn
           jsonb_build_object('due', coalesce(r.due, 0), 'prev_chot', coalesce(r.prev_chot, 0), 'prev_due', coalesce(r.prev_due, 0)) as renew
      from staff st
      left join done d on d.staff_id = st.id
      left join rn r on r.staff_id = st.id$n4$]);

drop function pg_temp.patch_fn(regprocedure, text[]);

-- (5) Mục tiêu tỉ lệ tái tục của kỳ theo cơ sở (và dòng tổng, branch_id null): trung bình có trọng số theo phiếu đến lượt
-- của từng (nhân viên, tháng); trọng số 0 không vào. Kết quả: target_pct (%, một chữ số lẻ), due (tổng trọng số), staff (số người có mục tiêu > 0).
-- Ai gọi: hàm báo cáo kinh doanh (nội bộ). Luật: thư Chat 09:39 (BC-3).
create or replace function app.bckd_renew_rate_target(p_from date, p_to date, p_branches uuid[])
returns table (branch_id uuid, target_pct numeric, due bigint, staff bigint)
language sql
stable
security definer
set search_path = ''
as $$
  with w as (
    select t.branch_id, u.owner_id, t.due_month, count(*) as n
      from app.bckd_e_tickets(p_branches) t
      join app.upsale_ticket u on u.id = t.ticket_id
     where t.outcome <> 'DUNG' and u.owner_id is not null
       and t.due_month between date_trunc('month', p_from)::date and p_to
     group by t.branch_id, u.owner_id, t.due_month),
  g as (
    select s.branch_id, s.user_id, s.value, coalesce(w.n, 0) as n
      from app.sales_target s
      left join w on w.branch_id = s.branch_id and w.owner_id = s.user_id and w.due_month = s.target_month
     where s.kind = 'TI_LE_TAI_TUC' and s.value > 0
       and s.target_month between date_trunc('month', p_from)::date and p_to
       and s.branch_id = any (p_branches))
  select g.branch_id,
         round(sum(g.value * g.n) / nullif(sum(g.n), 0) / 10.0, 1), -- allow-number: phần nghìn → %, một chữ số lẻ
         sum(g.n)::bigint,
         count(distinct g.user_id)
    from g
   group by grouping sets ((g.branch_id), ());
$$;
revoke all on function app.bckd_renew_rate_target(date, date, uuid[]) from public, anon, authenticated;

-- (6) Tổng mục tiêu ba số của báo cáo (mig 917): chỉ đọc ba loại cũ, để cơ sở chỉ có mục tiêu tỉ lệ không sinh dòng 0 (giữ «chưa đặt mục tiêu»).
create or replace function app.bckd_targets(p_from date, p_to date, p_branches uuid[])
returns table (branch_id uuid, hs_moi bigint, ds_moi bigint, ds_tai_tuc bigint)
language sql
stable
security definer
set search_path = ''
as $$
  select t.branch_id,
         coalesce(sum(t.value) filter (where t.kind = 'HS_MOI'), 0)::bigint,
         coalesce(sum(t.value) filter (where t.kind = 'DS_MOI'), 0)::bigint,
         coalesce(sum(t.value) filter (where t.kind = 'DS_TAI_TUC'), 0)::bigint
    from app.sales_target t
   where t.target_month between date_trunc('month', p_from)::date and p_to
     and t.branch_id = any (p_branches)
     and t.kind in ('HS_MOI', 'DS_MOI', 'DS_TAI_TUC') -- Mig 1075: bỏ loại tỉ lệ (không cộng %)
   group by t.branch_id;
$$;
revoke execute on function app.bckd_targets(date, date, uuid[]) from public, anon, authenticated;

select set_config('hmt.migration', '', false);
