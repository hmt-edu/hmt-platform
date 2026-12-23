-- Mig 893 (Code A, việc 7.2b, Chat duyệt 22:40 18/12/2026): Filter + Group By đủ trường cho Cơ hội (màn TS-07).
-- Đề bài: HOP-THU/DE-XUAT-CO-HOI-18-12.md; bảng trường: HOP-THU/TRUONG-CO-HOI.md. Chỉ Cơ hội; Lead để mig 897.
--  1. Hai cột mốc mới của cơ hội: stage_changed_at (ngày chuyển giai đoạn gần nhất), last_activity_at (hoạt động gần nhất = lịch hẹn
--     Hoàn thành hoặc ghi chú đang dùng; lịch hẹn Huỷ và ghi chú đã huỷ không tính). Điền bù từ nhật ký (audit_log); không có thì = ngày tạo.
--  2. Mức gom ngày thêm quý và năm (dùng chung Lead, Cơ hội, Phiếu test); mức mặc định vẫn là tháng.
--  3. Bộ lọc mới (một hàm app.opp_extra_match, gọi từ cả bốn hàm danh sách, xuất, Kanban, đếm nhóm): mốc ngày giao, cập nhật,
--     chuyển giai đoạn, hoạt động gần nhất, chốt đơn Sheet, phiếu test (ngày, trạng thái, trình độ đề xuất); ngày sinh, khoảng năm sinh;
--     chứa chữ ở trường, nhu cầu, mục tiêu, học lực; học lực; lý do bỏ test; thiếu thông tin học sinh; nguồn tạo (lead / trực tiếp);
--     và giá trị trống của các trường này (empty_fields).
--  4. Group By thêm: self_rating, skip_reason, origin, info_missing, assigned_at, updated_at, stage_changed_at, last_activity_at,
--     external_order_closed_on, test_at, test_status, test_level. Trường ngày có mức ngày/tuần/tháng/quý/năm.
--  5. opportunity_group_counts nay áp cả bộ lọc supporter_id, record_status, school, need, student_birth_year của mig 891 (trước đó đếm bỏ qua).
-- KHÔNG lọc, KHÔNG nhóm theo tên phụ huynh, SĐT, tên học sinh (HMT_GROUP_BY_TRUONG_CAM giữ nguyên).
-- Phạm vi quyền từng hàm giữ nguyên bản trước (mig 891 cho danh sách, xuất, Kanban; mig 890 cho đếm nhóm).
-- Ngày test lấy bằng join phiếu (phiếu chưa huỷ có thời điểm test muộn nhất), không thêm cột (Chat chốt 22:40).

select set_config('hmt.migration', 'on', false);

-- ---------------------------------------------------------------------------
-- 1. Hai cột mốc mới + điền bù
-- ---------------------------------------------------------------------------
alter table app.opportunity add column stage_changed_at timestamptz;
alter table app.opportunity add column last_activity_at timestamptz;
comment on column app.opportunity.stage_changed_at is 'Lúc chuyển giai đoạn gần nhất (trigger giữ); cơ hội chưa chuyển lần nào = ngày tạo.';
comment on column app.opportunity.last_activity_at is 'Hoạt động gần nhất: lịch hẹn Hoàn thành hoặc ghi chú đang dùng; không có thì = ngày tạo (trigger giữ).';

-- Điền bù không ghi nhật ký (hàng loạt, không phải thao tác của người dùng): tạm tắt trigger người dùng.
alter table app.opportunity disable trigger user;
update app.opportunity o
   set stage_changed_at = coalesce(
         (select max(a.at) from app.audit_log a
           where a.table_id = (select t.id from app.audited_table t where t.table_name = 'app.opportunity')
             and a.record_id = o.id and a.action = 'U' and a.changes ? 'stage_code'),
         o.created_at),
       last_activity_at = greatest(
         o.created_at,
         coalesce((select max(ap.completed_at) from app.appointment ap
                    where ap.opportunity_id = o.id and ap.status = 'HOAN_THANH'), o.created_at),
         coalesce((select max(n.created_at) from app.note n
                    where n.entity_type = 'OPPORTUNITY' and n.entity_id = o.id and not n.is_cancelled), o.created_at));
alter table app.opportunity enable trigger user;
alter table app.opportunity alter column stage_changed_at set default now();
alter table app.opportunity alter column stage_changed_at set not null;
alter table app.opportunity alter column last_activity_at set default now();
alter table app.opportunity alter column last_activity_at set not null;

-- Chỉ mục (mỗi cái một lý do): lọc theo mốc và sắp xếp/nhóm theo ngày chuyển giai đoạn, hoạt động gần nhất, ngày giao.
create index opportunity_stage_changed_idx on app.opportunity (stage_changed_at);
create index opportunity_last_activity_idx on app.opportunity (last_activity_at);
create index opportunity_assigned_idx on app.opportunity (assigned_at);
-- Lọc theo lý do bỏ test và ngày chốt đơn Sheet (cột thưa: chỉ dòng có giá trị).
create index opportunity_skip_reason_idx on app.opportunity (skip_reason_code) where skip_reason_code is not null;
create index opportunity_order_closed_idx on app.opportunity (external_order_closed_on) where external_order_closed_on is not null;
-- Lọc theo ngày cập nhật lần cuối.
create index opportunity_updated_idx on app.opportunity (updated_at);
-- Ghi chú của cơ hội, mới nhất trước (tính hoạt động gần nhất): đã có note_entity_idx (entity_type, entity_id, created_at).

-- Luật: đổi giai đoạn thì ghi lại lúc đổi. Đặt ở trigger để mọi đường đổi giai đoạn (hàm đổi, L8, gộp) đều cập nhật.
create or replace function app.tg_opportunity_stage_changed()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.stage_changed_at := now();
  return new;
end;
$$;
create trigger opportunity_stage_changed before update of stage_code on app.opportunity
  for each row when (new.stage_code is distinct from old.stage_code)
  execute function app.tg_opportunity_stage_changed();

-- Luật: «hoạt động gần nhất» = muộn nhất của ngày tạo, lúc Hoàn thành lịch hẹn, lúc tạo ghi chú đang dùng.
-- Lịch hẹn Huỷ hoặc Chưa làm, ghi chú đã huỷ không tính. Chạy cùng giao dịch với lịch hẹn, ghi chú.
-- Chỉ cập nhật khi giá trị đổi; tạm bật cờ migration để không chạy lại luật chuyển giai đoạn khi chỉ đổi một mốc giờ.
create or replace function app.refresh_opportunity_last_activity(p_opportunity_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_prev text := coalesce(current_setting('hmt.migration', true), '');
begin
  perform set_config('hmt.migration', 'on', true);
  update app.opportunity o
     set last_activity_at = greatest(
           o.created_at,
           coalesce((select max(ap.completed_at) from app.appointment ap
                      where ap.opportunity_id = o.id and ap.status = 'HOAN_THANH'), o.created_at),
           coalesce((select max(n.created_at) from app.note n
                      where n.entity_type = 'OPPORTUNITY' and n.entity_id = o.id and not n.is_cancelled), o.created_at))
   where o.id = p_opportunity_id
     and o.last_activity_at is distinct from greatest(
           o.created_at,
           coalesce((select max(ap.completed_at) from app.appointment ap
                      where ap.opportunity_id = o.id and ap.status = 'HOAN_THANH'), o.created_at),
           coalesce((select max(n.created_at) from app.note n
                      where n.entity_type = 'OPPORTUNITY' and n.entity_id = o.id and not n.is_cancelled), o.created_at));
  perform set_config('hmt.migration', v_prev, true);
end;
$$;

create or replace function app.tg_appointment_refresh_activity()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if TG_OP = 'UPDATE' and old.opportunity_id is not null and old.opportunity_id is distinct from new.opportunity_id then
    perform app.refresh_opportunity_last_activity(old.opportunity_id);
  end if;
  if new.opportunity_id is not null then
    perform app.refresh_opportunity_last_activity(new.opportunity_id);
  end if;
  return null;
end;
$$;
create trigger appointment_refresh_activity after insert or update of status, completed_at, opportunity_id on app.appointment
  for each row execute function app.tg_appointment_refresh_activity();

create or replace function app.tg_note_refresh_activity()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if new.entity_type = 'OPPORTUNITY' then
    perform app.refresh_opportunity_last_activity(new.entity_id);
  end if;
  return null;
end;
$$;
create trigger note_refresh_activity after insert or update of is_cancelled on app.note
  for each row execute function app.tg_note_refresh_activity();

revoke execute on function app.refresh_opportunity_last_activity(uuid) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- 2. Mức gom ngày: ngày, tuần, tháng, quý, năm (dùng chung Lead, Cơ hội, Phiếu test)
-- ---------------------------------------------------------------------------
-- Các trường ngày có mức gom (Lead, Cơ hội). Phiếu test có khoá ngày riêng, không nằm ở đây.
create or replace function app.group_is_date_field(p_field text)
returns boolean
language sql
immutable
set search_path = ''
as $$
  select p_field in ('created_at', 'next_appointment_at', 'assigned_at', 'updated_at', 'stage_changed_at', 'last_activity_at',
                     'external_order_closed_on', 'test_at');
$$;

create or replace function app.assert_group_by_fields(p_fields text[], p_allowed text[], p_date_fields text[], p_date_levels jsonb)
returns void
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_max integer := app.get_setting_int('list_group_by_max_levels');
begin
  -- Luật: cấm nhóm theo tên hoặc số điện thoại (định danh người, mỗi người một nhóm).
  if exists (select from unnest(coalesce(p_fields, array[]::text[])) x where x in ('parent_name', 'parent_phone', 'student_name')) then
    perform app.raise_error('HMT_GROUP_BY_TRUONG_CAM', 'Không nhóm theo tên hoặc số điện thoại được. Chọn trường khác.');
  end if;
  -- Luật: phải chọn ít nhất một trường.
  if coalesce(cardinality(p_fields), 0) = 0 then
    perform app.raise_error('HMT_NHOM_SAI', 'Chọn ít nhất một trường để nhóm.');
  end if;
  -- Luật: không vượt số cấp tối đa trong Cài đặt.
  if cardinality(p_fields) > v_max then
    perform app.raise_error('HMT_GROUP_BY_QUA_NHIEU_CAP', format('Chỉ được nhóm tối đa %s cấp.', v_max));
  end if;
  -- Luật: chỉ nhóm theo các trường cho phép.
  if exists (select from unnest(p_fields) x where x <> all (p_allowed)) then
    perform app.raise_error('HMT_NHOM_SAI', 'Trường nhóm không nằm trong danh sách cho phép của màn này.');
  end if;
  -- Luật: các cấp phải khác nhau.
  if (select count(distinct x) from unnest(p_fields) x) <> cardinality(p_fields) then
    perform app.raise_error('HMT_NHOM_SAI', 'Các cấp nhóm phải là các trường khác nhau.');
  end if;
  -- Luật: mức gom của trường ngày chỉ là ngày, tuần, tháng, quý hoặc năm.
  if p_date_levels is not null and jsonb_typeof(p_date_levels) = 'object'
     and exists (select from jsonb_each_text(p_date_levels) e
                  where e.key = any (p_date_fields) and e.value not in ('ngay', 'tuan', 'thang', 'quy', 'nam')) then
    perform app.raise_error('HMT_NHOM_SAI', 'Mức gom theo ngày chỉ là ngày, tuần, tháng, quý hoặc năm.');
  end if;
end;
$$;

-- Khoá nhóm theo mức gom: ngày YYYY-MM-DD; tuần = thứ Hai đầu tuần YYYY-MM-DD; tháng YYYY-MM; quý YYYY-Qn; năm YYYY. Giờ Asia/Ho_Chi_Minh.
create or replace function app.group_date_key(p_ts timestamptz, p_level text)
returns text
language sql
stable
set search_path = ''
as $$
  select case p_level
    when 'ngay' then to_char((p_ts at time zone 'Asia/Ho_Chi_Minh')::date, 'YYYY-MM-DD')
    when 'tuan' then to_char(date_trunc('week', p_ts at time zone 'Asia/Ho_Chi_Minh')::date, 'YYYY-MM-DD')
    when 'quy' then to_char(p_ts at time zone 'Asia/Ho_Chi_Minh', 'YYYY-"Q"Q')
    when 'nam' then to_char(p_ts at time zone 'Asia/Ho_Chi_Minh', 'YYYY')
    else to_char(p_ts at time zone 'Asia/Ho_Chi_Minh', 'YYYY-MM') end;
$$;

create or replace function app.group_date_label(p_level text, p_key text)
returns text
language sql
immutable
set search_path = ''
as $$
  select case p_level
    when 'ngay' then to_char(p_key::date, 'DD/MM/YYYY')
    when 'tuan' then 'Tuần từ ' || to_char(p_key::date, 'DD/MM/YYYY')
    when 'quy' then 'Quý ' || substr(p_key, 7, 1) || '/' || substr(p_key, 1, 4) -- allow-number: vị trí ký tự trong khoá YYYY-Qn, không phải số nghiệp vụ
    when 'nam' then 'Năm ' || p_key
    else 'Tháng ' || substr(p_key, 6, 2) || '/' || substr(p_key, 1, 4) end; -- allow-number: vị trí ký tự trong khoá YYYY-MM, không phải số nghiệp vụ
$$;

create or replace function app.group_key_values(p_row jsonb, p_fields text[], p_date_levels jsonb)
returns text[]
language sql
stable
set search_path = ''
as $$
  select coalesce(array_agg(
           case when app.group_is_date_field(t.f)
                then app.group_date_key(nullif(p_row ->> t.f, '')::timestamptz, coalesce(nullif(p_date_levels ->> t.f, ''), 'thang'))
                else nullif(p_row ->> t.f, '') end
           order by t.ord), array[]::text[])
    from unnest(p_fields) with ordinality as t(f, ord);
$$;

create or replace function app.group_label(p_kind text, p_field text, p_key text, p_date_levels jsonb)
returns text
language sql
stable
security definer
set search_path = ''
as $$
  select case
    when coalesce(p_key, '') = '' then 'Chưa có'
    when app.group_is_date_field(p_field)
      then app.group_date_label(coalesce(nullif(p_date_levels ->> p_field, ''), 'thang'), p_key)
    when p_kind = 'LEAD' then app.lead_group_label(p_field, p_key)
    when p_kind = 'OPPORTUNITY' then app.opportunity_group_label(p_field, p_key)
    when p_kind = 'STUDENT_TEST' then app.student_test_group_label(p_field, p_key)
    else p_key end;
$$;

revoke execute on function app.group_is_date_field(text) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- 3. Hàm trợ giúp lọc (nội bộ, không cấp cho giao diện)
-- ---------------------------------------------------------------------------
-- Phiếu test «mới nhất» của cơ hội = phiếu chưa huỷ có thời điểm test muộn nhất. Không có thì trả dòng rỗng (mọi cột null).
-- Dùng cho lọc, nhóm theo ngày test, trạng thái, trình độ đề xuất (Chat chốt 22:40: join phiếu, không thêm cột cơ hội).
create or replace function app.opp_latest_test(p_opportunity_id uuid)
returns app.student_test
language sql
stable
security definer
set search_path = ''
as $$
  select t from app.student_test t
   where t.opportunity_id = p_opportunity_id and t.status_code <> 'CANCELLED'
   order by t.scheduled_at desc, t.id
   limit 1;
$$;

-- Một mốc nằm trong [từ, đến): bỏ qua cận không truyền; có cận mà mốc rỗng thì không khớp.
create or replace function app.opp_in_range(p_ts timestamptz, p_from text, p_to text)
returns boolean
language sql
immutable
set search_path = ''
as $$
  select case when nullif(p_from, '') is null and nullif(p_to, '') is null then true
              else p_ts is not null
                   and (nullif(p_from, '') is null or p_ts >= p_from::timestamptz)
                   and (nullif(p_to, '') is null or p_ts < p_to::timestamptz) end;
$$;

-- Các bộ lọc mới của mig 893 cho một cơ hội: true nếu khớp mọi khoá có trong p_filters. Gọi từ danh sách, xuất, Kanban, đếm nhóm.
-- Khoá mốc (từ <= x < đến, ISO): assigned_*, updated_*, stage_changed_*, last_activity_*, order_closed_*, test_*, birth_*.
-- Khoá khác: birth_year_from/to, school_q, need_q, goal_q, self_rating_q (chứa chữ, không phân biệt dấu); self_rating (đúng giá trị);
-- skip_reason[], test_status[], test_level[], info_missing (bool), origin[] (DIRECT = tạo trực tiếp, LEAD = từ lead);
-- empty_fields (thêm): self_rating, skip_reason, goal, birth_date, order_closed, test_at, test_status, test_level.
create or replace function app.opp_extra_match(o app.opportunity, f jsonb)
returns boolean
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_empty text[] := array(select jsonb_array_elements_text(f -> 'empty_fields'));
  v_first app.prospect_student_v;
  v_test app.student_test;
  v_arr text[];
  v_txt text;
begin
  -- Luật: mốc của chính bản ghi cơ hội.
  if not app.opp_in_range(o.assigned_at, f ->> 'assigned_from', f ->> 'assigned_to') then return false; end if;
  if not app.opp_in_range(o.updated_at, f ->> 'updated_from', f ->> 'updated_to') then return false; end if;
  if not app.opp_in_range(o.stage_changed_at, f ->> 'stage_changed_from', f ->> 'stage_changed_to') then return false; end if;
  if not app.opp_in_range(o.last_activity_at, f ->> 'last_activity_from', f ->> 'last_activity_to') then return false; end if;
  if not app.opp_in_range((o.external_order_closed_on::timestamp at time zone 'Asia/Ho_Chi_Minh'),
                          f ->> 'order_closed_from', f ->> 'order_closed_to') then return false; end if;
  if 'order_closed' = any (v_empty) and o.external_order_closed_on is not null then return false; end if;

  -- Luật: chứa chữ ở nhu cầu (cột của cơ hội).
  v_txt := app.fold_text(nullif(btrim(coalesce(f ->> 'need_q', '')), ''));
  if v_txt is not null and app.fold_text(coalesce(o.need, '')) not like '%' || v_txt || '%' then return false; end if;

  -- Luật: lý do bỏ qua test (danh mục), thiếu thông tin học sinh, nguồn tạo.
  v_arr := array(select jsonb_array_elements_text(f -> 'skip_reason'));
  if cardinality(v_arr) > 0 and not coalesce(o.skip_reason_code = any (v_arr), false) then return false; end if;
  if 'skip_reason' = any (v_empty) and o.skip_reason_code is not null then return false; end if;
  if f ? 'info_missing' and o.student_info_missing is distinct from (f ->> 'info_missing')::boolean then return false; end if;
  v_arr := array(select jsonb_array_elements_text(f -> 'origin'));
  if cardinality(v_arr) = 1 and (v_arr[1] = 'DIRECT') <> (o.lead_id is null) then return false; end if;

  -- Luật: trường của em đầu (ngày sinh, năm sinh, trường, mục tiêu, học lực) — chỉ đọc khi có khoá cần.
  if f ?| array['birth_from', 'birth_to', 'birth_year_from', 'birth_year_to', 'school_q', 'goal_q', 'self_rating_q', 'self_rating']
     or v_empty && array['self_rating', 'goal', 'birth_date'] then
    v_first := app.opp_first(o.id);
    if not app.opp_in_range((v_first.birth_date::timestamp at time zone 'Asia/Ho_Chi_Minh'), f ->> 'birth_from', f ->> 'birth_to') then
      return false;
    end if;
    if 'birth_date' = any (v_empty) and v_first.birth_date is not null then return false; end if;
    if nullif(f ->> 'birth_year_from', '') is not null
       and (v_first.birth_year is null or v_first.birth_year < (f ->> 'birth_year_from')::integer) then return false; end if;
    if nullif(f ->> 'birth_year_to', '') is not null
       and (v_first.birth_year is null or v_first.birth_year > (f ->> 'birth_year_to')::integer) then return false; end if;
    v_txt := app.fold_text(nullif(btrim(coalesce(f ->> 'school_q', '')), ''));
    if v_txt is not null and app.fold_text(coalesce(v_first.school, '')) not like '%' || v_txt || '%' then return false; end if;
    v_txt := app.fold_text(nullif(btrim(coalesce(f ->> 'goal_q', '')), ''));
    if v_txt is not null and app.fold_text(coalesce(v_first.goal, '')) not like '%' || v_txt || '%' then return false; end if;
    if 'goal' = any (v_empty) and coalesce(btrim(v_first.goal), '') <> '' then return false; end if;
    v_txt := app.fold_text(nullif(btrim(coalesce(f ->> 'self_rating_q', '')), ''));
    if v_txt is not null and app.fold_text(coalesce(v_first.self_rating, '')) not like '%' || v_txt || '%' then return false; end if;
    v_txt := nullif(btrim(coalesce(f ->> 'self_rating', '')), '');
    if v_txt is not null and btrim(coalesce(v_first.self_rating, '')) <> v_txt then return false; end if;
    if 'self_rating' = any (v_empty) and coalesce(btrim(v_first.self_rating), '') <> '' then return false; end if;
  end if;

  -- Luật: phiếu test mới nhất (ngày test, trạng thái, trình độ đề xuất) — chỉ đọc khi có khoá cần.
  if f ?| array['test_from', 'test_to', 'test_status', 'test_level'] or v_empty && array['test_at', 'test_status', 'test_level'] then
    v_test := app.opp_latest_test(o.id);
    if not app.opp_in_range(v_test.scheduled_at, f ->> 'test_from', f ->> 'test_to') then return false; end if;
    v_arr := array(select jsonb_array_elements_text(f -> 'test_status'));
    if cardinality(v_arr) > 0 and not coalesce(v_test.status_code = any (v_arr), false) then return false; end if;
    v_arr := array(select jsonb_array_elements_text(f -> 'test_level'));
    if cardinality(v_arr) > 0 and not coalesce(v_test.suggested_level_code = any (v_arr), false) then return false; end if;
    if 'test_at' = any (v_empty) and v_test.id is not null then return false; end if;
    if 'test_status' = any (v_empty) and v_test.id is not null then return false; end if;
    if 'test_level' = any (v_empty) and v_test.suggested_level_code is not null then return false; end if;
  end if;
  return true;
end;
$$;

revoke execute on function app.opp_latest_test(uuid), app.opp_in_range(timestamptz, text, text), app.opp_extra_match(app.opportunity, jsonb)
  from public, anon, authenticated;

-- Nhãn giá trị nhóm của Cơ hội: thêm lý do bỏ test, nguồn tạo, thiếu thông tin học sinh, trạng thái phiếu test, trình độ đề xuất.
create or replace function app.opportunity_group_label(p_field text, p_key text)
returns text
language sql
stable
security definer
set search_path = ''
as $$
  select case
    when coalesce(p_key, '') = '' then 'Chưa có'
    when p_field = 'stage' then coalesce((select name from app.catalog_item where catalog_code = 'OPP_STAGE' and code = p_key), p_key)
    when p_field = 'substage' then coalesce((select name from app.catalog_item where catalog_code = 'OPP_SUBSTAGE' and code = p_key), p_key)
    when p_field = 'source_type' then coalesce((select name from app.catalog_item where catalog_code = 'SOURCE_TYPE' and code = p_key), p_key)
    when p_field = 'source' then coalesce((select name from app.catalog_item where catalog_code = 'SOURCE' and code = p_key), p_key)
    when p_field = 'channel' then coalesce((select name from app.catalog_item where catalog_code = 'SOURCE_CHANNEL' and code = p_key), p_key)
    when p_field = 'study_mode' then coalesce((select name from app.catalog_item where catalog_code = 'STUDY_MODE' and code = p_key), p_key)
    when p_field = 'campaign' then coalesce((select name from app.campaign where id = p_key::uuid), p_key)
    when p_field in ('owner', 'supporter') then coalesce(app.staff_display_name(p_key::uuid), p_key)
    when p_field = 'branch' then coalesce((select code || ' ' || name from app.branch where id = p_key::uuid), p_key)
    when p_field = 'record_status' then case p_key when 'DANG_DUNG' then 'Đang dùng' when 'DA_GOP' then 'Đã gộp' when 'DA_HUY' then 'Đã huỷ' else p_key end
    when p_field = 'skip_reason' then coalesce((select name from app.catalog_item where catalog_code = 'TEST_SKIP_REASON' and code = p_key), p_key)
    when p_field = 'test_status' then coalesce((select name from app.catalog_item where catalog_code = 'TEST_STATUS' and code = p_key), p_key)
    when p_field = 'test_level' then coalesce((select name from app.catalog_item where catalog_code = 'LEVEL' and code = p_key), p_key)
    when p_field = 'origin' then case p_key when 'DIRECT' then 'Tạo trực tiếp' when 'LEAD' then 'Từ lead' else p_key end
    when p_field = 'info_missing' then case p_key when 'true' then 'Thiếu thông tin học sinh' when 'false' then 'Đủ thông tin học sinh' else p_key end
    else p_key end;
$$;

-- ---------------------------------------------------------------------------
-- 4. Bốn hàm danh sách, xuất, Kanban, đếm nhóm của Cơ hội
-- ---------------------------------------------------------------------------
-- app.export_opportunities: bản trước 20261217000891; thêm bộ lọc mới mig 893 (2 chỗ lọc).
CREATE OR REPLACE FUNCTION app.export_opportunities(p_filters jsonb DEFAULT '{}'::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_scope text;
  v_my_branch uuid := app.current_branch_id();
  v_my_branches uuid[] := (select app.my_branch_ids());
  v_q text := app.fold_text(nullif(btrim(coalesce(p_filters ->> 'q', '')), ''));
  v_stage text[] := array(select jsonb_array_elements_text(p_filters -> 'stage'));
  v_substage text[] := array(select jsonb_array_elements_text(p_filters -> 'substage'));
  v_type text[] := array(select jsonb_array_elements_text(p_filters -> 'source_type'));
  v_source text[] := array(select jsonb_array_elements_text(p_filters -> 'source'));
  v_channel text[] := array(select jsonb_array_elements_text(p_filters -> 'channel'));
  v_study_mode text[] := array(select jsonb_array_elements_text(p_filters -> 'study_mode'));
  v_campaign uuid := nullif(p_filters ->> 'campaign_id', '')::uuid;
  v_branch uuid := nullif(p_filters ->> 'branch_id', '')::uuid;
  v_owner uuid := nullif(p_filters ->> 'owner_id', '')::uuid;
  v_supporter uuid := nullif(p_filters ->> 'supporter_id', '')::uuid;
  v_record_status text[] := array(select jsonb_array_elements_text(p_filters -> 'record_status'));
  v_school text := nullif(btrim(coalesce(p_filters ->> 'school', '')), '');
  v_need text := nullif(btrim(coalesce(p_filters ->> 'need', '')), '');
  v_birth_year integer := nullif(p_filters ->> 'student_birth_year', '')::integer;
  v_extra boolean := coalesce(p_filters ?| array['assigned_from', 'assigned_to', 'updated_from', 'updated_to', 'stage_changed_from', 'stage_changed_to', 'last_activity_from', 'last_activity_to', 'order_closed_from', 'order_closed_to', 'test_from', 'test_to', 'test_status', 'test_level', 'birth_from', 'birth_to', 'birth_year_from', 'birth_year_to', 'school_q', 'need_q', 'goal_q', 'self_rating_q', 'self_rating', 'skip_reason', 'info_missing', 'origin'] or (p_filters -> 'empty_fields') ?| array['self_rating', 'skip_reason', 'goal', 'birth_date', 'order_closed', 'test_at', 'test_status', 'test_level'], false); -- bộ lọc mới mig 893
  v_empty text[] := array(select jsonb_array_elements_text(p_filters -> 'empty_fields'));
  v_mine boolean := coalesce((p_filters ->> 'mine')::boolean, false);
  v_support_mine boolean := coalesce((p_filters ->> 'supporter_mine')::boolean, false);
  v_parent uuid := nullif(p_filters ->> 'parent_id', '')::uuid;
  v_lead uuid := nullif(p_filters ->> 'lead_id', '')::uuid;
  v_from timestamptz := nullif(p_filters ->> 'created_from', '')::timestamptz;
  v_to timestamptz := nullif(p_filters ->> 'created_to', '')::timestamptz;
  v_next_from timestamptz := nullif(p_filters ->> 'next_from', '')::timestamptz;
  v_next_to timestamptz := nullif(p_filters ->> 'next_to', '')::timestamptz;
  v_next_before timestamptz := nullif(p_filters ->> 'next_before', '')::timestamptz;
  v_no_appt boolean := coalesce((p_filters ->> 'no_appointment')::boolean, false);
  v_only_merged boolean := coalesce((p_filters ->> 'only_merged')::boolean, false);
  v_merged boolean := coalesce((p_filters ->> 'include_merged')::boolean, false) or coalesce((p_filters ->> 'only_merged')::boolean, false);
  v_appt text[] := array(select jsonb_array_elements_text(p_filters -> 'appointment'));
  v_mine_roles text[] := array(select jsonb_array_elements_text(p_filters -> 'mine_roles'));
  v_day_start timestamptz := date_trunc('day', now() at time zone 'Asia/Ho_Chi_Minh') at time zone 'Asia/Ho_Chi_Minh';
  v_day_end timestamptz := (date_trunc('day', now() at time zone 'Asia/Ho_Chi_Minh') + interval '1 day') at time zone 'Asia/Ho_Chi_Minh';
  v_max integer := app.get_setting_int('export_max_rows');
  v_total bigint;
  v_rows jsonb;
  v_count integer;
begin
  -- Phạm vi dòng lấy từ quyền Xuất (không phải Xem): vai trò Xem toàn hệ thống nhưng Xuất trong cơ sở chỉ xuất được cơ sở mình.
  v_scope := app.permission_scope('OPPORTUNITY', 'XUAT');
  if v_scope is null then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền xuất danh sách cơ hội.');
  end if;
  select count(*) into v_total
    from app.opportunity o
     where (v_scope = 'TOAN_HE_THONG' or (cardinality(v_my_branches) = 1 and o.branch_id = v_my_branches[1] or cardinality(v_my_branches) > 1 and o.branch_id = any (v_my_branches)))
       and (case when v_only_merged then o.record_status = 'DA_GOP'
             else (v_merged or o.record_status = 'DANG_DUNG'
                   or (v_q is not null and o.code = upper(btrim(p_filters ->> 'q')))) end)
       and (v_q is null or o.search_text like '%' || v_q || '%')
       and (cardinality(v_stage) = 0 or o.stage_code = any (v_stage))
       and (cardinality(v_substage) = 0 or o.substage_code = any (v_substage))
       and (cardinality(v_type) = 0 or o.source_type_code = any (v_type))
       and (cardinality(v_source) = 0 or o.source_code = any (v_source))
       and (cardinality(v_channel) = 0 or o.channel_code = any (v_channel))
       and (cardinality(v_study_mode) = 0 or o.study_mode_code = any (v_study_mode))
       and (v_campaign is null or o.campaign_id = v_campaign)
       and (v_branch is null or o.branch_id = v_branch)
       and (v_owner is null or o.owner_id = v_owner)
       -- Bộ lọc Group By nhiều cấp (mig 891): người hỗ trợ, trạng thái bản ghi, trường học và năm sinh (của em đầu, như cột danh sách), nhu cầu, và giá trị trống.
       and (v_supporter is null or o.supporter_id = v_supporter)
       and (cardinality(v_record_status) = 0 or o.record_status = any (v_record_status))
       and (v_school is null or btrim((app.opp_first(o.id)).school) = v_school)
       and (v_need is null or btrim(o.need) = v_need)
       and (not v_extra or app.opp_extra_match(o, p_filters)) -- mig 893: mốc, phiếu test, chứa chữ, học lực, lý do bỏ test...
       and (v_birth_year is null or (app.opp_first(o.id)).birth_year = v_birth_year)
       and ('substage' <> all (v_empty) or coalesce(o.substage_code, '') = '')
       and ('channel' <> all (v_empty) or coalesce(o.channel_code, '') = '')
       and ('study_mode' <> all (v_empty) or coalesce(o.study_mode_code, '') = '')
       and ('campaign' <> all (v_empty) or o.campaign_id is null)
       and ('supporter' <> all (v_empty) or o.supporter_id is null)
       and ('school' <> all (v_empty) or coalesce(btrim((app.opp_first(o.id)).school), '') = '')
       and ('need' <> all (v_empty) or coalesce(btrim(o.need), '') = '')
       and ('student_birth_year' <> all (v_empty) or (app.opp_first(o.id)).birth_year is null)
       and (not v_mine or o.owner_id = auth.uid())
       and (not v_support_mine or o.supporter_id = auth.uid())
       and (cardinality(v_mine_roles) = 0
        or ('OWNER' = any (v_mine_roles) and o.owner_id = auth.uid())
        or ('SUPPORT' = any (v_mine_roles) and o.supporter_id = auth.uid()))
       and (v_parent is null or o.parent_id = v_parent)
       and (v_lead is null or o.lead_id = v_lead)
       and (not coalesce((p_filters ->> 'direct_only')::boolean, false) or o.lead_id is null)
       and (v_from is null or o.created_at >= v_from)
       and (v_to is null or o.created_at < v_to)
       and (v_next_from is null or o.next_appointment_at >= v_next_from)
       and (v_next_to is null or o.next_appointment_at < v_next_to)
       and (v_next_before is null or o.next_appointment_at < v_next_before)
       and (not v_no_appt or o.next_appointment_at is null)
       and (cardinality(v_appt) = 0
        or ('OVERDUE' = any (v_appt) and o.next_appointment_at < v_day_start)
        or ('TODAY' = any (v_appt) and o.next_appointment_at >= v_day_start and o.next_appointment_at < v_day_end)
        or ('UPCOMING' = any (v_appt) and o.next_appointment_at >= v_day_end)
        or ('NONE' = any (v_appt) and o.next_appointment_at is null));
  with f as (
    select o.*
      from app.opportunity o
     where (v_scope = 'TOAN_HE_THONG' or (cardinality(v_my_branches) = 1 and o.branch_id = v_my_branches[1] or cardinality(v_my_branches) > 1 and o.branch_id = any (v_my_branches)))
       and (case when v_only_merged then o.record_status = 'DA_GOP'
             else (v_merged or o.record_status = 'DANG_DUNG'
                   or (v_q is not null and o.code = upper(btrim(p_filters ->> 'q')))) end)
       and (v_q is null or o.search_text like '%' || v_q || '%')
       and (cardinality(v_stage) = 0 or o.stage_code = any (v_stage))
       and (cardinality(v_substage) = 0 or o.substage_code = any (v_substage))
       and (cardinality(v_type) = 0 or o.source_type_code = any (v_type))
       and (cardinality(v_source) = 0 or o.source_code = any (v_source))
       and (cardinality(v_channel) = 0 or o.channel_code = any (v_channel))
       and (cardinality(v_study_mode) = 0 or o.study_mode_code = any (v_study_mode))
       and (v_campaign is null or o.campaign_id = v_campaign)
       and (v_branch is null or o.branch_id = v_branch)
       and (v_owner is null or o.owner_id = v_owner)
       -- Bộ lọc Group By nhiều cấp (mig 891): người hỗ trợ, trạng thái bản ghi, trường học và năm sinh (của em đầu, như cột danh sách), nhu cầu, và giá trị trống.
       and (v_supporter is null or o.supporter_id = v_supporter)
       and (cardinality(v_record_status) = 0 or o.record_status = any (v_record_status))
       and (v_school is null or btrim((app.opp_first(o.id)).school) = v_school)
       and (v_need is null or btrim(o.need) = v_need)
       and (not v_extra or app.opp_extra_match(o, p_filters)) -- mig 893: mốc, phiếu test, chứa chữ, học lực, lý do bỏ test...
       and (v_birth_year is null or (app.opp_first(o.id)).birth_year = v_birth_year)
       and ('substage' <> all (v_empty) or coalesce(o.substage_code, '') = '')
       and ('channel' <> all (v_empty) or coalesce(o.channel_code, '') = '')
       and ('study_mode' <> all (v_empty) or coalesce(o.study_mode_code, '') = '')
       and ('campaign' <> all (v_empty) or o.campaign_id is null)
       and ('supporter' <> all (v_empty) or o.supporter_id is null)
       and ('school' <> all (v_empty) or coalesce(btrim((app.opp_first(o.id)).school), '') = '')
       and ('need' <> all (v_empty) or coalesce(btrim(o.need), '') = '')
       and ('student_birth_year' <> all (v_empty) or (app.opp_first(o.id)).birth_year is null)
       and (not v_mine or o.owner_id = auth.uid())
       and (not v_support_mine or o.supporter_id = auth.uid())
       and (cardinality(v_mine_roles) = 0
        or ('OWNER' = any (v_mine_roles) and o.owner_id = auth.uid())
        or ('SUPPORT' = any (v_mine_roles) and o.supporter_id = auth.uid()))
       and (v_parent is null or o.parent_id = v_parent)
       and (v_lead is null or o.lead_id = v_lead)
       and (not coalesce((p_filters ->> 'direct_only')::boolean, false) or o.lead_id is null)
       and (v_from is null or o.created_at >= v_from)
       and (v_to is null or o.created_at < v_to)
       and (v_next_from is null or o.next_appointment_at >= v_next_from)
       and (v_next_to is null or o.next_appointment_at < v_next_to)
       and (v_next_before is null or o.next_appointment_at < v_next_before)
       and (not v_no_appt or o.next_appointment_at is null)
       and (cardinality(v_appt) = 0
        or ('OVERDUE' = any (v_appt) and o.next_appointment_at < v_day_start)
        or ('TODAY' = any (v_appt) and o.next_appointment_at >= v_day_start and o.next_appointment_at < v_day_end)
        or ('UPCOMING' = any (v_appt) and o.next_appointment_at >= v_day_end)
        or ('NONE' = any (v_appt) and o.next_appointment_at is null))
     order by o.created_at desc, o.id
     limit v_max
  )
  select coalesce(jsonb_agg(jsonb_build_object(
           'code', f.code, 'lead', l.code, 'parent_name', par.full_name, 'parent_phone', par.phone,
           'student_name', (app.opp_first(f.id)).full_name, 'student_birth_year', (app.opp_first(f.id)).birth_year, 'school', (app.opp_first(f.id)).school, 'need', f.need,
           'source_type', st.name, 'source', so.name, 'channel', ch.name, 'study_mode', sm.name, 'campaign', ca.name,
           'stage', sg.name, 'substage', ss.name,
           'owner', app.staff_display_name(f.owner_id), 'supporter', app.staff_display_name(f.supporter_id),
           'branch', b.code, 'next_appointment_at', f.next_appointment_at, 'created_at', f.created_at,
           'record_status', f.record_status) order by f.created_at desc, f.id), '[]'::jsonb),
         count(*)::integer
    into v_rows, v_count
    from f
    join app.branch b on b.id = f.branch_id
    join app.parent par on par.id = f.parent_id
    left join app.lead l on l.id = f.lead_id
    left join app.catalog_item st on st.catalog_code = 'SOURCE_TYPE' and st.code = f.source_type_code
    left join app.catalog_item so on so.catalog_code = 'SOURCE' and so.code = f.source_code
    left join app.catalog_item ch on ch.catalog_code = 'SOURCE_CHANNEL' and ch.code = f.channel_code
    left join app.catalog_item sm on sm.catalog_code = 'STUDY_MODE' and sm.code = f.study_mode_code
    left join app.campaign ca on ca.id = f.campaign_id
    left join app.catalog_item sg on sg.catalog_code = 'OPP_STAGE' and sg.code = f.stage_code
    left join app.catalog_item ss on ss.catalog_code = 'OPP_SUBSTAGE' and ss.code = f.substage_code;
  -- Ghi nhật ký xuất TRƯỚC khi trả dữ liệu (cùng giao dịch): lỗi ở đây thì không có file.
  perform app.log_export('OPPORTUNITY', p_filters, v_count);
  return jsonb_build_object('total', v_total, 'exported', v_count, 'truncated', v_total > v_count, 'rows', v_rows);
end;
$function$;

-- app.list_opportunities: bản trước 20261217000891; thêm bộ lọc mới mig 893 (1 chỗ lọc).
CREATE OR REPLACE FUNCTION app.list_opportunities(p_filters jsonb DEFAULT '{}'::jsonb, p_sort text DEFAULT 'created_desc'::text, p_limit integer DEFAULT NULL::integer, p_offset integer DEFAULT 0)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_scope text := app.permission_scope('OPPORTUNITY', 'XEM');
  v_my_branch uuid := app.current_branch_id();
  v_my_branches uuid[] := (select app.my_branch_ids());
  v_q text := app.fold_text(nullif(btrim(coalesce(p_filters ->> 'q', '')), ''));
  v_stage text[] := array(select jsonb_array_elements_text(p_filters -> 'stage'));
  v_substage text[] := array(select jsonb_array_elements_text(p_filters -> 'substage'));
  v_type text[] := array(select jsonb_array_elements_text(p_filters -> 'source_type'));
  v_source text[] := array(select jsonb_array_elements_text(p_filters -> 'source'));
  v_channel text[] := array(select jsonb_array_elements_text(p_filters -> 'channel'));
  v_study_mode text[] := array(select jsonb_array_elements_text(p_filters -> 'study_mode'));
  v_campaign uuid := nullif(p_filters ->> 'campaign_id', '')::uuid;
  v_branch uuid := nullif(p_filters ->> 'branch_id', '')::uuid;
  v_owner uuid := nullif(p_filters ->> 'owner_id', '')::uuid;
  v_supporter uuid := nullif(p_filters ->> 'supporter_id', '')::uuid;
  v_record_status text[] := array(select jsonb_array_elements_text(p_filters -> 'record_status'));
  v_school text := nullif(btrim(coalesce(p_filters ->> 'school', '')), '');
  v_need text := nullif(btrim(coalesce(p_filters ->> 'need', '')), '');
  v_birth_year integer := nullif(p_filters ->> 'student_birth_year', '')::integer;
  v_extra boolean := coalesce(p_filters ?| array['assigned_from', 'assigned_to', 'updated_from', 'updated_to', 'stage_changed_from', 'stage_changed_to', 'last_activity_from', 'last_activity_to', 'order_closed_from', 'order_closed_to', 'test_from', 'test_to', 'test_status', 'test_level', 'birth_from', 'birth_to', 'birth_year_from', 'birth_year_to', 'school_q', 'need_q', 'goal_q', 'self_rating_q', 'self_rating', 'skip_reason', 'info_missing', 'origin'] or (p_filters -> 'empty_fields') ?| array['self_rating', 'skip_reason', 'goal', 'birth_date', 'order_closed', 'test_at', 'test_status', 'test_level'], false); -- bộ lọc mới mig 893
  v_empty text[] := array(select jsonb_array_elements_text(p_filters -> 'empty_fields'));
  v_mine boolean := coalesce((p_filters ->> 'mine')::boolean, false);
  v_support_mine boolean := coalesce((p_filters ->> 'supporter_mine')::boolean, false);
  v_parent uuid := nullif(p_filters ->> 'parent_id', '')::uuid;
  v_lead uuid := nullif(p_filters ->> 'lead_id', '')::uuid;
  v_from timestamptz := nullif(p_filters ->> 'created_from', '')::timestamptz;
  v_to timestamptz := nullif(p_filters ->> 'created_to', '')::timestamptz;
  v_next_from timestamptz := nullif(p_filters ->> 'next_from', '')::timestamptz;
  v_next_to timestamptz := nullif(p_filters ->> 'next_to', '')::timestamptz;
  v_next_before timestamptz := nullif(p_filters ->> 'next_before', '')::timestamptz;
  v_no_appt boolean := coalesce((p_filters ->> 'no_appointment')::boolean, false);
  v_only_merged boolean := coalesce((p_filters ->> 'only_merged')::boolean, false);
  v_merged boolean := coalesce((p_filters ->> 'include_merged')::boolean, false) or coalesce((p_filters ->> 'only_merged')::boolean, false);
  v_appt text[] := array(select jsonb_array_elements_text(p_filters -> 'appointment'));
  v_mine_roles text[] := array(select jsonb_array_elements_text(p_filters -> 'mine_roles'));
  v_day_start timestamptz := date_trunc('day', now() at time zone 'Asia/Ho_Chi_Minh') at time zone 'Asia/Ho_Chi_Minh';
  v_day_end timestamptz := (date_trunc('day', now() at time zone 'Asia/Ho_Chi_Minh') + interval '1 day') at time zone 'Asia/Ho_Chi_Minh';
  v_limit integer := least(greatest(coalesce(p_limit, app.get_setting_int('list_page_size_default')), 1),
                           app.get_setting_int('list_page_size_max'));
  v_offset integer := greatest(coalesce(p_offset, 0), 0);
  v_result jsonb;
begin
  if v_scope is null then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền xem danh sách cơ hội.');
  end if;
  -- not materialized: f dùng hai lần (đếm và lấy trang); mặc định Postgres quét cả bảng rồi sắp xếp.
  with f as not materialized (
    select o.*
      from app.opportunity o
     where (v_scope = 'TOAN_HE_THONG' or (v_scope = 'CO_SO' and (cardinality(v_my_branches) = 1 and o.branch_id = v_my_branches[1] or cardinality(v_my_branches) > 1 and o.branch_id = any (v_my_branches))))
       and (case when v_only_merged then o.record_status = 'DA_GOP'
             else (v_merged or o.record_status = 'DANG_DUNG'
                   or (v_q is not null and o.code = upper(btrim(p_filters ->> 'q')))) end)
       and (v_q is null or o.search_text like '%' || v_q || '%')
       and (cardinality(v_stage) = 0 or o.stage_code = any (v_stage))
       and (cardinality(v_substage) = 0 or o.substage_code = any (v_substage))
       and (cardinality(v_type) = 0 or o.source_type_code = any (v_type))
       and (cardinality(v_source) = 0 or o.source_code = any (v_source))
       and (cardinality(v_channel) = 0 or o.channel_code = any (v_channel))
       and (cardinality(v_study_mode) = 0 or o.study_mode_code = any (v_study_mode))
       and (v_campaign is null or o.campaign_id = v_campaign)
       and (v_branch is null or o.branch_id = v_branch)
       and (v_owner is null or o.owner_id = v_owner)
       -- Bộ lọc Group By nhiều cấp (mig 891): người hỗ trợ, trạng thái bản ghi, trường học và năm sinh (của em đầu, như cột danh sách), nhu cầu, và giá trị trống.
       and (v_supporter is null or o.supporter_id = v_supporter)
       and (cardinality(v_record_status) = 0 or o.record_status = any (v_record_status))
       and (v_school is null or btrim((app.opp_first(o.id)).school) = v_school)
       and (v_need is null or btrim(o.need) = v_need)
       and (not v_extra or app.opp_extra_match(o, p_filters)) -- mig 893: mốc, phiếu test, chứa chữ, học lực, lý do bỏ test...
       and (v_birth_year is null or (app.opp_first(o.id)).birth_year = v_birth_year)
       and ('substage' <> all (v_empty) or coalesce(o.substage_code, '') = '')
       and ('channel' <> all (v_empty) or coalesce(o.channel_code, '') = '')
       and ('study_mode' <> all (v_empty) or coalesce(o.study_mode_code, '') = '')
       and ('campaign' <> all (v_empty) or o.campaign_id is null)
       and ('supporter' <> all (v_empty) or o.supporter_id is null)
       and ('school' <> all (v_empty) or coalesce(btrim((app.opp_first(o.id)).school), '') = '')
       and ('need' <> all (v_empty) or coalesce(btrim(o.need), '') = '')
       and ('student_birth_year' <> all (v_empty) or (app.opp_first(o.id)).birth_year is null)
       and (not v_mine or o.owner_id = auth.uid())
       and (not v_support_mine or o.supporter_id = auth.uid())
       and (cardinality(v_mine_roles) = 0
        or ('OWNER' = any (v_mine_roles) and o.owner_id = auth.uid())
        or ('SUPPORT' = any (v_mine_roles) and o.supporter_id = auth.uid()))
       and (v_parent is null or o.parent_id = v_parent)
       and (v_lead is null or o.lead_id = v_lead)
       and (not coalesce((p_filters ->> 'direct_only')::boolean, false) or o.lead_id is null)
       and (v_from is null or o.created_at >= v_from)
       and (v_to is null or o.created_at < v_to)
       and (v_next_from is null or o.next_appointment_at >= v_next_from)
       and (v_next_to is null or o.next_appointment_at < v_next_to)
       and (v_next_before is null or o.next_appointment_at < v_next_before)
       and (not v_no_appt or o.next_appointment_at is null)
       and (cardinality(v_appt) = 0
        or ('OVERDUE' = any (v_appt) and o.next_appointment_at < v_day_start)
        or ('TODAY' = any (v_appt) and o.next_appointment_at >= v_day_start and o.next_appointment_at < v_day_end)
        or ('UPCOMING' = any (v_appt) and o.next_appointment_at >= v_day_end)
        or ('NONE' = any (v_appt) and o.next_appointment_at is null))
  ),
  page as (
    select * from f
     order by case when p_sort = 'created_asc' then f.created_at end asc,
              case when p_sort = 'next_appointment_asc' then f.next_appointment_at end asc nulls last,
              case when p_sort = 'name_asc' then (app.opp_first(f.id)).full_name end asc nulls last,
              f.created_at desc, f.id
     limit v_limit offset v_offset
  )
  select jsonb_build_object(
           'total', (select count(*) from f),
           'rows', coalesce(jsonb_agg(jsonb_build_object(
             'id', p.id, 'code', p.code, 'lead_id', p.lead_id, 'lead_code', l.code,
             'parent_id', p.parent_id, 'parent_code', par.code, 'parent_name', par.full_name, 'parent_phone', par.phone,
             'student_name', (app.opp_first(p.id)).full_name, 'student_birth_year', (app.opp_first(p.id)).birth_year,
             'stage_code', p.stage_code, 'substage_code', p.substage_code,
             'source_type_code', p.source_type_code, 'source_code', p.source_code, 'channel_code', p.channel_code, 'study_mode_code', p.study_mode_code,
             'campaign_id', p.campaign_id, 'campaign_name', c.name,
             'owner_id', p.owner_id, 'owner_name', app.staff_display_name(p.owner_id),
             'supporter_id', p.supporter_id, 'supporter_name', app.staff_display_name(p.supporter_id),
             'branch_code', b.code, 'assigned_at', p.assigned_at,
             'next_appointment_at', p.next_appointment_at, 'created_at', p.created_at,
             'stage_changed_at', p.stage_changed_at, 'last_activity_at', p.last_activity_at,
             'record_status', p.record_status, 'merged_into_code', m.code)
             order by case when p_sort = 'created_asc' then p.created_at end asc,
                      case when p_sort = 'next_appointment_asc' then p.next_appointment_at end asc nulls last,
                      case when p_sort = 'name_asc' then (app.opp_first(p.id)).full_name end asc nulls last,
                      p.created_at desc, p.id), '[]'::jsonb))
    into v_result
    from page p
    join app.branch b on b.id = p.branch_id
    join app.parent par on par.id = p.parent_id
    left join app.lead l on l.id = p.lead_id
    left join app.opportunity m on m.id = p.merged_into_id
    left join app.campaign c on c.id = p.campaign_id;
  return v_result;
end;
$function$;

-- app.opportunity_board: bản trước 20261217000891; thêm bộ lọc mới mig 893 (1 chỗ lọc).
CREATE OR REPLACE FUNCTION app.opportunity_board(p_filters jsonb DEFAULT '{}'::jsonb, p_per_column integer DEFAULT NULL::integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_scope text := app.permission_scope('OPPORTUNITY', 'XEM');
  v_my_branch uuid := app.current_branch_id();
  v_my_branches uuid[] := (select app.my_branch_ids());
  v_q text := app.fold_text(nullif(btrim(coalesce(p_filters ->> 'q', '')), ''));
  v_stage text[] := array(select jsonb_array_elements_text(p_filters -> 'stage'));
  v_substage text[] := array(select jsonb_array_elements_text(p_filters -> 'substage'));
  v_type text[] := array(select jsonb_array_elements_text(p_filters -> 'source_type'));
  v_source text[] := array(select jsonb_array_elements_text(p_filters -> 'source'));
  v_channel text[] := array(select jsonb_array_elements_text(p_filters -> 'channel'));
  v_study_mode text[] := array(select jsonb_array_elements_text(p_filters -> 'study_mode'));
  v_campaign uuid := nullif(p_filters ->> 'campaign_id', '')::uuid;
  v_branch uuid := nullif(p_filters ->> 'branch_id', '')::uuid;
  v_owner uuid := nullif(p_filters ->> 'owner_id', '')::uuid;
  v_supporter uuid := nullif(p_filters ->> 'supporter_id', '')::uuid;
  v_record_status text[] := array(select jsonb_array_elements_text(p_filters -> 'record_status'));
  v_school text := nullif(btrim(coalesce(p_filters ->> 'school', '')), '');
  v_need text := nullif(btrim(coalesce(p_filters ->> 'need', '')), '');
  v_birth_year integer := nullif(p_filters ->> 'student_birth_year', '')::integer;
  v_extra boolean := coalesce(p_filters ?| array['assigned_from', 'assigned_to', 'updated_from', 'updated_to', 'stage_changed_from', 'stage_changed_to', 'last_activity_from', 'last_activity_to', 'order_closed_from', 'order_closed_to', 'test_from', 'test_to', 'test_status', 'test_level', 'birth_from', 'birth_to', 'birth_year_from', 'birth_year_to', 'school_q', 'need_q', 'goal_q', 'self_rating_q', 'self_rating', 'skip_reason', 'info_missing', 'origin'] or (p_filters -> 'empty_fields') ?| array['self_rating', 'skip_reason', 'goal', 'birth_date', 'order_closed', 'test_at', 'test_status', 'test_level'], false); -- bộ lọc mới mig 893
  v_empty text[] := array(select jsonb_array_elements_text(p_filters -> 'empty_fields'));
  v_mine boolean := coalesce((p_filters ->> 'mine')::boolean, false);
  v_support_mine boolean := coalesce((p_filters ->> 'supporter_mine')::boolean, false);
  v_parent uuid := nullif(p_filters ->> 'parent_id', '')::uuid;
  v_lead uuid := nullif(p_filters ->> 'lead_id', '')::uuid;
  v_from timestamptz := nullif(p_filters ->> 'created_from', '')::timestamptz;
  v_to timestamptz := nullif(p_filters ->> 'created_to', '')::timestamptz;
  v_next_from timestamptz := nullif(p_filters ->> 'next_from', '')::timestamptz;
  v_next_to timestamptz := nullif(p_filters ->> 'next_to', '')::timestamptz;
  v_next_before timestamptz := nullif(p_filters ->> 'next_before', '')::timestamptz;
  v_no_appt boolean := coalesce((p_filters ->> 'no_appointment')::boolean, false);
  v_only_merged boolean := coalesce((p_filters ->> 'only_merged')::boolean, false);
  v_merged boolean := coalesce((p_filters ->> 'include_merged')::boolean, false) or coalesce((p_filters ->> 'only_merged')::boolean, false);
  v_appt text[] := array(select jsonb_array_elements_text(p_filters -> 'appointment'));
  v_mine_roles text[] := array(select jsonb_array_elements_text(p_filters -> 'mine_roles'));
  v_day_start timestamptz := date_trunc('day', now() at time zone 'Asia/Ho_Chi_Minh') at time zone 'Asia/Ho_Chi_Minh';
  v_day_end timestamptz := (date_trunc('day', now() at time zone 'Asia/Ho_Chi_Minh') + interval '1 day') at time zone 'Asia/Ho_Chi_Minh';
  v_per integer := least(greatest(coalesce(p_per_column, app.get_setting_int('kanban_cards_per_column')), 1),
                         app.get_setting_int('list_page_size_max'));
  v_result jsonb;
begin
  if v_scope is null then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền xem cơ hội.');
  end if;
  with base as not materialized (
    select o.*
      from app.opportunity o
     where (v_scope = 'TOAN_HE_THONG' or (v_scope = 'CO_SO' and (cardinality(v_my_branches) = 1 and o.branch_id = v_my_branches[1] or cardinality(v_my_branches) > 1 and o.branch_id = any (v_my_branches))))
       and o.record_status = 'DANG_DUNG'
       and (v_q is null or o.search_text like '%' || v_q || '%')
       and (cardinality(v_type) = 0 or o.source_type_code = any (v_type))
       and (cardinality(v_source) = 0 or o.source_code = any (v_source))
       and (cardinality(v_channel) = 0 or o.channel_code = any (v_channel))
       and (cardinality(v_study_mode) = 0 or o.study_mode_code = any (v_study_mode))
       and (v_campaign is null or o.campaign_id = v_campaign)
       and (v_branch is null or o.branch_id = v_branch)
       and (v_owner is null or o.owner_id = v_owner)
       -- Bộ lọc Group By nhiều cấp (mig 891): người hỗ trợ, trạng thái bản ghi, trường học và năm sinh (của em đầu, như cột danh sách), nhu cầu, và giá trị trống.
       and (v_supporter is null or o.supporter_id = v_supporter)
       and (cardinality(v_record_status) = 0 or o.record_status = any (v_record_status))
       and (v_school is null or btrim((app.opp_first(o.id)).school) = v_school)
       and (v_need is null or btrim(o.need) = v_need)
       and (not v_extra or app.opp_extra_match(o, p_filters)) -- mig 893: mốc, phiếu test, chứa chữ, học lực, lý do bỏ test...
       and (v_birth_year is null or (app.opp_first(o.id)).birth_year = v_birth_year)
       and ('substage' <> all (v_empty) or coalesce(o.substage_code, '') = '')
       and ('channel' <> all (v_empty) or coalesce(o.channel_code, '') = '')
       and ('study_mode' <> all (v_empty) or coalesce(o.study_mode_code, '') = '')
       and ('campaign' <> all (v_empty) or o.campaign_id is null)
       and ('supporter' <> all (v_empty) or o.supporter_id is null)
       and ('school' <> all (v_empty) or coalesce(btrim((app.opp_first(o.id)).school), '') = '')
       and ('need' <> all (v_empty) or coalesce(btrim(o.need), '') = '')
       and ('student_birth_year' <> all (v_empty) or (app.opp_first(o.id)).birth_year is null)
       and (not v_mine or o.owner_id = auth.uid())
       and (not v_support_mine or o.supporter_id = auth.uid())
       and (cardinality(v_mine_roles) = 0
        or ('OWNER' = any (v_mine_roles) and o.owner_id = auth.uid())
        or ('SUPPORT' = any (v_mine_roles) and o.supporter_id = auth.uid()))
       and (v_parent is null or o.parent_id = v_parent)
       and (v_lead is null or o.lead_id = v_lead)
       and (not coalesce((p_filters ->> 'direct_only')::boolean, false) or o.lead_id is null)
       and (v_from is null or o.created_at >= v_from)
       and (v_to is null or o.created_at < v_to)
  ),
  stats as (
    select b.stage_code,
           count(*) filter (where (v_next_from is null or b.next_appointment_at >= v_next_from)

               and (v_next_to is null or b.next_appointment_at < v_next_to)

               and (v_next_before is null or b.next_appointment_at < v_next_before)

               and (not v_no_appt or b.next_appointment_at is null)

               and (cardinality(v_appt) = 0
                    or ('OVERDUE' = any (v_appt) and b.next_appointment_at < v_day_start)
                    or ('TODAY' = any (v_appt) and b.next_appointment_at >= v_day_start and b.next_appointment_at < v_day_end)
                    or ('UPCOMING' = any (v_appt) and b.next_appointment_at >= v_day_end)
                    or ('NONE' = any (v_appt) and b.next_appointment_at is null))) as total,
           count(*) filter (where b.next_appointment_at is null) as n_none,
           count(*) filter (where b.next_appointment_at < v_day_start) as n_overdue,
           count(*) filter (where b.next_appointment_at >= v_day_start and b.next_appointment_at < v_day_end) as n_today,
           count(*) filter (where b.next_appointment_at >= v_day_end) as n_ok
      from base b group by b.stage_code
  )
  select coalesce(jsonb_agg(jsonb_build_object(
           'stage_code', s.code, 'name', s.name, 'total', coalesce(st.total, 0),
           'bar', jsonb_build_object('ok', coalesce(st.n_ok, 0), 'today', coalesce(st.n_today, 0),
                                     'overdue', coalesce(st.n_overdue, 0), 'none', coalesce(st.n_none, 0)),
           'rows', cards.rows) order by s.sort_order), '[]'::jsonb)
    into v_result
    from app.catalog_item s
    left join stats st on st.stage_code = s.code
    cross join lateral (
      select coalesce(jsonb_agg(jsonb_build_object(
               'id', t.id, 'code', t.code, 'parent_name', par.full_name, 'parent_phone', par.phone,
               'student_name', (app.opp_first(t.id)).full_name, 'source_type_code', t.source_type_code, 'source_code', t.source_code,
               'channel_code', t.channel_code, 'study_mode_code', t.study_mode_code, 'substage_code', t.substage_code, 'owner_id', t.owner_id,
               'owner_name', app.staff_display_name(t.owner_id), 'branch_code', b.code,
               'next_appointment_at', t.next_appointment_at, 'created_at', t.created_at)
               order by t.created_at desc, t.id), '[]'::jsonb) as rows
        from (select * from base bb where bb.stage_code = s.code
               and (v_next_from is null or bb.next_appointment_at >= v_next_from)
               and (v_next_to is null or bb.next_appointment_at < v_next_to)
               and (v_next_before is null or bb.next_appointment_at < v_next_before)
               and (not v_no_appt or bb.next_appointment_at is null)
               and (cardinality(v_appt) = 0
                    or ('OVERDUE' = any (v_appt) and bb.next_appointment_at < v_day_start)
                    or ('TODAY' = any (v_appt) and bb.next_appointment_at >= v_day_start and bb.next_appointment_at < v_day_end)
                    or ('UPCOMING' = any (v_appt) and bb.next_appointment_at >= v_day_end)
                    or ('NONE' = any (v_appt) and bb.next_appointment_at is null))
               order by bb.created_at desc, bb.id limit v_per) t
        join app.parent par on par.id = t.parent_id
        join app.branch b on b.id = t.branch_id
    ) cards
   where s.catalog_code = 'OPP_STAGE' and s.is_active;
  return v_result;
end;
$function$;

-- app.opportunity_group_counts: bản trước 20261217000890; thêm bộ lọc dòng nhóm của mig 891, bộ lọc mới mig 893 và các trường nhóm mới.
CREATE OR REPLACE FUNCTION app.opportunity_group_counts(p_filters jsonb DEFAULT '{}'::jsonb, p_fields text[] DEFAULT ARRAY[]::text[], p_date_levels jsonb DEFAULT '{}'::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_scope text := app.permission_scope('OPPORTUNITY', 'XEM');
  v_my_branch uuid := app.current_branch_id();
  v_my_branches uuid[] := (select app.my_branch_ids());
  v_q text := app.fold_text(nullif(btrim(coalesce(p_filters ->> 'q', '')), ''));
  v_stage text[] := array(select jsonb_array_elements_text(p_filters -> 'stage'));
  v_substage text[] := array(select jsonb_array_elements_text(p_filters -> 'substage'));
  v_type text[] := array(select jsonb_array_elements_text(p_filters -> 'source_type'));
  v_source text[] := array(select jsonb_array_elements_text(p_filters -> 'source'));
  v_channel text[] := array(select jsonb_array_elements_text(p_filters -> 'channel'));
  v_study_mode text[] := array(select jsonb_array_elements_text(p_filters -> 'study_mode'));
  v_campaign uuid := nullif(p_filters ->> 'campaign_id', '')::uuid;
  v_branch uuid := nullif(p_filters ->> 'branch_id', '')::uuid;
  v_owner uuid := nullif(p_filters ->> 'owner_id', '')::uuid;
  v_supporter uuid := nullif(p_filters ->> 'supporter_id', '')::uuid;
  v_record_status text[] := array(select jsonb_array_elements_text(p_filters -> 'record_status'));
  v_school text := nullif(btrim(coalesce(p_filters ->> 'school', '')), '');
  v_need text := nullif(btrim(coalesce(p_filters ->> 'need', '')), '');
  v_birth_year integer := nullif(p_filters ->> 'student_birth_year', '')::integer;
  v_empty text[] := array(select jsonb_array_elements_text(p_filters -> 'empty_fields'));
  v_extra boolean := coalesce(p_filters ?| array['assigned_from', 'assigned_to', 'updated_from', 'updated_to', 'stage_changed_from', 'stage_changed_to', 'last_activity_from', 'last_activity_to', 'order_closed_from', 'order_closed_to', 'test_from', 'test_to', 'test_status', 'test_level', 'birth_from', 'birth_to', 'birth_year_from', 'birth_year_to', 'school_q', 'need_q', 'goal_q', 'self_rating_q', 'self_rating', 'skip_reason', 'info_missing', 'origin'] or (p_filters -> 'empty_fields') ?| array['self_rating', 'skip_reason', 'goal', 'birth_date', 'order_closed', 'test_at', 'test_status', 'test_level'], false); -- bộ lọc mới mig 893
  v_mine boolean := coalesce((p_filters ->> 'mine')::boolean, false);
  v_support_mine boolean := coalesce((p_filters ->> 'supporter_mine')::boolean, false);
  v_parent uuid := nullif(p_filters ->> 'parent_id', '')::uuid;
  v_lead uuid := nullif(p_filters ->> 'lead_id', '')::uuid;
  v_from timestamptz := nullif(p_filters ->> 'created_from', '')::timestamptz;
  v_to timestamptz := nullif(p_filters ->> 'created_to', '')::timestamptz;
  v_next_from timestamptz := nullif(p_filters ->> 'next_from', '')::timestamptz;
  v_next_to timestamptz := nullif(p_filters ->> 'next_to', '')::timestamptz;
  v_next_before timestamptz := nullif(p_filters ->> 'next_before', '')::timestamptz;
  v_no_appt boolean := coalesce((p_filters ->> 'no_appointment')::boolean, false);
  v_only_merged boolean := coalesce((p_filters ->> 'only_merged')::boolean, false);
  v_merged boolean := coalesce((p_filters ->> 'include_merged')::boolean, false) or coalesce((p_filters ->> 'only_merged')::boolean, false);
  v_appt text[] := array(select jsonb_array_elements_text(p_filters -> 'appointment'));
  v_mine_roles text[] := array(select jsonb_array_elements_text(p_filters -> 'mine_roles'));
  v_day_start timestamptz := date_trunc('day', now() at time zone 'Asia/Ho_Chi_Minh') at time zone 'Asia/Ho_Chi_Minh';
  v_day_end timestamptz := (date_trunc('day', now() at time zone 'Asia/Ho_Chi_Minh') + interval '1 day') at time zone 'Asia/Ho_Chi_Minh';
  v_result jsonb;
begin
  if v_scope is null then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền xem danh sách cơ hội.');
  end if;
  -- Luật Group By nhiều cấp (mig 890, mở rộng mig 893): số cấp tối đa lấy từ tham số list_group_by_max_levels; cấm nhóm theo tên, SĐT; trường ngày có mức gom.
  perform app.assert_group_by_fields(p_fields, array['stage', 'substage', 'source_type', 'source', 'channel', 'study_mode', 'campaign', 'owner', 'supporter', 'branch', 'record_status', 'school', 'student_birth_year', 'need', 'self_rating', 'skip_reason', 'origin', 'info_missing', 'created_at', 'next_appointment_at', 'assigned_at', 'updated_at', 'stage_changed_at', 'last_activity_at', 'external_order_closed_on', 'test_at', 'test_status', 'test_level'], array['created_at', 'next_appointment_at', 'assigned_at', 'updated_at', 'stage_changed_at', 'last_activity_at', 'external_order_closed_on', 'test_at'], p_date_levels);
  with f as not materialized (
    select o.*
      from app.opportunity o
     where (v_scope = 'TOAN_HE_THONG' or (cardinality(v_my_branches) = 1 and o.branch_id = v_my_branches[1] or cardinality(v_my_branches) > 1 and o.branch_id = any (v_my_branches)))
       and (case when v_only_merged then o.record_status = 'DA_GOP'
             else (v_merged or o.record_status = 'DANG_DUNG'
                   or (v_q is not null and o.code = upper(btrim(p_filters ->> 'q')))) end)
       and (v_q is null or o.search_text like '%' || v_q || '%')
       and (cardinality(v_stage) = 0 or o.stage_code = any (v_stage))
       and (cardinality(v_substage) = 0 or o.substage_code = any (v_substage))
       and (cardinality(v_type) = 0 or o.source_type_code = any (v_type))
       and (cardinality(v_source) = 0 or o.source_code = any (v_source))
       and (cardinality(v_channel) = 0 or o.channel_code = any (v_channel))
       and (cardinality(v_study_mode) = 0 or o.study_mode_code = any (v_study_mode))
       and (v_campaign is null or o.campaign_id = v_campaign)
       and (v_branch is null or o.branch_id = v_branch)
       and (v_owner is null or o.owner_id = v_owner)
       -- Bộ lọc của dòng nhóm (mig 891) áp luôn cho số đếm: người hỗ trợ, trạng thái bản ghi, trường, năm sinh, nhu cầu, giá trị trống.
       and (v_supporter is null or o.supporter_id = v_supporter)
       and (cardinality(v_record_status) = 0 or o.record_status = any (v_record_status))
       and (v_school is null or btrim((app.opp_first(o.id)).school) = v_school)
       and (v_need is null or btrim(o.need) = v_need)
       and (v_birth_year is null or (app.opp_first(o.id)).birth_year = v_birth_year)
       and ('substage' <> all (v_empty) or coalesce(o.substage_code, '') = '')
       and ('channel' <> all (v_empty) or coalesce(o.channel_code, '') = '')
       and ('study_mode' <> all (v_empty) or coalesce(o.study_mode_code, '') = '')
       and ('campaign' <> all (v_empty) or o.campaign_id is null)
       and ('supporter' <> all (v_empty) or o.supporter_id is null)
       and ('school' <> all (v_empty) or coalesce(btrim((app.opp_first(o.id)).school), '') = '')
       and ('need' <> all (v_empty) or coalesce(btrim(o.need), '') = '')
       and ('student_birth_year' <> all (v_empty) or (app.opp_first(o.id)).birth_year is null)
       and (not v_extra or app.opp_extra_match(o, p_filters)) -- mig 893: mốc, phiếu test, chứa chữ, học lực, lý do bỏ test...
       and (not v_mine or o.owner_id = auth.uid())
       and (not v_support_mine or o.supporter_id = auth.uid())
       and (cardinality(v_mine_roles) = 0
        or ('OWNER' = any (v_mine_roles) and o.owner_id = auth.uid())
        or ('SUPPORT' = any (v_mine_roles) and o.supporter_id = auth.uid()))
       and (v_parent is null or o.parent_id = v_parent)
       and (v_lead is null or o.lead_id = v_lead)
       and (not coalesce((p_filters ->> 'direct_only')::boolean, false) or o.lead_id is null)
       and (v_from is null or o.created_at >= v_from)
       and (v_to is null or o.created_at < v_to)
       and (v_next_from is null or o.next_appointment_at >= v_next_from)
       and (v_next_to is null or o.next_appointment_at < v_next_to)
       and (v_next_before is null or o.next_appointment_at < v_next_before)
       and (not v_no_appt or o.next_appointment_at is null)
       and (cardinality(v_appt) = 0
        or ('OVERDUE' = any (v_appt) and o.next_appointment_at < v_day_start)
        or ('TODAY' = any (v_appt) and o.next_appointment_at >= v_day_start and o.next_appointment_at < v_day_end)
        or ('UPCOMING' = any (v_appt) and o.next_appointment_at >= v_day_end)
        or ('NONE' = any (v_appt) and o.next_appointment_at is null))
  ),
  v as (
    select to_jsonb(x) as j
      from (select f.stage_code as stage, f.substage_code as substage, f.source_type_code as source_type, f.source_code as source,
                   f.channel_code as channel, f.study_mode_code as study_mode, f.campaign_id::text as campaign, f.owner_id::text as owner,
                   f.supporter_id::text as supporter, f.branch_id::text as branch, f.record_status as record_status,
                   -- Trường học, năm sinh nằm ở em đầu (app.opp_first), chỉ tính khi nhóm theo chúng.
                   case when 'school' = any (p_fields) then (app.opp_first(f.id)).school end as school,
                   case when 'student_birth_year' = any (p_fields) then (app.opp_first(f.id)).birth_year::text end as student_birth_year, f.need as need, f.created_at as created_at,
                   f.next_appointment_at as next_appointment_at, f.assigned_at as assigned_at, f.updated_at as updated_at,
                   f.stage_changed_at as stage_changed_at, f.last_activity_at as last_activity_at,
                   f.external_order_closed_on as external_order_closed_on, f.skip_reason_code as skip_reason,
                   case when f.lead_id is null then 'DIRECT' else 'LEAD' end as origin, f.student_info_missing::text as info_missing,
                   -- Học lực (em đầu) và phiếu test mới nhất: chỉ tính khi nhóm theo chúng.
                   case when 'self_rating' = any (p_fields) then nullif(btrim((app.opp_first(f.id)).self_rating), '') end as self_rating,
                   case when 'test_at' = any (p_fields) then (app.opp_latest_test(f.id)).scheduled_at end as test_at,
                   case when 'test_status' = any (p_fields) then (app.opp_latest_test(f.id)).status_code end as test_status,
                   case when 'test_level' = any (p_fields) then (app.opp_latest_test(f.id)).suggested_level_code end as test_level
              from f) x
  ),
  grouped as (
    select app.group_key_values(v.j, p_fields, p_date_levels) as ks, count(*) as n from v group by 1
  )
  select app.group_counts_result('OPPORTUNITY', p_fields, p_date_levels,
           coalesce(jsonb_agg(jsonb_build_object('ks', to_jsonb(g.ks), 'n', g.n)), '[]'::jsonb))
    into v_result
    from grouped g;
  return v_result;
end;
$function$;

revoke execute on function app.list_opportunities(jsonb, text, integer, integer), app.opportunity_board(jsonb, integer), app.export_opportunities(jsonb),
  app.opportunity_group_counts(jsonb, text[], jsonb) from public, anon;
grant execute on function app.list_opportunities(jsonb, text, integer, integer), app.opportunity_board(jsonb, integer), app.export_opportunities(jsonb),
  app.opportunity_group_counts(jsonb, text[], jsonb) to authenticated;

select set_config('hmt.migration', '', false);
