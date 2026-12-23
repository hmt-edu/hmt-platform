-- Migration 809 (Code E, 08/12/2026, KHO 2.3, Chat cấp số 809): Lịch dạy /gv (GV2-03) theo quyết định anh Trường 08/12/2026.
-- (e) Nhãn của buổi thành các TRƯỜNG riêng để Danh sách có cột, lọc, Group By: Tiến độ việc, Hạn hoàn tất, Báo cáo lớp,
--     Điểm danh khớp vận hành, Dạy thay. Không thêm bảng: tính từ chính kết quả app.session_labels (một nguồn, F2).
-- (b) Khung giờ của lưới Lịch dạy là tham số Cài đặt (mặc định 07:00–22:00), hàm đọc lịch trả kèm.
-- F2: tab «Buổi học» của Chi tiết lớp ghi «Trễ hạn» cho buổi CHƯA Done (trường timeliness cũ); nay dùng cùng hàm Hạn hoàn tất.
-- Luật: R-GV-05 (hạn hoàn tất, Đúng/Trễ hạn theo dấu), R-GIO-06 (Còn thiếu), R-GIO-12 (Thiếu nhận xét), R-DD-06 (Lệch điểm danh),
--       R-LOP-11 (Dạy thay), R-GV-16 (BTVN treo), R-GV-08 (chỉ buổi của mình, không đổi), R-GV-13 (không thêm thông tin nhạy cảm).
-- Không đổi quyền, chữ ký hàm, phạm vi, thứ tự, phân trang. Không thêm chỉ mục: các hàm mới chỉ tính trên dòng đã có trong trang (tối đa 100).

-- ---------- Tham số mới (khai báo chỉ qua migration, trigger tg_setting_def_rules đòi cờ hmt.migration) ----------
select set_config('hmt.migration', 'on', false);
insert into app.setting_def (key, name, value_type, unit, min_value, max_value, value, allow_branch_override, module, legacy_ref, description)
values
  ('teacher_schedule_grid_first_hour', 'Lịch dạy: giờ đầu của lưới', 'INT', 'giờ', 0, 23, '7', false, 'CONG_GIAO_VIEN', null,
   'Lưới giờ của Lịch dạy (cổng Giáo viên) bắt đầu từ giờ này. Buổi sớm hơn thì lưới tự mở rộng cho đủ.'),
  ('teacher_schedule_grid_last_hour', 'Lịch dạy: giờ cuối của lưới', 'INT', 'giờ', 1, 24, '22', false, 'CONG_GIAO_VIEN', null,
   'Lưới giờ của Lịch dạy (cổng Giáo viên) kết thúc ở giờ này. Buổi muộn hơn thì lưới tự mở rộng cho đủ.'),
  ('teacher_deadline_soon_hours', 'Mốc «Sắp quá hạn» hoàn tất buổi', 'INT', 'giờ', 1, 72, '24', true, 'SLA_GIAO_VIEN', null,
   'Buổi đã kết thúc mà hạn hoàn tất còn dưới bấy nhiêu giờ thì trường «Hạn hoàn tất» ghi «Sắp quá hạn» (góc nhìn «Sắp quá hạn» của Lịch dạy).')
on conflict (key) do nothing;
select set_config('hmt.migration', '', false);

-- ---------- app.session_missing_items ----------
-- app.session_missing_items(buổi, tiến độ): danh sách việc giáo viên còn thiếu của buổi đã hết giờ, ví dụ {«Điểm danh 3/8», «Nội dung»}.
-- Ai gọi: nội bộ (app.session_labels, app.session_fields); không cấp cho người dùng. Đầu vào: dòng buổi, app.session_progress của buổi.
-- Luật «Còn thiếu» (R-GIO-06), chép nguyên từ app.session_labels (migration 747), không đổi luật.
create or replace function app.session_missing_items(p_session app.class_session, p jsonb)
returns text[]
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_missing text[] := '{}';
  -- Q-198: tham số session_done_requires_review tắt thì không đòi nhận xét, BTVN.
  v_need_review boolean := app.get_setting_bool('session_done_requires_review', p_session.branch_id);
begin
  if p is null then
    return v_missing;
  end if;
  -- Điểm danh: còn em giáo viên chưa tích.
  if (p ->> 'attendance_done')::integer < (p ->> 'attendance_total')::integer then
    v_missing := v_missing || format('Điểm danh %s/%s', p ->> 'attendance_done', p ->> 'attendance_total');
  end if;
  -- Nội dung buổi chưa nhập.
  if not (p ->> 'content_done')::boolean then
    v_missing := v_missing || 'Nội dung'::text;
  end if;
  -- Nhận xét (buổi kiểm tra: Điểm) chưa đủ.
  if v_need_review and (p ->> 'review_done')::integer < (p ->> 'review_total')::integer then
    v_missing := v_missing || format('%s %s/%s', case when (p ->> 'is_exam')::boolean then 'Điểm' else 'Nhận xét' end,
                                     p ->> 'review_done', p ->> 'review_total');
  end if;
  -- BTVN buổi trước chưa chấm đủ.
  if v_need_review and (p ->> 'homework_done')::integer < (p ->> 'homework_total')::integer then
    v_missing := v_missing || format('BTVN %s/%s', p ->> 'homework_done', p ->> 'homework_total');
  end if;
  return v_missing;
end;
$$;

-- ---------- app.session_labels: chép từ 747, chỉ thay đoạn «Còn thiếu» bằng app.session_missing_items ----------
create or replace function app.session_labels(p_session app.class_session)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  s app.class_session := p_session;
  v_now timestamptz := now();
  v_start timestamptz := (s.session_date + s.start_time)::timestamp at time zone 'Asia/Ho_Chi_Minh';
  v_end timestamptz := (s.session_date + s.end_time)::timestamp at time zone 'Asia/Ho_Chi_Minh';
  v_deadline timestamptz;
  v_att_due timestamptz;
  v_send_due timestamptz;
  v_late integer;
  p jsonb;
  v_labels jsonb := '[]'::jsonb;
  v_missing text[] := '{}';
  v_slot_teacher uuid;
begin
  if s.status_code not in ('NHAP', 'DA_CHOT', 'DONE') then
    return jsonb_build_object('codes', '[]'::jsonb, 'labels', '[]'::jsonb, 'progress', null);
  end if;

  -- Luật «Dạy thay» (R-LOP-11): giáo viên của buổi khác giáo viên của khung giờ lớp.
  select sl.teacher_id into v_slot_teacher from app.class_slot sl where sl.id = s.slot_id;
  if s.teacher_id is not null and v_slot_teacher is not null and s.teacher_id <> v_slot_teacher then
    v_labels := v_labels || app.session_label('DAY_THAY', 'Dạy thay', 'neutral');
  end if;

  if s.status_code = 'NHAP' then
    -- Luật «Chưa chốt danh sách»: tới giờ học mà buổi vẫn Nháp.
    if v_now >= v_start then
      v_labels := app.session_label('CHUA_CHOT_DS', 'Chưa chốt danh sách', 'danger') || v_labels;
    end if;
    return jsonb_build_object('codes', (select coalesce(jsonb_agg(l -> 'code'), '[]'::jsonb) from jsonb_array_elements(v_labels) l),
                              'labels', v_labels, 'progress', null);
  end if;

  p := app.session_progress(s);

  if s.status_code = 'DA_CHOT' then
    -- Buổi Đã chốt chưa tới giờ: không nhãn nào ngoài Dạy thay.
    if v_now >= v_start then
      v_deadline := v_end + make_interval(hours => app.get_setting_int('teacher_session_complete_hours', s.branch_id)::integer);
      v_att_due := greatest(v_start, coalesce(s.closed_at, v_start))
                   + make_interval(mins => app.get_setting_int('teacher_attendance_due_minutes', s.branch_id)::integer);
      -- Luật «Đang diễn ra»: trong giờ học.
      if v_now < v_end then
        v_labels := v_labels || app.session_label('DANG_DIEN_RA', 'Đang diễn ra', 'info');
      end if;
      -- Luật «Chưa điểm danh» (mục 3): quá hạn điểm danh (tính từ giờ bắt đầu, hoặc từ lúc chốt nếu chốt muộn) mà còn dòng giáo viên chưa tích.
      if v_now > v_att_due and (p ->> 'attendance_done')::integer < (p ->> 'attendance_total')::integer then
        v_labels := v_labels || app.session_label('CHUA_DIEM_DANH', 'Chưa điểm danh', 'danger',
          jsonb_build_object('count_done', (p ->> 'attendance_done')::integer, 'count_total', (p ->> 'attendance_total')::integer));
      end if;
      if v_now >= v_end and s.completion_stamped_at is null then
        -- Luật «Quá hạn» (R-GV-05): quá hạn hoàn tất mà phần việc giáo viên chưa đủ (chưa đóng dấu).
        if v_now > v_deadline then
          v_labels := v_labels || app.session_label('QUA_HAN', 'Quá hạn', 'danger');
        else
          -- Luật «Còn thiếu» (R-GIO-06): hết giờ, chưa quá hạn, liệt kê việc còn thiếu kèm số đếm.
          -- 809: danh sách việc còn thiếu tách sang app.session_missing_items (dùng chung với trường «Tiến độ việc»), không đổi luật.
          v_missing := app.session_missing_items(s, p);
          if cardinality(v_missing) > 0 then
            v_labels := v_labels || app.session_label('CON_THIEU', 'Còn thiếu: ' || array_to_string(v_missing, ', '), 'warning',
              jsonb_build_object('count_done', (p ->> 'review_done')::integer, 'count_total', (p ->> 'review_total')::integer));
          end if;
        end if;
      end if;
    end if;
    -- Luật «Lệch điểm danh» (R-DD-06): buổi chưa Done, hai cột giáo viên và vận hành đều có mà khác nhau.
    if (p ->> 'mismatch')::integer > 0 then
      v_labels := v_labels || app.session_label('LECH_DIEM_DANH', 'Lệch điểm danh', 'warning',
        jsonb_build_object('count_total', (p ->> 'mismatch')::integer));
    end if;
  else
    -- Buổi Done.
    -- Luật «Đúng hạn / Trễ hạn Xh» (R-GV-05): theo dấu đã đóng một lần; buổi Done trước khi có dấu thì không nhãn.
    if s.completion_stamped_at is not null then
      if s.completion_late then
        v_labels := v_labels || app.session_label('TRE_HAN', format('Trễ hạn %sh', trim_scale(round(s.completion_late_hours, 1))), 'danger',
          jsonb_build_object('hours', s.completion_late_hours));
      else
        v_labels := v_labels || app.session_label('DUNG_HAN', 'Đúng hạn', 'success');
      end if;
    end if;
    -- Luật «Thiếu nhận xét» (R-GIO-12): Done hàng loạt khi còn thiếu.
    if s.done_missing_review then
      v_labels := v_labels || app.session_label('THIEU_NHAN_XET', 'Thiếu nhận xét', 'warning');
    end if;
  end if;

  -- Luật «Đã xuất báo cáo lớp» (BA Cổng GV 7.5, anh OK 30/11 01:30): theo cờ MỨC BUỔI app.session_class_report (mig 731), không đếm từng em.
  -- Luật «Chưa xuất báo cáo lớp» (mục 3, B-30-07; tone warning theo canvas GV2 v7, B-30-11): buổi Đã chốt hoặc Done, quá teacher_parent_send_due_hours sau giờ kết thúc mà buổi chưa xuất báo cáo lớp.
  -- Cờ Đã xuất từng em (R-V2-38) chỉ để theo dõi (progress.exported_done/exported_total), không tính hạn.
  v_send_due := v_end + make_interval(hours => app.get_setting_int('teacher_parent_send_due_hours', s.branch_id)::integer);
  p := p || jsonb_build_object('class_report_due_at', v_send_due);
  if (p ->> 'class_report_exported_at') is not null then
    v_labels := v_labels || app.session_label('DA_XUAT_BAO_CAO_LOP', 'Đã xuất báo cáo lớp', 'neutral');
  elsif v_now > v_send_due then
    v_labels := v_labels || app.session_label('CHUA_GUI_PH', 'Chưa xuất báo cáo lớp', 'warning');
  end if;
  -- Luật «BTVN treo» (R-GV-16, R-GV-11): bài Nộp sau chấm ở buổi này chưa cập nhật khi đã qua hạn hoàn tất của buổi thứ
  -- teacher_late_homework_due sau buổi này. Không chặn Done.
  v_late := app.late_homework_overdue(s);
  p := p || jsonb_build_object('late_homework_overdue', v_late);
  if v_late > 0 then
    v_labels := v_labels || app.session_label('BTVN_TREO', format('BTVN treo %s bài', v_late), 'warning', jsonb_build_object('count_total', v_late));
  end if;

  return jsonb_build_object('codes', (select coalesce(jsonb_agg(l -> 'code'), '[]'::jsonb) from jsonb_array_elements(v_labels) l),
                            'labels', v_labels, 'progress', p);
end;
$$;

-- ---------- app.session_deadline_field ----------
-- app.session_deadline_field(buổi): trường «Hạn hoàn tất» của buổi {code, text, tone} hoặc null (buổi Huỷ, Đã thay; buổi Done trước khi có dấu).
-- Ai gọi: nội bộ (app.session_fields, app.teacher_class_overview); không cấp cho người dùng.
-- Mã: QUA_HAN «Quá hạn» · SAP_QUA_HAN «Sắp quá hạn» · CON_HAN «Còn hạn» · DUNG_HAN «Đúng hạn» · TRE_HAN «Trễ hạn Xh».
create or replace function app.session_deadline_field(p_session app.class_session)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  s app.class_session := p_session;
  v_end timestamptz := (s.session_date + s.end_time)::timestamp at time zone 'Asia/Ho_Chi_Minh';
  v_deadline timestamptz;
begin
  -- Buổi Huỷ, Đã thay: không có hạn hoàn tất.
  if s.status_code not in ('NHAP', 'DA_CHOT', 'DONE') then
    return null;
  end if;
  -- Luật «Đúng hạn / Trễ hạn Xh» (R-GV-05): đã đóng dấu thì theo dấu, cùng chữ với nhãn của app.session_labels.
  if s.completion_stamped_at is not null then
    if s.completion_late then
      return app.session_label('TRE_HAN', format('Trễ hạn %sh', trim_scale(round(s.completion_late_hours, 1))), 'danger');
    end if;
    return app.session_label('DUNG_HAN', 'Đúng hạn', 'success');
  end if;
  -- Buổi Done trước khi có dấu: không biết đúng hay trễ hạn, không đoán.
  if s.status_code = 'DONE' then
    return null;
  end if;
  v_deadline := v_end + make_interval(hours => app.get_setting_int('teacher_session_complete_hours', s.branch_id)::integer);
  -- Luật «Quá hạn» (R-GV-05): qua hạn hoàn tất mà chưa đóng dấu. «Trễ hạn» KHÔNG dùng cho buổi chưa xong (F2).
  if now() > v_deadline then
    return app.session_label('QUA_HAN', 'Quá hạn', 'danger');
  end if;
  -- Luật «Sắp quá hạn» (anh Trường 05/12): buổi đã kết thúc, hạn còn dưới teacher_deadline_soon_hours giờ.
  if now() >= v_end
     and v_deadline - now() < make_interval(hours => app.get_setting_int('teacher_deadline_soon_hours', s.branch_id)::integer) then
    return app.session_label('SAP_QUA_HAN', 'Sắp quá hạn', 'warning');
  end if;
  return app.session_label('CON_HAN', 'Còn hạn', 'neutral');
end;
$$;

-- ---------- app.session_fields ----------
-- app.session_fields(buổi, kết quả app.session_labels của buổi): các trường riêng của buổi cho Lịch dạy GV (quyết định anh Trường 08/12).
-- Ai gọi: nội bộ (app.teacher_my_sessions, đã kiểm quyền); không cấp cho người dùng.
-- Kết quả: {work, deadline, class_report, attendance_match: {code, text, tone} | null, substitute: boolean}.
create or replace function app.session_fields(p_session app.class_session, p_lb jsonb)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  s app.class_session := p_session;
  v_now timestamptz := now();
  v_start timestamptz := (s.session_date + s.start_time)::timestamp at time zone 'Asia/Ho_Chi_Minh';
  v_end timestamptz := (s.session_date + s.end_time)::timestamp at time zone 'Asia/Ho_Chi_Minh';
  v_codes jsonb := coalesce(p_lb -> 'codes', '[]'::jsonb);
  v_work jsonb;
  v_report jsonb;
  v_match jsonb;
  v_missing text[];
begin
  if s.status_code not in ('NHAP', 'DA_CHOT', 'DONE') then
    return jsonb_build_object('work', null, 'deadline', null, 'class_report', null, 'attendance_match', null, 'substitute', false);
  end if;

  -- Trường «Tiến độ việc».
  if s.status_code = 'DONE' then
    -- Luật «Thiếu nhận xét» (R-GIO-12): Done hàng loạt khi còn thiếu; còn lại là đủ.
    v_work := case when s.done_missing_review then app.session_label('THIEU_NHAN_XET', 'Thiếu nhận xét', 'warning')
                   else app.session_label('DA_DU', 'Đã đủ', 'success') end;
  elsif v_now < v_start then
    v_work := app.session_label('CHUA_TOI_GIO', 'Chưa tới giờ', 'neutral');
  elsif s.status_code = 'NHAP' then
    -- Luật «Chưa chốt danh sách»: tới giờ học mà buổi vẫn Nháp.
    v_work := app.session_label('CHUA_CHOT_DS', 'Chưa chốt danh sách', 'danger');
  elsif v_now < v_end then
    -- Trong giờ học: «Chưa điểm danh» (quá hạn điểm danh, R-GV mục 3) thắng «Đang diễn ra».
    v_work := case when v_codes ? 'CHUA_DIEM_DANH' then app.session_label('CHUA_DIEM_DANH', 'Chưa điểm danh', 'danger')
                   else app.session_label('DANG_DIEN_RA', 'Đang diễn ra', 'info') end;
  elsif s.completion_stamped_at is not null then
    v_work := app.session_label('DA_DU', 'Đã đủ', 'success');
  else
    -- Luật «Còn thiếu» (R-GIO-06): hết giờ, liệt kê việc còn thiếu (kể cả khi đã quá hạn; hạn nằm ở trường «Hạn hoàn tất»).
    v_missing := app.session_missing_items(s, p_lb -> 'progress');
    v_work := case when cardinality(v_missing) > 0
                   then app.session_label('CON_THIEU', 'Còn thiếu: ' || array_to_string(v_missing, ', '), 'warning')
                   else app.session_label('DA_DU', 'Đã đủ', 'success') end;
  end if;
  -- Luật «BTVN treo» (R-GV-16): buổi đã đủ việc mà còn bài Nộp sau quá hạn cập nhật thì ghi BTVN treo (cùng chữ với nhãn).
  if v_work ->> 'code' = 'DA_DU' and v_codes ? 'BTVN_TREO' then
    select l into v_work from jsonb_array_elements(p_lb -> 'labels') l where l ->> 'code' = 'BTVN_TREO';
  end if;

  -- Trường «Báo cáo lớp» (BA Cổng GV 7.5, R-GV-16): chỉ buổi Đã chốt, Done.
  if s.status_code in ('DA_CHOT', 'DONE') then
    v_report := case when v_codes ? 'DA_XUAT_BAO_CAO_LOP' then app.session_label('DA_XUAT', 'Đã xuất', 'neutral')
                     when v_codes ? 'CHUA_GUI_PH' then app.session_label('CHUA_XUAT', 'Chưa xuất', 'warning')
                     else app.session_label('CHUA_TOI_HAN', 'Chưa tới hạn', 'neutral') end;
  end if;

  -- Trường «Điểm danh khớp vận hành» (R-DD-06): buổi Đã chốt đã tới giờ; Done thì không còn đối chiếu.
  if s.status_code = 'DA_CHOT' and v_now >= v_start then
    v_match := case when v_codes ? 'LECH_DIEM_DANH'
                    then app.session_label('LECH', format('Lệch %s em', (p_lb -> 'progress' ->> 'mismatch')), 'warning')
                    else app.session_label('KHONG_LECH', 'Không lệch', 'neutral') end;
  end if;

  return jsonb_build_object('work', v_work, 'deadline', app.session_deadline_field(s), 'class_report', v_report,
                            'attendance_match', v_match,
                            -- Luật «Dạy thay» (R-LOP-11): cùng điều kiện với nhãn.
                            'substitute', v_codes ? 'DAY_THAY');
end;
$$;
revoke execute on function app.session_missing_items(app.class_session, jsonb), app.session_deadline_field(app.class_session),
  app.session_fields(app.class_session, jsonb) from public, anon, authenticated;

-- ---------- app.teacher_my_sessions: chép từ 788, thêm «fields» mỗi dòng và khung giờ lưới (các đoạn ghi «809») ----------
create or replace function app.teacher_my_sessions(p_mode text default 'NGAY', p_from date default null, p_to date default null,
                                                   p_limit integer default 50, p_offset integer default 0,
                                                   p_labels text[] default null,
                                                   p_class_id uuid default null,
                                                   p_include_cancelled boolean default false)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_limit integer := least(greatest(coalesce(p_limit, 50), 1), 100); -- allow-number: trần phân trang theo quy ước hiệu năng
  v_offset integer := greatest(coalesce(p_offset, 0), 0);
  v_from date := coalesce(p_from, (now() at time zone 'Asia/Ho_Chi_Minh')::date);
  v_to date := coalesce(p_to, coalesce(p_from, (now() at time zone 'Asia/Ho_Chi_Minh')::date));
  v_total bigint;
  v_rows jsonb;
begin
  if app.permission_scope('ATTENDANCE', 'XEM') is null then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền xem buổi dạy.');
  end if;
  if p_mode not in ('NGAY', 'CAN_LAM') then
    perform app.raise_error('HMT_THAM_SO_SAI', 'Chế độ xem buổi không hợp lệ.');
  end if;
  with mine as (
    select s.* from app.class_session s
     where auth.uid() in (s.teacher_id, s.assistant_id)
       -- A-30-14 (BA Cổng GV mục 8): lọc theo lớp. Chỉ thu hẹp trong buổi của chính mình, không mở thêm quyền (R-GV-08).
       and (p_class_id is null or s.class_id = p_class_id)
       and s.status_code <> 'DA_THAY'
       and case p_mode
             -- 760: p_include_cancelled thì thêm buổi Huỷ (có phí, không phí) cho cột «Huỷ» của Kanban GV2-03. Mặc định như cũ.
             when 'NGAY' then s.session_date between v_from and v_to
                          and (s.status_code in ('NHAP', 'DA_CHOT', 'DONE')
                               or (p_include_cancelled and s.status_code in ('HUY_CO_PHI', 'HUY_KHONG_PHI')))
             else s.status_code in ('NHAP', 'DA_CHOT') and app.session_ends_at(s.id) <= now()
           end
       -- B-29-01: lọc theo nhãn (có bất kỳ nhãn nào trong mảng). Chỉ tính nhãn cho mọi dòng khi có lọc.
       and (coalesce(cardinality(p_labels), 0) = 0 or (app.session_labels(s) -> 'codes') ?| p_labels)
  ), page as (
    -- 809: thêm các trường riêng của buổi (app.session_fields), tính từ chính kết quả nhãn nên không gọi app.session_labels lần hai.
    select m.*, x.lb, app.session_fields(m::app.class_session, x.lb) as fl
      from (select * from mine order by session_date, start_time, id limit v_limit offset v_offset) m
      cross join lateral (select app.session_labels(m::app.class_session) as lb) x
  )
  select (select count(*) from mine),
         coalesce(jsonb_agg(jsonb_build_object(
           'session_id', p.id, 'class_id', p.class_id, 'class_code', c.code,
           'subject_name', (select ci.name from app.catalog_item ci where ci.catalog_code = 'SUBJECT' and ci.code = c.subject_code),
           'session_no', p.session_no, 'session_date', p.session_date, 'start_time', p.start_time, 'end_time', p.end_time,
           'type_code', p.type_code, 'status_code', p.status_code,
           'status_name', (select ci.name from app.catalog_item ci where ci.catalog_code = 'SESSION_STATUS' and ci.code = p.status_code),
           'room_name', (select r.name from app.room r where r.id = coalesce(p.room_id, (select sl.room_id from app.class_slot sl where sl.id = p.slot_id))),
           'level_code', c.level_code,
           'level_name', (select ci.name from app.catalog_item ci where ci.catalog_code = 'LEVEL' and ci.code = c.level_code),
           'class_type_code', c.class_type_code,
           'class_type_name', (select ci.name from app.catalog_item ci where ci.catalog_code = 'CLASS_TYPE' and ci.code = c.class_type_code),
           'session_type_name', (select ci.name from app.catalog_item ci where ci.catalog_code = 'SESSION_TYPE' and ci.code = p.type_code),
           -- 788: Giáo viên, Cơ sở, Hình thức học cho cột bảng Lịch dạy.
           'teacher_name', app.staff_display_name(p.teacher_id),
           'branch_id', p.branch_id,
           'branch_name', (select b.name from app.branch b where b.id = p.branch_id),
           'delivery_mode_code', c.delivery_mode_code,
           'delivery_mode_name', (select ci.name from app.catalog_item ci where ci.catalog_code = 'CLASS_DELIVERY' and ci.code = c.delivery_mode_code),
           'my_role', case when p.teacher_id = auth.uid() then 'GIAO_VIEN' else 'TRO_GIANG' end,
           'has_content', app.session_has_content(p.id),
           -- 760: buổi Huỷ không có hạn hoàn tất, không có việc còn thiếu.
           'deadline_at', case when p.status_code in ('HUY_CO_PHI', 'HUY_KHONG_PHI') then null
                               else app.session_ends_at(p.id) + make_interval(hours => app.get_setting_int('teacher_session_complete_hours', p.branch_id)::integer) end,
           'pending_reason', case when p.status_code in ('DONE', 'HUY_CO_PHI', 'HUY_KHONG_PHI') then null else app.session_pending_reason(p.id) end,
           -- B-29-01: nhãn và tiến độ (app.session_labels, cùng hàm với CRM).
           'labels', p.lb -> 'labels', 'progress', p.lb -> 'progress',
           -- 809: Tiến độ việc, Hạn hoàn tất, Báo cáo lớp, Điểm danh khớp vận hành, Dạy thay (cột, lọc, Group By của Lịch dạy).
           'fields', p.fl)
           order by p.session_date, p.start_time, p.id), '[]'::jsonb)
    into v_total, v_rows
    from page p join app.class c on c.id = p.class_id;
  -- 809: khung giờ của lưới Lịch dạy (tham số chung, không theo cơ sở: một giáo viên có thể dạy nhiều cơ sở).
  return jsonb_build_object('total', v_total, 'rows', v_rows,
                            'grid_first_hour', app.get_setting_int('teacher_schedule_grid_first_hour', null),
                            'grid_last_hour', app.get_setting_int('teacher_schedule_grid_last_hour', null));
end;
$$;
revoke execute on function app.teacher_my_sessions(text, date, date, integer, integer, text[], uuid, boolean) from public, anon, authenticated;
grant execute on function app.teacher_my_sessions(text, date, date, integer, integer, text[], uuid, boolean) to authenticated;

-- ---------- app.teacher_class_overview: chép từ 775, chỉ thay «timeliness» bằng «deadline» (F2) ----------
CREATE OR REPLACE FUNCTION app.teacher_class_overview(p_class_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  c app.class;
  v_hours integer;
  v_result jsonb;
begin
  select * into c from app.class where id = p_class_id;
  -- Luật R-GV-08: chỉ lớp được phân công cho người gọi (lớp không tồn tại cũng trả cùng một lỗi, không lộ lớp của người khác).
  if c.id is null or app.permission_scope('CLASS', 'XEM') is null or not app.is_assigned_to_class(c.id) then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền xem lớp này hoặc lớp không tồn tại.');
  end if;
  v_hours := app.get_setting_int('teacher_session_complete_hours', c.branch_id)::integer;
  select jsonb_build_object(
    'class', jsonb_build_object(
      'id', c.id, 'code', c.code, 'total_sessions', c.total_sessions, 'curriculum_ref', c.curriculum_ref,
      -- 766: ngày khai giảng và trạng thái lớp, cùng công thức với danh sách lớp (app.teacher_my_classes).
      'start_date', c.start_date,
      'state', case when c.status_code = 'DA_DONG' then 'DA_KET_THUC'
                    when c.start_date > (now() at time zone 'Asia/Ho_Chi_Minh')::date then 'CHUA_KHAI_GIANG' else 'DANG_HOC' end,
      'grade_name', (select ci.name from app.catalog_item ci where ci.catalog_code = 'GRADE' and ci.code = c.grade_code),
      'branch_name', (select b.name from app.branch b where b.id = c.branch_id),
      'subject_name', (select ci.name from app.catalog_item ci where ci.catalog_code = 'SUBJECT' and ci.code = c.subject_code),
      'class_type_name', (select ci.name from app.catalog_item ci where ci.catalog_code = 'CLASS_TYPE' and ci.code = c.class_type_code),
      'level_name', (select ci.name from app.catalog_item ci where ci.catalog_code = 'LEVEL' and ci.code = c.level_code),
      -- 775: lớp riêng có Cơ bản/Nâng cao (mig 771), để tên lớp cổng GV ghi đủ cấp.
      'private_type_name', (select ci.name from app.catalog_item ci where ci.catalog_code = 'CLASS_TYPE' and ci.code = c.private_type_code)),
    -- Luật R-GV-13: chỉ tên giáo viên, trợ giảng, phòng; không có thông tin phụ huynh.
    'slots', coalesce((select jsonb_agg(jsonb_build_object(
                'weekday', sl.weekday, 'start_time', sl.start_time, 'end_time', sl.end_time,
                'room_name', (select r.name from app.room r where r.id = sl.room_id),
                'teacher_name', app.staff_display_name(sl.teacher_id), 'assistant_name', app.staff_display_name(sl.assistant_id))
                order by sl.weekday, sl.start_time)
                from app.class_slot sl where sl.class_id = c.id and sl.is_active), '[]'::jsonb),
    -- Luật R-GV-13: học sinh chỉ gồm tên, mã, điểm danh, điểm tiêu chí.
    'students', coalesce((select jsonb_agg(jsonb_build_object(
                'student_id', st.id, 'student_code', st.code, 'full_name', st.full_name,
                'attendance_marked', (select count(*) from app.session_attendance sa
                                       where sa.class_id = c.id and sa.student_id = st.id and sa.is_active and sa.teacher_status_code is not null),
                'attendance_present', (select count(*) from app.session_attendance sa
                                        where sa.class_id = c.id and sa.student_id = st.id and sa.is_active and sa.teacher_status_code in ('CO_MAT', 'DI_MUON')),
                -- Luật R-GV-02, R-GV-03, R-GV-04: chỉ điểm Đã đánh giá, tiêu chí đang bật, em có mặt; không làm tròn.
                'avg_score', (select avg(sc.score)::numeric
                                from app.session_review_score sc
                                join app.session_review_criterion rc on rc.id = sc.session_criterion_id
                                join app.session_attendance sa on sa.id = sc.attendance_id
                               where sa.class_id = c.id and sa.student_id = st.id and rc.enabled and sc.state = 'DA_DANH_GIA'
                                 and sa.is_active and sa.teacher_status_code in ('CO_MAT', 'DI_MUON')))
                order by st.full_name, st.id)
                from (select distinct e.student_id from app.enrollment_class ec join app.enrollment e on e.id = ec.enrollment_id
                       where ec.class_id = c.id and ec.end_date is null) x
                join app.student st on st.id = x.student_id), '[]'::jsonb),
    'sessions', coalesce((select jsonb_agg(jsonb_build_object(
                'id', y.id, 'session_no', y.session_no, 'session_date', y.session_date, 'start_time', y.start_time, 'end_time', y.end_time,
                'status_code', y.status_code, 'type_code', y.type_code,
                'type_name', (select ci.name from app.catalog_item ci where ci.catalog_code = 'SESSION_TYPE' and ci.code = y.type_code),
                'deadline_at', y.deadline_at,
                -- 809 (F2): «Hạn hoàn tất» cùng một nguồn với Lịch dạy (app.session_deadline_field): Quá hạn cho buổi chưa xong,
                -- Đúng hạn / Trễ hạn Xh chỉ cho buổi đã đóng dấu. Thay trường cũ «timeliness» (ghi «Trễ hạn» cho cả buổi chưa Done).
                'deadline', (select app.session_deadline_field(s2) from app.class_session s2 where s2.id = y.id),
                'homework_text', (select sc2.homework_text from app.session_content sc2 where sc2.session_id = y.id))
                order by y.session_date desc, y.start_time desc)
                from (select s.*, app.session_ends_at(s.id) + make_interval(hours => v_hours) as deadline_at
                        from app.class_session s where s.class_id = c.id and s.status_code <> 'DA_THAY'
                       order by s.session_date desc, s.start_time desc limit 100) y), '[]'::jsonb)) -- allow-number: tối đa 100 buổi hiện trên màn lớp (như hồ sơ lớp)
    into v_result;
  return v_result;
end;
$function$;
