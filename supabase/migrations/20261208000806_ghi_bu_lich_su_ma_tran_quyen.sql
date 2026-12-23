-- Migration 806 (QT-05, Chat chốt 08/12/2026; mức CAO: đụng lịch sử bảng quyền). Ghi bù MỘT phiên bản lịch sử cho 11 ô quyền mà
-- các migration 626, 683, 690, 704, 709 ghi thẳng app.permission nên «Lịch sử thay đổi quyền» không có.
-- CHỈ thêm dòng vào app.permission_version và app.permission_change. KHÔNG đọc để sửa, không ghi app.permission: quyền đang áp dụng giữ nguyên.
-- Ô chỉ được ghi bù khi (1) quyền đang áp dụng đúng bằng giá trị migration cũ đã đặt và (2) lịch sử chưa phản ánh giá trị đó
-- (Admin đã đổi tiếp qua màn thì lịch sử của lần đó đã có, không ghi đè lên). Chạy lại không sinh thêm phiên bản.
-- Chỉ mục: không thêm (không bảng, cột mới).
with legacy (role_code, module_code, action_code, scope_code) as (
  values
    -- 626: Thực hiện phiếu nghiệp vụ
    ('ADMIN', 'TICKET', 'THUC_HIEN', 'TOAN_HE_THONG'),
    ('BRANCH_MANAGER', 'TICKET', 'THUC_HIEN', 'CO_SO'),
    ('CSKH', 'TICKET', 'THUC_HIEN', 'CO_SO'),
    -- 683: Admin duyệt việc tiền (R-HT-01)
    ('ADMIN', 'ACCOUNTING', 'DUYET', 'TOAN_HE_THONG'),
    ('ADMIN', 'RECEIPT', 'DUYET', 'TOAN_HE_THONG'),
    -- 690: Kế toán xem Ghi danh (R-GD-04)
    ('ACCOUNTANT', 'ENROLLMENT', 'XEM', 'TOAN_HE_THONG'),
    -- 704: huỷ lead nhập nhầm của mình
    ('SALES', 'LEAD', 'HUY', 'CUA_TOI'),
    ('MARKETER', 'LEAD', 'HUY', 'CUA_TOI'),
    ('MARKETING', 'LEAD', 'HUY', 'CUA_TOI'),
    ('MARKETING_MANAGER', 'LEAD', 'HUY', 'CUA_TOI'),
    -- 709: Trưởng cơ sở sửa phiếu tái tục
    ('BRANCH_MANAGER', 'UPSALE', 'SUA', 'CO_SO')
), missing as (
  select l.*, h.to_scope as from_scope
    from legacy l
    join app.permission p on p.role_code = l.role_code and p.module_code = l.module_code and p.action_code = l.action_code
                         and p.is_active and p.scope_code = l.scope_code
    left join lateral (
      select c.to_scope
        from app.permission_change c join app.permission_version v on v.id = c.version_id
       where c.role_code = l.role_code and c.module_code = l.module_code and c.action_code = l.action_code
       order by v.version_no desc limit 1
    ) h on true
   where h.to_scope is distinct from l.scope_code
), ver as (
  insert into app.permission_version (version_no, changed_count, note)
  select app.permission_current_version() + 1, count(*),
         'Ghi bù lịch sử các thay đổi do cập nhật hệ thống trước đây; không đổi quyền đang áp dụng'
    from missing
  having count(*) > 0
  returning id
)
insert into app.permission_change (version_id, role_code, module_code, action_code, from_scope, to_scope)
select ver.id, m.role_code, m.module_code, m.action_code, m.from_scope, m.scope_code
  from ver cross join missing m;
