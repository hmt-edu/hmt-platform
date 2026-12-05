-- Migration 797 (D-1205-10, RS-1205-04 mục 2): khi phiếu nghiệp vụ (app.ticket_task) được duyệt đủ cấp (Đã duyệt), báo người tạo phiếu qua chuông.
-- Vì sao: phiếu Đã duyệt không ai biết để Thực hiện nên tồn vô thời hạn.
-- Cách làm: trigger sau khi sửa app.ticket_task, độc lập với mọi hàm duyệt (không viết lại hàm duyệt tiền). Không đổi bảng.
--  * Chuyển sang DA_DUYET: thêm một thông báo cho người tạo (created_by), kind PHIEU_DA_DUYET, entity_id = id phiếu (không gắn entity_type, chuông chưa có màn phiếu).
--  * Rời DA_DUYET (Thực hiện, Huỷ): thông báo loại này của phiếu tự đánh dấu đã đọc, chuông không còn nhắc việc đã xong.
-- Quyền: chạy trong giao dịch của người duyệt, security definer vì người duyệt không được ghi app.notification.

-- Danh mục hệ thống: thêm mục được khi đang chạy migration.
select set_config('hmt.migration', 'on', false);
insert into app.catalog_item (catalog_code, code, name, sort_order, requires_note)
values ('NOTIFICATION_KIND', 'PHIEU_DA_DUYET', 'Phiếu đã duyệt, chờ thực hiện', 4, false)
on conflict (catalog_code, code) do nothing;
select set_config('hmt.migration', '', false);

-- Chỉ mục (lý do): tìm thông báo chưa đọc của một phiếu để tự đánh dấu đã đọc khi phiếu được Thực hiện.
create index if not exists notification_entity_idx on app.notification (entity_id) where read_at is null;

create or replace function app.tg_ticket_task_notify_approved()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if new.status_code = 'DA_DUYET' and old.status_code is distinct from 'DA_DUYET' then
    -- Báo người tạo phiếu (nếu còn tài khoản).
    insert into app.notification (user_id, kind, title, entity_id, actor_id)
    select ua.id, 'PHIEU_DA_DUYET', 'Phiếu ' || new.code || ' đã được duyệt, chờ bạn Thực hiện', new.id, auth.uid()
      from app.user_account ua
     where ua.id = new.created_by and not ua.is_locked;
  elsif old.status_code = 'DA_DUYET' and new.status_code is distinct from 'DA_DUYET' then
    -- Phiếu đã Thực hiện hoặc Huỷ: tự hết nhắc.
    update app.notification set read_at = now()
     where kind = 'PHIEU_DA_DUYET' and entity_id = new.id and read_at is null;
  end if;
  return new;
end;
$$;
revoke execute on function app.tg_ticket_task_notify_approved() from public, anon, authenticated;
comment on function app.tg_ticket_task_notify_approved() is 'D-1205-10: báo người tạo phiếu khi phiếu Đã duyệt; tự đánh dấu đã đọc khi phiếu hết ở trạng thái này.';

create trigger ticket_task_notify_approved after update of status_code on app.ticket_task
  for each row execute function app.tg_ticket_task_notify_approved();
