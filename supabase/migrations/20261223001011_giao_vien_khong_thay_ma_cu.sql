-- Migration 1011 (Code E, 23/12/2026, Chat cấp số 03:53; luật R-GV-13: giáo viên, trợ giảng không thấy SĐT, email phụ huynh; rủi ro CAO vì đổi quyền đọc).
-- Lỗi: mã cũ (legacy_ref) nạp từ Sheet chứa dữ liệu cá nhân: học sinh «SĐT|họ tên|ngày sinh», lớp riêng «LR-SĐT|họ tên|ngày sinh-môn».
-- Giao diện đã cắt (src/lib/maCu.ts, maCuHienThi) nhưng máy chủ vẫn gửi nguyên cho phạm vi DUOC_PHAN_CONG, và ô tìm học sinh, lớp
-- dò search_text (có mã cũ) nên giáo viên gõ SĐT phụ huynh vẫn ra em.
-- Sửa: (1) app.legacy_ref_safe: cắt mã cũ đúng luật maCuHienThi; (2) list_students, get_student_record, list_classes, get_class_record:
-- phạm vi DUOC_PHAN_CONG nhận mã cũ đã cắt; (3) list_students, student_group_counts, list_classes, class_group_counts: DUOC_PHAN_CONG
-- không tìm theo search_text. absent_today_*, enrollment_queue không mở cho DUOC_PHAN_CONG nên không đổi.
-- Các phạm vi khác không đổi. Sửa thẳng trên thân đang chạy (pg_get_functiondef), không chép file (bài học #1733): giữ bản của
-- migration khác gộp trước (981 get_student_record, 1010 list_classes đang mở). Mỗi chỗ thay phải khớp đúng một lần, không thì dừng.
-- CHƯA sửa ở đây (báo Chat 04:1x): REST đọc thẳng app.student, app.enrollment, app.class vẫn trả cột legacy_ref, search_text cho em/lớp
-- được phân công; thu quyền cột sẽ hỏng app.search_records và các hàm chạy bằng quyền người gọi, cần PR riêng.
-- Chỉ mục: không thêm. Tìm của giáo viên chỉ chạy trên tập em/lớp được phân công (nhỏ).

select set_config('hmt.migration', 'on', false);

-- Mã cũ hiện được: mã thật (một từ ngắn, không «|», không dãy 8 số liền, không ngày) giữ nguyên; còn lại chỉ giữ tiền tố loại lớp
-- («LR-…» → «LR»), không có thì null. Cùng luật với maCuHienThi ở giao diện. Ai gọi: hàm nội bộ (không cấp cho người dùng).
create or replace function app.legacy_ref_safe(p_ref text)
returns text
language sql
immutable
set search_path = ''
as $$
  select case
    when nullif(btrim(coalesce(p_ref, '')), '') is null then null
    when btrim(p_ref) ~ '^[A-Za-z0-9._/-]{1,24}$'
         and btrim(p_ref) !~ '[0-9]{8,}' -- allow-number: từ 8 chữ số liền là SĐT hoặc ngày sinh viết liền (như maCuHienThi)
         and btrim(p_ref) !~ '[0-9]{4}-[0-9]{2}-[0-9]{2}' then btrim(p_ref)
    else upper(substring(btrim(p_ref) from '^([A-Za-z]{1,4})-'))
  end;
$$;
revoke execute on function app.legacy_ref_safe(text) from public, anon, authenticated;

-- Sửa từng hàm trên thân đang chạy: mỗi cặp (chữ cũ, chữ mới) phải khớp đúng một lần.
create function pg_temp.patch_fn(p_fn regprocedure, p_pairs text[]) returns void language plpgsql as $f$
declare
  v_def text := pg_get_functiondef(p_fn);
  v_n int;
begin
  for i in 1 .. array_length(p_pairs, 1) / 2 loop -- allow-number: mảng xếp cặp (chữ cũ, chữ mới)
    v_n := (length(v_def) - length(replace(v_def, p_pairs[2 * i - 1], ''))) / length(p_pairs[2 * i - 1]); -- allow-number: chữ cũ ở vị trí lẻ
    if v_n <> 1 then
      raise exception 'Mig 1011: % chỗ thay thứ % khớp % lần (phải đúng 1): thân hàm đã khác, xem lại', p_fn, i, v_n;
    end if;
    v_def := replace(v_def, p_pairs[2 * i - 1], p_pairs[2 * i]); -- allow-number: chữ mới ở vị trí chẵn
  end loop;
  execute v_def;
end $f$;

select pg_temp.patch_fn('app.list_students(jsonb,text,integer,integer)'::regprocedure, array[
  $o1$            or s.search_text like '%' || v_search || '%'
            or (v_phone is not null and s.search_text like '%' || v_phone || '%')$o1$,
  $n1$            or (v_scope <> 'DUOC_PHAN_CONG' and s.search_text like '%' || v_search || '%')
            -- Mig 1011 (R-GV-13): giáo viên, trợ giảng tìm theo mã, tên, trường; KHÔNG theo search_text vì nó có mã cũ chứa SĐT phụ huynh.
            or (v_scope = 'DUOC_PHAN_CONG' and app.fold_text(s.code || ' ' || s.full_name || ' ' || coalesce(s.school, '')) like '%' || v_search || '%')
            or (v_phone is not null and v_scope <> 'DUOC_PHAN_CONG' and s.search_text like '%' || v_phone || '%')$n1$,
  $o2$'legacy_ref', s.legacy_ref,$o2$,
  $n2$'legacy_ref', case when v_scope = 'DUOC_PHAN_CONG' then app.legacy_ref_safe(s.legacy_ref) else s.legacy_ref end, -- Mig 1011 (R-GV-13)
   $n2$]);

select pg_temp.patch_fn((select p.oid from pg_proc p join pg_namespace n on n.oid = p.pronamespace where n.nspname = 'app' and p.proname = 'student_group_counts')::regprocedure, array[
  $o3$            or s.search_text like '%' || v_search || '%'
            or (v_phone is not null and s.search_text like '%' || v_phone || '%')$o3$,
  $n3$            or (v_scope <> 'DUOC_PHAN_CONG' and s.search_text like '%' || v_search || '%')
            -- Mig 1011 (R-GV-13): giáo viên, trợ giảng tìm theo mã, tên, trường; KHÔNG theo search_text vì nó có mã cũ chứa SĐT phụ huynh.
            or (v_scope = 'DUOC_PHAN_CONG' and app.fold_text(s.code || ' ' || s.full_name || ' ' || coalesce(s.school, '')) like '%' || v_search || '%')
            or (v_phone is not null and v_scope <> 'DUOC_PHAN_CONG' and s.search_text like '%' || v_phone || '%')$n3$]);

select pg_temp.patch_fn('app.get_student_record(uuid)'::regprocedure, array[
  $o4$'legacy_ref', s.legacy_ref,$o4$,
  $n4$'legacy_ref', case when v_scope = 'DUOC_PHAN_CONG' then app.legacy_ref_safe(s.legacy_ref) else s.legacy_ref end, -- Mig 1011 (R-GV-13)
   $n4$]);

select pg_temp.patch_fn('app.list_classes(jsonb,text,integer,integer)'::regprocedure, array[
  $o5$and (v_search is null or c.search_text like '%' || v_search || '%')$o5$,
  $n5$and (v_search is null
            or (v_scope <> 'DUOC_PHAN_CONG' and c.search_text like '%' || v_search || '%')
            -- Mig 1011 (R-GV-13): giáo viên tìm lớp theo mã lớp; không theo mã cũ (lớp riêng «LR-SĐT|tên|ngày sinh-môn»).
            or (v_scope = 'DUOC_PHAN_CONG' and app.fold_text(c.code) like '%' || v_search || '%'))$n5$,
  $o6$'legacy_ref', p.legacy_ref,$o6$,
  $n6$'legacy_ref', case when v_scope = 'DUOC_PHAN_CONG' then app.legacy_ref_safe(p.legacy_ref) else p.legacy_ref end, -- Mig 1011 (R-GV-13)
   $n6$]);

select pg_temp.patch_fn((select p.oid from pg_proc p join pg_namespace n on n.oid = p.pronamespace where n.nspname = 'app' and p.proname = 'class_group_counts')::regprocedure, array[
  $o7$and (v_search is null or c.search_text like '%' || v_search || '%')$o7$,
  $n7$and (v_search is null
            or (v_scope <> 'DUOC_PHAN_CONG' and c.search_text like '%' || v_search || '%')
            -- Mig 1011 (R-GV-13): giáo viên đếm nhóm lớp theo mã lớp; không theo mã cũ (lớp riêng «LR-SĐT|tên|ngày sinh-môn»).
            or (v_scope = 'DUOC_PHAN_CONG' and app.fold_text(c.code) like '%' || v_search || '%'))$n7$]);

select pg_temp.patch_fn('app.get_class_record(uuid)'::regprocedure, array[
  $o8$'legacy_ref', c.legacy_ref,$o8$,
  $n8$'legacy_ref', case when v_scope = 'DUOC_PHAN_CONG' then app.legacy_ref_safe(c.legacy_ref) else c.legacy_ref end, -- Mig 1011 (R-GV-13)
   $n8$]);

drop function pg_temp.patch_fn(regprocedure, text[]);

select set_config('hmt.migration', '', false);
