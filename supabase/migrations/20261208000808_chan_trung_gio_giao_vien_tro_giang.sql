-- Migration 808 (KHO 2.2, anh chốt 08/12/2026 14:30): giáo viên VÀ trợ giảng không được có hai buổi chồng giờ.
-- Thay «chỉ cảnh báo» của R-LOP-08 (23/10) bằng CHẶN ở mọi chỗ sinh hoặc đổi buổi. Cách làm: MỘT hàm kiểm dùng chung
-- (app.session_staff_clash) và trigger trên app.class_session gọi hàm đó, nên mọi đường ghi buổi đều qua: lưu thời khoá biểu
-- và duyệt lớp (sinh lịch), sinh lại lịch, duyệt học bù, bổ trợ, củng cố, kiểm tra, đổi giáo viên hoặc dạy thay một buổi,
-- dời buổi, đổi lịch qua phiếu, buổi thêm cuối lịch khi trung tâm huỷ.
-- Luật:
--   * Trùng = hai buổi còn sống (Nháp, Chốt lịch, Hoàn thành) cùng ngày, giờ giao nhau (chạm đầu mút không tính), có chung một người
--     ở vai giáo viên hoặc trợ giảng (giáo viên buổi này là trợ giảng buổi kia cũng tính). Buổi huỷ, buổi đã thay không tính.
--   * Lớp luân phiên Đại/Hình (R-LOP-13) không trùng: hai lớp xen kẽ tuần nên không có buổi thật cùng ngày (kiểm ở cấp buổi thật).
--   * Không tự sửa dữ liệu cũ: chỉ kiểm khi thêm buổi, hoặc khi đổi ngày, giờ, giáo viên, trợ giảng của buổi, hoặc buổi sống lại.
--     Chuyển trạng thái giữa Nháp, Chốt lịch, Hoàn thành (tự chốt, tự hoàn thành) không kiểm, nên buổi trùng có sẵn vẫn chạy tiếp.
-- Trùng phòng vẫn chỉ cảnh báo (R-LOP-08 giữ nguyên phần phòng).
-- Hiệu năng: tra theo chỉ mục có sẵn class_session_teacher_idx (teacher_id, session_date) và class_session_assistant_idx
-- (assistant_id, session_date); không thêm chỉ mục.

-- app.session_staff_clash(buổi): câu báo buổi đầu tiên chồng giờ với người dạy của buổi đã cho, hoặc NULL nếu không trùng.
-- Ai gọi: trigger bên dưới (nội bộ, không cấp cho người dùng). Đầu vào: id buổi. Kết quả: câu tiếng Việt nêu người, lớp, buổi, ngày, giờ.
create or replace function app.session_staff_clash(p_session_id uuid)
returns text
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  s app.class_session;
  v_msg text;
begin
  select * into s from app.class_session where id = p_session_id;
  -- Buổi không còn sống (huỷ, đã thay) hoặc chưa có người dạy thì không kiểm.
  if s.id is null or s.status_code not in ('NHAP', 'DA_CHOT', 'DONE') or (s.teacher_id is null and s.assistant_id is null) then
    return null;
  end if;
  -- Luật trùng giờ người dạy (R-LOP-08, 08/12): buổi khác còn sống, cùng ngày, giờ giao nhau, chung một người ở vai GV hoặc TG.
  select format('%s %s đã có buổi %s · %s ngày %s, %s–%s. Một người không được dạy hai buổi chồng giờ.',
                case when p.person_id = b.teacher_id then 'Giáo viên' else 'Trợ giảng' end,
                coalesce(u.display_name, ''), c.code,
                case when b.session_no is null then coalesce(ty.name, 'buổi khác') else 'Buổi ' || b.session_no end,
                to_char(b.session_date, 'DD/MM/YYYY'), to_char(b.start_time, 'HH24:MI'), to_char(b.end_time, 'HH24:MI'))
    into v_msg
    from (select s.teacher_id as person_id where s.teacher_id is not null
          union select s.assistant_id where s.assistant_id is not null) p
    join app.class_session b
      on b.session_date = s.session_date and b.id <> s.id
     and (b.teacher_id = p.person_id or b.assistant_id = p.person_id)
     and b.start_time < s.end_time and s.start_time < b.end_time
     and b.status_code in ('NHAP', 'DA_CHOT', 'DONE')
    join app.class c on c.id = b.class_id
    left join app.user_account u on u.id = p.person_id
    left join app.catalog_item ty on ty.catalog_code = 'SESSION_TYPE' and ty.code = b.type_code
   order by b.start_time, c.code
   limit 1;
  return v_msg;
end;
$$;

revoke all on function app.session_staff_clash(uuid) from public, anon, authenticated;

-- app.assert_no_session_staff_clash(): trigger AFTER (chạy cuối câu lệnh nên thấy đủ các buổi vừa sinh cùng lúc). Trùng thì chặn
-- bằng lỗi HMT_TRUNG_GIO_NGUOI_DAY, cả giao dịch lùi lại (không buổi nào được ghi).
create or replace function app.assert_no_session_staff_clash()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_msg text;
begin
  v_msg := app.session_staff_clash(new.id);
  if v_msg is not null then
    perform app.raise_error('HMT_TRUNG_GIO_NGUOI_DAY', v_msg);
  end if;
  return null;
end;
$$;

revoke all on function app.assert_no_session_staff_clash() from public, anon, authenticated;

-- Thêm buổi còn sống.
create trigger class_session_staff_clash_ins
  after insert on app.class_session
  for each row
  when (new.status_code in ('NHAP', 'DA_CHOT', 'DONE') and (new.teacher_id is not null or new.assistant_id is not null))
  execute function app.assert_no_session_staff_clash();

-- Đổi ngày, giờ, người dạy của buổi còn sống, hoặc buổi sống lại. Đổi trạng thái giữa các trạng thái sống thì không kiểm.
create trigger class_session_staff_clash_upd
  after update of session_date, start_time, end_time, teacher_id, assistant_id, status_code on app.class_session
  for each row
  when (new.status_code in ('NHAP', 'DA_CHOT', 'DONE') and (new.teacher_id is not null or new.assistant_id is not null)
        and ((new.session_date, new.start_time, new.end_time) is distinct from (old.session_date, old.start_time, old.end_time)
             or new.teacher_id is distinct from old.teacher_id
             or new.assistant_id is distinct from old.assistant_id
             or old.status_code not in ('NHAP', 'DA_CHOT', 'DONE')))
  execute function app.assert_no_session_staff_clash();
