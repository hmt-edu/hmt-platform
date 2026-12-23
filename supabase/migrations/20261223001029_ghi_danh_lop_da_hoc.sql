-- Migration 1029 (Chat 11:27 23/12, chọn (a), cấp số 1029; Ra soát 11:07 vòng 5): «Lớp đã học» cho ghi danh Hoàn thành, Dừng không còn ở lớp nào.
-- Lỗi: ghi danh Hoàn thành hoặc Dừng nạp từ dữ liệu cũ mà file thiếu ngày vào lớp hoặc ngày dừng thì không có dòng xếp lớp (mig 966, 997:
-- không đoán ngày), nên danh sách Ghi danh, hồ sơ ghi danh, hồ sơ học sinh hiện «chưa có lớp». Nhân viên cần tra em từng học lớp nào.
-- Sửa (Chat chọn (a), câu 1, câu 2):
--   * Hàm app.enrollment_past_class(id): lớp đã học của ghi danh Hoàn thành hoặc Dừng KHÔNG còn dòng xếp lớp đang mở.
--       Ưu tiên dòng xếp lớp đã đóng gần nhất (có ngày thật). Không có thì lấy lớp ghi ở dòng đối chiếu nạp cũ
--       (app.legacy_enrollment_check.class_id, đã có cho mọi ghi danh nạp).
--   * Không thêm cột vào app.enrollment, không vá hàm nạp: dòng đối chiếu đã giữ lớp của mọi ghi danh nạp. Nhờ vậy ghi danh đã nạp cũng hiện,
--     không phải nạp lại.
--   * app.enrollment_list, app.enrollment_record trả thêm 'past_class' {class_id, class_code}; chỉ để hiện chữ «Lớp đã học: …».
-- Không đổi (Chat chốt): không tạo dòng xếp lớp, không ghi ngày nào. Lọc lớp, Group By Lớp vẫn theo lớp đang xếp, nên ghi danh này vẫn ở nhóm
-- «Chưa có lớp». Sĩ số, danh sách học sinh của lớp (nhóm «Đã rời»), danh sách buổi, điểm danh, báo cáo đọc app.enrollment_class nên không đổi.
-- Quyền: hàm phụ không cấp cho người dùng (chỉ gọi trong hai hàm đọc đã kiểm phạm vi). Chỉ mục: không thêm. Dòng xếp lớp đọc theo
-- enrollment_id (chỉ mục sẵn có). Dòng đối chiếu đọc theo enrollment_id (unique). Chỉ tính cho dòng của trang.
-- Cách vá hai hàm đọc: thay trên THÂN ĐANG CHẠY (pg_get_functiondef), mỗi chỗ thay phải khớp đúng một lần, không thì dừng.
-- SQL động có chủ đích (lý do như trên).
select set_config('hmt.migration', 'on', false);

-- Lớp đã học của một ghi danh Hoàn thành, Dừng không còn ở lớp nào (null nếu không thuộc trường hợp này hoặc không biết lớp).
-- Ai gọi: chỉ hàm đọc app.enrollment_list, app.enrollment_record (đã kiểm phạm vi); người dùng không gọi thẳng.
create or replace function app.enrollment_past_class(p_enrollment_id uuid)
returns jsonb
language sql
stable
set search_path = ''
as $$
  select jsonb_build_object('class_id', c.id, 'class_code', c.code)
    from app.enrollment e
    cross join lateral (
      select x.class_id
        from (
          -- Ưu tiên: dòng xếp lớp đã đóng gần nhất (có ngày vào, ngày ra thật).
          select ec.class_id, 1 as pri, ec.end_date -- allow-number: thứ tự ưu tiên
            from app.enrollment_class ec where ec.enrollment_id = e.id and ec.end_date is not null
          union all
          -- Không có: lớp ghi ở dòng đối chiếu khi nạp dữ liệu cũ (không có ngày).
          select k.class_id, 2, null::date -- allow-number: thứ tự ưu tiên
            from app.legacy_enrollment_check k where k.enrollment_id = e.id and k.class_id is not null
        ) x
       order by x.pri, x.end_date desc nulls last
       limit 1) y
    join app.class c on c.id = y.class_id and c.status_code <> 'HUY'
   where e.id = p_enrollment_id
     -- Luật: chỉ ghi danh đã kết thúc (Hoàn thành, Dừng) và không còn dòng xếp lớp đang mở.
     and e.status_code in ('HOAN_THANH', 'DUNG')
     and not exists (select 1 from app.enrollment_class o where o.enrollment_id = e.id and o.end_date is null);
$$;
revoke execute on function app.enrollment_past_class(uuid) from public, anon, authenticated;

do $$
declare
  v_fn regprocedure;
  v_def text;
  v_old text;
  v_new text;
  v_n integer;
begin
  -- (1) Danh sách Ghi danh (cũng là tab Học tập của hồ sơ học sinh): thêm 'past_class' khi chưa có lớp đang xếp.
  v_fn := 'app.enrollment_list(jsonb, text, integer, integer)'::regprocedure;
  v_def := pg_get_functiondef(v_fn);
  v_old := $o$'class_id', p.cur_class_id, 'class_code', cl.code,$o$;
  v_new := $n$'class_id', p.cur_class_id, 'class_code', cl.code,
             -- 1029: lớp đã học (Hoàn thành, Dừng không còn ở lớp nào); chỉ để hiện chữ, không vào lọc, nhóm.
             'past_class', case when p.cur_class_id is null then app.enrollment_past_class(p.id) end,$n$;
  v_n := (length(v_def) - length(replace(v_def, v_old, ''))) / length(v_old);
  if v_n <> 1 then
    raise exception 'Mig 1029: % chỗ thay khớp % lần (phải đúng 1): thân hàm đã khác, xem lại', v_fn, v_n;
  end if;
  execute replace(v_def, v_old, v_new);

  -- (2) Hồ sơ ghi danh: thêm 'past_class'.
  v_fn := 'app.enrollment_record(uuid)'::regprocedure;
  v_def := pg_get_functiondef(v_fn);
  v_old := $o$'tickets', 0);$o$;
  v_new := $n$'past_class', app.enrollment_past_class(e.id), -- 1029: lớp đã học (Hoàn thành, Dừng không còn ở lớp nào)
    'tickets', 0);$n$;
  v_n := (length(v_def) - length(replace(v_def, v_old, ''))) / length(v_old);
  if v_n <> 1 then
    raise exception 'Mig 1029: % chỗ thay khớp % lần (phải đúng 1): thân hàm đã khác, xem lại', v_fn, v_n;
  end if;
  execute replace(v_def, v_old, v_new);
end $$;

select set_config('hmt.migration', '', false);
