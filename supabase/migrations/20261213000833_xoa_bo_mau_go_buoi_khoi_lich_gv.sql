-- Migration 833 (Code A, 13/12/2026, lỗi Ra soát 22:29, Chat giao 22:40): «Xoá bộ» dữ liệu mẫu phải gỡ buổi mẫu khỏi Lịch dạy, Trang chủ giáo viên.
-- Nguyên nhân: app.delete_demo_data_set (mig 648) chỉ đổi bộ sang DA_XOA; phần «ẩn bản ghi của bộ» ghi trong thiết kế đợt 2 chưa được viết.
-- Cách sửa: khi xoá bộ, buổi mẫu của bộ (lớp CLASS hoặc buổi SESSION trong demo_data_item) bị GỠ người dạy và trợ giảng (null), cùng khung giờ lớp mẫu.
-- Mọi màn giáo viên đọc buổi theo người dạy nên buổi mẫu tự hết khỏi Lịch, Trang chủ; không xoá cứng, không đổi trạng thái buổi (tránh hiện «Huỷ»);
-- cờ is_demo và dòng demo_data_item giữ nguyên để lọc báo cáo. Chỉ staging (hàm vẫn kiểm app.assert_demo_data_allowed).
-- Chỉ mục: dùng demo_data_item_entity_idx (entity_type, entity_id) và class_session_class_idx; không thêm chỉ mục.

-- app.demo_detach_set_staff(bộ): nội bộ, gỡ người dạy các buổi và khung giờ mẫu của bộ. Không cấp cho người dùng.
create or replace function app.demo_detach_set_staff(p_set_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  -- Luật: chỉ bản ghi thuộc bộ (demo_data_item) và đang mang cờ mẫu.
  update app.class_session s set teacher_id = null, assistant_id = null
   where s.is_demo and (s.teacher_id is not null or s.assistant_id is not null)
     and (s.class_id in (select i.entity_id from app.demo_data_item i where i.set_id = p_set_id and i.entity_type = 'CLASS')
          or s.id in (select i.entity_id from app.demo_data_item i where i.set_id = p_set_id and i.entity_type = 'SESSION'));
  update app.class_slot sl set teacher_id = null, assistant_id = null
   where (sl.teacher_id is not null or sl.assistant_id is not null)
     and sl.class_id in (select i.entity_id from app.demo_data_item i join app.class c on c.id = i.entity_id and c.is_demo
                          where i.set_id = p_set_id and i.entity_type = 'CLASS');
end;
$$;
revoke all on function app.demo_detach_set_staff(uuid) from public, anon, authenticated;

create or replace function app.delete_demo_data_set(p_set_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user uuid := auth.uid();
  v_set app.demo_data_set;
begin
  perform app.assert_demo_data_allowed();
  select * into v_set from app.demo_data_set where id = p_set_id for update;
  if not found then
    perform app.raise_error('HMT_DEMO_KHONG_THAY_BO', 'Không thấy bộ dữ liệu mẫu này.');
  end if;
  if v_set.created_by is distinct from v_user and not ('ADMIN' = any (app.current_roles())) then
    perform app.raise_error('HMT_DEMO_KHONG_DU_QUYEN', 'Chỉ người tạo bộ hoặc Admin được xoá bộ dữ liệu mẫu.');
  end if;
  if v_set.status_code = 'DA_XOA' then
    perform app.raise_error('HMT_DEMO_DA_XOA', 'Bộ dữ liệu mẫu này đã xoá.');
  end if;
  update app.demo_data_set
     set status_code = 'DA_XOA', deleted_at = now(), deleted_by = v_user, updated_by = v_user
   where id = p_set_id;
  -- Luật mới (lỗi Ra soát 13/12): buổi mẫu của bộ không còn người dạy nên hết khỏi Lịch dạy, Trang chủ giáo viên.
  perform app.demo_detach_set_staff(p_set_id);
end;
$$;

-- Dọn bù: các bộ đã xoá trước migration này (staging). Chạy một lần.
select set_config('hmt.migration', 'on', false);
select app.demo_detach_set_staff(s.id) from app.demo_data_set s where s.status_code = 'DA_XOA';
select set_config('hmt.migration', '', false);
