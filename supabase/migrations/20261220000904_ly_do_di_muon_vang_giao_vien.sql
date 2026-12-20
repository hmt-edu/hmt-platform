-- Migration 904 (Code E, 20/12/2026; số Chat cấp 13:04). NHÁP: chờ anh Trường chốt danh sách lý do (Q-56), chưa được gộp.
-- Lý do đi muộn, vắng do giáo viên chọn ở bước Điểm danh. Luật: R-DD-08 (mới), R-DD-05 (mỗi bên chỉ sửa cột của mình, vận hành chỉ xem),
-- R-HT-04 (mục «Khác» bắt buộc ghi chú), R-GV-08, R-GV-13, R-GV-23. Làm gì:
--   1. Danh mục Mở ATTENDANCE_ABSENCE_REASON, sáu mục. Anh đổi danh sách thì chỉ sửa phần nạp này; sau khi lên, Admin sửa ở màn Danh mục.
--      Không dùng chung ATTENDANCE_CONTACT_REASON: đó là kết quả gọi phụ huynh, giáo viên không được thấy (R-GV-13).
--   2. Cột app.session_attendance.teacher_reason_code. Không điền ngược từ ghi chú cũ. Không hàm tính giờ, chuyên cần, báo cáo nào đọc cột này.
--   3. Trigger: em không còn Đi muộn hoặc Vắng thì bỏ lý do, dù đổi bằng đường nào (giáo viên, nhập thay, sửa sau Done, Làm lại).
--   4. app.set_attendance_teacher_note nhận thêm reason_code (cùng một lần ghi với ghi chú, để «Khác» kiểm được ghi chú đi kèm).
--   5. app.teacher_attendance_sheet trả thêm reasons, teacher_reason_code, teacher_reason_name, ops_synced_at. app.attendance_board trả thêm teacher_reason_name.

select set_config('hmt.migration', 'on', false);
insert into app.catalog (code, name, kind, description, sort_order) values
  ('ATTENDANCE_ABSENCE_REASON', 'Lý do đi muộn, vắng', 'MO', 'Giáo viên chọn ở bước Điểm danh cho em Đi muộn hoặc Vắng. Khác với Lý do liên hệ khi điểm danh của vận hành.', 45);
insert into app.catalog_item (catalog_code, code, name, sort_order, requires_note) values
  ('ATTENDANCE_ABSENCE_REASON', 'TAN_HOC_MUON', 'Tan học muộn', 1, false),
  ('ATTENDANCE_ABSENCE_REASON', 'TAC_DUONG', 'Tắc đường', 2, false),
  ('ATTENDANCE_ABSENCE_REASON', 'OM', 'Ốm', 3, false),
  ('ATTENDANCE_ABSENCE_REASON', 'VIEC_GIA_DINH', 'Việc gia đình', 4, false),
  ('ATTENDANCE_ABSENCE_REASON', 'THI_O_TRUONG', 'Thi ở trường', 5, false),
  ('ATTENDANCE_ABSENCE_REASON', 'KHAC', 'Khác', 6, true);
select set_config('hmt.migration', '', false);

alter table app.session_attendance
  add column teacher_reason_catalog text not null default 'ATTENDANCE_ABSENCE_REASON' check (teacher_reason_catalog = 'ATTENDANCE_ABSENCE_REASON'),
  add column teacher_reason_code text,
  add foreign key (teacher_reason_catalog, teacher_reason_code) references app.catalog_item (catalog_code, code),
  add constraint session_attendance_teacher_reason_status check
    (teacher_reason_code is null or (teacher_status_code is not null and teacher_status_code <> 'CO_MAT'));
comment on column app.session_attendance.teacher_reason_code is
  'Lý do đi muộn, vắng do giáo viên chọn (R-DD-08). Chỉ có khi ô giáo viên là Đi muộn hoặc Vắng. Vận hành chỉ xem.';
-- Chỉ mục (lý do): khoá ngoại tới danh mục; chỉ các dòng có lý do nên nhỏ.
create index session_attendance_teacher_reason_idx on app.session_attendance (teacher_reason_catalog, teacher_reason_code)
  where teacher_reason_code is not null;
-- Mig 763 cấp quyền đọc theo cột: cấp thêm cột mới (giáo viên của buổi và CRM được đọc, dòng nào thì RLS quyết).
grant select (teacher_reason_catalog, teacher_reason_code) on app.session_attendance to authenticated;

-- app.tg_clear_teacher_reason(): luật R-DD-08, em về Có mặt hoặc chưa điểm danh thì bỏ lý do. Ghi chú của giáo viên giữ nguyên.
create or replace function app.tg_clear_teacher_reason()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.teacher_reason_code := null;
  return new;
end;
$$;
revoke execute on function app.tg_clear_teacher_reason() from public, anon, authenticated;
create trigger session_attendance_clear_teacher_reason before update of teacher_status_code on app.session_attendance
  for each row when (new.teacher_reason_code is not null and (new.teacher_status_code is null or new.teacher_status_code = 'CO_MAT'))
  execute function app.tg_clear_teacher_reason();

-- app.set_attendance_teacher_note(buổi, [{student_id, note?, reason_code?}]): giáo viên (trợ giảng, hoặc nhập thay) ghi ghi chú và lý do từng em.
-- Khoá vắng thì giữ giá trị đang có; khoá có giá trị rỗng thì xoá. Bản trước (872) chỉ có note và luôn gửi khoá này nên gọi cũ không đổi.
-- Luật R-DD-05: chỉ cột của giáo viên; R-GV-23: buổi Done thì chặn; điểm danh chỉ có khi buổi Đã chốt.
create or replace function app.set_attendance_teacher_note(p_session_id uuid, p_entries jsonb)
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
  s app.class_session;
  e jsonb;
  v_row app.session_attendance;
  v_note text;
  v_reason text;
  v_n integer := 0;
begin
  s := app.assert_session_access(p_session_id, 'ATTENDANCE', 'SUA');
  perform app.assert_teacher_or_proxy(s);
  if s.status_code = 'DONE' then
    perform app.raise_error('HMT_BUOI_DA_DONE', 'Buổi đã Done: giáo viên không sửa ghi chú. Nhờ quản lý cơ sở sửa kèm lý do.');
  end if;
  if s.status_code <> 'DA_CHOT' then
    perform app.raise_error('HMT_BUOI_CHUA_CHOT', 'Buổi chưa chốt danh sách nên chưa ghi chú được.');
  end if;
  for e in select * from jsonb_array_elements(coalesce(p_entries, '[]'::jsonb)) loop
    select * into v_row from app.session_attendance
     where session_id = p_session_id and student_id = (e ->> 'student_id')::uuid and is_active for update;
    if v_row.id is null then
      perform app.raise_error('HMT_EM_KHONG_TRONG_DANH_SACH', 'Có em không nằm trong danh sách buổi này.');
    end if;
    v_note := case when e ? 'note' then nullif(btrim(coalesce(e ->> 'note', '')), '') else v_row.teacher_note end;
    v_reason := case when e ? 'reason_code' then nullif(e ->> 'reason_code', '') else v_row.teacher_reason_code end;
    if char_length(coalesce(v_note, '')) > 500 then -- allow-number: giới hạn độ dài một ghi chú
      perform app.raise_error('HMT_GHI_CHU_QUA_DAI', 'Ghi chú tối đa 500 ký tự.');
    end if;
    perform app.assert_teacher_reason(v_row, v_reason, v_note);
    update app.session_attendance set teacher_note = v_note, teacher_reason_code = v_reason where id = v_row.id;
    v_n := v_n + 1;
  end loop;
  return v_n;
end;
$$;

-- app.assert_teacher_reason(dòng điểm danh, lý do, ghi chú): kiểm lý do giáo viên chọn (nội bộ, nơi gọi đã kiểm quyền). Không có lý do thì cho qua:
-- lý do không bắt buộc (R-DD-08).
create or replace function app.assert_teacher_reason(p_row app.session_attendance, p_reason text, p_note text)
returns void
language plpgsql
stable
set search_path = ''
as $$
begin
  if p_reason is null then
    return;
  end if;
  -- Luật R-DD-08: chỉ em Đi muộn hoặc Vắng (theo ô giáo viên đã lưu) mới có lý do.
  if p_row.teacher_status_code is null or p_row.teacher_status_code = 'CO_MAT' then
    perform app.raise_error('HMT_LY_DO_SAI_TRANG_THAI', 'Chỉ chọn lý do cho em Đi muộn hoặc Vắng.');
  end if;
  -- Mục đã Ngừng: không chọn mới được; dòng đang giữ mục đó thì vẫn sửa được ghi chú.
  if p_reason is distinct from p_row.teacher_reason_code then
    perform app.assert_catalog_code_active('ATTENDANCE_ABSENCE_REASON', p_reason);
  end if;
  -- Luật R-HT-04: mục có cờ bắt buộc ghi chú («Khác») thì phải có ghi chú.
  if p_note is null and exists (select from app.catalog_item
                                 where catalog_code = 'ATTENDANCE_ABSENCE_REASON' and code = p_reason and requires_note) then
    perform app.raise_error('HMT_CAN_GHI_CHU', 'Lý do này cần ghi chú.');
  end if;
end;
$$;
revoke execute on function app.assert_teacher_reason(app.session_attendance, text, text) from public, anon, authenticated;

-- app.teacher_attendance_sheet(buổi): chép bản 20261215000884, thêm reasons, teacher_reason_code, teacher_reason_name, ops_synced_at. Ai gọi: như cũ.
create or replace function app.teacher_attendance_sheet(p_session_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  s app.class_session;
  v_session jsonb;
  v_statuses jsonb;
  v_reasons jsonb;
begin
  -- Luật R-GV-08, R-GV-13: chỉ người được phân công vào buổi (hoặc người có quyền rộng hơn) xem được.
  s := app.assert_session_access(p_session_id, 'ATTENDANCE', 'XEM');

  select jsonb_build_object(
           'id', s.id, 'status_code', s.status_code, 'type_code', s.type_code, 'session_no', s.session_no,
           'session_date', s.session_date, 'start_time', to_char(s.start_time, 'HH24:MI'), 'end_time', to_char(s.end_time, 'HH24:MI'),
           'class_code', c.code, 'subject_name', sub.name, 'class_type_name', ct.name, 'level_name', lv.name)
    into v_session
    from app.class c
    join app.catalog_item sub on sub.catalog_code = c.subject_catalog and sub.code = c.subject_code
    join app.catalog_item ct on ct.catalog_code = c.class_type_catalog and ct.code = c.class_type_code
    left join app.catalog_item lv on lv.catalog_code = c.level_catalog and lv.code = c.level_code
   where c.id = s.class_id;

  -- Luật R-DD-01: các trạng thái lấy từ danh mục (đổi tên được), không viết cứng ở giao diện.
  select coalesce(jsonb_agg(jsonb_build_object('code', ci.code, 'name', ci.name) order by ci.sort_order), '[]'::jsonb) into v_statuses
    from app.catalog_item ci where ci.catalog_code = 'ATTENDANCE_STATUS' and ci.is_active;

  -- Luật R-DD-08: lý do đi muộn, vắng lấy từ danh mục Mở; chỉ trả mục còn dùng để chọn.
  select coalesce(jsonb_agg(jsonb_build_object('code', ci.code, 'name', ci.name, 'requires_note', ci.requires_note) order by ci.sort_order), '[]'::jsonb)
    into v_reasons
    from app.catalog_item ci where ci.catalog_code = 'ATTENDANCE_ABSENCE_REASON' and ci.is_active;

  -- Luật R-GIO-08: chưa Đã chốt thì chưa có danh sách.
  if s.status_code not in ('DA_CHOT', 'DONE') then
    return jsonb_build_object('session', v_session, 'statuses', v_statuses, 'reasons', v_reasons, 'listed', false, 'students', '[]'::jsonb);
  end if;

  return jsonb_build_object('session', v_session, 'statuses', v_statuses, 'reasons', v_reasons, 'listed', true,
    -- Giờ gần nhất vận hành tự tích ô điểm danh trong buổi (dòng «đồng bộ từ CRM lúc hh:mm»). Chỉ một mốc giờ của cả buổi: không trả
    -- người ghi, không trả giờ từng em. Vận hành chưa tự tích ô nào (ô trống hoặc do chép từ giáo viên) thì null.
    'ops_synced_at', (select max(sa.ops_marked_at) from app.session_attendance sa where sa.session_id = s.id and sa.is_active),
    -- Luật R-GIO-03 (anh Trường 09:14 15/12): em bị loại khỏi buổi lúc chốt (hết giờ, bảo lưu, kết thúc, chưa tới ngày vào) không
    -- điểm danh được. Giáo viên không đọc được các dòng này (RLS chỉ dòng is_active) nên trả SỐ EM theo lý do, không tên em
    -- (R-GV-13), để màn Điểm danh nói đúng vì sao bảng trống.
    'excluded', coalesce((
      select jsonb_agg(jsonb_build_object('reason_code', x.reason, 'count', x.n) order by x.reason)
        from (select sa.excluded_reason as reason, count(*)::int as n
                from app.session_attendance sa
               where sa.session_id = s.id and not sa.is_active and sa.excluded_reason is not null
               group by sa.excluded_reason) x), '[]'::jsonb),
    'students', coalesce((
    select jsonb_agg(jsonb_build_object(
             'student_id', st.id, 'student_code', st.code, 'full_name', st.full_name, 'is_trial', sa.is_trial,
             -- Luật R-DD-05: ô phía vận hành chỉ để xem; giáo viên không ghi được (R-DD-02, R-DD-03).
             'ops_status_code', sa.ops_status_code,
             -- Luật R-DD-05: «Ghi chú gửi giáo viên» của vận hành (chỉ xem) và ghi chú của chính giáo viên. KHÔNG trả ops_note, contact_reason_code (R-GV-13).
             'ops_visible_note', sa.ops_visible_note, 'teacher_note', sa.teacher_note,
             -- Luật R-DD-08: lý do giáo viên đã chọn; kèm tên để mục đã Ngừng vẫn hiện đúng.
             'teacher_reason_code', sa.teacher_reason_code, 'teacher_reason_name', tr.name,
             'teacher_status_code', sa.teacher_status_code, 'teacher_marked_at', sa.teacher_marked_at,
             'has_review', exists (select from app.session_review_score sc where sc.attendance_id = sa.id and sc.state = 'DA_DANH_GIA')
                           or exists (select from app.exam_score es where es.attendance_id = sa.id and es.graded))
           order by st.full_name, st.id)
      from app.session_attendance sa
      join app.student st on st.id = sa.student_id
      left join app.catalog_item tr on tr.catalog_code = sa.teacher_reason_catalog and tr.code = sa.teacher_reason_code
     where sa.session_id = s.id and sa.is_active), '[]'::jsonb));
end;
$$;

-- app.attendance_board: chép bản 20261220000903, thêm khoá teacher_reason_name (tên lý do, kể cả mục đã Ngừng). Ai đọc: như cũ, giáo viên vẫn bị chặn.
create or replace function app.attendance_board(p_filters jsonb default '{}'::jsonb, p_limit integer default null, p_offset integer default 0)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_scope text := app.session_read_scope();
  v_limit integer := least(greatest(coalesce(p_limit, app.get_setting_int('list_page_size_default')), 1), app.get_setting_int('list_page_size_max'));
  v_offset integer := greatest(coalesce(p_offset, 0), 0);
  v_class uuid := nullif(p_filters ->> 'class_id', '')::uuid;
  v_teacher uuid := nullif(p_filters ->> 'teacher_id', '')::uuid;
  v_cskh uuid := nullif(p_filters ->> 'cskh_id', '')::uuid;
  v_q text := app.fold_text(nullif(btrim(coalesce(p_filters ->> 'q', '')), ''));
  v_quick text[] := array(select jsonb_array_elements_text(coalesce(p_filters -> 'quick', '[]'::jsonb)));
  v_group text[] := array(select jsonb_array_elements_text(coalesce(p_filters -> 'group', '["date", "class"]'::jsonb)));
  v_g1 text;
  v_g2 text;
  r record;
  v_result jsonb;
begin
  -- Luật Đ35: nhóm tối đa hai cấp, khác nhau, chỉ theo trường cho phép.
  if cardinality(v_group) > 2 -- allow-number: luật Group By tối đa hai cấp, không phải số nghiệp vụ cấu hình
     or exists (select from unnest(v_group) x where x not in ('date', 'class', 'teacher', 'cskh'))
     or v_group[1] = v_group[2] then -- allow-number: so cấp một với cấp hai
    perform app.raise_error('HMT_NHOM_SAI', 'Chọn tối đa hai trường nhóm khác nhau (ngày, lớp, giáo viên, phụ trách).');
  end if;
  v_g1 := v_group[1]; -- allow-number: cấp nhóm thứ nhất
  v_g2 := v_group[2]; -- allow-number: cấp nhóm thứ hai
  select * into r from app.attendance_range(p_filters);
  with base as materialized (
    select a.*, c.code as class_code, c.cskh_id
      from app.attendance_rows(r.d_from, r.d_to, nullif(p_filters ->> 'branch_id', '')::uuid, v_scope = 'TOAN_HE_THONG') a
      join app.class c on c.id = a.class_id
  ), f as materialized (
    select * from base
     where (v_class is null or class_id = v_class) and (v_teacher is null or teacher_id = v_teacher) and (v_cskh is null or cskh_id = v_cskh)
       -- Ô tìm (C-30-12): tên, mã học sinh; mã lớp; tên phụ huynh; SĐT phụ huynh chỉ khi người xem có Phụ huynh · Xem (như cột SĐT).
       and (v_q is null
            or base.class_code ilike '%' || v_q || '%'
            or exists (select from app.student st where st.id = base.student_id and st.search_text like '%' || v_q || '%')
            or exists (select from app.student st join app.parent pa on pa.id = st.parent_id
                        where st.id = base.student_id
                          and (app.fold_text(pa.full_name) like '%' || v_q || '%'
                               or (app.can_see_branch_wide('PARENT', 'XEM', pa.branch_id) and pa.search_text like '%' || v_q || '%'))))
  ), g as materialized (
    select f.*, tu.display_name as teacher_name, cu.display_name as cskh_name
      from f
      left join app.user_account tu on tu.id = f.teacher_id
      left join app.user_account cu on cu.id = f.cskh_id
     where cardinality(v_quick) = 0
        or ('CHUA_VAO_LOP' = any (v_quick) and f.needs_call and (f.session_date + f.start_time) <= (now() at time zone 'Asia/Ho_Chi_Minh'))
        or ('VANG' = any (v_quick) and f.effective in ('VANG_CO_PHEP', 'VANG_KHONG_PHEP'))
        or ('DI_MUON' = any (v_quick) and f.effective = 'DI_MUON')
        or ('CHUA_DIEM_DANH' = any (v_quick) and f.effective is null)
        or ('LECH' = any (v_quick) and f.ops_status <> f.teacher_status)
  ), k as materialized (
    select g.*,
           case v_g1 when 'date' then g.session_date::text when 'class' then g.class_code when 'teacher' then coalesce(g.teacher_name, '')
                     when 'cskh' then coalesce(g.cskh_name, '') end as k1,
           case v_g2 when 'date' then g.session_date::text when 'class' then g.class_code when 'teacher' then coalesce(g.teacher_name, '')
                     when 'cskh' then coalesce(g.cskh_name, '') end as k2
      from g
  ), ordered as (
    -- Nhóm ngày: ngày mới trước; nhóm chữ: theo bảng chữ cái, trống sau cùng. Trong nhóm: ngày mới trước, giờ, lớp, tên.
    select k.*, st.code as student_code, st.full_name as student_name, st.parent_id,
           row_number() over (order by
             case when v_g1 = 'date' then k.session_date end desc, nullif(case when v_g1 <> 'date' then k.k1 end, '') asc nulls last,
             case when v_g2 = 'date' then k.session_date end desc, nullif(case when v_g2 <> 'date' then k.k2 end, '') asc nulls last,
             k.session_date desc, k.start_time, k.class_code, k.session_id, st.full_name, k.attendance_id) as pos
      from k join app.student st on st.id = k.student_id
  ), page as (
    select * from ordered order by pos limit v_limit offset v_offset
  )
  select jsonb_build_object(
    'from', r.d_from, 'to', r.d_to,
    'total', (select count(*) from g),
    'rows', coalesce((
      select jsonb_agg(jsonb_build_object(
               'session_id', p.session_id, 'student_id', p.student_id, 'student_code', p.student_code, 'student_name', p.student_name,
               'session_date', p.session_date, 'start_time', to_char(p.start_time, 'HH24:MI'), 'end_time', to_char(p.end_time, 'HH24:MI'),
               'class_id', p.class_id, 'class_code', p.class_code, 'subject_name', sub.name, 'grade_code', c.grade_code,
               'parent_name', pa.full_name,
               'parent_phone', case when app.can_see_branch_wide('PARENT', 'XEM', pa.branch_id) then pa.phone end,
               'teacher_name', p.teacher_name, 'cskh_name', p.cskh_name,
               'locked', p.session_status = 'DONE',
               'ops_status_code', p.ops_status, 'teacher_status_code', p.teacher_status, 'teacher_marked_at', sa.teacher_marked_at,
               'contact_reason_code', p.contact_reason_code, 'contact_reason_name', rs.name, 'ops_note', p.ops_note,
               'teacher_note', sa.teacher_note, -- 903: ghi chú của giáo viên, chỉ xem (R-DD-05)
               'teacher_reason_name', tr.name, -- 904: lý do đi muộn, vắng do giáo viên chọn, chỉ xem (R-DD-08)
               'k1', p.k1, 'k2', p.k2)
             order by p.pos)
        from page p
        join app.class c on c.id = p.class_id
        join app.catalog_item sub on sub.catalog_code = c.subject_catalog and sub.code = c.subject_code
        join app.session_attendance sa on sa.id = p.attendance_id
        join app.parent pa on pa.id = p.parent_id
        left join app.catalog_item rs on rs.catalog_code = p.contact_reason_catalog and rs.code = p.contact_reason_code
        left join app.catalog_item tr on tr.catalog_code = sa.teacher_reason_catalog and tr.code = sa.teacher_reason_code), '[]'::jsonb),
    'groups', coalesce((
      select jsonb_agg(jsonb_build_object('k1', x.k1, 'k2', x.k2, 'count', x.n) order by x.k1, x.k2)
        from (select k1, k2, count(*) as n from k where v_g1 is not null group by k1, k2) x), '[]'::jsonb),
    'summary', (
      select jsonb_build_object(
               'present', count(*) filter (where effective = 'CO_MAT'),
               'late', count(*) filter (where effective = 'DI_MUON'),
               'absent', count(*) filter (where effective in ('VANG_CO_PHEP', 'VANG_KHONG_PHEP')),
               'unmarked', count(*) filter (where effective is null),
               'mismatch', count(*) filter (where ops_status <> teacher_status),
               'not_in_class', count(*) filter (where needs_call and (session_date + start_time) <= (now() at time zone 'Asia/Ho_Chi_Minh')))
        from f),
    'classes', coalesce((
      select jsonb_agg(jsonb_build_object('id', c.id, 'code', c.code) order by c.code)
        from app.class c where c.id in (select class_id from base)), '[]'::jsonb),
    'teachers', coalesce((
      select jsonb_agg(jsonb_build_object('id', u.id, 'name', u.display_name) order by u.display_name, u.id)
        from app.user_account u where u.id in (select teacher_id from base)), '[]'::jsonb),
    'owners', coalesce((
      select jsonb_agg(jsonb_build_object('id', u.id, 'name', u.display_name) order by u.display_name, u.id)
        from app.user_account u where u.id in (select cskh_id from base)), '[]'::jsonb))
    into v_result;
  return v_result;
end;
$$;

revoke execute on function app.attendance_board(jsonb, integer, integer) from public, anon;
grant execute on function app.attendance_board(jsonb, integer, integer) to authenticated;
