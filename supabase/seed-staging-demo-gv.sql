-- Dữ liệu GIẢ để DEMO các màn mới (B-30-09, B-30-13; demo 01/12/2026) CHỈ trên hmt-staging: cổng Giáo viên (Buổi dạy, Báo cáo, Lớp học,
-- hồ sơ học sinh, Hỗ trợ) và CRM Buổi học có nhãn. Mỗi CƠ SỞ một bộ, theo bảng cấu hình `cfg` ngay dưới (không viết cứng ngoài bảng):
--   CS9 Thử nghiệm: giáo viên gvtap2.cs9, dạy thay gvtap3.cs9, trợ giảng tg.cs9, quản lý truongcs.cs9, CSKH cskh.cs9; lớp A Toán K08 CB.
--   (Bỏ từ 23/12/2026, chỉ còn CS9.) CS2 Đỗ Quang: giáo viên gvtap1.cs2, dạy thay gvtap3.cs2, quản lý ql.cs2, CSKH cskh1.cs2 (không trợ giảng); lớp A Toán K09 NC 30 buổi,
--     19 buổi đã qua (đếm lùi bỏ ngày nghỉ lễ) nên buổi hôm nay là «Buổi 20/30» như canvas GV2.
-- Từ 14/12/2026 (C-1412-DEMO-CS4) bộ CS4 chuyển sang CS2 Đỗ Quang: CS4 Hà Đông dành cho thử nạp dữ liệu thật, không để dữ liệu giả mọc lại.
-- Mỗi bộ (CS = mã cơ sở):
--   Lớp A «lịch sử», 16:00–17:30 hằng ngày, 6 em: mọi buổi đã qua trừ 2 buổi gần nhất Done đủ (điểm danh có vắng, đi muộn; 9 tiêu chí;
--     nội dung, BTVN; chấm BTVN buổi trước có Không làm, Làm chưa xong, một bài Nộp sau để treo → nhãn «BTVN treo»), buổi thứ 10 là buổi
--     KIỂM TRA có điểm; trừ 2 buổi Done sau cùng, các buổi Done đã xuất báo cáo lớp; buổi 7 và 15 Trễ hạn, còn lại Đúng hạn. Hai buổi gần
--     nhất để dở: «Quá hạn», «Lệch điểm danh», «Chưa điểm danh». Một em vắng hai buổi liên tiếp, một em điểm nhận xét giảm.
--   Lớp B «trong ngày» Tiếng Anh K07, 6 khung mỗi ngày (08:00–20:50) trong 7 ngày từ hôm nay, 3 em: lúc demo hầu như luôn có buổi
--     «Đang diễn ra»; buổi đã qua trong ngày hiện «Chưa điểm danh», «Còn thiếu». Khung 13:30 hôm nay và 08:00 ngày mai do giáo viên
--     dạy thay của bộ dạy → nhãn «Dạy thay».
--   7 ticket giáo viên (Hỗ trợ) đủ 7 trạng thái: Mới, Đã giao, Đang xử lý (Khẩn), Chờ thông tin, Đã xử lý, Đã đóng, Đã huỷ.
-- Đi bằng HÀM NGHIỆP VỤ với claims giả của đúng vai (như seed-staging-gv.sql). Ngoại lệ, có chú thích tại chỗ: (1) đặt buổi thứ 10 là
--   buổi Kiểm tra (không có hàm cho buổi quá khứ: duyệt yêu cầu buổi chặn ngày đã qua); (2) dời các mốc giờ (lúc chốt, đóng dấu
--   Đúng/Trễ hạn, giờ xong từng việc, lúc xuất báo cáo lớp) về giờ hợp lý quanh buổi, vì hàm thật ghi now() lúc nạp. Chỉ sửa dòng của bộ.
-- Tên và SĐT giả hoàn toàn (dải 0995 4xxxxx, đuôi «(giả)»). KHÔNG DỮ LIỆU THẬT.
-- Chạy lại được: cơ sở nào ĐÃ CÓ bộ (legacy_ref SEED-DEMO-yyMMdd-CS-…, bất kỳ ngày nào) hoặc thiếu tài khoản thì bỏ qua cơ sở đó,
--   nên mỗi cơ sở chỉ có MỘT bộ: lượt deploy đầu tạo bộ, các lượt sau không chồng thêm lớp cùng giáo viên, cùng khung giờ (RS-30-40 (3)).
--   Bộ không đổi ngày theo lượt deploy: «Buổi 20» là buổi của ngày tạo bộ. Muốn làm mới bộ thì cần việc riêng (Chat giao), file này không xoá dữ liệu.
-- Một cơ sở lỗi không kéo cơ sở khác; mục Lớp B và Ticket lỗi thì chỉ bỏ mục đó. Có lỗi thì cuối file thoát mã lỗi (bước deploy cảnh báo).
-- Chỉ deploy-staging.yml chạy (sau seed-staging-gv.sql). KHÔNG phải migration nên bản chạy thật không bao giờ có; thêm khoá: DB phải có dòng STAGING.
\set ON_ERROR_STOP on
select not exists (select from app.deployment_env where env_code = 'STAGING') as not_staging \gset
\if :not_staging
\echo 'seed-staging-demo-gv: DB không có khoá môi trường STAGING, bỏ qua.'
\quit
\endif

begin;
-- Bảng cấu hình theo cơ sở. Thêm cơ sở: thêm một dòng (tài khoản tập của cơ sở đó phải có trên staging).
create temp table cfg (
  branch text primary key, gv text not null, gv_sub text not null, ta text, ql text not null, cskh text not null,
  subject text not null, grade text not null, class_type text not null, past_sessions integer not null, total integer not null,
  failed text
) on commit drop;
-- past_sessions: số buổi đã qua tính tới hôm qua (đếm lùi, bỏ ngày nghỉ lễ của cơ sở); CS2 19 buổi → hôm nay là «Buổi 20/30» như canvas GV2.
insert into cfg (branch, gv, gv_sub, ta, ql, cskh, subject, grade, class_type, past_sessions, total) values
  ('CS9', 'gvtap2.cs9', 'gvtap3.cs9', 'tg.cs9', 'truongcs.cs9', 'cskh.cs9', 'TOAN', 'K08', 'CB', 22, 40);
-- 23/12/2026 (Chat): bỏ bộ CS2. CS1, CS2, CS4, CS5 trên staging dành cho tập nạp dữ liệu thật; bộ giả mọc lại sau mỗi lần dọn và lẫn vào bảng đối từng dòng.
grant all on cfg to public;

create function pg_temp.login(p text) returns text language sql immutable as $$ select p || '@thu.hoamatoan.invalid' $$;
create function pg_temp.tag() returns text language sql stable as $$ select to_char(now() at time zone 'Asia/Ho_Chi_Minh', 'YYMMDD') $$;
create function pg_temp.claims(p_login text) returns void language plpgsql security definer as $$
declare v_id uuid; v_result jsonb;
begin
  select id into v_id from app.user_account where login_name = pg_temp.login(p_login);
  v_result := app.custom_access_token_hook(jsonb_build_object('user_id', v_id, 'claims', jsonb_build_object('sub', v_id, 'role', 'authenticated', 'aal', 'aal1')));
  perform set_config('request.jwt.claims', (v_result -> 'claims')::text, true);
end $$;
create function pg_temp.uid(p_login text) returns uuid language sql stable security definer as $$
  select id from app.user_account where login_name = pg_temp.login(p_login) $$;
-- Giờ bắt đầu, kết thúc (theo giờ Việt Nam) của một buổi.
create function pg_temp.starts(p_id uuid) returns timestamptz language sql stable security definer as $$
  select (session_date + start_time)::timestamp at time zone 'Asia/Ho_Chi_Minh' from app.class_session where id = p_id $$;
create function pg_temp.ends(p_id uuid) returns timestamptz language sql stable security definer as $$
  select (session_date + end_time)::timestamp at time zone 'Asia/Ho_Chi_Minh' from app.class_session where id = p_id $$;
-- Tạo lớp qua hàm thật và duyệt (Quản lý cơ sở), trả id lớp.
create function pg_temp.mkclass(p_ql text, p_branch text, p_ref text, p_subject text, p_grade text, p_type text, p_first date, p_total integer, p_slots jsonb)
returns uuid language plpgsql as $$
declare v uuid;
begin
  perform pg_temp.claims(p_ql);
  set local role authenticated;
  v := (app.create_class(jsonb_build_object('branch_id', (select id from app.branch where code = p_branch), 'year_code', '2627',
         'subject_code', p_subject, 'grade_code', p_grade, 'class_type_code', p_type, 'level_code', 'A', 'max_students', 0,
         'start_date', p_first, 'total_sessions', p_total, 'legacy_ref', p_ref, 'slots', p_slots)) ->> 'id')::uuid;
  perform app.transition_class(v, 'DA_TRINH');
  perform app.transition_class(v, 'DA_XAC_NHAN');
  perform app.transition_class(v, 'DA_DUYET');
  reset role;
  return v;
end $$;
-- Phụ huynh, học sinh, ghi danh giả (lùi ngày tạo 60 ngày để vào danh sách buổi cũ, R-GIO-02), giờ đầu kỳ, xếp lớp (CSKH). Trả id học sinh.
create function pg_temp.mkstudent(p_cskh text, p_branch text, p_tag text, p_seq integer, p_name text, p_subject text, p_grade text, p_class uuid,
                                  p_first date, p_hours numeric)
returns uuid language plpgsql as $$
declare v_branch uuid := (select id from app.branch where code = p_branch); v_parent uuid; v_student uuid; v_enrollment uuid;
begin
  insert into app.parent (code, full_name, phone, branch_id)
  values ('PHDM' || p_tag || p_seq, 'Phụ huynh demo ' || p_seq || ' (giả)',
          '09954' || lpad(((select count(*) from app.parent where code like 'PHDM%') + 1)::text, 5, '0'), v_branch)
  returning id into v_parent;
  insert into app.student (code, parent_id, full_name, birth_year, branch_id, grade)
  values ('HSDM' || p_tag || p_seq, v_parent, p_name || ' (giả)', 2013, v_branch, substring(p_grade from 2)::int)
  returning id into v_student;
  insert into app.enrollment (code, student_id, parent_id, branch_id, subject_code)
  values ('GDDM' || p_tag || p_seq, v_student, v_parent, v_branch, p_subject) returning id into v_enrollment;
  alter table app.enrollment disable trigger enrollment_fill_standard;
  update app.enrollment set created_at = now() - interval '60 days' where id = v_enrollment;
  alter table app.enrollment enable trigger enrollment_fill_standard;
  perform app.add_opening_hours(v_enrollment, p_hours, 'DOT-DEMO');
  perform pg_temp.claims(p_cskh);
  set local role authenticated;
  perform app.assign_enrollment_class(v_enrollment, p_class, p_first);
  reset role;
  return v_student;
end $$;
grant execute on all functions in schema pg_temp to public;

-- Bỏ cơ sở thiếu tài khoản tập hoặc đã có bộ (bất kỳ ngày nào: không tạo bộ thứ hai chồng giờ giáo viên).
do $$
declare c record; v_missing text;
begin
  for c in select * from cfg loop
    select string_agg(l, ', ') into v_missing
      from unnest(array[c.gv, c.gv_sub, c.ta, c.ql, c.cskh]) l
     where l is not null and pg_temp.uid(l) is null;
    if v_missing is not null then
      raise notice 'seed-staging-demo-gv: % thiếu tài khoản (%), bỏ qua cơ sở này.', c.branch, v_missing;
      delete from cfg where branch = c.branch;
    -- «______» = 6 ký tự yyMMdd của ngày tạo bộ.
    elsif exists (select from app.class where legacy_ref like 'SEED-DEMO-______-' || c.branch || '-%') then
      raise notice 'seed-staging-demo-gv: % đã có bộ demo (%), bỏ qua.', c.branch,
        (select string_agg(distinct substr(legacy_ref, 11, 6), ', ') from app.class where legacy_ref like 'SEED-DEMO-______-' || c.branch || '-%'); -- allow-number: cắt yyMMdd sau «SEED-DEMO-»
      delete from cfg where branch = c.branch;
    end if;
  end loop;
end $$;

insert into app.feature_flag (module_code, branch_id, enabled)
select m, b.id, true from app.branch b join cfg on cfg.branch = b.code, unnest(array['VAN_HANH_LOP', 'AFTERSALE']) m
on conflict (module_code, branch_id) do update set enabled = true;

-- ========== Lớp A «lịch sử» (mỗi cơ sở) ==========
do $$
declare
  c record;
  v_today date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
  v_first date;
  v_tag text;
  v_hours integer;
  v_names text[] := array['Nguyễn Demo An', 'Trần Demo Bình', 'Lê Demo Chi', 'Phạm Demo Dũng', 'Hoàng Demo Giang', 'Vũ Demo Hà'];
  v_class uuid; v_slots jsonb; v_st uuid[]; v_ids uuid[]; v_id uuid; v_n integer; v_i integer; v_k integer;
  v_att jsonb; v_hw jsonb; v_scores jsonb; v_notes jsonb; v_status text;
begin
  for c in select * from cfg order by branch loop
    begin
      -- Ngày khai giảng: lùi đúng past_sessions ngày học (bỏ ngày nghỉ lễ đang bật của cơ sở hoặc của mọi cơ sở).
      select min(d) into v_first
        from (select d from generate_series(v_today - c.past_sessions - 30, v_today - 1, interval '1 day') g (d)
               where not exists (select from app.holiday h where h.holiday_date = g.d::date and h.is_active
                                   and (h.branch_id is null or h.branch_id = (select id from app.branch where code = c.branch)))
               order by d desc limit c.past_sessions) x;
      v_tag := pg_temp.tag() || c.branch || 'A';
      v_hours := app.get_setting_int('teacher_session_complete_hours', (select id from app.branch where code = c.branch))::integer;
      v_st := '{}';
      select jsonb_agg(jsonb_build_object('weekday', extract(isodow from v_first + d)::int, 'start_time', '16:00', 'end_time', '17:30',
               'repeat_weeks', 1, 'first_date', v_first + d, 'teacher_id', pg_temp.uid(c.gv),
               'assistant_id', case when c.ta is not null then pg_temp.uid(c.ta) end) order by d)
        into v_slots from generate_series(0, 6) d;
      v_class := pg_temp.mkclass(c.ql, c.branch, 'SEED-DEMO-' || pg_temp.tag() || '-' || c.branch || '-A', c.subject, c.grade, c.class_type,
                                 v_first, c.total, v_slots);
      for v_k in 1..6 loop
        v_st := v_st || pg_temp.mkstudent(c.cskh, c.branch, v_tag, v_k, v_names[v_k], c.subject, c.grade, v_class, v_first, 40);
      end loop;

      -- Buổi đã qua: chốt hết (tự chốt không chừa buổi cũ). Mọi buổi trừ 2 buổi cuối làm đủ tới Done; 2 buổi cuối để dở.
      select array_agg(id order by session_date, start_time) into v_ids from app.class_session
       where class_id = v_class and session_date < v_today and status_code in ('NHAP', 'DA_CHOT');
      v_n := coalesce(cardinality(v_ids), 0);
      -- Buổi thứ 10 là buổi Kiểm tra: đặt loại trước khi chốt (trigger tự đặt review_form = DIEM). Không có hàm cho buổi quá khứ.
      if v_n >= 12 then
        update app.class_session set type_code = 'KIEM_TRA' where id = v_ids[10];
      end if;
      perform pg_temp.claims(c.cskh);
      set local role authenticated;
      for v_i in 1..v_n loop
        perform app.close_session(v_ids[v_i]);
      end loop;
      reset role;
      -- Lúc chốt dời về 90 phút trước giờ học (như tự chốt); để nguyên now() thì hạn điểm danh tính từ lúc chốt muộn (R-GV-16).
      update app.class_session set closed_at = pg_temp.starts(id) - interval '90 minutes' where id = any (v_ids);
      if v_n >= 12 then
        perform pg_temp.claims(c.ql);
        set local role authenticated;
        perform app.set_exam_config(v_ids[10], 'Chương 1: số hữu tỉ, số thực', 10, 'TONG');
        reset role;
      end if;

      for v_i in 1..v_n loop
        v_id := v_ids[v_i];
        -- Điểm danh: em 6 vắng có phép buổi 4, 11; em 5 đi muộn mỗi 6 buổi; em 4 vắng không phép hai buổi liên tiếp (n-3, n-2).
        select jsonb_agg(jsonb_build_object('student_id', v_st[k], 'status_code',
                 case when k = 6 and v_i in (4, 11) then 'VANG_CO_PHEP'
                      when k = 4 and v_i in (v_n - 3, v_n - 2) then 'VANG_KHONG_PHEP'
                      when k = 5 and v_i % 6 = 0 then 'DI_MUON' else 'CO_MAT' end)) into v_att
          from generate_series(1, 6) k
         where not (v_i = v_n and k in (5, 6)) -- buổi gần nhất: còn hai em chưa điểm danh («Chưa điểm danh»)
           -- Buổi kiểm tra không đòi nội dung nên đủ điểm danh là có thể tự Done: chừa em 1 tới sau khi chấm xong.
           and not (v_i = 10 and v_n >= 12 and k = 1);
        perform pg_temp.claims(c.gv);
        set local role authenticated;
        perform app.save_attendance_teacher(v_id, v_att);
        reset role;
        continue when v_i > v_n - 2;
        continue when (select status_code from app.class_session where id = v_id) = 'DONE';

        -- Chấm BTVN buổi trước (buổi trước có giao): em có mặt; em 3 Không làm mỗi 5 buổi; em 5 Làm chưa xong mỗi 4 buổi;
        -- em 2 Nộp sau ở buổi n-3 và không cập nhật → «BTVN treo».
        if app.homework_progress(v_id) ->> 'state' = 'CAN_CHAM' then
          select jsonb_agg(jsonb_build_object('student_id', a.student_id, 'status_code', s.code,
                   'score', case when s.code in ('DA_CHAM', 'LAM_CHUA_XONG') then case when s.code = 'LAM_CHUA_XONG' then 2 else 3 + (v_i + k) % 3 end end))
            into v_hw
            from app.session_attendance a
            join generate_series(1, 6) k on v_st[k] = a.student_id
            cross join lateral (select case when k = 2 and v_i = v_n - 3 then 'NOP_SAU'
                                            when k = 3 and v_i % 5 = 0 then 'KHONG_LAM'
                                            when k = 5 and v_i % 4 = 0 then 'LAM_CHUA_XONG' else 'DA_CHAM' end as code) s
           where a.session_id = v_id and a.is_active and a.teacher_status_code in ('CO_MAT', 'DI_MUON');
          perform pg_temp.claims(c.gv);
          set local role authenticated;
          perform app.save_homework_grading(v_id, v_hw);
          reset role;
        end if;

        perform pg_temp.claims(c.gv);
        set local role authenticated;
        if v_i = 10 and v_n >= 12 then
          -- Buổi kiểm tra: điểm tổng thang 10, lời nhận xét; không cần dòng nội dung (Q-252).
          select jsonb_agg(jsonb_build_object('student_id', a.student_id, 'total', 5 + (k * 3) % 5)),
                 jsonb_agg(jsonb_build_object('student_id', a.student_id, 'comment', 'Làm bài cẩn thận, trình bày rõ.', 'improvement', 'Ôn lại phần số thực.'))
            into v_scores, v_notes
            from app.session_attendance a join generate_series(1, 6) k on v_st[k] = a.student_id
           where a.session_id = v_id and a.is_active and a.teacher_status_code in ('CO_MAT', 'DI_MUON');
          perform app.save_exam_grading(v_id, v_scores, v_notes);
          -- Em 1 vắng có phép buổi kiểm tra (không cần điểm): điểm danh sau cùng → đủ điều kiện thì tự Done.
          perform app.save_attendance_teacher(v_id, jsonb_build_array(jsonb_build_object('student_id', v_st[1], 'status_code', 'VANG_CO_PHEP')));
        else
          -- 9 tiêu chí: điểm 2–5 xoay vòng; em 3 điểm thấp dần ở các buổi cuối (điểm trung bình giảm).
          perform app.open_session_review(v_id);
          select jsonb_agg(jsonb_build_object('student_id', a.student_id, 'criterion_id', cr.criterion_id, 'state', 'DA_DANH_GIA',
                   'score', case when k = 3 and v_i > v_n - 6 then 2 else 2 + (v_i + k + cr.sort_order) % 4 end))
            into v_scores
            from app.session_attendance a join generate_series(1, 6) k on v_st[k] = a.student_id
            cross join app.session_review_criterion cr
           where a.session_id = v_id and a.is_active and a.teacher_status_code in ('CO_MAT', 'DI_MUON')
             and cr.session_id = v_id and cr.enabled;
          select jsonb_agg(jsonb_build_object('student_id', a.student_id,
                   'comment', case when k = 3 and v_i > v_n - 6 then 'Chưa tập trung, cần nhắc nhiều.' else 'Hiểu bài, tích cực phát biểu.' end,
                   'improvement', 'Làm đủ bài tập về nhà.'))
            into v_notes
            from app.session_attendance a join generate_series(1, 6) k on v_st[k] = a.student_id
           where a.session_id = v_id and a.is_active and a.teacher_status_code in ('CO_MAT', 'DI_MUON');
          perform app.save_review_grading(v_id, '[]'::jsonb, v_scores, v_notes);
          -- Nội dung buổi ghi SAU CÙNG: đủ điều kiện là buổi tự Done ngay.
          perform app.save_session_content(v_id, array['Chữa bài tập về nhà', 'Bài mới buổi ' || v_i, 'Luyện tập tại lớp'],
                                           'Làm bài ' || v_i || '.1 đến ' || v_i || '.5 trong phiếu.', null,
                                           case when v_i % 3 = 0 then 'Lớp học sôi nổi, đa số làm bài tốt.' end);
        end if;
        -- Xuất báo cáo lớp (cờ buổi) trừ 2 buổi Done sau cùng → hai buổi đó «Chưa xuất báo cáo lớp».
        if v_i <= v_n - 4 then
          perform app.mark_class_report_exported(v_id);
        end if;
        reset role;

        select status_code into v_status from app.class_session where id = v_id;
        if v_status <> 'DONE' then
          raise notice 'seed-staging-demo-gv: % buổi % chưa Done: %', c.branch, v_i, app.session_pending_reason(v_id);
          continue;
        end if;
        -- Dời mốc giờ về quanh buổi (hàm thật ghi now() lúc nạp). Buổi 7 và 15 Trễ hạn 3,5 giờ; còn lại Đúng hạn (xong 2 giờ sau giờ học).
        update app.class_session s
           set attendance_done_at = pg_temp.starts(s.id) + interval '10 minutes',
               review_done_at = case when review_done_at is not null then pg_temp.ends(s.id) + interval '1 hour' end,
               homework_done_at = case when homework_done_at is not null then pg_temp.ends(s.id) + interval '1 hour' end,
               completion_stamped_at = case when v_i in (7, 15) then pg_temp.ends(s.id) + make_interval(hours => v_hours) + interval '210 minutes'
                                            else pg_temp.ends(s.id) + interval '2 hours' end,
               completion_late = v_i in (7, 15),
               completion_late_hours = case when v_i in (7, 15) then 3.5 else 0 end
         where s.id = v_id;
        if v_i <= v_n - 4 then
          update app.session_class_report set last_exported_at = pg_temp.ends(session_id) + interval '3 hours' where session_id = v_id;
          update app.session_class_report_export set exported_at = pg_temp.ends(session_id) + interval '3 hours' where session_id = v_id;
          update app.class_session set parent_sent_at = pg_temp.ends(id) + interval '3 hours' where id = v_id;
        end if;
      end loop;

      -- Buổi áp chót: một em cột vận hành khác cột giáo viên → «Lệch điểm danh» (cùng «Quá hạn»).
      if v_n >= 2 then
        perform pg_temp.claims(c.cskh);
        set local role authenticated;
        perform app.set_attendance_ops(v_ids[v_n - 1], jsonb_build_array(jsonb_build_object('student_id', v_st[1], 'status_code', 'VANG_KHONG_PHEP',
          'contact_reason_code', null, 'note', 'Phụ huynh báo em nghỉ (giả).')));
        reset role;
      end if;
    exception when others then
      reset role;
      raise notice 'seed-staging-demo-gv: LỖI lớp A %: %', c.branch, sqlerrm;
      update cfg set failed = 'Lớp A: ' || sqlerrm where branch = c.branch;
    end;
  end loop;
end $$;

-- ========== Lớp B «trong ngày» và Dạy thay (mỗi cơ sở) ==========
do $$
declare
  c record;
  v_today date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
  v_class uuid; v_slots jsonb; v_k integer; v_sub uuid;
begin
  for c in select * from cfg where failed is null order by branch loop
    begin
      select jsonb_agg(jsonb_build_object('weekday', extract(isodow from v_today + d)::int, 'start_time', t.s, 'end_time', t.e,
               'repeat_weeks', 1, 'first_date', v_today + d, 'teacher_id', pg_temp.uid(c.gv)) order by d, t.s)
        into v_slots
        from generate_series(0, 6) d
       cross join (values ('08:00', '09:30'), ('09:40', '11:10'), ('11:20', '12:50'), ('13:30', '15:00'), ('17:40', '19:10'), ('19:20', '20:50')) t (s, e);
      v_class := pg_temp.mkclass(c.ql, c.branch, 'SEED-DEMO-' || pg_temp.tag() || '-' || c.branch || '-B', 'ANH', 'K07', 'CB', v_today, 42, v_slots);
      for v_k in 1..3 loop
        perform pg_temp.mkstudent(c.cskh, c.branch, pg_temp.tag() || c.branch || 'B', v_k, (array['Đỗ Demo Khánh', 'Bùi Demo Lan', 'Đặng Demo Minh'])[v_k],
                                  'ANH', 'K07', v_class, v_today, 10);
      end loop;
      -- Dạy thay: khung 13:30 hôm nay và khung 08:00 ngày mai do giáo viên dạy thay của bộ (đổi giáo viên một buổi, R-LOP-11).
      perform pg_temp.claims(c.ql);
      set local role authenticated;
      for v_sub in select id from app.class_session
                    where class_id = v_class and status_code = 'NHAP'
                      and ((session_date = v_today and start_time = '13:30') or (session_date = v_today + 1 and start_time = '08:00')) loop
        perform app.change_session_staff(v_sub, pg_temp.uid(c.gv_sub), null);
      end loop;
      -- Chốt sẵn buổi hôm nay đã tới giờ (tự chốt chạy mỗi 30 phút sẽ chốt tiếp các buổi sau).
      perform pg_temp.claims(c.cskh);
      for v_sub in select id from app.class_session
                    where class_id = v_class and status_code = 'NHAP' and session_date = v_today
                      and (session_date + start_time)::timestamp at time zone 'Asia/Ho_Chi_Minh' <= now() + interval '2 hours' loop
        perform app.close_session(v_sub);
      end loop;
      reset role;
      update app.class_session set closed_at = pg_temp.starts(id) - interval '90 minutes'
       where class_id = v_class and status_code = 'DA_CHOT' and closed_at is not null;
    exception when others then
      reset role;
      raise notice 'seed-staging-demo-gv: LỖI lớp B %: %', c.branch, sqlerrm;
      update cfg set failed = 'Lớp B: ' || sqlerrm where branch = c.branch;
    end;
  end loop;
end $$;

-- ========== 7 ticket giáo viên (Hỗ trợ, mỗi cơ sở) ==========
do $$
declare
  c record;
  v_class uuid;
  v_st uuid[];
  r record;
  v_id uuid;
begin
  for c in select * from cfg order by branch loop
    v_class := (select id from app.class where legacy_ref = 'SEED-DEMO-' || pg_temp.tag() || '-' || c.branch || '-A');
    continue when v_class is null;
    begin
      -- Học sinh đang trong lớp: có dòng đang hiệu lực ở buổi gần nhất của lớp A.
      select array_agg(distinct sa.student_id) into v_st
        from app.session_attendance sa
       where sa.session_id = (select id from app.class_session where class_id = v_class and status_code = 'DA_CHOT' order by session_date desc limit 1)
         and sa.is_active;
      for r in select * from (values
          (1, 'GV_06_01', 'Máy chiếu phòng học không lên hình', 'MOI'),
          (2, 'GV_01_10', 'Nhờ liên hệ phụ huynh em vắng hai buổi liên tiếp', 'DA_GIAO'),
          (3, 'GV_01_08', 'Em bị đau bụng trong giờ học, cần báo phụ huynh ngay', 'DANG_XU_LY'),
          (4, 'GV_01_05', 'Em nghỉ nhiều buổi, nhờ kiểm tra lý do', 'CHO_THONG_TIN'),
          (5, 'GV_06_02', 'Xin thêm bản in đề kiểm tra chương 1', 'DA_XU_LY'),
          (6, 'GV_01_01', 'Em học chậm, đề nghị kèm thêm', 'DA_DONG'),
          (7, 'GV_01_04', 'Đề nghị chuyển em sang lớp trình độ phù hợp', 'DA_HUY')) v (n, category, title, target) loop
        perform pg_temp.claims(c.gv);
        set local role authenticated;
        v_id := (app.teacher_create_ticket(jsonb_build_object('title', r.title || ' (giả)', 'description', 'Ticket demo, dữ liệu giả.',
                  'category_code', r.category, 'class_id', v_class, 'student_id', v_st[1 + (r.n % cardinality(v_st))])) ->> 'id')::uuid;
        -- CSKH xử lý theo đúng chuỗi chuyển trạng thái (change_ticket_status, migration 157).
        perform pg_temp.claims(c.cskh);
        if r.target = 'DA_HUY' then
          perform app.change_ticket_status(v_id, 'DA_HUY', 'Phụ huynh không đồng ý chuyển lớp (giả).');
        elsif r.target <> 'MOI' then
          perform app.assign_ticket(v_id, 'CSKH', pg_temp.uid(c.cskh));
          if r.target in ('DANG_XU_LY', 'CHO_THONG_TIN', 'DA_XU_LY', 'DA_DONG') then
            perform app.change_ticket_status(v_id, 'DANG_XU_LY', 'Đang liên hệ (giả).');
          end if;
          if r.target = 'CHO_THONG_TIN' then
            perform app.change_ticket_status(v_id, 'CHO_THONG_TIN', 'Chờ phụ huynh trả lời (giả).');
          end if;
          if r.target in ('DA_XU_LY', 'DA_DONG') then
            perform app.change_ticket_status(v_id, 'DA_XU_LY', 'Đã xử lý (giả).', null, 'Đã sắp xếp xong (giả).');
          end if;
          if r.target = 'DA_DONG' then
            perform app.change_ticket_status(v_id, 'DA_DONG', 'Giáo viên xác nhận ổn (giả).');
          end if;
        end if;
        reset role;
      end loop;
    exception when others then
      reset role;
      raise notice 'seed-staging-demo-gv: LỖI ticket %: %', c.branch, sqlerrm;
      update cfg set failed = coalesce(failed || '; ', '') || 'Ticket: ' || sqlerrm where branch = c.branch;
    end;
  end loop;
end $$;

-- Kết quả (không in dữ liệu cá nhân): số buổi theo trạng thái mỗi lớp, nhãn đếm theo mã mỗi cơ sở, số ticket theo trạng thái.
select c.legacy_ref as lop, s.status_code, count(*) as so_buoi
  from app.class c join app.class_session s on s.class_id = c.id
 where c.legacy_ref like 'SEED-DEMO-' || pg_temp.tag() || '-%'
 group by 1, 2 order by 1, 2;
-- Tính nhãn bằng claims Quản lý của từng cơ sở (hàm nhãn đọc tham số theo quyền người gọi).
create function pg_temp.labels_of(p_branch text) returns table (nhan text, so_buoi bigint) language plpgsql as $$
begin
  perform pg_temp.claims((select ql from cfg where branch = p_branch));
  return query
    select l.code, count(*)
      from app.class c join app.class_session s on s.class_id = c.id
     cross join lateral jsonb_array_elements_text(app.session_labels(s) -> 'codes') l (code)
     where c.legacy_ref like 'SEED-DEMO-' || pg_temp.tag() || '-' || p_branch || '-%'
       and s.session_date <= (now() at time zone 'Asia/Ho_Chi_Minh')::date + 1
     group by 1 order by 1;
end $$;
select cfg.branch as co_so, x.nhan, x.so_buoi from cfg cross join lateral pg_temp.labels_of(cfg.branch) x order by 1, 2;
select left(c.legacy_ref, length(c.legacy_ref) - 2) as bo, t.status_code, t.priority_code, count(*) as so_ticket
  from app.ticket t join app.class c on c.id = t.class_id
 where c.legacy_ref like 'SEED-DEMO-' || pg_temp.tag() || '-%'
 group by 1, 2, 3 order by 1, 2, 3;
select coalesce(string_agg(branch || ': ' || failed, ' | '), '') as loi, count(failed) > 0 as co_loi from cfg \gset
commit;
\if :co_loi
\echo 'seed-staging-demo-gv: CÓ LỖI (phần khác đã nạp):' :'loi'
select 1 / 0 as bao_loi_cho_buoc_deploy;
\endif
