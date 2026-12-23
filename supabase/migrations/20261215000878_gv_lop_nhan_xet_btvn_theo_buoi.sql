-- Màn Lớp chi tiết (cổng Giáo viên), hai tab «Nhận xét» và «BTVN» lập bảng THEO BUỔI (thẻ C-1512-HAM-BUOI, Chat giao 15/12/2026).
-- Làm gì: hai hàm đọc mới, không đổi bảng, không đổi hàm cũ (dùng lại app.teacher_class_scope_sessions, app.session_progress,
--   app.session_review_facts, app.session_student_facts, app.teacher_class_student_stats của mig 745, 732, 830 để một công thức một nơi).
--   1. app.teacher_class_review_by_session(lớp, giới hạn, vị trí đầu, từ ngày, đến ngày): mỗi buổi «đã nhận xét x / y» và điểm trung bình ba nhóm
--      Thái độ / Kiến thức / Kỹ năng; cùng ba số cả lớp: điểm trung bình lớp, «buổi đã nhận xét đủ x / y», số học sinh có điểm giảm.
--   2. app.teacher_class_homework_by_session(lớp, giới hạn, vị trí đầu, từ ngày, đến ngày): mỗi buổi nội dung BTVN, «đã nộp x / y», điểm trung bình,
--      trạng thái (Chờ buổi sau, Chưa chấm xong, Đã chấm, Không giao, Chưa chọn); cùng ba số: tỉ lệ BTVN hoàn thành, điểm BTVN trung bình, số buổi chưa chấm xong.
-- Luật: R-GV-12 «Không làm» là trạng thái riêng, KHÔNG phải điểm 0 và KHÔNG tính là đã nộp hay đã chấm điểm: không lọt vào điểm trung bình,
--   nhưng vẫn là một em đã được giáo viên đánh trạng thái (đủ để buổi hết «Chưa chấm xong»). BTVN thang 10 (mig 875): điểm lấy nguyên từ bài đã chấm.
--   R-V2-35: BTVN tuỳ giáo viên, buổi chọn Không giao thì trạng thái «Không giao», không đòi chấm; buổi chưa chọn (chưa ghi nội dung) là «Chưa chọn», không phải Không giao. R-V2-19, R-GV-04: nhận xét đủ khi mọi tiêu chí đang bật
--   đã đánh giá (đếm bằng app.session_progress). R-V2-20: buổi Kiểm tra đếm theo bài đã chấm, không có điểm ba nhóm.
-- Phân trang ở máy chủ (list_page_size_default, list_page_size_max), mới nhất trước; ba số cả lớp tính trên MỌI buổi trong phạm vi, không theo trang.
-- Chỉ mục: không thêm. Đọc theo class_session(class_id) và khoá ngoại session_id của session_attendance, session_review_*, homework_result,
--   session_content đã có chỉ mục (mig 745, 830). Quyền: như app.teacher_class_score_series (app.assert_teacher_class_access).
select set_config('hmt.migration', 'on', false);

create or replace function app.teacher_class_review_by_session(p_class_id uuid, p_limit integer default null, p_offset integer default 0,
                                                               p_from date default null, p_to date default null)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_limit integer;
  v_offset integer := greatest(coalesce(p_offset, 0), 0);
  v_ids uuid[];
  v_declining integer;
begin
  perform app.assert_teacher_class_access(p_class_id);
  v_limit := least(greatest(coalesce(p_limit, app.get_setting_int('list_page_size_default')), 1), app.get_setting_int('list_page_size_max'));
  v_ids := app.teacher_class_scope_sessions(p_class_id, p_from, p_to);
  -- Số học sinh có điểm giảm: em mang chú ý NHAN_XET_GIAM của app.teacher_class_student_stats (cùng dấu «Học sinh cần chú ý» ở tab Học sinh,
  -- một công thức một nơi).
  select count(*) into v_declining
    from jsonb_array_elements(app.teacher_class_student_stats(p_class_id, p_from, p_to) -> 'rows') r
   where exists (select from jsonb_array_elements(r -> 'attention') a where a ->> 'code' = 'NHAN_XET_GIAM');
  return (
    with scope as (
      select s.id, s.session_no, s.session_date, s.start_time, s.type_code, app.session_progress(s) as p
        from app.class_session s where s.id = any (v_ids)
    ), g as (
      select v.session_id, v.group_code, round(avg(v.score), 2) as v -- allow-number: làm tròn điểm
        from app.session_review_facts(v_ids) v group by v.session_id, v.group_code
    ), page as (
      select * from scope order by session_date desc, start_time desc, id limit v_limit offset v_offset
    )
    select jsonb_build_object(
      'summary', jsonb_build_object(
        'review_avg', (select round(avg(v.score), 2) from app.session_review_facts(v_ids) v), -- allow-number: làm tròn điểm
        -- «Buổi đã nhận xét đủ x / y»: y là buổi có em có mặt cần nhận xét.
        'sessions_reviewed', (select count(*) from scope where (p ->> 'review_total')::integer > 0
                                                          and (p ->> 'review_done')::integer = (p ->> 'review_total')::integer),
        'sessions_total', (select count(*) from scope where (p ->> 'review_total')::integer > 0),
        'students_declining', v_declining),
      'total', (select count(*) from scope),
      'rows', coalesce((select jsonb_agg(jsonb_build_object(
                  'session_id', pg.id, 'session_no', pg.session_no, 'session_date', pg.session_date, 'type_code', pg.type_code,
                  'is_exam', (pg.p ->> 'is_exam')::boolean,
                  'reviewed', (pg.p ->> 'review_done')::integer, 'total', (pg.p ->> 'review_total')::integer,
                  'THAI_DO', (select g.v from g where g.session_id = pg.id and g.group_code = 'THAI_DO'),
                  'TIEP_THU', (select g.v from g where g.session_id = pg.id and g.group_code = 'TIEP_THU'),
                  'VAN_DUNG', (select g.v from g where g.session_id = pg.id and g.group_code = 'VAN_DUNG'))
                  order by pg.session_date desc, pg.start_time desc, pg.id) from page pg), '[]'::jsonb))
  );
end;
$$;
comment on function app.teacher_class_review_by_session(uuid, integer, integer, date, date) is
  'Tab Nhận xét của Lớp chi tiết (cổng GV): theo buổi «đã nhận xét x / y» và điểm trung bình ba nhóm; summary cả lớp (điểm TB, buổi đủ x / y, số em giảm). Mới nhất trước, phân trang.';

create or replace function app.teacher_class_homework_by_session(p_class_id uuid, p_limit integer default null, p_offset integer default 0,
                                                                 p_from date default null, p_to date default null)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_limit integer;
  v_offset integer := greatest(coalesce(p_offset, 0), 0);
  v_ids uuid[];
  v_today date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
begin
  perform app.assert_teacher_class_access(p_class_id);
  v_limit := least(greatest(coalesce(p_limit, app.get_setting_int('list_page_size_default')), 1), app.get_setting_int('list_page_size_max'));
  v_ids := app.teacher_class_scope_sessions(p_class_id, p_from, p_to);
  return (
    with f as materialized (select * from app.session_student_facts(v_ids)),
    per as (
      -- Mỗi buổi (buổi GIAO bài; kết quả chấm lưu theo buổi giao, mig 121): em có mặt cần chấm, em đã có trạng thái, em đã nộp, điểm.
      select f.session_id,
             count(*) filter (where f.present) as required,
             count(*) filter (where f.homework_status is not null) as stated,
             count(*) filter (where f.homework_status in ('DA_CHAM', 'LAM_CHUA_XONG')) as submitted,
             -- R-GV-12: «Không làm» (và Nộp sau, Không áp dụng) không có điểm, không vào trung bình.
             round(avg(f.homework_score) filter (where f.homework_status in ('DA_CHAM', 'LAM_CHUA_XONG')), 2) as avg_score -- allow-number: làm tròn điểm
        from f group by f.session_id
    ), scope as (
      select s.id, s.session_no, s.session_date, s.start_time, s.type_code,
             c.homework_mode, c.homework_text,
             coalesce(per.required, 0) as required, coalesce(per.stated, 0) as stated,
             coalesce(per.submitted, 0) as submitted, per.avg_score,
             -- Buổi kế đã tới giờ chốt chưa: chưa thì «Chờ buổi sau».
             exists (select from app.class_session n
                      where n.class_id = s.class_id and n.status_code in ('DA_CHOT', 'DONE')
                        and (n.session_date, n.start_time, n.id) > (s.session_date, s.start_time, s.id)
                        and n.session_date <= v_today) as next_started
        from app.class_session s
        left join app.session_content c on c.session_id = s.id
        left join per on per.session_id = s.id
       where s.id = any (v_ids)
    ), st as (
      select scope.*,
             -- R-V2-35 (mig 873): «Không giao» là homework_mode = KHONG_GIAO. Chưa có dòng nội dung, hoặc chưa chọn Giao / Không giao (mode null, không chữ BTVN)
             -- là CHƯA CHỌN (buổi chưa ghi nội dung), KHÔNG phải Không giao.
             case when homework_mode = 'KHONG_GIAO' then 'KHONG_GIAO'
                  when homework_text is null then 'CHUA_CHON'
                  when required > 0 and stated >= required then 'DA_CHAM'
                  when stated = 0 and not next_started then 'CHO_BUOI_SAU'
                  else 'CHUA_CHAM_XONG' end as state
        from scope
    ), page as (
      select * from st order by session_date desc, start_time desc, id limit v_limit offset v_offset
    )
    select jsonb_build_object(
      'summary', jsonb_build_object(
        -- Tỉ lệ hoàn thành: bài đã nộp trên bài đã được đánh trạng thái (Không làm nằm ở mẫu số, không ở tử số), cùng công thức student_stats.
        'completion_rate', (select round(100.0 * sum(submitted) / nullif(sum(stated), 0), 1) from st where state not in ('KHONG_GIAO', 'CHUA_CHON')), -- allow-number: phần trăm
        'avg_score', (select round(avg(f.homework_score) filter (where f.homework_status in ('DA_CHAM', 'LAM_CHUA_XONG')), 2) from f), -- allow-number: làm tròn điểm
        'sessions_ungraded', (select count(*) from st where state = 'CHUA_CHAM_XONG'),
        'max_score', app.get_setting_numeric('homework_max_score')),
      'total', (select count(*) from st),
      'rows', coalesce((select jsonb_agg(jsonb_build_object(
                  'session_id', pg.id, 'session_no', pg.session_no, 'session_date', pg.session_date, 'type_code', pg.type_code,
                  'homework_mode', pg.homework_mode, 'homework_text', pg.homework_text,
                  'submitted', pg.submitted, 'total', pg.required, 'avg_score', pg.avg_score, 'state', pg.state)
                  order by pg.session_date desc, pg.start_time desc, pg.id) from page pg), '[]'::jsonb))
  );
end;
$$;
comment on function app.teacher_class_homework_by_session(uuid, integer, integer, date, date) is
  'Tab BTVN của Lớp chi tiết (cổng GV): theo buổi nội dung BTVN, đã nộp x / y, điểm TB, trạng thái (Chờ buổi sau, Chưa chấm xong, Đã chấm, Không giao, Chưa chọn); summary (tỉ lệ hoàn thành, điểm TB, số buổi chưa chấm xong). «Không làm» không vào điểm (R-GV-12).';

revoke execute on function app.teacher_class_review_by_session(uuid, integer, integer, date, date) from public, anon;
revoke execute on function app.teacher_class_homework_by_session(uuid, integer, integer, date, date) from public, anon;
grant execute on function app.teacher_class_review_by_session(uuid, integer, integer, date, date) to authenticated;
grant execute on function app.teacher_class_homework_by_session(uuid, integer, integer, date, date) to authenticated;
