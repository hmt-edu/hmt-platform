-- Mig 1118 (Soi UX Tuyển sinh dòng 48b; Chat 20:42 25/12 chốt theo uỷ quyền anh Trường).
-- Luật: việc chờ CHÍNH người gọi duyệt đã chờ quá N giờ (tham số work_approval_now_hours, mặc định 24, ghi đè theo cơ sở của
--   chứng từ) thì vào nhóm «Làm ngay» của «Việc của tôi»; chưa quá thì giữ nhóm «Hôm nay» như cũ (mig 679).
-- Thay app.work_approvals (mig 679, chưa migration nào sửa lại): chỉ đổi cột urgency từ hằng 'TODAY' sang phép so thời gian chờ.
-- Ai gọi: chỉ app.list_my_work (quyền gọi thẳng đã thu từ mig 679, giữ nguyên vì create or replace không đổi quyền).
-- Chỉ mục: không thêm; nguồn vẫn là app.my_approval_items() như cũ, chỉ thêm một phép so trên cột đã có.
select set_config('hmt.migration', 'on', false);

insert into app.setting_def (key, name, value_type, unit, min_value, max_value, value, allow_branch_override, module, legacy_ref, description) values
  ('work_approval_now_hours', 'Việc của tôi: việc chờ duyệt quá số giờ này thì vào nhóm Làm ngay', 'INT', 'giờ', 1, 168, '24', true, 'BAN_HANG',
   'TS-48b', 'Việc chờ bạn duyệt đã chờ lâu hơn số giờ này (tính từ lúc tới lượt bạn) được xếp vào nhóm Làm ngay; chưa tới thì ở nhóm Hôm nay.');

-- app.work_approvals: việc chờ CHÍNH người gọi duyệt (dùng lại app.my_approval_items, đã lọc quyền). Hàm trong. Phụ huynh lấy theo chứng từ.
-- Luật 1118 (TS 48b): chờ quá work_approval_now_hours (theo cơ sở chứng từ) thì NOW, còn lại TODAY.
create or replace function app.work_approvals(p_branch uuid)
returns setof app.work_item
language sql
stable
security definer
set search_path = ''
as $$
  select 'APPROVAL', i.kind, i.ref_id,
         case i.kind
           when 'DON_HANG' then (select x.parent_id from app.sales_order x where x.id = i.ref_id)
           when 'PHIEU_THU' then (select x.parent_id from app.receipt x where x.id = i.ref_id)
           when 'HOAN_PHI' then (select e.parent_id from app.refund_request x join app.enrollment e on e.id = x.enrollment_id where x.id = i.ref_id)
           when 'DUNG_HOC' then (select e.parent_id from app.enrollment_stop x join app.enrollment e on e.id = x.enrollment_id where x.id = i.ref_id)
           when 'BAO_LUU' then (select e.parent_id from app.enrollment_hold x join app.enrollment e on e.id = x.enrollment_id where x.id = i.ref_id)
           when 'CHUYEN_LOP' then (select e.parent_id from app.class_transfer x join app.enrollment e on e.id = x.enrollment_id where x.id = i.ref_id)
         end,
         null::text,
         /* Luật 1118: chờ quá N giờ thì Làm ngay */
         case when i.waiting_since <= now() - make_interval(hours => app.get_setting_int('work_approval_now_hours', i.branch_id)::integer)
              then 'NOW' else 'TODAY' end,
         'Chờ duyệt ' || i.code || coalesce(' · ' || i.subject_name, ''),
         'Chờ bạn duyệt cấp ' || i.level_label, i.waiting_since, 'OPEN_APPROVAL', i.creator_id, i.branch_id
    from app.my_approval_items() i
   where p_branch is null or i.branch_id = p_branch;
$$;

select set_config('hmt.migration', '', false);
