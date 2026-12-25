-- Mig 1102 (Q-196, Chat 10:59 25/12 cấp số; mức CAO: bảng mới, quyền đọc theo cơ sở, nạp dữ liệu cũ).
-- LỊCH SỬ ĐIỂM DANH CŨ gắn học sinh, chỉ để xem lại ở hồ sơ học sinh. Không phải buổi học, không phải điểm danh của hệ thống mới.
-- Vì sao bảng mới: bảng cũ app.legacy_session_record, app.legacy_attendance_record (mig 105) đòi lớp đã nạp và chống trùng theo (lớp, ngày),
--   nên lớp học hai buổi một ngày mất dòng, em không còn lớp (Chờ xếp lớp, lớp đã bỏ) không nạp được. Hai bảng cũ để nguyên.
-- Luật Q-196 (anh chốt): lịch sử điểm danh cũ KHÔNG trừ giờ, KHÔNG vào tiền, báo cáo. Không hàm giờ, tiền, báo cáo nào đọc bảng này.
-- Làm gì:
--   (1) Bảng app.legacy_attendance_history, hai loại dòng:
--       BUOI  (lớp riêng): mỗi buổi một dòng: ngày, giờ bắt đầu, môn, loại buổi, giáo viên (chữ), tên lớp cũ (chữ), ký hiệu gốc, ghi chú.
--       THANG (lớp chung): mỗi em mỗi tháng một dòng: tên lớp cũ, năm-tháng, số buổi đi, số buổi nghỉ.
--       Khoá trùng: (tệp nguồn, dòng nguồn). Nạp lại tệp đã sửa thì cập nhật đúng dòng đó, không nhân đôi.
--   (2) app.import_legacy_attendance(loại, tên tệp, dòng, chạy thử?): chỉ Quản trị (ADMIN · Tạo); chạy thử không ghi (mặc định).
--   (3) app.student_legacy_attendance(học sinh, số dòng, bỏ qua): đọc cho hồ sơ học sinh, quyền như xem hồ sơ học sinh
--       (STUDENT · Xem phạm vi Toàn hệ thống, hoặc Cơ sở theo cơ sở HIỆN TẠI của học sinh). Giáo viên (Được phân công), phụ huynh, học sinh: chặn.
--   (4) Công cụ dọn một cơ sở ở staging (mig 852, 853) xoá cả bảng này theo branch_id.
-- Giao diện: chưa có (chờ khung Design). Cổng phụ huynh, học tập: không hiện.
-- SQL động: không.

select set_config('hmt.migration', 'on', false);

-- ---------------------------------------------------------------------------
-- 1. Bảng
-- ---------------------------------------------------------------------------
create table app.legacy_attendance_history (
  id uuid primary key default gen_random_uuid(),
  -- BUOI: một buổi của lớp riêng; THANG: tổng một tháng của lớp chung.
  record_kind text not null check (record_kind in ('BUOI', 'THANG')),
  student_id uuid not null references app.student (id),
  -- Mã học sinh cũ như trong tệp (đối chiếu khi nạp lại). Không trả ra ở hàm đọc (mig 1012: mã cũ không lộ ra giao diện).
  student_legacy_ref text not null,
  -- Cơ sở của học sinh lúc nạp: để công cụ dọn staging xoá theo cơ sở. Quyền đọc theo cơ sở HIỆN TẠI của học sinh, không theo cột này.
  branch_id uuid not null references app.branch (id),
  -- Tên lớp ở hệ thống cũ, giữ nguyên chữ (không cần lớp đã nạp).
  class_name_legacy text,
  -- Dòng BUOI.
  session_date date,
  start_time time,
  subject_code text,
  session_kind text,
  teacher_text text,
  symbol text,
  note text,
  -- Dòng THANG: ngày 1 của tháng.
  year_month date,
  present_count integer check (present_count >= 0),
  absent_count integer check (absent_count >= 0),
  -- Ngày để sắp xếp: ngày buổi, hoặc ngày 1 của tháng.
  occurred_on date generated always as (coalesce(session_date, year_month)) stored,
  -- Khoá chạy lại: tên tệp nguồn + số dòng trong tệp gốc.
  source_file text not null check (length(source_file) between 1 and 200), -- allow-number: độ dài tối đa tên tệp
  source_row integer not null check (source_row > 0),
  created_at timestamptz not null default now(),
  created_by uuid,
  updated_at timestamptz not null default now(),
  updated_by uuid,
  unique (source_file, source_row),
  -- Luật đủ cột theo loại dòng.
  constraint legacy_attendance_history_buoi_check check (
    record_kind <> 'BUOI' or (session_date is not null and symbol is not null and year_month is null
                              and present_count is null and absent_count is null)),
  constraint legacy_attendance_history_thang_check check (
    record_kind <> 'THANG' or (year_month is not null and extract(day from year_month) = 1 and class_name_legacy is not null
                               and present_count is not null and absent_count is not null and session_date is null))
);
comment on table app.legacy_attendance_history is 'Lịch sử điểm danh từ hệ thống cũ (Q-196), chỉ để xem ở hồ sơ học sinh. Không trừ giờ, không vào tiền, báo cáo. Ghi chỉ qua app.import_legacy_attendance.';
-- Chỉ mục (lý do): hồ sơ học sinh đọc theo em, mới nhất trước, phân trang (app.student_legacy_attendance).
create index legacy_attendance_history_student_idx on app.legacy_attendance_history (student_id, occurred_on desc);
-- Chỉ mục (lý do): công cụ dọn một cơ sở ở staging lọc theo branch_id.
create index legacy_attendance_history_branch_idx on app.legacy_attendance_history (branch_id);
-- (source_file, source_row) đã có chỉ mục của ràng buộc unique: nạp lại tìm theo khoá này.
select app.apply_standard('app.legacy_attendance_history');

-- RLS: đọc như hồ sơ học sinh (STUDENT · Xem), theo cơ sở hiện tại của học sinh; giáo viên (Được phân công) không đọc.
-- Đọc thẳng chỉ cấp THEO CỘT, không gồm student_legacy_ref (mã cũ có thể chứa SĐT phụ huynh, như mig 1012) và source_file.
-- Giao diện đọc qua app.student_legacy_attendance. Không ai ghi thẳng: chỉ hàm nạp (security definer).
alter table app.legacy_attendance_history enable row level security;
revoke all on app.legacy_attendance_history from public, anon, authenticated;
-- Chỉ nhân sự (vai trò có cổng CRM hoặc Giáo viên, app.is_staff): tài khoản cổng phụ huynh, học tập không đọc dù ma trận có quyền xem học sinh.
create policy legacy_attendance_history_read on app.legacy_attendance_history for select to authenticated
  using ((select app.is_staff())
         and ((select app.permission_scope('STUDENT', 'XEM')) = 'TOAN_HE_THONG'
              or ((select app.permission_scope('STUDENT', 'XEM')) = 'CO_SO'
                  and exists (select from app.student s
                               where s.id = student_id and s.branch_id = any ((select app.my_branch_ids())::uuid[])))));
grant select (id, record_kind, student_id, branch_id, class_name_legacy, session_date, start_time, subject_code, session_kind,
              teacher_text, symbol, note, year_month, present_count, absent_count, occurred_on, created_at, updated_at)
  on app.legacy_attendance_history to authenticated;

-- «Dọn dữ liệu một cơ sở» (mig 852, 853): lịch sử điểm danh cũ thuộc cơ sở, xoá cùng học sinh của cơ sở.
insert into app.purge_scope (table_name, action, phase) values ('app.legacy_attendance_history'::regclass, 'XOA', 1);

-- ---------------------------------------------------------------------------
-- 2. Nạp một dòng
-- ---------------------------------------------------------------------------
-- Làm gì: kiểm và ghi một dòng tệp. Ai gọi: chỉ app.import_legacy_attendance (không cấp cho người dùng).
-- Đầu vào: p_kind BUOI | THANG; p_file tên tệp nguồn; p_row một dòng; p_dry true thì không ghi.
-- Cột chung: co_so, hoc_sinh_ma_cu, nguon_dong (số dòng trong tệp gốc; không có thì lấy row), ten_lop_cu.
--   BUOI: ngay, ky_hieu (bắt buộc); gio_bat_dau (HH:MM), mon (mã danh mục Môn), loai_buoi, giao_vien, ghi_chu (tuỳ chọn).
--   THANG: ten_lop_cu, thang (yyyy-mm), so_buoi_di, so_buoi_nghi (bắt buộc).
-- Kết quả: {status TAO | DOI | GIU}.
create or replace function app.import_legacy_attendance_one(p_kind text, p_file text, p_row jsonb, p_dry boolean)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_branch_code text := app.import_txt(p_row, 'co_so');
  v_student_ref text := app.import_txt(p_row, 'hoc_sinh_ma_cu');
  v_src_txt text := coalesce(app.import_txt(p_row, 'nguon_dong'), p_row ->> 'row');
  v_class text := app.import_txt(p_row, 'ten_lop_cu');
  v_txt text;
  v_num numeric;
  v_branch uuid;
  st app.student;
  n app.legacy_attendance_history;
  r app.legacy_attendance_history;
begin
  -- Luật cột chung: cơ sở và mã học sinh cũ bắt buộc.
  if v_branch_code is null or v_student_ref is null then
    perform app.raise_error('HMT_NAP_THIEU_COT', 'Thiếu cột co_so hoặc hoc_sinh_ma_cu.');
  end if;
  -- Luật khoá chạy lại: số dòng trong tệp gốc là số nguyên dương.
  if v_src_txt is null or v_src_txt !~ '^0*[1-9][0-9]{0,8}$' then
    perform app.raise_error('HMT_NAP_DONG_NGUON_SAI', 'Cột nguon_dong phải là số dòng trong tệp gốc (số nguyên dương).');
  end if;
  -- Luật cơ sở: mã cơ sở có thật.
  select id into v_branch from app.branch where code = v_branch_code;
  if v_branch is null then
    perform app.raise_error('HMT_NAP_CO_SO_SAI', 'Không có cơ sở theo cột co_so.');
  end if;
  -- Luật phạm vi: quản trị chỉ có quyền ở cơ sở của mình thì chỉ nạp cho cơ sở đó.
  if app.permission_scope('ADMIN', 'TAO') = 'CO_SO' and not (v_branch = any (app.my_branch_ids()::uuid[])) then
    perform app.raise_error('HMT_NAP_NGOAI_CO_SO', 'Chỉ nạp được lịch sử điểm danh của cơ sở mình.');
  end if;
  -- Luật học sinh: khớp mã cũ đã nạp ở đúng cơ sở của dòng (mã cũ có thể trùng giữa các cơ sở).
  select * into st from app.student where legacy_ref = v_student_ref and branch_id = v_branch order by created_at, id limit 1;
  if st.id is null then
    if exists (select from app.student where legacy_ref = v_student_ref) then
      perform app.raise_error('HMT_NAP_KHAC_CO_SO', 'Học sinh theo hoc_sinh_ma_cu thuộc cơ sở khác với cột co_so.');
    end if;
    perform app.raise_error('HMT_NAP_HOC_SINH_CHUA_CO', 'Không tìm thấy học sinh theo hoc_sinh_ma_cu. Nạp tab Học sinh trước.');
  end if;

  n.record_kind := p_kind;
  n.student_id := st.id;
  n.student_legacy_ref := v_student_ref;
  n.branch_id := v_branch;
  n.class_name_legacy := v_class;
  if p_kind = 'BUOI' then
    -- Luật BUOI: ngày buổi bắt buộc (yyyy-mm-dd).
    n.session_date := app.import_date(p_row, 'ngay');
    -- Luật BUOI: ký hiệu gốc bắt buộc (x, P, KP, N, M… giữ nguyên chữ của tệp).
    n.symbol := app.import_txt(p_row, 'ky_hieu');
    if n.symbol is null then
      perform app.raise_error('HMT_NAP_THIEU_COT', 'Thiếu giá trị cột ky_hieu.');
    end if;
    -- Luật BUOI: giờ bắt đầu (tuỳ chọn) dạng HH:MM.
    v_txt := app.import_txt(p_row, 'gio_bat_dau');
    if v_txt is not null then
      if v_txt !~ '^([01]?[0-9]|2[0-3]):[0-5][0-9]$' then
        perform app.raise_error('HMT_NAP_GIO_SAI', 'Cột gio_bat_dau phải có dạng HH:MM, ví dụ 17:30.');
      end if;
      n.start_time := v_txt::time;
    end if;
    -- Luật BUOI: môn (tuỳ chọn) là mã trong danh mục Môn.
    n.subject_code := app.import_txt(p_row, 'mon');
    if n.subject_code is not null
       and not exists (select from app.catalog_item i where i.catalog_code = 'SUBJECT' and i.code = n.subject_code) then
      perform app.raise_error('HMT_NAP_MON_SAI', 'Cột mon không có trong danh mục Môn.');
    end if;
    n.session_kind := app.import_txt(p_row, 'loai_buoi');
    n.teacher_text := app.import_txt(p_row, 'giao_vien');
    n.note := app.import_txt(p_row, 'ghi_chu');
  else
    -- Luật THANG: tên lớp cũ bắt buộc.
    if v_class is null then
      perform app.raise_error('HMT_NAP_THIEU_COT', 'Thiếu giá trị cột ten_lop_cu.');
    end if;
    -- Luật THANG: tháng dạng yyyy-mm.
    v_txt := app.import_txt(p_row, 'thang');
    if v_txt is null or v_txt !~ '^[0-9]{4}-(0[1-9]|1[0-2])$' then
      perform app.raise_error('HMT_NAP_THANG_SAI', 'Cột thang phải có dạng yyyy-mm, ví dụ 2026-09.');
    end if;
    n.year_month := (v_txt || '-01')::date;
    -- Luật THANG: số buổi đi, số buổi nghỉ là số nguyên không âm.
    v_num := app.import_num(p_row, 'so_buoi_di');
    if v_num is null then
      perform app.raise_error('HMT_NAP_THIEU_COT', 'Thiếu giá trị cột so_buoi_di.');
    end if;
    if v_num < 0 or v_num <> trunc(v_num) then
      perform app.raise_error('HMT_NAP_SO_BUOI_SAI', 'Cột so_buoi_di phải là số nguyên không âm.');
    end if;
    n.present_count := v_num::integer;
    v_num := app.import_num(p_row, 'so_buoi_nghi');
    if v_num is null then
      perform app.raise_error('HMT_NAP_THIEU_COT', 'Thiếu giá trị cột so_buoi_nghi.');
    end if;
    if v_num < 0 or v_num <> trunc(v_num) then
      perform app.raise_error('HMT_NAP_SO_BUOI_SAI', 'Cột so_buoi_nghi phải là số nguyên không âm.');
    end if;
    n.absent_count := v_num::integer;
  end if;

  -- Luật chạy lại: cùng tệp, cùng dòng nguồn thì cập nhật, không thêm dòng.
  select * into r from app.legacy_attendance_history where source_file = p_file and source_row = v_src_txt::integer;
  if r.id is not null then
    if r.record_kind <> p_kind then
      perform app.raise_error('HMT_NAP_TRUNG_DONG_KHAC_LOAI', 'Dòng nguồn này của tệp đã nạp ở loại khác (buổi hoặc tháng).');
    end if;
    -- Không kéo dòng của cơ sở khác về cơ sở của dòng mới (như mig 934).
    if r.branch_id <> v_branch then
      perform app.raise_error('HMT_NAP_TRUNG_MA_CO_SO_KHAC', 'Dòng nguồn này của tệp đã nạp cho cơ sở khác: không sửa được từ dòng này.');
    end if;
    if (r.student_id, r.student_legacy_ref, r.class_name_legacy, r.session_date, r.start_time, r.subject_code, r.session_kind,
        r.teacher_text, r.symbol, r.note, r.year_month, r.present_count, r.absent_count)
       is not distinct from
       (n.student_id, n.student_legacy_ref, n.class_name_legacy, n.session_date, n.start_time, n.subject_code, n.session_kind,
        n.teacher_text, n.symbol, n.note, n.year_month, n.present_count, n.absent_count) then
      return jsonb_build_object('status', 'GIU');
    end if;
    if not p_dry then
      update app.legacy_attendance_history
         set student_id = n.student_id, student_legacy_ref = n.student_legacy_ref, class_name_legacy = n.class_name_legacy,
             session_date = n.session_date, start_time = n.start_time, subject_code = n.subject_code, session_kind = n.session_kind,
             teacher_text = n.teacher_text, symbol = n.symbol, note = n.note, year_month = n.year_month,
             present_count = n.present_count, absent_count = n.absent_count
       where id = r.id;
    end if;
    return jsonb_build_object('status', 'DOI');
  end if;
  if not p_dry then
    insert into app.legacy_attendance_history (record_kind, student_id, student_legacy_ref, branch_id, class_name_legacy, session_date,
                                               start_time, subject_code, session_kind, teacher_text, symbol, note, year_month,
                                               present_count, absent_count, source_file, source_row)
    values (n.record_kind, n.student_id, n.student_legacy_ref, n.branch_id, n.class_name_legacy, n.session_date,
            n.start_time, n.subject_code, n.session_kind, n.teacher_text, n.symbol, n.note, n.year_month,
            n.present_count, n.absent_count, p_file, v_src_txt::integer);
  end if;
  return jsonb_build_object('status', 'TAO');
end;
$$;
revoke execute on function app.import_legacy_attendance_one(text, text, jsonb, boolean) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- 3. Nạp cả tệp
-- ---------------------------------------------------------------------------
-- Làm gì: chạy app.import_legacy_attendance_one cho từng dòng, mỗi dòng một giao dịch con (dòng lỗi không làm hỏng dòng khác).
-- Ai gọi: chỉ Quản trị (ADMIN · Tạo, như nạp dữ liệu cũ), qua rpc.
-- Đầu vào: p_kind BUOI | THANG; p_file_name tên tệp nguồn (khoá chạy lại cùng số dòng); p_rows mảng dòng (tối đa import_max_rows;
--   khoá row = số dòng để báo lỗi); p_dry mặc định true = chạy thử, không ghi.
-- Kết quả: {dry, kind, total, tao, doi, giu, loi, rows: [{row, status TAO|DOI|GIU|LOI, error_code, message}]}. Không trả mã cũ, tên.
create or replace function app.import_legacy_attendance(p_kind text, p_file_name text, p_rows jsonb, p_dry boolean default true)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_max integer := app.get_setting_int('import_max_rows');
  v_file text := nullif(btrim(coalesce(p_file_name, '')), '');
  v_row jsonb;
  v_i integer := 0;
  v_rown integer;
  v_one jsonb;
  v_rows jsonb := '[]'::jsonb;
  v_tao integer := 0;
  v_doi integer := 0;
  v_giu integer := 0;
  v_loi integer := 0;
  v_hint text;
  v_msg text;
  v_key text;
  v_seen text[] := '{}';
begin
  -- Luật: chỉ Quản trị nạp.
  if not app.has_permission('ADMIN', 'TAO') then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Chỉ quản trị viên được nạp lịch sử điểm danh cũ.');
  end if;
  -- Luật loại dòng: BUOI (lớp riêng) hoặc THANG (lớp chung).
  if p_kind is null or p_kind not in ('BUOI', 'THANG') then
    perform app.raise_error('HMT_LOAI_NAP_SAI', 'Loại nạp phải là BUOI (từng buổi) hoặc THANG (tổng theo tháng).');
  end if;
  -- Luật khoá chạy lại: phải có tên tệp nguồn.
  if v_file is null or length(v_file) > 200 then -- allow-number: độ dài tối đa tên tệp, như cột source_file
    perform app.raise_error('HMT_NAP_THIEU_TEN_TEP', 'Cần tên tệp nguồn (tối đa 200 ký tự) để nạp lại không bị trùng.');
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
      -- Luật một lần gửi: hai dòng cùng dòng nguồn thì dòng sau lỗi (chạy thử cũng báo, không đợi chạy thật mới thành DOI).
      v_key := coalesce(app.import_txt(v_row, 'nguon_dong'), v_row ->> 'row');
      if v_key is not null and v_key = any (v_seen) then
        perform app.raise_error('HMT_NAP_TRUNG_DONG_TRONG_TEP', 'Dòng nguồn này lặp lại trong cùng lần nạp.');
      end if;
      v_seen := v_seen || v_key;
      v_one := app.import_legacy_attendance_one(p_kind, v_file, v_row, coalesce(p_dry, true));
      case v_one ->> 'status'
        when 'TAO' then v_tao := v_tao + 1;
        when 'DOI' then v_doi := v_doi + 1;
        else v_giu := v_giu + 1;
      end case;
      v_rows := v_rows || jsonb_build_array(v_one || jsonb_build_object('row', v_rown, 'error_code', null, 'message', null));
    exception when others then
      get stacked diagnostics v_hint = pg_exception_hint, v_msg = message_text;
      v_loi := v_loi + 1;
      -- Chỉ lấy câu lỗi nghiệp vụ của ta (HMT_*); lỗi lạ không chép nội dung (có thể chứa dữ liệu cá nhân).
      v_rows := v_rows || jsonb_build_array(jsonb_build_object('row', v_rown, 'status', 'LOI',
        'error_code', case when v_hint like 'HMT\_%' then v_hint else 'HMT_LOI_KHAC' end,
        'message', case when v_hint like 'HMT\_%' then v_msg else 'Lỗi không xác định ở dòng này.' end));
    end;
  end loop;
  return jsonb_build_object('dry', coalesce(p_dry, true), 'kind', p_kind, 'total', v_i, 'tao', v_tao, 'doi', v_doi, 'giu', v_giu,
                            'loi', v_loi, 'rows', v_rows);
end;
$$;
revoke execute on function app.import_legacy_attendance(text, text, jsonb, boolean) from public, anon;
grant execute on function app.import_legacy_attendance(text, text, jsonb, boolean) to authenticated;

-- ---------------------------------------------------------------------------
-- 4. Đọc cho hồ sơ học sinh
-- ---------------------------------------------------------------------------
-- Làm gì: lịch sử điểm danh cũ của một em, mới nhất trước, phân trang ở máy chủ; kèm đếm theo ký hiệu (dòng BUOI) và tổng đi, nghỉ (dòng THANG)
--   trên mọi dòng của em (không chỉ trang đang xem).
-- Ai gọi: người có STUDENT · Xem phạm vi Toàn hệ thống, hoặc Cơ sở mà học sinh thuộc một cơ sở của mình (cơ sở hiện tại của học sinh).
--   Giáo viên, trợ giảng (Được phân công), phụ huynh, học sinh: chặn (Q-196).
-- Đầu vào: p_student_id; p_limit (mặc định list_page_size_default, tối đa list_page_size_max); p_offset.
-- Kết quả: {total, symbol_counts {ký hiệu: số buổi}, month_totals {present, absent}, rows: [{id, record_kind, occurred_on, session_date,
--   start_time, subject_code, session_kind, teacher_text, class_name_legacy, symbol, note, year_month, present_count, absent_count}]}.
--   Không trả mã học sinh cũ, tên tệp.
create or replace function app.student_legacy_attendance(p_student_id uuid, p_limit integer default null, p_offset integer default 0)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_branch uuid;
  v_scope text := app.permission_scope('STUDENT', 'XEM');
  v_limit integer;
  v_offset integer := greatest(coalesce(p_offset, 0), 0);
begin
  select branch_id into v_branch from app.student where id = p_student_id;
  if v_branch is null then
    perform app.raise_error('HMT_KHONG_TIM_THAY', 'Không tìm thấy học sinh.');
  end if;
  -- Luật quyền (Q-196): như xem hồ sơ học sinh, theo cơ sở hiện tại của học sinh; phạm vi Được phân công (giáo viên) không xem.
  --   Chỉ nhân sự (app.is_staff): tài khoản cổng phụ huynh, học tập bị chặn dù ma trận có quyền xem học sinh của con mình.
  --   Không có quyền (phạm vi rỗng) là chặn: coalesce để NULL không lọt qua câu if.
  if not coalesce(app.is_staff(), false)
     or not coalesce(v_scope = 'TOAN_HE_THONG' or (v_scope = 'CO_SO' and v_branch = any (app.my_branch_ids()::uuid[])), false) then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền xem lịch sử điểm danh cũ của học sinh này.');
  end if;
  -- Luật phân trang: mặc định và tối đa theo tham số danh sách.
  v_limit := least(greatest(coalesce(p_limit, app.get_setting_int('list_page_size_default')), 1), app.get_setting_int('list_page_size_max'));
  return jsonb_build_object(
    'total', (select count(*) from app.legacy_attendance_history h where h.student_id = p_student_id),
    'symbol_counts', (select coalesce(jsonb_object_agg(s.symbol, s.n), '{}'::jsonb)
                        from (select h.symbol, count(*) as n from app.legacy_attendance_history h
                               where h.student_id = p_student_id and h.record_kind = 'BUOI' group by h.symbol) s),
    'month_totals', (select jsonb_build_object('present', coalesce(sum(h.present_count), 0), 'absent', coalesce(sum(h.absent_count), 0))
                       from app.legacy_attendance_history h where h.student_id = p_student_id and h.record_kind = 'THANG'),
    'rows', (select coalesce(jsonb_agg(to_jsonb(x) order by x.occurred_on desc, x.start_time desc nulls last, x.id), '[]'::jsonb)
               from (select h.id, h.record_kind, h.occurred_on, h.session_date, h.start_time, h.subject_code, h.session_kind, h.teacher_text,
                            h.class_name_legacy, h.symbol, h.note, h.year_month, h.present_count, h.absent_count
                       from app.legacy_attendance_history h
                      where h.student_id = p_student_id
                      order by h.occurred_on desc, h.start_time desc nulls last, h.id
                      limit v_limit offset v_offset) x));
end;
$$;
revoke execute on function app.student_legacy_attendance(uuid, integer, integer) from public, anon;
grant execute on function app.student_legacy_attendance(uuid, integer, integer) to authenticated;

select set_config('hmt.migration', '', false);
