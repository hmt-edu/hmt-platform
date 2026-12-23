-- Migration 1039 (Chat 13:33 23/12, cấp số 1039; Soi UX 22/12 TS-01 dòng 27, phần còn lại «chỉ dòng đã chọn»). Rủi ro VỪA: xuất có SĐT.
-- Việc: app.export_leads nhận thêm p_filters.ids (mảng id lead): chỉ xuất các lead đó.
-- Luật (Chat 13:33):
--   * Giữ nguyên kiểm phạm vi từng dòng (quyền Xuất, cơ sở) và mọi bộ lọc khác: ids là điều kiện VÀ thêm vào.
--   * id ngoài phạm vi (hoặc không tồn tại) thì bỏ, không báo có tồn tại hay không. Số dòng xuất là số id còn lại.
--   * Danh sách id dài hơn export_max_rows thì từ chối (HMT_QUA_NHIEU_DONG), không cắt ngầm.
-- Cách vá: thay trên THÂN ĐANG CHẠY (pg_get_functiondef; bản 956, 999 không vá hàm này). Chỗ khai báo và chỗ kiểm quyền phải khớp đúng
-- một lần. Điều kiện lọc lặp hai lần (câu đếm và câu lấy dòng) phải khớp đúng hai lần. Không thì dừng. SQL động có chủ đích.
-- Quyền: không đổi. Chỉ mục: khoá chính lead.id (lọc theo id).
select set_config('hmt.migration', 'on', false);

do $$
declare
  v_fn regprocedure := 'app.export_leads(jsonb, text)'::regprocedure;
  v_def text := pg_get_functiondef(v_fn);
  v_old1 constant text := $o$  v_owner_ids uuid[] := array(select jsonb_array_elements_text(p_filters -> 'owner_ids')::uuid);$o$;
  v_new1 constant text := $n$  v_owner_ids uuid[] := array(select jsonb_array_elements_text(p_filters -> 'owner_ids')::uuid);
  -- Mig 1039: chỉ xuất các lead đã chọn (Soi UX TS-01 dòng 27).
  v_ids uuid[] := array(select jsonb_array_elements_text(coalesce(p_filters -> 'ids', '[]'::jsonb))::uuid);$n$;
  v_old2 constant text := $o$    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền xuất danh sách lead.');
  end if;$o$;
  v_new2 constant text := $n$    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền xuất danh sách lead.');
  end if;
  -- Mig 1039, luật: danh sách dòng đã chọn không dài hơn giới hạn mỗi lần xuất (không cắt ngầm).
  if cardinality(v_ids) > v_max then
    perform app.raise_error('HMT_QUA_NHIEU_DONG', 'Chọn quá nhiều dòng để xuất một lần. Bỏ bớt dòng đã chọn.');
  end if;$n$;
  v_old3 constant text := $o$       and (cardinality(v_owner_ids) = 0 or l.owner_id = any (v_owner_ids))$o$;
  v_new3 constant text := $n$       and (cardinality(v_owner_ids) = 0 or l.owner_id = any (v_owner_ids))
       -- Mig 1039, luật: có danh sách dòng đã chọn thì chỉ các dòng đó (VÀ với phạm vi, bộ lọc; id ngoài phạm vi bị bỏ, không báo).
       and (cardinality(v_ids) = 0 or l.id = any (v_ids))$n$;
  v_n integer;
begin
  v_n := (length(v_def) - length(replace(v_def, v_old1, ''))) / length(v_old1);
  if v_n <> 1 then raise exception 'Mig 1039: % chỗ thay 1 khớp % lần (phải đúng 1)', v_fn, v_n; end if;
  v_n := (length(v_def) - length(replace(v_def, v_old2, ''))) / length(v_old2);
  if v_n <> 1 then raise exception 'Mig 1039: % chỗ thay 2 khớp % lần (phải đúng 1)', v_fn, v_n; end if;
  v_n := (length(v_def) - length(replace(v_def, v_old3, ''))) / length(v_old3);
  if v_n <> 2 then raise exception 'Mig 1039: % chỗ thay 3 khớp % lần (phải đúng 2: câu đếm và câu lấy dòng)', v_fn, v_n; end if; -- allow-number: điều kiện lặp đúng hai lần (câu đếm và câu lấy dòng)
  execute replace(replace(replace(v_def, v_old1, v_new1), v_old2, v_new2), v_old3, v_new3);
end $$;

select set_config('hmt.migration', '', false);
