-- Migration 973 (Code D, 22/12/2026, Chat cấp số 19:38): Đào tạo Lô 3 phần máy chủ (Soi UX dao-tao.csv dòng 117, 20).
-- (1) Dòng 117 Huỷ buổi: thêm lý do của trung tâm «Khác» (TT_KHAC, cần ghi chú). Hàm huỷ xét trung tâm/học sinh theo cột applies_to
--     (anh chốt 16/10), không theo tiền tố mã. Buổi huỷ nhớ buổi thêm vào cuối lịch (replacement_session_id);
--     app.session_replacement(buổi) trả buổi đó để màn buổi hiện liên kết «Buổi thay thế».
-- (2) Dòng 20 Đóng lớp: app.class_close_check(lớp) liệt kê em còn giờ (ghi danh, số giờ) để hộp Đóng lớp báo TRƯỚC khi bấm
--     (luật chặn vẫn ở transition_class, R-LOP-04).
-- Thân cancel_session chép bản 808, chỉ sửa đoạn ghi «973». SQL động: không.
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

select set_config('hmt.migration', '', false);
