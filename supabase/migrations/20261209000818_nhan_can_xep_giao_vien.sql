-- Migration 818 (KHO 4.3, Chat giao 08/12/2026): hiện nhãn vận hành class_session.staff_note (mig 808) và tự hết nhãn khi gán người dạy.
-- (1) app.session_labels: thêm nhãn «Cần xếp …» (mã CAN_XEP_GV, tone warning) khi buổi còn sống có staff_note. Hàm dùng chung nên nhãn hiện ở
--     danh sách buổi CRM (cả lối từ tab Buổi học của lớp), bản ghi buổi, và lọc được qua bộ lọc nhãn (filters.labels). Giữ nguyên bản mig 809,
--     chỉ thêm một đoạn luật.
-- (2) Trigger trước khi đổi giáo viên, trợ giảng của buổi có staff_note: tính lại nhãn theo vai còn thiếu (gán đủ thì xoá nhãn). Mọi đường gán
--     người (đổi người dạy, dạy thay, sửa tay) đều qua bảng nên không phải sửa từng hàm.
-- Không thêm bảng, không thêm chỉ mục (staff_note chỉ đọc theo từng buổi đã lọc sẵn; lọc nhãn đi qua app.session_labels như các nhãn khác).

-- app.refresh_staff_note(): trigger BEFORE UPDATE OF teacher_id, assistant_id. Nhãn ghi vai cần xếp («giáo viên», «trợ giảng»), xem
-- app.staff_drop_note (mig 808); vai nào đã có người thì bỏ khỏi nhãn, hết vai thì nhãn về NULL.
create or replace function app.refresh_staff_note()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  new.staff_note := app.staff_drop_note(old.staff_note like '%giáo viên%' and new.teacher_id is null,
                                        old.staff_note like '%trợ giảng%' and new.assistant_id is null);
  return new;
end;
$$;

revoke all on function app.refresh_staff_note() from public, anon, authenticated;

create trigger class_session_refresh_staff_note
  before update of teacher_id, assistant_id on app.class_session
  for each row
  when (old.staff_note is not null
        and (new.teacher_id is distinct from old.teacher_id or new.assistant_id is distinct from old.assistant_id))
  execute function app.refresh_staff_note();

-- (1) app.session_labels: bản mig 809 + luật «Cần xếp giáo viên».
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

  -- Luật «Cần xếp giáo viên» (R-LOP-08, mig 808; KHO 4.3): buổi thêm cuối lịch khi trung tâm huỷ bị bỏ người dạy vì trùng giờ thì còn
  -- nhãn vận hành staff_note tới khi vận hành gán đủ người. Hiện ở mọi trạng thái còn sống, lọc được theo mã CAN_XEP_GV.
  if s.staff_note is not null then
    v_labels := v_labels || app.session_label('CAN_XEP_GV', s.staff_note, 'warning');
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
