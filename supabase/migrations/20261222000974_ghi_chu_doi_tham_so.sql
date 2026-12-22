-- Migration 974 (QT-L3, soi UX 22/12 dòng 9; Chat 19:38 OK thiết kế): đổi tham số nghiệp vụ có ô «Ghi chú lý do».
--   (1) Bảng app.setting_change_note: mỗi lần đổi một ghi chú, gắn đúng dòng nhật ký audit_log của lần đổi (audit_id).
--   (2) app.set_setting, app.clear_setting_override (bản mig 005) thêm p_note (không bắt buộc). Ghi chú rỗng thì không lưu.
--   (3) app.list_setting_history (bản mig 480): mỗi dòng lịch sử trả kèm «note» (ghi chú có audit_id = id dòng lịch sử).
--   Không đổi gì (giá trị như cũ, không có dòng nhật ký mới) thì không lưu ghi chú.
-- Ai gọi: như cũ (app.assert_config_writer: Admin đã xác thực hai bước). Kiểm thử: 974_ghi_chu_doi_tham_so.test.sql.

select set_config('hmt.migration', 'on', false);

create table app.setting_change_note (
  id uuid primary key default gen_random_uuid(),
  setting_key text not null references app.setting_def (key),
  branch_id uuid references app.branch (id),
  -- Không đặt khoá ngoại tới audit_log: khoá ngoại làm «truncate app.audit_log» báo lỗi 0A000 trước khi trigger chặn chạy
  -- (bài 002 đòi HMT_NHAT_KY_CHI_THEM). Hàm add_setting_note chỉ ghi audit_id lấy từ audit_log nên luôn khớp.
  audit_id bigint not null unique,
  note text not null check (char_length(btrim(note)) between 1 and 500), -- allow-number: độ dài tối đa ghi chú, trùng giới hạn ở giao diện
  created_at timestamptz not null default now(),
  created_by uuid,
  updated_at timestamptz not null default now(),
  updated_by uuid
);
comment on table app.setting_change_note is 'QT-L3: ghi chú lý do mỗi lần đổi tham số nghiệp vụ (giá trị chung hoặc ghi đè cơ sở). Chỉ thêm.';
-- Chỉ mục (lý do): lịch sử tra ghi chú theo audit_id (unique ở trên); setting_key, branch_id là khoá ngoại.
create index setting_change_note_key_idx on app.setting_change_note (setting_key);
create index setting_change_note_branch_idx on app.setting_change_note (branch_id);
select app.apply_standard('app.setting_change_note');
alter table app.setting_change_note enable row level security;
revoke all on app.setting_change_note from public, anon, authenticated;
-- Không cấp quyền đọc thẳng: chỉ đọc qua app.list_setting_history (Admin).
-- Dọn dữ liệu theo cơ sở (mig 852): giữ như cấu hình.
insert into app.purge_scope (table_name, action, phase, note)
values ('app.setting_change_note'::regclass, 'GIU', 1, 'Giữ (nhật ký cấu hình)');

-- app.set_setting (bản 20261010000005_cai_dat.sql) thêm p_note.
drop function app.set_setting(text, text, uuid);
create function app.set_setting(p_key text, p_value text, p_branch_id uuid default null, p_note text default null)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform app.assert_config_writer();
  if not exists (select from app.setting_def where key = p_key) then
    perform app.raise_error('HMT_CAI_DAT_KHONG_CO', format('Chưa khai báo tham số "%s".', p_key));
  end if;

  if p_branch_id is null then
    update app.setting_def set value = p_value where key = p_key;
  else
    insert into app.setting_branch (setting_key, branch_id, value)
    values (p_key, p_branch_id, p_value)
    on conflict (setting_key, branch_id) do update set value = excluded.value, is_active = true;
  end if;
  -- Mig 974: ghi chú lý do (không bắt buộc) gắn dòng nhật ký vừa ghi.
  perform app.add_setting_note(p_key, p_branch_id, p_note);
end;
$$;

-- app.clear_setting_override (bản 20261010000005_cai_dat.sql) thêm p_note.
drop function app.clear_setting_override(text, uuid);
create function app.clear_setting_override(p_key text, p_branch_id uuid, p_note text default null)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform app.assert_config_writer();
  update app.setting_branch set is_active = false where setting_key = p_key and branch_id = p_branch_id;
  perform app.add_setting_note(p_key, p_branch_id, p_note);
end;
$$;

-- app.add_setting_note(tham số, cơ sở, ghi chú): nội bộ, gọi SAU khi đổi. Gắn ghi chú vào dòng nhật ký mới nhất của bản ghi (setting_def
-- hoặc setting_branch) nếu dòng đó do giao dịch này ghi và chưa có ghi chú. Ghi chú rỗng thì bỏ qua; quá dài thì lỗi có mã.
create function app.add_setting_note(p_key text, p_branch_id uuid, p_note text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_note text := nullif(btrim(coalesce(p_note, '')), '');
  v_audit bigint;
begin
  if v_note is null then
    return;
  end if;
  if char_length(v_note) > 500 then -- allow-number: độ dài tối đa ghi chú, trùng ràng buộc cột
    perform app.raise_error('HMT_GHI_CHU_QUA_DAI', 'Ghi chú tối đa 500 ký tự.'); -- allow-number: như trên
  end if;
  select l.id into v_audit
    from app.audit_log l
   where (p_branch_id is null
          and l.table_id = (select id from app.audited_table where table_name = 'app.setting_def')
          and l.record_id = (select d.id from app.setting_def d where d.key = p_key))
      or (p_branch_id is not null
          and l.table_id = (select id from app.audited_table where table_name = 'app.setting_branch')
          and l.record_id = (select b.id from app.setting_branch b where b.setting_key = p_key and b.branch_id = p_branch_id))
   order by l.id desc limit 1;
  -- Giá trị không đổi thì không có dòng nhật ký mới (dòng mới nhất của giao dịch trước, đã qua thời điểm now()): không lưu ghi chú.
  if v_audit is null or (select l.at from app.audit_log l where l.id = v_audit) <> now()
     or exists (select from app.setting_change_note n where n.audit_id = v_audit) then
    return;
  end if;
  insert into app.setting_change_note (setting_key, branch_id, audit_id, note) values (p_key, p_branch_id, v_audit, v_note);
end;
$$;

revoke all on function app.set_setting(text, text, uuid, text), app.clear_setting_override(text, uuid, text) from public, anon;
grant execute on function app.set_setting(text, text, uuid, text), app.clear_setting_override(text, uuid, text) to authenticated;
revoke all on function app.add_setting_note(text, uuid, text) from public, anon, authenticated;

-- app.list_setting_history (bản 20261121000480_qt09_list_setting_history.sql): thêm «note».
create or replace function app.list_setting_history(
  p_key text default null, p_limit integer default null, p_offset integer default 0)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_limit integer := least(greatest(coalesce(p_limit, app.get_setting_int('list_page_size_default')), 1),
                           app.get_setting_int('list_page_size_max'));
  v_offset integer := greatest(coalesce(p_offset, 0), 0);
  v_def_table smallint;
  v_branch_table smallint;
  v_result jsonb;
begin
  -- Luật S03-12: chỉ Admin đọc nhật ký cấu hình.
  if not app.has_permission('ADMIN', 'XEM') then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Chỉ quản trị viên (đã xác thực hai bước) được xem lịch sử thay đổi tham số.');
  end if;
  select id into v_def_table from app.audited_table where table_name = 'app.setting_def';
  select id into v_branch_table from app.audited_table where table_name = 'app.setting_branch';

  with ev as not materialized (
    -- Giá trị chung: lần đổi cột value của setting_def.
    select l.id, l.at, l.actor, d.key as setting_key, null::uuid as branch_id, null::text as branch_code, l.action::text as action,
           l.changes -> 'value' ->> 0 as old_value, l.changes -> 'value' ->> 1 as new_value
      from app.audit_log l
      join app.setting_def d on d.id = l.record_id
     where l.table_id = v_def_table
       and l.action = 'U' and l.changes ? 'value'
       and (p_key is null or d.key = p_key)
    union all
    -- Ghi đè theo cơ sở: tạo, đổi giá trị, bỏ hoặc bật lại (is_active).
    select l.id, l.at, l.actor, b.setting_key, b.branch_id, c.code, l.action::text,
           case when l.changes ? 'value' then l.changes -> 'value' ->> 0
                when (l.changes -> 'is_active' ->> 1) = 'false' then b.value end,
           case when l.changes ? 'value' then l.changes -> 'value' ->> 1
                when (l.changes -> 'is_active' ->> 1) = 'true' then b.value end
      from app.audit_log l
      join app.setting_branch b on b.id = l.record_id
      join app.branch c on c.id = b.branch_id
     where l.table_id = v_branch_table
       and (l.action = 'I' or (l.action = 'U' and (l.changes ? 'value' or l.changes ? 'is_active')))
       and (p_key is null or b.setting_key = p_key)
  ),
  page as (select * from ev order by ev.at desc, ev.id desc limit v_limit offset v_offset)
  select jsonb_build_object(
           'total', (select count(*) from ev),
           'rows', coalesce(jsonb_agg(jsonb_build_object(
             'id', p.id, 'at', p.at, 'setting_key', p.setting_key, 'branch_code', p.branch_code,
             'action', p.action, 'old_value', p.old_value, 'new_value', p.new_value,
             'actor_name', app.staff_display_name(p.actor),
             -- Mig 974: ghi chú lý do của đúng lần đổi.
             'note', (select n.note from app.setting_change_note n where n.audit_id = p.id))
             order by p.at desc, p.id desc), '[]'::jsonb))
    into v_result
    from page p;
  return v_result;
end;
$$;

select set_config('hmt.migration', '', false);
