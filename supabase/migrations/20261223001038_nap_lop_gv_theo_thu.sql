-- Migration 1038 (Chat 13:33 23/12, cấp số 1038; rủi ro CAO: nạp dữ liệu Lớp, gắn giáo viên vào khung giờ). Chồng trên mig 1036 (#1793).
-- Lỗi (Ra soát 13:22 vòng 6: 37 lớp riêng sai người; Migrate 12:57): app.import_one_class gắn MỘT giáo viên (ma_gv) cho MỌI khung giờ,
-- trong khi lớp riêng ở file gốc có thứ do giáo viên khác dạy (Thứ 3 thầy A, Thứ 6 thầy B → hệ thống ghi A cả hai).
-- Sửa (Chat OK 13:33):
--   * Cột mới không bắt buộc gv_theo_thu, dạng «T3=2012; T6=2017; CN=2005» (T2..T7, CN; mã giáo viên cũ).
--   * Khung giờ của thứ có trong cột lấy giáo viên của thứ đó; thứ không có trong cột dùng ma_gv như cũ. Cột trống: y như trước.
--   * Ghép mã như mig 1022: chỉ theo legacy_staff_code, đúng một tài khoản mới gắn. Không ai hoặc nhiều người: khung đó để trống
--     giáo viên và cảnh báo nêu thứ. Không lấy ma_gv thay khi mã của thứ đó không ghép được (không đoán).
--   * Sai dạng, một thứ ghi hai lần, thứ không có trong lịch học, lớp có hai khung cùng một thứ (Chat: chọn cách đơn giản là báo lỗi rõ):
--     dòng LỖI, không nạp.
--   * Lớp đã kết thúc hoặc lớp riêng chưa có lịch (không có khung): bỏ qua cột, cảnh báo.
--   * Lớp đã có (TRUNG) không đổi. Luật trùng giờ người dạy R-LOP-08 (mig 808) giữ nguyên: buổi chồng giờ vẫn bị trigger chặn.
-- Cách sửa: hàm phụ mới app.import_slot_teachers, và vá app.import_one_class trên THÂN ĐANG CHẠY (966, vá 1022, 1036) bằng
-- pg_get_functiondef. Mỗi chỗ thay phải khớp đúng một lần, không thì dừng. SQL động có chủ đích (vá thân đang chạy, bài học #1733).
-- Chỉ mục: không thêm (ghép theo legacy_staff_code có user_account_legacy_staff_code_idx).
-- Quyền: hàm phụ không cấp cho người dùng (chỉ hàm nạp definer gọi).
select set_config('hmt.migration', 'on', false);

-- app.import_slot_teachers(khung giờ, chữ gv_theo_thu, giáo viên mặc định): gắn giáo viên cho từng khung theo thứ.
-- Ai gọi: app.import_one_class (definer). Đầu vào: mảng khung từ app.import_parse_schedule (khoá weekday 1..7, 7 = Chủ nhật), chữ ô
-- gv_theo_thu, id giáo viên ghép từ ma_gv (có thể null). Kết quả {slots, warnings, used_default}: used_default = có khung dùng ma_gv.
-- Lỗi HMT_NAP_GV_THEO_THU_SAI kèm câu tiếng Việt khi cột sai dạng hoặc không khớp lịch.
create or replace function app.import_slot_teachers(p_slots jsonb, p_text text, p_default uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_part text;
  v_m text[];
  v_day integer;
  v_label text;
  v_code text;
  v_thu text;
  v_map jsonb := '{}'::jsonb;
  v_ids uuid[];
  v_n integer;
  v_warnings jsonb := '[]'::jsonb;
begin
  foreach v_part in array regexp_split_to_array(p_text, ';') loop
    continue when btrim(v_part) = '';
    -- Luật dạng ô: mỗi phần «T<2..7>=mã» hoặc «CN=mã», cách nhau bằng dấu chấm phẩy.
    v_m := regexp_match(btrim(v_part), '^(T[2-7]|CN)\s*=\s*([^\s=;]+)$', 'i');
    if v_m is null then
      perform app.raise_error('HMT_NAP_GV_THEO_THU_SAI',
        format('Cột gv_theo_thu sai dạng ở «%s»: ghi như T3=2012; CN=2005.', btrim(v_part)));
    end if;
    v_thu := upper(v_m[1]);
    v_code := v_m[2]; -- allow-number: nhóm thứ hai của regex là mã giáo viên
    -- Thứ theo ISO như app.import_parse_schedule: Thứ 2 = 1 … Thứ 7 = 6, Chủ nhật = 7.
    if v_thu = 'CN' then
      v_day := 7; -- allow-number: Chủ nhật là thứ 7 theo ISO
      v_label := 'Chủ nhật';
    else
      v_label := 'Thứ ' || ltrim(v_thu, 'T');
      v_day := ltrim(v_thu, 'T')::integer - 1; -- allow-number: «T3» là Thứ 3 = ngày 2 theo ISO
    end if;
    -- Luật: một thứ chỉ ghi một lần.
    if v_map ? v_day::text then
      perform app.raise_error('HMT_NAP_GV_THEO_THU_SAI', format('Cột gv_theo_thu ghi %s hai lần.', v_label));
    end if;
    -- Luật: thứ ghi trong cột phải có đúng một khung giờ trong lịch học (hai khung cùng thứ: báo lỗi, Chat 13:33).
    select count(*) into v_n from jsonb_array_elements(p_slots) s where (s ->> 'weekday')::integer = v_day;
    if v_n = 0 then
      perform app.raise_error('HMT_NAP_GV_THEO_THU_SAI', format('Cột gv_theo_thu có %s nhưng lịch học không có thứ này.', v_label));
    elsif v_n > 1 then -- allow-number: hơn một khung cùng thứ
      perform app.raise_error('HMT_NAP_GV_THEO_THU_SAI',
        format('Lớp có hai khung giờ cùng %s: gv_theo_thu chưa tách được theo khung. Bỏ thứ này khỏi cột (dùng ma_gv) hoặc tách lớp.', v_label));
    end if;
    -- Luật ghép (như mig 1022): chỉ theo mã nhân viên cũ, đúng một tài khoản mới gắn; không đoán.
    v_ids := array(select u.id from app.user_account u
                    where u.legacy_staff_code = v_code and u.student_code is null and u.parent_code is null);
    if cardinality(v_ids) = 1 then
      v_map := v_map || jsonb_build_object(v_day::text, v_ids[1]);
    else
      v_map := v_map || jsonb_build_object(v_day::text, null::uuid);
      v_warnings := v_warnings || to_jsonb(case when cardinality(v_ids) = 0
        then format('%s: chưa ghép được giáo viên (gv_theo_thu %s), để trống.', v_label, v_code)
        else format('%s: có nhiều tài khoản cùng mã giáo viên cũ (gv_theo_thu %s), chưa gắn.', v_label, v_code) end);
    end if;
  end loop;
  return jsonb_build_object(
    'slots', (select coalesce(jsonb_agg(s || jsonb_build_object('teacher_id',
                case when v_map ? (s ->> 'weekday') then v_map -> (s ->> 'weekday') else to_jsonb(p_default) end)), '[]'::jsonb)
                from jsonb_array_elements(p_slots) s),
    'warnings', v_warnings,
    'used_default', exists (select from jsonb_array_elements(p_slots) s where not v_map ? (s ->> 'weekday')));
end;
$$;
revoke execute on function app.import_slot_teachers(jsonb, text, uuid) from public, anon, authenticated;

do $$
declare
  v_fn regprocedure := 'app.import_one_class(jsonb)'::regprocedure;
  v_def text := pg_get_functiondef(v_fn);
  v_old1 constant text := $o$  v_no_teacher boolean := false;$o$;
  v_new1 constant text := $n$  v_no_teacher boolean := false;
  -- Mig 1038: giáo viên theo từng thứ (cột gv_theo_thu).
  v_gv_by_day text := app.import_txt(p_row, 'gv_theo_thu');
  v_by_day jsonb;$n$;
  v_old2 constant text := $o$  if v_teacher is null and not v_ended then
    v_no_teacher := true;$o$;
  v_new2 constant text := $n$  if v_gv_by_day is not null and (v_ended or jsonb_array_length(v_slots) = 0) then
    -- Mig 1038: lớp không có khung giờ (đã kết thúc, hoặc lớp riêng chưa có lịch) thì không có chỗ gắn theo thứ.
    v_warnings := v_warnings || to_jsonb('Lớp không có khung giờ: bỏ qua gv_theo_thu.'::text);
  end if;
  if v_gv_by_day is not null and not v_ended and jsonb_array_length(v_slots) > 0 then
    -- Mig 1038: mỗi khung lấy giáo viên của thứ đó; thứ không ghi trong cột dùng ma_gv. Khung không ghép được thì trống giáo viên.
    v_by_day := app.import_slot_teachers(v_slots, v_gv_by_day, v_teacher);
    v_slots := v_by_day -> 'slots';
    v_warnings := v_warnings || (v_by_day -> 'warnings');
    if v_teacher is null and (v_by_day ->> 'used_default')::boolean then
      v_warnings := v_warnings || to_jsonb('Chưa ghép được giáo viên (ma_gv) cho các thứ không ghi trong gv_theo_thu.'::text);
    end if;
    v_no_teacher := exists (select from jsonb_array_elements(v_slots) s where s ->> 'teacher_id' is null);
  elsif v_teacher is null and not v_ended then
    v_no_teacher := true;$n$;
  v_n integer;
begin
  v_n := (length(v_def) - length(replace(v_def, v_old1, ''))) / length(v_old1);
  if v_n <> 1 then
    raise exception 'Mig 1038: % chỗ thay 1 khớp % lần (phải đúng 1): thân hàm đã khác, xem lại', v_fn, v_n;
  end if;
  v_n := (length(v_def) - length(replace(v_def, v_old2, ''))) / length(v_old2);
  if v_n <> 1 then
    raise exception 'Mig 1038: % chỗ thay 2 khớp % lần (phải đúng 1): thân hàm đã khác, xem lại', v_fn, v_n;
  end if;
  execute replace(replace(v_def, v_old1, v_new1), v_old2, v_new2);
end $$;

select set_config('hmt.migration', '', false);
