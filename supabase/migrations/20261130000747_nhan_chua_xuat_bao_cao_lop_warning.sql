-- Migration 747 (Code B, 30/11/2026, B-30-11): nhãn «Chưa xuất báo cáo lớp» (mã CHUA_GUI_PH) đổi tone danger → warning theo canvas
-- HMT Cổng Giáo viên v2 bản đăng 30/11 v7 (design/hmt-canvas-gv2/GHI_CHU_CHO_CODE.md mục 1: «Chưa xuất báo cáo lớp» giữ warning,
-- «Đã xuất báo cáo lớp» trung tính, «Đúng hạn» success). Luật (BA, R-GV-16) không chốt màu nên theo canvas.
-- Chỉ đổi TONE: mã, chữ, điều kiện giữ nguyên. Thân app.session_labels chép từ migration 743; chữ ký và quyền giữ nguyên.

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
