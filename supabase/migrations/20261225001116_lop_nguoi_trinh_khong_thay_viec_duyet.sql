-- Mig 1116 (Code D, 25/12/2026; Chat 21:57 OK đề xuất 20:49; mức CAO: quyền duyệt lớp). Soi UX Đào tạo dòng 119, phần còn lại sau mig 973.
-- Lỗi: mig 973 chặn người trình tự Xác nhận, Duyệt lớp của mình ở app.transition_class (trừ Admin; tham số class_self_approval_allowed bật thì cho).
-- Nhưng (1) «Việc chờ tôi duyệt» (app.my_approval_items) vẫn đưa lớp đó cho chính người trình, và thông báo chuông «Chờ bạn duyệt»
-- (app.notification_generate_mine, mig 1106) sinh từ danh sách này nên người trình nhận thông báo cho việc mình không làm được;
-- (2) hồ sơ lớp không cho giao diện biết người xem bị chặn, nên menu Hành động vẫn hiện «Xác nhận», «Duyệt» rồi bấm mới báo lỗi.
-- Sửa:
--   (1) app.my_approval_items, nhánh LOP: bỏ lớp do chính người gọi trình, cùng điều kiện với luật 973 (trừ Admin, trừ khi cơ sở bật tham số).
--       Các nhánh khác (yêu cầu buổi, phiếu nghiệp vụ…) đã có điều kiện «created_by is distinct from v_me or v_admin» từ trước.
--   (2) app.get_class_record trả thêm self_approval_blocked (boolean): true khi người xem là người trình, không phải Admin, cơ sở không bật
--       tham số. Giao diện dùng cờ này để bỏ «Xác nhận», «Duyệt» khỏi menu. Luật vẫn kiểm ở transition_class, cờ chỉ để hiện.
-- Cách sửa: vá trên THÂN ĐANG CHẠY (pg_get_functiondef), mỗi chỗ thay khớp đúng một lần, không thì dừng. SQL động có chủ đích: execute thân hàm
-- đã thay, không có dữ liệu người dùng.
--   app.my_approval_items: bản 864 (chưa vá thân sau đó). app.get_class_record: bản 771, vá 1011, 1013, 1069, 1080.
-- Hiệu năng: điều kiện mới so cột của dòng đã lọc (trạng thái Đã trình/Đã xác nhận, ít dòng); get_setting_bool chỉ gọi khi lớp do chính người gọi
-- trình (vế đầu của «or» đúng thì dừng). Không thêm truy vấn, không cần chỉ mục mới.
select set_config('hmt.migration', 'on', false);

drop function if exists pg_temp.patch_fn(regprocedure, text, text);
create function pg_temp.patch_fn(p_fn regprocedure, p_old text, p_new text) returns void language plpgsql as $f$
declare
  v_def text := pg_get_functiondef(p_fn);
  v_n int := (length(v_def) - length(replace(v_def, p_old, ''))) / length(p_old);
begin
  if v_n <> 1 then
    raise exception 'Mig 1116: % chỗ thay khớp % lần (phải đúng 1): thân hàm đã khác, xem lại', p_fn, v_n;
  end if;
  execute replace(v_def, p_old, p_new);
end $f$;

-- (1) Việc chờ tôi duyệt, nhánh Lớp: người trình không thấy lớp của mình (luật 973), trừ Admin hoặc cơ sở bật tham số.
select pg_temp.patch_fn('app.my_approval_items()'::regprocedure,
  $o$   where c.status_code in ('DA_TRINH', 'DA_XAC_NHAN') and (v_s_class is not null and (v_s_class = 'TOAN_HE_THONG' or app.in_my_branches(c.branch_id)))$o$,
  $n$   where c.status_code in ('DA_TRINH', 'DA_XAC_NHAN') and (v_s_class is not null and (v_s_class = 'TOAN_HE_THONG' or app.in_my_branches(c.branch_id)))
     -- Mig 1116: người trình không tự xác nhận, duyệt lớp của mình (luật 973), nên không thấy lớp đó ở đây và không nhận thông báo chờ duyệt.
     and (c.submitted_by is distinct from v_me or v_admin or app.get_setting_bool('class_self_approval_allowed', c.branch_id))$n$);

-- (2) Hồ sơ lớp: cờ người xem bị chặn tự duyệt (cùng điều kiện luật 973).
select pg_temp.patch_fn('app.get_class_record(uuid)'::regprocedure,
  $o$'legacy_sessions_unknown', c.legacy_sessions_unknown, /* Mig 1080 */$o$,
  -- Chỗ thay nằm giữa dòng: không đặt chú thích «--» trong chuỗi thay.
  $n$'legacy_sessions_unknown', c.legacy_sessions_unknown, /* Mig 1080 */
      'self_approval_blocked', coalesce(c.submitted_by = auth.uid()
                                and not ('ADMIN' = any (app.current_roles()))
                                and not app.get_setting_bool('class_self_approval_allowed', c.branch_id), false), /* Mig 1116 */$n$);

drop function pg_temp.patch_fn(regprocedure, text, text);
select set_config('hmt.migration', '', false);
