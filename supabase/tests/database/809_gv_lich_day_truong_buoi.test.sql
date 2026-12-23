-- Migration 809 (KHO 2.3, quyết định anh Trường 08/12/2026): các trường riêng của buổi cho Lịch dạy GV (Tiến độ việc, Hạn hoàn tất,
-- Báo cáo lớp, Điểm danh khớp vận hành, Dạy thay), tham số khung giờ lưới, «Sắp quá hạn». Dữ liệu giả: dòng buổi dựng tay bằng
-- jsonb_populate_record (không ghi bảng), giờ đặt lệch so với bây giờ để thử từng luật mà không chờ đồng hồ.
begin;
create extension if not exists pgtap with schema extensions;
select no_plan();

-- Một buổi giả ở cơ sở CS1: bắt đầu/kết thúc lệch so với bây giờ (giờ Việt Nam), kèm các cột ghi đè.
-- Khung vắt qua nửa đêm (buổi chỉ có một ngày): cắt lấy MỘT phần để «bây giờ» (n) vẫn đúng chỗ so với khung (bài chạy gần nửa đêm, 09/12):
-- khung còn ở tương lai hoặc bây giờ nằm trong phần trước nửa đêm thì lấy phần trước (giữ đúng giờ bắt đầu, kết thúc 23:59:59);
-- còn lại (khung đã qua, hoặc bây giờ đã qua nửa đêm) thì lấy phần sau (00:00 đến giờ kết thúc, giữ đúng giờ kết thúc để tính hạn).
create function pg_temp.ses(p_start interval, p_end interval, p_over jsonb default '{}') returns app.class_session
language sql stable as $$
  with w as (select (now() + p_start) at time zone 'Asia/Ho_Chi_Minh' as a, (now() + p_end) at time zone 'Asia/Ho_Chi_Minh' as b,
                    now() at time zone 'Asia/Ho_Chi_Minh' as n)
  select jsonb_populate_record(null::app.class_session,
    jsonb_build_object('id', gen_random_uuid(), 'branch_id', (select id from app.branch where code = 'CS1'), 'status_code', 'DA_CHOT',
                       'session_date', case when a::date = b::date or n < a or n::date = a::date then a::date else b::date end,
                       'start_time', case when a::date = b::date or n < a or n::date = a::date then to_char(a, 'HH24:MI:SS') else '00:00:00' end,
                       'end_time', case when a::date = b::date then to_char(b, 'HH24:MI:SS')
                                        when n < a or n::date = a::date then '23:59:59' else to_char(b, 'HH24:MI:SS') end,
                       'done_missing_review', false) || p_over)
  from w $$;
-- Kết quả nhãn giả (đầu vào thứ hai của app.session_fields).
create function pg_temp.lb(p_codes text[], p_progress jsonb default null) returns jsonb language sql immutable as $$
  select jsonb_build_object('codes', to_jsonb(p_codes),
    'labels', coalesce((select jsonb_agg(jsonb_build_object('code', c, 'text', case c when 'BTVN_TREO' then 'BTVN treo 2 bài' else c end, 'tone', 'warning'))
                          from unnest(p_codes) c), '[]'::jsonb),
    'progress', p_progress) $$;
create function pg_temp.f(p_s app.class_session, p_lb jsonb, p_field text) returns text language sql stable as $$
  select app.session_fields(p_s, p_lb) -> p_field ->> 'code' $$;
create function pg_temp.dl(p_s app.class_session) returns text language sql stable as $$
  select app.session_deadline_field(p_s) ->> 'code' $$;
-- Tiến độ đủ việc / thiếu việc (dạng app.session_progress).
create function pg_temp.full_p() returns jsonb language sql immutable as $$
  select '{"attendance_done": 5, "attendance_total": 5, "content_done": true, "review_done": 5, "review_total": 5,
           "homework_done": 0, "homework_total": 0, "is_exam": false, "mismatch": 0}'::jsonb $$;
create function pg_temp.short_p() returns jsonb language sql immutable as $$
  select '{"attendance_done": 3, "attendance_total": 5, "content_done": false, "review_done": 1, "review_total": 5,
           "homework_done": 0, "homework_total": 0, "is_exam": false, "mismatch": 2}'::jsonb $$;
select set_config('hmt.migration', 'on', true);
update app.setting_def set value = 'true' where key = 'session_done_requires_review';
select set_config('hmt.migration', '', true);

-- ---------- Tham số mới ----------
select is((select string_agg(key || '=' || value || '|' || module, ',' order by key) from app.setting_def
            where key in ('teacher_schedule_grid_first_hour', 'teacher_schedule_grid_last_hour', 'teacher_deadline_soon_hours')),
  'teacher_deadline_soon_hours=24|SLA_GIAO_VIEN,teacher_schedule_grid_first_hour=7|CONG_GIAO_VIEN,teacher_schedule_grid_last_hour=22|CONG_GIAO_VIEN',
  'Ba tham số mới: lưới Lịch dạy 7–22 giờ, «Sắp quá hạn» dưới 24 giờ (Cài đặt, không viết cứng)');

-- ---------- Trường «Hạn hoàn tất» ----------
select is(pg_temp.dl(pg_temp.ses('-30 hours', '-28 hours')), 'QUA_HAN', 'Hạn hoàn tất: qua hạn mà chưa đóng dấu là «Quá hạn» (R-GV-05)');
select is(pg_temp.dl(pg_temp.ses('-30 hours', '-28 hours', '{"status_code": "NHAP"}')), 'QUA_HAN', 'Hạn hoàn tất: buổi Nháp qua hạn cũng «Quá hạn»');
select is(pg_temp.dl(pg_temp.ses('-3 hours', '-90 minutes')), 'SAP_QUA_HAN', 'Hạn hoàn tất: đã kết thúc, hạn còn dưới 24 giờ là «Sắp quá hạn»');
select is(pg_temp.dl(pg_temp.ses('2 hours', '3 hours')), 'CON_HAN', 'Hạn hoàn tất: buổi chưa kết thúc KHÔNG là «Sắp quá hạn» dù hạn dưới 24 giờ');
select is(pg_temp.dl(pg_temp.ses('-30 hours', '-28 hours', '{"completion_stamped_at": "2026-01-01T00:00:00Z", "completion_late": false}')),
  'DUNG_HAN', 'Hạn hoàn tất: đã đóng dấu kịp hạn là «Đúng hạn» dù giờ đã qua hạn');
select is(app.session_deadline_field(pg_temp.ses('-30 hours', '-28 hours',
            '{"status_code": "DONE", "completion_stamped_at": "2026-01-01T00:00:00Z", "completion_late": true, "completion_late_hours": 5.25}')) ->> 'text',
  'Trễ hạn 5.3h', 'Hạn hoàn tất: đóng dấu trễ ghi «Trễ hạn Xh» như nhãn cũ');
select is(app.session_deadline_field(pg_temp.ses('-30 hours', '-28 hours', '{"status_code": "DONE"}')), null,
  'Chặn đoán: buổi Done chưa có dấu thì không có Hạn hoàn tất');
select is(app.session_deadline_field(pg_temp.ses('-30 hours', '-28 hours', '{"status_code": "HUY_KHONG_PHI"}')), null,
  'Chặn: buổi Huỷ không có Hạn hoàn tất');
select is(pg_temp.dl(pg_temp.ses('-30 hours', '-28 hours')) = 'TRE_HAN', false, 'F2: buổi chưa xong không bao giờ ghi «Trễ hạn»');

-- ---------- Trường «Tiến độ việc» ----------
select is(pg_temp.f(pg_temp.ses('2 hours', '3 hours'), pg_temp.lb('{}'), 'work'), 'CHUA_TOI_GIO', 'Tiến độ việc: chưa tới giờ');
select is(pg_temp.f(pg_temp.ses('-1 hours', '1 hours', '{"status_code": "NHAP"}'), pg_temp.lb('{}'), 'work'), 'CHUA_CHOT_DS',
  'Tiến độ việc: tới giờ mà vẫn Nháp là «Chưa chốt danh sách»');
select is(pg_temp.f(pg_temp.ses('-1 hours', '1 hours'), pg_temp.lb('{}'), 'work'), 'DANG_DIEN_RA', 'Tiến độ việc: trong giờ học là «Đang diễn ra»');
select is(pg_temp.f(pg_temp.ses('-1 hours', '1 hours'), pg_temp.lb('{CHUA_DIEM_DANH}'), 'work'), 'CHUA_DIEM_DANH',
  'Tiến độ việc: quá hạn điểm danh thắng «Đang diễn ra»');
select is(app.session_fields(pg_temp.ses('-3 hours', '-2 hours'), pg_temp.lb('{}', pg_temp.short_p())) -> 'work' ->> 'text',
  'Còn thiếu: Điểm danh 3/5, Nội dung, Nhận xét 1/5', 'Tiến độ việc: hết giờ còn thiếu liệt kê việc (R-GIO-06)');
select is(app.session_fields(pg_temp.ses('-30 hours', '-28 hours'), pg_temp.lb('{QUA_HAN}', pg_temp.short_p())) -> 'work' ->> 'code',
  'CON_THIEU', 'Tiến độ việc: buổi quá hạn vẫn nêu việc còn thiếu (hạn nằm ở trường riêng)');
select is(pg_temp.f(pg_temp.ses('-3 hours', '-2 hours'), pg_temp.lb('{}', pg_temp.full_p()), 'work'), 'DA_DU', 'Tiến độ việc: đủ việc là «Đã đủ»');
select is(pg_temp.f(pg_temp.ses('-30 hours', '-28 hours', '{"status_code": "DONE", "done_missing_review": true}'), pg_temp.lb('{}'), 'work'),
  'THIEU_NHAN_XET', 'Tiến độ việc: Done hàng loạt khi còn thiếu là «Thiếu nhận xét» (R-GIO-12)');
select is(app.session_fields(pg_temp.ses('-30 hours', '-28 hours', '{"status_code": "DONE"}'), pg_temp.lb('{BTVN_TREO}')) -> 'work' ->> 'text',
  'BTVN treo 2 bài', 'Tiến độ việc: buổi đủ việc mà còn BTVN treo ghi BTVN treo (R-GV-16)');
select is(app.session_fields(pg_temp.ses('-30 hours', '-28 hours', '{"status_code": "HUY_CO_PHI"}'), pg_temp.lb('{}')),
  '{"work": null, "deadline": null, "class_report": null, "attendance_match": null, "substitute": false}'::jsonb,
  'Chặn: buổi Huỷ không có trường nào');

-- ---------- Báo cáo lớp, Điểm danh khớp vận hành, Dạy thay ----------
select is(pg_temp.f(pg_temp.ses('-30 hours', '-28 hours'), pg_temp.lb('{CHUA_GUI_PH}'), 'class_report'), 'CHUA_XUAT', 'Báo cáo lớp: quá hạn chưa xuất');
select is(pg_temp.f(pg_temp.ses('-30 hours', '-28 hours'), pg_temp.lb('{DA_XUAT_BAO_CAO_LOP}'), 'class_report'), 'DA_XUAT', 'Báo cáo lớp: đã xuất');
select is(pg_temp.f(pg_temp.ses('-3 hours', '-2 hours'), pg_temp.lb('{}'), 'class_report'), 'CHUA_TOI_HAN', 'Báo cáo lớp: chưa tới hạn');
select is(pg_temp.f(pg_temp.ses('-3 hours', '-2 hours', '{"status_code": "NHAP"}'), pg_temp.lb('{}'), 'class_report'), null,
  'Chặn: buổi Nháp không có Báo cáo lớp');
select is(app.session_fields(pg_temp.ses('-3 hours', '-2 hours'), pg_temp.lb('{LECH_DIEM_DANH}', pg_temp.short_p())) -> 'attendance_match' ->> 'text',
  'Lệch 2 em', 'Điểm danh khớp vận hành: lệch ghi số em (R-DD-06)');
select is(pg_temp.f(pg_temp.ses('-3 hours', '-2 hours'), pg_temp.lb('{}'), 'attendance_match'), 'KHONG_LECH', 'Điểm danh khớp vận hành: không lệch');
select is(pg_temp.f(pg_temp.ses('2 hours', '3 hours'), pg_temp.lb('{}'), 'attendance_match'), null, 'Chặn: buổi chưa tới giờ chưa đối chiếu điểm danh');
select is((app.session_fields(pg_temp.ses('2 hours', '3 hours'), pg_temp.lb('{DAY_THAY}')) ->> 'substitute')::boolean, true, 'Dạy thay: có (R-LOP-11)');
select is((app.session_fields(pg_temp.ses('2 hours', '3 hours'), pg_temp.lb('{}')) ->> 'substitute')::boolean, false, 'Dạy thay: không');

-- ---------- Còn thiếu: tách hàm không đổi luật (Q-198) ----------
select is(app.session_missing_items(pg_temp.ses('-3 hours', '-2 hours'), pg_temp.short_p()), array['Điểm danh 3/5', 'Nội dung', 'Nhận xét 1/5'],
  'Còn thiếu: đủ ba việc khi tham số đòi nhận xét bật');
select set_config('hmt.migration', 'on', true);
update app.setting_def set value = 'false' where key = 'session_done_requires_review';
select set_config('hmt.migration', '', true);
select is(app.session_missing_items(pg_temp.ses('-3 hours', '-2 hours'), pg_temp.short_p()), array['Điểm danh 3/5', 'Nội dung'],
  'Còn thiếu: tham số tắt thì không đòi nhận xét (Q-198)');

-- ---------- Quyền: hàm nội bộ không cấp cho người dùng ----------
select ok(not has_function_privilege('authenticated', 'app.session_fields(app.class_session, jsonb)', 'execute'),
  'Chặn: người dùng không gọi thẳng app.session_fields');
select ok(not has_function_privilege('authenticated', 'app.session_deadline_field(app.class_session)', 'execute'),
  'Chặn: người dùng không gọi thẳng app.session_deadline_field');
select ok(not has_function_privilege('authenticated', 'app.session_missing_items(app.class_session, jsonb)', 'execute'),
  'Chặn: người dùng không gọi thẳng app.session_missing_items');

select * from finish();
rollback;
