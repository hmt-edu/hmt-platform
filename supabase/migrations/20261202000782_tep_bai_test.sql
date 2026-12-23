-- Migration 782 (A3, CAO): ảnh bài làm của Phiếu Test lên kho tệp (Google Drive qua Apps Script). Chồng trên 664, 665, 669.
-- Chat duyệt thiết kế 02/12 (thư 02:52). Luật: ai Sửa được phiếu thì tải ảnh lên (phiếu chưa Huỷ); ai Xem được phiếu thì xem (qua Edge Function file-view,
-- không link Drive công khai); học sinh, phụ huynh KHÔNG thấy ở mọi đường (hàm, đọc thẳng bảng). Hạn xoá theo file_retention_days. Việc dọn hằng đêm: làm riêng (số 783).
-- Gồm: (1) bảng stored_file thêm loại BAI_TEST + cột student_test_id, bỏ bắt buộc bài giao và lớp; (2) app.test_file_visible; (3) chính sách đọc;
-- (4) app.file_authorize_upload thêm tham số p_test_id (đổi chữ ký: xoá bản cũ, gọi theo tên tham số vẫn chạy); (5) app.file_authorize_view thêm nhánh BAI_TEST;
-- (6) app.list_test_files. Không đổi dữ liệu cũ. Lỗi: HMT_KHONG_CO_QUYEN, HMT_PHIEU_TRANG_THAI_SAI, HMT_TEP_LOAI_SAI, HMT_TEP_DA_DON, HMT_KHONG_TIM_THAY.
select set_config('hmt.migration', 'on', false);

-- 1. Bảng.
alter table app.stored_file drop constraint stored_file_kind_check;
alter table app.stored_file add constraint stored_file_kind_check check (kind in ('BAI_NOP', 'DINH_KEM_GV', 'BAI_TEST'));
alter table app.stored_file add column student_test_id uuid references app.student_test (id); -- chỉ có với BAI_TEST
alter table app.stored_file alter column class_id drop not null;
alter table app.stored_file alter column assignment_id drop not null;
-- Mỗi tệp thuộc đúng một nguồn: phiếu kiểm tra (BAI_TEST) hoặc bài giao của lớp (hai loại còn lại). BAI_TEST không có học sinh, bài nộp
-- (hai ràng buộc cũ stored_file_check, stored_file_check1 vẫn đúng cho BAI_TEST).
alter table app.stored_file add constraint stored_file_nguon_check check (
  (kind = 'BAI_TEST' and student_test_id is not null and assignment_id is null and class_id is null)
  or (kind <> 'BAI_TEST' and student_test_id is null and assignment_id is not null and class_id is not null));
-- Chặn tải trùng ảnh trong cùng phiếu; cũng phục vụ tra theo phiếu (khoá ngoại, danh sách ảnh của phiếu).
create unique index stored_file_test_dedup_uq on app.stored_file (student_test_id, sha256) where kind = 'BAI_TEST' and status <> 'DA_XOA';

-- 2. Quyền xem ảnh của phiếu = quyền Xem phiếu (cùng phạm vi danh sách phiếu: toàn hệ thống, cơ sở, được phân công).
create function app.test_file_visible(p_test_id uuid)
returns boolean
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  t app.student_test;
begin
  if p_test_id is null then
    return false;
  end if;
  select * into t from app.student_test where id = p_test_id;
  return t.id is not null and app.test_scope_ok('XEM', t);
end;
$$;
comment on function app.test_file_visible(uuid) is 'Người gọi có quyền Xem phiếu kiểm tra này không (dùng cho ảnh bài làm).';
revoke execute on function app.test_file_visible(uuid) from public, anon;
grant execute on function app.test_file_visible(uuid) to authenticated;

-- 3. Đọc thẳng bảng: vẫn MỘT chính sách đọc (bài 664 giữ luật đó). Thêm nhánh: ảnh bài làm chỉ người xem được phiếu, và chỉ ảnh đang dùng
-- (đã dọn hoặc chưa tải xong không liệt kê). Dòng BAI_TEST không có bài giao nên nhánh cũ cho ra không thấy; dòng bài giao không đổi.
drop policy stored_file_read on app.stored_file;
create policy stored_file_read on app.stored_file for select to authenticated
  using ((select app.lms_assignment_visible(assignment_id))
      or (kind = 'BAI_TEST' and status = 'DANG_DUNG' and (select app.test_file_visible(student_test_id))));

-- 4. Kiểm quyền tải lên (đổi chữ ký: thêm p_test_id; bản 3 tham số cũ xoá để gọi theo tên không bị mơ hồ).
drop function app.file_authorize_upload(text, uuid, uuid);
create function app.file_authorize_upload(p_kind text, p_assignment_id uuid default null, p_student_id uuid default null, p_test_id uuid default null)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  a app.lms_assignment;
  v_student app.student;
  v_sub app.lms_submission;
  v_test app.student_test;
begin
  if p_kind not in ('BAI_NOP', 'DINH_KEM_GV', 'BAI_TEST') then
    perform app.raise_error('HMT_TEP_LOAI_SAI', 'Loại tệp không đúng.');
  end if;

  if p_kind = 'BAI_TEST' then
    -- Ảnh bài làm của phiếu kiểm tra đầu vào (mig 782): người có quyền Sửa phiếu (phụ trách, giáo viên chấm theo phạm vi, quản lý cơ sở...).
    -- Không cần công tắc Học tập (phiếu là việc tuyển sinh). Phiếu không có hoặc ngoài phạm vi: cùng một lỗi, không lộ phiếu tồn tại.
    if p_test_id is null then
      perform app.raise_error('HMT_TEP_LOAI_SAI', 'Chọn phiếu kiểm tra để đính kèm ảnh.');
    end if;
    select * into v_test from app.student_test where id = p_test_id;
    if v_test.id is null or not app.test_scope_ok('SUA', v_test) then
      perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền đính kèm ảnh vào phiếu này.');
    end if;
    if v_test.status_code = 'CANCELLED' then
      perform app.raise_error('HMT_PHIEU_TRANG_THAI_SAI', 'Phiếu đã huỷ chỉ xem được. Mở lại phiếu trước nếu cần đính kèm ảnh.');
    end if;
    return jsonb_build_object(
      'branch_id', v_test.branch_id, 'class_id', null, 'assignment_id', null, 'kind', p_kind,
      'submission_id', null, 'student_id', null, 'test_id', v_test.id,
      -- Ảnh bài làm thang xám như bài nộp của học sinh (nhẹ kho).
      'is_color', false,
      'delete_after', ((now() at time zone 'Asia/Ho_Chi_Minh')::date + app.file_setting_int('file_retention_days', v_test.branch_id)::integer),
      'limits', jsonb_build_object(
        'max_bytes', app.file_setting_int('file_max_mb', v_test.branch_id)::bigint * 1048576, -- allow-number: MB sang byte
        'max_count', app.file_setting_int('file_max_count_per_upload', v_test.branch_id)::integer,
        'max_total_bytes', app.file_setting_int('file_max_total_mb_per_upload', v_test.branch_id)::bigint * 1048576)); -- allow-number: MB sang byte
  end if;

  if p_kind = 'DINH_KEM_GV' then
    -- Luật Q14: quyền sẵn có của buổi giao (giáo viên hoặc trợ giảng, vận hành theo cơ sở); kèm công tắc HOC_TAP.
    a := app.lms_assert_assignment(p_assignment_id, 'SUA');
  else
    -- Luật quyền riêng: chỉ chính học sinh nộp bài; phụ huynh và nhân viên bị chặn, báo chung một lỗi.
    select s.* into v_student from app.student s
     where s.id = p_student_id
       and exists (select from app.user_account u where u.id = (select auth.uid()) and u.student_code = s.code and (select app.current_user_ready()));
    if v_student.id is null then
      perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền nộp bài này.');
    end if;
    perform app.require_feature('HOC_TAP', v_student.branch_id);
    select * into a from app.lms_assignment where id = p_assignment_id;
    -- Luật: bài phải được giao cho em này (không tiết lộ bài của em khác: cùng một lỗi).
    if a.id is null or not exists (select from app.lms_assignment_target t where t.assignment_id = a.id and t.student_id = v_student.id) then
      perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền nộp bài này.');
    end if;
    if a.status <> 'DANG_GIAO' then
      perform app.raise_error('HMT_LMS_BAI_DA_GO', 'Bài này đã được gỡ.');
    end if;
    -- Luật R-LMS-02: quá hạn chỉ nộp được khi bài cho phép nhận bài muộn.
    if now() > a.due_at and not a.allow_late then
      perform app.raise_error('HMT_LMS_QUA_HAN', 'Đã quá hạn nộp bài này.');
    end if;
    insert into app.lms_submission (assignment_id, student_id) values (a.id, v_student.id) on conflict (assignment_id, student_id) do nothing;
    select * into v_sub from app.lms_submission where assignment_id = a.id and student_id = v_student.id;
    -- Luật R-LMS-03: đã nộp mà bài không cho nộp lại thì chặn.
    if v_sub.submitted_at is not null and not a.allow_resubmit then
      perform app.raise_error('HMT_LMS_KHONG_NOP_LAI', 'Bài này không cho nộp lại.');
    end if;
  end if;

  return jsonb_build_object(
    'branch_id', a.branch_id, 'class_id', a.class_id, 'assignment_id', a.id, 'kind', p_kind,
    'submission_id', v_sub.id, 'student_id', v_student.id, 'test_id', null,
    -- Ảnh học sinh thang xám, ảnh giáo viên giữ màu (anh OK 24/11).
    'is_color', p_kind = 'DINH_KEM_GV',
    -- Chụp hạn giữ lúc tải lên (cấu hình có hiệu lực: không tính lại sau này).
    'delete_after', ((now() at time zone 'Asia/Ho_Chi_Minh')::date + app.file_setting_int('file_retention_days', a.branch_id)::integer),
    'limits', jsonb_build_object(
      'max_bytes', app.file_setting_int('file_max_mb', a.branch_id)::bigint * 1048576, -- allow-number: MB sang byte
      'max_count', app.file_setting_int('file_max_count_per_upload', a.branch_id)::integer,
      'max_total_bytes', app.file_setting_int('file_max_total_mb_per_upload', a.branch_id)::bigint * 1048576)); -- allow-number: MB sang byte
end;
$$;
comment on function app.file_authorize_upload(text, uuid, uuid, uuid) is 'Kiểm quyền tải tệp lên (học sinh nộp bài, giáo viên đính kèm, người sửa phiếu kiểm tra đính kèm ảnh bài làm); trả thông tin để Edge Function ghi stored_file.';
revoke execute on function app.file_authorize_upload(text, uuid, uuid, uuid) from public, anon;
grant execute on function app.file_authorize_upload(text, uuid, uuid, uuid) to authenticated;

-- 5. Kiểm quyền xem: thêm nhánh BAI_TEST (create or replace, quyền gọi giữ nguyên).
create or replace function app.file_authorize_view(p_file_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  f app.stored_file;
  v_ok boolean;
begin
  select * into f from app.stored_file where id = p_file_id;
  -- Không có tệp và không có quyền cùng một lỗi (không lộ tệp tồn tại hay không).
  if f.id is null then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền xem tệp này.');
  end if;
  if f.kind = 'BAI_TEST' then
    -- Ảnh bài làm của phiếu kiểm tra (mig 782): chỉ người có quyền Xem phiếu. Học sinh, phụ huynh KHÔNG xem qua đường này.
    v_ok := app.test_file_visible(f.student_test_id);
  else
    -- Nhân viên: theo quyền xem bài giao (cùng luật RLS bảng LMS).
    v_ok := app.lms_assignment_visible(f.assignment_id);
  end if;
  if not v_ok and f.kind <> 'BAI_TEST' then
    -- Học sinh, phụ huynh: ảnh của em mình (BAI_NOP), hoặc tệp đề của bài giao cho em mình (DINH_KEM_GV); cơ sở phải bật Học tập.
    v_ok := exists (
      select from app.student s
       where s.id in (select app.portal_student_ids())
         and app.feature_enabled('HOC_TAP', s.branch_id)
         and ((f.kind = 'BAI_NOP' and s.id = f.student_id)
           or (f.kind = 'DINH_KEM_GV' and exists (select from app.lms_assignment_target t where t.assignment_id = f.assignment_id and t.student_id = s.id))));
  end if;
  if not v_ok then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền xem tệp này.');
  end if;
  if f.status = 'DA_XOA' then
    perform app.raise_error('HMT_TEP_DA_DON', 'Ảnh đã được dọn theo quy định lưu trữ.');
  end if;
  if f.status <> 'DANG_DUNG' then
    perform app.raise_error('HMT_KHONG_TIM_THAY', 'Tệp chưa tải xong.');
  end if;
  return jsonb_build_object('storage_key', f.storage_key, 'thumb_storage_key', f.thumb_storage_key, 'mime_type', f.mime_type, 'size_bytes', f.size_bytes);
end;
$$;

-- 6. Danh sách ảnh của một phiếu (chỉ ảnh đang dùng), cùng quyền xem.
create function app.list_test_files(p_test_id uuid)
returns table (id uuid, mime_type text, size_bytes bigint, has_thumb boolean, created_at timestamptz, uploaded_by_name text)
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  if not app.test_file_visible(p_test_id) then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền xem ảnh của phiếu này.');
  end if;
  return query
    select f.id, f.mime_type, f.size_bytes, f.thumb_storage_key is not null, f.created_at, app.staff_display_name(f.owner_user_id)
      from app.stored_file f
     where f.kind = 'BAI_TEST' and f.student_test_id = p_test_id and f.status = 'DANG_DUNG'
     order by f.created_at, f.id;
end;
$$;
comment on function app.list_test_files(uuid) is 'Ảnh bài làm đang dùng của một phiếu kiểm tra (người có quyền Xem phiếu); mở ảnh qua Edge Function file-view.';
revoke execute on function app.list_test_files(uuid) from public, anon;
grant execute on function app.list_test_files(uuid) to authenticated;
