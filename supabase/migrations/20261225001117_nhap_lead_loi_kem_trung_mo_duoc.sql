-- Mig 1117 (Soi UX TS dòng 56, Code E kiểm staging 25/12): nhập Lead từ file, dòng vừa lỗi vừa trùng SĐT chỉ có câu
-- «… Cũng trùng SĐT với LD…», mã hồ sơ trùng là chữ thường, không bấm mở được như dòng chỉ trùng (mig 1002).
-- Nguyên nhân: nhánh «lỗi» của app.import_leads (mig 986, 1002) không trả id, loại, mã hồ sơ trùng.
-- Sửa: vá thân đang chạy của app.import_leads (pg_get_functiondef, đúng một chỗ). Nhánh lỗi trả thêm dup_code, dup_id,
-- dup_kind theo đúng luật 1002: hồ sơ ngoài phạm vi thì không có id, loại, mã (E67); trùng với lead vừa tạo từ dòng trước
-- trong cùng file thì không trả id (lúc xem trước lead đó bị hoàn tác), mã vẫn hiện.
-- Không đổi bảng, quyền, chữ ký hàm; câu message giữ nguyên.

drop function if exists pg_temp.patch_fn(regprocedure, text, text);
create function pg_temp.patch_fn(p_fn regprocedure, p_old text, p_new text) returns void language plpgsql as $f$
declare
  v_def text := pg_get_functiondef(p_fn);
  v_n int := (length(v_def) - length(replace(v_def, p_old, ''))) / length(p_old);
begin
  if v_n <> 1 then
    raise exception 'Mig 1117: % chỗ thay khớp % lần (phải đúng 1): thân hàm đã khác, xem lại', p_fn, v_n;
  end if;
  execute replace(v_def, p_old, p_new);
end $f$;

select pg_temp.patch_fn('app.import_leads(jsonb,boolean,jsonb,text)'::regprocedure,
$old$          v_exist := null;
          select coalesce(d.code, 'hồ sơ có sẵn') into v_exist from app.find_duplicate_contacts(v_row ->> 'parent_phone') d order by d.kind, d.code limit 1;
          v_result := v_result || jsonb_build_object('row', v_rown, 'status', 'LOI', 'code', null,
                                                     'duplicate', v_exist is not null,
$old$,
$new$          v_exist := null;
          select coalesce(d.code, 'hồ sơ có sẵn'), d.id, d.kind into v_exist, v_dup_id, v_dup_kind
            from app.find_duplicate_contacts(v_row ->> 'parent_phone') d order by d.kind, d.code limit 1;
          -- Luật 1117 (Soi UX TS 56): dòng lỗi mà trùng SĐT cũng trả id, loại, mã hồ sơ trùng để giao diện mở được, như luật 1002.
          -- Trùng lead vừa tạo từ dòng trước trong cùng file thì không trả id (xem trước hoàn tác lead đó).
          if v_dup_id = any (v_ids) then
            v_dup_id := null;
          end if;
          v_result := v_result || jsonb_build_object('row', v_rown, 'status', 'LOI', 'code', null,
                                                     'dup_id', v_dup_id,
                                                     'dup_kind', case when v_dup_id is not null then v_dup_kind end,
                                                     'dup_code', case when v_exist is distinct from 'hồ sơ có sẵn' then v_exist end,
                                                     'duplicate', v_exist is not null,
$new$);

drop function pg_temp.patch_fn(regprocedure, text, text);
