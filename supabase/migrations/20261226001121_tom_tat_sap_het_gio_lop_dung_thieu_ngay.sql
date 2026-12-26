-- Mig 1121 (Code F, 26/12/2026; Chat 19:16 giao, theo Tester 18:57 và 19:07). Mức VỪA: chỉ đổi hàm đọc, thêm một hàm đọc nội bộ
-- và một chỉ mục; không đổi bảng, quyền, dữ liệu, luật tính giờ.
-- (1) app.student_summary_base (bản 981, vá 1109): thêm
--     'expiring_hours': giờ còn ÍT NHẤT trong các ghi danh Hết giờ, Sắp hết giờ của em (lấy từ app.record_expiring, cùng phép với cờ
--       'expiring'). Thẻ tóm tắt ghi «Sắp hết giờ · N giờ» bằng số này. Trước đây nhãn lấy 'hours_left', là TỔNG giờ còn của mọi ghi danh,
--       nên em có một gói sắp hết và một gói còn nhiều giờ bị ghi «Sắp hết giờ · 136 giờ». 'hours_left' giữ nguyên (ô «Giờ còn lại»).
--       Cùng phép phạm vi với 'hours_left' (vá 1109): người xem thấy cơ sở của học sinh, hoặc cơ sở của lớp (= cơ sở ghi danh, mig 947);
--       không thấy thì null, nhãn không ghi số.
--     'hours_check': em có ghi danh mang dấu «Cần kiểm giờ» (app.legacy_enrollment_check.hours_unknown, Q-192) ở cơ sở người xem thấy.
--       Như mig 1098: phạm vi DUOC_PHAN_CONG luôn false.
-- (2) app.class_placement_rows(p_class_id): các dòng xếp lớp của lớp, cộng dòng ẢO cho ghi danh Dừng nạp thiếu ngày dừng. Bộ nạp
--     (mig 947, 966) cố ý không tạo dòng xếp lớp cho ghi danh này, chỉ trỏ lớp qua legacy_enrollment_check.class_id. Dòng ảo có
--     left_no_date = true và end_date = '-infinity' ở bên trong, để mọi phép «đã rời lớp» (end_date is not null) sẵn có tính đúng. Hàm
--     đọc trả ra end_date null và cờ left. Hàm nội bộ: không cấp cho người dùng, chỉ gọi từ hai hàm đọc ở (3), không kiểm quyền.
-- (3) app.list_class_students (bản 995, vá 1086, 1098, 1112) và app.class_student_group_counts (bản 995, vá 1112) đọc từ (2): em Dừng
--     thiếu ngày hiện ở lọc «Đã rời lớp», tình trạng «Đã rời lớp», ngày rời để trống; số Group By đếm cùng phép. Sĩ số lớp không đổi.
--     Sắp «Ngày vào mới nhất» đặt dòng không có ngày vào xuống cuối (nulls last, Code B 19:47).
-- Chỉ mục: legacy_enrollment_check(class_id) cho dòng ảo đọc theo lớp (chỉ mục sẵn có bắt đầu bằng student_id, không dùng được).
-- Cách vá: thay trên THÂN ĐANG CHẠY (pg_get_functiondef), mỗi chỗ thay phải khớp đúng một lần, không thì dừng (bài học #1733).
-- SQL động có chủ đích: execute thân hàm đã thay, không có dữ liệu người dùng.
select set_config('hmt.migration', 'on', false);

create function pg_temp.patch_fn(p_fn regprocedure, p_old text, p_new text) returns void language plpgsql as $f$
declare
  v_def text := pg_get_functiondef(p_fn);
  v_n int := (length(v_def) - length(replace(v_def, p_old, ''))) / length(p_old);
begin
  if v_n <> 1 then
    raise exception 'Mig 1121: % chỗ thay khớp % lần (phải đúng 1): thân hàm đã khác, xem lại', p_fn, v_n;
  end if;
  execute replace(v_def, p_old, p_new);
end $f$;

-- ================= (1) Thẻ tóm tắt hồ sơ học sinh =================
select pg_temp.patch_fn('app.student_summary_base(uuid)'::regprocedure,
  $o$    'expiring', exists (select from app.record_expiring(array[s.id])),
$o$,
  $n$    'expiring', exists (select from app.record_expiring(array[s.id])),
    -- Mig 1121 (Tester 19:07 26/12): số giờ của nhãn «Sắp hết giờ» là giờ của ghi danh sắp hết, không phải tổng.
    'expiring_hours', (select min(x.hours_left) from app.record_expiring(array[s.id]) x join app.class xc on xc.id = x.class_id
                        where v_scope in ('TOAN_HE_THONG', 'DUOC_PHAN_CONG') or app.in_my_branches(s.branch_id) or app.in_my_branches(xc.branch_id)),
    -- Mig 1121 (Q-192): cờ «Cần kiểm giờ»; như mig 1098, phạm vi được phân công không thấy dấu.
    'hours_check', v_scope <> 'DUOC_PHAN_CONG'
                   and exists (select from app.enrollment e join app.legacy_enrollment_check k on k.enrollment_id = e.id
                                where e.student_id = s.id and k.hours_unknown
                                  and (v_scope = 'TOAN_HE_THONG' or app.in_my_branches(s.branch_id) or app.in_my_branches(e.branch_id))),
$n$);

-- ================= (2) Dòng xếp lớp, kể cả em Dừng thiếu ngày =================
create index legacy_enrollment_check_class_idx on app.legacy_enrollment_check (class_id);
comment on index app.legacy_enrollment_check_class_idx is 'Mig 1121: app.class_placement_rows đọc dòng đối chiếu theo lớp.';

-- Dòng xếp lớp của một lớp (đọc nội bộ, không kiểm quyền: người gọi kiểm). Cộng dòng ảo cho ghi danh Dừng nạp thiếu ngày dừng
-- (không có dòng xếp lớp nào ở lớp đó): id là id dòng đối chiếu, start_date là ngày bắt đầu của ghi danh (có thể null),
-- end_date '-infinity' (đã rời, không rõ ngày), end_reason DUNG, left_no_date true.
create function app.class_placement_rows(p_class_id uuid)
returns table (id uuid, enrollment_id uuid, class_id uuid, start_date date, end_date date, end_reason text, left_no_date boolean)
language sql
stable
security definer
set search_path = ''
as $$
  select ec.id, ec.enrollment_id, ec.class_id, ec.start_date, ec.end_date, ec.end_reason, false
    from app.enrollment_class ec
   where ec.class_id = p_class_id
  union all
  select k.id, k.enrollment_id, k.class_id, e.start_date, '-infinity'::date, 'DUNG', true
    from app.legacy_enrollment_check k
    join app.enrollment e on e.id = k.enrollment_id
   where k.class_id = p_class_id
     and e.status_code = 'DUNG'
     and not exists (select from app.enrollment_class x where x.enrollment_id = k.enrollment_id and x.class_id = p_class_id);
$$;
revoke execute on function app.class_placement_rows(uuid) from public, anon, authenticated;

-- ================= (3) Danh sách học sinh của lớp, số Group By =================
select pg_temp.patch_fn('app.list_class_students(uuid,jsonb,text,integer,integer)'::regprocedure,
  $o$    select ec.id as ec_id, ec.start_date, ec.end_date, ec.end_reason,
$o$,
  $n$    select ec.id as ec_id, ec.start_date, ec.end_date, ec.end_reason, ec.left_no_date,
$n$);
select pg_temp.patch_fn('app.list_class_students(uuid,jsonb,text,integer,integer)'::regprocedure,
  $o$      from app.enrollment_class ec
      join app.enrollment e on e.id = ec.enrollment_id
$o$,
  $n$      from app.class_placement_rows(c.id) ec -- Mig 1121: cộng em Dừng nạp thiếu ngày dừng
      join app.enrollment e on e.id = ec.enrollment_id
$n$);
select pg_temp.patch_fn('app.list_class_students(uuid,jsonb,text,integer,integer)'::regprocedure,
  $o$'start_date', p.start_date, 'end_date', p.end_date, 'end_reason', p.end_reason,$o$,
  $n$'start_date', p.start_date, 'end_date', case when p.left_no_date then null else p.end_date end,
             'end_reason', p.end_reason, 'left', p.left_no_date,$n$);
select pg_temp.patch_fn('app.class_student_group_counts(uuid,jsonb,text[])'::regprocedure,
  $o$      from app.enrollment_class ec
      join app.enrollment e on e.id = ec.enrollment_id
$o$,
  $n$      from app.class_placement_rows(c.id) ec -- Mig 1121: đếm cùng phép với danh sách
      join app.enrollment e on e.id = ec.enrollment_id
$n$);

select pg_temp.patch_fn('app.list_class_students(uuid,jsonb,text,integer,integer)'::regprocedure,
  $o$case when p_sort = 'start_desc' then h.start_date end desc,$o$,
  $n$case when p_sort = 'start_desc' then h.start_date end desc nulls last,$n$);
select pg_temp.patch_fn('app.list_class_students(uuid,jsonb,text,integer,integer)'::regprocedure,
  $o$case when p_sort = 'start_desc' then p.start_date end desc,$o$,
  $n$case when p_sort = 'start_desc' then p.start_date end desc nulls last,$n$);

drop function pg_temp.patch_fn(regprocedure, text, text);
select set_config('hmt.migration', '', false);
