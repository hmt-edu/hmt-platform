-- Migration 769 (Code B, 01/12/2026, B-30-35): hai ô GV2-07 «Báo cáo của tôi» (canvas GV2 v10, THIET-KE/gv2-30-11) còn thiếu sau mig 768.
-- MỘT hàm đọc MỚI, không sửa hàm báo cáo đang chạy, không thêm cột:
--   app.teacher_report_content_attention(tháng, lớp, môn) → {
--     month,
--     content_stage{on_time, late, missing, pending, late_avg_hours}   khâu «Nội dung buổi» (GV2-07_dung_han, «Trong hạn hoàn tất»)
--     attention{attendance_rate_min, homework_rate_min,
--               classes[{class_id, class_code, attendance_rate, homework_rate, reasons[]}]}   thẻ «Lớp cần chú ý» (GV2-07_lop_hoc)
--   }
-- Khâu «Nội dung buổi»:
--   Giờ xong = lần lưu nội dung đầu tiên (app.session_content.created_at; app.save_session_content tạo dòng này ở lần lưu đầu,
--   các lần sau chỉ tăng version). Hạn = giờ kết thúc + teacher_session_complete_hours (như khâu nhận xét, R-GV-06).
--   Áp dụng như ba khâu của giáo viên ở mig 738: buổi có giờ xong từng việc (attendance_state khác null). Buổi Kiểm tra
--   (app.session_is_exam, nội dung Tuỳ chọn theo GHI_CHU_CHO_CODE mục 7) chỉ tính khi đã có nội dung.
--   Kết quả theo app.teacher_report_stage; late_avg_hours = trung bình số giờ trễ của buổi Trễ hạn, 1 chữ số thập phân.
-- Thẻ «Lớp cần chú ý»:
--   Lớp (trong phạm vi lọc, chỉ buổi Done của tôi) có Chuyên cần TB dưới teacher_class_attention_attendance_min (mặc định 85%)
--   HOẶC Làm BTVN TB dưới teacher_class_attention_homework_min (mặc định 70%). Cách tính tỉ lệ giống hệt app.teacher_report_classes
--   (mig 738) để số trên thẻ khớp bảng Kết quả theo lớp. reasons: CHUYEN_CAN_THAP, BTVN_THAP. Lớp chưa có số liệu (tỉ lệ null) không bị gắn.
--   HAI NGƯỠNG LÀ SỐ MẶC ĐỊNH DO CHAT ĐẶT 00:06 01/12, CHƯA CHỐT VỚI ANH TRƯỜNG; Admin đổi ở QT-09 (Tham số, nhóm SLA giáo viên).
-- Quyền như các hàm báo cáo mig 738 (app.assert_teacher_report_access); chỉ dữ liệu của mình qua app.teacher_report_rows (R-GV-14).
-- R-GV-13: không trả tiền, SĐT, phụ huynh.
-- ---------------------------------------------------------------------------

select set_config('hmt.migration', 'on', false);
insert into app.setting_def (key, name, value_type, unit, min_value, max_value, value, allow_branch_override, module, legacy_ref, description)
values
  ('teacher_class_attention_attendance_min', 'Lớp cần chú ý: Chuyên cần TB dưới', 'NUMERIC', '%', 0, 100, '85', true, 'SLA_GIAO_VIEN', null,
   'Ở Báo cáo của tôi (giáo viên): lớp có Chuyên cần TB trong kỳ lọc dưới mức này thì vào thẻ «Lớp cần chú ý». Số mặc định, chờ chốt.'),
  ('teacher_class_attention_homework_min', 'Lớp cần chú ý: Làm BTVN TB dưới', 'NUMERIC', '%', 0, 100, '70', true, 'SLA_GIAO_VIEN', null,
   'Ở Báo cáo của tôi (giáo viên): lớp có tỉ lệ Làm BTVN trong kỳ lọc dưới mức này thì vào thẻ «Lớp cần chú ý». Số mặc định, chờ chốt.')
on conflict (key) do nothing;
select set_config('hmt.migration', '', false);

create or replace function app.teacher_report_content_attention(p_month date default null, p_class_id uuid default null,
                                                                p_subject_code text default null)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_branch uuid;
begin
  perform app.assert_teacher_report_access();
  v_branch := (select u.branch_id from app.user_account u where u.id = (select auth.uid()));
  return (
    with r as materialized (select * from app.teacher_report_rows(p_month, p_class_id, p_subject_code)),
    ct as (
      select sc.created_at as done_at,
             r.session_end + make_interval(hours => app.get_setting_int('teacher_session_complete_hours', r.branch_id)::integer) as due,
             r.attendance_state is not null and (not app.session_is_exam(s) or sc.session_id is not null) as applies
        from (select r.*, ((r.session_date + r.end_time)::timestamp at time zone 'Asia/Ho_Chi_Minh') as session_end from r) r
        join app.class_session s on s.id = r.session_id
        left join app.session_content sc on sc.session_id = r.session_id
    ),
    cs as (
      select app.teacher_report_stage(ct.applies, ct.done_at, ct.due) as state, ct.done_at, ct.due from ct
    ),
    k as (
      select r.class_id, c.code as class_code, c.branch_id from r join app.class c on c.id = r.class_id group by r.class_id, c.code, c.branch_id
    ),
    att as (
      select r.class_id,
             count(*) filter (where sa.teacher_status_code in ('CO_MAT', 'DI_MUON')) as present,
             count(*) as total
        from r join app.session_attendance sa on sa.session_id = r.session_id
       where sa.is_active and not sa.is_trial and sa.teacher_status_code is not null
       group by r.class_id
    ),
    hw as (
      select r.class_id,
             count(*) filter (where h.status_code in ('DA_CHAM', 'LAM_CHUA_XONG', 'KHONG_LAM')) as required,
             count(*) filter (where h.status_code in ('DA_CHAM', 'LAM_CHUA_XONG')) as done
        from r join app.homework_result h on h.session_id = r.session_id
        join app.session_attendance sa on sa.session_id = h.session_id and sa.student_id = h.student_id and sa.is_active
       group by r.class_id
    ),
    rates as (
      select k.class_id, k.class_code,
             round(100.0 * a.present / nullif(a.total, 0), 1) as attendance_rate, -- allow-number: phần trăm, như mig 738
             round(100.0 * h.done / nullif(h.required, 0), 1) as homework_rate, -- allow-number: phần trăm, như mig 738
             app.get_setting_numeric('teacher_class_attention_attendance_min', k.branch_id) as att_min,
             app.get_setting_numeric('teacher_class_attention_homework_min', k.branch_id) as hw_min
        from k
        left join att a on a.class_id = k.class_id
        left join hw h on h.class_id = k.class_id
    ),
    flagged as (
      select x.*, array_remove(array[case when x.attendance_rate < x.att_min then 'CHUYEN_CAN_THAP' end,
                                     case when x.homework_rate < x.hw_min then 'BTVN_THAP' end], null) as reasons
        from rates x
    )
    select jsonb_build_object(
      'month', date_trunc('month', coalesce(p_month, (now() at time zone 'Asia/Ho_Chi_Minh')::date))::date,
      'content_stage', (select app.teacher_report_stage_counts(array_agg(cs.state))
                               || jsonb_build_object('late_avg_hours',
                                    round((avg(extract(epoch from cs.done_at - cs.due) / 3600) filter (where cs.state = 'TRE_HAN'))::numeric, 1)) -- allow-number: giờ, 1 chữ số
                          from cs),
      'attention', jsonb_build_object(
        'attendance_rate_min', app.get_setting_numeric('teacher_class_attention_attendance_min', v_branch),
        'homework_rate_min', app.get_setting_numeric('teacher_class_attention_homework_min', v_branch),
        'classes', coalesce((select jsonb_agg(jsonb_build_object('class_id', f.class_id, 'class_code', f.class_code,
                                                                 'attendance_rate', f.attendance_rate, 'homework_rate', f.homework_rate,
                                                                 'reasons', to_jsonb(f.reasons))
                                              order by f.class_code, f.class_id)
                               from flagged f where cardinality(f.reasons) > 0), '[]'::jsonb))));
end;
$$;

revoke execute on function app.teacher_report_content_attention(date, uuid, text) from public, anon, authenticated;
grant execute on function app.teacher_report_content_attention(date, uuid, text) to authenticated;
comment on function app.teacher_report_content_attention(date, uuid, text) is
  'GV2-07: khâu «Nội dung buổi» (đúng hạn, trễ, chưa xong, chưa tới hạn, trễ TB) và thẻ «Lớp cần chú ý» (ngưỡng QT-09, số mặc định chưa chốt). Chỉ buổi Done của tôi.';
