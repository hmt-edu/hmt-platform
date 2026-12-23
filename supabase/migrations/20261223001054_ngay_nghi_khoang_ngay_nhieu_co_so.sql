-- Migration 1054 (Code E, 23/12/2026, Soi UX 2 khung SOI2_CH06_them; Chat cấp số 15:42): Ngày nghỉ lễ thêm MỘT LẦN cả khoảng ngày
-- (Từ ngày–Đến ngày) cho mọi cơ sở hoặc nhiều cơ sở đã chọn.
-- Cách làm (Chat đồng ý 15:42): bảng holiday giữ mỗi (ngày, cơ sở) một dòng như cũ, nên luật sinh buổi và tính ngày kết thúc lớp
-- (R-LOP-09, R-LOP-12, app.is_holiday) KHÔNG đổi. Các dòng thêm cùng lần mang chung batch_id để màn hiện gộp một dòng «06/02–12/02»,
-- Ngừng/Dùng lại và xem buổi bị ảnh hưởng theo cả lần thêm. Dòng cũ batch_id rỗng: mỗi dòng một nhóm như trước.

-- Cột gộp lần thêm. Rỗng = dòng thêm lẻ (save_holiday).
alter table app.holiday add column if not exists batch_id uuid;
comment on column app.holiday.batch_id is 'Các ngày nghỉ thêm cùng một lần (save_holiday_range) có chung mã này; rỗng = thêm lẻ.';

-- Chỉ mục (lý do): Ngừng/Dùng lại và xem buổi bị ảnh hưởng theo cả lần thêm lọc holiday theo batch_id.
create index if not exists holiday_batch_idx on app.holiday (batch_id) where batch_id is not null;

-- Tham số: số ngày tối đa một lần thêm (không viết cứng trong hàm).
select set_config('hmt.migration', 'on', false);
insert into app.setting_def (key, name, value_type, unit, min_value, max_value, value, allow_branch_override, module, legacy_ref, description)
values ('holiday_range_max_days', 'Số ngày tối đa một lần thêm ngày nghỉ', 'INT', 'ngày', 1, 92, '31', false, 'VAN_HANH_LOP', 'R-LOP-12',
        'Màn Ngày nghỉ lễ thêm khoảng ngày dài hơn số này thì bị từ chối (tránh gõ nhầm năm).')
on conflict (key) do nothing;
select set_config('hmt.migration', '', false);

-- app.save_holiday_range(từ ngày, đến ngày, tên, các cơ sở): thêm mỗi ngày trong khoảng × mỗi cơ sở một dòng ngày nghỉ, chung một batch_id,
-- trong một giao dịch (lỗi ở một dòng thì không thêm dòng nào).
-- Ai gọi: HOLIDAY · Tạo ở từng cơ sở đã chọn; danh sách cơ sở rỗng = mọi cơ sở (ngày nghỉ chung, chỉ Admin), như save_holiday.
-- Kết quả: {batch_id, rows (số dòng đã thêm), affected_sessions (số buổi chưa diễn ra trùng các ngày này trong phạm vi)}.
-- Luật: R-LOP-12 (ngày nghỉ chung hoặc theo cơ sở; thêm sau khi đã sinh buổi thì chỉ báo số buổi bị ảnh hưởng, dời buổi ở màn buổi).
create or replace function app.save_holiday_range(p_from date, p_to date, p_name text, p_branch_ids uuid[])
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_name text := btrim(coalesce(p_name, ''));
  v_max integer := app.get_setting_int('holiday_range_max_days', null)::integer;
  v_batch uuid := gen_random_uuid();
  -- Mọi cơ sở = một phần tử rỗng (branch_id NULL), như save_holiday.
  -- Bỏ cơ sở lặp lại trong danh sách.
  v_branches uuid[] := case when coalesce(cardinality(p_branch_ids), 0) = 0 then array[null::uuid]
                            else array(select distinct b from unnest(p_branch_ids) b where b is not null) end;
  v_all boolean;
  v_branch uuid;
  v_clash record;
  v_rows integer;
  v_affected integer;
begin
  v_all := array_position(v_branches, null::uuid) is not null;
  -- Luật: ngày bắt đầu, tên bắt buộc; thiếu ngày kết thúc thì là một ngày.
  if p_from is null then
    perform app.raise_error('HMT_THIEU_NGAY', 'Chọn ngày nghỉ.');
  end if;
  if v_name = '' then
    perform app.raise_error('HMT_THIEU_TEN', 'Nhập tên ngày nghỉ.');
  end if;
  -- Luật: khoảng ngày không ngược, không dài quá tham số holiday_range_max_days.
  if coalesce(p_to, p_from) < p_from then
    perform app.raise_error('HMT_KHOANG_NGAY', 'Đến ngày phải từ Từ ngày trở đi.');
  end if;
  if coalesce(p_to, p_from) - p_from + 1 > v_max then
    perform app.raise_error('HMT_KHOANG_NGAY', format('Mỗi lần thêm tối đa %s ngày.', v_max));
  end if;

  -- Luật quyền: Tạo ở từng cơ sở đã chọn; ngày nghỉ chung chỉ Admin.
  foreach v_branch in array v_branches loop
    if not app.can_see_branch('HOLIDAY', 'TAO', v_branch) then
      perform app.raise_error('HMT_KHONG_CO_QUYEN', case when v_branch is null then 'Chỉ Admin thêm ngày nghỉ chung cho mọi cơ sở.' else 'Bạn không thêm được ngày nghỉ của cơ sở này.' end);
    end if;
  end loop;

  -- Luật: mỗi (ngày, cơ sở) một dòng; trùng ngày nghỉ đang dùng thì chặn cả lần thêm, báo ngày đầu tiên trùng.
  select h.holiday_date, h.branch_id into v_clash
    from app.holiday h
   where h.is_active
     and h.holiday_date between p_from and coalesce(p_to, p_from)
     and (case when v_all then h.branch_id is null else h.branch_id = any (v_branches) end)
   order by h.holiday_date
   limit 1;
  if found then
    perform app.raise_error('HMT_NGAY_NGHI_TRUNG',
      format('Ngày %s đã là ngày nghỉ%s.', to_char(v_clash.holiday_date, 'DD/MM/YYYY'), case when v_clash.branch_id is null then ' chung' else ' của cơ sở' end));
  end if;

  -- Dòng đã Ngừng trùng (ngày, cơ sở): dùng lại, đổi tên và gắn vào lần thêm này; còn lại thêm mới.
  with d as (
    select g::date as holiday_date, b.branch_id
      from generate_series(p_from, coalesce(p_to, p_from), interval '1 day') g
     cross join unnest(v_branches) as b(branch_id)
  ),
  reused as (
    update app.holiday h set name = v_name, is_active = true, batch_id = v_batch
      from d
     where h.holiday_date = d.holiday_date and h.branch_id is not distinct from d.branch_id and not h.is_active
    returning h.holiday_date, h.branch_id
  ),
  added as (
    insert into app.holiday (holiday_date, name, branch_id, batch_id)
    select d.holiday_date, v_name, d.branch_id, v_batch
      from d
     where not exists (select from reused r where r.holiday_date = d.holiday_date and r.branch_id is not distinct from d.branch_id)
    returning 1
  )
  select (select count(*) from reused) + (select count(*) from added) into v_rows;

  select count(*)::integer into v_affected
    from app.class_session s
   where s.session_date between p_from and coalesce(p_to, p_from)
     and s.status_code in ('NHAP', 'DA_CHOT')
     and (v_all or s.branch_id = any (v_branches));

  return jsonb_build_object('batch_id', v_batch, 'rows', v_rows, 'affected_sessions', v_affected);
end;
$$;

-- app.set_holiday_batch_active(lần thêm, bật): ngừng hoặc dùng lại mọi ngày nghỉ của một lần thêm. Mỗi dòng kiểm quyền như set_holiday_active
-- (HOLIDAY · Huỷ để ngừng, Sửa để dùng lại, trong cơ sở của dòng; dòng chung chỉ Admin). Thiếu quyền ở một dòng thì không đổi dòng nào.
-- Kết quả: {rows (số dòng đã đổi), affected_sessions}.
create or replace function app.set_holiday_batch_active(p_batch_id uuid, p_active boolean)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v record;
  v_rows integer := 0;
  v_affected integer := 0;
begin
  -- Luật: lần thêm phải có.
  if not exists (select from app.holiday where batch_id = p_batch_id) then
    perform app.raise_error('HMT_KHONG_TIM_THAY', 'Không tìm thấy ngày nghỉ.');
  end if;
  -- Luật quyền: từng dòng, khoá dòng trước khi đổi.
  for v in select * from app.holiday where batch_id = p_batch_id order by holiday_date for update loop
    if not app.can_see_branch('HOLIDAY', case when p_active then 'SUA' else 'HUY' end, v.branch_id) then
      perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không đổi được ngày nghỉ này.');
    end if;
  end loop;
  update app.holiday set is_active = p_active where batch_id = p_batch_id and is_active is distinct from p_active;
  get diagnostics v_rows = row_count;
  select coalesce(sum(app.count_holiday_sessions(h.holiday_date, h.branch_id)), 0)::integer into v_affected
    from app.holiday h where h.batch_id = p_batch_id;
  return jsonb_build_object('rows', v_rows, 'affected_sessions', v_affected);
end;
$$;

-- app.list_holiday_batch_sessions(lần thêm): xem các buổi chưa diễn ra trùng mọi ngày của một lần thêm (R-LOP-12). Chỉ đọc, như
-- list_holiday_sessions: HOLIDAY · Xem; chỉ thấy buổi của cơ sở mình (trừ toàn hệ thống). Tối đa list_page_size_max buổi, có tổng số.
create or replace function app.list_holiday_batch_sessions(p_batch_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_scope text := app.permission_scope('HOLIDAY', 'XEM');
  v_my_branch uuid := app.current_branch_id();
begin
  if v_scope is null then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền xem ngày nghỉ.');
  end if;
  if not exists (select from app.holiday where batch_id = p_batch_id) then
    perform app.raise_error('HMT_KHONG_TIM_THAY', 'Không tìm thấy ngày nghỉ.');
  end if;
  return (
    with f as (
      select distinct s.id, s.session_date, s.start_time, s.end_time, s.status_code, c.id as class_id, c.code as class_code, b.code as branch_code
        from app.holiday h
        join app.class_session s on s.session_date = h.holiday_date and (h.branch_id is null or s.branch_id = h.branch_id)
        join app.class c on c.id = s.class_id
        join app.branch b on b.id = s.branch_id
       where h.batch_id = p_batch_id
         and s.status_code in ('NHAP', 'DA_CHOT')
         and (v_scope = 'TOAN_HE_THONG' or s.branch_id = v_my_branch)
    )
    select jsonb_build_object(
      'total', (select count(*) from f),
      'rows', coalesce((select jsonb_agg(to_jsonb(x) order by x.session_date, x.start_time, x.class_code)
                          from (select * from f order by session_date, start_time, class_code limit app.get_setting_int('list_page_size_max')) x), '[]'::jsonb))
  );
end;
$$;

revoke execute on function app.save_holiday_range(date, date, text, uuid[]), app.set_holiday_batch_active(uuid, boolean),
  app.list_holiday_batch_sessions(uuid) from public, anon;
grant execute on function app.save_holiday_range(date, date, text, uuid[]), app.set_holiday_batch_active(uuid, boolean),
  app.list_holiday_batch_sessions(uuid) to authenticated;
