-- Mig 1109 (Chat 15:01 25/12 cấp số; anh OK Q-198 15:14 25/12; mức CAO: quyền đọc). Em học hai cơ sở.
-- Bối cảnh: vòng 10 có 22 em CS2, 3 em CS1 «TRUNG xuyên cơ sở»: hồ sơ ở cơ sở nạp trước (cơ sở tiếp nhận, R-CRM-28), ghi danh ở
--   cơ sở sau. Trước mig này mọi hàm đọc học sinh so quyền theo s.branch_id, nên nhân viên cơ sở sau không thấy, không mở được em.
-- Luật (Q-198, Chat trình anh 15:01):
--   H1 Nhân viên phạm vi Cơ sở (STUDENT · XEM = CO_SO) THẤY em trong danh sách Học sinh, bộ lọc cơ sở, đếm nhóm, ô tìm chung khi em có
--      ghi danh CÒN HIỆU LỰC (Chờ xếp lớp, Đã xếp lớp, Đang học, Bảo lưu) ở cơ sở của mình. Lọc «cơ sở X» cũng tính các em đó.
--   H2 Mở được hồ sơ (hồ sơ, tóm tắt 360, ghi chú, tab Điểm danh cũ) khi em có ghi danh BẤT KỲ tình trạng ở cơ sở của mình
--      (em Dừng, Hoàn thành ở cơ sở mình vẫn mở được, chỉ không vào danh sách mặc định).
--   H3 Người xem không thuộc cơ sở tiếp nhận chỉ thấy giờ còn lại của ghi danh tại cơ sở mình (ghi danh cơ sở kia: giờ để trống);
--      tab Điểm danh cũ chỉ dòng của cơ sở mình. Tiền, phiếu thu vốn lọc theo cơ sở của đơn, phiếu (can_see_branch_wide), không đổi.
--   H4 Sửa hồ sơ, gộp trùng, đổi cơ sở tiếp nhận vẫn theo cơ sở tiếp nhận (R-CRM-28 giữ nguyên): không đụng hàm ghi, gộp
--      (app.duplicate_students_of_parent, app.merge_candidates_people giữ so s.branch_id).
--   H5 Phụ huynh: chính sách parent_read và app.get_parent_record đã cho phạm vi Cơ sở đọc phụ huynh toàn hệ thống (mig 064, 422): không đổi.
--   H6 Toàn hệ thống, Được phân công (giáo viên, trợ giảng, R-GV-13) giữ nguyên.
--   N1 Nạp Điểm danh cũ: em không có ở cơ sở của dòng mà có đúng một hồ sơ cùng mã cũ ở cơ sở khác VÀ có ghi danh ở cơ sở của dòng
--      thì ghép vào hồ sơ đó (dòng lịch sử vẫn theo cơ sở của dòng). Không có ghi danh ở cơ sở dòng: HMT_NAP_KHAC_CO_SO như cũ.
--   N2 Nạp Ghi danh không có lớp (Dừng lớp không nạp, Chờ xếp lớp không lớp): cơ sở ghi danh lấy cột co_so của tệp; trống thì theo
--      cơ sở học sinh như cũ; sai mã: HMT_NAP_CO_SO_SAI. Có lớp thì vẫn theo cơ sở lớp (mig 947).
-- Đã dò mọi hàm đọc so quyền theo cơ sở hồ sơ học sinh (định nghĩa mới nhất trên main ef6b2604): list_students, student_group_counts,
--   get_student_record, student_summary_base, can_see_note_target, search_match_student_ids, student_legacy_attendance,
--   student_legacy_attendance_tab, chính sách student_read, legacy_attendance_history_read. Giữ nguyên có chủ đích: hai hàm gộp (H4),
--   app.portal_require_student (cổng phụ huynh, học tập).
-- Cách sửa: vá trên thân đang chạy (pg_get_functiondef), mỗi chỗ thay khớp đúng số lần dự kiến, không thì dừng (bài học #1733).
--   SQL động có chủ đích: execute thân hàm đã thay, không có dữ liệu người dùng.
-- Hiệu năng (Chat 15:22): danh sách, đếm nhóm, ô tìm, RLS lọc bằng TẬP id em học ở cơ sở (app.studying_student_ids, tính một lần
--   mỗi câu, đi enrollment_branch_status_idx); hàm theo từng em (app.student_studying_in) chỉ dùng khi mở một hồ sơ.
--   Hai hàm chỉ trả kết quả cho nhân sự (app.is_staff), và chỉ cho cơ sở người gọi được xem (STUDENT · XEM Toàn hệ thống, hoặc
--   cơ sở của mình): phụ huynh, học sinh, nhân sự cơ sở khác không dò được em học ở đâu.
-- Chỉ mục: không thêm. Có sẵn enrollment_branch_status_idx (branch_id, status_code, ...), enrollment_student_idx (student_id, status_code).
--   EXPLAIN trên 1.550 em giả: supabase/tests/database/1109_explain_hoc_hai_co_so.test.sql (in vào log CI).
select set_config('hmt.migration', 'on', false);

-- Hàm kiểm một em (H2): em có ghi danh ở một trong các cơ sở cho trước không.
-- Ai gọi: các hàm mở một hồ sơ học sinh (người gọi đã có STUDENT · XEM phạm vi Cơ sở; hàm không tự mở quyền).
-- Đầu vào: id học sinh, mảng cơ sở, chỉ tính ghi danh còn hiệu lực hay mọi tình trạng. Kết quả: true/false; người không phải nhân sự: false.
create or replace function app.student_studying_in(p_student_id uuid, p_branch_ids uuid[], p_active_only boolean)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select from app.enrollment e
     where (select app.is_staff())
       and e.student_id = p_student_id
       and e.branch_id = any (p_branch_ids)
       -- Chỉ cơ sở người gọi được xem (Ra soát 15:31): Toàn hệ thống, hoặc cơ sở của mình.
       and ((select app.permission_scope('STUDENT', 'XEM')) = 'TOAN_HE_THONG' or e.branch_id = any ((select app.my_branch_ids())::uuid[]))
       -- Luật H1: ghi danh còn hiệu lực = Chờ xếp lớp, Đã xếp lớp, Đang học, Bảo lưu.
       and (not p_active_only or e.status_code in ('CHO_XEP_LOP', 'DA_XEP_LOP', 'DANG_HOC', 'BAO_LUU')));
$$;
revoke execute on function app.student_studying_in(uuid, uuid[], boolean) from public, anon;
grant execute on function app.student_studying_in(uuid, uuid[], boolean) to authenticated;

-- Tập em học ở cơ sở (H1, H2): id học sinh có ghi danh ở một trong các cơ sở cho trước.
-- Ai gọi: danh sách, đếm nhóm, ô tìm học sinh và chính sách student_read, dạng «s.id in (select ...)» để tính một lần mỗi câu.
-- Đầu vào: mảng cơ sở, chỉ tính ghi danh còn hiệu lực hay mọi tình trạng. Kết quả: tập id (có thể lặp); người không phải nhân sự: rỗng.
-- security definer: chính sách student_read gọi hàm này; đọc enrollment bằng quyền chủ để không vướng RLS lồng.
create or replace function app.studying_student_ids(p_branch_ids uuid[], p_active_only boolean)
returns setof uuid
language sql
stable
security definer
set search_path = ''
as $$
  select e.student_id
    from app.enrollment e
   where (select app.is_staff())
     and e.branch_id = any (p_branch_ids)
     -- Chỉ cơ sở người gọi được xem (Ra soát 15:31): Toàn hệ thống, hoặc cơ sở của mình.
     and ((select app.permission_scope('STUDENT', 'XEM')) = 'TOAN_HE_THONG' or e.branch_id = any ((select app.my_branch_ids())::uuid[]))
     -- Luật H1: ghi danh còn hiệu lực = Chờ xếp lớp, Đã xếp lớp, Đang học, Bảo lưu.
     and (not p_active_only or e.status_code in ('CHO_XEP_LOP', 'DA_XEP_LOP', 'DANG_HOC', 'BAO_LUU'));
$$;
revoke execute on function app.studying_student_ids(uuid[], boolean) from public, anon;
grant execute on function app.studying_student_ids(uuid[], boolean) to authenticated;

create function pg_temp.patch_fn(p_fn regprocedure, p_old text, p_new text, p_count int default 1) returns void language plpgsql as $f$
declare
  v_def text := pg_get_functiondef(p_fn);
  v_n int := (length(v_def) - length(replace(v_def, p_old, ''))) / length(p_old);
begin
  if v_n <> p_count then
    raise exception 'Mig 1109: % chỗ thay khớp % lần (phải đúng %): thân hàm đã khác, xem lại', p_fn, v_n, p_count;
  end if;
  execute replace(v_def, p_old, p_new);
end $f$;

-- H1: danh sách Học sinh và đếm nhóm (cùng điều kiện phạm vi, bộ lọc cơ sở).
select pg_temp.patch_fn('app.list_students(jsonb,text,integer,integer)'::regprocedure,
  $o$cardinality(v_my_branches) > 1 and s.branch_id = any (v_my_branches))))$o$,
  $n$cardinality(v_my_branches) > 1 and s.branch_id = any (v_my_branches)))
            or (v_scope = 'CO_SO' and s.id in (select app.studying_student_ids(v_my_branches, true))))$n$);
select pg_temp.patch_fn('app.list_students(jsonb,text,integer,integer)'::regprocedure,
  $o$and (v_branch is null or s.branch_id = v_branch)$o$,
  $n$and (v_branch is null or s.branch_id = v_branch or s.id in (select app.studying_student_ids(array[v_branch], true)))$n$);
select pg_temp.patch_fn('app.student_group_counts(jsonb,text[])'::regprocedure,
  $o$cardinality(v_my_branches) > 1 and s.branch_id = any (v_my_branches))))$o$,
  $n$cardinality(v_my_branches) > 1 and s.branch_id = any (v_my_branches)))
            or (v_scope = 'CO_SO' and s.id in (select app.studying_student_ids(v_my_branches, true))))$n$);
select pg_temp.patch_fn('app.student_group_counts(jsonb,text[])'::regprocedure,
  $o$and (v_branch is null or s.branch_id = v_branch)$o$,
  $n$and (v_branch is null or s.branch_id = v_branch or s.id in (select app.studying_student_ids(array[v_branch], true)))$n$);

-- H1: ô tìm chung (app.search_records), y chính sách student_read.
select pg_temp.patch_fn('app.search_match_student_ids(text)'::regprocedure,
  $o$= 'CO_SO' and s.branch_id = any ((select app.my_branch_ids())::uuid[])))$o$,
  $n$= 'CO_SO' and (s.branch_id = any ((select app.my_branch_ids())::uuid[])
                                                                or s.id in (select app.studying_student_ids((select app.my_branch_ids())::uuid[], true)))))$n$);

-- H2, H3: hồ sơ học sinh.
select pg_temp.patch_fn('app.get_student_record(uuid)'::regprocedure,
  $o$or (v_scope not in ('TOAN_HE_THONG', 'DUOC_PHAN_CONG') and not app.in_my_branches(s.branch_id)) then$o$,
  $n$or (v_scope not in ('TOAN_HE_THONG', 'DUOC_PHAN_CONG') and not app.in_my_branches(s.branch_id)
         and not (v_scope = 'CO_SO' and app.student_studying_in(s.id, (select app.my_branch_ids())::uuid[], false))) then$n$);
select pg_temp.patch_fn('app.get_student_record(uuid)'::regprocedure,
  $o$'hours_left', app.enrollment_hours_balance(e.id))$o$,
  $n$'hours_left', case when v_scope in ('TOAN_HE_THONG', 'DUOC_PHAN_CONG') or app.in_my_branches(s.branch_id) or app.in_my_branches(e.branch_id)
                                     then app.enrollment_hours_balance(e.id) end)$n$);

-- H2, H3: tóm tắt hồ sơ 360.
select pg_temp.patch_fn('app.student_summary_base(uuid)'::regprocedure,
  $o$or (v_scope not in ('TOAN_HE_THONG', 'DUOC_PHAN_CONG') and not app.in_my_branches(s.branch_id)) then$o$,
  $n$or (v_scope not in ('TOAN_HE_THONG', 'DUOC_PHAN_CONG') and not app.in_my_branches(s.branch_id)
         and not (v_scope = 'CO_SO' and app.student_studying_in(s.id, (select app.my_branch_ids())::uuid[], false))) then$n$);
select pg_temp.patch_fn('app.student_summary_base(uuid)'::regprocedure,
  $o$e.status_code in ('DA_XEP_LOP', 'DANG_HOC')),$o$,
  $n$e.status_code in ('DA_XEP_LOP', 'DANG_HOC')
                      and (v_scope in ('TOAN_HE_THONG', 'DUOC_PHAN_CONG') or app.in_my_branches(s.branch_id) or app.in_my_branches(e.branch_id))),$n$);

-- H2: ghi chú, liên hệ của em.
select pg_temp.patch_fn('app.can_see_note_target(text,uuid)'::regprocedure,
  $o$return v_branch_id is not null and app.can_see_branch('STUDENT', 'XEM', v_branch_id);$o$,
  $n$return v_branch_id is not null
       and (app.can_see_branch('STUDENT', 'XEM', v_branch_id)
            or ((select app.permission_scope('STUDENT', 'XEM')) = 'CO_SO'
                and app.student_studying_in(p_entity_id, (select app.my_branch_ids())::uuid[], false)));$n$);

-- H2, H3: tab Điểm danh cũ (mig 1102, 1104): mở được theo H2; người ngoài cơ sở tiếp nhận chỉ thấy dòng của cơ sở mình.
select pg_temp.patch_fn('app.student_legacy_attendance(uuid,integer,integer)'::regprocedure,
  $o$or not coalesce(v_scope = 'TOAN_HE_THONG' or (v_scope = 'CO_SO' and v_branch = any (app.my_branch_ids()::uuid[])), false) then$o$,
  $n$or not coalesce(v_scope = 'TOAN_HE_THONG' or (v_scope = 'CO_SO' and (v_branch = any (app.my_branch_ids()::uuid[])
                                                                   or app.student_studying_in(p_student_id, app.my_branch_ids()::uuid[], false))), false) then$n$);
select pg_temp.patch_fn('app.student_legacy_attendance(uuid,integer,integer)'::regprocedure,
  $o$h.student_id = p_student_id$o$,
  $n$h.student_id = p_student_id
                and (v_scope = 'TOAN_HE_THONG' or v_branch = any (app.my_branch_ids()::uuid[]) or h.branch_id = any (app.my_branch_ids()::uuid[]))$n$,
  4);
select pg_temp.patch_fn('app.student_legacy_attendance_tab(uuid,date,text,integer,integer,integer,integer)'::regprocedure,
  $o$or not coalesce(v_scope = 'TOAN_HE_THONG' or (v_scope = 'CO_SO' and v_branch = any (app.my_branch_ids()::uuid[])), false) then$o$,
  $n$or not coalesce(v_scope = 'TOAN_HE_THONG' or (v_scope = 'CO_SO' and (v_branch = any (app.my_branch_ids()::uuid[])
                                                                   or app.student_studying_in(p_student_id, app.my_branch_ids()::uuid[], false))), false) then$n$);
select pg_temp.patch_fn('app.student_legacy_attendance_tab(uuid,date,text,integer,integer,integer,integer)'::regprocedure,
  $o$where x.student_id = p_student_id$o$,
  $n$where x.student_id = p_student_id
         and (v_scope = 'TOAN_HE_THONG' or v_branch = any (app.my_branch_ids()::uuid[]) or x.branch_id = any (app.my_branch_ids()::uuid[]))$n$);

-- N1: nạp Điểm danh cũ ghép em học ở cơ sở của dòng mà hồ sơ ở cơ sở khác.
select pg_temp.patch_fn('app.import_legacy_attendance_one(text,text,jsonb,boolean)'::regprocedure,
  $o$  if st.id is null then
    if exists (select from app.student where legacy_ref = v_student_ref) then$o$,
  $n$  if st.id is null and (select count(*) from app.student where legacy_ref = v_student_ref) = 1 then
    select * into st from app.student x
     where x.legacy_ref = v_student_ref and app.student_studying_in(x.id, array[v_branch], false);
  end if;
  if st.id is null then
    if exists (select from app.student where legacy_ref = v_student_ref) then$n$);

-- N2: nạp Ghi danh không lớp lấy cơ sở theo cột co_so của tệp.
select pg_temp.patch_fn('app.import_one_enrollment_one(jsonb)'::regprocedure,
  $o$  v_branch := coalesce(c.branch_id, st.branch_id);$o$,
  $n$  if c.id is null and app.import_txt(p_row, 'co_so') is not null
     and not exists (select from app.branch b where b.code = upper(app.import_txt(p_row, 'co_so'))) then
    perform app.raise_error('HMT_NAP_CO_SO_SAI', 'Cột co_so không đúng mã cơ sở (ví dụ CS5).');
  end if;
  v_branch := coalesce(c.branch_id, (select b.id from app.branch b where b.code = upper(app.import_txt(p_row, 'co_so'))), st.branch_id);$n$);

drop function pg_temp.patch_fn(regprocedure, text, text, int);

-- H2: chính sách đọc thẳng bảng học sinh (bản mig 862) thêm em có ghi danh ở cơ sở mình.
alter policy student_read on app.student
  using ((select app.permission_scope('STUDENT', 'XEM')) = 'TOAN_HE_THONG'
         or ((select app.permission_scope('STUDENT', 'XEM')) = 'DUOC_PHAN_CONG' and app.student_assigned_to_me(id))
         or ((select app.permission_scope('STUDENT', 'XEM')) = 'CO_SO'
             and (branch_id = any ((select app.my_branch_ids())::uuid[])
                  or id in (select app.studying_student_ids((select app.my_branch_ids())::uuid[], false)))));

-- H2, H3: chính sách đọc thẳng lịch sử điểm danh cũ (bản mig 1102): hồ sơ ở cơ sở mình thấy mọi dòng; em học ở cơ sở mình thấy dòng cơ sở mình.
alter policy legacy_attendance_history_read on app.legacy_attendance_history
  using ((select app.is_staff())
         and ((select app.permission_scope('STUDENT', 'XEM')) = 'TOAN_HE_THONG'
              or ((select app.permission_scope('STUDENT', 'XEM')) = 'CO_SO'
                  and (branch_id = any ((select app.my_branch_ids())::uuid[])
                       or exists (select from app.student s
                                   where s.id = student_id and s.branch_id = any ((select app.my_branch_ids())::uuid[]))))));

select set_config('hmt.migration', '', false);
