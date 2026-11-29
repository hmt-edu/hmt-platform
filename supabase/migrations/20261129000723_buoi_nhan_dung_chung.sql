-- Migration 723 (Code B, 29/11/2026, B-29-01): MỘT hàm tính nhãn buổi dùng chung CRM và cổng Giáo viên (BA Cổng Giáo viên bản 1 mục 2, 3, 11).
-- Nhãn không phải trạng thái: 5 trạng thái buổi giữ nguyên (R-V2-17). Buổi Đã chốt chưa tới giờ KHÔNG có nhãn.
-- Hợp đồng tên trường với giao diện CRM (Code D, D-29-01): mỗi nhãn {code, text, tone, count_done?, count_total?, hours?}; text tiếng Việt dựng sẵn.
-- tone: info | warning | danger | success | neutral (token hệ thống thiết kế).
-- Hạn đọc tham số lúc tính (buổi chưa Done); buổi Done dùng dấu đã đóng (R-GV-05), đổi tham số không tính lại buổi cũ.

-- app.session_label(mã, chữ, tone, thêm): dựng một nhãn (nội bộ).
create or replace function app.session_label(p_code text, p_text text, p_tone text, p_extra jsonb default '{}'::jsonb)
returns jsonb
language sql
immutable
set search_path = ''
as $$
  select jsonb_build_object('code', p_code, 'text', p_text, 'tone', p_tone) || coalesce(p_extra, '{}'::jsonb);
$$;

-- app.session_labels(buổi): nhãn và tiến độ của một buổi (nội bộ; hàm danh sách đã kiểm quyền gọi).
-- Kết quả jsonb {codes: [mã], labels: [nhãn], progress: app.session_progress | null}. Buổi Nháp, Huỷ, Đã thay: progress null (chưa có học sinh).
-- Luật áp dụng (mỗi đoạn một luật, chú thích ngay trên): BA mục 2 (bảng nhãn), mục 3 (SLA), R-GV-05, R-GIO-06, R-GIO-12, R-DD-06, R-V2-38, R-LOP-11.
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

  -- Luật «Đã gửi PH x/y» (R-V2-38): số em có mặt đã xuất phiếu; hiện ở buổi Done, và ở buổi Đã chốt khi đã xuất ít nhất một em.
  if (p ->> 'exported_total')::integer > 0 and (s.status_code = 'DONE' or (p ->> 'exported_done')::integer > 0) then
    v_labels := v_labels || app.session_label('DA_GUI_PH', format('Đã gửi PH %s/%s', p ->> 'exported_done', p ->> 'exported_total'), 'neutral',
      jsonb_build_object('count_done', (p ->> 'exported_done')::integer, 'count_total', (p ->> 'exported_total')::integer));
    -- Luật «Chưa gửi PH» (mục 3): quá teacher_parent_send_due_hours sau giờ kết thúc mà chưa xuất đủ.
    v_send_due := v_end + make_interval(hours => app.get_setting_int('teacher_parent_send_due_hours', s.branch_id)::integer);
    if s.status_code = 'DONE' and v_now > v_send_due and (p ->> 'exported_done')::integer < (p ->> 'exported_total')::integer then
      v_labels := v_labels || app.session_label('CHUA_GUI_PH', 'Chưa gửi PH', 'danger');
    end if;
  end if;

  return jsonb_build_object('codes', (select coalesce(jsonb_agg(l -> 'code'), '[]'::jsonb) from jsonb_array_elements(v_labels) l),
                            'labels', v_labels, 'progress', p);
end;
$$;
revoke execute on function app.session_label(text, text, text, jsonb), app.session_labels(app.class_session) from public, anon, authenticated;
