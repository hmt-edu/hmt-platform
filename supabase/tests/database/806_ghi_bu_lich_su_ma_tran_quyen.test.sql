begin;
-- Migration 806 (QT-05): lịch sử ma trận quyền được ghi bù đủ các ô do migration 626, 683, 690, 704, 709 ghi thẳng; quyền đang áp dụng không đổi.
create extension if not exists pgtap with schema extensions;
select no_plan();

create temp view bu as
  select c.* from app.permission_change c join app.permission_version v on v.id = c.version_id
   where v.note like 'Ghi bù lịch sử%';

select is((select count(*)::int from app.permission_version where note like 'Ghi bù lịch sử%'), 1, 'Ghi bù đúng một phiên bản');
select is((select count(*)::int from bu), 11, 'Phiên bản ghi bù có đủ 11 ô');
select is((select changed_count from app.permission_version where note like 'Ghi bù lịch sử%'), 11, 'Số ô đổi ghi đúng');
select is((select count(*)::int from bu where from_scope is not null), 0, 'Trước các migration cũ, 11 ô này chưa có quyền');
select is((select count(*)::int from bu b
            where not exists (select from app.permission p where p.role_code = b.role_code and p.module_code = b.module_code
                                 and p.action_code = b.action_code and p.is_active and p.scope_code = b.to_scope)),
          0, 'Giá trị ghi bù khớp quyền đang áp dụng');
select is((select count(*)::int from bu where role_code = 'ADMIN' and action_code = 'DUYET' and module_code in ('RECEIPT', 'ACCOUNTING')),
          2, 'Có hai ô Admin duyệt việc tiền');

select * from finish();
rollback;
