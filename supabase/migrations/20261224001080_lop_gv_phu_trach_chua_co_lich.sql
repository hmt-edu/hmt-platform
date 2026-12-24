-- Mig 1080 (Code A, 24/12/2026; Chat 10:17 chọn (b), 10:39 chốt phạm vi (1) và (2), bỏ (3); mức CAO: nạp dữ liệu Lớp, gắn giáo viên).
-- Lỗi (đối web vòng 8, 16 lớp: CS1 3, CS2 10, CS4 1, CS5 2): giáo viên chỉ lưu ở khung giờ (app.class_slot.teacher_id). Lớp riêng nạp KHÔNG có
-- lịch (mig 927) không có khung giờ nên ma_gv của file mất, màn hiện «Chưa phân công» trong khi file có giáo viên.
-- Sửa (Chat chốt):
--   (1) Cột mới app.class.planned_teacher_id «Giáo viên phụ trách khi chưa có lịch». Bộ nạp điền khi lớp riêng không lịch mà ma_gv ghép được
--       (luật ghép mig 1022: đúng một tài khoản mang mã cũ; không ai hoặc nhiều người thì để trống, cảnh báo như cũ).
--   (2) app.list_classes, app.get_class_record trả thêm planned_teacher_name, CHỈ khi lớp chưa có khung giờ đang dùng. Màn danh sách Lớp và hồ
--       sơ lớp hiện «<tên> (chưa có lịch)» ở ô Giáo viên.
--   KHÔNG đổi: quyền giáo viên xem lớp, cổng Giáo viên «Lớp của tôi», lọc «Chưa có giáo viên», sắp theo Giáo viên, luật trùng giờ: vẫn theo khung
--   giờ. Thêm khung giờ sau này không tự điền giáo viên (bỏ (3)). Lớp có lịch, lớp đã kết thúc: không ghi cột này.
-- Cách sửa: vá trên THÂN ĐANG CHẠY (pg_get_functiondef), mỗi chỗ thay phải khớp đúng một lần, không thì dừng (bài học #1733). SQL động có chủ đích:
-- execute thân hàm đã thay, không có dữ liệu người dùng.
--   app.import_one_class: bản 966, vá 1022, 1036, 1038, 1069. app.list_classes: bản 784, vá 1011, 1015, 1016, 1021, 1040.
--   app.get_class_record: bản 771, vá 1011, 1013, 1069.
-- Chỉ mục: class_planned_teacher_idx (khoá ngoại tới user_account; một phần, chỉ dòng có giá trị: rất ít lớp). Không lọc, không sắp theo cột này.
-- Quyền: đọc cột qua API như các cột khác của lớp (mig 1012 cấp theo cột).
select set_config('hmt.migration', 'on', false);

alter table app.class add column planned_teacher_id uuid references app.user_account (id);
comment on column app.class.planned_teacher_id is
  'Giáo viên phụ trách khi lớp chưa có lịch (mig 1080): bộ nạp ghi cho lớp riêng nạp không lịch. Chỉ để hiện; quyền và buổi học vẫn theo khung giờ.';
-- Khoá ngoại có chỉ mục (luật hiệu năng); một phần vì chỉ vài lớp có giá trị.
create index class_planned_teacher_idx on app.class (planned_teacher_id) where planned_teacher_id is not null;
grant select (planned_teacher_id) on app.class to authenticated;

drop function if exists pg_temp.patch_fn(regprocedure, text, text);
create function pg_temp.patch_fn(p_fn regprocedure, p_old text, p_new text) returns void language plpgsql as $f$
declare
  v_def text := pg_get_functiondef(p_fn);
  v_n int := (length(v_def) - length(replace(v_def, p_old, ''))) / length(p_old);
begin
  if v_n <> 1 then
    raise exception 'Mig 1080: % chỗ thay khớp % lần (phải đúng 1): thân hàm đã khác, xem lại', p_fn, v_n;
  end if;
  execute replace(v_def, p_old, p_new);
end $f$;

-- (1) Bộ nạp: lớp riêng không lịch (nhánh mig 927 đặt thẳng Đã duyệt) giữ giáo viên ghép được vào cột mới. v_teacher là kết quả ghép mig 1022
-- (null khi không ai hoặc nhiều người mang mã), nên không đoán thêm.
select pg_temp.patch_fn('app.import_one_class(jsonb)'::regprocedure,
  $o$    update app.class set status_code = 'DA_DUYET' where id = (v_created ->> 'id')::uuid;$o$,
  $n$    update app.class set status_code = 'DA_DUYET',
                         planned_teacher_id = v_teacher -- Mig 1080: giáo viên của file khi chưa có lịch.
     where id = (v_created ->> 'id')::uuid;$n$);

-- (2) Danh sách Lớp: tên giáo viên phụ trách, chỉ khi lớp chưa có khung giờ đang dùng (có khung thì teacher_names như cũ).
select pg_temp.patch_fn('app.list_classes(jsonb,text,integer,integer)'::regprocedure,
  $o$'teacher_names', (select string_agg(distinct app.staff_display_name(sl.teacher_id), ', ') from app.class_slot sl$o$,
  $n$'planned_teacher_name', case when p.planned_teacher_id is not null
                                   and not exists (select from app.class_slot sl where sl.class_id = p.id and sl.is_active)
                              then app.staff_display_name(p.planned_teacher_id) end, /* Mig 1080 */
             'teacher_names', (select string_agg(distinct app.staff_display_name(sl.teacher_id), ', ') from app.class_slot sl$n$);

-- (2) Hồ sơ lớp: như trên.
select pg_temp.patch_fn('app.get_class_record(uuid)'::regprocedure,
  $o$'legacy_sessions_unknown', c.legacy_sessions_unknown,$o$,
  -- Chỗ thay nằm giữa dòng (sau nó còn vá 1013 'expected_end_date'): không đặt chú thích «--» trong chuỗi thay, kẻo phần sau bị biến thành chú thích.
  $n$'legacy_sessions_unknown', c.legacy_sessions_unknown, /* Mig 1080 */
      'planned_teacher_name', case when c.planned_teacher_id is not null
                                     and not exists (select from app.class_slot sl where sl.class_id = c.id and sl.is_active)
                                then app.staff_display_name(c.planned_teacher_id) end,$n$);

drop function pg_temp.patch_fn(regprocedure, text, text);
select set_config('hmt.migration', '', false);
