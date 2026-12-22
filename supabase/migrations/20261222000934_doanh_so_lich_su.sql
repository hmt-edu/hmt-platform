-- Mig 934 (Chat 11:38 22/12; Q-116 anh OK 11:38): DOANH SỐ LỊCH SỬ cho báo cáo khối kinh doanh.
-- Bối cảnh: dữ liệu cũ chỉ nạp ghi danh còn học (đơn đầu kỳ 0 đồng, mig 814), nên báo cáo doanh số các tháng trước khi dùng hệ thống bằng 0.
-- Anh OK nạp doanh số lịch sử từ file HỌC PHÍ từng cơ sở: tab «Lộ trình» (tổng học phí sau ưu đãi, ngày làm lộ trình, loại HS Mới/Cũ) và
-- tab «Tái phí» (số tiền, ngày lên).
-- Cách làm («kiểu tương đương» với loại đơn mới, thư Chat 11:38): BẢNG RIÊNG app.legacy_revenue, không thêm loại vào app.sales_order.
--   Lý do: một đơn có tiền mà không có đợt đóng, phiếu thu sẽ hiện thành công nợ ở mọi công thức công nợ, chiếm số dãy mã DH, hiện ở danh sách
--   đơn, Hồ sơ 360°, cổng phụ huynh, và phải chặn ở mọi đường trình, duyệt, huỷ, thu tiền. Bảng riêng không chạm những chỗ đó: không sinh ghi
--   danh, không sinh giờ, không đụng số dư, công nợ, phiếu thu; không có màn bán hàng nào đọc hay sửa bảng này.
-- Làm gì:
--   (1) Bảng app.legacy_revenue: mỗi dòng file cũ một dòng (mã dòng cũ duy nhất), có số tiền thật, ngày doanh số, cơ sở, học sinh, loại Mới/Tái tục.
--   (2) app.import_legacy_revenue(dòng, chạy thử?): chỉ Quản trị nạp; chạy thử không ghi; chạy lại không nhân đôi (theo mã dòng cũ).
--   (3) app.bckd_orders, app.bckd_lines (mig 917): cộng dòng lịch sử như một đơn bán đã duyệt một dòng ghi danh. Mọi chỉ số đi qua hai hàm này
--       tính luôn doanh số lịch sử: M01 doanh số (theo loại, khối; nhân viên và nguồn: trống), M02 HS mới, M03 DS trên HS mới (AOV), chuỗi
--       12 tháng, luỹ kế theo ngày, T1 theo cơ sở (mig 921), «Tỉ lệ chốt sau test» (app.bckd_hs_new). M04 chiết khấu không đổi (dòng lịch sử
--       không có giá gốc). Không áp: cohort (mig 919, theo cơ hội), tái tục theo phiếu (mig 918, 929), nhân viên (mig 925; dòng lịch sử
--       không có nhân viên), view doanh số mig 912.
-- Chỉ mục: legacy_revenue (branch_id, revenue_on) cho báo cáo lọc cơ sở + kỳ; legacy_ref (apply_standard) cho chạy lại; student_id (khoá ngoại).

-- ---------------------------------------------------------------------------
-- 1. Bảng
-- ---------------------------------------------------------------------------
create table app.legacy_revenue (
  id uuid primary key default gen_random_uuid(),
  -- Mã dòng cũ (tab + số dòng của file HỌC PHÍ): khoá chạy lại, không trùng.
  legacy_ref text not null unique,
  branch_id uuid not null references app.branch (id),
  student_id uuid not null references app.student (id),
  -- Ngày doanh số (giờ Việt Nam): ngày làm lộ trình (tab Lộ trình) hoặc ngày lên (tab Tái phí). Báo cáo coi là ngày duyệt đơn.
  revenue_on date not null,
  amount bigint not null check (amount > 0),
  -- Loại như sale_kind của báo cáo (mig 917): MOI = học sinh mới, TAI_TUC = học sinh cũ / tái phí.
  sale_kind text not null check (sale_kind in ('MOI', 'TAI_TUC')),
  subject_code text,
  -- Khối chụp lúc nạp (chiều khối của M01): cột khoi của file, không có thì khối của học sinh lúc nạp.
  grade_code text,
  created_at timestamptz not null default now(),
  created_by uuid,
  updated_at timestamptz not null default now(),
  updated_by uuid
);
comment on table app.legacy_revenue is 'Doanh số lịch sử nạp từ file HỌC PHÍ cũ (Q-116), chỉ cho báo cáo kinh doanh. Không phải đơn: không ghi danh, giờ, công nợ, phiếu thu. Ghi chỉ qua app.import_legacy_revenue.';
-- Chỉ mục (lý do): báo cáo lọc theo cơ sở và kỳ (app.bckd_orders, app.bckd_lines).
create index legacy_revenue_branch_day_idx on app.legacy_revenue (branch_id, revenue_on);
-- Chỉ mục (lý do): khoá ngoại học sinh.
create index legacy_revenue_student_idx on app.legacy_revenue (student_id);
select app.apply_standard('app.legacy_revenue');

-- RLS: chỉ Quản trị đọc thẳng (xem lại dữ liệu đã nạp); báo cáo đọc qua hàm security definer. Không ai ghi thẳng.
alter table app.legacy_revenue enable row level security;
revoke all on app.legacy_revenue from public, anon, authenticated;
create policy legacy_revenue_read on app.legacy_revenue for select to authenticated
  using ((select app.has_permission('ADMIN', 'XEM')));
grant select on app.legacy_revenue to authenticated;

-- ---------------------------------------------------------------------------
-- 2. Nạp một dòng
-- ---------------------------------------------------------------------------
-- Làm gì: kiểm và (khi không chạy thử) ghi một dòng doanh số lịch sử. Ai gọi: app.import_legacy_revenue (nội bộ).
-- Đầu vào: {ma_dong_cu, co_so, hoc_sinh_ma_cu, ngay (yyyy-mm-dd), so_tien_dong, loai (MOI|TAI_TUC), mon?, khoi?}.
-- Kết quả: {status TAO|DOI|GIU, amount}. Lỗi có mã.
create or replace function app.import_legacy_revenue_one(p_row jsonb, p_dry boolean)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_ref text := app.import_txt(p_row, 'ma_dong_cu');
  v_branch_code text := app.import_txt(p_row, 'co_so');
  v_student_ref text := app.import_txt(p_row, 'hoc_sinh_ma_cu');
  v_kind text := upper(app.import_txt(p_row, 'loai'));
  v_subject text := app.import_txt(p_row, 'mon');
  v_grade text := app.import_txt(p_row, 'khoi');
  v_day date;
  v_money numeric;
  v_branch uuid;
  st app.student;
  r app.legacy_revenue;
begin
  -- Luật mã dòng cũ: bắt buộc, là khoá chạy lại.
  if v_ref is null or v_branch_code is null or v_student_ref is null or v_kind is null then
    perform app.raise_error('HMT_NAP_THIEU_COT', 'Thiếu một trong các cột ma_dong_cu, co_so, hoc_sinh_ma_cu, loai.');
  end if;
  -- Luật loại: Mới hoặc Tái tục (cột Loại HS của tab Lộ trình; tab Tái phí luôn Tái tục).
  if v_kind not in ('MOI', 'TAI_TUC') then
    perform app.raise_error('HMT_NAP_LOAI_SAI', 'Cột loai phải là MOI hoặc TAI_TUC.');
  end if;
  -- Luật ngày: ngày làm lộ trình / ngày lên, dạng yyyy-mm-dd.
  v_day := app.import_date(p_row, 'ngay');
  -- Luật số tiền: đồng nguyên, lớn hơn 0 (dòng 0 đồng không phải doanh số).
  v_money := app.import_num(p_row, 'so_tien_dong');
  if v_money <> trunc(v_money) or v_money <= 0 then
    perform app.raise_error('HMT_NAP_TIEN_SAI', 'Cột so_tien_dong phải là số tiền đồng nguyên, lớn hơn 0.');
  end if;
  -- Luật cơ sở: mã cơ sở có thật.
  select id into v_branch from app.branch where code = v_branch_code;
  if v_branch is null then
    perform app.raise_error('HMT_NAP_CO_SO_SAI', 'Không có cơ sở theo cột co_so.');
  end if;
  -- Luật học sinh: khớp mã cũ đã nạp, cùng cơ sở với dòng.
  select * into st from app.student where legacy_ref = v_student_ref order by created_at, id limit 1;
  if st.id is null then
    perform app.raise_error('HMT_NAP_HOC_SINH_CHUA_CO', 'Không tìm thấy học sinh theo hoc_sinh_ma_cu. Nạp tab Học sinh trước.');
  end if;
  if st.branch_id is distinct from v_branch then
    perform app.raise_error('HMT_NAP_KHAC_CO_SO', 'Học sinh thuộc cơ sở khác với cột co_so.');
  end if;
  -- Luật môn (tuỳ chọn): mã môn trong danh mục.
  if v_subject is not null and not exists (select from app.catalog_item i where i.catalog_code = 'SUBJECT' and i.code = v_subject) then
    perform app.raise_error('HMT_NAP_MON_SAI', 'Cột mon không có trong danh mục Môn.');
  end if;
  -- Luật khối: cột khoi (số khối) nếu có, không thì khối của học sinh lúc nạp; mã khối hai chữ số như mig 931.
  v_grade := case when v_grade is not null then 'K' || lpad(v_grade, 2, '0') -- allow-number: độ rộng 2 chữ số của mã khối
                  when st.grade is not null then 'K' || lpad(st.grade::text, 2, '0') end; -- allow-number: độ rộng 2 chữ số của mã khối
  if v_grade is not null and not exists (select from app.catalog_item i where i.catalog_code = 'PRODUCT_GRADE' and i.code = v_grade) then
    perform app.raise_error('HMT_NAP_KHOI_SAI', 'Cột khoi không có trong danh mục Khối.');
  end if;

  -- Luật chạy lại: cùng mã dòng cũ thì không thêm dòng; số giống hệt → GIU, khác → DOI (sửa file nguồn rồi nạp lại).
  select * into r from app.legacy_revenue where legacy_ref = v_ref;
  if r.id is not null then
    if r.branch_id = v_branch and r.student_id = st.id and r.revenue_on = v_day and r.amount = v_money::bigint
       and r.sale_kind = v_kind and r.subject_code is not distinct from v_subject and r.grade_code is not distinct from v_grade then
      return jsonb_build_object('status', 'GIU', 'amount', r.amount);
    end if;
    if not p_dry then
      update app.legacy_revenue
         set branch_id = v_branch, student_id = st.id, revenue_on = v_day, amount = v_money::bigint, sale_kind = v_kind,
             subject_code = v_subject, grade_code = v_grade
       where id = r.id;
    end if;
    return jsonb_build_object('status', 'DOI', 'amount', v_money::bigint);
  end if;
  if not p_dry then
    insert into app.legacy_revenue (legacy_ref, branch_id, student_id, revenue_on, amount, sale_kind, subject_code, grade_code)
    values (v_ref, v_branch, st.id, v_day, v_money::bigint, v_kind, v_subject, v_grade);
  end if;
  return jsonb_build_object('status', 'TAO', 'amount', v_money::bigint);
end;
$$;
revoke execute on function app.import_legacy_revenue_one(jsonb, boolean) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- 3. Nạp cả tệp
-- ---------------------------------------------------------------------------
-- Làm gì: chạy app.import_legacy_revenue_one cho từng dòng, mỗi dòng một giao dịch con (dòng lỗi không làm hỏng dòng khác).
-- Ai gọi: chỉ Quản trị (ADMIN · Tạo, như nạp dữ liệu cũ), qua rpc.
-- Đầu vào: p_rows mảng dòng (tối đa import_max_rows; khoá row = số dòng trong file để báo lỗi), p_dry (mặc định true = chạy thử, không ghi).
-- Kết quả: {dry, total, tao, doi, giu, loi, amount (tổng tiền dòng không lỗi), rows: [{row, status TAO|DOI|GIU|LOI, amount, error_code,
--   message}]}. Không trả mã cũ, tên, SĐT.
create or replace function app.import_legacy_revenue(p_rows jsonb, p_dry boolean default true)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_max integer := app.get_setting_int('import_max_rows');
  v_row jsonb;
  v_i integer := 0;
  v_rown integer;
  v_one jsonb;
  v_rows jsonb := '[]'::jsonb;
  v_tao integer := 0;
  v_doi integer := 0;
  v_giu integer := 0;
  v_loi integer := 0;
  v_amount bigint := 0;
  v_hint text;
  v_msg text;
begin
  -- Luật: chỉ Quản trị nạp.
  if not app.has_permission('ADMIN', 'TAO') then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Chỉ quản trị viên được nạp doanh số lịch sử.');
  end if;
  if jsonb_typeof(p_rows) is distinct from 'array' or jsonb_array_length(p_rows) = 0 then
    perform app.raise_error('HMT_THIEU_THONG_TIN', 'Chưa có dòng nào.');
  end if;
  if jsonb_array_length(p_rows) > v_max then
    perform app.raise_error('HMT_QUA_NHIEU_DONG', format('Có %s dòng, tối đa %s dòng mỗi lần.', jsonb_array_length(p_rows), v_max));
  end if;
  for v_row in select value from jsonb_array_elements(p_rows) loop
    v_i := v_i + 1;
    v_rown := case when jsonb_typeof(v_row) = 'object' and (v_row ->> 'row') ~ '^[0-9]{1,9}$' then (v_row ->> 'row')::integer else v_i end;
    begin
      v_one := app.import_legacy_revenue_one(v_row, coalesce(p_dry, true));
      case v_one ->> 'status'
        when 'TAO' then v_tao := v_tao + 1;
        when 'DOI' then v_doi := v_doi + 1;
        else v_giu := v_giu + 1;
      end case;
      v_amount := v_amount + (v_one ->> 'amount')::bigint;
      v_rows := v_rows || jsonb_build_array(v_one || jsonb_build_object('row', v_rown, 'error_code', null, 'message', null));
    exception when others then
      get stacked diagnostics v_hint = pg_exception_hint, v_msg = message_text;
      v_loi := v_loi + 1;
      v_rows := v_rows || jsonb_build_array(jsonb_build_object('row', v_rown, 'status', 'LOI', 'amount', null,
        'error_code', case when v_hint like 'HMT\_%' then v_hint else 'HMT_LOI_KHAC' end,
        'message', case when v_hint like 'HMT\_%' then v_msg else 'Lỗi không xác định ở dòng này.' end));
    end;
  end loop;
  return jsonb_build_object('dry', coalesce(p_dry, true), 'total', v_i, 'tao', v_tao, 'doi', v_doi, 'giu', v_giu, 'loi', v_loi,
                            'amount', v_amount, 'rows', v_rows);
end;
$$;
revoke execute on function app.import_legacy_revenue(jsonb, boolean) from public, anon;
grant execute on function app.import_legacy_revenue(jsonb, boolean) to authenticated;

-- ---------------------------------------------------------------------------
-- 4. Báo cáo: sự kiện doanh số cộng dòng lịch sử. Thân phần đơn giữ nguyên mig 917; thêm nhánh «Mig 934» cuối.
-- Luật Q-116: dòng lịch sử tính như đơn bán Đã duyệt một dòng ghi danh, ngày duyệt = ngày doanh số, loại theo file (MOI / TAI_TUC);
--   không có nhân viên, nguồn; đã thu = 0 (không có phiếu thu); không bao giờ huỷ (không có sự kiện −1). Đơn đầu kỳ 0 đồng vẫn bỏ như cũ.
-- ---------------------------------------------------------------------------
create or replace function app.bckd_orders(p_from date, p_to date, p_branches uuid[])
returns table (order_id uuid, branch_id uuid, event_on date, sign integer, sale_kind text, staff_id uuid, source_code text,
               total_amount bigint, paid_amount bigint, line_count integer)
language sql
stable
security definer
set search_path = ''
as $$
  with ev as (
    select o.id, o.branch_id, (o.approved_at at time zone 'Asia/Ho_Chi_Minh')::date as event_on, 1 as sign
      from app.sales_order o
     where o.approved_at >= app.bckd_ts(p_from) and o.approved_at < app.bckd_ts(p_to + 1)
       and o.status_code in ('DA_DUYET', 'HUY') and o.branch_id = any (p_branches)
    union all
    select o.id, o.branch_id, (o.cancelled_at at time zone 'Asia/Ho_Chi_Minh')::date, -1
      from app.sales_order o
     where o.cancelled_at >= app.bckd_ts(p_from) and o.cancelled_at < app.bckd_ts(p_to + 1)
       and o.status_code = 'HUY' and o.approved_at is not null and o.branch_id = any (p_branches))
  select o.id, ev.branch_id, ev.event_on, ev.sign,
         case when o.renewal_ticket_id is not null then 'TAI_TUC'
              when exists (select from app.sales_order_line l
                             join app.enrollment e on e.student_id = l.student_id and e.order_id is distinct from o.id
                             left join app.sales_order eo on eo.id = e.order_id
                            where l.order_id = o.id and l.line_kind = 'ENROL' and l.student_id is not null
                              and e.created_at < o.approved_at
                              and (eo.id is null or (eo.status_code <> 'HUY' and not eo.is_demo))) then 'TAI_TUC_NGOAI'
              else 'MOI' end,
         coalesce(op.owner_id, t.owner_id), op.source_code, o.total_amount,
         case when ev.sign = 1 then coalesce((select sum(r.amount) from app.receipt r
                                               where r.order_id = o.id and r.status_code = 'DA_DUYET' and not r.is_opening_debt), 0)::bigint
              else 0::bigint end,
         -- Đơn huỷ đã tắt is_live các dòng: vẫn đếm dòng của đơn huỷ để trừ đúng số học sinh.
         (select count(*)::int from app.sales_order_line l
           where l.order_id = o.id and l.line_kind = 'ENROL' and (l.is_live or o.status_code = 'HUY'))
    from ev
    join app.sales_order o on o.id = ev.id
    left join app.opportunity op on op.id = o.opportunity_id
    left join app.upsale_ticket t on t.id = o.renewal_ticket_id
   where not o.is_opening and not o.is_demo
  union all
  -- Mig 934 (Q-116): doanh số lịch sử, mỗi dòng một «đơn» một học sinh.
  select lr.id, lr.branch_id, lr.revenue_on, 1, lr.sale_kind, null::uuid, null::text, lr.amount, 0::bigint, 1
    from app.legacy_revenue lr
   where lr.revenue_on between p_from and p_to and lr.branch_id = any (p_branches);
$$;
revoke execute on function app.bckd_orders(date, date, uuid[]) from public, anon, authenticated;

-- Dòng ghi danh của các sự kiện doanh số. Thân phần đơn giữ nguyên mig 917; thêm nhánh «Mig 934».
-- Luật Q-116: dòng lịch sử có khối, tiền dòng = số tiền; gói «Doanh số lịch sử» (chiều gói của M03 tách riêng); giá gốc 0 nên không vào
--   M04 chiết khấu (M04 chỉ tính dòng giá gốc > 0); hình thức học trống.
create or replace function app.bckd_lines(p_from date, p_to date, p_branches uuid[])
returns table (branch_id uuid, sign integer, sale_kind text, staff_id uuid, grade_code text, package_code text, package_name text,
               delivery_mode_code text, gross_amount bigint, discount_amount bigint, line_total bigint)
language sql
stable
security definer
set search_path = ''
as $$
  select e.branch_id, e.sign, e.sale_kind, e.staff_id, l.grade_code, l.package_code, l.package_name, l.delivery_mode_code,
         l.gross_amount, l.discount_amount, l.line_total
    from app.bckd_orders(p_from, p_to, p_branches) e
    join app.sales_order o on o.id = e.order_id
    join app.sales_order_line l on l.order_id = e.order_id
   where l.line_kind = 'ENROL' and (l.is_live or o.status_code = 'HUY')
  union all
  -- Mig 934 (Q-116): doanh số lịch sử.
  select lr.branch_id, 1, lr.sale_kind, null::uuid, lr.grade_code, 'LICH_SU', 'Doanh số lịch sử', null::text, 0::bigint, 0::bigint, lr.amount
    from app.legacy_revenue lr
   where lr.revenue_on between p_from and p_to and lr.branch_id = any (p_branches);
$$;
revoke execute on function app.bckd_lines(date, date, uuid[]) from public, anon, authenticated;
