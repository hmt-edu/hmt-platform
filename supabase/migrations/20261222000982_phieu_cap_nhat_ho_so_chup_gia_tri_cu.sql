-- 982 (Soi UX CSKH dòng 17, Chat cấp số 22/12): phiếu Cập nhật hồ sơ chụp giá trị hiện tại của các trường sẽ đổi ngay lúc tạo (và khi sửa Nháp),
-- để người duyệt thấy «cũ → mới» trước khi thực hiện. Trước đây chỉ khi thực hiện mới ghi result.before.
-- Cách làm: trigger before insert / update of payload trên app.ticket_task, chỉ cho task_type CAP_NHAT_HO_SO còn Nháp hoặc Chờ duyệt;
-- ghi vào payload.before đúng các khoá có trong payload.changes. Không chép lại hàm create_ticket_task (dài), không đổi cách thực hiện phiếu (vẫn ghi result.before thật lúc áp).
-- Phiếu cũ không có payload.before: giao diện ghi «Không ghi lại». Không đổi bảng, quyền.
-- Tên trigger bắt đầu «ticket_task_chup_» để chạy SAU ticket_task_check_scope (kiểm phạm vi trước, không đọc hồ sơ ngoài phạm vi).

-- Chụp giá trị hiện tại. Ai gọi: chỉ trigger (thu quyền gọi thẳng). Đầu vào: dòng phiếu mới. Kết quả: dòng có payload.before.
-- Luật đọc hồ sơ giống app.execute_ticket_task (mig 626): STUDENT là học sinh của ticket; PARENT là phụ huynh của ticket hoặc phụ huynh của học sinh.
create or replace function app.ticket_task_snapshot_profile()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_student uuid;
  v_parent uuid;
  v_all jsonb;
  v_before jsonb;
begin
  -- Chỉ phiếu Cập nhật hồ sơ chưa duyệt xong; phiếu khác giữ nguyên payload.
  if new.task_type <> 'CAP_NHAT_HO_SO' or new.status_code not in ('NHAP', 'CHO_DUYET')
     or jsonb_typeof(new.payload -> 'changes') is distinct from 'object' then
    return new;
  end if;
  select t.student_id, coalesce(t.parent_id, (select s.parent_id from app.student s where s.id = t.student_id))
    into v_student, v_parent
    from app.ticket t where t.id = new.ticket_id;
  -- Cùng danh sách trường mà hàm thực hiện ghi result.before.
  if new.payload ->> 'entity' = 'STUDENT' then
    select jsonb_build_object('school', s.school, 'school_type', s.school_type, 'grade', s.grade, 'goal', s.goal, 'gender', s.gender)
      into v_all from app.student s where s.id = v_student;
  elsif new.payload ->> 'entity' = 'PARENT' then
    select jsonb_build_object('full_name', p.full_name, 'address', p.address, 'relative_name', p.relative_name)
      into v_all from app.parent p where p.id = v_parent;
  end if;
  if v_all is null then
    return new;
  end if;
  -- Chỉ giữ khoá phiếu đổi, để không lộ thêm trường của hồ sơ.
  select coalesce(jsonb_object_agg(k, v_all -> k), '{}'::jsonb) into v_before
    from jsonb_object_keys(new.payload -> 'changes') k
   where v_all ? k;
  new.payload := new.payload || jsonb_build_object('before', v_before);
  return new;
end;
$$;
revoke execute on function app.ticket_task_snapshot_profile() from public, anon, authenticated;

drop trigger if exists ticket_task_chup_ho_so_cu on app.ticket_task;
create trigger ticket_task_chup_ho_so_cu
  before insert or update of payload on app.ticket_task
  for each row execute function app.ticket_task_snapshot_profile();
