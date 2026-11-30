-- Migration 732 (Code B, 30/11/2026, B-30-02, anh Trường OK 01:30): nhãn và tiến độ gửi phụ huynh theo cờ MỨC BUỔI «Đã xuất báo cáo lớp»
-- (app.session_class_report, migration 731 của Code C, C-30-05), thay nhãn «Đã gửi PH x/y» đếm từng em (migration 723).
-- (1) app.session_progress: thêm class_report_exported_at (null = chưa xuất), class_report_exported_by_name. Giữ exported_done/exported_total (cờ từng em, R-V2-38) để theo dõi; không tính hạn.
-- (2) app.session_labels: progress trả thêm class_report_due_at (giờ kết thúc + teacher_parent_send_due_hours); BỎ mã DA_GUI_PH; thêm DA_XUAT_BAO_CAO_LOP «Đã xuất báo cáo lớp» (neutral) khi buổi đã xuất;
--     CHUA_GUI_PH «Chưa gửi PH» (danger) khi buổi Đã chốt hoặc Done quá hạn gửi mà chưa xuất (trước chỉ buổi Done).
-- Thân hàm chép từ migration 722, 723; chỉ đổi các đoạn ghi ở trên. Chữ ký và quyền giữ nguyên.

create or replace function app.session_progress(p_session app.class_session)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_exam boolean := app.session_is_exam(p_session);
  v_att_total integer;
  v_att_done integer;
  v_present integer;
  v_reviewed integer;
  v_exported integer;
  v_mismatch integer;
  v_hw jsonb;
  v_report app.session_class_report;
begin
  select count(*),
         count(*) filter (where a.teacher_status_code is not null),
         count(*) filter (where a.present),
         count(*) filter (where a.present and a.reviewed),
         count(*) filter (where a.present and a.exported),
         count(*) filter (where a.teacher_status_code is not null and a.ops_status_code is not null
                            and a.ops_status_code <> a.teacher_status_code)
    into v_att_total, v_att_done, v_present, v_reviewed, v_exported, v_mismatch
    from (
      select sa.teacher_status_code, sa.ops_status_code,
             sa.teacher_status_code in ('CO_MAT', 'DI_MUON') as present,
             -- Luật R-V2-20: buổi kiểm tra đủ khi em đã được chấm điểm.
             -- Luật R-V2-19, R-GV-04: buổi thường đủ khi có tiêu chí đang bật và không còn ô Chưa đánh giá.
             case when v_exam then exists (select from app.exam_score es where es.attendance_id = sa.id and es.graded)
                  else exists (select from app.session_review_criterion rc where rc.session_id = sa.session_id and rc.enabled)
                       and not exists (select from app.session_review_criterion rc
                                        where rc.session_id = sa.session_id and rc.enabled
                                          and not exists (select from app.session_review_score sc
                                                           where sc.attendance_id = sa.id and sc.session_criterion_id = rc.id
                                                             and sc.state <> 'CHUA_DANH_GIA')) end as reviewed,
             -- Luật R-V2-38: một cờ Đã xuất cho mỗi em mỗi buổi.
             coalesce((select r.exported from app.session_student_review r where r.attendance_id = sa.id), false) as exported
        from app.session_attendance sa
       where sa.session_id = p_session.id and sa.is_active
    ) a;
  -- Luật R-GV-10, R-GV-11, R-V2-35: chấm BTVN buổi trước chỉ khi buổi trước có giao.
  v_hw := app.homework_progress(p_session.id);
  -- Luật «Báo cáo lớp» (BA Cổng GV 7.5, C-30-05): cờ mức buổi. Hạn gửi tính ở session_labels: hàm này còn được trigger ghi giờ gọi
  -- dưới vai không đọc được tham số.
  select * into v_report from app.session_class_report r where r.session_id = p_session.id;
  return jsonb_build_object(
    'attendance_done', v_att_done, 'attendance_total', v_att_total,
    'content_done', v_exam or app.session_has_content(p_session.id),
    'review_done', v_reviewed, 'review_total', v_present, 'is_exam', v_exam,
    'homework_state', v_hw ->> 'state',
    'homework_done', case when v_hw ->> 'state' = 'CAN_CHAM' then (v_hw ->> 'done')::integer else 0 end,
    'homework_total', case when v_hw ->> 'state' = 'CAN_CHAM' then (v_hw ->> 'present')::integer else 0 end,
    'exported_done', v_exported, 'exported_total', v_present,
    'class_report_exported_at', v_report.last_exported_at,
    'class_report_exported_by_name', case when v_report.id is not null then app.staff_display_name(v_report.last_exported_by) end,
    'mismatch', v_mismatch);
end;
$$;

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

  return jsonb_build_object('codes', (select coalesce(jsonb_agg(l -> 'code'), '[]'::jsonb) from jsonb_array_elements(v_labels) l),
                            'labels', v_labels, 'progress', p);
end;
$$;
