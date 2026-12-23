-- Mig 861 (Code C, anh duyệt 13/12/2026 22:53): «Thành viên cơ sở» kiểu Odoo, PR 1 trong 5 (861–865).
-- Nhu cầu: nhân sự thiếu nên một người xử lý dữ liệu của nhiều cơ sở (ví dụ sale CS4 gọi số CS2). Mỗi cơ sở là một «kênh»;
-- Admin thêm nhân sự vào kênh (không thời hạn). Vai trò KHÔNG khác theo cơ sở. PR này chỉ dựng nền: bảng, hàm gốc, RPC cho QT-01.
-- Chưa đổi phạm vi CO_SO của hàm quyền và chính sách RLS (mig 862–865); người chưa có thành viên nào chạy y nguyên.
--
-- Luật:
--  * Cơ sở chính (user_account.branch_id) luôn là thành viên, KHÔNG lưu dòng ở bảng này: đổi cơ sở chính không phải đồng bộ.
--  * app.my_branch_ids() tra bảng trực tiếp, KHÔNG đưa vào JWT: thêm hay gỡ thành viên có hiệu lực ngay, không chờ token hết hạn.
--  * app.current_branch_id() vẫn là «cơ sở chính» (mặc định khi tạo mới, công tắc tính năng).
--  * Chỉ nhân sự được làm thành viên: tài khoản học sinh, phụ huynh bị chặn (HMT_THANH_VIEN_CHI_NHAN_SU).
--  * Gỡ thành viên = is_active false (không xoá; nhật ký ghi phần đổi).

create table app.branch_member (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references app.user_account (id),
  branch_id uuid not null references app.branch (id),
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  created_by uuid,
  updated_at timestamptz not null default now(),
  updated_by uuid,
  unique (user_id, branch_id)
);

comment on table app.branch_member is 'Thành viên cơ sở: ngoài cơ sở chính (user_account.branch_id, không lưu ở đây), người này còn thao tác được dữ liệu các cơ sở ở bảng này. Gỡ = is_active false.';

-- Chỉ mục (lý do): unique (user_id, branch_id) đã phủ tra theo người; my_branch_ids chỉ đọc dòng Bật nên có chỉ mục riêng nhỏ, gọn.
create index branch_member_user_active_idx on app.branch_member (user_id, branch_id) where is_active;
-- Chỉ mục (lý do): tra «ai là thành viên cơ sở này» (danh sách người phụ trách, người duyệt; mig 863+).
create index branch_member_branch_idx on app.branch_member (branch_id) where is_active;

select app.apply_standard('app.branch_member');

alter table app.branch_member enable row level security;

-- Đọc: chính mình, hoặc người có quyền xem Quản trị. Ghi chỉ qua hàm bên dưới (không cấp insert/update).
create policy branch_member_read on app.branch_member for select to authenticated
  using (user_id = (select auth.uid()) or (select app.has_permission('ADMIN', 'XEM')));

revoke all on app.branch_member from anon, authenticated;
grant select on app.branch_member to authenticated;

-- Hàm gốc: danh sách cơ sở người đang đăng nhập được thao tác = cơ sở chính (theo token) + thành viên đang Bật còn hoạt động.
-- Ai gọi: mọi tài khoản đã đăng nhập (chính sách RLS, hàm nghiệp vụ gọi dạng (select app.my_branch_ids())).
-- Kết quả: mảng uuid, rỗng khi không có cơ sở nào. Cơ sở chính giữ đúng nghĩa cũ của current_branch_id() (không lọc theo hoạt động).
create or replace function app.my_branch_ids()
returns uuid[]
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce(array_agg(x.id), '{}'::uuid[])
    from (
      select app.current_branch_id() as id where app.current_branch_id() is not null
      union
      select m.branch_id
        from app.branch_member m
        join app.branch b on b.id = m.branch_id and b.is_active
       where m.user_id = auth.uid() and m.is_active
    ) x;
$$;

comment on function app.my_branch_ids() is 'Cơ sở người đang đăng nhập thao tác được: cơ sở chính (token) + thành viên Bật. Gọi dạng (select app.my_branch_ids()).';

-- Người p_user_id có thuộc cơ sở p_branch_id không (cơ sở chính hoặc thành viên Bật)? Dùng cho danh sách người phụ trách, người duyệt.
-- Ai gọi: CHỈ hàm nghiệp vụ (mig 863+); người đăng nhập không gọi thẳng được (đã thu hồi quyền chạy bên dưới), vì hàm không tự kiểm quyền.
create or replace function app.user_in_branch(p_user_id uuid, p_branch_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (select from app.user_account a where a.id = p_user_id and a.branch_id = p_branch_id)
      or exists (select from app.branch_member m join app.branch b on b.id = m.branch_id and b.is_active
                  where m.user_id = p_user_id and m.branch_id = p_branch_id and m.is_active);
$$;

-- QT-01: lưu cả danh sách thành viên cơ sở của một người trong MỘT giao dịch.
-- Ai gọi: quản trị viên tài khoản (assert_account_admin: quyền ADMIN SUA, đã xác thực hai bước).
-- Đầu vào: người dùng, danh sách mã cơ sở (ví dụ {CS2,CS4}). Cơ sở chính trong danh sách bị bỏ qua (luôn là thành viên sẵn).
-- Kết quả: danh sách thành viên sau khi lưu (mã cơ sở, theo thứ tự). Chỉ ghi dòng thật sự đổi (nhật ký gọn).
-- Lỗi: HMT_KHONG_TIM_THAY (người không có), HMT_THANH_VIEN_CHI_NHAN_SU (tài khoản học sinh, phụ huynh),
--      HMT_DANH_MUC_KHONG_CO (mã cơ sở không có hoặc đã Ngừng).
create or replace function app.admin_set_branch_members(p_user_id uuid, p_branch_codes text[])
returns text[]
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_account app.user_account;
  v_code text;
  v_branch_id uuid;
  v_ids uuid[] := '{}';
begin
  perform app.assert_account_admin();

  -- Luật: người phải có tài khoản.
  select * into v_account from app.user_account where id = p_user_id;
  if v_account.id is null then
    perform app.raise_error('HMT_KHONG_TIM_THAY', 'Không tìm thấy người dùng.');
  end if;

  -- Luật: chỉ nhân sự làm thành viên cơ sở; học sinh, phụ huynh không.
  if exists (select from app.user_role ur
              where ur.user_id = p_user_id and ur.is_active and ur.role_code in ('STUDENT', 'PARENT')) then
    perform app.raise_error('HMT_THANH_VIEN_CHI_NHAN_SU', 'Chỉ tài khoản nhân sự mới được làm thành viên cơ sở.');
  end if;

  -- Luật: mỗi mã phải là cơ sở đang hoạt động; cơ sở chính bỏ qua; trùng gộp một.
  foreach v_code in array coalesce(p_branch_codes, '{}'::text[]) loop
    select b.id into v_branch_id from app.branch b where b.code = upper(btrim(v_code)) and b.is_active;
    if v_branch_id is null then
      perform app.raise_error('HMT_DANH_MUC_KHONG_CO', format('Cơ sở %s không có hoặc đã Ngừng.', v_code));
    end if;
    if v_branch_id is distinct from v_account.branch_id and not (v_branch_id = any (v_ids)) then
      v_ids := v_ids || v_branch_id;
    end if;
  end loop;

  -- Thêm hoặc bật lại các cơ sở trong danh sách (chỉ ghi khi chưa có hoặc đang Tắt).
  insert into app.branch_member (user_id, branch_id, is_active)
  select p_user_id, x, true from unnest(v_ids) as x
  on conflict (user_id, branch_id) do update set is_active = true where not app.branch_member.is_active;

  -- Gỡ (Tắt) các cơ sở không còn trong danh sách.
  update app.branch_member m set is_active = false
   where m.user_id = p_user_id and m.is_active and not (m.branch_id = any (v_ids));

  return (select coalesce(array_agg(b.code order by b.code), '{}'::text[])
            from app.branch_member m join app.branch b on b.id = m.branch_id
           where m.user_id = p_user_id and m.is_active);
end;
$$;

-- QT-01: đọc danh sách thành viên cơ sở (ngoài cơ sở chính) của một người, để hồ sơ hiện chip.
-- Ai gọi: người có quyền xem Quản trị, hoặc chính người đó.
-- Kết quả: jsonb mảng {code, name, is_active}, chỉ dòng Bật, xếp theo mã cơ sở.
create or replace function app.get_user_branch_members(p_user_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  if p_user_id is distinct from auth.uid() and not app.has_permission('ADMIN', 'XEM') then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền xem thành viên cơ sở của người này.');
  end if;
  return (select coalesce(jsonb_agg(jsonb_build_object('code', b.code, 'name', b.name) order by b.code), '[]'::jsonb)
            from app.branch_member m join app.branch b on b.id = m.branch_id
           where m.user_id = p_user_id and m.is_active);
end;
$$;

grant execute on function app.my_branch_ids(), app.admin_set_branch_members(uuid, text[]), app.get_user_branch_members(uuid) to authenticated;
-- user_in_branch chỉ dùng trong hàm nghiệp vụ (security definer, không tự kiểm quyền): không cho người đăng nhập gọi thẳng,
-- kẻo dò được người bất kỳ thuộc cơ sở nào (Ra soát 14/12, như mig 577).
revoke all on function app.user_in_branch(uuid, uuid) from public, anon, authenticated;
