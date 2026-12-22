-- Mig 978 (Chat 20:26 22/12, Soi UX lô C6, Tuyển sinh dòng 40): đánh dấu ghi chú do hệ thống ghi («Dừng chăm sóc. Lý do…»,
-- «Chăm sóc lại…», «Hoàn thành lịch hẹn…», «Dời lịch hẹn…», «Đã gộp…») để dòng thời gian xếp chúng vào «Hệ thống», không lẫn với
-- ghi chú người viết.
-- Luật: mặc định false; CHỈ app.add_system_note đặt true. Người dùng không ghi thẳng bảng app.note (đã revoke all từ mig 007),
-- app.add_note / add_note_mentioning không nhận tham số này, nên không tự đặt được qua API.
-- Dữ liệu cũ không đoán lại (chỉ dòng ghi từ nay). Ghi chú nạp từ hệ thống cũ (insert thẳng trong hàm nạp) giữ false.

alter table app.note add column is_system boolean not null default false;
comment on column app.note.is_system is 'Ghi chú do hệ thống ghi qua app.add_system_note (sự kiện nghiệp vụ), không phải người viết. Từ mig 978; dòng cũ là false.';
-- Không thêm chỉ mục: cột chỉ đọc kèm khi đã lọc theo (entity_type, entity_id), không lọc riêng.

-- app.add_system_note: như bản 031, đặt is_system = true. Hàm nội bộ (không grant cho authenticated).
create or replace function app.add_system_note(p_entity_type text, p_entity_id uuid, p_body text)
returns void
language sql
security definer
set search_path = ''
as $$
  insert into app.note (entity_type, entity_id, body, is_system) values (p_entity_type, p_entity_id, p_body, true);
$$;

-- app.record_notes: chép nguyên bản 694, chỉ trả thêm cột is_system (đổi kiểu trả về nên phải drop).
drop function app.record_notes(text, uuid);
create or replace function app.record_notes(p_entity_type text, p_entity_id uuid)
returns table (id uuid, at timestamptz, author_id uuid, author_name text, body text, mention_names text[], source_label text,
               contact_channel text, contact_result text, is_system boolean)
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_lead uuid;
  v_lead_code text;
begin
  -- Luật: không thấy bản ghi thì không đọc được ghi chú của nó.
  if not app.can_see_note_target(p_entity_type, p_entity_id) then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền xem ghi chú của bản ghi này.');
  end if;
  -- Luật (26/10): cơ hội hiện thêm ghi chú của lead gốc, nếu người xem thấy được lead đó.
  if p_entity_type = 'OPPORTUNITY' then
    select o.lead_id into v_lead from app.opportunity o where o.id = p_entity_id;
    if v_lead is not null and not app.can_see_note_target('LEAD', v_lead) then
      v_lead := null;
    end if;
    select l.code into v_lead_code from app.lead l where l.id = v_lead;
  end if;
  return query
    select n.id, n.created_at, n.created_by, coalesce(a.display_name, 'Hệ thống'), n.body,
           coalesce((select array_agg(m.display_name order by m.display_name)
                       from app.note_mention nm join app.user_account m on m.id = nm.user_id
                      where nm.note_id = n.id), '{}'),
           case when n.entity_type = 'LEAD' and p_entity_type = 'OPPORTUNITY' then 'Lead ' || v_lead_code end,
           (select c.name from app.catalog_item c where c.catalog_code = n.contact_channel_catalog and c.code = n.contact_channel_code),
           (select c.name from app.catalog_item c where c.catalog_code = n.contact_result_catalog and c.code = n.contact_result_code),
           n.is_system
      from app.note n
      left join app.user_account a on a.id = n.created_by
     where not n.is_cancelled
       and ((n.entity_type = p_entity_type and n.entity_id = p_entity_id)
            or (v_lead is not null and n.entity_type = 'LEAD' and n.entity_id = v_lead))
     order by n.created_at desc, n.id;
end;
$$;

revoke execute on function app.record_notes(text, uuid) from public, anon;
grant execute on function app.record_notes(text, uuid) to authenticated;


-- Luật (Chat 20:26): người dùng không tự đặt is_system qua API. app.add_system_note là hàm trợ giúp security definer KHÔNG tự kiểm quyền;
-- mặc định hệ thống cấp cho authenticated (alter default privileges chỉ thu của public, anon; xem mig 577), nên trước đây người đăng
-- nhập gọi rpc được với bản ghi bất kỳ. Thu quyền: mọi nơi gọi nó là hàm security definer (chạy bằng quyền chủ), không bị ảnh hưởng.
-- Giao diện không gọi hàm này (đã tìm trong src).
revoke execute on function app.add_system_note(text, uuid, text) from public, anon, authenticated;
