-- Migration 985 (Chat OK 22/12 22:26, LUAT-DOI mục 1.6): bổ sung đối soát TỪNG DÒNG bằng mã băm (mig 935, 941, 952) cho đủ cột cần rà.
-- Chỉ thêm, sửa hàm ĐỌC; không đổi bảng, không đổi dữ liệu. Ai gọi: như mig 935 (Admin, staging hoặc tham số legacy_fingerprint_enabled).
-- Chép bản mới nhất trên main (grep -i): legacy_fp_hoc_sinh (952), legacy_fp_ghi_danh (935), legacy_row_fingerprints (941).
--   (1) Học sinh thêm: ngay_sinh (đủ ngày), gioi_tinh, truong, ghi_chu (cột goal; có nhóm «Năm sinh ước theo khối»).
--   (2) Ghi danh: MỘT dòng mỗi mã ghi danh cũ, gộp hai nửa Đại/Hình (legacy_ref «…#DAI», «…#HINH», mig 959) về mã gốc của file.
--       Giờ và tiền của cặp CỘNG hai nửa (phải bằng file). ma_lop_cu là lớp của nửa Đại (hoặc lớp duy nhất), ma_lop_cu_2 là lớp nửa Hình.
--       Thêm: gio_du_kien, gio_da_hoc, gio_da_hoc_cu (số đã nạp ở dòng đối chiếu app.legacy_enrollment_check), bao_luu_tu, bao_luu_den
--       (app.enrollment_hold mới nhất), ngay_dung (ngày dừng hoặc ngày ra lớp đã đóng), ly_do_dung (danh mục STOP_REASON), mon.
--   (3) Loại mới phu_huynh: ho_ten, sdt, sdt_2, ho_ten_2, dia_chi, email, co_so.
--   (4) Loại mới so_du (tab 09_SODU): một dòng mỗi mã HS cũ: cong_no (đồng, dương), thu_thua (đồng), ngay_chot.
--   (5) app.legacy_rows_without_ref(cơ sở): đếm bản ghi KHÔNG có mã cũ theo từng bảng (chỉ số đếm). Sau dọn + nạp phải bằng 0:
--       chiều ngược của đối từng dòng (bản ghi trên staging không thuộc file nạp nào).
-- Chỉ mục: không thêm. Câu đọc theo branch_id, legacy_ref, enrollment_id (có sẵn: apply_standard, enrollment_hold_cover_idx, mig 935).

select set_config('hmt.migration', 'on', false);

-- (1) Học sinh (bản mig 952; thêm bốn trường cuối).
create or replace function app.legacy_fp_hoc_sinh(p_branch uuid, p_salt text, p_after text, p_limit integer)
returns table (ref text, h jsonb)
language sql
stable
set search_path = ''
as $$
  select s.k, jsonb_build_object(
           'ho_ten', app.legacy_hset(p_salt, 'ho_ten', 'ten', array[s.full_name]),
           'nam_sinh', app.legacy_hset(p_salt, 'nam_sinh', 'nam', array[s.birth_year::text]),
           'khoi', app.legacy_hset(p_salt, 'khoi', 'so', array[app.student_grade(s.birth_year, s.branch_id)::text]),
           'sdt_ph', app.legacy_hset(p_salt, 'sdt_ph', 'sdt', array[p.phone, p.phone_2]),
           'ten_ph', app.legacy_hset(p_salt, 'ten_ph', 'ten', array[p.full_name]),
           'co_so', app.legacy_hset(p_salt, 'co_so', 'chu', array[b.code, b.name]),
           -- Mig 985: ngày sinh đủ ngày; giới tính nhận mã (NAM, NU) hoặc chữ (Nam, Nữ); trường; ghi chú (cột goal).
           'ngay_sinh', app.legacy_hset(p_salt, 'ngay_sinh', 'ngay', array[s.birth_date::text]),
           'gioi_tinh', app.legacy_hset(p_salt, 'gioi_tinh', 'chu',
                          array[s.gender, case s.gender when 'NAM' then 'Nam' when 'NU' then 'Nữ' end]),
           'truong', app.legacy_hset(p_salt, 'truong', 'ten', array[s.school]),
           'ghi_chu', app.legacy_hset(p_salt, 'ghi_chu', 'ten', array[s.goal]))
    from (select x.*, app.legacy_hash(p_salt, 'ref', x.legacy_ref) k from app.student x
           where x.branch_id = p_branch and x.legacy_ref is not null
             and (p_after is null or app.legacy_hash(p_salt, 'ref', x.legacy_ref) > p_after)
           order by k limit p_limit) s
    join app.branch b on b.id = s.branch_id
    left join app.parent p on p.id = s.parent_id
   order by s.k
$$;

-- (2) Ghi danh (bản mig 935): gộp cặp Đại/Hình về mã gốc, cộng giờ và tiền; thêm các trường mới.
create or replace function app.legacy_fp_ghi_danh(p_branch uuid, p_salt text, p_after text, p_limit integer)
returns table (ref text, h jsonb)
language sql
stable
set search_path = ''
as $$
  with goc as (
    -- Mã gốc của file: bỏ đuôi «#DAI», «#HINH» của hai nửa (mig 959).
    select g.base, app.legacy_hash(p_salt, 'ref', g.base) k
      from (select distinct regexp_replace(x.legacy_ref, '#(DAI|HINH)$', '') base from app.enrollment x
             where x.branch_id = p_branch and x.legacy_ref is not null) g),
  trang as (
    select * from goc where p_after is null or goc.k > p_after order by goc.k limit p_limit),
  dong as (
    -- Mỗi ghi danh một dòng; nửa Hình đánh dấu la_hinh (sắp sau để các trường một giá trị lấy theo nửa Đại hoặc ghi danh duy nhất).
    select t.k, e.legacy_ref = t.base || '#HINH' la_hinh, e.status_code, e.start_date, e.subject_code,
           s.legacy_ref hs_ref, coalesce(cl.legacy_ref, ck.class_legacy_ref) lop_ref,
           coalesce((select sum(l.hours) from app.hour_ledger l where l.enrollment_id = e.id and l.entry_type = 'DAU_KY'), 0) gio_con_lai,
           coalesce((select ol.opening_amount from app.sales_order_line ol where ol.id = e.order_line_id), 0) so_du,
           ck.planned_hours, ck.studied_hours, ck.studied_before_hours, ck.remaining_hours,
           -- Bảo lưu từ: bảo lưu thật (enrollment_hold); không có thì ngày «bảo lưu từ» lưu ở ghi danh (mig 990, cột
           -- legacy_hold_from). Đọc qua to_jsonb để hàm chạy được cả khi mig 990 chưa có (khoá không có thì null).
           coalesce(hd.start_date, (to_jsonb(e) ->> 'legacy_hold_from')::date) hold_from, hd.end_date hold_to, st.reason_code, st.legacy_stop_date, ra.end_date ra_lop
      from trang t
      join app.enrollment e on e.branch_id = p_branch and e.legacy_ref in (t.base, t.base || '#DAI', t.base || '#HINH')
      join app.student s on s.id = e.student_id
      left join app.legacy_enrollment_check ck on ck.enrollment_id = e.id
      left join lateral (select c.legacy_ref from app.enrollment_class ec join app.class c on c.id = ec.class_id
                          where ec.enrollment_id = e.id order by ec.start_date desc, ec.created_at desc limit 1) cl on true
      left join lateral (select h.start_date, h.end_date from app.enrollment_hold h
                          where h.enrollment_id = e.id order by h.created_at desc limit 1) hd on true
      left join lateral (select x.reason_code, x.legacy_stop_date from app.enrollment_stop x
                          where x.enrollment_id = e.id order by x.created_at desc limit 1) st on true
      left join lateral (select ec.end_date from app.enrollment_class ec
                          where ec.enrollment_id = e.id and ec.end_date is not null order by ec.end_date desc limit 1) ra on true),
  gop as (
    select d.k,
           (array_agg(d.hs_ref order by d.la_hinh))[1] hs_ref,
           (array_agg(d.lop_ref order by d.la_hinh) filter (where not d.la_hinh))[1] lop_ref,
           (array_agg(d.lop_ref) filter (where d.la_hinh))[1] lop_ref_2,
           (array_agg(d.status_code order by d.la_hinh))[1] status_code,
           (array_agg(d.start_date order by d.la_hinh))[1] start_date,
           -- Chat 22:51: nửa Hình so riêng tình trạng và ngày vào lớp, để hai nửa khác nhau thì ra LỆCH.
           (array_agg(d.status_code) filter (where d.la_hinh))[1] status_code_2,
           (array_agg(d.start_date) filter (where d.la_hinh))[1] start_date_2,
           (array_agg(d.subject_code order by d.la_hinh))[1] subject_code,
           (array_agg(d.hold_from order by d.la_hinh))[1] hold_from,
           (array_agg(d.hold_to order by d.la_hinh))[1] hold_to,
           (array_agg(d.reason_code order by d.la_hinh))[1] reason_code,
           (array_agg(d.legacy_stop_date order by d.la_hinh))[1] stop_date,
           (array_agg(d.ra_lop order by d.la_hinh))[1] ra_lop,
           -- Luật Chat 22:26: giờ và tiền của cặp Đại/Hình cộng hai nửa phải bằng file.
           sum(d.gio_con_lai) gio_con_lai, sum(d.so_du) so_du,
           sum(d.planned_hours) gio_du_kien, sum(d.studied_hours) gio_da_hoc, sum(d.studied_before_hours) gio_da_hoc_cu,
           -- Chat 23:18: ghi danh Dừng so giờ còn lại ở dòng đối chiếu (cột riêng); giờ trên sổ vẫn so ở gio_con_lai.
           sum(d.remaining_hours) filter (where d.status_code = 'DUNG') gio_con_lai_dung
      from dong d group by d.k)
  select g.k, jsonb_build_object(
           'ma_hs_cu', app.legacy_hset(p_salt, 'ma_hs_cu', 'chu', array[g.hs_ref]),
           'ma_lop_cu', app.legacy_hset(p_salt, 'ma_lop_cu', 'chu', array[g.lop_ref]),
           'ma_lop_cu_2', app.legacy_hset(p_salt, 'ma_lop_cu_2', 'chu', array[g.lop_ref_2]),
           'trang_thai', app.legacy_hset(p_salt, 'trang_thai', 'chu', app.legacy_catalog_values('ENROLLMENT_STATUS', g.status_code)),
           'gio_con_lai', app.legacy_hset(p_salt, 'gio_con_lai', 'so', array[g.gio_con_lai::text]),
           'ngay_vao_lop', app.legacy_hset(p_salt, 'ngay_vao_lop', 'ngay', array[g.start_date::text]),
           'trang_thai_2', app.legacy_hset(p_salt, 'trang_thai_2', 'chu',
                             case when g.status_code_2 is not null then app.legacy_catalog_values('ENROLLMENT_STATUS', g.status_code_2) end),
           'ngay_vao_lop_2', app.legacy_hset(p_salt, 'ngay_vao_lop_2', 'ngay', array[g.start_date_2::text]),
           'gio_con_lai_dung', app.legacy_hset(p_salt, 'gio_con_lai_dung', 'so', array[g.gio_con_lai_dung::text]),
           'so_du', app.legacy_hset(p_salt, 'so_du', 'so', array[g.so_du::text]),
           'gio_du_kien', app.legacy_hset(p_salt, 'gio_du_kien', 'so', array[g.gio_du_kien::text]),
           'gio_da_hoc', app.legacy_hset(p_salt, 'gio_da_hoc', 'so', array[g.gio_da_hoc::text]),
           'gio_da_hoc_cu', app.legacy_hset(p_salt, 'gio_da_hoc_cu', 'so', array[g.gio_da_hoc_cu::text]),
           'bao_luu_tu', app.legacy_hset(p_salt, 'bao_luu_tu', 'ngay', array[g.hold_from::text]),
           'bao_luu_den', app.legacy_hset(p_salt, 'bao_luu_den', 'ngay', array[g.hold_to::text]),
           -- Ngày dừng: ghi danh Dừng lưu ở dòng dừng học; Hoàn thành của lớp đã đóng lưu là ngày ra lớp (mig 966). Nhận cả hai.
           'ngay_dung', app.legacy_hset(p_salt, 'ngay_dung', 'ngay', array[g.stop_date::text, g.ra_lop::text]),
           'ly_do_dung', app.legacy_hset(p_salt, 'ly_do_dung', 'chu',
                           case when g.reason_code is not null then app.legacy_catalog_values('STOP_REASON', g.reason_code) end),
           'mon', app.legacy_hset(p_salt, 'mon', 'chu', app.legacy_catalog_values('SUBJECT', g.subject_code)))
    from gop g
   order by g.k
$$;

-- (3) Phụ huynh (loại mới).
create or replace function app.legacy_fp_phu_huynh(p_branch uuid, p_salt text, p_after text, p_limit integer)
returns table (ref text, h jsonb)
language sql
stable
set search_path = ''
as $$
  select p.k, jsonb_build_object(
           'ho_ten', app.legacy_hset(p_salt, 'ho_ten', 'ten', array[p.full_name]),
           'sdt', app.legacy_hset(p_salt, 'sdt', 'sdt', array[p.phone]),
           'sdt_2', app.legacy_hset(p_salt, 'sdt_2', 'sdt', array[p.phone_2]),
           'ho_ten_2', app.legacy_hset(p_salt, 'ho_ten_2', 'ten', array[p.relative_name]),
           'dia_chi', app.legacy_hset(p_salt, 'dia_chi', 'ten', array[p.address]),
           'email', app.legacy_hset(p_salt, 'email', 'chu', array[p.email]),
           'co_so', app.legacy_hset(p_salt, 'co_so', 'chu', array[b.code, b.name]))
    from (select x.*, app.legacy_hash(p_salt, 'ref', x.legacy_ref) k from app.parent x
           where x.branch_id = p_branch and x.legacy_ref is not null
             and (p_after is null or app.legacy_hash(p_salt, 'ref', x.legacy_ref) > p_after)
           order by k limit p_limit) p
    join app.branch b on b.id = p.branch_id
   order by p.k
$$;

-- (4) Số dư đầu kỳ (loại mới): gom các dòng DAU_KY_* theo mã HS cũ (app.import_one_balance ghi legacy_ref = hoc_sinh_ma_cu).
-- Công nợ lưu số âm (R-V2-32) nên trả về số dương như cột cong_no_phai_thu_dong của file.
create or replace function app.legacy_fp_so_du(p_branch uuid, p_salt text, p_after text, p_limit integer)
returns table (ref text, h jsonb)
language sql
stable
set search_path = ''
as $$
  select r.k, jsonb_build_object(
           'cong_no', app.legacy_hset(p_salt, 'cong_no', 'so', array[r.cong_no::text]),
           'thu_thua', app.legacy_hset(p_salt, 'thu_thua', 'so', array[r.thu_thua::text]),
           'ngay_chot', app.legacy_hset(p_salt, 'ngay_chot', 'ngay', r.ngay))
    from (select x.legacy_ref, app.legacy_hash(p_salt, 'ref', x.legacy_ref) k,
                 coalesce(-sum(x.amount) filter (where x.entry_type = 'DAU_KY_CONG_NO'), 0) cong_no,
                 coalesce(sum(x.amount) filter (where x.entry_type = 'DAU_KY_THU_THUA'), 0) thu_thua,
                 array_agg(distinct x.entry_date::text) ngay
            from app.customer_balance_entry x
           where x.branch_id = p_branch and x.legacy_ref is not null and x.entry_type in ('DAU_KY_CONG_NO', 'DAU_KY_THU_THUA')
           group by x.legacy_ref) r
   where p_after is null or r.k > p_after
   order by r.k
   limit p_limit
$$;

-- (5) Bản ghi không có mã cũ ở một cơ sở, theo bảng (chỉ số đếm). Cùng luật quyền, phạm vi, môi trường như app.legacy_row_fingerprints.
create or replace function app.legacy_rows_without_ref(p_branch_code text)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_branch uuid;
begin
  -- Luật quyền: chỉ Admin.
  if not app.has_permission('ADMIN', 'XEM') then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Chỉ quản trị viên xuất mã băm đối soát.');
  end if;
  select id into v_branch from app.branch where code = upper(btrim(coalesce(p_branch_code, '')));
  if v_branch is null then
    perform app.raise_error('HMT_KHONG_TIM_THAY', 'Không tìm thấy cơ sở.');
  end if;
  -- Luật phạm vi: chỉ cơ sở mình.
  if not app.can_see_branch('ADMIN', 'XEM', v_branch) then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn chỉ xuất mã băm đối soát của cơ sở mình.');
  end if;
  -- Luật môi trường: staging, hoặc tham số cho phép bật.
  if not coalesce((select e.env_code = 'STAGING' from app.deployment_env e), false)
     and not coalesce(app.get_setting('legacy_fingerprint_enabled', null)::boolean, false) then
    perform app.raise_error('HMT_DOI_SOAT_CHUA_BAT', 'Chưa bật đối soát từng dòng trên môi trường này (tham số legacy_fingerprint_enabled).');
  end if;
  return jsonb_build_object(
    'phu_huynh', (select count(*) from app.parent where branch_id = v_branch and legacy_ref is null),
    'hoc_sinh', (select count(*) from app.student where branch_id = v_branch and legacy_ref is null),
    'lop', (select count(*) from app.class where branch_id = v_branch and legacy_ref is null),
    'ghi_danh', (select count(*) from app.enrollment where branch_id = v_branch and legacy_ref is null),
    'co_hoi', (select count(*) from app.opportunity where branch_id = v_branch and legacy_ref is null),
    'so_du', (select count(*) from app.customer_balance_entry
               where branch_id = v_branch and legacy_ref is null and entry_type in ('DAU_KY_CONG_NO', 'DAU_KY_THU_THUA')),
    'doanh_so', (select count(*) from app.legacy_revenue where branch_id = v_branch and legacy_ref is null));
end;
$$;

-- Hàm vào (bản mig 941): thêm hai loại phu_huynh, so_du.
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
  -- Luật loại (mig 985: thêm phu_huynh, so_du).
  if v_kind not in ('hoc_sinh', 'lop', 'ghi_danh', 'co_hoi', 'doanh_so', 'phu_huynh', 'so_du') then
    perform app.raise_error('HMT_NAP_LOAI_SAI', 'Loại phải là phu_huynh, hoc_sinh, lop, ghi_danh, so_du, co_hoi hoặc doanh_so.');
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
    union all select * from app.legacy_fp_co_hoi(v_branch, p_salt, p_after, v_limit + 1) where v_kind = 'co_hoi'
    union all select * from app.legacy_fp_doanh_so(v_branch, p_salt, p_after, v_limit + 1) where v_kind = 'doanh_so'
    union all select * from app.legacy_fp_phu_huynh(v_branch, p_salt, p_after, v_limit + 1) where v_kind = 'phu_huynh'
    union all select * from app.legacy_fp_so_du(v_branch, p_salt, p_after, v_limit + 1) where v_kind = 'so_du'),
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

revoke execute on function app.legacy_fp_hoc_sinh(uuid, text, text, integer), app.legacy_fp_ghi_danh(uuid, text, text, integer),
  app.legacy_fp_phu_huynh(uuid, text, text, integer), app.legacy_fp_so_du(uuid, text, text, integer),
  app.legacy_rows_without_ref(text), app.legacy_row_fingerprints(text, text, text, text, integer)
  from public, anon, authenticated;
grant execute on function app.legacy_row_fingerprints(text, text, text, text, integer), app.legacy_rows_without_ref(text) to authenticated;

select set_config('hmt.migration', '', false);
