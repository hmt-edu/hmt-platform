-- Sửa lỗi đếm «Đã nộp x / y» của tab BTVN theo buổi (mig 878): tử số có thể HƠN mẫu số (ví dụ «8 / 7»).
-- Nguyên nhân: mẫu số `required` chỉ đếm em CÓ MẶT, còn tử số `submitted` đếm mọi em có bài Đã chấm / Làm chưa xong, kể cả em VẮNG buổi giao
-- được chấm bù. Công thức tab Học sinh (mig 745) lấy mẫu số theo trạng thái bài, không theo có mặt, nên hai nơi cũng lệch nhau.
-- Cách sửa (một biểu thức, không đổi chữ ký, quyền, hay các luật khác): «em cần chấm» = em có mặt HOẶC em đã có kết quả Đã chấm / Làm chưa xong /
--   Không làm. Mẫu số `total` và số em đã có trạng thái `stated` đều tính trên đúng tập này, nên «đã nộp» không bao giờ vượt tổng, và em vắng
--   chỉ có trạng thái giữ chỗ «Không áp dụng» không làm buổi tưởng đã chấm xong.
-- Luật giữ nguyên: R-GV-12 («Không làm» là trạng thái riêng, không điểm 0, không tính là đã nộp), R-V2-35, mig 873, 875.
-- Chỉ mục: không thêm. Phần còn lại của hàm chép nguyên từ mig 878.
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
             -- Em cần chấm: có mặt, hoặc đã có kết quả thật (Đã chấm, Làm chưa xong, Không làm) dù vắng buổi giao.
             count(*) filter (where f.present or f.homework_status in ('DA_CHAM', 'LAM_CHUA_XONG', 'KHONG_LAM')) as required,
             count(*) filter (where (f.present or f.homework_status in ('DA_CHAM', 'LAM_CHUA_XONG', 'KHONG_LAM'))
                                and f.homework_status is not null) as stated,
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
