-- Migration 1024 (Chat cấp số, thư 09:16 23/12; rủi ro CAO vì đổi hàm đọc, không đổi quyền).
-- Soi UX Khách hàng vòng hai (dữ liệu thật CS2): tên phụ huynh chỉ là xưng hô + tên («Ms Hương»); tìm «Hương» ra 134 dòng, trang đầu
--   19 dòng «Ms Hương» giống hệt. Sale, kế toán chỉ biết tên con. Hai việc:
--   (1) app.list_parents trả thêm 'children_names': tên các con đang dùng hồ sơ (cột «Các con» ở danh sách).
--   (2) app.list_parents và app.parent_group_counts: chữ tìm khớp TÊN CON thì ra phụ huynh (cùng một câu để số đếm Group By khớp).
-- Sửa thẳng trên thân đang chạy (pg_get_functiondef: bản 996 đã vá 1018), không chép file (bài học #1733): mỗi chỗ thay khớp
--   đúng 1 lần, khác thì dừng. Giữ nguyên chỗ vá của 1018 (tìm SĐT có dấu). Quyền không đổi (create or replace giữ quyền).
-- Quyền: hai hàm chỉ cho phạm vi Toàn hệ thống, Cơ sở (R-CRM-26); tên con của phụ huynh mình được xem thì cũng xem được ở hồ sơ
--   phụ huynh (tab Các con), nên không lộ thêm gì. Giáo viên, trợ giảng không gọi được hai hàm này (R-GV-13 không đụng).
-- Chỉ mục: không thêm. Tìm tên con dùng student_search_idx (gin trigram trên search_text, mig 24) rồi lọc lại đúng họ tên;
--   lấy tên con dùng student_parent_idx (parent_id). Chỉ chạy cho tối đa một trang dòng (50, tối đa 100).
-- SQL động: execute thân hàm đã thay (cách vá của mig 1011, 1018), không có dữ liệu người dùng.

create function pg_temp.patch_fn(p_fn regprocedure, p_old text, p_new text) returns void language plpgsql as $f$
declare
  v_def text := pg_get_functiondef(p_fn);
  v_n int := (length(v_def) - length(replace(v_def, p_old, ''))) / length(p_old);
begin
  if v_n <> 1 then
    raise exception 'Mig 1024: % chỗ thay khớp % lần (phải đúng 1): thân hàm đã khác, xem lại', p_fn, v_n;
  end if;
  execute replace(v_def, p_old, p_new);
end $f$;

-- Luật (2), cả hai hàm: chữ tìm khớp họ tên một con đang dùng hồ sơ thì ra phụ huynh của em đó.
--   search_text của học sinh có cả trường, mã cũ; chỉ tính khớp ở họ tên (fold_text) để «Hương» không ra trường «… Hương».
select pg_temp.patch_fn('app.list_parents(jsonb,text,integer,integer)'::regprocedure,
  $o$            or p.search_text like '%' || app.search_phone_digits(p_filters ->> 'search') || '%')$o$,
  $n$            or p.search_text like '%' || app.search_phone_digits(p_filters ->> 'search') || '%'
            -- Mig 1024: tìm theo tên con (tên phụ huynh thường chỉ là «Ms Hương»).
            or p.id in (select cs.parent_id from app.student cs
                         where cs.record_status = 'DANG_DUNG'
                           and cs.search_text like '%' || v_search || '%'
                           and app.fold_text(cs.full_name) like '%' || v_search || '%'))$n$);

select pg_temp.patch_fn('app.parent_group_counts(jsonb,text[])'::regprocedure,
  $o$            or p.search_text like '%' || app.search_phone_digits(p_filters ->> 'search') || '%')$o$,
  $n$            or p.search_text like '%' || app.search_phone_digits(p_filters ->> 'search') || '%'
            -- Mig 1024: tìm theo tên con (tên phụ huynh thường chỉ là «Ms Hương»).
            or p.id in (select cs.parent_id from app.student cs
                         where cs.record_status = 'DANG_DUNG'
                           and cs.search_text like '%' || v_search || '%'
                           and app.fold_text(cs.full_name) like '%' || v_search || '%'))$n$);

-- Luật (1): mỗi dòng phụ huynh trả tên các con đang dùng hồ sơ, theo mã học sinh (thứ tự ổn định), để phân biệt phụ huynh trùng tên.
select pg_temp.patch_fn('app.list_parents(jsonb,text,integer,integer)'::regprocedure,
  $o$'children_count', (select count(*) from app.student s where s.parent_id = p.id and s.record_status = 'DANG_DUNG'),$o$,
  $n$'children_count', (select count(*) from app.student s where s.parent_id = p.id and s.record_status = 'DANG_DUNG'),
             -- Mig 1024: tên các con (cột «Các con»).
             'children_names', coalesce((select jsonb_agg(s.full_name order by s.code) from app.student s
                                          where s.parent_id = p.id and s.record_status = 'DANG_DUNG'), '[]'::jsonb),$n$);

drop function pg_temp.patch_fn(regprocedure, text, text);
