-- Mig 1106 (Q-197, anh OK 13:11 25/12; Chat 13:12 cấp số; mức CAO: bảng mới, quyền, trigger trên bảng nghiệp vụ). CHUÔNG THÔNG BÁO, phần máy chủ.
-- Kịch bản: HOP-THU/KICH-BAN/CHUONG-THONG-BAO.md. Giao diện (màn Cấu hình › Thông báo, ô nổi, tiếng): PR sau, chờ khung Design.
-- Làm gì:
--   (1) Danh mục loại thông báo thêm 8 loại; danh mục tiếng chuông (danh sách cố định); 4 tham số.
--   (2) Bảng app.notification_kind_config: mỗi loại một dòng (đang bật, vai nhận, kêu, tiếng, bắt buộc). Ai đăng nhập cũng đọc; Quản trị sửa qua hàm.
--   (3) Bảng app.notification_pref: âm lượng, tắt tiếng tới lúc nào của từng người. Chỉ đọc, sửa của mình.
--   (4) MỘT hàm trong app.notify(...): mọi chỗ tạo thông báo đi qua đây (4 chỗ cũ chuyển sang, xem mục 7).
--   (5) Trigger: cơ hội mới; được giao cơ hội, lead, ticket; ticket mới; đơn, phiếu đã duyệt hoặc từ chối.
--   (6) Hàm đọc của chuông app.notification_poll(mốc): tự sinh phần theo giờ và chờ duyệt của CHÍNH người gọi (không cần pg_cron,
--       vì pg_cron có thể chưa bật ở bản chính), trả thông báo mới từ mốc, có kêu không, mã tiếng.
-- Luật chung (Q-197):
--   - Nạp dữ liệu (mọi app.import_*, lần nạp, cổng nạp), dữ liệu mẫu (app.demo_*), migration KHÔNG tạo thông báo.
--   - Lỗi khi tạo thông báo không làm hỏng nghiệp vụ gốc (bắt lỗi, chỉ ghi WARNING).
--   - Tiêu đề không chứa SĐT, số tiền: chỉ ghép mã bản ghi, tên, môn, cơ sở; app.notify che chuỗi số dài phòng khi lọt.
-- SQL động: không.

select set_config('hmt.migration', 'on', false);

-- ---------------------------------------------------------------------------
-- 1. Danh mục, tham số
-- ---------------------------------------------------------------------------
insert into app.catalog_item (catalog_code, code, name, sort_order, is_locked) values
  ('NOTIFICATION_KIND', 'CO_HOI_MOI', 'Cơ hội mới', 10, true),
  ('NOTIFICATION_KIND', 'GIAO_CO_HOI', 'Được giao cơ hội', 11, true),
  ('NOTIFICATION_KIND', 'GIAO_LEAD', 'Được giao lead', 12, true),
  ('NOTIFICATION_KIND', 'GIAO_TICKET', 'Được giao ticket', 13, true),
  ('NOTIFICATION_KIND', 'TICKET_MOI', 'Ticket, khiếu nại mới', 14, true),
  ('NOTIFICATION_KIND', 'CHO_DUYET', 'Đơn, phiếu chờ duyệt', 15, true),
  ('NOTIFICATION_KIND', 'KET_QUA_DUYET', 'Đơn, phiếu đã duyệt hoặc từ chối', 16, true),
  ('NOTIFICATION_KIND', 'TICKET_SAP_QUA_HAN', 'Ticket sắp quá hạn', 17, true),
  ('NOTIFICATION_KIND', 'LICH_HEN_SAP_TOI', 'Tới giờ lịch hẹn', 18, true);

insert into app.catalog (code, name, kind, parent_catalog, linked_catalog, description, sort_order) values
  ('NOTIFICATION_SOUND', 'Tiếng chuông thông báo', 'HE_THONG', null, null,
   'Danh sách tiếng cố định của chuông thông báo (Q-197). Tệp tiếng nằm trong giao diện theo mã; không thêm mã khi giao diện chưa có tệp.', 61);
insert into app.catalog_item (catalog_code, code, name, sort_order, is_locked) values
  ('NOTIFICATION_SOUND', 'CHUONG', 'Chuông', 1, true),
  ('NOTIFICATION_SOUND', 'DING', 'Ding', 2, true),
  ('NOTIFICATION_SOUND', 'NHE', 'Nhẹ', 3, true),
  ('NOTIFICATION_SOUND', 'GAP', 'Gấp', 4, true);

insert into app.setting_def
  (key, name, value_type, unit, min_value, max_value, value, allow_branch_override, module, legacy_ref, description)
values
  ('notification_appointment_before_minutes', 'Báo trước lịch hẹn', 'INT', 'phút', 5, 120, '15', false, null, null,
   'Chuông báo người phụ trách khi lịch hẹn Chưa làm còn chừng này phút (Q-197).'),
  ('notification_ticket_due_soon_hours', 'Báo ticket sắp quá hạn', 'INT', 'giờ', 1, 48, '4', false, null, null,
   'Chuông báo người được giao khi ticket còn mở và hạn xử lý còn chừng này giờ (Q-197).'),
  ('notification_generate_interval_seconds', 'Chu kỳ chuông tự sinh thông báo theo giờ', 'INT', 'giây', 15, 600, '60', false, null, null,
   'Hàm đọc của chuông sinh thông báo chờ duyệt, lịch hẹn, ticket sắp quá hạn cho chính người gọi, cách nhau tối thiểu chừng này giây (Q-197).'),
  ('notification_poll_max_rows', 'Số thông báo mới tối đa mỗi lần chuông hỏi', 'INT', 'dòng', 10, 100, '50', false, null, null,
   'Mỗi lần chuông hỏi chỉ trả tối đa chừng này thông báo mới; nhiều hơn thì giao diện mở danh sách (Q-197).');

-- ---------------------------------------------------------------------------
-- 2. Thông báo: khoá chống trùng cho loại tự sinh theo giờ, chờ duyệt
-- ---------------------------------------------------------------------------
-- ref_key: khoá phụ của loại tự sinh (vd «DON_HANG:1» = đơn chờ cấp 1; giờ hẹn). Cùng người + loại + bản ghi + khoá chỉ tạo MỘT lần, kể cả đã đọc,
-- nên chuông hỏi lại không sinh lại. Loại tạo từ trigger để null: chống trùng khi còn chưa đọc (trong app.notify).
alter table app.notification add column ref_key text;
-- ref_kind: loại bản ghi cho giao diện mở đúng màn khi entity_type không có trong note_target (vd TICKET, HOAN_PHI, DUNG_HOC, BAO_LUU, CHUYEN_LOP,
-- PHIEU_NGHIEP_VU, YEU_CAU_BUOI). Chỉ để hiển thị, không dùng cho quyền.
alter table app.notification add column ref_kind text;
-- Chỉ mục (lý do): chống trùng loại tự sinh (on conflict do nothing).
-- NULLS NOT DISTINCT: thông báo không gắn bản ghi (entity_id null) vẫn chống trùng theo khoá phụ (Chat 14:42).
create unique index notification_ref_key_uq on app.notification (user_id, kind, entity_id, ref_key) nulls not distinct where ref_key is not null;

-- ---------------------------------------------------------------------------
-- 3. Cấu hình theo loại
-- ---------------------------------------------------------------------------
create table app.notification_kind_config (
  id uuid primary key default gen_random_uuid(),
  kind text not null unique,
  is_enabled boolean not null default true,
  -- Vai nhận: chỉ dùng cho loại báo theo vai của cơ sở (recipient_rule = VAI_CO_SO, hoặc dự phòng của NGUOI_PHU_TRACH).
  recipient_roles text[] not null default '{}',
  -- Luật chọn người nhận (cố định theo loại, không sửa qua màn): NGUOI_PHU_TRACH, NGUOI_DUOC_GIAO, VAI_CO_SO, NGUOI_DUYET, NGUOI_TAO,
  -- NGUOI_DUOC_NHAC, GIAO_VIEN.
  recipient_rule text not null check (recipient_rule in ('NGUOI_PHU_TRACH', 'NGUOI_DUOC_GIAO', 'VAI_CO_SO', 'NGUOI_DUYET', 'NGUOI_TAO',
                                                          'NGUOI_DUOC_NHAC', 'GIAO_VIEN')),
  play_sound boolean not null default false,
  sound_catalog text not null default 'NOTIFICATION_SOUND' check (sound_catalog = 'NOTIFICATION_SOUND'),
  sound_code text not null default 'CHUONG',
  -- Bắt buộc: Quản trị không tắt được; vẫn kêu khi người dùng đang tắt tiếng tạm thời.
  is_mandatory boolean not null default false,
  created_at timestamptz not null default now(),
  created_by uuid,
  updated_at timestamptz not null default now(),
  updated_by uuid,
  foreign key (sound_catalog, sound_code) references app.catalog_item (catalog_code, code),
  check (not is_mandatory or is_enabled)
);
comment on table app.notification_kind_config is 'Cấu hình chuông theo loại thông báo (Q-197): bật, vai nhận, kêu, tiếng, bắt buộc. Sửa qua app.save_notification_kind_config.';
select app.apply_standard('app.notification_kind_config');
alter table app.notification_kind_config enable row level security;
revoke all on app.notification_kind_config from public, anon, authenticated;
-- Ai đăng nhập đủ bước cũng đọc (giao diện cần biết loại nào kêu, tiếng gì). Không ai ghi thẳng.
create policy notification_kind_config_read on app.notification_kind_config for select to authenticated
  using ((select app.current_user_ready()));
grant select on app.notification_kind_config to authenticated;

-- Mặc định đúng bảng Q-197 (KÊU / KHÔNG KÊU). Bắt buộc mặc định Không ở mọi loại (Chat 13:41); Quản trị bật ở màn cấu hình.
insert into app.notification_kind_config (kind, is_enabled, recipient_roles, recipient_rule, play_sound, sound_code, is_mandatory) values
  ('CO_HOI_MOI', true, '{BRANCH_MANAGER,SALES}', 'NGUOI_PHU_TRACH', true, 'CHUONG', false),
  ('GIAO_CO_HOI', true, '{}', 'NGUOI_DUOC_GIAO', true, 'DING', false),
  ('GIAO_LEAD', true, '{}', 'NGUOI_DUOC_GIAO', true, 'DING', false),
  ('GIAO_TICKET', true, '{}', 'NGUOI_DUOC_GIAO', true, 'DING', false),
  ('TICKET_MOI', true, '{CSKH}', 'VAI_CO_SO', true, 'GAP', false),
  ('PH_KHONG_DONG_Y', true, '{BRANCH_MANAGER}', 'VAI_CO_SO', true, 'GAP', false),
  ('CHO_DUYET', true, '{}', 'NGUOI_DUYET', true, 'CHUONG', false),
  ('LICH_HEN_SAP_TOI', true, '{}', 'NGUOI_PHU_TRACH', true, 'NHE', false),
  ('KET_QUA_DUYET', true, '{}', 'NGUOI_TAO', false, 'NHE', false),
  ('PHIEU_DA_DUYET', true, '{}', 'NGUOI_TAO', false, 'NHE', false),
  ('MENTION', true, '{}', 'NGUOI_DUOC_NHAC', false, 'NHE', false),
  ('TICKET_SAP_QUA_HAN', true, '{}', 'NGUOI_DUOC_GIAO', false, 'NHE', false),
  ('NHAC_HOAN_TAT_BUOI', true, '{}', 'GIAO_VIEN', false, 'NHE', false);

-- Luật: loại phải có trong danh mục NOTIFICATION_KIND; vai nhận phải là vai có thật; loại bắt buộc luôn bật.
create or replace function app.tg_notification_kind_config_rules()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  perform app.assert_catalog_code_active('NOTIFICATION_KIND', new.kind);
  perform app.assert_catalog_code_active('NOTIFICATION_SOUND', new.sound_code);
  if exists (select from unnest(new.recipient_roles) r where not exists (select from app.role x where x.code = r)) then
    perform app.raise_error('HMT_VAI_KHONG_CO', 'Có vai nhận không có trong danh sách vai trò.');
  end if;
  return new;
end;
$$;
create trigger notification_kind_config_rules before insert or update on app.notification_kind_config
  for each row execute function app.tg_notification_kind_config_rules();

-- ---------------------------------------------------------------------------
-- 4. Tuỳ chọn cá nhân
-- ---------------------------------------------------------------------------
create table app.notification_pref (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null unique references app.user_account (id),
  volume integer not null default 80 check (volume between 0 and 100), -- allow-number: âm lượng phần trăm
  mute_until timestamptz,
  created_at timestamptz not null default now(),
  created_by uuid,
  updated_at timestamptz not null default now(),
  updated_by uuid
);
comment on table app.notification_pref is 'Tuỳ chọn chuông của từng người (Q-197): âm lượng, tắt tiếng tạm thời. Sửa qua app.save_notification_pref.';
-- (user_id) đã có chỉ mục của ràng buộc unique: đọc tuỳ chọn của mình theo user_id.
alter table app.notification_pref enable row level security;
revoke all on app.notification_pref from public, anon, authenticated;
create policy notification_pref_read_own on app.notification_pref for select to authenticated
  using (user_id = (select auth.uid()) and (select app.current_user_ready()));
grant select (id, user_id, volume, mute_until, updated_at) on app.notification_pref to authenticated;
select app.apply_standard('app.notification_pref');

-- Lần cuối chuông tự sinh thông báo cho từng người (app.notification_poll). Bảng kỹ thuật, ghi mỗi phút mỗi người nên KHÔNG ghi nhật ký;
-- không ai đọc, ghi thẳng (chỉ hàm security definer).
create table app.notification_generate_state (
  user_id uuid primary key references app.user_account (id),
  generated_at timestamptz not null
);
comment on table app.notification_generate_state is 'Mốc lần cuối chuông tự sinh thông báo theo giờ, chờ duyệt cho từng người (Q-197). Bảng kỹ thuật.';
alter table app.notification_generate_state enable row level security;
revoke all on app.notification_generate_state from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- 5. Hàm chung tạo thông báo
-- ---------------------------------------------------------------------------
-- app.notify_suppressed: đang nạp dữ liệu, dựng dữ liệu mẫu hay chạy migration thì không tạo thông báo (Q-197).
-- Ai gọi: chỉ app.notify. Dấu hiệu: cờ phiên hmt.migration, hmt.import_run (lần nạp), hmt.import_gate (cổng nạp), hmt.demo_sales (dữ liệu mẫu),
-- hmt.no_notify (đồng bộ hàng loạt sau này tự đặt); hoặc trong ngăn gọi có hàm app.import_* / app.demo_* (đọc PG_CONTEXT: mọi đường nạp đều
-- đi qua các hàm này, nên không phải sửa từng hàm nạp).
create or replace function app.notify_suppressed()
returns boolean
language plpgsql
stable
set search_path = ''
as $$
declare
  v_ctx text;
begin
  if coalesce(current_setting('hmt.migration', true), '') = 'on'
     or nullif(current_setting('hmt.import_run', true), '') is not null
     or coalesce(current_setting('hmt.import_gate', true), '') = 'on'
     or coalesce(current_setting('hmt.demo_sales', true), '') = 'on'
     or coalesce(current_setting('hmt.no_notify', true), '') = 'on' then
    return true;
  end if;
  get diagnostics v_ctx = pg_context;
  -- PL/pgSQL ghi «function app.import_x(...)», hàm SQL ghi «SQL function "import_x"».
  return v_ctx ~ '(function app\.|SQL function ")(import|demo)_';
end;
$$;
revoke execute on function app.notify_suppressed() from public, anon, authenticated;

-- app.notify_role_users: người nhận theo vai của loại (cấu hình «Vai nhận») ở một cơ sở: vai đang dùng, tài khoản không khoá,
-- thuộc cơ sở (cơ sở chính hoặc thành viên Bật, như app.user_in_branch). Ai gọi: chỉ hàm thông báo.
create or replace function app.notify_role_users(p_kind text, p_branch uuid)
returns uuid[]
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce(array_agg(distinct ua.id), '{}'::uuid[])
    from app.notification_kind_config k
    join app.user_role ur on ur.is_active and ur.role_code = any (k.recipient_roles)
    join app.user_account ua on ua.id = ur.user_id and not ua.is_locked
   where k.kind = p_kind and p_branch is not null
     and (ua.branch_id = p_branch
          or exists (select from app.branch_member m join app.branch b on b.id = m.branch_id and b.is_active
                      where m.user_id = ua.id and m.branch_id = p_branch and m.is_active));
$$;
revoke execute on function app.notify_role_users(text, uuid) from public, anon, authenticated;

-- app.notify: MỘT chỗ tạo thông báo (Q-197). Ai gọi: chỉ hàm nghiệp vụ, trigger (không cấp cho người dùng).
-- Đầu vào: loại, danh sách người nhận, tiêu đề, loại bản ghi (note_target hoặc null), id bản ghi, người làm (mặc định người đang đăng nhập),
--   khoá phụ (loại tự sinh), ghi chú (loại nhắc tên), loại bản ghi cho giao diện (ref_kind).
-- Luật: bỏ khi đang nạp, dữ liệu mẫu (app.notify_suppressed); bỏ loại đang tắt; bỏ tài khoản khoá; bỏ chính người vừa thao tác;
--   loại không có khoá phụ: không tạo trùng cùng loại + bản ghi + người khi dòng cũ còn chưa đọc; có khoá phụ: mỗi khoá một lần.
--   Tiêu đề không mang SĐT: chuỗi số dài từ 8 chữ số (kể cả có dấu cách, chấm) bị che.
--   Lỗi bất kỳ: không làm hỏng nghiệp vụ gốc, chỉ ghi WARNING, trả 0.
-- Kết quả: số thông báo vừa tạo.
create or replace function app.notify(p_kind text, p_users uuid[], p_title text, p_entity_type text default null, p_entity_id uuid default null,
                                      p_actor uuid default auth.uid(), p_ref_key text default null, p_note_id uuid default null,
                                      p_ref_kind text default null)
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_title text;
  v_count integer := 0;
begin
  if p_users is null or cardinality(p_users) = 0 or app.notify_suppressed() then
    return 0;
  end if;
  -- Luật: loại đang tắt thì không tạo.
  if not exists (select from app.notification_kind_config k where k.kind = p_kind and k.is_enabled) then
    return 0;
  end if;
  begin
    -- Luật: tiêu đề không mang SĐT (che chuỗi số dài); cắt độ dài cho gọn chuông.
    v_title := left(regexp_replace(btrim(p_title), '\+?[0-9][0-9 .]{6,}[0-9]', '…', 'g'), 200); -- allow-number: độ dài tối đa tiêu đề thông báo
    insert into app.notification (user_id, kind, title, entity_type, entity_id, note_id, actor_id, ref_key, ref_kind)
    select x.u, p_kind, v_title, p_entity_type, p_entity_id, p_note_id, p_actor, p_ref_key, p_ref_kind
      from (select distinct u from unnest(p_users) u where u is not null) x
      join app.user_account ua on ua.id = x.u and not ua.is_locked
     -- Luật: không báo cho chính người vừa thao tác.
     where x.u is distinct from p_actor
       -- Luật chống trùng (loại tạo từ trigger): còn dòng chưa đọc cùng loại + bản ghi thì thôi.
       and (p_ref_key is not null or p_entity_id is null
            or not exists (select from app.notification n
                            where n.user_id = x.u and n.read_at is null and n.kind = p_kind and n.entity_id = p_entity_id))
    on conflict (user_id, kind, entity_id, ref_key) where ref_key is not null do nothing;
    get diagnostics v_count = row_count;
  exception when others then
    -- Luật: lỗi tạo thông báo không làm hỏng nghiệp vụ gốc.
    raise warning 'HMT_THONG_BAO_LOI % (%)', p_kind, sqlstate;
    return 0;
  end;
  return v_count;
end;
$$;
revoke execute on function app.notify(text, uuid[], text, text, uuid, uuid, text, uuid, text) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- 6. Cấu hình, tuỳ chọn: hàm đọc, hàm lưu
-- ---------------------------------------------------------------------------
-- app.notification_kind_configs(): bảng Cấu hình › Thông báo. Ai gọi: ai đăng nhập đủ bước (chuông cần biết loại nào kêu).
-- Kết quả: [{kind, name, is_enabled, recipient_rule, recipient_roles, recipient_role_names, play_sound, sound_code, sound_name, is_mandatory,
--   updated_at, updated_by_name}] theo thứ tự danh mục.
-- app.notification_roles_editable: loại nào cho Quản trị chọn «Vai nhận» (Chat 13:41): loại gửi theo vai (TICKET_MOI, PH_KHONG_DONG_Y)
-- và dự phòng của «Cơ hội mới» khi người phụ trách bị khoá. Loại gửi đích danh thì không. Ai gọi: hàm cấu hình thông báo.
create or replace function app.notification_roles_editable(p_kind text, p_rule text)
returns boolean
language sql
immutable
set search_path = ''
as $$
  select p_rule = 'VAI_CO_SO' or (p_rule = 'NGUOI_PHU_TRACH' and p_kind = 'CO_HOI_MOI');
$$;

-- app.notification_rule_name: tên tiếng Việt của luật người nhận (danh sách cố định theo ràng buộc của bảng cấu hình).
create or replace function app.notification_rule_name(p_rule text)
returns text
language sql
immutable
set search_path = ''
as $$
  select case p_rule
           when 'NGUOI_PHU_TRACH' then 'Người phụ trách' when 'NGUOI_DUOC_GIAO' then 'Người được giao'
           when 'VAI_CO_SO' then 'Vai ở cơ sở' when 'NGUOI_DUYET' then 'Người duyệt' when 'NGUOI_TAO' then 'Người tạo'
           when 'NGUOI_DUOC_NHAC' then 'Người được nhắc' when 'GIAO_VIEN' then 'Giáo viên' end;
$$;
revoke execute on function app.notification_roles_editable(text, text) from public, anon;
revoke execute on function app.notification_rule_name(text) from public, anon;

create or replace function app.notification_kind_configs()
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  if auth.uid() is null or not app.current_user_ready() then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn chưa đăng nhập đủ bước.');
  end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object(
             'kind', k.kind, 'name', ci.name, 'is_enabled', k.is_enabled, 'recipient_rule', k.recipient_rule,
             'recipient_rule_name', app.notification_rule_name(k.recipient_rule),
             'roles_editable', app.notification_roles_editable(k.kind, k.recipient_rule),
             'recipient_roles', to_jsonb(k.recipient_roles),
             'recipient_role_names', (select coalesce(jsonb_agg(r.name order by r.sort_order), '[]'::jsonb) from app.role r where r.code = any (k.recipient_roles)),
             'play_sound', k.play_sound, 'sound_code', k.sound_code, 'sound_name', si.name, 'is_mandatory', k.is_mandatory,
             'updated_at', k.updated_at, 'updated_by_name', ua.display_name)
           order by ci.sort_order, k.kind)
      from app.notification_kind_config k
      join app.catalog_item ci on ci.catalog_code = 'NOTIFICATION_KIND' and ci.code = k.kind
      join app.catalog_item si on si.catalog_code = 'NOTIFICATION_SOUND' and si.code = k.sound_code
      left join app.user_account ua on ua.id = k.updated_by), '[]'::jsonb);
end;
$$;
revoke execute on function app.notification_kind_configs() from public, anon;
grant execute on function app.notification_kind_configs() to authenticated;

-- app.save_notification_kind_config: Quản trị sửa một loại. Ai gọi: ADMIN · Sửa. Ghi nhật ký qua trigger chuẩn (audit_log).
-- Đầu vào: loại, đang bật, vai nhận (chỉ loại báo theo vai: VAI_CO_SO, dự phòng của NGUOI_PHU_TRACH), kêu, mã tiếng.
-- Luật: loại bắt buộc không tắt được; mã tiếng trong danh mục NOTIFICATION_SOUND; vai nhận có thật. Kết quả: dòng sau khi lưu.
create or replace function app.save_notification_kind_config(p_kind text, p_is_enabled boolean, p_recipient_roles text[], p_play_sound boolean,
                                                             p_sound_code text, p_is_mandatory boolean default null)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  k app.notification_kind_config;
begin
  -- Luật: chỉ Quản trị sửa cấu hình thông báo.
  if not (coalesce(app.has_permission('ADMIN', 'SUA'), false) and app.current_user_ready() and app.mfa_satisfied()) then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Chỉ quản trị viên (đã xác thực hai bước) được sửa cấu hình thông báo.');
  end if;
  select * into k from app.notification_kind_config where kind = p_kind for update;
  if k.id is null then
    perform app.raise_error('HMT_KHONG_TIM_THAY', 'Không có loại thông báo này.');
  end if;
  if p_is_enabled is null or p_play_sound is null or p_sound_code is null then
    perform app.raise_error('HMT_THIEU_THONG_TIN', 'Cần đủ: đang bật, kêu, tiếng.');
  end if;
  -- Luật: loại bắt buộc không tắt được; bật «Bắt buộc» cho loại đang tắt cũng bị chặn (p_is_mandatory null: giữ như cũ).
  if coalesce(p_is_mandatory, k.is_mandatory) and not p_is_enabled then
    perform app.raise_error('HMT_THONG_BAO_BAT_BUOC',
      case when coalesce(p_is_mandatory, false) and not k.is_mandatory then 'Loại đang tắt: bật loại này trước rồi mới đặt Bắt buộc.'
           else 'Loại thông báo bắt buộc không tắt được. Bỏ Bắt buộc trước khi tắt.' end);
  end if;
  -- Luật: vai nhận chỉ sửa ở loại báo theo vai; loại báo đúng người (phụ trách, được giao, người tạo…) giữ nguyên.
  if not app.notification_roles_editable(k.kind, k.recipient_rule)
     and coalesce(p_recipient_roles, '{}') is distinct from k.recipient_roles then
    perform app.raise_error('HMT_THONG_BAO_KHONG_DOI_VAI', 'Loại thông báo này báo đúng người liên quan, không chọn vai nhận.');
  end if;
  if k.recipient_rule = 'VAI_CO_SO' and cardinality(coalesce(p_recipient_roles, '{}')) = 0 then
    perform app.raise_error('HMT_THIEU_THONG_TIN', 'Cần chọn ít nhất một vai nhận.');
  end if;
  update app.notification_kind_config
     set is_enabled = p_is_enabled, recipient_roles = coalesce(p_recipient_roles, '{}'), play_sound = p_play_sound, sound_code = p_sound_code,
         is_mandatory = coalesce(p_is_mandatory, k.is_mandatory)
   where id = k.id;
  return (select x from jsonb_array_elements(app.notification_kind_configs()) x where x ->> 'kind' = p_kind);
end;
$$;
revoke execute on function app.save_notification_kind_config(text, boolean, text[], boolean, text, boolean) from public, anon;
grant execute on function app.save_notification_kind_config(text, boolean, text[], boolean, text, boolean) to authenticated;

-- app.save_notification_pref: người dùng chỉnh chuông của mình. Ai gọi: ai đăng nhập đủ bước, chỉ sửa của mình.
-- Đầu vào: âm lượng 0–100, tắt tiếng tới lúc nào (null = không tắt; phải sau bây giờ). Tắt tiếng chỉ tắt âm, thông báo vẫn tạo và hiện.
create or replace function app.save_notification_pref(p_volume integer, p_mute_until timestamptz default null)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_me uuid := auth.uid();
begin
  if v_me is null or not (app.current_user_ready() and app.mfa_satisfied()) then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn chưa đăng nhập đủ bước.');
  end if;
  if p_volume is null or p_volume < 0 or p_volume > 100 then -- allow-number: âm lượng phần trăm
    perform app.raise_error('HMT_AM_LUONG_SAI', 'Âm lượng từ 0 đến 100.');
  end if;
  if p_mute_until is not null and p_mute_until <= now() then
    perform app.raise_error('HMT_TAT_TIENG_SAI', 'Giờ hết tắt tiếng phải sau bây giờ.');
  end if;
  insert into app.notification_pref (user_id, volume, mute_until) values (v_me, p_volume, p_mute_until)
  on conflict (user_id) do update set volume = excluded.volume, mute_until = excluded.mute_until;
  return jsonb_build_object('volume', p_volume, 'mute_until', p_mute_until);
end;
$$;
revoke execute on function app.save_notification_pref(integer, timestamptz) from public, anon;
grant execute on function app.save_notification_pref(integer, timestamptz) to authenticated;

-- ---------------------------------------------------------------------------
-- 7. Tự sinh thông báo theo giờ và chờ duyệt cho CHÍNH người gọi
-- ---------------------------------------------------------------------------
-- Vì sao không dùng pg_cron: bản chính có thể chưa bật pg_cron (mig 104 chỉ báo NOTICE khi không bật được). Chuông hỏi khoảng 30 giây một lần,
-- nên sinh lúc người nhận đang mở trình duyệt là đủ (Q-197: cần mở trình duyệt, chậm tối đa khoảng 1 phút).
-- app.notification_generate_mine: Ai gọi: chỉ app.notification_poll (người gọi là người nhận). Mỗi khoá phụ một lần (chỉ mục notification_ref_key_uq).
--   CHO_DUYET: đúng danh sách «Việc chờ tôi duyệt» (app.my_approval_items: đúng cấp hiện tại, đúng cơ sở). Mỗi bản ghi + cấp một lần;
--     bản ghi đã rời danh sách (đã duyệt, trả lại, huỷ) thì dòng chưa đọc tự đánh dấu đã đọc.
--   LICH_HEN_SAP_TOI: lịch hẹn Chưa làm của mình, còn ≤ notification_appointment_before_minutes phút. Khoá phụ có giờ hẹn: dời giờ thì báo lại.
--   TICKET_SAP_QUA_HAN: ticket được giao cho mình, còn mở, hạn xử lý còn ≤ notification_ticket_due_soon_hours giờ. Khoá phụ có giờ hạn.
create or replace function app.notification_generate_mine()
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_me uuid := auth.uid();
  v_now timestamptz := now();
  i record;
  v_keys text[] := '{}';
begin
  -- Chờ duyệt.
  if exists (select from app.notification_kind_config k where k.kind = 'CHO_DUYET' and k.is_enabled) then
    for i in select * from app.my_approval_items() loop
      v_keys := v_keys || (i.ref_id::text || ':' || i.kind || ':' || i.level_no);
      perform app.notify('CHO_DUYET', array[v_me],
        'Chờ bạn duyệt ' || case i.kind when 'DON_HANG' then 'đơn hàng' when 'PHIEU_THU' then 'phiếu thu' when 'LOP' then 'lớp'
                                        when 'YEU_CAU_BUOI' then 'yêu cầu buổi' when 'HOAN_PHI' then 'hoàn phí' when 'DUNG_HOC' then 'dừng học'
                                        when 'BAO_LUU' then 'bảo lưu' when 'CHUYEN_LOP' then 'chuyển lớp' when 'PHIEU_NGHIEP_VU' then 'phiếu nghiệp vụ'
                                        else 'phiếu' end
          || ' ' || i.code || coalesce(' · ' || i.subject_name, '') || ' (cấp ' || i.level_label || ')',
        case i.kind when 'DON_HANG' then 'SALES_ORDER' when 'PHIEU_THU' then 'RECEIPT' when 'LOP' then 'CLASS' end,
        i.ref_id, null, i.kind || ':' || i.level_no, null, i.kind);
    end loop;
    -- Bản ghi không còn chờ mình duyệt: tự hết nhắc.
    update app.notification n set read_at = v_now
     where n.user_id = v_me and n.kind = 'CHO_DUYET' and n.read_at is null
       and not ((n.entity_id::text || ':' || n.ref_key) = any (v_keys));
  end if;

  -- Lịch hẹn sắp tới.
  -- Gắn đúng bản ghi lịch thuộc về (cơ hội, lead, học sinh, phụ huynh) để bấm mở được; tên phụ huynh lấy từ bản ghi đó.
  perform app.notify('LICH_HEN_SAP_TOI', array[v_me],
            'Lịch hẹn lúc ' || to_char(a.scheduled_at at time zone 'Asia/Ho_Chi_Minh', 'HH24:MI') || ' · ' || coalesce(act.name, 'Lịch hẹn')
              || coalesce(' · ' || coalesce(l.parent_name, po.full_name, ps.full_name, pp.full_name), ''),
            case when a.opportunity_id is not null then 'OPPORTUNITY' when a.lead_id is not null then 'LEAD'
                 when a.student_id is not null then 'STUDENT' when a.parent_id is not null then 'PARENT' end,
            coalesce(a.opportunity_id, a.lead_id, a.student_id, a.parent_id),
            null, 'HEN:' || a.id::text || ':' || a.scheduled_at::text, null, 'LICH_HEN')
     from app.appointment a
     left join app.catalog_item act on act.catalog_code = a.activity_catalog and act.code = a.activity_code
     left join app.lead l on l.id = a.lead_id
     left join app.opportunity o on o.id = a.opportunity_id
     left join app.parent po on po.id = o.parent_id
     left join app.student st on st.id = a.student_id
     left join app.parent ps on ps.id = st.parent_id
     left join app.parent pp on pp.id = a.parent_id
    where a.owner_id = v_me and a.status = 'CHUA_LAM'
      and a.scheduled_at > v_now
      and a.scheduled_at <= v_now + make_interval(mins => app.get_setting_int('notification_appointment_before_minutes')::int);

  -- Ticket sắp quá hạn xử lý.
  perform app.notify('TICKET_SAP_QUA_HAN', array[v_me],
            'Ticket ' || t.code || ' sắp quá hạn xử lý (' || to_char(t.resolve_due_at at time zone 'Asia/Ho_Chi_Minh', 'HH24:MI DD/MM') || ')',
            null, t.id, null, 'HAN:' || t.resolve_due_at::text, null, 'TICKET')
     from app.ticket t
    where t.assignee_id = v_me and t.status_code not in ('DA_XU_LY', 'DA_DONG', 'DA_HUY')
      and t.resolve_due_at > v_now
      and t.resolve_due_at <= v_now + make_interval(hours => app.get_setting_int('notification_ticket_due_soon_hours')::int);
end;
$$;
revoke execute on function app.notification_generate_mine() from public, anon, authenticated;

-- app.notification_poll: hàm đọc của chuông, gọi khoảng 30 giây một lần mỗi người. Ai gọi: ai đăng nhập đủ bước (thông báo của mình).
-- Đầu vào: p_since = next_since của lần hỏi trước (null ở lần đầu: chỉ trả số chưa đọc, không trả dòng).
-- Làm gì: (1) quá notification_generate_interval_seconds từ lần sinh trước thì sinh phần tự sinh của mình (lỗi không chặn lần hỏi);
--   (2) trả thông báo mới hơn p_since, mới nhất trước, tối đa notification_poll_max_rows.
-- Kết quả: {next_since, unread, more, volume, mute_until, items: [{id, kind, title, entity_type, entity_id, ref_kind, created_at, play_sound, sound_code}]}.
--   play_sound: loại đang kêu, dòng chưa đọc, và người dùng không tắt tiếng (loại bắt buộc vẫn kêu khi tắt tiếng). Giao diện gộp nhiều dòng kêu một lần.
--   next_since lùi 10 giây so với giờ máy chủ để không sót dòng của giao dịch đang chạy; giao diện bỏ dòng trùng theo id.
-- Hiệu năng: đọc theo chỉ mục notification_user_idx (user_id, created_at desc) và notification_unread_idx (đếm chưa đọc).
create or replace function app.notification_poll(p_since timestamptz default null)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_me uuid := auth.uid();
  v_now timestamptz := now();
  v_max integer := app.get_setting_int('notification_poll_max_rows')::int;
  v_pref app.notification_pref;
  v_muted boolean;
  v_items jsonb;
  v_n integer;
begin
  if v_me is null or not (app.current_user_ready() and app.mfa_satisfied()) then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn chưa đăng nhập đủ bước.');
  end if;

  -- (1) Tự sinh: giành lượt bằng cập nhật có điều kiện, hai tab cùng hỏi chỉ một tab sinh.
  update app.notification_generate_state set generated_at = v_now
   where user_id = v_me
     and generated_at <= v_now - make_interval(secs => app.get_setting_int('notification_generate_interval_seconds')::int);
  if not found then
    insert into app.notification_generate_state (user_id, generated_at) values (v_me, v_now) on conflict (user_id) do nothing;
  end if;
  if found then
    begin
      perform app.notification_generate_mine();
    exception when others then
      raise warning 'HMT_THONG_BAO_TU_SINH_LOI (%)', sqlstate;
    end;
  end if;

  -- (2) Dòng mới.
  select * into v_pref from app.notification_pref where user_id = v_me;
  v_muted := v_pref.mute_until is not null and v_pref.mute_until > v_now;
  if p_since is not null then
    select coalesce(jsonb_agg(jsonb_build_object(
             'id', x.id, 'kind', x.kind, 'title', x.title, 'entity_type', x.entity_type, 'entity_id', x.entity_id, 'ref_kind', x.ref_kind,
             'created_at', x.created_at,
             'play_sound', x.read_at is null and coalesce(k.play_sound, false) and (not v_muted or coalesce(k.is_mandatory, false)),
             'sound_code', k.sound_code) order by x.created_at desc), '[]'::jsonb), count(*)
      into v_items, v_n
      from (select n.* from app.notification n
             where n.user_id = v_me and n.created_at > p_since
             order by n.created_at desc limit v_max + 1) x
      left join app.notification_kind_config k on k.kind = x.kind;
    if v_n > v_max then
      v_items := v_items - v_max;
    end if;
  end if;
  return jsonb_build_object(
    'next_since', v_now - interval '10 seconds', -- allow-number: độ lùi để không sót dòng của giao dịch đang chạy
    'unread', (select count(*) from app.notification n where n.user_id = v_me and n.read_at is null),
    'more', coalesce(v_n, 0) > v_max,
    'volume', coalesce(v_pref.volume, 80), -- allow-number: âm lượng mặc định, như cột notification_pref.volume
    'mute_until', case when v_muted then v_pref.mute_until end,
    'items', coalesce(v_items, '[]'::jsonb));
end;
$$;
revoke execute on function app.notification_poll(timestamptz) from public, anon;
grant execute on function app.notification_poll(timestamptz) to authenticated;

-- ---------------------------------------------------------------------------
-- 8. Trigger tạo thông báo trên bảng nghiệp vụ
-- ---------------------------------------------------------------------------
-- Mọi trigger đi qua app.notify: đang nạp, dữ liệu mẫu thì bỏ; lỗi không làm hỏng câu lệnh gốc.

-- Cơ hội: mới (CO_HOI_MOI) và đổi người phụ trách (GIAO_CO_HOI).
-- Người nhận cơ hội mới: người phụ trách (owner_id luôn có). Người phụ trách bị khoá thì báo theo «Vai nhận» của cơ sở
-- (mặc định Trưởng cơ sở + Tuyển sinh, Q-197 «chưa giao thì Trưởng cơ sở + tư vấn cơ sở»).
create or replace function app.tg_opportunity_notify()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_users uuid[];
  v_roles uuid[];
  v_creator uuid;
  v_branch text;
  v_parent text;
begin
  if new.record_status <> 'DANG_DUNG' then
    return null;
  end if;
  select code into v_branch from app.branch where id = new.branch_id;
  -- Cơ hội không có tên học sinh: tiêu đề ghi tên phụ huynh (không SĐT).
  select p.full_name into v_parent from app.parent p where p.id = new.parent_id;
  if TG_OP = 'INSERT' then
    v_creator := coalesce(new.created_by, auth.uid());
    v_roles := app.notify_role_users('CO_HOI_MOI', new.branch_id);
    if not exists (select from app.user_account ua where ua.id = new.owner_id and not ua.is_locked) then
      -- Người phụ trách bị khoá: báo «Vai nhận» của cơ sở.
      v_users := v_roles;
    elsif new.owner_id is distinct from v_creator then
      -- Người khác tạo, giao cho người phụ trách: báo người phụ trách.
      v_users := array[new.owner_id];
    elsif not (new.owner_id = any (coalesce(v_roles, '{}'))) then
      -- Tự tạo cho mình nhưng không mang «Vai nhận» ở cơ sở này (Marketing, telesale, Hội sở nhập hộ): báo «Vai nhận» của cơ sở.
      v_users := v_roles;
    else
      -- Tư vấn của chính cơ sở tự tạo cho mình: không báo (Chat 14:42).
      v_users := '{}';
    end if;
    perform app.notify('CO_HOI_MOI', v_users,
      'Cơ hội mới ' || new.code || coalesce(': ' || v_parent, '') || coalesce(', ' || v_branch, ''),
      'OPPORTUNITY', new.id);
  elsif new.owner_id is distinct from old.owner_id then
    perform app.notify('GIAO_CO_HOI', array[new.owner_id],
      'Bạn được giao cơ hội ' || new.code || coalesce(': ' || v_parent, '') || coalesce(', ' || v_branch, ''),
      'OPPORTUNITY', new.id);
  end if;
  return null;
exception when others then
  -- Lỗi tạo thông báo không làm hỏng thao tác gốc (Chat 13:12 mục 8).
  raise warning 'HMT_THONG_BAO_LOI % (%)', TG_NAME, sqlstate;
  return null;
end;
$$;
revoke execute on function app.tg_opportunity_notify() from public, anon, authenticated;
create trigger opportunity_notify after insert or update of owner_id on app.opportunity
  for each row execute function app.tg_opportunity_notify();

-- Lead: đổi người phụ trách (GIAO_LEAD). Lead mới không báo (Q-197 chỉ báo cơ hội mới).
create or replace function app.tg_lead_notify()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if new.record_status = 'DANG_DUNG' and new.owner_id is distinct from old.owner_id then
    perform app.notify('GIAO_LEAD', array[new.owner_id],
      'Bạn được giao lead ' || new.code || coalesce(': ' || new.parent_name, ''), 'LEAD', new.id);
  end if;
  return null;
exception when others then
  -- Lỗi tạo thông báo không làm hỏng thao tác gốc (Chat 13:12 mục 8).
  raise warning 'HMT_THONG_BAO_LOI % (%)', TG_NAME, sqlstate;
  return null;
end;
$$;
revoke execute on function app.tg_lead_notify() from public, anon, authenticated;
create trigger lead_notify after update of owner_id on app.lead
  for each row execute function app.tg_lead_notify();

-- Ticket: mới (TICKET_MOI, vai nhận của cơ sở, mặc định CSKH) và được giao (GIAO_TICKET).
-- Tiêu đề chỉ mã ticket, loại, tên học sinh: không chép mô tả (có thể có SĐT).
create or replace function app.tg_ticket_notify()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_student text;
  v_label text;
begin
  select s.full_name into v_student from app.student s where s.id = new.student_id;
  v_label := case new.ticket_type when 'KN' then 'Khiếu nại' when 'GV' then 'Ticket giáo viên' else 'Ticket' end;
  if TG_OP = 'INSERT' then
    perform app.notify('TICKET_MOI', app.notify_role_users('TICKET_MOI', new.branch_id),
      v_label || ' mới ' || new.code || coalesce(' · ' || v_student, ''), null, new.id, auth.uid(), null, null, 'TICKET');
  end if;
  if new.assignee_id is not null and (TG_OP = 'INSERT' or new.assignee_id is distinct from old.assignee_id) then
    perform app.notify('GIAO_TICKET', array[new.assignee_id],
      'Bạn được giao ' || lower(v_label) || ' ' || new.code || coalesce(' · ' || v_student, ''), null, new.id, auth.uid(), null, null, 'TICKET');
  end if;
  return null;
exception when others then
  -- Lỗi tạo thông báo không làm hỏng thao tác gốc (Chat 13:12 mục 8).
  raise warning 'HMT_THONG_BAO_LOI % (%)', TG_NAME, sqlstate;
  return null;
end;
$$;
revoke execute on function app.tg_ticket_notify() from public, anon, authenticated;
create trigger ticket_notify after insert or update of assignee_id on app.ticket
  for each row execute function app.tg_ticket_notify();

-- Đơn, phiếu: kết quả duyệt (KET_QUA_DUYET) báo người tạo.
-- Luật chung cho mọi bảng: rời trạng thái chờ duyệt sang trạng thái làm tiếp = đã duyệt; sang Từ chối, hoặc về Nháp (đơn hàng, phiếu thu
-- trả lại) = bị từ chối, trả lại. Lên cấp duyệt sau (vẫn là trạng thái chờ) hay Huỷ: không báo. Người tạo tự rút lại: app.notify bỏ (chính người thao tác).
-- Phiếu nghiệp vụ Đã duyệt giữ loại PHIEU_DA_DUYET (mig 801, 804), ở đây chỉ báo Từ chối.
create or replace function app.tg_approval_result_notify()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_wait text[];
  v_label text;
  v_ref text;
  v_code text;
  v_etype text;
  v_result text;
begin
  case TG_TABLE_NAME
    when 'sales_order' then v_wait := '{DA_TRINH}'; v_label := 'Đơn hàng'; v_ref := 'DON_HANG'; v_code := new.code; v_etype := 'SALES_ORDER';
    when 'receipt' then v_wait := '{DA_GUI,CHO_KE_TOAN}'; v_label := 'Phiếu thu'; v_ref := 'PHIEU_THU'; v_code := new.code; v_etype := 'RECEIPT';
    when 'refund_request' then v_wait := '{CHO_QL,CHO_KE_TOAN}'; v_label := 'Phiếu hoàn phí'; v_ref := 'HOAN_PHI';
    when 'enrollment_stop' then v_wait := '{CHO_QL,CHO_KE_TOAN}'; v_label := 'Phiếu dừng học'; v_ref := 'DUNG_HOC';
    when 'enrollment_hold' then v_wait := '{CHO_DUYET}'; v_label := 'Phiếu bảo lưu'; v_ref := 'BAO_LUU';
    when 'class_transfer' then v_wait := '{CHO_DUYET}'; v_label := 'Phiếu chuyển lớp'; v_ref := 'CHUYEN_LOP';
    when 'session_request' then v_wait := '{CHO_DUYET}'; v_label := 'Yêu cầu buổi'; v_ref := 'YEU_CAU_BUOI'; v_code := new.code;
    when 'ticket_task' then v_wait := '{CHO_DUYET}'; v_label := 'Phiếu nghiệp vụ'; v_ref := 'PHIEU_NGHIEP_VU'; v_code := new.code;
  end case;
  if not (old.status_code = any (v_wait)) or new.status_code = any (v_wait) then
    return null;
  end if;
  if new.status_code in ('TU_CHOI', 'NHAP') then
    v_result := case new.status_code when 'NHAP' then 'bị trả lại' else 'bị từ chối' end;
  elsif new.status_code in ('HUY', 'DA_HUY') then
    return null;
  elsif TG_TABLE_NAME = 'ticket_task' then
    return null; -- Đã duyệt: trigger 804 (PHIEU_DA_DUYET).
  else
    v_result := 'đã được duyệt';
  end if;
  if v_code is null then
    -- Phiếu theo ghi danh không có mã riêng: hiện mã ghi danh (như «Việc chờ tôi duyệt»).
    select e.code into v_code from app.enrollment e where e.id = (to_jsonb(new) ->> 'enrollment_id')::uuid;
  end if;
  perform app.notify('KET_QUA_DUYET', array[new.created_by], v_label || coalesce(' ' || v_code, '') || ' ' || v_result,
                     v_etype, new.id, auth.uid(),
                     -- Mỗi lần có kết quả một khoá riêng: trả lại rồi duyệt vẫn báo cả hai, cùng giao dịch không báo lặp.
                     new.status_code || ':' || extract(epoch from now())::text, null, v_ref);
  return null;
exception when others then
  -- Lỗi tạo thông báo không làm hỏng thao tác gốc (Chat 13:12 mục 8).
  raise warning 'HMT_THONG_BAO_LOI % (%)', TG_NAME, sqlstate;
  return null;
end;
$$;
revoke execute on function app.tg_approval_result_notify() from public, anon, authenticated;
create trigger sales_order_result_notify after update of status_code on app.sales_order
  for each row when (old.status_code is distinct from new.status_code) execute function app.tg_approval_result_notify();
create trigger receipt_result_notify after update of status_code on app.receipt
  for each row when (old.status_code is distinct from new.status_code) execute function app.tg_approval_result_notify();
create trigger refund_request_result_notify after update of status_code on app.refund_request
  for each row when (old.status_code is distinct from new.status_code) execute function app.tg_approval_result_notify();
create trigger enrollment_stop_result_notify after update of status_code on app.enrollment_stop
  for each row when (old.status_code is distinct from new.status_code) execute function app.tg_approval_result_notify();
create trigger enrollment_hold_result_notify after update of status_code on app.enrollment_hold
  for each row when (old.status_code is distinct from new.status_code) execute function app.tg_approval_result_notify();
create trigger class_transfer_result_notify after update of status_code on app.class_transfer
  for each row when (old.status_code is distinct from new.status_code) execute function app.tg_approval_result_notify();
create trigger session_request_result_notify after update of status_code on app.session_request
  for each row when (old.status_code is distinct from new.status_code) execute function app.tg_approval_result_notify();
create trigger ticket_task_result_notify after update of status_code on app.ticket_task
  for each row when (old.status_code is distinct from new.status_code) execute function app.tg_approval_result_notify();

-- ---------------------------------------------------------------------------
-- 9. Bốn chỗ tạo thông báo cũ chuyển sang app.notify (thân hàm chép nguyên từ migration gốc, chỉ thay câu ghi thông báo)
-- ---------------------------------------------------------------------------
-- Nhắc tên (mig 16).
create or replace function app.add_note_mentioning(
  p_entity_type text, p_entity_id uuid, p_body text, p_mention_ids uuid[]
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_note_id uuid;
  v_ids uuid[];
  v_actor_name text;
  v_target_name text;
begin
  -- Quyền ghi chú và các luật của ghi chú: dùng lại hàm đã có.
  v_note_id := app.add_note(p_entity_type, p_entity_id, p_body);

  -- Bỏ trùng và bỏ chính mình (tự nhắc tên mình thì không báo).
  select coalesce(array_agg(distinct m), '{}') into v_ids
    from unnest(coalesce(p_mention_ids, '{}'::uuid[])) as m
   where m is not null and m is distinct from auth.uid();
  if cardinality(v_ids) = 0 then
    return v_note_id;
  end if;

  -- Luật: chỉ nhân viên, giáo viên được nhắc tên người khác.
  if not app.current_user_is_staff() then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền nhắc tên đồng nghiệp.');
  end if;

  -- Luật: số người nhắc tên trong một ghi chú không vượt tham số note_mention_max.
  if cardinality(v_ids) > app.get_setting_int('note_mention_max') then
    perform app.raise_error('HMT_NHAC_TEN_QUA_NHIEU',
      format('Một ghi chú chỉ nhắc tên tối đa %s người.', app.get_setting_int('note_mention_max')));
  end if;

  -- Luật: chỉ nhắc tên được nhân viên, giáo viên đang hoạt động (không khoá, không phải học sinh).
  if exists (select from unnest(v_ids) as m
              where not exists (select from app.user_account a
                                 where a.id = m and not a.is_locked and a.student_code is null and a.parent_code is null)) then
    perform app.raise_error('HMT_NHAC_TEN_KHONG_HOP_LE',
      'Có người được nhắc tên không còn hoạt động hoặc không phải nhân viên, giáo viên.');
  end if;

  insert into app.note_mention (note_id, user_id) select v_note_id, m from unnest(v_ids) as m;

  -- Thông báo chỉ nói ai nhắc, ở loại bản ghi nào; không chép nội dung ghi chú.
  select display_name into v_actor_name from app.user_account where id = auth.uid();
  select name into v_target_name from app.note_target where entity_type = p_entity_type;
  -- Mig 1106: tạo qua app.notify (Q-197). Hành vi giữ nguyên: đã bỏ chính mình ở trên; người được nhắc đã kiểm còn hoạt động.
  -- Khác: nhắc lại cùng người ở cùng bản ghi khi dòng cũ còn chưa đọc thì không thêm dòng (chống trùng chung).
  perform app.notify('MENTION', v_ids,
         format('%s nhắc tên bạn trong một ghi chú (%s)', coalesce(v_actor_name, 'Hệ thống'), v_target_name),
         p_entity_type, p_entity_id, auth.uid(), null, v_note_id);
  return v_note_id;
end;
$$;


-- Nhắc giáo viên hoàn tất buổi (mig 123).
create or replace function app.remind_teacher_session(p_session_id uuid)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare
  s app.class_session;
  v_class text;
begin
  s := app.assert_session_access(p_session_id, 'SESSION', 'SUA', true);
  if s.status_code <> 'DA_CHOT' then
    perform app.raise_error('HMT_BUOI_KHONG_CAN_NHAC', 'Chỉ nhắc với buổi Đã chốt mà giáo viên chưa hoàn tất.');
  end if;
  if s.teacher_id is null then
    perform app.raise_error('HMT_BUOI_CHUA_CO_GIAO_VIEN', 'Buổi này chưa có giáo viên để nhắc.');
  end if;
  select code into v_class from app.class where id = s.class_id;
  -- Mig 1106: tạo qua app.notify (Q-197). Giữ nguyên tiêu đề và người nhận (giáo viên của buổi); vẫn không gắn bản ghi như cũ (R-GV-13).
  -- Khác: giáo viên tự bấm nhắc chính mình thì không báo.
  perform app.notify('NHAC_HOAN_TAT_BUOI', array[s.teacher_id],
          format('Nhắc hoàn tất điểm danh, nhận xét: %s · Buổi %s ngày %s', v_class, coalesce(s.session_no::text, '—'), to_char(s.session_date, 'DD/MM/YYYY')),
          null, null, auth.uid());
  return true;
end;
$$;


-- Phụ huynh không đồng ý phương án (mig 643).
create or replace function app.ph_reject_proposal(p_ticket_id uuid, p_reason text)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_reason text := nullif(btrim(coalesce(p_reason, '')), '');
  v_parent_code text;
  v_parent_id uuid;
  s app.ticket;
  f app.ticket;
  v_resp_hours integer;
  v_res_hours integer;
  v_branch_code text;
  v_code text;
  v_id uuid;
  v_now timestamptz := now();
  v_reopened boolean := false;
begin
  -- Chỉ tài khoản phụ huynh còn dùng được (không khoá, không bị thu hồi phiên: app.current_user_ready, như các hàm cổng).
  select ua.parent_code into v_parent_code from app.user_account ua where ua.id = auth.uid() and (select app.current_user_ready());
  select p.id into v_parent_id from app.parent p where p.code = v_parent_code;
  if v_parent_id is null then
    perform app.raise_error('HMT_PH_KHONG_PHAI_PHU_HUYNH', 'Chỉ tài khoản phụ huynh mới dùng được chức năng này.');
  end if;
  -- Luật: lý do bắt buộc.
  if v_reason is null then
    perform app.raise_error('HMT_PH_THIEU_LY_DO', 'Quý phụ huynh vui lòng nhập lý do không đồng ý.');
  end if;
  select * into s from app.ticket where id = p_ticket_id for update;
  -- Luật: chỉ ticket của chính phụ huynh (không lộ ticket người khác: báo như không tìm thấy).
  if s.id is null or s.parent_id is distinct from v_parent_id then
    perform app.raise_error('HMT_KHONG_TIM_THAY', 'Không tìm thấy đề nghị này.');
  end if;
  perform app.require_feature('AFTERSALE', s.branch_id);
  -- Luật: phải có phương án đang chờ xác nhận (ticket Đã xử lý).
  if s.status_code <> 'DA_XU_LY' then
    perform app.raise_error('HMT_PH_KHONG_CO_PHUONG_AN', 'Đề nghị này chưa có phương án chờ xác nhận.');
  end if;

  -- Luật «đã có»: ticket theo dõi cùng ticket gốc, nguồn Phụ huynh không đồng ý, chưa huỷ.
  select * into f from app.ticket
   where related_ticket_id = s.id and channel_code = 'PH_KHONG_DONG_Y' and status_code <> 'DA_HUY'
   order by created_at desc limit 1 for update;

  if f.id is not null then
    -- Mở lại (AS-03): Đã xử lý → Đang xử lý; Đã đóng chỉ trong số ngày cho phép.
    if f.status_code = 'DA_DONG'
       and (f.closed_at is null or v_now > f.closed_at + make_interval(days => app.get_setting_int('complaint_reopen_max_days')::integer)) then
      f := null; -- quá hạn mở lại: coi như chưa có, tạo mới ở dưới
    end if;
  end if;

  if f.id is not null then
    if f.status_code in ('DA_XU_LY', 'DA_DONG') then
      update app.ticket set status_code = 'DANG_XU_LY', resolved_at = null, closed_at = null where id = f.id;
      v_reopened := true;
    end if;
    insert into app.ticket_event (ticket_id, branch_id, event_type, from_status, to_status, note)
    values (f.id, f.branch_id, 'DOI_TRANG_THAI', f.status_code, case when v_reopened then 'DANG_XU_LY' else f.status_code end,
            'Phụ huynh không đồng ý phương án: ' || v_reason);
    v_id := f.id;
    v_code := f.code;
  else
    -- Tạo mới (AS-01, AS-07): cùng loại, nhóm con, học sinh với ticket gốc; hạn chụp lúc tạo.
    select r.response_hours into v_resp_hours from app.ticket_sla_rule r where r.ticket_type = s.ticket_type and r.priority_code = s.priority_code;
    v_res_hours := app.ticket_resolve_hours(s.ticket_type, s.priority_code, s.category_code);
    select code into v_branch_code from app.branch where id = s.branch_id;
    v_code := app.issue_document_number(s.ticket_type, v_branch_code);
    insert into app.ticket (code, ticket_type, branch_id, title, description, channel_code, category_code, priority_code, team_code, parent_id,
                            student_id, class_id, enrollment_id, related_ticket_id, response_due_at, resolve_due_at)
    values (v_code, s.ticket_type, s.branch_id, left('Phụ huynh không đồng ý phương án ' || s.code, 200), -- allow-number: 200 là độ dài tối đa tiêu đề ticket
            v_reason, 'PH_KHONG_DONG_Y', s.category_code,
            s.priority_code, 'CSKH', v_parent_id, s.student_id, s.class_id, s.enrollment_id, s.id,
            v_now + make_interval(hours => v_resp_hours), v_now + make_interval(hours => v_res_hours))
    returning id into v_id;
    insert into app.ticket_event (ticket_id, branch_id, event_type, to_status, note)
    values (v_id, s.branch_id, 'TAO', 'MOI', 'Phụ huynh không đồng ý phương án: ' || v_reason);
  end if;

  -- Báo Trưởng cơ sở của cơ sở có ticket.
  -- Mig 1106: tạo qua app.notify (Q-197). Người nhận theo «Vai nhận» của loại (mặc định Trưởng cơ sở, như cũ) ở cơ sở của ticket;
  -- khác cũ: tính cả thành viên cơ sở (branch_member Bật), không chỉ cơ sở chính. Phụ huynh là người thao tác, không phải nhân sự: không bị bỏ.
  perform app.notify('PH_KHONG_DONG_Y', app.notify_role_users('PH_KHONG_DONG_Y', s.branch_id),
         'Phụ huynh không đồng ý phương án của ' || s.code, null, v_id, auth.uid(), null, null, 'TICKET');

  return jsonb_build_object('id', v_id, 'code', v_code, 'reopened', v_reopened);
end;
$$;


-- Phiếu nghiệp vụ đã duyệt (mig 801, 804).
create or replace function app.tg_ticket_task_notify_approved()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_next text;
begin
  if new.status_code = 'DA_DUYET' and old.status_code is distinct from 'DA_DUYET' then
    if app.user_can_execute_ticket_task(new.created_by, new.branch_id) then
      v_next := 'chờ bạn Thực hiện';
    else
      select 'đã chuyển tới ' || string_agg(r.name, ', ' order by r.name) || ' để Thực hiện' into v_next
        from app.permission p join app.role r on r.code = p.role_code
       where p.is_active and p.module_code = 'TICKET' and p.action_code = 'THUC_HIEN' and p.scope_code = 'CO_SO';
    end if;
    -- Báo người tạo phiếu (nếu còn tài khoản).
    -- Mig 1106: tạo qua app.notify (Q-197), giữ câu và người nhận. Khác: người duyệt cũng là người tạo thì không tự báo.
    perform app.notify('PHIEU_DA_DUYET', array[new.created_by], 'Phiếu ' || new.code || ' đã được duyệt, ' || coalesce(v_next, 'chờ Thực hiện'),
                       null, new.id, auth.uid(), null, null, 'PHIEU_NGHIEP_VU');
  elsif old.status_code = 'DA_DUYET' and new.status_code is distinct from 'DA_DUYET' then
    -- Phiếu đã Thực hiện hoặc Huỷ: tự hết nhắc.
    update app.notification set read_at = now()
     where kind = 'PHIEU_DA_DUYET' and entity_id = new.id and read_at is null;
  end if;
  return new;
end;
$$;



-- app.list_my_notifications: màn danh sách Thông báo (Code D, thư 13:50). Ai gọi: người đăng nhập đủ bước, chỉ thấy của chính mình.
-- Đầu vào: chỉ chưa đọc, các loại, từ ngày, đến ngày (ngày giờ VN), vị trí, số dòng (mặc định, tối đa theo tham số list_page_size_*).
-- Kết quả: {total, rows:[{id, kind, kind_name, title, entity_type, entity_id, ref_kind, actor_name, read_at, created_at}]}.
-- actor_name null khi hệ thống tạo (giao diện ghi «Hệ thống»). Đọc tên người làm qua hàm vì Tuyển sinh không đọc được bảng tài khoản.
create or replace function app.list_my_notifications(p_unread_only boolean default false, p_kinds text[] default null, p_from date default null,
                                                     p_to date default null, p_offset integer default 0, p_limit integer default null)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_me uuid := auth.uid();
  v_limit integer := least(coalesce(p_limit, app.get_setting_int('list_page_size_default')), app.get_setting_int('list_page_size_max'))::int;
  v_from timestamptz := (p_from::timestamp at time zone 'Asia/Ho_Chi_Minh');
  v_to timestamptz := ((p_to + 1)::timestamp at time zone 'Asia/Ho_Chi_Minh');
  v_total bigint;
  v_rows jsonb;
begin
  if v_me is null or not app.current_user_ready() or not app.mfa_satisfied() then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn chưa đăng nhập đủ bước.');
  end if;
  if v_limit < 1 or coalesce(p_offset, 0) < 0 then
    perform app.raise_error('HMT_THAM_SO_SAI', 'Vị trí hoặc số dòng không hợp lệ.');
  end if;
  -- Lọc ở máy chủ, dùng chỉ mục (user_id, created_at desc) / (user_id) chưa đọc.
  select count(*) into v_total
    from app.notification n
   where n.user_id = v_me
     and (not coalesce(p_unread_only, false) or n.read_at is null)
     and (p_kinds is null or n.kind = any (p_kinds))
     and (v_from is null or n.created_at >= v_from)
     and (v_to is null or n.created_at < v_to);
  select coalesce(jsonb_agg(jsonb_build_object(
           'id', x.id, 'kind', x.kind, 'kind_name', ci.name, 'title', x.title, 'entity_type', x.entity_type, 'entity_id', x.entity_id,
           'ref_kind', x.ref_kind, 'actor_name', ua.display_name, 'read_at', x.read_at, 'created_at', x.created_at)
           order by x.created_at desc, x.id), '[]'::jsonb)
    into v_rows
    from (select n.id, n.kind, n.title, n.entity_type, n.entity_id, n.ref_kind, n.actor_id, n.read_at, n.created_at
            from app.notification n
           where n.user_id = v_me
             and (not coalesce(p_unread_only, false) or n.read_at is null)
             and (p_kinds is null or n.kind = any (p_kinds))
             and (v_from is null or n.created_at >= v_from)
             and (v_to is null or n.created_at < v_to)
           order by n.created_at desc, n.id
           offset coalesce(p_offset, 0) limit v_limit) x
    left join app.catalog_item ci on ci.catalog_code = 'NOTIFICATION_KIND' and ci.code = x.kind
    left join app.user_account ua on ua.id = x.actor_id;
  return jsonb_build_object('total', v_total, 'rows', v_rows);
end;
$$;
revoke execute on function app.list_my_notifications(boolean, text[], date, date, integer, integer) from public, anon;
grant execute on function app.list_my_notifications(boolean, text[], date, date, integer, integer) to authenticated;

select set_config('hmt.migration', '', false);
