-- Mig 1078 (Chat 09:56 24/12, mục 3; anh chốt 09:53 Q-173, Q-174, luật phòng học mới): cấu hình phòng học theo cơ sở và theo phòng.
-- Đây là phần CẤU HÌNH. Hàm kiểm, tìm giờ và chặn lưu là mig 1082 của Code D (dùng các hàm đọc ở đây).
-- Luật:
--   P1 Theo cơ sở, mọi ô để trống được (cột mới của app.branch):
--      min_group_size: sĩ số tối thiểu LỚP NHÓM. Mỗi cơ sở một mức, KHÔNG có mức chung (Q-173): trống thì giao diện ghi «Chưa điền».
--      private_per_room_max: số lớp riêng tối đa CÙNG LÚC trong một phòng; trống thì lấy tham số room_private_max_default (mặc định 4).
--      Giờ mở cửa ngày thường (Thứ 2–Thứ 6) và cuối tuần (Thứ 7, Chủ nhật): giờ mở trước giờ đóng; trống cả hai thì chưa đặt.
--   P2 Theo phòng (cột mới của app.room): usage_code dùng cho NHOM (lớp nhóm) / RIENG (lớp riêng) / CA_HAI (mặc định);
--      private_max: số lớp riêng tối đa của phòng, KHÔNG vượt mức cơ sở; trống thì theo mức cơ sở. Phòng chỉ dùng cho lớp nhóm: 0.
--      Số chỗ (capacity, cột có sẵn) để trống được (Q-174: nhân sự tự điền sau).
--   P3 Hàm đọc mức có hiệu lực: app.branch_private_per_room_max(cơ sở), app.room_private_max(phòng). Mức cơ sở hạ xuống dưới mức phòng
--      đã lưu thì mức phòng có hiệu lực lấy số nhỏ hơn (không sửa ngầm số đã lưu).
--   P4 Ghi: Quản trị · Sửa (như app.save_room, mig 225). Mọi sửa ghi nhật ký (apply_standard có sẵn trên app.branch, app.room).
--   P5 Sức chứa phòng không bắt buộc (Q-174, Chat chốt 10:53 24/12): app.save_room nhận ô trống; ô có chữ thì vẫn phải là số nguyên
--      lớn hơn 0. VÁ TRÊN THÂN ĐANG CHẠY của app.save_room (pg_get_functiondef, bản 225): mỗi chỗ thay khớp đúng 1 lần, không khớp
--      thì dừng; SQL động vì lý do này.
-- Chỉ mục: không thêm (đọc theo khoá chính branch.id, room.id; room(branch_id, code) unique có sẵn).
select set_config('hmt.migration', 'on', false);

insert into app.setting_def (key, name, value_type, unit, min_value, max_value, value, allow_branch_override, module, legacy_ref, description)
values ('room_private_max_default', 'Phòng học: số lớp riêng tối đa cùng lúc trong một phòng (mặc định)', 'INT', 'lớp', 1, 20, '4', false,
        'VAN_HANH_LOP', 'Luật phòng học 09:53 24/12',
        'Một phòng ghép tối đa bấy nhiêu lớp riêng (1 thầy 1 trò) cùng lúc khi cơ sở chưa điền mức riêng.')
on conflict (key) do nothing;

-- P1: cấu hình theo cơ sở.
alter table app.branch
  add column min_group_size integer check (min_group_size > 0),
  add column private_per_room_max integer check (private_per_room_max > 0),
  add column weekday_open time,
  add column weekday_close time,
  add column weekend_open time,
  add column weekend_close time,
  add constraint branch_weekday_hours_check check ((weekday_open is null) = (weekday_close is null) and (weekday_open is null or weekday_open < weekday_close)),
  add constraint branch_weekend_hours_check check ((weekend_open is null) = (weekend_close is null) and (weekend_open is null or weekend_open < weekend_close));
comment on column app.branch.min_group_size is 'Sĩ số tối thiểu lớp nhóm của cơ sở (Q-173, mig 1078). Trống = chưa điền, không có mức chung.';
comment on column app.branch.private_per_room_max is 'Số lớp riêng tối đa cùng lúc trong một phòng (mig 1078). Trống = tham số room_private_max_default.';
comment on column app.branch.weekday_open is 'Giờ mở cửa Thứ 2–Thứ 6 (mig 1078). Trống = chưa đặt.';
comment on column app.branch.weekend_open is 'Giờ mở cửa Thứ 7, Chủ nhật (mig 1078). Trống = chưa đặt.';

-- P2: cấu hình theo phòng.
alter table app.room
  add column usage_code text not null default 'CA_HAI' check (usage_code in ('NHOM', 'RIENG', 'CA_HAI')),
  add column private_max integer check (private_max >= 0);
comment on column app.room.usage_code is 'Phòng dùng cho lớp nhóm (NHOM), lớp riêng (RIENG) hay cả hai (CA_HAI) (mig 1078).';
comment on column app.room.private_max is 'Số lớp riêng tối đa cùng lúc của phòng (mig 1078), không vượt mức cơ sở. Trống = theo mức cơ sở.';

-- P3: mức có hiệu lực. Nội bộ và cho giao diện (chỉ là số cấu hình, không lộ dữ liệu người).
create or replace function app.branch_private_per_room_max(p_branch uuid)
returns integer
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce((select b.private_per_room_max from app.branch b where b.id = p_branch), app.get_setting_int('room_private_max_default'))
$$;
revoke execute on function app.branch_private_per_room_max(uuid) from public, anon;
grant execute on function app.branch_private_per_room_max(uuid) to authenticated;

create or replace function app.room_private_max(p_room uuid)
returns integer
language sql
stable
security definer
set search_path = ''
as $$
  select case when r.usage_code = 'NHOM' then 0
              else least(coalesce(r.private_max, app.branch_private_per_room_max(r.branch_id)), app.branch_private_per_room_max(r.branch_id)) end
    from app.room r where r.id = p_room
$$;
revoke execute on function app.room_private_max(uuid) from public, anon;
grant execute on function app.room_private_max(uuid) to authenticated;

-- app.parse_config_int(chữ, tên ô): ô số nguyên dương hoặc trống (null). Nội bộ.
create or replace function app.parse_config_int(p_text text, p_label text, p_min integer)
returns integer
language plpgsql
set search_path = ''
as $$
declare
  v integer;
begin
  if nullif(btrim(coalesce(p_text, '')), '') is null then
    return null;
  end if;
  begin
    v := btrim(p_text)::integer;
  exception when others then
    perform app.raise_error('HMT_CAU_HINH_SO_SAI', format('%s phải là số nguyên.', p_label));
  end;
  if v < p_min then
    perform app.raise_error('HMT_CAU_HINH_SO_SAI', format('%s phải từ %s trở lên.', p_label, p_min));
  end if;
  return v;
end;
$$;
revoke execute on function app.parse_config_int(text, text, integer) from public, anon, authenticated;

-- app.parse_config_time(chữ, tên ô): giờ dạng HH:MM hoặc trống (null). Nội bộ.
create or replace function app.parse_config_time(p_text text, p_label text)
returns time
language plpgsql
set search_path = ''
as $$
begin
  if nullif(btrim(coalesce(p_text, '')), '') is null then
    return null;
  end if;
  if btrim(p_text) !~ '^([01][0-9]|2[0-3]):[0-5][0-9](:00)?$' then
    perform app.raise_error('HMT_CAU_HINH_GIO_SAI', format('%s phải có dạng giờ:phút, ví dụ 08:00.', p_label));
  end if;
  return btrim(p_text)::time;
end;
$$;
revoke execute on function app.parse_config_time(text, text) from public, anon, authenticated;

-- app.save_branch_room_rules(cơ sở, dữ liệu): lưu cấu hình phòng học của cơ sở (P1). Ai gọi: Quản trị · Sửa.
-- Đầu vào: {min_group_size, private_per_room_max, weekday_open, weekday_close, weekend_open, weekend_close}; ô trống = xoá về chưa điền.
create or replace function app.save_branch_room_rules(p_branch uuid, p_data jsonb)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_min integer := app.parse_config_int(p_data ->> 'min_group_size', 'Sĩ số tối thiểu lớp nhóm', 1);
  v_priv integer := app.parse_config_int(p_data ->> 'private_per_room_max', 'Số lớp riêng tối đa mỗi phòng', 1);
  v_wd_o time := app.parse_config_time(p_data ->> 'weekday_open', 'Giờ mở cửa ngày thường');
  v_wd_c time := app.parse_config_time(p_data ->> 'weekday_close', 'Giờ đóng cửa ngày thường');
  v_we_o time := app.parse_config_time(p_data ->> 'weekend_open', 'Giờ mở cửa cuối tuần');
  v_we_c time := app.parse_config_time(p_data ->> 'weekend_close', 'Giờ đóng cửa cuối tuần');
begin
  perform app.assert_can('ADMIN', 'SUA', null);
  if not exists (select from app.branch where id = p_branch) then
    perform app.raise_error('HMT_KHONG_TIM_THAY', 'Không tìm thấy cơ sở.');
  end if;
  -- Luật P1: giờ mở và giờ đóng đi cùng nhau, mở trước đóng.
  if (v_wd_o is null) <> (v_wd_c is null) or (v_we_o is null) <> (v_we_c is null) then
    perform app.raise_error('HMT_CAU_HINH_GIO_SAI', 'Nhập đủ cả giờ mở và giờ đóng cửa, hoặc để trống cả hai.');
  end if;
  if v_wd_o >= v_wd_c or v_we_o >= v_we_c then
    perform app.raise_error('HMT_CAU_HINH_GIO_SAI', 'Giờ mở cửa phải trước giờ đóng cửa.');
  end if;
  update app.branch
     set min_group_size = v_min, private_per_room_max = v_priv,
         weekday_open = v_wd_o, weekday_close = v_wd_c, weekend_open = v_we_o, weekend_close = v_we_c
   where id = p_branch;
end;
$$;
revoke execute on function app.save_branch_room_rules(uuid, jsonb) from public, anon;
grant execute on function app.save_branch_room_rules(uuid, jsonb) to authenticated;

-- app.save_room_usage(phòng, dữ liệu): lưu số chỗ, dùng cho, số lớp riêng tối đa của phòng (P2). Ai gọi: Quản trị · Sửa.
-- Đầu vào: {capacity, usage_code, private_max}; capacity, private_max trống được.
create or replace function app.save_room_usage(p_room uuid, p_data jsonb)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  r app.room;
  v_cap integer := app.parse_config_int(p_data ->> 'capacity', 'Số chỗ', 1);
  v_usage text := coalesce(nullif(btrim(coalesce(p_data ->> 'usage_code', '')), ''), 'CA_HAI');
  v_priv integer := app.parse_config_int(p_data ->> 'private_max', 'Số lớp riêng tối đa của phòng', 0);
begin
  perform app.assert_can('ADMIN', 'SUA', null);
  select * into r from app.room where id = p_room for update;
  if r.id is null then
    perform app.raise_error('HMT_KHONG_TIM_THAY', 'Không tìm thấy phòng.');
  end if;
  if v_usage not in ('NHOM', 'RIENG', 'CA_HAI') then
    perform app.raise_error('HMT_CAU_HINH_PHONG_SAI', 'Chọn phòng dùng cho lớp nhóm, lớp riêng hoặc cả hai.');
  end if;
  -- Luật P2: phòng chỉ dùng cho lớp nhóm thì không nhận lớp riêng.
  if v_usage = 'NHOM' and coalesce(v_priv, 0) > 0 then
    perform app.raise_error('HMT_CAU_HINH_PHONG_SAI', 'Phòng chỉ dùng cho lớp nhóm thì không nhận lớp riêng: để trống số lớp riêng tối đa.');
  end if;
  -- Luật P2: không vượt mức cơ sở.
  if v_priv > app.branch_private_per_room_max(r.branch_id) then
    perform app.raise_error('HMT_CAU_HINH_PHONG_SAI', format('Số lớp riêng tối đa của phòng không vượt mức cơ sở (%s lớp).',
                                                             app.branch_private_per_room_max(r.branch_id)));
  end if;
  update app.room set capacity = v_cap, usage_code = v_usage, private_max = case when v_usage = 'NHOM' then null else v_priv end
   where id = r.id;
end;
$$;
revoke execute on function app.save_room_usage(uuid, jsonb) from public, anon;
grant execute on function app.save_room_usage(uuid, jsonb) to authenticated;

-- app.get_branch_room_rules(cơ sở): cấu hình phòng học của cơ sở cho màn Cấu hình. Ai gọi: Quản trị · Xem.
-- Kết quả: ô cơ sở (trống trả null), mức có hiệu lực, mức mặc định, danh sách phòng đang dùng kèm số chỗ, dùng cho, mức có hiệu lực.
create or replace function app.get_branch_room_rules(p_branch uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  b app.branch;
begin
  perform app.assert_can('ADMIN', 'XEM', null);
  select * into b from app.branch where id = p_branch;
  if b.id is null then
    perform app.raise_error('HMT_KHONG_TIM_THAY', 'Không tìm thấy cơ sở.');
  end if;
  return jsonb_build_object(
    'branch_id', b.id, 'code', b.code, 'name', b.name,
    'min_group_size', b.min_group_size, 'private_per_room_max', b.private_per_room_max,
    'private_per_room_max_effective', app.branch_private_per_room_max(b.id),
    'private_per_room_max_default', app.get_setting_int('room_private_max_default'),
    'weekday_open', to_char(b.weekday_open, 'HH24:MI'), 'weekday_close', to_char(b.weekday_close, 'HH24:MI'),
    'weekend_open', to_char(b.weekend_open, 'HH24:MI'), 'weekend_close', to_char(b.weekend_close, 'HH24:MI'),
    'rooms', coalesce((select jsonb_agg(jsonb_build_object(
                'id', r.id, 'code', r.code, 'name', r.name, 'capacity', r.capacity, 'usage_code', r.usage_code,
                'private_max', r.private_max, 'private_max_effective', app.room_private_max(r.id)) order by r.sort_order, r.code)
              from app.room r where r.branch_id = b.id and r.is_active), '[]'::jsonb));
end;
$$;
revoke execute on function app.get_branch_room_rules(uuid) from public, anon;
grant execute on function app.get_branch_room_rules(uuid) to authenticated;

-- P5: sức chứa phòng để trống được.
drop function if exists pg_temp.patch_fn(regprocedure, text[]);
create function pg_temp.patch_fn(p_fn regprocedure, p_pairs text[]) returns void language plpgsql as $f$
declare
  v_def text := pg_get_functiondef(p_fn);
  v_n int;
begin
  for i in 1 .. array_length(p_pairs, 1) / 2 loop -- allow-number: mảng xếp cặp (chữ cũ, chữ mới)
    v_n := (length(v_def) - length(replace(v_def, p_pairs[2 * i - 1], ''))) / length(p_pairs[2 * i - 1]); -- allow-number: chữ cũ ở vị trí lẻ
    if v_n <> 1 then
      raise exception 'Mig 1078: % chỗ thay thứ % khớp % lần (phải đúng 1): thân hàm đã khác, xem lại', p_fn, i, v_n;
    end if;
    v_def := replace(v_def, p_pairs[2 * i - 1], p_pairs[2 * i]); -- allow-number: chữ mới ở vị trí chẵn
  end loop;
  execute v_def;
end $f$;

select pg_temp.patch_fn('app.save_room(jsonb)'::regprocedure, array[
  -- (0) Chú thích luật trong thân hàm.
  $o$  -- Luật: tên và sức chứa bắt buộc.$o$,
  $n$  -- Luật: tên bắt buộc; sức chứa để trống được (Q-174, mig 1078).$n$,
  -- (1) Ô có chữ mà không phải số: báo sai (không lặng lẽ thành trống).
  $o$  exception when others then
    v_capacity := null;
  end;$o$,
  $n$  exception when others then
    v_capacity := -1;
  end;$n$,
  -- (2) Trống được (Q-174); có số thì phải lớn hơn 0.
  $o$  if v_capacity is null or v_capacity <= 0 then
    perform app.raise_error('HMT_PHONG_SUC_CHUA_SAI', 'Nhập sức chứa, là số nguyên lớn hơn 0.');$o$,
  $n$  if v_capacity is not null and v_capacity <= 0 then
    perform app.raise_error('HMT_PHONG_SUC_CHUA_SAI', 'Sức chứa là số nguyên lớn hơn 0, hoặc để trống.');$n$
]);
drop function pg_temp.patch_fn(regprocedure, text[]);

select set_config('hmt.migration', '', false);
