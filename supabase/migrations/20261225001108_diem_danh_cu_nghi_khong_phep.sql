-- Migration 1108 (Code E, Chat cấp 13:40 25/12/2026): tab «Điểm danh cũ» tô đỏ buổi nghỉ không phép như khung SOI2_KH05_diem_danh_cu
-- (Nghỉ (P) vàng, Nghỉ (KP) đỏ). Code E đối khung 13:10, điểm 8.
-- Làm gì:
--   (1) tham số legacy_attendance_unexcused_symbols: ký hiệu Nghỉ được tô là nghỉ không phép (mặc định KP), không viết cứng ở giao diện;
--   (2) app.legacy_attendance_unexcused(ký hiệu): true khi ký hiệu tính Nghỉ (mig 1104) VÀ nằm trong tham số (1);
--   (3) app.student_legacy_attendance_tab trả thêm khoá unexcused cho từng dòng Lớp riêng. Chỉ thêm khoá, không đổi khoá cũ, tổng,
--       quyền hay phân trang.
-- Vá bằng pg_temp.patch_fn trên thân hàm đang chạy (pg_get_functiondef), chỗ thay phải khớp đúng một lần. SQL động: chỉ trong patch_fn
-- (chạy lại thân hàm đã vá lúc migration). Chỉ mục: không thêm (không đổi câu lọc).
select set_config('hmt.migration', 'on', false);

-- (1) Tham số. Không ghi đè theo cơ sở (tệp cũ dùng chung một bộ ký hiệu, như hai tham số mig 1104).
insert into app.setting_def
  (key, name, value_type, unit, min_value, max_value, value, allow_branch_override, module, legacy_ref, description)
values
  ('legacy_attendance_unexcused_symbols', 'Ký hiệu điểm danh cũ là nghỉ không phép', 'TEXT', null, null, null, 'KP', false, 'ADMIN', null,
   'Trong các ký hiệu tính Nghỉ của tệp điểm danh cũ, ký hiệu nào là nghỉ không phép: tab Điểm danh cũ của hồ sơ học sinh tô đỏ, nghỉ khác tô vàng. Cách nhau bằng dấu phẩy, không phân biệt hoa thường. Không đổi số buổi nghỉ.')
on conflict (key) do nothing;

-- (2) Nghỉ không phép. Ai gọi: hàm đọc tab (không cấp cho người dùng).
-- Đầu vào: ký hiệu như trong tệp. Kết quả: true / false.
-- Luật: chỉ ký hiệu đã tính Nghỉ (app.legacy_attendance_state = NGHI) mới là nghỉ không phép; so không phân biệt hoa thường, bỏ khoảng trắng.
create or replace function app.legacy_attendance_unexcused(p_symbol text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce(app.legacy_attendance_state(p_symbol) = 'NGHI', false)
     and upper(btrim(p_symbol)) = any (array(select upper(btrim(x))
                                               from unnest(string_to_array(coalesce(app.get_setting('legacy_attendance_unexcused_symbols'), ''), ',')) x
                                              where btrim(x) <> ''));
$$;
revoke execute on function app.legacy_attendance_unexcused(text) from public, anon, authenticated;

-- (3) Thêm khoá unexcused vào dòng Lớp riêng của tab.
create function pg_temp.patch_fn(p_fn regprocedure, p_old text, p_new text) returns void language plpgsql as $f$
declare
  v_def text := pg_get_functiondef(p_fn);
  v_n int := (length(v_def) - length(replace(v_def, p_old, ''))) / length(p_old);
begin
  if v_n <> 1 then
    raise exception 'Mig 1108: % chỗ thay khớp % lần (phải đúng 1): thân hàm đã khác, xem lại', p_fn, v_n;
  end if;
  execute replace(v_def, p_old, p_new);
end $f$;

select pg_temp.patch_fn('app.student_legacy_attendance_tab(uuid,date,text,integer,integer,integer,integer)'::regprocedure,
  $o$fp.symbol, fp.state, fp.note$o$,
  $n$fp.symbol, fp.state, app.legacy_attendance_unexcused(fp.symbol) as unexcused, fp.note$n$);
drop function pg_temp.patch_fn(regprocedure, text, text);

select set_config('hmt.migration', '', false);
