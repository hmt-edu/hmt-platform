-- Mig 1100 (Chat 21:00 24/12 cấp số; Chat 17:45 ý 1 cho; mức CAO: nạp dữ liệu). Dựng trên mig 1097 (cùng hàm nạp ghi danh).
-- Bối cảnh Q-191: em có ở file doanh thu mà không có ở file Học phí là em đã đóng tiền, chưa xếp lớp: nạp «Chờ xếp lớp», file không có lớp.
-- Trước: app.import_one_enrollment_one đòi ma_lop_cu (trống là HMT_NAP_THIEU_COT).
-- Luật (Chat 17:45):
--   K1 Ghi danh tình trạng «Chờ xếp lớp» (ghi rõ ở cột tinh_trang_moi) được để trống ma_lop_cu. Tình trạng khác, hoặc tình trạng trống,
--      mà trống lớp vẫn HMT_NAP_THIEU_COT như cũ.
--   K2 Khoá chống trùng là ma_ghi_danh_cu: trống lớp mà trống mã ghi danh cũ thì HMT_NAP_THIEU_COT (không có khoá học sinh|lớp).
--   K3 Cột mon bắt buộc khi trống lớp (môn của ghi danh lấy từ đây): trống HMT_NAP_THIEU_COT; không khớp danh mục môn HMT_NAP_MON_SAI.
--   K4 Cơ sở của ghi danh theo học sinh (đã có: v_branch = coalesce(lớp, học sinh)); kiểm quyền nạp theo cơ sở như cũ.
--   K5 Không xếp lớp; giờ và tiền theo luật mig 1097 (trống giờ thì 0 giờ, «Cần kiểm giờ»); thoi_luong_buoi không bắt buộc khi trống lớp.
--      Dòng đối chiếu: class_id, class_legacy_ref, session_hours để trống (nới not null hai cột sau). Cảnh báo «[CHO_XEP_LOP_KHONG_LOP]».
-- Cách sửa: vá trên thân đang chạy (pg_get_functiondef), mỗi chỗ thay khớp đúng một lần, không thì dừng (bài học #1733).
--   SQL động có chủ đích: execute thân hàm đã thay, không có dữ liệu người dùng. app.import_one_enrollment_one: bản 997, vá 1069, 1097.
-- Chỉ mục: không thêm (tìm theo khoá có sẵn: enrollment.legacy_ref, class.legacy_ref, catalog_item theo danh mục).
select set_config('hmt.migration', 'on', false);

-- K5: dòng đối chiếu của ghi danh không lớp không có mã lớp cũ, thời lượng buổi.
alter table app.legacy_enrollment_check alter column class_legacy_ref drop not null;
alter table app.legacy_enrollment_check alter column session_hours drop not null;

create function pg_temp.patch_fn(p_fn regprocedure, p_old text, p_new text) returns void language plpgsql as $f$
declare
  v_def text := pg_get_functiondef(p_fn);
  v_n int := (length(v_def) - length(replace(v_def, p_old, ''))) / length(p_old);
begin
  if v_n <> 1 then
    raise exception 'Mig 1100: % chỗ thay khớp % lần (phải đúng 1): thân hàm đã khác, xem lại', p_fn, v_n;
  end if;
  execute replace(v_def, p_old, p_new);
end $f$;

-- K1, K2, K3: cho trống lớp riêng ghi danh Chờ xếp lớp; khi đó bắt buộc mã ghi danh cũ và môn.
select pg_temp.patch_fn('app.import_one_enrollment_one(jsonb)'::regprocedure,
  $o$  if v_student_ref is null or v_class_ref is null then
    perform app.raise_error('HMT_NAP_THIEU_COT', 'Thiếu cột hoc_sinh_ma_cu hoặc ma_lop_cu.');
  end if;
$o$,
  $n$  -- Mig 1100 (K1): chỉ ghi danh ghi rõ «Chờ xếp lớp» được để trống ma_lop_cu.
  if v_student_ref is null or (v_class_ref is null and not (app.import_txt(p_row, 'tinh_trang_moi') is not null
       and app.import_enrollment_status(app.import_txt(p_row, 'tinh_trang_moi')) = 'CHO_XEP_LOP')) then
    perform app.raise_error('HMT_NAP_THIEU_COT', 'Thiếu cột hoc_sinh_ma_cu hoặc ma_lop_cu (chỉ ghi danh Chờ xếp lớp được để trống ma_lop_cu).');
  end if;
  if v_class_ref is null then
    -- Mig 1100 (K2): không lớp thì khoá chống trùng là mã ghi danh cũ.
    if app.import_txt(p_row, 'ma_ghi_danh_cu') is null then
      perform app.raise_error('HMT_NAP_THIEU_COT', 'Ghi danh Chờ xếp lớp không có lớp cần cột ma_ghi_danh_cu (để nạp lại không trùng).');
    end if;
    -- Mig 1100 (K3): không lớp thì môn lấy từ cột mon, phải có trong danh mục môn.
    if app.import_txt(p_row, 'mon') is null then
      perform app.raise_error('HMT_NAP_THIEU_COT', 'Ghi danh Chờ xếp lớp không có lớp cần cột mon.');
    end if;
    if app.import_match_catalog('SUBJECT', app.import_txt(p_row, 'mon')) is null then
      perform app.raise_error('HMT_NAP_MON_SAI', 'Cột mon không có trong danh mục môn.');
    end if;
  end if;
$n$);

-- K1: không lớp thì không tìm lớp, không báo thiếu lớp; cảnh báo để cơ sở xếp lớp sau.
select pg_temp.patch_fn('app.import_one_enrollment_one(jsonb)'::regprocedure,
  $o$  select * into c from app.class where legacy_ref = v_class_ref limit 1;
  if c.id is null then
$o$,
  $n$  select * into c from app.class where legacy_ref = v_class_ref limit 1;
  if v_class_ref is null then
    v_warnings := v_warnings || to_jsonb('Cần xem: Chờ xếp lớp, file không ghi lớp; ghi danh theo cơ sở của học sinh, cơ sở xếp lớp sau [CHO_XEP_LOP_KHONG_LOP].'::text);
  elsif c.id is null then
$n$);

-- K5: thời lượng buổi không bắt buộc khi không lớp.
select pg_temp.patch_fn('app.import_one_enrollment_one(jsonb)'::regprocedure,
  $o$  v_hours := app.import_num(p_row, 'thoi_luong_buoi');
$o$,
  $n$  v_hours := app.import_num(p_row, 'thoi_luong_buoi', v_class_ref is not null); -- Mig 1100 (K5)
$n$);
drop function pg_temp.patch_fn(regprocedure, text, text);

select set_config('hmt.migration', '', false);
