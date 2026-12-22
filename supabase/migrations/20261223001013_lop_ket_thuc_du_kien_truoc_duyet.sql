-- Migration 1013 (Code D, 23/12/2026; Soi UX Đào tạo dòng 109): LOP-04 Tạo lớp xem trước «Kết thúc dự kiến», lưu xong trang lớp lại ghi «chưa tính»
-- vì ngày kết thúc chỉ ghi khi đã sinh buổi (lớp được duyệt). Lớp Nháp, Đã trình… có Time Table thì tính cùng cách xem trước.
-- (1) app.class_projected_end_date(lớp) (hàm trong): lớp chưa có buổi nào thì tính từ Time Table đang dùng, như app.preview_class_end_date (mig 574)
--     và cách sinh buổi (app.compute_class_schedule, mig 808); đã có buổi thì null (dùng class.expected_end_date thật).
-- (2) app.get_class_record: sửa thẳng trên thân đang chạy (pg_get_functiondef), không chép file, để giữ bản vá của migration gộp trước
--     (1011 che mã cũ cho giáo viên; Chat, Ra soát 04:19). Chỉ thay một chỗ: expected_end_date = coalesce(giá trị đã lưu, (1)); chỗ thay phải khớp đúng một lần, không thì dừng.
-- Không ghi vào bảng (chỉ đọc), không SQL động, không thêm chỉ mục.

-- (1)
create or replace function app.class_projected_end_date(c app.class)
returns date
language sql
stable
security definer
set search_path = ''
as $$
  select case
           when c.start_date is null or coalesce(c.total_sessions, 0) <= 0 then null
           when exists (select from app.class_session s where s.class_id = c.id) then null
           else (select max(x.session_date)
                   from app.compute_class_schedule(c.branch_id, c.start_date, c.total_sessions,
                          (select coalesce(jsonb_agg(jsonb_build_object('start_time', sl.start_time, 'end_time', sl.end_time,
                                                                        'repeat_weeks', sl.repeat_weeks, 'first_date', sl.first_date, 'id', sl.id)
                                                     order by sl.weekday, sl.start_time), '[]'::jsonb)
                             from app.class_slot sl where sl.class_id = c.id and sl.is_active)) x)
         end;
$$;
revoke execute on function app.class_projected_end_date(app.class) from public, anon, authenticated;

-- (2) Sửa trên thân đang chạy.
do $do$
declare
  v_old text := $o$'expected_end_date', c.expected_end_date,$o$;
  v_new text := $n$'expected_end_date', coalesce(c.expected_end_date, app.class_projected_end_date(c)),$n$;
  v_def text := pg_get_functiondef('app.get_class_record(uuid)'::regprocedure);
  v_n int;
begin
  v_n := (length(v_def) - length(replace(v_def, v_old, ''))) / length(v_old);
  if v_n <> 1 then
    raise exception 'Mig 1013: get_class_record khớp % lần (phải đúng 1): thân hàm đã khác, xem lại', v_n;
  end if;
  -- SQL động bắt buộc: thay đúng một chỗ trên thân đang chạy để không đè bản vá của migration khác.
  execute replace(v_def, v_old, v_new);
end
$do$;
