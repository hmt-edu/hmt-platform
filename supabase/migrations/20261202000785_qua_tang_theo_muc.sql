-- Quà tặng theo mức 5–95% (anh 09:08 02/12 «Làm luôn đi cũng được»; Chat duyệt thiết kế 09:17). Chỉ THÊM, không sửa hàm tính giá nào.
-- Nguyên tắc: quà mức 100% vẫn là DÒNG TẶNG (chính sách «Tặng» is_gift, mig 676, không vào trần). Quà mức 5–95% là dòng mua có ưu đãi thường:
-- TÍNH VÀO TRẦN 20% (chỉ cảnh báo, R-V2-11), vào tổng niêm yết và tổng ưu đãi như mọi ưu đãi %, không phải «dòng tặng».
-- Làm gì:
--  (1) discount_policy thêm hai cột tuỳ chọn min_value, step_value (mức nhỏ nhất, bước nhảy); chính sách khác để null, hành vi cũ không đổi.
--  (2) Chính sách hệ thống QUA_TANG_MUC «Quà tặng theo mức»: PERCENT, nhân viên nhập tay, tối đa 95, nhỏ nhất 5, bước 5, mọi loại gói, không cần duyệt.
--  (3) Trigger ép biên ở dòng ưu đãi của báo giá và đơn (INSERT, và UPDATE khi đổi mức hoặc chính sách): mức phải trong [min, max] và chia hết cho step.
--      Không sửa price_apply_discounts: bản mới nhất là 676 đã bị 697 vá chữ bằng pg_get_functiondef, chép lại 676 sẽ làm mất bản vá.
--      Đơn, báo giá có từ trước không đổi (không chạm dòng cũ; chỉ dòng ghi mới hoặc đổi mức mới bị kiểm). Đơn đã khoá vẫn do trigger khoá cũ chặn.
-- R-TIEN-14: dòng chụp chính sách, mức, giá lúc tính nên đổi hay ngừng chính sách sau không đổi đơn cũ.

select set_config('hmt.migration', 'on', false);

alter table app.discount_policy add column min_value numeric(7, 2), add column step_value numeric(7, 2);
alter table app.discount_policy add constraint discount_policy_range_check
  check ((min_value is null or (min_value > 0 and min_value <= max_value)) and (step_value is null or step_value > 0));
comment on column app.discount_policy.min_value is 'Mức nhỏ nhất khi nhân viên tự điền (chỉ chính sách «Quà tặng theo mức»); rỗng = không ép.';
comment on column app.discount_policy.step_value is 'Bước nhảy của mức tự điền (mức phải chia hết cho bước); rỗng = không ép.';

insert into app.discount_policy (code, name, kind, max_value, fixed_value, requires_approval, valid_from, min_value, step_value)
values ('QUA_TANG_MUC', 'Quà tặng theo mức', 'PERCENT', 95, false, false, date '2026-01-01', 5, 5) -- allow-number: mức quà 5 đến 95 phần trăm, bước 5 (anh chốt 02/12)
on conflict (code) do nothing;

-- Ai gọi: trigger của hai bảng dòng ưu đãi. Chính sách không có min_value, step_value thì bỏ qua (hành vi cũ).
create function app.tg_line_discount_range()
returns trigger
language plpgsql
set search_path = ''
as $$
declare
  p app.discount_policy;
begin
  if app.is_migration() then
    return new;
  end if;
  if TG_OP = 'UPDATE' and new.applied_value = old.applied_value and new.policy_id = old.policy_id then
    return new; -- không đổi mức hay chính sách: không kiểm lại (dòng cũ giữ nguyên)
  end if;
  select * into p from app.discount_policy where id = new.policy_id;
  if p.min_value is null and p.step_value is null then
    return new;
  end if;
  if (p.min_value is not null and new.applied_value < p.min_value) or new.applied_value > p.max_value
     or (p.step_value is not null and mod(new.applied_value, p.step_value) <> 0) then
    perform app.raise_error('HMT_QUA_TANG_MUC_SAI',
      format('Mức của "%s" phải từ %s%% đến %s%%, bước %s%%.', p.name, trim_scale(coalesce(p.min_value, p.step_value)), trim_scale(p.max_value),
             trim_scale(coalesce(p.step_value, 1)))); -- allow-number: bước mặc định 1 khi chỉ có mức nhỏ nhất
  end if;
  return new;
end;
$$;
revoke execute on function app.tg_line_discount_range() from public, anon, authenticated;

create trigger quotation_line_discount_range before insert or update of applied_value, policy_id on app.quotation_line_discount
  for each row execute function app.tg_line_discount_range();
create trigger sales_order_line_discount_range before insert or update of applied_value, policy_id on app.sales_order_line_discount
  for each row execute function app.tg_line_discount_range();

select set_config('hmt.migration', '', false);
