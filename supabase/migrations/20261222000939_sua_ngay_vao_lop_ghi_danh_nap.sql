-- Mig 939 (Chat 13:17 22/12, mức CAO): sửa «ngày vào lớp» của ghi danh ĐÃ NẠP từ dữ liệu cũ, không nạp lại. Cùng kiểu app.update_opening_amounts (mig 932).
-- Bối cảnh: app.import_one_enrollment ghi cột ngay_vao_lop vào enrollment.start_date và chép sang dòng xếp lớp đầu tiên
--   (enrollment_class.start_date; trống thì dòng xếp lớp lấy ngày chốt số dư của cơ sở). File cũ có ngày sai cần sửa tại chỗ.
-- Ngày vào lớp được dùng ở đâu (đã tra, ghi vào PR):
--   - enrollment.start_date: chỉ để hiện (chi tiết ghi danh, tái tục mig 712, 865). Không tính giờ, tiền, buổi.
--   - enrollment_class.start_date (dòng xếp lớp), là ngày có hiệu lực:
--       * Điểm danh lúc chốt buổi (mig 303, 304): em vào danh sách buổi khi start_date <= ngày buổi; trước đó ghi dòng loại CHUA_TOI_NGAY_VAO.
--         Giữ chỗ giờ (G1) và trừ giờ đi theo danh sách này. Buổi đã chốt KHÔNG dựng lại khi đổi ngày → hàm này chặn đổi qua buổi đã chốt.
--       * Cờ «Lệch lịch» (mig 781): ngày vào lớp không trùng buổi nào → hàm gọi app.refresh_schedule_flags(lớp) sau khi đổi.
--       * Báo cáo: học sinh đang học / sĩ số theo ngày (bckd_e_active mig 918, 929: start_date <= ngày), thâm niên (ngày vào lớp đầu tiên,
--         mig 918), bảng lớp (mig 930); Hồ sơ 360° và tóm tắt học sinh lấy lớp gần nhất theo start_date (mig 695, 906). Đọc lúc chạy, tự theo.
--       * Tái tục: ngày hết giờ theo lịch thật (mig 712) tính từ start_date lúc đọc; phiếu tái tục đã sinh giữ ngày dự kiến đã chụp.
-- Làm gì: app.update_enrollment_start_dates(dòng, chạy thử?) nhận mảng {ma_ghi_danh_cu, ngay_vao_lop (yyyy-mm-dd)[, row]}.
-- Ai gọi: chỉ Quản trị (ADMIN · Tạo, như nạp dữ liệu cũ; phạm vi cơ sở thì chỉ ghi danh cơ sở mình), qua rpc.
-- Luật:
--   R1 chỉ ghi danh nạp (có legacy_ref), tìm theo ma_ghi_danh_cu.
--   R2 ghi danh đã có điểm danh (dòng session_attendance gắn ghi danh) thì từ chối.
--   R3 lớp có buổi đã chốt, Done hoặc Huỷ có tính phí nằm giữa ngày cũ và ngày mới thì từ chối (danh sách và trừ giờ của buổi đó
--      đã dựng theo ngày cũ; buổi Huỷ có tính phí cũng dựng danh sách và trừ giờ, mig 102).
--   R4 MỌI dòng xếp lớp đang chép ngày vào lớp (start_date bằng ngày cũ; ví dụ Toán 7+ có hai dòng Đại, Hình) thì đổi theo, mỗi dòng
--      kiểm R3 theo lớp của nó; dòng đã rời lớp thì ngày mới không sau ngày rời. Một dòng bị chặn thì cả ghi danh không đổi.
--   R4b ghi danh đang TRỐNG ngày vào lớp (ví dụ Đã xếp lớp không có ngày): hàm nạp (mig 928) đã đặt dòng xếp lớp = ngày chốt số dư
--      (opening_balance_date) của cơ sở dòng đó → dòng xếp lớp mang đúng ngày đó coi là đang chép, đổi theo, vẫn kiểm R3, R4.
--      Ghi danh không có dòng xếp lớp (ví dụ Dừng) thì chỉ đổi ngày của ghi danh.
--   R5 cùng ngày thì GIU, không ghi gì. Mỗi lần đổi, nhật ký chung ghi trường đổi (enrollment, enrollment_class: apply_standard).
--   R6 p_dry = true (mặc định): chỉ báo, không ghi. Mỗi dòng một giao dịch con.
-- Kết quả: {dry, total, doi, giu, loi, rows: [{row, code, status DOI|GIU|LOI, old_date, new_date, class_date_changed, class_rows_changed,
--   error_code, message}]}. class_rows_changed: số dòng xếp lớp đổi theo.
--   Không trả mã cũ, tên, SĐT.
-- Chỉ mục: không thêm. enrollment(legacy_ref) (apply_standard), session_attendance(enrollment_id), class_session(class_id, session_date),
--   enrollment_class(enrollment_id, start_date) đã có.

-- ---------------------------------------------------------------------------
-- 1. Một dòng
-- ---------------------------------------------------------------------------
-- Làm gì: kiểm và (khi không chạy thử) sửa ngày vào lớp của một ghi danh nạp. Ai gọi: app.update_enrollment_start_dates (nội bộ).
-- Đầu vào: dòng {ma_ghi_danh_cu, ngay_vao_lop}. Kết quả: {code, status DOI|GIU, old_date, new_date, class_date_changed, class_rows_changed}.
-- Lỗi có mã.
create or replace function app.update_enrollment_start_date_one(p_row jsonb, p_dry boolean)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_legacy text := app.import_txt(p_row, 'ma_ghi_danh_cu');
  v_new date;
  e app.enrollment;
  ec app.enrollment_class;
  v_n integer := 0;
  v_ids uuid[] := '{}';
begin
  -- R1: chỉ ghi danh nạp, tìm theo mã cũ.
  if v_legacy is null then
    perform app.raise_error('HMT_NAP_THIEU_COT', 'Thiếu cột ma_ghi_danh_cu.');
  end if;
  v_new := app.import_date(p_row, 'ngay_vao_lop');
  select * into e from app.enrollment where legacy_ref = v_legacy order by created_at, id limit 1;
  if e.id is null then
    perform app.raise_error('HMT_NAP_GHI_DANH_CHUA_CO', 'Không tìm thấy ghi danh đã nạp theo ma_ghi_danh_cu.');
  end if;
  -- Luật phạm vi: quản trị chỉ có quyền ở cơ sở của mình thì chỉ sửa ghi danh cơ sở đó.
  if app.permission_scope('ADMIN', 'TAO') = 'CO_SO' and not (e.branch_id = any (app.my_branch_ids()::uuid[])) then
    perform app.raise_error('HMT_NAP_NGOAI_CO_SO', 'Chỉ sửa được ghi danh của cơ sở mình.');
  end if;
  -- R5: cùng ngày thì không đổi.
  if e.start_date is not distinct from v_new then
    return jsonb_build_object('code', e.code, 'status', 'GIU', 'old_date', e.start_date, 'new_date', v_new,
      'class_date_changed', false, 'class_rows_changed', 0);
  end if;
  -- R2: đã có điểm danh sau khi nạp.
  if exists (select from app.session_attendance a where a.enrollment_id = e.id) then
    perform app.raise_error('HMT_NGAY_VAO_LOP_DA_DIEM_DANH', 'Ghi danh đã có điểm danh sau khi nạp: không sửa ngày vào lớp ở đây.');
  end if;
  -- R4: mọi dòng xếp lớp đang chép ngày vào lớp của ghi danh đổi theo; kiểm hết trước khi ghi, một dòng bị chặn thì không ghi gì.
  -- R4b: ghi danh trống ngày vào lớp thì dòng đang chép là dòng mang ngày chốt số dư của cơ sở dòng đó (mig 928).
  for ec in select x.* from app.enrollment_class x
             where x.enrollment_id = e.id
               and x.start_date = coalesce(e.start_date, nullif(app.get_setting('opening_balance_date', x.branch_id), '')::date)
             order by x.created_at, x.id loop
    -- R3: buổi đã chốt, Done hoặc Huỷ có tính phí giữa ngày cũ và ngày mới đã dựng danh sách, trừ giờ theo ngày cũ.
    if exists (select from app.class_session s
                where s.class_id = ec.class_id and s.status_code in ('DA_CHOT', 'DONE', 'HUY_CO_PHI')
                  and s.session_date >= least(ec.start_date, v_new) and s.session_date < greatest(ec.start_date, v_new)) then
      perform app.raise_error('HMT_NGAY_VAO_LOP_QUA_BUOI_CHOT',
        'Lớp đã có buổi chốt, Done hoặc Huỷ có tính phí giữa ngày vào lớp cũ và ngày mới: danh sách buổi đó đã dựng theo ngày cũ, không sửa ở đây.');
    end if;
    -- R4: dòng đã rời lớp thì ngày vào không sau ngày rời.
    if ec.end_date is not null and v_new > ec.end_date then
      perform app.raise_error('HMT_NGAY_VAO_SAU_NGAY_ROI', format('Ngày vào lớp mới sau ngày rời lớp (%s).', to_char(ec.end_date, 'DD/MM/YYYY')));
    end if;
    v_n := v_n + 1;
    v_ids := v_ids || ec.id;
  end loop;
  if not p_dry then
    if v_n > 0 then
      update app.enrollment_class set start_date = v_new where id = any (v_ids);
      -- Cờ «Lệch lịch» (mig 781) tính lại theo ngày mới, cho từng lớp có dòng đổi.
      perform app.refresh_schedule_flags(x.class_id)
         from (select distinct class_id from app.enrollment_class where id = any (v_ids)) x;
    end if;
    update app.enrollment set start_date = v_new where id = e.id;
  end if;
  return jsonb_build_object('code', e.code, 'status', 'DOI', 'old_date', e.start_date, 'new_date', v_new,
    'class_date_changed', v_n > 0, 'class_rows_changed', v_n);
end;
$$;
revoke execute on function app.update_enrollment_start_date_one(jsonb, boolean) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- 2. Cả tệp
-- ---------------------------------------------------------------------------
-- Làm gì: chạy app.update_enrollment_start_date_one cho từng dòng, mỗi dòng một giao dịch con (R6). Ai gọi: Quản trị (ADMIN · Tạo).
-- Đầu vào: p_rows mảng dòng (tối đa import_max_rows), p_dry (mặc định true = chạy thử). Kết quả: như đầu file.
create or replace function app.update_enrollment_start_dates(p_rows jsonb, p_dry boolean default true)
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
  v_doi integer := 0;
  v_giu integer := 0;
  v_loi integer := 0;
  v_hint text;
  v_msg text;
begin
  -- Luật: chỉ Quản trị (như nạp dữ liệu cũ).
  if not app.has_permission('ADMIN', 'TAO') then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Chỉ quản trị viên được sửa ngày vào lớp của ghi danh đã nạp.');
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
      v_one := app.update_enrollment_start_date_one(v_row, coalesce(p_dry, true));
      if v_one ->> 'status' = 'DOI' then v_doi := v_doi + 1; else v_giu := v_giu + 1; end if;
      v_rows := v_rows || jsonb_build_array(v_one || jsonb_build_object('row', v_rown, 'error_code', null, 'message', null));
    exception when others then
      get stacked diagnostics v_hint = pg_exception_hint, v_msg = message_text;
      v_loi := v_loi + 1;
      v_rows := v_rows || jsonb_build_array(jsonb_build_object('row', v_rown, 'code', null, 'status', 'LOI',
        'error_code', case when v_hint like 'HMT\_%' then v_hint else 'HMT_LOI_KHAC' end,
        'message', case when v_hint like 'HMT\_%' then v_msg else 'Lỗi không xác định ở dòng này.' end));
    end;
  end loop;
  return jsonb_build_object('dry', coalesce(p_dry, true), 'total', v_i, 'doi', v_doi, 'giu', v_giu, 'loi', v_loi, 'rows', v_rows);
end;
$$;
revoke execute on function app.update_enrollment_start_dates(jsonb, boolean) from public, anon;
grant execute on function app.update_enrollment_start_dates(jsonb, boolean) to authenticated;
