-- Migration 1028 (Chat cấp số, thư 11:01 23/12; công cụ đối soát chỉ đọc, chỉ Admin, chỉ trả mã băm).
-- Vòng 5 đối từng dòng (Migrate 10:54): cơ hội «ten_hs» LỆCH 215 dòng. Gốc: em trong danh sách em của cơ hội đã được nối với hồ sơ học sinh
--   nạp sau (app.import_link_prospect_student, mig 813). Lúc nối, các ô tạm của em (họ tên, năm sinh…) bị xoá vì ràng buộc
--   prospect_student_read_through (đã gắn học sinh thì đọc qua hồ sơ). app.legacy_fp_co_hoi (mig 935) chỉ đọc ô tạm nên băm ra tên trống.
-- Sửa: hàm đọc qua hồ sơ như ràng buộc nói.
--   ten_hs: họ tên em = ô tạm, em đã nối thì họ tên ở hồ sơ học sinh.
--   nam_sinh: nhận HAI chuỗi. Chuỗi cũ (chỉ ô tạm) và chuỗi đọc qua hồ sơ. Luật nối chỉ nối khi năm sinh của em trống hoặc trùng
--     hồ sơ, nên file gốc chỉ có một trong hai dạng. Đổi hẳn sang chuỗi đọc qua hồ sơ sẽ làm dòng file năm sinh trống ra LỆCH giả
--     (Migrate báo nam_sinh 0 lệch).
-- Vá thẳng trên thân đang chạy (pg_get_functiondef), không chép file (bài học #1733). Mỗi chỗ thay khớp đúng 1 lần, khác thì dừng.
-- Không đổi quyền, không đổi kiểu trả. Hàm con không security definer, chỉ gọi trong app.legacy_row_fingerprints. Hàm đó giữ
--   luật mig 935: chỉ Admin, staging hoặc tham số bật, muối ≥ 16 ký tự.
-- KHÔNG trả giá trị gốc: tên lấy từ hồ sơ cũng chỉ đi qua app.legacy_hset (sha256 có muối), như mọi trường khác.
-- Chỉ mục: không thêm. Hồ sơ học sinh lấy theo khoá chính (student.id); em lấy theo opportunity_id như cũ.
-- SQL động: execute thân hàm đã thay (cách vá của mig 1011, 1018, 1024), không có dữ liệu người dùng.

drop function if exists pg_temp.patch_fn(regprocedure, text, text);
create function pg_temp.patch_fn(p_fn regprocedure, p_old text, p_new text) returns void language plpgsql as $f$
declare
  v_def text := pg_get_functiondef(p_fn);
  v_n int := (length(v_def) - length(replace(v_def, p_old, ''))) / length(p_old);
begin
  if v_n <> 1 then
    raise exception 'Mig 1028: % chỗ thay khớp % lần (phải đúng 1): thân hàm đã khác, xem lại', p_fn, v_n;
  end if;
  execute replace(v_def, p_old, p_new);
end $f$;

-- Luật ten_hs và nam_sinh: em đã nối hồ sơ thì đọc họ tên, năm sinh qua hồ sơ học sinh.
select pg_temp.patch_fn('app.legacy_fp_co_hoi(uuid,text,text,integer)'::regprocedure,
  $o$    left join lateral (select string_agg(coalesce(app.legacy_canon('ten', ps.full_name), ''), ';' order by ps.position) ten,
                              string_agg(coalesce(ps.birth_year::text, ''), ';' order by ps.position) nam
                         from app.prospect_student ps where ps.opportunity_id = o.id) em on true$o$,
  $n$    -- Mig 1028: em đã nối hồ sơ (ô tạm bị xoá lúc nối) thì đọc họ tên, năm sinh qua hồ sơ học sinh.
    left join lateral (select string_agg(coalesce(app.legacy_canon('ten', coalesce(ps.full_name, hs.full_name)), ''), ';' order by ps.position) ten,
                              string_agg(coalesce(ps.birth_year::text, ''), ';' order by ps.position) nam,
                              string_agg(coalesce(coalesce(ps.birth_year, hs.birth_year)::text, ''), ';' order by ps.position) nam_hs
                         from app.prospect_student ps
                         left join app.student hs on hs.id = ps.student_id
                        where ps.opportunity_id = o.id) em on true$n$);

select pg_temp.patch_fn('app.legacy_fp_co_hoi(uuid,text,text,integer)'::regprocedure,
  $o$'nam_sinh', app.legacy_hset(p_salt, 'nam_sinh', 'chu', array[em.nam]),$o$,
  $n$'nam_sinh', app.legacy_hset(p_salt, 'nam_sinh', 'chu', array[em.nam, em.nam_hs]),$n$);

drop function pg_temp.patch_fn(regprocedure, text, text);
