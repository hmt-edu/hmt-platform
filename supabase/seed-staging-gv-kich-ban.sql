-- Dữ liệu GIẢ «12 kịch bản» cho cổng Giáo viên của gv.cs9 (thẻ C-1412-SEED, Chat giao 14/12/2026): để Ra soát (L-11) và anh Trường
-- soi từng màn cổng GV theo artifact mà không thiếu dữ liệu. Chỉ CS9, giáo viên gv.cs9, Trưởng cơ sở truongcs.cs9, CSKH cskh.cs9.
-- Đi bằng HÀM NGHIỆP VỤ với claims giả của đúng vai (đúng luật, cấp mã, nhật ký), giống seed-staging-demo-gv.sql. Tên và SĐT giả hoàn toàn
--   (dải 0995 5xxxxx, đuôi «(giả)»). KHÔNG DỮ LIỆU THẬT. KHÔNG PHẢI migration: bản chạy thật không bao giờ có.
-- Vì sao không nằm trong supabase/seed.sql: seed.sql chạy trước khi có tài khoản giả (npm run db:seed-users tạo gv.cs9, truongcs.cs9, cskh.cs9),
--   nên lớp, buổi, học sinh gắn vào gv.cs9 phải nạp sau, như các file seed-staging-*.sql.
--
-- HAI LỚP HÀNH VI:
--  (1) TẠO BỘ (một lần): lớp có legacy_ref SEED-KB-CS9-A/B/C. Đã có bộ thì bỏ qua bước tạo.
--  (2) LÀM MỚI ĐỒNG HỒ (mỗi lần chạy): dời giờ các buổi «theo đồng hồ» (kịch bản 1, 2, 3, 5) về quanh giờ hiện tại, vì các trạng thái
--      «Đến giờ lên lớp», «Sắp hết hạn» là cửa sổ vài phút tính từ giờ học (tham số teacher_attendance_remind_minutes, _due_minutes),
--      nên bộ chỉ đúng vào lúc vừa chạy. Muốn soi S03, S03a: chạy lại file này (npm run db:seed-gv-kich-ban ở máy; ở thử nghiệm là
--      mỗi lượt deploy-staging) rồi vào màn ngay. Buổi đã điểm danh của kịch bản 1, 2, 3 cũng được xoá tích để quay lại «chưa điểm danh».
--
-- 12 KỊCH BẢN (mã lớp và mã buổi in ở cuối lượt chạy, bảng «kich_ban»):
--   1  S03   Buổi ĐANG trong giờ điểm danh, có học sinh, chưa điểm danh              lớp A, buổi 1 (Đến giờ lên lớp)
--   2  S03a  Như (1) nhưng đã qua mốc nhắc: «Sắp hết hạn»                             lớp A, buổi 2
--   3  S03c  Buổi CHƯA ĐẾN GIỜ, có học sinh (Đã chốt danh sách)                       lớp A, buổi 4 (bắt đầu sau khoảng hai giờ)
--   4  S03b/S03c  Một em của buổi 3 phụ huynh báo xin nghỉ ốm: cột Vận hành «Vắng có phép», lý do liên hệ «Xin nghỉ học», ghi chú gửi giáo viên
--   5  S04   Buổi ĐANG DIỄN RA (đã đến giờ lên lớp, chưa kết thúc), có học sinh        lớp A, buổi 3 (điểm danh đủ)
--   6  S05   Buổi CHƯA điểm danh đủ (2/3 em) để thấy trạng thái chặn                   lớp B, buổi áp chót
--   7  S07, GV-07X  Buổi nhận xét ĐỦ cả lớp (9 tiêu chí, 3/3 em), chưa ghi nội dung    lớp B, buổi gần nhất (hôm qua)
--   8  S09   BTVN đã chọn «Đã làm» và chấm điểm; có «Không làm» (KHÔNG phải điểm 0, R-GV-12)  lớp B, buổi 3 chấm BTVN của buổi 2
--   9  GV10b Chip lọc theo tình trạng lớp THẬT (Chat chốt 14/12: mô hình KHÔNG có «Tạm nghỉ», luật thắng artifact): lớp C «Đã kết thúc», lớp D «Chưa khai giảng»
--      (lớp A cũng Chưa khai giảng, lớp B Đang học); cuối lượt chạy in giáo viên CS9 chưa có lớp nào
--  13  GV-15 Một phiếu test đầu vào «Chờ giáo viên chấm» giao cho gv.cs9 (lối vào từ Trang chủ)  phiếu «[KỊCH BẢN] Test đầu vào GV-15»
--  10  GV-07X Buổi KIỂM TRA đã chấm đủ                                                lớp B, buổi 4
--  11  GV14c Yêu cầu hỗ trợ của gv.cs9 «Đã xử lý», có lời trả lời của người phụ trách  ticket của lớp B
--  12  GV16  Tháng hiện tại có buổi Hoàn thành (số giờ dạy ra số)                     lớp B, các buổi Done đầu (cùng tháng nếu hôm nay từ ngày 8)
--  14  Gửi phụ huynh: buổi Hoàn thành đủ bước có em vắng (em vắng «Không có phiếu»)                lớp E, buổi 2
--  15  mig 888: em vắng hôm nay, có mặt buổi giao BTVN → đặt sẵn «Nộp sau», đếm vào mẫu số          lớp E, buổi 3 (chưa chấm BTVN)
--   + Rubric nhận xét: bộ CHUNG 9 tiêu chí (3 nhóm × 3, migration 810) đã là bộ đang dùng; mọi buổi mở nhận xét SAU 08/12 lấy đủ 9 tiêu chí.
--     Các buổi gv.cs9 cũ ở seed-staging.sql chỉ có 5 tiêu chí vì buổi giữ tiêu chí đã chụp lúc mở; bộ này mở nhận xét mới nên có 9.
\set ON_ERROR_STOP on
-- Chốt chặn môi trường (vá 15/12/2026, Chat cho phép 06:40, cùng kiểu #1407): chỉ chạy khi DB mang khoá STAGING (app.deployment_env),
-- hoặc ở máy local khi lệnh truyền -v cho_phep_local=1 (npm run db:seed-gv-kich-ban truyền sẵn). Chốt cũ «cấm khi có dòng KHÁC STAGING»
-- để lọt bản chạy thật (bản thật không có dòng nào trong app.deployment_env). Không thoả: in một dòng và dừng, không ghi gì.
\if :{?cho_phep_local}
\else
select not exists (select from app.deployment_env where env_code = 'STAGING') as not_staging \gset
\if :not_staging
\echo 'seed-staging-gv-kich-ban: DB không có khoá môi trường STAGING, bỏ qua.'
\quit
\endif
\endif
select (select count(*) from app.user_account
         where login_name in ('gv.cs9@thu.hoamatoan.invalid', 'truongcs.cs9@thu.hoamatoan.invalid', 'cskh.cs9@thu.hoamatoan.invalid')) < 3 as no_users \gset
\if :no_users
\echo 'seed-staging-gv-kich-ban: thiếu tài khoản giả gv.cs9, truongcs.cs9, cskh.cs9 (chạy npm run db:seed-users trước), bỏ qua.'
\quit
\endif

begin;
create temp table kb_loi (muc text, loi text);
grant all on kb_loi to public;
create function pg_temp.login(p text) returns text language sql immutable as $$ select p || '@thu.hoamatoan.invalid' $$;
create function pg_temp.claims(p_login text) returns void language plpgsql security definer as $$
declare v_id uuid; v_result jsonb;
begin
  select id into v_id from app.user_account where login_name = pg_temp.login(p_login);
  v_result := app.custom_access_token_hook(jsonb_build_object('user_id', v_id, 'claims', jsonb_build_object('sub', v_id, 'role', 'authenticated', 'aal', 'aal1')));
  perform set_config('request.jwt.claims', (v_result -> 'claims')::text, true);
end $$;
create function pg_temp.uid(p_login text) returns uuid language sql stable security definer as $$
  select id from app.user_account where login_name = pg_temp.login(p_login) $$;
-- Giờ Việt Nam: ngày và giờ của một thời điểm.
create function pg_temp.vn_date(p timestamptz) returns date language sql immutable as $$ select (p at time zone 'Asia/Ho_Chi_Minh')::date $$;
create function pg_temp.vn_time(p timestamptz) returns time language sql immutable as $$ select (p at time zone 'Asia/Ho_Chi_Minh')::time(0) $$;
-- Tạo lớp qua hàm thật và duyệt (Trưởng cơ sở), trả id lớp.
create function pg_temp.mkclass(p_ref text, p_subject text, p_grade text, p_first date, p_total integer, p_slots jsonb)
returns uuid language plpgsql as $$
declare v uuid;
begin
  perform pg_temp.claims('truongcs.cs9');
  set local role authenticated;
  v := (app.create_class(jsonb_build_object('branch_id', (select id from app.branch where code = 'CS9'), 'year_code', '2627',
         'subject_code', p_subject, 'grade_code', p_grade, 'class_type_code', 'CB', 'level_code', 'A', 'max_students', 0,
         'start_date', p_first, 'total_sessions', p_total, 'legacy_ref', p_ref, 'slots', p_slots)) ->> 'id')::uuid;
  perform app.transition_class(v, 'DA_TRINH');
  perform app.transition_class(v, 'DA_XAC_NHAN');
  perform app.transition_class(v, 'DA_DUYET');
  reset role;
  return v;
end $$;
-- Mã có số 9 (PHKB9A1…): bộ cũ ở CS5 đã giữ PHKBA1…, trùng mã thì không tạo được ở CS9 (#1562).
-- Phụ huynh, học sinh, ghi danh giả (lùi ngày tạo 60 ngày để vào danh sách buổi cũ, R-GIO-02), giờ đầu kỳ, xếp lớp (CSKH). Trả id học sinh.
create function pg_temp.mkstudent(p_tag text, p_seq integer, p_name text, p_subject text, p_grade text, p_class uuid, p_first date)
returns uuid language plpgsql as $$
declare v_branch uuid := (select id from app.branch where code = 'CS9'); v_parent uuid; v_student uuid; v_enrollment uuid;
begin
  insert into app.parent (code, full_name, phone, branch_id)
  values ('PHKB9' || p_tag || p_seq, 'Phụ huynh kịch bản ' || p_seq || ' (giả)',
          '09955' || lpad(((select count(*) from app.parent where code like 'PHKB%') + 1)::text, 5, '0'), v_branch)
  returning id into v_parent;
  insert into app.student (code, parent_id, full_name, birth_year, branch_id, grade)
  values ('HSKB9' || p_tag || p_seq, v_parent, p_name || ' (giả)', 2013, v_branch, substring(p_grade from 2)::int)
  returning id into v_student;
  insert into app.enrollment (code, student_id, parent_id, branch_id, subject_code)
  values ('GDKB9' || p_tag || p_seq, v_student, v_parent, v_branch, p_subject) returning id into v_enrollment;
  alter table app.enrollment disable trigger enrollment_fill_standard;
  update app.enrollment set created_at = now() - interval '60 days' where id = v_enrollment;
  alter table app.enrollment enable trigger enrollment_fill_standard;
  perform app.add_opening_hours(v_enrollment, 40, 'DOT-KB');
  perform pg_temp.claims('cskh.cs9');
  set local role authenticated;
  perform app.assign_enrollment_class(v_enrollment, p_class, p_first);
  reset role;
  return v_student;
end $$;
-- Dời giờ một buổi về thời điểm p_start (giờ Việt Nam), dài p_minutes phút (không qua nửa đêm: cắt ở 23:59).
create function pg_temp.move_session(p_id uuid, p_start timestamptz, p_minutes integer) returns void language plpgsql as $$
declare v_end time;
begin
  v_end := case when pg_temp.vn_date(p_start + make_interval(mins => p_minutes)) = pg_temp.vn_date(p_start)
                then pg_temp.vn_time(p_start + make_interval(mins => p_minutes)) else time '23:59' end;
  update app.class_session
     set session_date = pg_temp.vn_date(p_start), start_time = pg_temp.vn_time(p_start), end_time = v_end
   where id = p_id;
end $$;
grant execute on all functions in schema pg_temp to public;

insert into app.feature_flag (module_code, branch_id, enabled)
select m, b.id, true from app.branch b, unnest(array['VAN_HANH_LOP', 'AFTERSALE']) m where b.code = 'CS9'
on conflict (module_code, branch_id) do update set enabled = true;

-- ========== Lớp A «theo đồng hồ»: kịch bản 1, 2, 3, 4, 5 (ba buổi hôm nay, một buổi ngày mai; giờ danh nghĩa, được dời ở bước làm mới) ==========
do $$
declare
  v_today date := pg_temp.vn_date(now());
  v_class uuid; v_slots jsonb; v_k integer;
begin
  if exists (select from app.class where legacy_ref = 'SEED-KB-CS9-A') then
    raise notice 'seed-staging-gv-kich-ban: lớp A đã có, bỏ qua bước tạo.';
    return;
  end if;
  begin
    -- Giờ danh nghĩa 06:00–07:00 để khỏi trùng lớp gv.cs9 khác (18:00); giờ thật do bước làm mới đặt.
    select jsonb_agg(jsonb_build_object('weekday', extract(isodow from d)::int, 'start_time', t.s, 'end_time', t.e, 'repeat_weeks', 1,
             'first_date', d, 'teacher_id', pg_temp.uid('gv.cs9')) order by d, t.s)
      into v_slots
      from (values (v_today, '05:00', '05:40'), (v_today, '05:50', '06:30'), (v_today, '06:40', '07:20'), (v_today + 1, '05:00', '05:40')) t (d, s, e);
    v_class := pg_temp.mkclass('SEED-KB-CS9-A', 'TOAN', 'K08', v_today, 4, v_slots);
    for v_k in 1..3 loop
      perform pg_temp.mkstudent('A', v_k, (array['Nguyễn Kịch Bản An', 'Trần Kịch Bản Bình', 'Lê Kịch Bản Chi'])[v_k], 'TOAN', 'K08', v_class, v_today);
    end loop;
  exception when others then
    reset role;
    insert into kb_loi values ('lớp A tạo', sqlerrm);
  end;
end $$;

-- ========== Lớp B «lịch sử»: kịch bản 6, 7, 8, 10, 11, 12 (bảy buổi đã qua, mỗi ngày một buổi, ba em) ==========
do $$
declare
  v_today date := pg_temp.vn_date(now());
  v_first date := greatest(date_trunc('month', pg_temp.vn_date(now()))::date, pg_temp.vn_date(now()) - 7);
  v_class uuid; v_slots jsonb; v_k integer; v_i integer; v_n integer; v_id uuid; v_ids uuid[]; v_st uuid[] := '{}';
  v_att jsonb; v_hw jsonb; v_scores jsonb; v_notes jsonb; v_hw_max numeric; v_status text; v_start time;
begin
  if exists (select from app.class where legacy_ref = 'SEED-KB-CS9-B') then
    raise notice 'seed-staging-gv-kich-ban: lớp B đã có, bỏ qua bước tạo.';
    return;
  end if;
  begin
    v_hw_max := app.get_setting_numeric('homework_max_score');
    -- Mỗi ngày một khung 50 phút, bảy ngày liền từ ngày khai giảng. Giờ KHÔNG cố định (sửa 15/12, M-1512-KICH-BAN): trên thử nghiệm gv.cs9
    -- có buổi của lớp khác ở 03:50–05:20 nên khung cứng 04:00 bị chặn trùng giờ người dạy (mig 808) và lớp B chưa từng tạo được.
    -- Chọn khung đầu tiên (mỗi nửa giờ trong ngày) mà gv.cs9 không có buổi còn sống nào chồng giờ (vai GV hoặc TG), từ ngày khai giảng
    -- đến hết khoảng ngày lớp còn buổi (30 buổi, mỗi ngày một buổi; dư ra cho ngày nghỉ).
    select t.s into v_start
      from generate_series(timestamp '2000-01-01 00:00', timestamp '2000-01-01 23:00', interval '30 minutes') g (ts) -- allow-number: dải giờ giả
      cross join lateral (select g.ts::time as s, (g.ts + interval '50 minutes')::time as e) t -- allow-number: độ dài buổi giả
     where not exists (
       select from app.class_session b
        where (b.teacher_id = pg_temp.uid('gv.cs9') or b.assistant_id = pg_temp.uid('gv.cs9'))
          and b.status_code in ('NHAP', 'DA_CHOT', 'DONE')
          and b.session_date between v_first and v_first + 60 -- allow-number: dư cho 30 buổi và ngày nghỉ
          and b.start_time < t.e and t.s < b.end_time)
     order by t.s
     limit 1;
    if v_start is null then
      raise exception 'gv.cs9 không còn khung 50 phút trống nào trong ngày từ % (không tạo được lớp B).', v_first;
    end if;
    select jsonb_agg(jsonb_build_object('weekday', extract(isodow from v_first + d)::int, 'start_time', to_char(v_start, 'HH24:MI'),
             'end_time', to_char(v_start + interval '50 minutes', 'HH24:MI'), -- allow-number: độ dài buổi giả
             'repeat_weeks', 1, 'first_date', v_first + d, 'teacher_id', pg_temp.uid('gv.cs9')) order by d)
      into v_slots from generate_series(0, 6) d;
    v_class := pg_temp.mkclass('SEED-KB-CS9-B', 'TOAN', 'K09', v_first, 30, v_slots);
    for v_k in 1..3 loop
      v_st := v_st || pg_temp.mkstudent('B', v_k, (array['Phạm Kịch Bản Dũng', 'Hoàng Kịch Bản Giang', 'Vũ Kịch Bản Hà'])[v_k], 'TOAN', 'K09', v_class, v_first);
    end loop;

    select array_agg(id order by session_date, start_time) into v_ids from app.class_session
     where class_id = v_class and session_date < v_today and status_code in ('NHAP', 'DA_CHOT');
    v_n := coalesce(cardinality(v_ids), 0);
    if v_n < 7 then
      raise notice 'seed-staging-gv-kich-ban: lớp B chỉ có % buổi đã qua (cần 7, hôm nay đầu tháng?): một số kịch bản thiếu.', v_n;
    end if;
    -- Buổi 4 là buổi KIỂM TRA (kịch bản 10): đặt loại trước khi chốt (không có hàm cho buổi quá khứ, như seed-staging-demo-gv.sql).
    if v_n >= 4 then update app.class_session set type_code = 'KIEM_TRA' where id = v_ids[4]; end if;
    perform pg_temp.claims('cskh.cs9');
    set local role authenticated;
    for v_i in 1..v_n loop perform app.close_session(v_ids[v_i]); end loop;
    reset role;
    update app.class_session set closed_at = (session_date + start_time)::timestamp at time zone 'Asia/Ho_Chi_Minh' - interval '90 minutes' where id = any (v_ids);
    if v_n >= 4 then
      perform pg_temp.claims('truongcs.cs9');
      set local role authenticated;
      perform app.set_exam_config(v_ids[4], 'Chương 1: số hữu tỉ, số thực', 10, 'TONG');
      reset role;
    end if;

    for v_i in 1..v_n loop
      v_id := v_ids[v_i];
      -- Buổi áp chót (kịch bản 6, S05 chặn): chỉ điểm danh 2 trên 3 em. Buổi 4 (kiểm tra): em 1 chừa lại, điểm danh sau cùng. Còn lại: đủ ba em.
      select jsonb_agg(jsonb_build_object('student_id', v_st[k], 'status_code', case when k = 3 and v_i = 5 then 'DI_MUON' else 'CO_MAT' end))
        into v_att from generate_series(1, 3) k
       where not (v_i = v_n - 1 and k = 3) and not (v_i = 4 and k = 1);
      perform pg_temp.claims('gv.cs9');
      set local role authenticated;
      perform app.save_attendance_teacher(v_id, v_att);
      reset role;
      -- Buổi áp chót dừng ở đây (kịch bản 6).
      continue when v_i = v_n - 1;

      -- Kịch bản 8 (S09): chấm BTVN của buổi trước ở các buổi sau buổi 1. Buổi 3: em 1 Đã làm có điểm, em 2 KHÔNG LÀM (không phải điểm 0, R-GV-12),
      -- em 3 Làm chưa xong (điểm thấp hơn). Buổi khác: cả ba Đã làm. Điểm tính từ thang BTVN (tham số homework_max_score), không viết số cứng.
      if v_i >= 2 and app.homework_progress(v_id) ->> 'state' = 'CAN_CHAM' then
        select jsonb_agg(jsonb_build_object('student_id', a.student_id,
                 'status_code', case when v_i = 3 and k = 2 then 'KHONG_LAM' when v_i = 3 and k = 3 then 'LAM_CHUA_XONG' else 'DA_CHAM' end,
                 'score', case when v_i = 3 and k = 2 then null when v_i = 3 and k = 3 then v_hw_max / 2 else v_hw_max * 0.85 end))
          into v_hw
          from app.session_attendance a join generate_series(1, 3) k on v_st[k] = a.student_id
         where a.session_id = v_id and a.is_active and a.teacher_status_code in ('CO_MAT', 'DI_MUON');
        perform pg_temp.claims('gv.cs9');
        set local role authenticated;
        perform app.save_homework_grading(v_id, v_hw);
        reset role;
      end if;

      perform pg_temp.claims('gv.cs9');
      set local role authenticated;
      if v_i = 4 then
        -- Kịch bản 10: buổi Kiểm tra chấm đủ (điểm tổng thang 10 + nhận xét), rồi điểm danh em 1 vắng có phép → đủ điều kiện thì tự Done (Q-252).
        select jsonb_agg(jsonb_build_object('student_id', a.student_id, 'total', 6 + k)),
               jsonb_agg(jsonb_build_object('student_id', a.student_id, 'comment', 'Làm bài cẩn thận, trình bày rõ.', 'improvement', 'Ôn lại phần số thực.'))
          into v_scores, v_notes
          from app.session_attendance a join generate_series(1, 3) k on v_st[k] = a.student_id
         where a.session_id = v_id and a.is_active and a.teacher_status_code in ('CO_MAT', 'DI_MUON');
        perform app.save_exam_grading(v_id, v_scores, v_notes);
        perform app.save_attendance_teacher(v_id, jsonb_build_array(jsonb_build_object('student_id', v_st[1], 'status_code', 'VANG_CO_PHEP')));
      else
        -- Nhận xét 9 tiêu chí (bộ CHUNG, migration 810), điểm 2–5 xoay vòng, kèm lời nhận xét.
        perform app.open_session_review(v_id);
        select jsonb_agg(jsonb_build_object('student_id', a.student_id, 'criterion_id', cr.criterion_id, 'state', 'DA_DANH_GIA',
                 'score', 2 + (v_i + k + cr.sort_order) % 4))
          into v_scores
          from app.session_attendance a join generate_series(1, 3) k on v_st[k] = a.student_id
          cross join app.session_review_criterion cr
         where a.session_id = v_id and a.is_active and a.teacher_status_code in ('CO_MAT', 'DI_MUON') and cr.session_id = v_id and cr.enabled;
        select jsonb_agg(jsonb_build_object('student_id', a.student_id, 'comment', 'Hiểu bài, tích cực phát biểu.', 'improvement', 'Làm đủ bài tập về nhà.'))
          into v_notes
          from app.session_attendance a where a.session_id = v_id and a.is_active and a.teacher_status_code in ('CO_MAT', 'DI_MUON');
        perform app.save_review_grading(v_id, '[]'::jsonb, v_scores, v_notes);
        -- Kịch bản 7 (S07, GV-07X): buổi gần nhất dừng sau nhận xét đủ cả lớp, KHÔNG ghi nội dung nên chưa Hoàn thành.
        -- Các buổi còn lại ghi nội dung SAU CÙNG (chọn Giao BTVN, R-V2-35) → đủ điều kiện thì tự Hoàn thành.
        if v_i < v_n then
          perform app.save_session_content(v_id, array['Chữa bài tập về nhà', 'Bài mới buổi ' || v_i, 'Luyện tập tại lớp'],
                                           'Làm bài ' || v_i || '.1 đến ' || v_i || '.5 trong phiếu.', null, null, true, 'GIAO');
        end if;
      end if;
      reset role;
      select status_code into v_status from app.class_session where id = v_id;
      if v_status <> 'DONE' and v_i not in (v_n) then
        raise notice 'seed-staging-gv-kich-ban: lớp B buổi % chưa Done: %', v_i, app.session_pending_reason(v_id);
      end if;
    end loop;
  exception when others then
    reset role;
    insert into kb_loi values ('lớp B tạo', sqlerrm);
  end;
end $$;

-- ========== Lớp C: kịch bản 9 (GV10b) lớp «Đã kết thúc» (Đã đóng) của gv.cs9 ==========
do $$
declare
  v_today date := pg_temp.vn_date(now());
  v_class uuid;
begin
  if exists (select from app.class where legacy_ref = 'SEED-KB-CS9-C') then
    raise notice 'seed-staging-gv-kich-ban: lớp C đã có, bỏ qua bước tạo.';
    return;
  end if;
  begin
    v_class := pg_temp.mkclass('SEED-KB-CS9-C', 'ANH', 'K07', v_today + 7, 2,
      jsonb_build_array(jsonb_build_object('weekday', extract(isodow from v_today + 7)::int, 'start_time', '20:00', 'end_time', '21:30', 'repeat_weeks', 1,
        'first_date', v_today + 7, 'teacher_id', pg_temp.uid('gv.cs9'))));
    perform pg_temp.claims('truongcs.cs9');
    set local role authenticated;
    perform app.transition_class(v_class, 'DA_DONG');
    reset role;
  exception when others then
    reset role;
    insert into kb_loi values ('lớp C tạo/đóng', sqlerrm);
  end;
end $$;

-- ========== Lớp D: kịch bản 9 (GV10b) lớp «Chưa khai giảng» (Đã duyệt, khai giảng sau hai tuần, chưa có buổi Hoàn thành) ==========
do $$
declare
  v_today date := pg_temp.vn_date(now());
begin
  if exists (select from app.class where legacy_ref = 'SEED-KB-CS9-D') then
    raise notice 'seed-staging-gv-kich-ban: lớp D đã có, bỏ qua bước tạo.';
    return;
  end if;
  begin
    perform pg_temp.mkclass('SEED-KB-CS9-D', 'ANH', 'K09', v_today + 14, 2,
      jsonb_build_array(jsonb_build_object('weekday', extract(isodow from v_today + 14)::int, 'start_time', '12:00', 'end_time', '13:30', 'repeat_weeks', 1,
        'first_date', v_today + 14, 'teacher_id', pg_temp.uid('gv.cs9'))));
  exception when others then
    reset role;
    insert into kb_loi values ('lớp D tạo', sqlerrm);
  end;
end $$;

-- ========== Kịch bản 13 (GV-15): phiếu test đầu vào giao gv.cs9 chấm, ở «Chờ giáo viên chấm» ==========
do $$
declare
  v_lead uuid; v_opp jsonb; v_test jsonb; v_id uuid;
  v_phone text := '09956' || lpad(((select count(*) from app.lead where parent_phone like '09956%') + 1)::text, 5, '0');
begin
  if exists (select from app.student_test where exam_name = '[KỊCH BẢN] Test đầu vào GV-15') then return; end if;
  begin
    -- Sale CS9 tạo lead giả, đưa lên C4C, tạo cơ hội, tạo phiếu test giao gv.cs9 chấm; bắt đầu test rồi nộp cho giáo viên (Chờ giáo viên chấm).
    perform pg_temp.claims('sale.cs9');
    set local role authenticated;
    v_lead := (app.create_lead(jsonb_build_object('parent_name', 'Chị Kịch Bản GV15 (giả)', 'parent_phone', v_phone,
               'student_name', 'Em Kịch Bản GV15', 'student_birth_year', 2013, -- allow-number: năm sinh giả
               'source_type_code', 'MARKETING', 'source_code', 'FACEBOOK_ADS', 'channel_code', 'FACEBOOK_ADS_LEAD_FORM')) ->> 'id')::uuid;
    perform app.change_lead_stage(v_lead, 'C4', 'C4C');
    v_opp := app.create_opportunity(v_lead);
    perform app.change_opportunity_stage((v_opp ->> 'id')::uuid, 'L5');
    v_test := app.create_student_test((v_opp ->> 'id')::uuid, jsonb_build_object(
      'scheduled_at', (now() + interval '1 hour')::text, -- allow-number: dữ liệu giả
      'subject_code', 'TOAN', 'grade_code', 'K08',
      'mode_code', (select c.code from app.catalog_item c where c.catalog_code = 'TEST_MODE' and c.is_active order by c.sort_order, c.code limit 1),
      'level_code', (select c.code from app.catalog_item c where c.catalog_code = 'TEST_LEVEL' and c.is_active order by c.sort_order, c.code limit 1),
      'exam_name', '[KỊCH BẢN] Test đầu vào GV-15', 'grader_id', pg_temp.uid('gv.cs9')));
    v_id := (v_test ->> 'id')::uuid;
    perform app.start_student_test(v_id);
    perform app.submit_student_test(v_id);
    reset role;
  exception when others then
    reset role;
    insert into kb_loi values ('GV-15 phiếu test', sqlerrm);
  end;
end $$;

-- ========== Kịch bản 11 (GV14c): yêu cầu hỗ trợ của gv.cs9 «Đã xử lý» có lời trả lời ==========
do $$
declare
  v_class uuid := (select id from app.class where legacy_ref = 'SEED-KB-CS9-B');
  v_student uuid; v_id uuid;
begin
  if v_class is null then return; end if;
  if exists (select from app.ticket where title = 'Xin thêm bản in đề kiểm tra chương 1 (kịch bản giả)') then return; end if;
  begin
    select a.student_id into v_student from app.session_attendance a where a.class_id = v_class and a.is_active order by a.created_at limit 1;
    perform pg_temp.claims('gv.cs9');
    set local role authenticated;
    v_id := (app.teacher_create_ticket(jsonb_build_object('title', 'Xin thêm bản in đề kiểm tra chương 1 (kịch bản giả)', 'description', 'Ticket kịch bản, dữ liệu giả.',
              'category_code', 'GV_06_02', 'class_id', v_class, 'student_id', v_student)) ->> 'id')::uuid;
    reset role;
    perform pg_temp.claims('cskh.cs9');
    set local role authenticated;
    perform app.assign_ticket(v_id, 'CSKH', pg_temp.uid('cskh.cs9'));
    perform app.change_ticket_status(v_id, 'DANG_XU_LY', 'Đang chuẩn bị bản in (giả).');
    -- Lời trả lời của người phụ trách, gửi giáo viên xem được (loại GIAO_VIEN, R-GV-25).
    perform app.add_ticket_note(v_id, 'Đã in thêm 20 bản đề, để ở quầy lễ tân CS9, thầy cô lấy trước giờ dạy (giả).', 'GIAO_VIEN');
    perform app.change_ticket_status(v_id, 'DA_XU_LY', 'Đã xử lý (giả).', null, 'Đã in và để ở quầy lễ tân (giả).');
    reset role;
  exception when others then
    reset role;
    insert into kb_loi values ('ticket đã xử lý', sqlerrm);
  end;
end $$;

-- ========== Lớp E «em vắng» (Chat 16/12 10:25, M-1612-SEED-VANG): kịch bản 14, 15 ==========
-- Ba buổi đã qua (hôm kia kia, hôm kia, hôm qua), ba em. Buổi 1 đủ bước, giao BTVN, Hoàn thành.
--  14  Gửi phụ huynh  Buổi 2 XONG đủ bước (điểm danh, chấm BTVN buổi 1, nhận xét, nội dung giao BTVN), em 3 VẮNG: dải xanh cho xuất,
--      em vắng hiện «Không có phiếu». Em 3 có mặt buổi 1 nên BTVN buổi 1 của em ấy để trạng thái đặt sẵn «Nộp sau» (mig 888).
--  15  mig 888        Buổi 3 đã điểm danh, CHƯA chấm BTVN buổi 2: em 2 VẮNG hôm nay mà có mặt buổi giao bài → đặt sẵn «Nộp sau», vẫn đếm vào
--      mẫu số; em 3 vắng buổi giao bài → «Không áp dụng» (R-GV-11).
do $$
declare
  v_today date := pg_temp.vn_date(now());
  v_first date := pg_temp.vn_date(now()) - 3;
  v_class uuid; v_slots jsonb; v_k integer; v_i integer; v_ids uuid[]; v_st uuid[] := '{}';
  v_att jsonb; v_hw jsonb; v_scores jsonb; v_notes jsonb; v_hw_max numeric; v_start time; v_status text;
begin
  if exists (select from app.class where legacy_ref = 'SEED-KB-CS9-E') then
    raise notice 'seed-staging-gv-kich-ban: lớp E đã có, bỏ qua bước tạo.';
    return;
  end if;
  begin
    v_hw_max := app.get_setting_numeric('homework_max_score');
    -- Khung 50 phút đầu tiên gv.cs9 còn trống (như lớp B, tránh chặn trùng giờ người dạy mig 808).
    select t.s into v_start
      from generate_series(timestamp '2000-01-01 00:00', timestamp '2000-01-01 23:00', interval '30 minutes') g (ts) -- allow-number: dải giờ giả
      cross join lateral (select g.ts::time as s, (g.ts + interval '50 minutes')::time as e) t -- allow-number: độ dài buổi giả
     where not exists (
       select from app.class_session b
        where (b.teacher_id = pg_temp.uid('gv.cs9') or b.assistant_id = pg_temp.uid('gv.cs9'))
          and b.status_code in ('NHAP', 'DA_CHOT', 'DONE')
          and b.session_date between v_first and v_first + 30 -- allow-number: dư cho các buổi lặp tuần của lớp E
          and b.start_time < t.e and t.s < b.end_time)
     order by t.s
     limit 1;
    if v_start is null then
      raise exception 'gv.cs9 không còn khung 50 phút trống nào từ % (không tạo được lớp E).', v_first;
    end if;
    select jsonb_agg(jsonb_build_object('weekday', extract(isodow from v_first + d)::int, 'start_time', to_char(v_start, 'HH24:MI'),
             'end_time', to_char(v_start + interval '50 minutes', 'HH24:MI'), -- allow-number: độ dài buổi giả
             'repeat_weeks', 1, 'first_date', v_first + d, 'teacher_id', pg_temp.uid('gv.cs9')) order by d)
      into v_slots from generate_series(0, 2) d;
    v_class := pg_temp.mkclass('SEED-KB-CS9-E', 'TOAN', 'K07', v_first, 6, v_slots);
    for v_k in 1..3 loop
      v_st := v_st || pg_temp.mkstudent('E', v_k, (array['Đỗ Kịch Bản Khang', 'Bùi Kịch Bản Lan', 'Đặng Kịch Bản Minh'])[v_k], 'TOAN', 'K07', v_class, v_first);
    end loop;

    select array_agg(id order by session_date, start_time) into v_ids from app.class_session
     where class_id = v_class and session_date < v_today and status_code in ('NHAP', 'DA_CHOT');
    if coalesce(cardinality(v_ids), 0) < 3 then
      raise exception 'lớp E chỉ có % buổi đã qua (cần 3).', coalesce(cardinality(v_ids), 0);
    end if;
    perform pg_temp.claims('cskh.cs9');
    set local role authenticated;
    for v_i in 1..3 loop perform app.close_session(v_ids[v_i]); end loop;
    reset role;
    update app.class_session set closed_at = (session_date + start_time)::timestamp at time zone 'Asia/Ho_Chi_Minh' - interval '90 minutes' where id = any (v_ids[1:3]);

    for v_i in 1..3 loop
      -- Điểm danh: buổi 2 em 3 vắng; buổi 3 em 2 vắng. Còn lại có mặt.
      select jsonb_agg(jsonb_build_object('student_id', v_st[k], 'status_code',
               case when (v_i = 2 and k = 3) or (v_i = 3 and k = 2) then 'VANG_KHONG_PHEP' else 'CO_MAT' end))
        into v_att from generate_series(1, 3) k;
      perform pg_temp.claims('gv.cs9');
      set local role authenticated;
      perform app.save_attendance_teacher(v_ids[v_i], v_att);
      reset role;
      -- Kịch bản 15: buổi 3 dừng sau điểm danh, chưa chấm BTVN buổi 2.
      continue when v_i = 3;

      -- Buổi 2 chấm BTVN buổi 1 cho em có mặt; em 3 (vắng hôm nay, có mặt buổi giao) để trạng thái đặt sẵn «Nộp sau».
      if v_i = 2 then
        select jsonb_agg(jsonb_build_object('student_id', a.student_id, 'status_code', 'DA_CHAM', 'score', v_hw_max * 0.85))
          into v_hw
          from app.session_attendance a
         where a.session_id = v_ids[v_i] and a.is_active and a.teacher_status_code in ('CO_MAT', 'DI_MUON');
        perform pg_temp.claims('gv.cs9');
        set local role authenticated;
        perform app.save_homework_grading(v_ids[v_i], v_hw);
        reset role;
      end if;

      perform pg_temp.claims('gv.cs9');
      set local role authenticated;
      perform app.open_session_review(v_ids[v_i]);
      select jsonb_agg(jsonb_build_object('student_id', a.student_id, 'criterion_id', cr.criterion_id, 'state', 'DA_DANH_GIA',
               'score', 2 + (v_i + cr.sort_order) % 4))
        into v_scores
        from app.session_attendance a cross join app.session_review_criterion cr
       where a.session_id = v_ids[v_i] and a.is_active and a.teacher_status_code in ('CO_MAT', 'DI_MUON')
         and cr.session_id = v_ids[v_i] and cr.enabled;
      select jsonb_agg(jsonb_build_object('student_id', a.student_id, 'comment', 'Hiểu bài, tích cực phát biểu.', 'improvement', 'Làm đủ bài tập về nhà.'))
        into v_notes
        from app.session_attendance a where a.session_id = v_ids[v_i] and a.is_active and a.teacher_status_code in ('CO_MAT', 'DI_MUON');
      perform app.save_review_grading(v_ids[v_i], '[]'::jsonb, v_scores, v_notes);
      perform app.save_session_content(v_ids[v_i], array['Chữa bài tập về nhà', 'Bài mới buổi ' || v_i, 'Luyện tập tại lớp'],
                                       'Làm bài ' || v_i || '.1 đến ' || v_i || '.5 trong phiếu.', null, null, true, 'GIAO');
      reset role;
      select status_code into v_status from app.class_session where id = v_ids[v_i];
      if v_status <> 'DONE' then
        raise notice 'seed-staging-gv-kich-ban: lớp E buổi % chưa Done: %', v_i, app.session_pending_reason(v_ids[v_i]);
      end if;
    end loop;
  exception when others then
    reset role;
    insert into kb_loi values ('lớp E tạo', sqlerrm);
  end;
end $$;

-- ========== Làm mới đồng hồ (mỗi lần chạy): kịch bản 1, 2, 3, 4, 5 trên lớp A ==========
do $$
declare
  v_now timestamptz := now();
  v_class uuid := (select id from app.class where legacy_ref = 'SEED-KB-CS9-A');
  v_branch uuid := (select id from app.branch where code = 'CS9');
  v_remind integer := app.get_setting_int('teacher_attendance_remind_minutes', v_branch)::integer;
  v_due integer := app.get_setting_int('teacher_attendance_due_minutes', v_branch)::integer;
  v_s record; v_start timestamptz; v_st uuid[];
begin
  if v_class is null then return; end if;
  begin
    -- Các buổi theo đồng hồ của CÙNG một giáo viên phải chồng giờ nhau (mỗi buổi cách nhau vài phút): tạm tắt chốt chặn trùng giờ giáo viên
    -- (R-LOP-08) khi dời giờ dữ liệu giả; bật lại ngay sau đó.
    set constraints all immediate; -- xả sự kiện trigger hoãn của các khối trước, nếu không ALTER TABLE báo «pending trigger events»
    alter table app.class_session disable trigger class_session_staff_clash_upd;
    for v_s in select id, session_no from app.class_session where class_id = v_class and session_no between 1 and 4 order by session_no loop
      -- Buổi 1 (S03): vừa tới giờ, còn trong cửa sổ «Đến giờ»: lùi nửa khoảng nhắc. Buổi 2 (S03a): giữa mốc nhắc và hạn: «Sắp hết hạn».
      -- Buổi 3 (S04): bắt đầu cách đây một khoảng, kéo dài tới sau hiện tại (đang diễn ra). Buổi 4 (S03c): chưa đến giờ, bắt đầu sau khoảng hai giờ.
      v_start := case v_s.session_no
        when 1 then v_now - make_interval(mins => v_remind / 2)
        when 2 then v_now - make_interval(mins => v_remind + (v_due - v_remind) / 2)
        when 3 then v_now - interval '30 minutes' -- allow-number: dữ liệu giả, buổi đã bắt đầu 30 phút
        else v_now + interval '2 hours' -- allow-number: dữ liệu giả, chưa đến giờ
      end;
      perform pg_temp.move_session(v_s.id, v_start, case v_s.session_no when 3 then 90 else 45 end); -- allow-number: độ dài buổi giả
    end loop;
    set constraints all immediate;
    alter table app.class_session enable trigger class_session_staff_clash_upd;
    -- Chốt danh sách lần đầu (CSKH); chốt rồi thì bỏ qua. Tính hạn điểm danh từ giờ học (kéo mốc chốt về trước giờ học).
    perform pg_temp.claims('cskh.cs9');
    set local role authenticated;
    for v_s in select id from app.class_session where class_id = v_class and session_no between 1 and 4 and status_code = 'NHAP' loop
      perform app.close_session(v_s.id);
    end loop;
    reset role;
    update app.class_session set closed_at = (session_date + start_time)::timestamp at time zone 'Asia/Ho_Chi_Minh' - interval '90 minutes'
     where class_id = v_class and session_no between 1 and 4 and status_code = 'DA_CHOT';
    -- Quay buổi 1, 2, 4 về «chưa điểm danh»; buổi 3 (đang diễn ra) điểm danh đủ.
    update app.session_attendance set teacher_status_code = null, teacher_marked_by = null, teacher_marked_at = null
     where session_id in (select id from app.class_session where class_id = v_class and session_no in (1, 2, 4));
    update app.class_session set attendance_done_at = null where class_id = v_class and session_no in (1, 2, 4);
    select array_agg(student_id order by created_at) into v_st from app.session_attendance
     where session_id = (select id from app.class_session where class_id = v_class and session_no = 3) and is_active;
    perform pg_temp.claims('gv.cs9');
    set local role authenticated;
    perform app.save_attendance_teacher((select id from app.class_session where class_id = v_class and session_no = 3),
      (select jsonb_agg(jsonb_build_object('student_id', s, 'status_code', 'CO_MAT')) from unnest(v_st) s));
    reset role;
    -- Kịch bản 4: em đầu của buổi 4 có phụ huynh báo xin nghỉ ốm (phía vận hành ghi «Vắng có phép», lý do «Xin nghỉ học», ghi chú gửi giáo viên).
    select array_agg(student_id order by created_at) into v_st from app.session_attendance
     where session_id = (select id from app.class_session where class_id = v_class and session_no = 4) and is_active;
    perform pg_temp.claims('cskh.cs9');
    set local role authenticated;
    perform app.set_attendance_ops((select id from app.class_session where class_id = v_class and session_no = 4),
      jsonb_build_array(jsonb_build_object('student_id', v_st[1], 'status_code', 'VANG_CO_PHEP', 'contact_reason_code', 'XIN_NGHI_HOC',
        'note', 'Phụ huynh báo em ốm, xin nghỉ buổi này (giả).')));
    reset role;
  exception when others then
    reset role;
    alter table app.class_session enable trigger class_session_staff_clash_upd;
    insert into kb_loi values ('làm mới đồng hồ', sqlerrm);
  end;
end $$;

-- Kịch bản 9 (phần giáo viên chưa phân lớp): in ra các giáo viên CS9 hiện không dạy lớp nào (chưa có khung giờ, chưa có buổi).
select 'giao_vien_cs9_chua_co_lop' as muc, count(*) as so_giao_vien,
       coalesce(string_agg(split_part(u.login_name, '@', 1), ', ' order by u.login_name) filter (where u.login_name like 'gvtap%'), '(không có tài khoản gvtap)') as tai_khoan_tap
  from app.user_account u
 where u.branch_id = (select id from app.branch where code = 'CS9') and exists (select from app.user_role r where r.user_id = u.id and r.role_code = 'TEACHER' and r.is_active)
   and not exists (select from app.class_session s where s.teacher_id = u.id)
   and not exists (select from app.class_slot sl where sl.teacher_id = u.id);

-- Kết quả (không in dữ liệu cá nhân): kịch bản → mã lớp, mã buổi, trạng thái; Ra soát tra thẳng theo bảng này.
create function pg_temp.kb_session(p_ref text, p_no integer) returns text language sql stable as $$
  select s.id::text || ' · ' || s.session_date || ' ' || s.start_time || ' · ' || s.status_code
    from app.class c join app.class_session s on s.class_id = c.id where c.legacy_ref = p_ref and s.session_no = p_no $$;
select * from (values
  (1, 'S03 đến giờ, chưa điểm danh', 'KB-A', pg_temp.kb_session('SEED-KB-CS9-A', 1)),
  (2, 'S03a sắp hết hạn', 'KB-A', pg_temp.kb_session('SEED-KB-CS9-A', 2)),
  (3, 'S03c chưa đến giờ có học sinh', 'KB-A', pg_temp.kb_session('SEED-KB-CS9-A', 4)),
  (4, 'S03b xin nghỉ ốm (vận hành ghi)', 'KB-A', pg_temp.kb_session('SEED-KB-CS9-A', 4)),
  (5, 'S04 đang diễn ra', 'KB-A', pg_temp.kb_session('SEED-KB-CS9-A', 3)),
  (6, 'S05 chặn (2/3 điểm danh)', 'KB-B', pg_temp.kb_session('SEED-KB-CS9-B', 6)),
  (7, 'S07 nhận xét đủ cả lớp', 'KB-B', pg_temp.kb_session('SEED-KB-CS9-B', 7)),
  (8, 'S09 BTVN Đã làm, Không làm', 'KB-B', pg_temp.kb_session('SEED-KB-CS9-B', 3)),
  (10, 'GV-07X kiểm tra chấm đủ', 'KB-B', pg_temp.kb_session('SEED-KB-CS9-B', 4)),
  (12, 'GV16 buổi Done cùng tháng', 'KB-B', pg_temp.kb_session('SEED-KB-CS9-B', 1)),
  (14, 'Gửi PH: buổi xong đủ bước, có em vắng', 'KB-E', pg_temp.kb_session('SEED-KB-CS9-E', 2)),
  (15, 'mig 888: em vắng, BTVN đặt sẵn Nộp sau', 'KB-E', pg_temp.kb_session('SEED-KB-CS9-E', 3))) k (kich_ban, y_nghia, lop, buoi)
order by 1;
select 'GV10b lớp C, D' as muc, (select status_code from app.class where legacy_ref = 'SEED-KB-CS9-C') as lop_c_da_ket_thuc,
       (select status_code from app.class where legacy_ref = 'SEED-KB-CS9-D') as lop_d_chua_khai_giang;
select 'GV-15 phiếu test' as muc, t.code as ma_phieu, t.status_code from app.student_test t where t.exam_name = '[KỊCH BẢN] Test đầu vào GV-15';
select 'GV14c ticket' as muc, count(*) as so_ticket, count(*) filter (where status_code = 'DA_XU_LY') as da_xu_ly from app.ticket where title like '%(kịch bản giả)';
select 'GV16 buổi Done tháng này, lớp B' as muc, count(*) as so_buoi from app.class_session s join app.class c on c.id = s.class_id
 where c.legacy_ref = 'SEED-KB-CS9-B' and s.status_code = 'DONE' and date_trunc('month', s.session_date) = date_trunc('month', pg_temp.vn_date(now()));
select coalesce(string_agg(muc || ': ' || loi, ' | '), '') as loi, count(*) > 0 as co_loi from kb_loi \gset
commit;
\if :co_loi
\echo 'seed-staging-gv-kich-ban: CÓ LỖI (phần khác đã nạp):' :'loi'
select 1 / 0 as bao_loi_cho_buoc_deploy;
\endif
