-- Migration 1063 (Code F, Chat cấp 18:39 23/12; Soi UX Đào tạo dòng 129, khung SOI2_LOP03_dang_chon, _hop_co_em_loi, _xong).
-- «Xếp thêm» ở Học sinh của lớp: chọn nhiều ghi danh Chờ xếp lớp, chọn một ngày vào lớp, xem trước từng em xếp được hay không
-- (trùng giờ, không hợp lớp, lớp hết chỗ…), rồi chỉ xếp các em «Xếp được».
-- Hàm mới app.class_assign_precheck CHỈ ĐỌC: gọi đúng các bước kiểm của app.assign_enrollment_class (mig 101) cho từng em trong khối
-- bắt lỗi riêng, không ghi gì. Xếp thật vẫn qua app.assign_enrollments_to_classes (mig 114) với các em «Xếp được»: luật không đổi,
-- máy chủ kiểm lại lúc xếp. Chỉ mục: không thêm (đọc app.enrollment, app.class theo khoá chính; class_seats_left dùng
-- enrollment_class_class_open_idx).

select set_config('hmt.migration', 'on', false);

-- app.class_assign_precheck(lớp, các ghi danh, ngày vào lớp): xem trước xếp nhiều ghi danh vào MỘT lớp (Soi UX LOP-03, R-GD-05, R-GD-08).
-- Ai gọi: người có Ghi danh · Sửa ở cơ sở của lớp (như app.assign_enrollment_class); Vận hành lớp bật ở cơ sở đó.
-- Đầu vào: lớp đích, danh sách id ghi danh (1 tới list_page_size_max), ngày vào lớp.
-- Kết quả: jsonb mảng, mỗi phần tử {enrollment_id, ok, code, message} theo đúng thứ tự đầu vào (bỏ id trùng). ok = true thì xếp được;
--   ok = false thì code là mã lỗi HMT_* (HINT của app.raise_error) và message là câu tiếng Việt giao diện hiện thẳng.
-- Luật (đều là luật của app.assign_enrollment_class, gọi lại chính hàm kiểm, không chép):
--   R-GD-05 chỉ ghi danh Chờ xếp lớp; R-GD-08 lớp đã duyệt, đúng cơ sở, đúng môn, khối của gói, còn chỗ (app.assert_class_fits);
--   ngày vào lớp hợp lệ (app.assert_enrol_start_date); không trùng giờ lớp khác của em (app.assert_no_time_clash).
--   Chỗ trống tính dồn: mỗi em «Xếp được» chiếm một chỗ, em vượt sĩ số tối đa báo HMT_LOP_HET_CHO (kiểm từng em không thấy được).
create or replace function app.class_assign_precheck(p_class_id uuid, p_enrollment_ids uuid[], p_start_date date)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  c app.class;
  e app.enrollment;
  v_id uuid;
  v_seats integer;
  v_ok_count integer := 0;
  v_out jsonb := '[]'::jsonb;
  v_code text;
  v_msg text;
begin
  -- Lớp đích phải có; quyền và công tắc theo cơ sở của lớp (cả lô một lần).
  select * into c from app.class where id = p_class_id;
  if c.id is null then
    perform app.raise_error('HMT_LOP_KHONG_TIM_THAY', 'Xếp lớp: không tìm thấy lớp.');
  end if;
  perform app.assert_can('ENROLLMENT', 'SUA', c.branch_id);
  perform app.require_feature('VAN_HANH_LOP', c.branch_id);

  -- Số ghi danh mỗi lần: 1 tới trần trang danh sách (tham số list_page_size_max).
  if coalesce(cardinality(p_enrollment_ids), 0) = 0 then
    perform app.raise_error('HMT_THIEU_THONG_TIN', 'Chưa chọn ghi danh nào để xếp lớp.');
  end if;
  if cardinality(p_enrollment_ids) > app.get_setting_int('list_page_size_max') then
    perform app.raise_error('HMT_QUA_NHIEU_BAN_GHI', 'Chọn quá nhiều ghi danh một lần, hãy chia nhỏ.');
  end if;
  if p_start_date is null then
    perform app.raise_error('HMT_THIEU_THONG_TIN', 'Chọn ngày vào lớp.');
  end if;

  -- Chỗ còn của lớp lúc xem (null = không giới hạn sĩ số).
  v_seats := app.class_seats_left(p_class_id);

  for v_id in select x.id from unnest(p_enrollment_ids) with ordinality as x(id, n) group by x.id order by min(x.n) loop
    v_code := null;
    v_msg := null;
    begin
      select * into e from app.enrollment where id = v_id;
      if e.id is null then
        perform app.raise_error('HMT_KHONG_TIM_THAY', 'Không tìm thấy ghi danh.');
      end if;
      perform app.assert_can('ENROLLMENT', 'SUA', e.branch_id);
      -- R-GD-05: chỉ ghi danh Chờ xếp lớp xếp lớp lần đầu (cùng câu với app.assign_enrollment_class).
      if e.status_code <> 'CHO_XEP_LOP' then
        perform app.raise_error('HMT_GHI_DANH_KHONG_CHO_XEP', 'Chỉ ghi danh Chờ xếp lớp mới xếp lớp lần đầu. Đổi lớp đi qua ticket đề nghị.');
      end if;
      -- R-GD-08: lớp hợp (duyệt, cơ sở, môn, khối, còn chỗ trước lô này).
      perform app.assert_class_fits(p_class_id, e.package_id, e.branch_id, 'Xếp lớp');
      -- Ngày vào lớp hợp lệ với lịch lớp.
      perform app.assert_enrol_start_date(p_class_id, p_start_date, 'Xếp lớp');
      -- Không trùng giờ lớp khác của em.
      perform app.assert_no_time_clash(e.student_id, p_class_id, p_start_date, e.id, 'Xếp lớp');
      -- Chỗ tính dồn trong lô: em thứ (chỗ còn + 1) trở đi không còn chỗ.
      if v_seats is not null and v_ok_count >= v_seats then
        perform app.raise_error('HMT_LOP_HET_CHO', 'Xếp lớp: lớp đã đủ sĩ số tối đa.');
      end if;
    exception when sqlstate 'P0001' then
      -- Chỉ bắt lỗi nghiệp vụ (app.raise_error); lỗi khác (hỏng dữ liệu, quyền hệ thống) vẫn dừng cả lần gọi.
      get stacked diagnostics v_msg = message_text, v_code = pg_exception_hint;
    end;
    if v_code is null and v_msg is null then
      v_ok_count := v_ok_count + 1;
    end if;
    v_out := v_out || jsonb_build_array(jsonb_build_object(
      'enrollment_id', v_id,
      'ok', v_code is null and v_msg is null,
      'code', v_code,
      'message', v_msg));
  end loop;
  return v_out;
end;
$$;

-- app.class_assign_dates(lớp): buổi sắp tới của MỘT lớp để chọn «Ngày vào lớp» ở hộp Xếp n em (cùng cách tính «upcoming» của
-- app.enrollment_matching_classes, mig 931: buổi Nháp, Đã chốt từ hôm nay, ít nhất 8 buổi hoặc phủ một tháng).
-- Ai gọi: người có Ghi danh · Sửa ở cơ sở của lớp. Kết quả: jsonb mảng {date, session_no}. Chỉ đọc.
create or replace function app.class_assign_dates(p_class_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  c app.class;
  v_today date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
begin
  select * into c from app.class where id = p_class_id;
  if c.id is null then
    perform app.raise_error('HMT_LOP_KHONG_TIM_THAY', 'Xếp lớp: không tìm thấy lớp.');
  end if;
  perform app.assert_can('ENROLLMENT', 'SUA', c.branch_id);
  return coalesce((select jsonb_agg(jsonb_build_object('date', u.session_date, 'session_no', u.session_no) order by u.session_date, u.start_time)
                     from (select x.session_date, x.session_no, x.start_time,
                                  row_number() over (order by x.session_date, x.start_time) as rn
                             from app.class_session x where x.class_id = c.id and x.status_code in ('NHAP', 'DA_CHOT')
                              and x.session_date >= v_today) u
                    where u.rn <= 8 -- allow-number: ít nhất số buổi gợi ý như hộp Xếp lớp (mig 931)
                       or u.session_date <= (v_today + interval '1 month')::date), '[]'::jsonb); -- allow-number: phủ một tháng như mig 931
end;
$$;

revoke all on function app.class_assign_precheck(uuid, uuid[], date), app.class_assign_dates(uuid) from public, anon;
grant execute on function app.class_assign_precheck(uuid, uuid[], date), app.class_assign_dates(uuid) to authenticated;
