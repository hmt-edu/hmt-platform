-- Migration 951 (Q-124, anh Trường chốt 22/12 qua Chat 15:06, PR b/2): ngừng ghi khối bằng tay, ẩn màn Lên khối.
-- Sau mig 950 khối của học sinh tính từ năm sinh; cột app.student.grade không còn hàm đọc nào dùng.
--   (1) app.update_student (bản mig 570): không ghi cột grade (KH-06 bỏ ô Khối, hiện khối tính chỉ để xem).
--   (2) Phiếu Cập nhật hồ sơ: Ngừng trường «Khối» trong cấu hình app.ticket_task_field (không xoá, chỉ Ngừng); tạo phiếu mới đổi khối
--       bị chặn bởi luật có sẵn HMT_PHIEU_TRUONG_SAI. Phiếu cũ đã tạo có đổi khối vẫn thực hiện được (chỉ ghi vào cột không còn dùng).
--   (3) Màn Lên khối (KH-08): ẩn khỏi menu ở giao diện; GIỮ bảng đợt, dòng đợt và các hàm để tra lại lịch sử.
-- Chưa làm (chờ #1618 mig 946 gộp vì cùng hàm): nạp dữ liệu (app.import_one_student) thôi ghi cột khoi; PR sau.
-- Chỉ mục: không thêm.

select set_config('hmt.migration', 'on', false);

-- (1)
create or replace function app.update_student(p_id uuid, p_data jsonb)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_old app.student;
  v app.student;
  v_other app.student;
begin
  select * into v_old from app.student where id = p_id;
  if v_old.id is null then
    perform app.raise_error('HMT_KHONG_TIM_THAY', 'Không tìm thấy học sinh.');
  end if;
  perform app.assert_can('STUDENT', 'SUA', v_old.branch_id);
  if v_old.record_status = 'DA_GOP' then
    perform app.raise_error('HMT_BAN_GHI_DA_GOP', 'Học sinh này đã gộp vào hồ sơ khác, chỉ xem được.');
  end if;

  v := jsonb_populate_record(v_old, coalesce(p_data, '{}'::jsonb));
  v.full_name := btrim(coalesce(v.full_name, ''));
  v.school := nullif(btrim(coalesce(v.school, '')), '');
  v.school_type := nullif(btrim(coalesce(v.school_type, '')), '');
  v.goal := nullif(btrim(coalesce(v.goal, '')), '');
  -- Có ngày sinh mà không gửi năm sinh thì lấy năm của ngày sinh (Đ165: năm sinh bắt buộc, ngày sinh không).
  if (p_data ? 'birth_date') and not (p_data ? 'birth_year') and v.birth_date is not null then
    v.birth_year := extract(year from v.birth_date)::integer;
  end if;

  -- Luật R-CRM-03: hồ sơ học sinh bắt buộc có họ tên và năm sinh.
  if v.full_name = '' or v.birth_year is null then
    perform app.raise_error('HMT_THIEU_HOC_SINH', 'Hồ sơ học sinh bắt buộc có họ tên và năm sinh.');
  end if;
  -- Luật: năm sinh hợp lý, và khớp ngày sinh nếu có ngày sinh.
  if v.birth_year < 1900 or v.birth_year > extract(year from now())::integer -- allow-number: 1900 là cận dưới của cột birth_year
     or (v.birth_date is not null and extract(year from v.birth_date)::integer <> v.birth_year) then
    perform app.raise_error('HMT_NAM_SINH_SAI', 'Năm sinh không hợp lệ hoặc không khớp ngày sinh.');
  end if;
  -- Luật R-CRM-27: cùng phụ huynh không có hai em trùng họ tên (không dấu) và năm sinh.
  if app.fold_text(v.full_name) <> app.fold_text(v_old.full_name) or v.birth_year <> v_old.birth_year then
    select * into v_other from app.student o
     where o.id <> p_id and o.parent_id = v_old.parent_id and o.record_status = 'DANG_DUNG'
       and app.fold_text(o.full_name) = app.fold_text(v.full_name) and o.birth_year = v.birth_year
     limit 1;
    if v_other.id is not null then
      -- Chỉ nêu tên và mã khi người sửa xem được cơ sở của em trùng; ngoài phạm vi thì báo chung.
      if app.can_see_branch('STUDENT', 'XEM', v_other.branch_id) then
        perform app.raise_error('HMT_HOC_SINH_TRUNG',
          'Phụ huynh này đã có học sinh trùng họ tên và năm sinh: ' || v_other.full_name || ' (' || v_other.code || ').');
      end if;
      perform app.raise_error('HMT_HOC_SINH_TRUNG', 'Phụ huynh này đã có học sinh trùng họ tên và năm sinh.');
    end if;
  end if;
  -- Luật R-CRM-28: cơ sở tiếp nhận chỉ Admin sửa.
  if v.branch_id is distinct from v_old.branch_id and not ('ADMIN' = any (app.current_roles())) then
    perform app.raise_error('HMT_CHI_ADMIN_DOI_CO_SO', 'Chỉ Admin được sửa cơ sở tiếp nhận.');
  end if;

  -- Mig 951 (Q-124): khối tính từ năm sinh (app.student_grade), không ghi cột grade nữa; khoá grade gửi lên bị bỏ qua.
  update app.student set full_name = v.full_name, birth_date = v.birth_date, birth_year = v.birth_year,
         school = v.school, school_type = v.school_type, gender = v.gender, goal = v.goal, branch_id = v.branch_id
   where id = p_id;
  -- Ô tìm kiếm của phiếu kiểm tra có tên học sinh: tính lại.
  if v.full_name <> v_old.full_name then
    update app.student_test t set search_text = app.student_test_search_text(t) where t.student_id = p_id;
  end if;
end;
$$;

-- (2)
update app.ticket_task_field set is_active = false where entity = 'STUDENT' and field_code = 'grade';

select set_config('hmt.migration', '', false);
