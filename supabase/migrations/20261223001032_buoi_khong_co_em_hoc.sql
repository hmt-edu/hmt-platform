-- Migration 1032 (Code D, 23/12/2026; Chat 11:41, 12:09; Soi UX Đào tạo vòng 2 dòng 143): buổi đã chốt danh sách mà KHÔNG CÓ EM NÀO
-- (vd lớp riêng mà em duy nhất đang Bảo lưu, R-GD-09, R-GIO-03) không còn là việc của giáo viên.
-- Luật: buổi Chốt lịch / Hoàn thành có 0 dòng điểm danh đang hiệu lực mang nhãn «Không có em học» (mã KHONG_CO_EM, tone neutral). Nhãn này
-- thay mọi nhãn hạn và việc (Chưa điểm danh, Còn thiếu, Quá hạn, Chưa xuất báo cáo lớp, BTVN treo, Lệch điểm danh); giữ Dạy thay, Cần xếp
-- giáo viên. Không đổi tình trạng buổi (không tự huỷ, không xoá; R-BUOI-02), không đụng trừ giờ, dấu Đúng hạn/Trễ hạn, công giáo viên
-- (Chat hỏi anh, Q-154). CRM lọc được qua bộ lọc nhãn (filters.labels đi qua app.session_labels như mọi nhãn).
-- (1) app.session_labels (bản đang chạy, gốc mig 818): 0 em thì trả nhãn KHONG_CO_EM và dừng.
-- (2) app.session_reminders (gốc mig 907): 0 em thì không nhắc giáo viên (điểm danh, hoàn tất).
-- (3) app.session_fields (gốc mig 809): «Tiến độ việc» = Không có em học; không trường Hạn hoàn tất, Báo cáo lớp.
-- Vá trên THÂN ĐANG CHẠY (pg_get_functiondef), mỗi chỗ thay khớp đúng một lần, không thì dừng; SQL động vì lý do này. Quyền gọi giữ nguyên.
-- Chỉ mục: không thêm (chỉ đổi phần tính nhãn trên từng buổi đã lọc sẵn).

select set_config('hmt.migration', 'on', false);

drop function if exists pg_temp.patch_fn(regprocedure, text[]);
create function pg_temp.patch_fn(p_fn regprocedure, p_pairs text[]) returns void language plpgsql as $f$
declare
  v_def text := pg_get_functiondef(p_fn);
  v_n int;
begin
  for i in 1 .. array_length(p_pairs, 1) / 2 loop -- allow-number: mảng xếp cặp (chữ cũ, chữ mới)
    v_n := (length(v_def) - length(replace(v_def, p_pairs[2 * i - 1], ''))) / length(p_pairs[2 * i - 1]); -- allow-number: chữ cũ ở vị trí lẻ
    if v_n <> 1 then
      raise exception 'Mig 1032: % chỗ thay thứ % khớp % lần (phải đúng 1): thân hàm đã khác, xem lại', p_fn, i, v_n;
    end if;
    v_def := replace(v_def, p_pairs[2 * i - 1], p_pairs[2 * i]); -- allow-number: chữ mới ở vị trí chẵn
  end loop;
  execute v_def;
end;
$f$;

-- (1)
select pg_temp.patch_fn('app.session_labels(app.class_session)'::regprocedure, array[
$o$  p := app.session_progress(s);
$o$,
$n$  p := app.session_progress(s);

  -- Mig 1032, luật «Không có em học»: buổi đã chốt mà danh sách 0 em thì không có việc nào cho giáo viên; chỉ giữ Dạy thay, Cần xếp.
  if coalesce((p ->> 'attendance_total')::integer, 0) = 0 then
    v_labels := v_labels || app.session_label('KHONG_CO_EM', 'Không có em học', 'neutral');
    return jsonb_build_object('codes', (select coalesce(jsonb_agg(l -> 'code'), '[]'::jsonb) from jsonb_array_elements(v_labels) l),
                              'labels', v_labels, 'progress', p);
  end if;
$n$]);

-- (2)
select pg_temp.patch_fn('app.session_reminders(app.class_session)'::regprocedure, array[
$o$  p := app.session_progress(s);
$o$,
$n$  p := app.session_progress(s);
  -- Mig 1032, luật «Không có em học»: buổi 0 em không nhắc điểm danh, hoàn tất.
  if coalesce((p ->> 'attendance_total')::integer, 0) = 0 then
    return v_items;
  end if;
$n$]);

-- (3)
select pg_temp.patch_fn('app.session_fields(app.class_session, jsonb)'::regprocedure, array[
$o$  elsif v_now < v_start then
$o$,
$n$  elsif v_codes ? 'KHONG_CO_EM' then
    -- Mig 1032, luật «Không có em học»: không còn việc nào của giáo viên.
    v_work := app.session_label('KHONG_CO_EM', 'Không có em học', 'neutral');
  elsif v_now < v_start then
$n$,
$o$  if s.status_code in ('DA_CHOT', 'DONE') then
$o$,
$n$  if s.status_code in ('DA_CHOT', 'DONE') and not (v_codes ? 'KHONG_CO_EM') then
$n$,
$o$'deadline', app.session_deadline_field(s),$o$,
$n$'deadline', case when v_codes ? 'KHONG_CO_EM' then null else app.session_deadline_field(s) end,$n$]);

drop function pg_temp.patch_fn(regprocedure, text[]);
