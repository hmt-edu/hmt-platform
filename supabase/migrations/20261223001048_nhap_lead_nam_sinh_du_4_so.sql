-- Mig 1048 (Soi UX TS dòng 56, Code F kiểm 14:19 23/12): nhập Lead từ file, năm sinh «13» không bị báo ở bước Xem trước.
-- Nguyên nhân: app.import_one_lead (mig 032) chỉ kiểm năm sinh là số; mốc ≥ 1900 chỉ là ràng buộc bảng nên chạy lúc chèn.
-- Dòng trùng SĐT thì app.create_lead dừng ở HMT_SDT_TRUNG trước khi chèn, nên lỗi năm sinh không bao giờ hiện; dòng không
-- trùng thì hiện câu tiếng Anh của Postgres.
-- Sửa: vá thân đang chạy của app.import_one_lead (pg_get_functiondef, đúng một chỗ). Ngay sau khi đọc năm sinh: không đủ
-- 4 chữ số hoặc nhỏ hơn mốc của bảng (1900) thì báo HMT_NAM_SINH_SAI bằng câu tiếng Việt. Lỗi này đi nhánh «lỗi» của
-- app.import_leads, nên dòng trùng SĐT báo cả năm sinh lẫn trùng (mig 986).
-- Không đổi bảng, quyền, chữ ký hàm.

drop function if exists pg_temp.patch_fn(regprocedure, text, text);
create function pg_temp.patch_fn(p_fn regprocedure, p_old text, p_new text) returns void language plpgsql as $f$
declare
  v_def text := pg_get_functiondef(p_fn);
  v_n int := (length(v_def) - length(replace(v_def, p_old, ''))) / length(p_old);
begin
  if v_n <> 1 then
    raise exception 'Mig 1048: % chỗ thay khớp % lần (phải đúng 1): thân hàm đã khác, xem lại', p_fn, v_n;
  end if;
  execute replace(v_def, p_old, p_new);
end $f$;

select pg_temp.patch_fn('app.import_one_lead(jsonb,jsonb)'::regprocedure,
$old$  exception when invalid_text_representation then
    perform app.raise_error('HMT_NAM_SINH_SAI', 'Năm sinh học sinh phải là số, ví dụ 2012.');
  end;
$old$,
$new$  exception when invalid_text_representation then
    perform app.raise_error('HMT_NAM_SINH_SAI', 'Năm sinh học sinh phải là số, ví dụ 2012.');
  end;
  -- Luật (mig 1048, Soi UX TS 56): năm sinh ghi đủ 4 số và không nhỏ hơn mốc của bảng (ràng buộc student_birth_year >= 1900),
  -- kiểm ngay ở đây để Xem trước báo cả khi dòng trùng SĐT (create_lead dừng ở trùng SĐT trước khi chèn).
  if v_year is not null and (btrim(p_row ->> 'student_birth_year') !~ '^[0-9]{4}$' or v_year < 1900) then -- allow-number: mốc năm sinh của bảng
    perform app.raise_error('HMT_NAM_SINH_SAI', 'Năm sinh ghi đủ 4 số, ví dụ 2012.');
  end if;
$new$);

drop function pg_temp.patch_fn(regprocedure, text, text);
