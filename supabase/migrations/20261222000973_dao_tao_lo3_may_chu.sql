-- Migration 973 (Code D, 22/12/2026, Chat cấp số 19:38): Đào tạo Lô 3 phần máy chủ (Soi UX dao-tao.csv dòng 117, 20).
-- (1) Dòng 117 Huỷ buổi: thêm lý do của trung tâm «Khác» (TT_KHAC, cần ghi chú). Hàm huỷ xét trung tâm/học sinh theo cột applies_to
--     (anh chốt 16/10), không theo tiền tố mã. Buổi huỷ nhớ buổi thêm vào cuối lịch (replacement_session_id);
--     app.session_replacement(buổi) trả buổi đó để màn buổi hiện liên kết «Buổi thay thế».
-- (2) Dòng 20 Đóng lớp: app.class_close_check(lớp) liệt kê em còn giờ (ghi danh, số giờ) để hộp Đóng lớp báo TRƯỚC khi bấm
--     (luật chặn vẫn ở transition_class, R-LOP-04).
-- (3) Dòng 119 (Chat chọn B 19:52): người trình không tự Xác nhận, Duyệt lớp của mình, trừ Admin. Tham số class_self_approval_allowed
--     (mặc định Không, ghi đè theo cơ sở); seed chỉ bật Có ở local và CI để các bài cũ (một người dựng lớp tới Đã duyệt) chạy.
-- Thân cancel_session chép bản 808, transition_class chép bản 943, chỉ sửa đoạn ghi «973». SQL động: không.
-- Chỉ mục: class_session_replacement_idx (tìm buổi huỷ trỏ tới một buổi, ít dòng; khoá ngoại cần chỉ mục).

select set_config('hmt.migration', 'on', false);

-- ---------------------------------------------------------------------------
-- 1. Danh mục: lý do «Khác» của trung tâm
-- ---------------------------------------------------------------------------
insert into app.catalog_item (catalog_code, code, name, sort_order, requires_note, applies_to)
values ('SESSION_CANCEL_REASON', 'TT_KHAC', 'Khác', 5, true, array['TRUNG_TAM'])
on conflict (catalog_code, code) do nothing;

-- ---------------------------------------------------------------------------
-- 2. Buổi huỷ nhớ buổi thay thế
-- ---------------------------------------------------------------------------
alter table app.class_session add column replacement_session_id uuid references app.class_session (id);
comment on column app.class_session.replacement_session_id is 'Buổi thêm vào cuối lịch khi trung tâm huỷ buổi này (R-BUOI-06, 973).';
create index class_session_replacement_idx on app.class_session (replacement_session_id) where replacement_session_id is not null;

-- app.cancel_session (bản 808): applies_to thay tiền tố mã; ghi buổi thay thế.
create or replace function app.cancel_session(p_session_id uuid, p_kind text, p_reason_code text, p_note text default null)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  s app.class_session;
  c app.class;
  v_requires_note boolean;
  v_center boolean;
  v_kind text;
  v_slots jsonb;
  v_made uuid;
  n record;
  v_teacher uuid;
  v_assistant uuid;
begin
  s := app.assert_session_access(p_session_id, 'SESSION', 'SUA', true);
  select * into c from app.class where id = s.class_id;
  perform app.require_feature('VAN_HANH_LOP', s.branch_id);
  -- Luật R-BUOI-09: huỷ được tới khi Done.
  if s.status_code not in ('NHAP', 'DA_CHOT') then
    perform app.raise_error('HMT_BUOI_KHONG_HUY_DUOC', 'Chỉ huỷ được buổi chưa Done và chưa huỷ. Buổi đã Done sai thì sửa điểm danh kèm lý do.');
  end if;
  perform app.assert_catalog_code_active('SESSION_CANCEL_REASON', p_reason_code);
  select requires_note into v_requires_note from app.catalog_item where catalog_code = 'SESSION_CANCEL_REASON' and code = p_reason_code;
  if v_requires_note and btrim(coalesce(p_note, '')) = '' then
    perform app.raise_error('HMT_CAN_GHI_CHU', 'Lý do "Khác" cần ghi chú.');
  end if;
  -- 973: lý do của trung tâm hay học sinh xét theo cột applies_to (anh chốt 16/10), không đọc tiền tố mã: lý do Admin tự thêm cũng đúng.
  select 'TRUNG_TAM' = any (coalesce(ci.applies_to, '{}')) into v_center
    from app.catalog_item ci where ci.catalog_code = 'SESSION_CANCEL_REASON' and ci.code = p_reason_code;
  v_center := coalesce(v_center, false);
  if v_center then
    -- Luật R-BUOI-06: trung tâm huỷ thì không tính phí.
    v_kind := 'HUY_KHONG_PHI';
  else
    -- Luật R-BUOI-07: học sinh huỷ chỉ áp lớp riêng; người huỷ tự chọn có/không tính phí.
    if c.class_type_code <> 'LR' then
      perform app.raise_error('HMT_HUY_BUOI_HS_CHI_LOP_RIENG', 'Lý do của học sinh chỉ dùng cho lớp riêng. Lớp chung huỷ vì lý do của trung tâm.');
    end if;
    if p_kind is null or p_kind not in ('HUY_CO_PHI', 'HUY_KHONG_PHI') then
      perform app.raise_error('HMT_HUY_BUOI_CAN_CHON_KIEU', 'Chọn huỷ có tính phí hoặc không tính phí.');
    end if;
    v_kind := p_kind;
  end if;
  -- Huỷ có tính phí: cần danh sách để trừ giờ; buổi Nháp thì chốt trước.
  if v_kind = 'HUY_CO_PHI' then
    if s.status_code = 'NHAP' then
      perform app.build_session_roster(s.id);
    end if;
    perform app.deduct_session_hours(s.id);
  end if;
  update app.session_attendance set is_active = false where session_id = s.id and is_active;
  -- Lưu lý do và ghi chú huỷ (BUOI-04: BUOI-01, BUOI-02 hiện lại lý do).
  update app.class_session set status_code = v_kind, cancel_reason_code = p_reason_code, cancel_note = nullif(btrim(coalesce(p_note, '')), '') where id = s.id;

  -- Luật R-BUOI-06: trung tâm huỷ thì tự thêm một buổi vào cuối lịch, đánh lại số buổi.
  -- A-23-21 (G18): buổi học bù, bổ trợ không đánh số nên huỷ không đẩy lịch lớp, không thêm buổi Chính.
  if v_center and app.session_type_numbered(s.type_code) then
    select coalesce(jsonb_agg(jsonb_build_object('start_time', sl.start_time, 'end_time', sl.end_time, 'repeat_weeks', sl.repeat_weeks,
                                                 'first_date', sl.first_date, 'id', sl.id)), '[]'::jsonb)
      into v_slots from app.class_slot sl where sl.class_id = c.id and sl.is_active;
    select x.session_date, x.start_time, x.end_time, sl.id as slot_id, sl.teacher_id, sl.assistant_id, sl.room_id
      into n
      from app.compute_class_schedule(c.branch_id,
             (select max(session_date) from app.class_session where class_id = c.id and status_code in ('NHAP', 'DA_CHOT', 'DONE', 'HUY_CO_PHI')) + 1,
             1, v_slots) x
      join app.class_slot sl on sl.id = (v_slots -> x.slot_no ->> 'id')::uuid
     limit 1;
    if n.session_date is not null then
      -- Luật R-LOP-08 (08/12): người dạy (xét riêng GV, TG) đã có buổi chồng giờ thì buổi thêm không có người đó, ghi nhãn cần xếp.
      v_teacher := case when app.person_session_clash(n.teacher_id, n.session_date, n.start_time, n.end_time, null) is null
                        then n.teacher_id end;
      v_assistant := case when app.person_session_clash(n.assistant_id, n.session_date, n.start_time, n.end_time, null) is null
                          then n.assistant_id end;
      insert into app.class_session (class_id, branch_id, slot_id, session_date, start_time, end_time, teacher_id, assistant_id, room_id, staff_note)
      values (c.id, c.branch_id, n.slot_id, n.session_date, n.start_time, n.end_time, v_teacher, v_assistant, n.room_id,
              app.staff_drop_note(n.teacher_id is not null and v_teacher is null, n.assistant_id is not null and v_assistant is null))
      returning id into v_made;
      -- 973 (dòng 117): buổi huỷ trỏ tới buổi thêm vào cuối lịch để màn buổi hiện «Buổi thay thế».
      update app.class_session set replacement_session_id = v_made where id = s.id;
    end if;
    perform app.renumber_class_sessions(c.id);
    update app.class set expected_end_date = (select max(session_date) from app.class_session
                                               where class_id = c.id and status_code in ('NHAP', 'DA_CHOT', 'DONE', 'HUY_CO_PHI'))
     where id = c.id;
  end if;
  return jsonb_build_object('status', v_kind, 'added_session_id', v_made);
end;
$$;

-- app.session_replacement: buổi thay thế của một buổi đã huỷ. Ai gọi: người xem được buổi (Buổi · Xem). Ra: {id, session_date, session_no} hoặc null.
create or replace function app.session_replacement(p_session_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  s app.class_session;
  r app.class_session;
begin
  s := app.assert_session_access(p_session_id, 'SESSION', 'XEM');
  if s.replacement_session_id is null then
    return null;
  end if;
  select * into r from app.class_session where id = s.replacement_session_id;
  return jsonb_build_object('id', r.id, 'session_date', r.session_date, 'session_no', r.session_no, 'start_time', r.start_time);
end;
$$;
revoke execute on function app.session_replacement(uuid) from public, anon;
grant execute on function app.session_replacement(uuid) to authenticated;

-- ---------------------------------------------------------------------------
-- 3. Kiểm trước khi Đóng lớp (dòng 20)
-- app.class_close_check: em đang ở lớp còn giờ (cùng điều kiện app.class_students_with_hours, R-LOP-04).
-- Ai gọi: người xem được lớp ở cơ sở của lớp (Lớp · Xem). Ra: [{enrollment_id, enrollment_code, student_id, student_name, hours}].
-- ---------------------------------------------------------------------------
create or replace function app.class_close_check(p_class_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  c app.class;
begin
  select * into c from app.class where id = p_class_id;
  if c.id is null then
    perform app.raise_error('HMT_KHONG_TIM_THAY', 'Không tìm thấy lớp.');
  end if;
  perform app.assert_can('CLASS', 'XEM', c.branch_id);
  return coalesce((
    select jsonb_agg(jsonb_build_object('enrollment_id', e.id, 'enrollment_code', e.code, 'student_id', s.id,
                                        'student_name', s.full_name, 'hours', x.hours) order by s.full_name)
      from app.enrollment_class ec
      join app.enrollment e on e.id = ec.enrollment_id
      join app.student s on s.id = e.student_id
      cross join lateral (select app.enrollment_hours_balance(e.id) as hours) x
     where ec.class_id = p_class_id and ec.end_date is null
       and e.status_code in ('DA_XEP_LOP', 'DANG_HOC', 'BAO_LUU')
       and x.hours > 0), '[]'::jsonb);
end;
$$;
revoke execute on function app.class_close_check(uuid) from public, anon;
grant execute on function app.class_close_check(uuid) to authenticated;

-- ---------------------------------------------------------------------------
-- 4. Người trình không tự duyệt lớp (dòng 119)
-- ---------------------------------------------------------------------------
insert into app.setting_def (key, name, value_type, unit, min_value, max_value, value, allow_branch_override, module, legacy_ref, description)
values ('class_self_approval_allowed', 'Người trình được tự duyệt lớp', 'BOOL', null, null, null, 'false', true, 'VAN_HANH_LOP', null,
        'Có: người trình lớp tự bấm Xác nhận, Duyệt được (cơ sở chỉ có một người duyệt). Không: phải người khác duyệt; Admin luôn được.')
on conflict (key) do nothing;

-- app.transition_class (bản 943): chặn người trình tự xác nhận, duyệt.
-- Chép từ bản mới nhất mig 943 (giữ luật Huỷ lớp cần lý do, cancelled_with_class), thêm HMT_LOP_TU_DUYET.
create or replace function app.transition_class(p_id uuid, p_to text, p_note text default null)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  c app.class;
  v_event text;
  v_created integer := 0;
  v_names text[];
begin
  select * into c from app.class where id = p_id for update;
  if c.id is null then
    perform app.raise_error('HMT_KHONG_TIM_THAY', 'Không tìm thấy lớp.');
  end if;
  -- Luật R-LOP-01: đường đi hợp lệ.
  if not ((c.status_code = 'NHAP' and p_to in ('DA_TRINH', 'HUY'))
       or (c.status_code = 'DA_TRINH' and p_to in ('DA_XAC_NHAN', 'TU_CHOI', 'NHAP', 'HUY'))
       or (c.status_code = 'DA_XAC_NHAN' and p_to in ('DA_DUYET', 'TU_CHOI', 'NHAP', 'HUY'))
       or (c.status_code = 'DA_DUYET' and p_to in ('DA_DONG', 'HUY'))
       or (c.status_code = 'TU_CHOI' and p_to in ('NHAP', 'HUY'))) then
    perform app.raise_error('HMT_LOP_CHUYEN_SAI', format('Lớp đang ở "%s" không chuyển được sang "%s".',
      (select name from app.catalog_item where catalog_code = 'CLASS_STATUS' and code = c.status_code),
      (select name from app.catalog_item where catalog_code = 'CLASS_STATUS' and code = p_to)));
  end if;

  -- Quyền theo từng đường đi (R-LOP-02).
  if p_to = 'DA_TRINH' or (c.status_code = 'TU_CHOI' and p_to = 'NHAP') or (c.status_code = 'NHAP' and p_to = 'HUY') then
    perform app.assert_can('CLASS', 'SUA', c.branch_id);
  elsif p_to = 'NHAP' then
    -- Đưa về Nháp từ Đã trình, Đã xác nhận: người trình hoặc quản lý cơ sở đều bấm được.
    if c.submitted_by is distinct from auth.uid() then
      perform app.assert_can('CLASS', 'DUYET', c.branch_id);
    else
      perform app.assert_can('CLASS', 'SUA', c.branch_id);
    end if;
  elsif p_to = 'HUY' then
    perform app.assert_can('CLASS', 'HUY', c.branch_id);
  else
    perform app.assert_can('CLASS', 'DUYET', c.branch_id);
  end if;
  -- 973 (Soi UX dòng 119, Chat chọn B 19:52): người trình không tự Xác nhận, Duyệt lớp của mình (như phiếu nghiệp vụ), trừ Admin;
  -- tham số class_self_approval_allowed (mặc định Không, ghi đè theo cơ sở) cho phép khi cơ sở chỉ có một người duyệt.
  if p_to in ('DA_XAC_NHAN', 'DA_DUYET') and c.submitted_by = auth.uid()
     and not ('ADMIN' = any (app.current_roles()))
     and not app.get_setting_bool('class_self_approval_allowed', c.branch_id) then
    perform app.raise_error('HMT_LOP_TU_DUYET', 'Người trình lớp không tự xác nhận hoặc duyệt lớp của mình. Nhờ người duyệt khác của cơ sở.');
  end if;

  -- Luật R-LOP-03: trình lớp bắt buộc có thời khoá biểu.
  if p_to = 'DA_TRINH' and not exists (select from app.class_slot where class_id = p_id and is_active) then
    perform app.raise_error('HMT_LOP_THIEU_THOI_KHOA_BIEU', 'Trình lớp cần có thời khoá biểu (ít nhất một khung giờ).');
  end if;
  -- Luật R-LOP-07: trình lớp chung phải có khung chương trình (sau tham số, xem app.assert_class_curriculum).
  if p_to = 'DA_TRINH' then
    perform app.assert_class_curriculum(p_id);
  end if;
  -- Từ chối bắt buộc nêu lý do.
  if p_to = 'TU_CHOI' and btrim(coalesce(p_note, '')) = '' then
    perform app.raise_error('HMT_LOP_CAN_LY_DO', 'Từ chối lớp cần ghi lý do.');
  end if;
  -- Luật mig 943 (Soi UX 22/12): huỷ lớp không hoàn tác được, bắt buộc nêu lý do.
  if p_to = 'HUY' and btrim(coalesce(p_note, '')) = '' then
    perform app.raise_error('HMT_LOP_CAN_LY_DO', 'Huỷ lớp cần ghi lý do.');
  end if;
  -- Luật R-LOP-04: đóng lớp bị chặn nếu còn học sinh còn giờ (liệt kê tên).
  if p_to = 'DA_DONG' then
    v_names := app.class_students_with_hours(p_id);
    if coalesce(array_length(v_names, 1), 0) > 0 then
      perform app.raise_error('HMT_LOP_CON_HOC_SINH_CON_GIO', 'Không đóng được lớp, còn học sinh còn giờ: ' || array_to_string(v_names, ', ') || '.');
    end if;
  end if;
  -- Luật R-LOP-04: huỷ lớp bị chặn nếu đã có buổi Done.
  if p_to = 'HUY' and exists (select from app.class_session where class_id = p_id and status_code = 'DONE') then
    perform app.raise_error('HMT_LOP_DA_CO_BUOI_DONE', 'Không huỷ được lớp đã có buổi Done.');
  end if;

  update app.class set status_code = p_to,
         submitted_by = case when p_to = 'DA_TRINH' then auth.uid() when p_to = 'NHAP' then null else submitted_by end
   where id = p_id;

  -- Luật R-LOP-03: duyệt xong thì tự sinh buổi từ thời khoá biểu.
  if p_to = 'DA_DUYET' then
    v_created := app.generate_class_sessions(p_id, c.start_date);
  end if;
  -- Huỷ lớp: các buổi chưa Done chuyển Huỷ không tính phí, đánh dấu «huỷ theo lớp» (mig 943: không tạo lại, nhãn «Huỷ · Theo lớp»).
  if p_to = 'HUY' then
    update app.class_session set status_code = 'HUY_KHONG_PHI', cancelled_with_class = true
     where class_id = p_id and status_code in ('NHAP', 'DA_CHOT');
  end if;

  v_event := case p_to when 'DA_TRINH' then 'TRINH' when 'DA_XAC_NHAN' then 'XAC_NHAN' when 'DA_DUYET' then 'DUYET'
                       when 'TU_CHOI' then 'TU_CHOI' when 'NHAP' then 'VE_NHAP' when 'DA_DONG' then 'DONG' else 'HUY' end;
  perform app.class_add_event(p_id, v_event, c.status_code, p_to, p_note);
  return jsonb_build_object('to', p_to, 'sessions_created', v_created,
                            'warnings', case when p_to = 'DA_DUYET' then app.class_clash_warnings(p_id) else '[]'::jsonb end);
end;
$$;


select set_config('hmt.migration', '', false);
