-- Việc 15.4 (Chat giao 17:53 21/12, số mig 920, chốt 3 câu 18:21; Q-92 anh chốt 21/12): xuất lead một cơ sở, một tháng cho Sheet
-- «HMT · Lead MKT 2027». Tab «Lead MKT Tmm-yyyy · CS4 (tự động)» do Apps Script (dongBoCs4) ghi đè mỗi giờ qua Edge Function sheet-export.
-- Làm gì:
--   (1) tham số sheet_export_branches: danh sách mã cơ sở được xuất (mặc định CS4);
--   (2) bảng app.sheet_export_log: nhật ký mỗi lần gọi (lúc, cơ sở, tháng, số dòng, kết quả); không ai ngoài service_role đọc, ghi;
--   (3) hàm con app.sheet_lead_contacts, app.sheet_lead_row: dựng 26 ô của một cơ hội theo khuôn Sheet;
--   (4) app.export_marketing_leads(mã cơ sở, tháng): CHỈ service_role gọi được (Edge Function), chỉ đọc nghiệp vụ, ghi một dòng nhật ký.
-- Không đổi ma trận quyền: không vai trò đăng nhập nào gọi được hàm này.
select set_config('hmt.migration', 'on', false);

-- (1) Tham số: mã cơ sở cách nhau bằng dấu phẩy. Cơ sở nhập tay trên Sheet (CS1, CS2, CS5, Online) không có ở đây.
insert into app.setting_def
  (key, name, value_type, unit, min_value, max_value, value, allow_branch_override, module, legacy_ref, description)
values
  ('sheet_export_branches', 'Cơ sở được xuất lead sang Sheet Lead MKT', 'TEXT', null, null, null, 'CS4', false, 'ADMIN', null,
   'Mã cơ sở cách nhau bằng dấu phẩy (ví dụ CS4,CS5). Chỉ các cơ sở này được Apps Script của Sheet «HMT · Lead MKT 2027» đọc qua Function sheet-export.')
on conflict (key) do nothing;

-- (2) Nhật ký mỗi lần gọi. Không có created_by: người gọi là Function (service_role), không phải người dùng.
create table app.sheet_export_log (
  id uuid primary key default gen_random_uuid(),
  created_at timestamptz not null default now(),
  branch_code text not null,
  month date not null,
  row_count integer not null default 0,
  ok boolean not null,
  error_code text
);
comment on table app.sheet_export_log is
  'Nhật ký xuất lead sang Sheet Lead MKT (mig 920): mỗi lần Apps Script gọi Function sheet-export ghi một dòng, kể cả lần bị từ chối.';
alter table app.sheet_export_log enable row level security;
revoke all on app.sheet_export_log from public, anon, authenticated;
-- Chỉ mục (lý do): xem nhật ký gần nhất theo thời gian khi soát lỗi đồng bộ.
create index sheet_export_log_created_idx on app.sheet_export_log (created_at desc);

-- (3a) Ba lần ghi nhận liên hệ đầu tiên gắn cơ hội (ghi chú có kênh và kết quả, chưa huỷ; mig 694), theo thời gian.
-- Mỗi ô: «dd/mm/yyyy hh:mi · Kênh · Kết quả: nội dung». Không đủ ba lần thì ô còn lại null.
create or replace function app.sheet_lead_contacts(p_opportunity_id uuid)
returns text[]
language sql
stable
security definer
set search_path = ''
as $$
  select array(
    select to_char(n.created_at at time zone 'Asia/Ho_Chi_Minh', 'DD/MM/YYYY HH24:MI')
             || ' · ' || coalesce(ch.name, n.contact_channel_code) || ' · ' || coalesce(rs.name, n.contact_result_code)
             || ': ' || n.body
      from app.note n
      left join app.catalog_item ch on ch.catalog_code = 'CONTACT_CHANNEL' and ch.code = n.contact_channel_code
      left join app.catalog_item rs on rs.catalog_code = 'CONTACT_RESULT' and rs.code = n.contact_result_code
     where n.entity_type = 'OPPORTUNITY' and n.entity_id = p_opportunity_id
       and n.contact_channel_code is not null and not n.is_cancelled
     order by n.created_at, n.id
     limit 3); -- allow-number: khuôn Sheet có đúng ba cột Liên hệ lần 1–3
$$;

-- (3b) 26 ô của một cơ hội, đúng thứ tự cột khuôn «MẪU Lead MKT (chuẩn)» (HMT.COT trong HMT_Lead_MKT_2027.gs).
-- Ngày: dd/mm/yyyy; thời điểm: dd/mm/yyyy hh:mi giờ Việt Nam. Giai đoạn, Nhóm con: «mã · tên» như hệ thống.
create or replace function app.sheet_lead_row(p_opportunity_id uuid)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select jsonb_build_array(
    o.code,                                                                                   -- 1 Mã lead = mã cơ hội
    to_char(o.created_at at time zone 'Asia/Ho_Chi_Minh', 'DD/MM/YYYY HH24:MI'),              -- 2 Ngày giờ nhận
    b.code,                                                                                   -- 3 Cơ sở
    st.name, sr.name, ch.name, cp.name,                                                       -- 4–7 Source, Channel, Medium, Campaign
    p.full_name, p.phone,                                                                     -- 8–9 Họ tên PH, SĐT PH
    f.full_name,                                                                              -- 10 Họ tên HS (em đầu)
    coalesce(gs.name, gt.name),                                                               -- 11 Khối
    f.birth_year::text, f.school,                                                             -- 12–13 Năm sinh HS, Trường
    wd.name, o.need,                                                                          -- 14–15 Phường/xã, Nhu cầu
    app.staff_display_name(o.owner_id),                                                       -- 16 Người phụ trách
    o.stage_code || ' · ' || sg.name,                                                         -- 17 Giai đoạn
    case when o.substage_code is not null then o.substage_code || ' · ' || sb.name end,       -- 18 Nhóm con / Lý do
    c.v[1], c.v[2], c.v[3],                                                                   -- 19–21 Liên hệ lần 1–3 -- allow-number: ba ô Liên hệ của khuôn Sheet
    to_char(t1.scheduled_at at time zone 'Asia/Ho_Chi_Minh', 'DD/MM/YYYY HH24:MI'),           -- 22 Ngày hẹn test
    to_char(t2.completed_at at time zone 'Asia/Ho_Chi_Minh', 'DD/MM/YYYY'),                   -- 23 Ngày test
    to_char(coalesce((so.approved_at at time zone 'Asia/Ho_Chi_Minh')::date,
                     case when o.substage_code = 'L8D' then o.external_order_closed_on end), 'DD/MM/YYYY'), -- 24 Ngày chốt
    nt.body,                                                                                  -- 25 Ghi chú (ghi chú thường mới nhất)
    null)                                                                                     -- 26 Cảnh báo: Sheet tự tính
    from app.opportunity o
    join app.branch b on b.id = o.branch_id
    left join app.parent p on p.id = o.parent_id
    left join app.catalog_item st on st.catalog_code = 'SOURCE_TYPE' and st.code = o.source_type_code
    left join app.catalog_item sr on sr.catalog_code = 'SOURCE' and sr.code = o.source_code
    left join app.catalog_item ch on ch.catalog_code = 'SOURCE_CHANNEL' and ch.code = o.channel_code
    left join app.campaign cp on cp.id = o.campaign_id
    left join app.catalog_item sg on sg.catalog_code = 'OPP_STAGE' and sg.code = o.stage_code
    left join app.catalog_item sb on sb.catalog_code = 'OPP_SUBSTAGE' and sb.code = o.substage_code
    left join app.catalog_item wd on wd.catalog_code = 'WARD' and wd.code = p.ward_code
    left join lateral (select v.* from app.prospect_student_v v where v.opportunity_id = o.id order by v.position limit 1) f on true
    left join app.student s on s.id = f.student_id
    left join app.catalog_item gs on gs.catalog_code = 'GRADE' and gs.code = 'K' || lpad(s.grade::text, 2, '0') -- allow-number: mã khối K02..K12 hai chữ số
    -- Ngày hẹn test: phiếu test đầu tiên (theo lúc tạo) chưa huỷ.
    left join lateral (select t.scheduled_at, t.grade_code from app.student_test t
                        where t.opportunity_id = o.id and t.status_code <> 'CANCELLED'
                        order by t.created_at, t.id limit 1) t1 on true
    left join app.catalog_item gt on gt.catalog_code = 'GRADE' and gt.code = t1.grade_code
    -- Ngày test: phiếu Hoàn thành đầu tiên.
    left join lateral (select min(t.completed_at) as completed_at from app.student_test t
                        where t.opportunity_id = o.id and t.status_code in ('COMPLETED', 'COMPLETED_LEGACY')) t2 on true
    -- Ngày chốt: đơn đầu tiên đã duyệt (bỏ đơn đầu kỳ, đơn mẫu), không có thì ngày chốt đơn Sheet nếu L8D.
    left join lateral (select min(x.approved_at) as approved_at from app.sales_order x
                        where x.opportunity_id = o.id and x.status_code = 'DA_DUYET' and not x.is_opening and not x.is_demo) so on true
    left join lateral (select n.body from app.note n
                        where n.entity_type = 'OPPORTUNITY' and n.entity_id = o.id
                          and n.contact_channel_code is null and not n.is_cancelled
                        order by n.created_at desc, n.id desc limit 1) nt on true
    cross join lateral (select app.sheet_lead_contacts(o.id) as v) c
   where o.id = p_opportunity_id;
$$;

-- (4) app.export_marketing_leads(p_branch_code, p_month)
-- Ai gọi: CHỈ service_role (Edge Function sheet-export, đã kiểm khoá riêng). Vai trò đăng nhập không có quyền EXECUTE.
-- Đầu vào: mã cơ sở (CS4), tháng (ngày bất kỳ trong tháng). Kết quả: { branch_code, month, columns[26], rows[[26 ô]] }
-- hoặc { error: { code, message } } khi cơ sở không có trong tham số sheet_export_branches (trả chứ không raise để nhật ký còn lại).
-- Luật (Chat chốt 18:21 21/12):
--   - tab tháng = cơ hội tạo trong tháng (giờ VN), cơ hội mới (không tính cơ hội tái tục), bỏ cơ hội mẫu, đã gộp, cơ hội nạp từ Sheet;
--   - mỗi lần gọi ghi một dòng app.sheet_export_log.
create or replace function app.export_marketing_leads(p_branch_code text, p_month date)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_code text := upper(btrim(coalesce(p_branch_code, '')));
  v_allowed text[] := array(select upper(btrim(x)) from unnest(string_to_array(app.get_setting('sheet_export_branches'), ',')) x
                             where btrim(x) <> '');
  v_branch uuid;
  v_month date := date_trunc('month', p_month)::date;
  v_rows jsonb;
begin
  if p_month is null then
    perform app.raise_error('HMT_DAU_VAO_SAI', 'Thiếu tháng cần xuất.');
  end if;
  -- Luật: chỉ cơ sở có trong tham số sheet_export_branches.
  select b.id into v_branch from app.branch b where b.code = v_code;
  if v_branch is null or not (v_code = any (v_allowed)) then
    insert into app.sheet_export_log (branch_code, month, ok, error_code)
    values (left(v_code, 20), v_month, false, 'HMT_SHEET_CO_SO_KHONG_DUOC_XUAT'); -- allow-number: cắt mã cơ sở lạ cho gọn nhật ký
    return jsonb_build_object('error', jsonb_build_object(
      'code', 'HMT_SHEET_CO_SO_KHONG_DUOC_XUAT', 'message', 'Cơ sở này chưa được phép xuất sang Sheet.'));
  end if;

  -- Luật: cơ hội mới tạo trong tháng (giờ Việt Nam), đang dùng, không mẫu, không nạp từ Sheet; xếp theo lúc tạo.
  select coalesce(jsonb_agg(app.sheet_lead_row(o.id) order by o.created_at, o.id), '[]'::jsonb)
    into v_rows
    from app.opportunity o
   where o.branch_id = v_branch
     and o.created_at >= app.bckd_ts(v_month)
     and o.created_at < app.bckd_ts((v_month + interval '1 month')::date)
     and o.record_status = 'DANG_DUNG' and o.opportunity_kind = 'NEW'
     and not o.is_demo and o.imported_at is null;

  insert into app.sheet_export_log (branch_code, month, row_count, ok)
  values (v_code, v_month, jsonb_array_length(v_rows), true);

  return jsonb_build_object(
    'branch_code', v_code,
    'month', to_char(v_month, 'YYYY-MM'),
    'columns', jsonb_build_array('Mã lead', 'Ngày giờ nhận', 'Cơ sở', 'Source', 'Channel', 'Medium', 'Campaign',
      'Họ tên PH', 'SĐT PH', 'Họ tên HS', 'Khối', 'Năm sinh HS', 'Trường', 'Phường/xã', 'Nhu cầu', 'Người phụ trách',
      'Giai đoạn', 'Nhóm con / Lý do', 'Liên hệ lần 1', 'Liên hệ lần 2', 'Liên hệ lần 3', 'Ngày hẹn test', 'Ngày test',
      'Ngày chốt', 'Ghi chú', 'Cảnh báo'),
    'rows', v_rows);
end;
$$;

revoke all on function app.sheet_lead_contacts(uuid) from public, anon, authenticated;
revoke all on function app.sheet_lead_row(uuid) from public, anon, authenticated;
revoke all on function app.export_marketing_leads(text, date) from public, anon, authenticated;
grant execute on function app.export_marketing_leads(text, date) to service_role;

-- Chỉ mục (lý do): lọc cơ hội theo cơ sở + khoảng ngày tạo đã có (opportunity branch_id, created_at); ghi chú theo hồ sơ đã có
-- (note entity_type, entity_id); phiếu test, đơn theo cơ hội đã có. Không thêm chỉ mục nghiệp vụ.

select set_config('hmt.migration', '', false);
