-- Migration 736 (Code B, 30/11/2026, B-30-05): nhãn «BTVN treo» (BA Cổng Giáo viên bản 1 mục 3, 5; R-GV-16, R-GV-11; anh Trường OK BA 29/11).
-- (1) app.late_homework_overdue(buổi): số bài BTVN trạng thái Nộp sau chấm ở buổi này (homework_result.graded_session_id) mà đã qua hạn cập nhật.
--     Hạn = hạn hoàn tất (giờ kết thúc + teacher_session_complete_hours) của buổi thứ teacher_late_homework_due SAU buổi này, cùng lớp,
--     bỏ buổi Huỷ và Đã thay (như app.previous_session). Lớp chưa có buổi đó thì chưa treo.
--     Chưa tính: em vắng buổi chấm mà có mặt buổi giao (R-GV-11, không có dòng kết quả); chỉ tính dòng Nộp sau thật.
--     Chỉ tính em còn trong lớp (có tên ở một buổi sau buổi chấm); em đã nghỉ hoặc chuyển lớp không giữ nhãn.
-- (2) app.session_labels: thêm mã BTVN_TREO «BTVN treo n bài» (warning, count_total) ở buổi Đã chốt và Done; progress thêm late_homework_overdue.
--     Thân hàm chép từ migration 732; chỉ thêm đoạn «BTVN treo». Chữ ký và quyền giữ nguyên.

-- Nội bộ (chỉ app.session_labels gọi; hàm danh sách đã kiểm quyền). Đọc tham số nên chỉ gọi trong ngữ cảnh nhân viên.
create or replace function app.late_homework_overdue(p_session app.class_session)
returns integer
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_due timestamptz;
begin
  if not exists (select from app.homework_result hr where hr.graded_session_id = p_session.id and hr.status_code = 'NOP_SAU') then
    return 0;
  end if;
  select ((ns.session_date + ns.end_time)::timestamp at time zone 'Asia/Ho_Chi_Minh')
         + make_interval(hours => app.get_setting_int('teacher_session_complete_hours', ns.branch_id)::integer)
    into v_due
    from app.class_session ns
   where ns.class_id = p_session.class_id and ns.status_code in ('NHAP', 'DA_CHOT', 'DONE')
     and (ns.session_date, ns.start_time, ns.id) > (p_session.session_date, p_session.start_time, p_session.id)
   order by ns.session_date, ns.start_time, ns.id
   offset greatest(app.get_setting_int('teacher_late_homework_due', p_session.branch_id)::integer - 1, 0)
   limit 1;
  if v_due is null or now() <= v_due then
    return 0;
  end if;
  -- Luật (RS-30-04): chỉ tính em còn trong lớp, tức có dòng đang hiệu lực ở một buổi sau buổi chấm; em đã nghỉ, chuyển lớp thì không treo mãi.
  return (select count(*)::integer from app.homework_result hr
           where hr.graded_session_id = p_session.id and hr.status_code = 'NOP_SAU'
             and exists (select from app.session_attendance sa join app.class_session x on x.id = sa.session_id
                          where sa.student_id = hr.student_id and sa.is_active and x.class_id = p_session.class_id
                            and (x.session_date, x.start_time, x.id) > (p_session.session_date, p_session.start_time, p_session.id)));
end;
$$;
revoke execute on function app.late_homework_overdue(app.class_session) from public, anon, authenticated;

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
  v_need_review boolean;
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
          -- Q-198: tham số session_done_requires_review tắt thì không đòi nhận xét, BTVN.
          v_need_review := app.get_setting_bool('session_done_requires_review', s.branch_id);
          if (p ->> 'attendance_done')::integer < (p ->> 'attendance_total')::integer then
            v_missing := v_missing || format('Điểm danh %s/%s', p ->> 'attendance_done', p ->> 'attendance_total');
          end if;
          if not (p ->> 'content_done')::boolean then
            v_missing := v_missing || 'Nội dung'::text;
          end if;
          if v_need_review and (p ->> 'review_done')::integer < (p ->> 'review_total')::integer then
            v_missing := v_missing || format('%s %s/%s', case when (p ->> 'is_exam')::boolean then 'Điểm' else 'Nhận xét' end,
                                             p ->> 'review_done', p ->> 'review_total');
          end if;
          if v_need_review and (p ->> 'homework_done')::integer < (p ->> 'homework_total')::integer then
            v_missing := v_missing || format('BTVN %s/%s', p ->> 'homework_done', p ->> 'homework_total');
          end if;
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
  -- Luật «Chưa gửi PH» (mục 3): buổi Đã chốt hoặc Done, quá teacher_parent_send_due_hours sau giờ kết thúc mà buổi chưa xuất báo cáo lớp.
  -- Cờ Đã xuất từng em (R-V2-38) chỉ để theo dõi (progress.exported_done/exported_total), không tính hạn.
  v_send_due := v_end + make_interval(hours => app.get_setting_int('teacher_parent_send_due_hours', s.branch_id)::integer);
  p := p || jsonb_build_object('class_report_due_at', v_send_due);
  if (p ->> 'class_report_exported_at') is not null then
    v_labels := v_labels || app.session_label('DA_XUAT_BAO_CAO_LOP', 'Đã xuất báo cáo lớp', 'neutral');
  elsif v_now > v_send_due then
    v_labels := v_labels || app.session_label('CHUA_GUI_PH', 'Chưa gửi PH', 'danger');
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
