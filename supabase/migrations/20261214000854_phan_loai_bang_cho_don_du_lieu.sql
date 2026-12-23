-- Mig 854 (Code D, theo thư Chat 14/12 01:38): phân loại bảng tạo sau mig 852 vào app.purge_scope để «Dọn dữ liệu một cơ sở» không bị chặn vì bảng chưa phân loại.
-- app.branch_member (mig 861, thành viên cơ sở của tài khoản) là dữ liệu tài khoản: GIU. Bảng nghiệp vụ mới sau này: PR tạo bảng tự thêm dòng vào purge_scope.
insert into app.purge_scope (table_name, action, phase, note)
select c.oid::regclass, 'GIU', 1, 'Giữ (thành viên cơ sở của tài khoản, mig 861)'
  from pg_class c
 where c.relnamespace = 'app'::regnamespace and c.relname = 'branch_member' and c.relkind in ('r', 'p')
on conflict (table_name) do nothing;
