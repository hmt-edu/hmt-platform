-- Migration 1120 (code-d, Chat 18:51 26/12 cấp số; Tester 18:31): DOANH SỐ CŨ CÓ «NGUỒN HS».
-- Vì sao: báo cáo kinh doanh tháng 12 ghi toàn bộ doanh số học sinh mới của dữ liệu cũ là «Chưa ghi nguồn», trong khi sổ HSM có cột «Nguồn HS».
--   Bảng doanh số lịch sử (app.legacy_revenue, mig 934) không có cột nguồn, hàm nạp không nhận cột này, và báo cáo gán nguồn trống cho dòng cũ.
-- Làm gì:
--   (1) app.legacy_revenue thêm cột source_code (mã danh mục Nguồn, có thể trống).
--   (2) app.import_legacy_revenue_one (bản mig 952, bản thay cả hàm mới nhất; không mig nào vá thân sau đó): nhận cột nguon TUỲ CHỌN, khớp danh
--       mục Nguồn theo mã, tên hoặc tên cũ (không phân biệt hoa thường, dấu, khoảng trắng); không khớp thì để trống kèm cảnh báo
--       NGUON_KHONG_KHOP, không tự tạo danh mục. Chạy lại: so cả nguồn (khác thì DOI); tệp không có cột nguon thì giữ nguồn đã nạp.
--   (3) app.bckd_orders (bản mig 934, đã vá mig 1119): dòng lịch sử trả nguồn của dòng thay vì trống. Mọi chiều nguồn đọc từ đây
--       (M01 doanh số theo nguồn, app.bckd_sale_events, biểu đồ doanh số tuyển mới theo nguồn) nhận nguồn của dòng cũ.
--   (4) app.bckd_sale_new_students (bản mig 1076): học sinh mới từ dòng lịch sử lấy nguồn của dòng.
-- Không đổi: số tiền, tổng, cách đếm học sinh mới, kỳ, phạm vi; chỉ đổi dòng cũ nằm ở nhóm nguồn nào. Nhân viên phụ trách của dòng cũ: chưa nạp
--   (sổ chỉ có tên người, chưa có cách khớp tài khoản an toàn), vẫn «Chưa ghi».
-- Quyền: không đổi (hàm nạp chỉ Quản trị ADMIN · Tạo; các hàm báo cáo nội bộ, không cấp cho ai).
-- Chỉ mục: không thêm. Báo cáo lọc legacy_revenue theo (branch_id, revenue_on) đã có chỉ mục rồi gom theo nguồn trên tập đó; không lọc theo nguồn.
-- Dữ liệu đã nạp: nguồn trống tới khi nạp lại tệp có cột nguon (chạy lại theo mã dòng cũ, không nhân đôi).

select set_config('hmt.migration', 'on', false);

-- (1)
alter table app.legacy_revenue add column source_code text;
comment on column app.legacy_revenue.source_code is 'Mig 1120: mã danh mục Nguồn (SOURCE) khớp từ cột «Nguồn HS» của sổ; trống = chưa ghi hoặc không khớp danh mục.';

-- (2) Làm gì: kiểm và (khi không chạy thử) ghi một dòng doanh số lịch sử. Ai gọi: app.import_legacy_revenue (nội bộ).
-- Đầu vào: {ma_dong_cu, co_so, hoc_sinh_ma_cu, ngay (yyyy-mm-dd), so_tien_dong, loai (MOI|TAI_TUC), mon?, khoi?, nguon?}.
-- Kết quả: {status TAO|DOI|GIU, amount, warnings}. Lỗi có mã. Thân bản mig 952, thêm các đoạn «Mig 1120».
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
  -- Mig 1120: cột nguon tuỳ chọn («Nguồn HS» của sổ HSM). Không có cột thì chạy lại giữ nguồn đã nạp.
  v_has_source boolean := p_row ? 'nguon';
  v_source_in text := app.import_txt(p_row, 'nguon');
  v_source text;
  v_source_n integer;
  v_day date;
  v_cutoff date;
  v_money numeric;
  v_branch uuid;
  st app.student;
  v_matches integer;
  v_warnings jsonb := '[]'::jsonb;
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
  -- Luật phạm vi: quản trị chỉ có quyền ở cơ sở của mình thì chỉ nạp cho cơ sở đó.
  if app.permission_scope('ADMIN', 'TAO') = 'CO_SO' and not (v_branch = any (app.my_branch_ids()::uuid[])) then
    perform app.raise_error('HMT_NAP_NGOAI_CO_SO', 'Chỉ nạp được doanh số lịch sử của cơ sở mình.');
  end if;
  -- Luật ngày cắt (Chat 12:04): chỉ nhận ngày trước ngày cắt của cơ sở (tham số bc_legacy_cutoff).
  v_cutoff := app.get_setting('bc_legacy_cutoff', v_branch)::date;
  if v_day >= v_cutoff then
    perform app.raise_error('HMT_NAP_SAU_NGAY_CAT',
      format('Ngày %s không trước ngày cắt doanh số lịch sử của cơ sở (%s): doanh số từ ngày cắt lấy từ đơn trên hệ thống.',
             to_char(v_day, 'DD/MM/YYYY'), to_char(v_cutoff, 'DD/MM/YYYY')));
  end if;
  -- Luật học sinh: khớp mã cũ đã nạp ở đúng cơ sở của dòng trước (mã cũ có thể trùng giữa các cơ sở).
  select * into st from app.student where legacy_ref = v_student_ref and branch_id = v_branch order by created_at, id limit 1;
  -- Luật mig 942 (Chat 14:00): không có ở cơ sở của dòng thì nhận học sinh đang thuộc cơ sở khác (em chuyển cơ sở), khi mã cũ chỉ khớp
  --   MỘT học sinh. Doanh số vẫn ghi cho cơ sở của dòng (cột co_so), không đổi cơ sở của học sinh; trả cảnh báo HS_CO_SO_KHAC.
  if st.id is null then
    select count(*) into v_matches from app.student where legacy_ref = v_student_ref;
    if v_matches > 1 then
      perform app.raise_error('HMT_NAP_HS_TRUNG_MA_CO_SO_KHAC',
        'Mã học sinh cũ (hoc_sinh_ma_cu) khớp nhiều học sinh ở các cơ sở khác: không biết gắn em nào.');
    end if;
    select * into st from app.student where legacy_ref = v_student_ref;
    if st.id is null then
      perform app.raise_error('HMT_NAP_HOC_SINH_CHUA_CO', 'Không tìm thấy học sinh theo hoc_sinh_ma_cu. Nạp tab Học sinh trước.');
    end if;
    v_warnings := v_warnings || jsonb_build_array(jsonb_build_object('code', 'HS_CO_SO_KHAC',
      'message', format('Học sinh đang thuộc cơ sở %s; doanh số ghi cho cơ sở %s, không đổi cơ sở của học sinh.',
                        (select b.code from app.branch b where b.id = st.branch_id), v_branch_code)));
  end if;
  -- Luật môn (tuỳ chọn): mã môn trong danh mục.
  if v_subject is not null and not exists (select from app.catalog_item i where i.catalog_code = 'SUBJECT' and i.code = v_subject) then
    perform app.raise_error('HMT_NAP_MON_SAI', 'Cột mon không có trong danh mục Môn.');
  end if;
  -- Luật khối: cột khoi (số khối) nếu có, không thì khối của học sinh lúc nạp; mã khối hai chữ số như mig 931.
  v_grade := case when v_grade is not null then 'K' || lpad(v_grade, 2, '0') -- allow-number: độ rộng 2 chữ số của mã khối
                  -- Mig 952: file không có khối thì chụp khối tính từ năm sinh của em (app.student_grade), không đọc cột student.grade cũ.
                  when app.student_grade(st.birth_year, st.branch_id) is not null
                    then 'K' || lpad(app.student_grade(st.birth_year, st.branch_id)::text, 2, '0') end; -- allow-number: độ rộng 2 chữ số của mã khối
  if v_grade is not null and not exists (select from app.catalog_item i where i.catalog_code = 'PRODUCT_GRADE' and i.code = v_grade) then
    perform app.raise_error('HMT_NAP_KHOI_SAI', 'Cột khoi không có trong danh mục Khối.');
  end if;
  -- Luật nguồn (mig 1120, tuỳ chọn): cột nguon là tên nguồn ghi trong sổ; khớp danh mục Nguồn (SOURCE) theo mã, tên hoặc tên cũ (legacy_ref),
  --   không phân biệt hoa thường, dấu, khoảng trắng thừa. Không khớp hoặc khớp nhiều mục thì để trống (báo cáo ghi «Chưa ghi nguồn») và
  --   cảnh báo NGUON_KHONG_KHOP; dòng vẫn nạp, không tự tạo danh mục (Chat 18:51 26/12).
  if v_source_in is not null then
    select count(distinct i.code), min(i.code) into v_source_n, v_source
      from app.catalog_item i
     where i.catalog_code = 'SOURCE'
       and (upper(i.code) = upper(btrim(v_source_in))
            or app.fold_text(regexp_replace(btrim(i.name), '\s+', ' ', 'g')) = app.fold_text(regexp_replace(btrim(v_source_in), '\s+', ' ', 'g'))
            or app.fold_text(regexp_replace(btrim(i.legacy_ref), '\s+', ' ', 'g')) = app.fold_text(regexp_replace(btrim(v_source_in), '\s+', ' ', 'g')));
    if v_source_n <> 1 then
      v_source := null;
      v_warnings := v_warnings || jsonb_build_array(jsonb_build_object('code', 'NGUON_KHONG_KHOP',
        'message', format('Nguồn «%s» %s danh mục Nguồn: dòng vẫn nạp, báo cáo ghi «Chưa ghi nguồn».', v_source_in,
                          case when v_source_n = 0 then 'không khớp' else 'khớp nhiều mục trong' end)));
    end if;
  end if;

  -- Luật chạy lại: cùng mã dòng cũ thì không thêm dòng; số giống hệt → GIU, khác → DOI (sửa file nguồn rồi nạp lại).
  select * into r from app.legacy_revenue where legacy_ref = v_ref;
  if r.id is not null then
    -- Luật (Chat 12:26): mã dòng cũ đã có ở cơ sở khác thì không cập nhật (không kéo dòng của cơ sở khác về cơ sở của dòng mới).
    if r.branch_id <> v_branch then
      perform app.raise_error('HMT_NAP_TRUNG_MA_CO_SO_KHAC', 'Mã dòng cũ (ma_dong_cu) đã nạp cho cơ sở khác: không sửa được từ dòng này.');
    end if;
    -- Mig 1120: tệp không có cột nguon (tệp cũ) thì giữ nguồn đã nạp, không xoá.
    if not v_has_source then
      v_source := r.source_code;
    end if;
    if r.branch_id = v_branch and r.student_id = st.id and r.revenue_on = v_day and r.amount = v_money::bigint
       and r.sale_kind = v_kind and r.subject_code is not distinct from v_subject and r.grade_code is not distinct from v_grade
       and r.source_code is not distinct from v_source then
      return jsonb_build_object('status', 'GIU', 'amount', r.amount, 'warnings', v_warnings);
    end if;
    if not p_dry then
      update app.legacy_revenue
         set branch_id = v_branch, student_id = st.id, revenue_on = v_day, amount = v_money::bigint, sale_kind = v_kind,
             subject_code = v_subject, grade_code = v_grade, source_code = v_source
       where id = r.id;
    end if;
    return jsonb_build_object('status', 'DOI', 'amount', v_money::bigint, 'warnings', v_warnings);
  end if;
  if not p_dry then
    insert into app.legacy_revenue (legacy_ref, branch_id, student_id, revenue_on, amount, sale_kind, subject_code, grade_code, source_code)
    values (v_ref, v_branch, st.id, v_day, v_money::bigint, v_kind, v_subject, v_grade, v_source);
  end if;
  return jsonb_build_object('status', 'TAO', 'amount', v_money::bigint, 'warnings', v_warnings);
end;
$$;

revoke execute on function app.import_legacy_revenue_one(jsonb, boolean) from public, anon, authenticated;

-- Vá thân đang chạy: thay đúng số lần, khác thì dừng migration.
drop function if exists pg_temp.patch_fn(regprocedure, text, text, integer);
create function pg_temp.patch_fn(p_fn regprocedure, p_old text, p_new text, p_times integer) returns void language plpgsql as $f$
declare
  v_def text := pg_get_functiondef(p_fn);
  v_n int := (length(v_def) - length(replace(v_def, p_old, ''))) / length(p_old);
begin
  if v_n <> p_times then
    raise exception 'Mig 1120: % chỗ thay «%» khớp % lần (phải đúng %): thân hàm đã khác, xem lại', p_fn, p_old, v_n, p_times;
  end if;
  execute replace(v_def, p_old, p_new);
end $f$;

-- (3) Luật Q-116 sửa (mig 1120): dòng lịch sử vẫn không có nhân viên, nhưng có nguồn nếu tệp có cột nguon.
select pg_temp.patch_fn('app.bckd_orders(date,date,uuid[])'::regprocedure,
  'select lr.id, lr.branch_id, lr.revenue_on, 1, lr.sale_kind, null::uuid, null::text, lr.amount, 0::bigint, 1',
  'select lr.id, lr.branch_id, lr.revenue_on, 1, lr.sale_kind, null::uuid, lr.source_code, lr.amount, 0::bigint, 1', 1);

-- (4) Học sinh mới từ dòng lịch sử: nguồn của sự kiện (= nguồn của dòng, qua (3)).
select pg_temp.patch_fn('app.bckd_sale_new_students(date,date,uuid[])'::regprocedure,
  'select e.branch_id, lr.student_id, e.event_on, 1, null, null, null, null, lr.grade_code',
  'select e.branch_id, lr.student_id, e.event_on, 1, null, e.source_code, null, null, lr.grade_code', 1);

drop function pg_temp.patch_fn(regprocedure, text, text, integer);

select set_config('hmt.migration', '', false);
