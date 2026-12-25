-- Mig 1113 (Chat 17:29 25/12 cấp số và cho làm; mức CAO: hàm dọn dữ liệu cơ sở trên staging). Gộp SAU vòng nạp 11 (Chat 17:29).
-- Bối cảnh: mig 1106 (chuông) tạo nhiều thông báo không có entity_type, chỉ ghi ref_kind + entity_id: ticket mới, được giao ticket,
--   ticket sắp quá hạn, kết quả duyệt và chờ duyệt của hoàn phí, dừng học, bảo lưu, chuyển lớp, yêu cầu buổi, phiếu nghiệp vụ.
--   Hàm dọn (app.purge_pred_set, bản mig 1085) chỉ chọn thông báo theo entity_type có trong app.note_target, nên các dòng trên
--   không được đếm ở xem trước và không bị xoá: còn lại sau khi dọn, trỏ tới bản ghi đã xoá (không có khoá ngoại nên không chặn dọn).
-- Luật:
--   D1 Thông báo không có entity_type mà ref_kind trỏ tới một bảng cần xoá (XOA trong app.purge_scope) thì đi theo bản ghi entity_id
--      của bảng đó: bản ghi thuộc cơ sở đang dọn thì xoá thông báo, thuộc cơ sở khác thì giữ.
--   D2 Thông báo có entity_type giữ luật cũ (theo app.note_target); thông báo gắn ghi chú giữ luật cũ (theo app.note).
--   D3 ref_kind lạ hoặc không có trong bảng ánh xạ: không xoá theo ref_kind (giữ như cũ).
-- Cách sửa: hàm con mới app.purge_notification_ref_pred (ánh xạ ref_kind → bảng); vá đúng MỘT dòng return của nhánh thông báo
--   trong app.purge_pred_set trên thân đang chạy (pg_get_functiondef), khớp không đúng 1 lần thì dừng.
--   SQL động có chủ đích: execute thân hàm đã thay, không có dữ liệu người dùng (như mig 1085, 1109).
-- Ánh xạ ref_kind (theo mig 1106: app.notify(..., p_ref_kind)): TICKET, HOAN_PHI, DUNG_HOC, BAO_LUU, CHUYEN_LOP, YEU_CAU_BUOI,
--   PHIEU_NGHIEP_VU. DON_HANG, PHIEU_THU, LOP luôn có entity_type nên đã theo luật cũ. LICH_HEN có entity_type (cơ hội, lead, học sinh,
--   phụ huynh) nên cũng theo luật cũ.
-- Chỉ mục: không thêm (chỉ chạy khi dọn staging; lọc theo khoá chính của bảng đích).
-- pgTAP: supabase/tests/database/1113_don_thong_bao_theo_ref_kind.test.sql.

select set_config('hmt.migration', 'on', false);

-- app.purge_notification_ref_pred: điều kiện SQL chọn thông báo không có entity_type theo ref_kind (luật D1, D3).
-- Ai gọi: chỉ app.purge_pred_set (nội bộ). Đầu vào: danh sách cơ sở đang dọn, độ sâu đệ quy hiện tại.
-- Kết quả: chuỗi điều kiện, «false» khi không có bảng nào trong ánh xạ cần xoá.
create function app.purge_notification_ref_pred(p_branches uuid[], p_depth integer)
returns text
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_pred text;
begin
  -- Luật D1: mỗi ref_kind một bảng đích; chỉ lấy bảng có trong app.purge_scope với XOA.
  -- Luật D3: ref_kind ngoài danh sách này không sinh điều kiện nên không bị xoá theo ref_kind.
  select coalesce(string_agg(format('(entity_type is null and ref_kind = %L and entity_id in (select id from %s where %s))',
                                    m.ref_kind, s.table_name, app.purge_pred_set(s.table_name, p_branches, p_depth + 1)),
                             ' or ' order by m.ref_kind), 'false')
    into v_pred
    from (values ('TICKET', 'app.ticket'), ('HOAN_PHI', 'app.refund_request'), ('DUNG_HOC', 'app.enrollment_stop'),
                 ('BAO_LUU', 'app.enrollment_hold'), ('CHUYEN_LOP', 'app.class_transfer'), ('YEU_CAU_BUOI', 'app.session_request'),
                 ('PHIEU_NGHIEP_VU', 'app.ticket_task')) m(ref_kind, table_name)
    join app.purge_scope s on s.table_name = to_regclass(m.table_name) and s.action = 'XOA';
  return '(' || v_pred || ')';
end;
$$;
revoke all on function app.purge_notification_ref_pred(uuid[], integer) from public, anon, authenticated, service_role;

create function pg_temp.patch_fn(p_fn regprocedure, p_old text, p_new text, p_count int default 1) returns void language plpgsql as $f$
declare
  v_def text := pg_get_functiondef(p_fn);
  v_n int := (length(v_def) - length(replace(v_def, p_old, ''))) / length(p_old);
begin
  if v_n <> p_count then
    raise exception 'Mig 1113: % chỗ thay khớp % lần (phải đúng %): thân hàm đã khác, xem lại', p_fn, v_n, p_count;
  end if;
  execute replace(v_def, p_old, p_new);
end $f$;

-- Luật D1, D2: nhánh thông báo của app.purge_pred_set thêm điều kiện theo ref_kind; điều kiện theo entity_type và theo ghi chú giữ nguyên.
select pg_temp.patch_fn('app.purge_pred_set(regclass, uuid[], integer)'::regprocedure,
  $o$    return format('(%s or note_id in (select id from app.note where %s))', v_note, v_note);$o$,
  $n$    return format('(%s or %s or note_id in (select id from app.note where %s))',
                  v_note, app.purge_notification_ref_pred(p_branches, p_depth), v_note);$n$);

drop function pg_temp.patch_fn(regprocedure, text, text, int);

select set_config('hmt.migration', '', false);
