-- Migration 935 (16.7, Chat 11:40 22/12): đối soát TỪNG DÒNG dữ liệu nạp bằng MÃ BĂM từng trường.
-- app.legacy_row_fingerprints(kind, co_so, muoi, sau, gioi_han): mỗi bản ghi nạp một dòng = mã băm mã cũ + mã băm TỪNG TRƯỜNG
-- (sha256 của muối | tên trường | giá trị đã chuẩn hoá). KHÔNG trả giá trị gốc, KHÔNG trả mã cũ (mã cũ cơ hội là SĐT, mã cũ học sinh có tên).
-- Script scripts/doi-soat/tung-dong.ts đọc file nạp NAP_*.xlsx, chuẩn hoá + băm Y HỆT (cùng luật app.legacy_canon), so từng trường.
--
-- Luật chung:
--   (1) Chỉ Admin (ADMIN XEM), như app.import_export_check (mig 870); phạm vi CO_SO chỉ cơ sở của mình (Chat 12:18: tránh lấy mã băm
--       SĐT cơ sở khác bằng muối tự chọn rồi dò ngược).
--   (2) Chỉ chạy khi app.deployment_env ghi STAGING, hoặc tham số legacy_fingerprint_enabled bật (để dùng trên bản chính khi nạp thật;
--       mặc định tắt). Không có dòng deployment_env = bản chính.
--   (3) Bắt buộc muối ≥ 16 ký tự: SĐT, năm sinh ít giá trị, không muối thì băm đoán ngược được.
--   (4) Một trường có thể có NHIỀU mã băm chấp nhận (mảng): SĐT chính và SĐT thứ hai; mục danh mục khớp theo tên, mã hoặc mã cũ
--       (cùng luật app.import_match_catalog); người phụ trách theo tên đăng nhập hoặc mã cũ. File khớp khi mã băm của nó nằm trong mảng.
--       Trường trống ở hệ thống: mảng rỗng.
--   (5) Phân trang theo mã băm mã cũ (≤ 500 dòng/lần), như mig 870.
-- Chuẩn hoá (app.legacy_canon), kiểu:
--   chu  : bỏ dấu, chữ thường, gộp khoảng trắng (app.normalize_person_name; giống cách hàm nạp so danh mục). Dùng cho danh mục, mã.
--   ten  : GIỮ DẤU (Unicode NFC), chữ thường, gộp khoảng trắng. Dùng cho họ tên: sai dấu phải ra LỆCH (Chat 12:18).
--   lich : lịch học dạng chuẩn «thứ HH:MM-HH:MM» (thứ ISO 1..7), sắp theo thứ rồi giờ, nối «;». DB dựng từ khung giờ đang dùng
--          (app.class_slot); script đọc chữ ở file theo cùng dạng app.import_parse_schedule; đọc không được thì CHƯA SO ĐƯỢC.
--   sdt  : chỉ chữ số; 84xxxxxxxxx → 0xxxxxxxxx; 9 số → thêm 0 đầu.
--   ngay : yyyy-mm-dd (10 ký tự đầu).
--   so   : số thập phân dấu chấm, không dấu phân nghìn, bỏ số 0 thừa (làm tròn 6 chữ số lẻ). Không đọc được số thì như chữ.
--   nam  : 4 chữ số đầu tiên.
-- Không so: đơn giá ghi danh (file nạp không có cột; script ghi rõ trong kết quả); doanh_so làm ở mig sau (chờ #1598).

select set_config('hmt.migration', 'on', false);

insert into app.setting_def
  (key, name, value_type, unit, min_value, max_value, value, allow_branch_override, module, legacy_ref, description)
values
  ('legacy_fingerprint_enabled', 'Cho xuất mã băm đối soát từng dòng ngoài staging', 'BOOL', null, null, null, 'false', false, 'ADMIN', null,
   'Bật khi cần đối soát từng dòng dữ liệu nạp trên bản chính (hàm chỉ đọc, chỉ Admin, chỉ trả mã băm có muối). Staging luôn chạy được. Mặc định tắt.');

-- Chuẩn hoá một giá trị theo kiểu (luật chuẩn hoá ở đầu tệp). Script TS làm Y HỆT; pgTAP và Vitest cùng kiểm một bộ ví dụ.
create or replace function app.legacy_canon(p_type text, p_value text)
returns text
language plpgsql
immutable
set search_path = ''
as $$
declare
  v text := nullif(btrim(coalesce(p_value, '')), '');
  d text;
begin
  if v is null then
    return null;
  end if;
  if p_type = 'ten' then
    return nullif(btrim(regexp_replace(lower(normalize(v, NFC) collate "und-x-icu"), '\s+', ' ', 'g')), '');
  elsif p_type = 'sdt' then
    d := regexp_replace(v, '[^0-9]', '', 'g');
    if d ~ '^84[0-9]{9}$' then
      return '0' || substr(d, 3); -- allow-number: 84 mã nước, 9 chữ số thuê bao
    elsif d ~ '^[0-9]{9}$' then
      return '0' || d;
    end if;
    return nullif(d, '');
  elsif p_type = 'ngay' then
    return substring(v from '^[0-9]{4}-[0-9]{2}-[0-9]{2}');
  elsif p_type = 'nam' then
    return substring(v from '[0-9]{4}');
  elsif p_type = 'so' then
    if replace(v, ',', '.') ~ '^-?[0-9]+(\.[0-9]+)?$' then
      return trim_scale(round(replace(v, ',', '.')::numeric, 6))::text; -- allow-number: 6 chữ số lẻ, đủ cho giờ và tiền
    end if;
  end if;
  return nullif(app.normalize_person_name(v), '');
end;
$$;

-- Mã băm của một giá trị đã chuẩn hoá: sha256(muối | trường | giá trị), chữ hex thường. Trống thì không băm.
create or replace function app.legacy_hash(p_salt text, p_field text, p_canon text)
returns text
language sql
immutable
set search_path = ''
as $$
  select case when p_canon is null then null
              else encode(sha256(convert_to(p_salt || '|' || p_field || '|' || p_canon, 'UTF8')), 'hex') end
$$;

-- Mảng mã băm chấp nhận của một trường (luật chung 4): chuẩn hoá từng giá trị, bỏ trống, bỏ trùng.
create or replace function app.legacy_hset(p_salt text, p_field text, p_type text, p_values text[])
returns jsonb
language sql
immutable
set search_path = ''
as $$
  select coalesce(jsonb_agg(distinct h), '[]'::jsonb)
    from (select app.legacy_hash(p_salt, p_field, app.legacy_canon(p_type, x)) h from unnest(p_values) x) t
   where h is not null
$$;

-- Giá trị chấp nhận của một mục danh mục: tên, mã, mã cũ (cùng luật app.import_match_catalog).
create or replace function app.legacy_catalog_values(p_catalog text, p_code text)
returns text[]
language sql
stable
set search_path = ''
as $$
  select coalesce((select array[c.name, c.code, c.legacy_ref] from app.catalog_item c
                    where c.catalog_code = p_catalog and c.code = p_code limit 1), array[p_code])
$$;

-- Loại hoc_sinh: họ tên, năm sinh, khối, SĐT phụ huynh (chính hoặc thứ hai), tên phụ huynh, cơ sở.
create or replace function app.legacy_fp_hoc_sinh(p_branch uuid, p_salt text, p_after text, p_limit integer)
returns table (ref text, h jsonb)
language sql
stable
set search_path = ''
as $$
  select s.k, jsonb_build_object(
           'ho_ten', app.legacy_hset(p_salt, 'ho_ten', 'ten', array[s.full_name]),
           'nam_sinh', app.legacy_hset(p_salt, 'nam_sinh', 'nam', array[s.birth_year::text]),
           'khoi', app.legacy_hset(p_salt, 'khoi', 'so', array[s.grade::text]),
           'sdt_ph', app.legacy_hset(p_salt, 'sdt_ph', 'sdt', array[p.phone, p.phone_2]),
           'ten_ph', app.legacy_hset(p_salt, 'ten_ph', 'ten', array[p.full_name]),
           'co_so', app.legacy_hset(p_salt, 'co_so', 'chu', array[b.code, b.name]))
    from (select x.*, app.legacy_hash(p_salt, 'ref', x.legacy_ref) k from app.student x
           where x.branch_id = p_branch and x.legacy_ref is not null
             and (p_after is null or app.legacy_hash(p_salt, 'ref', x.legacy_ref) > p_after)
           order by k limit p_limit) s
    join app.branch b on b.id = s.branch_id
    left join app.parent p on p.id = s.parent_id
   order by s.k
$$;

-- Loại lop: môn, khối, loại (nhóm/kèm riêng), phân loại, sĩ số tối đa, trạng thái (mở/đóng), số buổi đã học, ngày khai giảng, lịch học.
-- Trạng thái so theo NHÓM như hàm nạp (mig 927): file chỉ nhận chữ lớp mở/đóng; hệ thống NHAP, DA_DUYET = mở; DA_DONG, HUY = đóng.
create or replace function app.legacy_fp_lop(p_branch uuid, p_salt text, p_after text, p_limit integer)
returns table (ref text, h jsonb)
language sql
stable
set search_path = ''
as $$
  select c.k, jsonb_build_object(
           'mon', app.legacy_hset(p_salt, 'mon', 'chu', app.legacy_catalog_values('SUBJECT', c.subject_code)),
           'khoi', app.legacy_hset(p_salt, 'khoi', 'so', array[ltrim(substring(c.grade_code from '[0-9]+'), '0')]),
           'loai', app.legacy_hset(p_salt, 'loai', 'chu', array[case when c.class_type_code = 'LR' then 'rieng' else 'nhom' end]),
           'phan_loai', app.legacy_hset(p_salt, 'phan_loai', 'chu',
                          array[case when c.class_type_code = 'LR' then c.private_type_code else c.class_type_code end]),
           'si_so_toi_da', app.legacy_hset(p_salt, 'si_so_toi_da', 'so', array[c.max_students::text]),
           'trang_thai', app.legacy_hset(p_salt, 'trang_thai', 'chu',
                           array[case when c.status_code in ('DA_DONG', 'HUY') then 'dong' else 'mo' end]),
           'so_buoi_da_hoc', app.legacy_hset(p_salt, 'so_buoi_da_hoc', 'so', array[c.legacy_sessions_done::text]),
           'ngay_khai_giang', app.legacy_hset(p_salt, 'ngay_khai_giang', 'ngay', array[c.start_date::text]),
           'lich_hoc', app.legacy_hset(p_salt, 'lich_hoc', 'chu',
                         array[(select string_agg(format('%s %s-%s', sl.weekday, to_char(sl.start_time, 'HH24:MI'), to_char(sl.end_time, 'HH24:MI')),
                                                  ';' order by sl.weekday, sl.start_time, sl.end_time)
                                  from app.class_slot sl where sl.class_id = c.id and sl.is_active)]))
    from (select x.*, app.legacy_hash(p_salt, 'ref', x.legacy_ref) k from app.class x
           where x.branch_id = p_branch and x.legacy_ref is not null
             and (p_after is null or app.legacy_hash(p_salt, 'ref', x.legacy_ref) > p_after)
           order by k limit p_limit) c
   order by c.k
$$;

-- Loại ghi_danh: mã HS cũ, mã lớp cũ (lớp đang xếp; chưa xếp, ví dụ lớp đã đóng, thì mã lớp ghi ở dòng đối chiếu lúc nạp), trạng thái, giờ còn lại lúc nạp (dòng sổ giờ Đầu kỳ),
-- ngày vào lớp, học phí còn dư (opening_amount dòng đơn đầu kỳ; không có đơn thì 0).
create or replace function app.legacy_fp_ghi_danh(p_branch uuid, p_salt text, p_after text, p_limit integer)
returns table (ref text, h jsonb)
language sql
stable
set search_path = ''
as $$
  select e.k, jsonb_build_object(
           'ma_hs_cu', app.legacy_hset(p_salt, 'ma_hs_cu', 'chu', array[s.legacy_ref]),
           'ma_lop_cu', app.legacy_hset(p_salt, 'ma_lop_cu', 'chu', array[coalesce(cl.legacy_ref, k.class_legacy_ref)]),
           'trang_thai', app.legacy_hset(p_salt, 'trang_thai', 'chu', app.legacy_catalog_values('ENROLLMENT_STATUS', e.status_code)),
           'gio_con_lai', app.legacy_hset(p_salt, 'gio_con_lai', 'so',
                            array[coalesce((select sum(l.hours) from app.hour_ledger l where l.enrollment_id = e.id and l.entry_type = 'DAU_KY'), 0)::text]),
           'ngay_vao_lop', app.legacy_hset(p_salt, 'ngay_vao_lop', 'ngay', array[e.start_date::text]),
           'so_du', app.legacy_hset(p_salt, 'so_du', 'so',
                      array[coalesce((select l.opening_amount from app.sales_order_line l where l.id = e.order_line_id), 0)::text]))
    from (select x.*, app.legacy_hash(p_salt, 'ref', x.legacy_ref) k from app.enrollment x
           where x.branch_id = p_branch and x.legacy_ref is not null
             and (p_after is null or app.legacy_hash(p_salt, 'ref', x.legacy_ref) > p_after)
           order by k limit p_limit) e
    join app.student s on s.id = e.student_id
    left join app.legacy_enrollment_check k on k.enrollment_id = e.id
    left join lateral (select c.legacy_ref from app.enrollment_class ec join app.class c on c.id = ec.class_id
                        where ec.enrollment_id = e.id order by ec.start_date desc, ec.created_at desc limit 1) cl on true
   order by e.k
$$;

-- Loại co_hoi: ngày tạo (ngày gốc), cơ sở, loại nguồn, nguồn, kênh, giai đoạn, nhóm con, người phụ trách (tên đăng nhập hoặc mã cũ),
-- SĐT phụ huynh (chính hoặc thứ hai), tên các em và năm sinh (nối «;» theo vị trí), ngày chốt L8D.
create or replace function app.legacy_fp_co_hoi(p_branch uuid, p_salt text, p_after text, p_limit integer)
returns table (ref text, h jsonb)
language sql
stable
set search_path = ''
as $$
  select o.k, jsonb_build_object(
           'ngay_tao', app.legacy_hset(p_salt, 'ngay_tao', 'ngay', array[o.legacy_created_at::text]),
           'co_so', app.legacy_hset(p_salt, 'co_so', 'chu', array[b.code, b.name]),
           'nguon_goc', app.legacy_hset(p_salt, 'nguon_goc', 'chu', app.legacy_catalog_values('SOURCE_TYPE', o.source_type_code)),
           'nguon', app.legacy_hset(p_salt, 'nguon', 'chu', app.legacy_catalog_values('SOURCE', o.source_code)),
           'medium', app.legacy_hset(p_salt, 'medium', 'chu',
                       case when o.channel_code is null then array[]::text[] else app.legacy_catalog_values('SOURCE_CHANNEL', o.channel_code) end),
           'giai_doan', app.legacy_hset(p_salt, 'giai_doan', 'chu', array[o.stage_code]),
           'nhom_con', app.legacy_hset(p_salt, 'nhom_con', 'chu', array[o.substage_code]),
           'nguoi_phu_trach', app.legacy_hset(p_salt, 'nguoi_phu_trach', 'chu', array[ua.username, ua.legacy_ref]),
           'sdt_ph', app.legacy_hset(p_salt, 'sdt_ph', 'sdt', array[p.phone, p.phone_2]),
           'ten_hs', app.legacy_hset(p_salt, 'ten_hs', 'ten', array[em.ten]),
           'nam_sinh', app.legacy_hset(p_salt, 'nam_sinh', 'chu', array[em.nam]),
           'ngay_chot', app.legacy_hset(p_salt, 'ngay_chot', 'ngay', array[o.external_order_closed_on::text]))
    from (select x.*, app.legacy_hash(p_salt, 'ref', x.legacy_ref) k from app.opportunity x
           where x.branch_id = p_branch and x.legacy_ref is not null
             and (p_after is null or app.legacy_hash(p_salt, 'ref', x.legacy_ref) > p_after)
           order by k limit p_limit) o
    join app.branch b on b.id = o.branch_id
    left join app.parent p on p.id = o.parent_id
    left join app.user_account ua on ua.id = o.owner_id
    left join lateral (select string_agg(coalesce(app.legacy_canon('ten', ps.full_name), ''), ';' order by ps.position) ten,
                              string_agg(coalesce(ps.birth_year::text, ''), ';' order by ps.position) nam
                         from app.prospect_student ps where ps.opportunity_id = o.id) em on true
   order by o.k
$$;

-- Hàm chính (gọi qua rpc). Trả {kind, co_so, rows: [{ref: băm mã cũ, h: {trường: [mã băm]}}], next_after, con_nua} (cùng kiểu trang mig 870).
create or replace function app.legacy_row_fingerprints(
  p_kind text, p_branch_code text, p_salt text, p_after text default null, p_limit integer default 500) -- allow-number: trần trang như mig 870
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_kind text := lower(btrim(coalesce(p_kind, '')));
  v_branch uuid;
  v_limit integer := least(greatest(coalesce(p_limit, 500), 1), 500); -- allow-number: trần trang như mig 870
  v_rows jsonb;
  v_last text;
  v_more boolean;
begin
  -- Luật quyền: chỉ Admin.
  if not app.has_permission('ADMIN', 'XEM') then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Chỉ quản trị viên xuất mã băm đối soát.');
  end if;
  select id into v_branch from app.branch where code = upper(btrim(coalesce(p_branch_code, '')));
  if v_branch is null then
    perform app.raise_error('HMT_KHONG_TIM_THAY', 'Không tìm thấy cơ sở.');
  end if;
  -- Luật phạm vi: quản trị phạm vi cơ sở chỉ lấy mã băm của cơ sở mình.
  if not app.can_see_branch('ADMIN', 'XEM', v_branch) then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn chỉ xuất mã băm đối soát của cơ sở mình.');
  end if;
  -- Luật môi trường: staging, hoặc tham số cho phép bật.
  if not coalesce((select e.env_code = 'STAGING' from app.deployment_env e), false)
     and not coalesce(app.get_setting('legacy_fingerprint_enabled', null)::boolean, false) then
    perform app.raise_error('HMT_DOI_SOAT_CHUA_BAT', 'Chưa bật đối soát từng dòng trên môi trường này (tham số legacy_fingerprint_enabled).');
  end if;
  -- Luật loại.
  if v_kind not in ('hoc_sinh', 'lop', 'ghi_danh', 'co_hoi') then
    perform app.raise_error('HMT_NAP_LOAI_SAI', 'Loại phải là hoc_sinh, lop, ghi_danh hoặc co_hoi (doanh_so làm ở mig sau).');
  end if;
  -- Luật muối.
  if p_salt is null or char_length(p_salt) < 16 then -- allow-number: độ dài tối thiểu của muối
    perform app.raise_error('HMT_NAP_SO_SAI', 'Cần chuỗi muối từ 16 ký tự để băm.');
  end if;

  -- Trang theo mã băm mã cũ: mỗi hàm con chỉ băm từng trường cho đúng các dòng của trang (tránh băm cả cơ sở mỗi lần gọi).
  with page as (
    select * from app.legacy_fp_hoc_sinh(v_branch, p_salt, p_after, v_limit + 1) where v_kind = 'hoc_sinh'
    union all select * from app.legacy_fp_lop(v_branch, p_salt, p_after, v_limit + 1) where v_kind = 'lop'
    union all select * from app.legacy_fp_ghi_danh(v_branch, p_salt, p_after, v_limit + 1) where v_kind = 'ghi_danh'
    union all select * from app.legacy_fp_co_hoi(v_branch, p_salt, p_after, v_limit + 1) where v_kind = 'co_hoi'),
  numbered as (
    select page.ref k, page.h, row_number() over (order by page.ref) rn from page)
  select coalesce(jsonb_agg(jsonb_build_object('ref', k, 'h', h) order by k) filter (where rn <= v_limit), '[]'::jsonb),
         max(k) filter (where rn <= v_limit), count(*) > v_limit
    into v_rows, v_last, v_more
    from numbered;

  return jsonb_build_object('kind', v_kind, 'co_so', upper(btrim(p_branch_code)), 'rows', v_rows,
                            'next_after', case when v_more then v_last end, 'con_nua', v_more);
end;
$$;

revoke execute on function app.legacy_canon(text, text), app.legacy_hash(text, text, text), app.legacy_hset(text, text, text, text[]),
  app.legacy_catalog_values(text, text), app.legacy_fp_hoc_sinh(uuid, text, text, integer), app.legacy_fp_lop(uuid, text, text, integer),
  app.legacy_fp_ghi_danh(uuid, text, text, integer), app.legacy_fp_co_hoi(uuid, text, text, integer),
  app.legacy_row_fingerprints(text, text, text, text, integer) from public, anon, authenticated;
grant execute on function app.legacy_row_fingerprints(text, text, text, text, integer) to authenticated;
-- Chuẩn hoá và băm là hàm thuần (không đọc bảng nào): cho gọi để người kiểm và pgTAP tự tính mã băm một giá trị.
grant execute on function app.legacy_canon(text, text), app.legacy_hash(text, text, text) to authenticated;

select set_config('hmt.migration', '', false);
