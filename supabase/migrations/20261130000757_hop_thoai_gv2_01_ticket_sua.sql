-- Migration 757 (Code B, 30/11/2026, B-30-20, Chat cấp số 15:50, Chat chốt luật phần Báo vận hành 16:00): DB cho hai hộp thoại GV2-01 (canvas GV2 v10):
-- «Gửi ticket sửa nhận xét hoặc điểm danh» (GV2-01_hop_thoai_ticket) và «Báo vận hành» (GV2-01_hop_thoai_bao_van_hanh). Code E dựng giao diện sau.
-- Anh Trường chốt 30/11 16:05 (thư Chat): báo vận hành KHÔNG giao riêng một đội; CSKH, Quản lý cơ sở, Admin đều thấy trong phạm vi cơ sở, ai nhận thì giao cho mình.
-- Luật: R-V2-21 (sau Done giáo viên không tự sửa, gửi ticket), BA Cổng GV 7.6, 11; R-GV-08 (chỉ giáo viên, trợ giảng của buổi); AS-06 (danh mục không xoá).
-- Làm gì:
--   1. Danh mục mở SESSION_EDIT_REASON (ô «Lý do» của hộp thoại): 4 mục đúng khung laptop; Admin thêm, đổi tên, thứ tự, Ngừng ở màn Danh mục.
--   2. app.session_edit_request thêm reason_code (mã lý do danh mục); yêu cầu cũ để trống. Cột reason (mô tả giáo viên ghi) giữ nguyên nghĩa.
--   3. app.teacher_session_edit_options(buổi): hai nhóm con có edit_target (Sửa nhận xét, Sửa điểm danh), danh sách lý do, danh sách em của buổi
--      kèm loại sửa đang mở; giao diện không viết cứng mã nhóm con. Form tạo ticket GV-14 (app.teacher_ticket_options) vẫn ẩn hai nhóm con này.
--   4. app.teacher_create_ticket: nhóm con có edit_target bắt buộc reason_code (đang dùng trong danh mục).
--   5. app.session_edit_requests: trả thêm mã, tên lý do, mô tả.
--   6. «Báo vận hành» (buổi Nháp, tới giờ học, danh sách chưa chốt): TÁI DÙNG ticket giáo viên, nhóm con mới GV_10_07 «Báo vận hành» (nhóm Buổi học),
--      mức Cao, KHÔNG gán đội (CSKH, Quản lý cơ sở, Admin thấy theo phạm vi Ticket · Xem; ai nhận thì app.assign_ticket cho mình với đội của mình;
--      không thêm đội mới), hạn xử lý đọc tham số ops_report_resolve_hours (mặc định 1 giờ, ghi đè theo cơ sở, QT-09).
--      Ticket gắn buổi (cột mới app.ticket.session_id); mỗi buổi một báo vận hành đang mở, gửi lần hai trả báo đã có. Hiện ở Hỗ trợ/Ticket;
--      «Việc của tôi» làm sau (Chat giao thẻ). Form tạo ticket GV-14 ẩn nhóm con này (cần buổi).
-- Chỉ mục: ticket_session_idx (khoá ngoại session_id), ticket_ops_report_open_uidx (chống trùng báo vận hành đang mở). Phần (a) không thêm
--   (đọc theo session_attendance (session_id), session_edit_request_session_idx; danh mục theo unique (catalog_code, code)).
select set_config('hmt.migration', 'on', false);

-- ---------------------------------------------------------------------------
-- 1. Danh mục lý do sửa sau Done
-- ---------------------------------------------------------------------------
insert into app.catalog (code, name, kind, description, sort_order)
select 'SESSION_EDIT_REASON', 'Lý do sửa sau Done', 'MO',
       'Ô «Lý do» khi giáo viên gửi ticket sửa nhận xét hoặc điểm danh của buổi đã Done (GV2-01).',
       (select coalesce(max(sort_order), 0) + 1 from app.catalog)
 where not exists (select from app.catalog where code = 'SESSION_EDIT_REASON');
-- Chữ lấy đúng khung GV2-01_hop_thoai_ticket (canvas v10). Dữ liệu cấu hình nạp ban đầu, không phải luật trong hàm.
insert into app.catalog_item (catalog_code, code, name, sort_order) values
  ('SESSION_EDIT_REASON', 'CHAM_NHAM_MUC', 'Chấm nhầm mức tiêu chí', 1),
  ('SESSION_EDIT_REASON', 'LOI_CHU_SAI_TEN', 'Nhận xét có lỗi chữ hoặc sai tên', 2),
  ('SESSION_EDIT_REASON', 'NHAP_NHAM_EM', 'Nhập nhầm em', 3),
  ('SESSION_EDIT_REASON', 'KHAC', 'Khác', 4)
on conflict (catalog_code, code) do nothing;

-- ---------------------------------------------------------------------------
-- 2. Mã lý do trên yêu cầu sửa
-- ---------------------------------------------------------------------------
alter table app.session_edit_request
  add column reason_catalog text not null default 'SESSION_EDIT_REASON' check (reason_catalog = 'SESSION_EDIT_REASON'),
  add column reason_code text,
  add constraint session_edit_request_reason_fk foreign key (reason_catalog, reason_code) references app.catalog_item (catalog_code, code);
comment on column app.session_edit_request.reason_code is 'Lý do giáo viên chọn (danh mục SESSION_EDIT_REASON, migration 757). Yêu cầu tạo trước 757 để trống.';

-- ---------------------------------------------------------------------------
-- 3. Lựa chọn cho hộp thoại «Gửi ticket sửa nhận xét hoặc điểm danh»
-- ---------------------------------------------------------------------------
-- app.teacher_session_edit_options(buổi) -> {categories: [{code, name, edit_target}], reasons: [{code, name}],
--   students: [{id, name, status_code, open_targets}]}. open_targets: loại sửa em đang có yêu cầu mở (Chờ duyệt, Đã duyệt).
-- Ai gọi: giáo viên, trợ giảng của chính buổi (R-GV-08). Buổi phải Done (R-V2-21). Phân hệ Aftersale bật ở cơ sở của buổi.
-- Lỗi: HMT_KHONG_TIM_THAY, HMT_KHONG_CO_QUYEN, HMT_BUOI_CHUA_DONE, HMT_PHAN_HE_CHUA_BAT.
create or replace function app.teacher_session_edit_options(p_session_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  s app.class_session;
begin
  select * into s from app.class_session where id = p_session_id;
  if s.id is null then
    perform app.raise_error('HMT_KHONG_TIM_THAY', 'Không tìm thấy buổi.');
  end if;
  -- Luật R-GV-08: chỉ giáo viên, trợ giảng của buổi (cùng điều kiện app.check_session_edit_target).
  if not app.has_role_or_admin(array['TEACHER', 'TA'])
     or ((select auth.uid()) is distinct from s.teacher_id and (select auth.uid()) is distinct from s.assistant_id) then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Chỉ giáo viên, trợ giảng của buổi gửi được yêu cầu sửa buổi này.');
  end if;
  perform app.require_feature('AFTERSALE', s.branch_id);
  -- Luật R-V2-21: buổi chưa Done thì sửa thẳng trên màn Buổi dạy.
  if s.status_code <> 'DONE' then
    perform app.raise_error('HMT_BUOI_CHUA_DONE', 'Buổi chưa Done: sửa thẳng trên màn Buổi dạy, không cần ticket.');
  end if;
  return jsonb_build_object(
    'categories', coalesce((select jsonb_agg(jsonb_build_object('code', c.code, 'name', c.name, 'edit_target', c.edit_target)
                                             order by g.sort_order, c.sort_order)
                              from app.ticket_category c join app.ticket_category g on g.code = c.parent_code
                             where c.kind = 'SUBGROUP' and c.ticket_type = 'GV' and c.edit_target is not null and c.is_active and g.is_active), '[]'::jsonb),
    'reasons', coalesce((select jsonb_agg(jsonb_build_object('code', i.code, 'name', i.name) order by i.sort_order, i.name)
                           from app.catalog_item i where i.catalog_code = 'SESSION_EDIT_REASON' and i.is_active), '[]'::jsonb),
    'students', coalesce((select jsonb_agg(jsonb_build_object('id', st.id, 'name', st.full_name, 'status_code', a.teacher_status_code,
                                             'open_targets', coalesce((select jsonb_agg(r.target order by r.target) from app.session_edit_request r
                                                                        where r.attendance_id = a.id and r.status_code in ('CHO_DUYET', 'DA_DUYET')), '[]'::jsonb))
                                           order by st.full_name)
                            from app.session_attendance a join app.student st on st.id = a.student_id
                           where a.session_id = s.id and a.is_active), '[]'::jsonb));
end;
$$;
revoke execute on function app.teacher_session_edit_options(uuid) from public, anon, authenticated;
grant execute on function app.teacher_session_edit_options(uuid) to authenticated;

-- ---------------------------------------------------------------------------
-- 4. Tạo ticket: nhóm con sửa sau Done bắt buộc lý do danh mục
-- ---------------------------------------------------------------------------
-- app.teacher_create_ticket: chép bản 20261129000729, thêm (757): nhóm con có edit_target bắt buộc reason_code đang dùng
-- trong danh mục SESSION_EDIT_REASON; lưu vào yêu cầu sửa. Quyền, các luật khác giữ nguyên.
create or replace function app.teacher_create_ticket(p_data jsonb)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_class uuid := nullif(p_data ->> 'class_id', '')::uuid;
  v_student uuid := nullif(p_data ->> 'student_id', '')::uuid;
  v_session uuid := nullif(p_data ->> 'session_id', '')::uuid;
  v_reason_code text := nullif(btrim(p_data ->> 'reason_code'), '');
  k app.class;
  v_target text;
  v_att uuid;
  v_result jsonb;
begin
  if not app.has_role_or_admin(array['TEACHER', 'TA']) then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Chỉ giáo viên, trợ giảng tạo được ticket giáo viên.');
  end if;
  if v_class is not null then
    select * into k from app.class where id = v_class;
    -- Luật R-CS-10: lớp phải thuộc cơ sở của người tạo và người tạo được phân công ở lớp đó.
    if k.id is null or (not app.has_role_or_admin('{}')
       and (k.branch_id is distinct from app.current_branch_id() or not app.is_assigned_to_class(k.id))) then
      perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn chỉ tạo ticket cho lớp mình được phân công.');
    end if;
    if v_student is not null and not exists (select from app.enrollment_class ec join app.enrollment e on e.id = ec.enrollment_id
                                              where ec.class_id = k.id and ec.end_date is null and e.student_id = v_student) then
      perform app.raise_error('HMT_EM_KHONG_TRONG_LOP', 'Học sinh này không đang học trong lớp đã chọn.');
    end if;
  elsif v_student is not null then
    perform app.raise_error('HMT_THIEU_THONG_TIN', 'Chọn lớp trước khi chọn học sinh.');
  end if;
  -- Luật BA 7.6: nhóm con «Sửa điểm danh», «Sửa nhận xét» gắn buổi + học sinh; kiểm trước khi tạo ticket.
  select c.edit_target into v_target from app.ticket_category c
   where c.code = nullif(p_data ->> 'category_code', '') and c.kind = 'SUBGROUP' and c.ticket_type = 'GV' and c.is_active;
  if v_target is not null then
    if v_class is null then
      perform app.raise_error('HMT_THIEU_THONG_TIN', 'Ticket sửa sau Done cần chọn lớp, buổi và học sinh.');
    end if;
    v_att := app.check_session_edit_target(v_session, v_student, v_class, v_target);
    -- 757: ô «Lý do» bắt buộc, chọn từ danh mục (khung GV2-01_hop_thoai_ticket).
    if v_reason_code is null then
      perform app.raise_error('HMT_THIEU_THONG_TIN', 'Chọn lý do sửa.');
    end if;
    perform app.assert_catalog_code_active('SESSION_EDIT_REASON', v_reason_code);
  end if;
  -- Ticket thuộc cơ sở của lớp (Admin tạo cho lớp cơ sở khác); giáo viên vốn cùng cơ sở nên không đổi.
  v_result := app.create_ticket(p_data || jsonb_build_object('ticket_type', 'GV', 'channel_code', 'GIAO_VIEN_BAO')
    || case when k.id is not null then jsonb_build_object('branch_id', k.branch_id) else '{}'::jsonb end);
  if v_target is not null then
    insert into app.session_edit_request (ticket_id, session_id, attendance_id, student_id, branch_id, target, reason, reason_code)
    values ((v_result ->> 'id')::uuid, v_session, v_att, v_student, k.branch_id, v_target, btrim(p_data ->> 'description'), v_reason_code);
  end if;
  return v_result;
end;
$$;

-- ---------------------------------------------------------------------------
-- 5. Đọc yêu cầu sửa của một buổi: thêm lý do
-- ---------------------------------------------------------------------------
-- app.session_edit_requests: chép bản 20261129000729, thêm reason_code, reason_name (danh mục), reason (mô tả giáo viên ghi). Quyền giữ nguyên.
create or replace function app.session_edit_requests(p_session_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  perform app.assert_session_access(p_session_id, 'ATTENDANCE', 'XEM');
  return coalesce((
    select jsonb_agg(jsonb_build_object('ticket_id', r.ticket_id, 'ticket_code', t.code, 'student_id', r.student_id, 'target', r.target,
                                        'status_code', r.status_code, 'decision_note', r.decision_note, 'created_at', r.created_at,
                                        'reason_code', r.reason_code, 'reason_name', i.name, 'reason', r.reason)
                     order by r.created_at)
      from app.session_edit_request r join app.ticket t on t.id = r.ticket_id
      left join app.catalog_item i on i.catalog_code = r.reason_catalog and i.code = r.reason_code
     where r.session_id = p_session_id), '[]'::jsonb);
end;
$$;


-- ---------------------------------------------------------------------------
-- 6. Báo vận hành (GV2-01_hop_thoai_bao_van_hanh)
-- ---------------------------------------------------------------------------
-- Nhóm con mới trong nhóm Buổi học. Mã GV_10_07 là luật lõi (hàm dưới bám vào); Admin vẫn đổi tên, thứ tự ở màn cấu hình.
insert into app.ticket_category (code, name, kind, parent_code, ticket_type, nature_code, default_priority, sort_order, requires_student, requires_class, default_team)
values ('GV_10_07', 'Báo vận hành', 'SUBGROUP', 'GV_10', 'GV', 'HO_TRO', 'CAO', 70, false, true, null)
on conflict (code) do nothing;

-- Tham số hạn xử lý (QT-09: Admin sửa, ghi đè theo cơ sở). Số mặc định do Chat chốt 30/11 16:00.
insert into app.setting_def (key, name, value_type, unit, min_value, max_value, value, allow_branch_override, module, legacy_ref, description)
values
  ('ops_report_resolve_hours', 'Báo vận hành: hạn xử lý', 'INT', 'giờ', 1, 24, '1', true, 'AFTERSALE', 'QT-09',
   'Giáo viên bấm «Báo vận hành» khi đã tới giờ học mà danh sách học sinh chưa chốt: ticket phải xử lý xong trong bấy nhiêu giờ kể từ lúc gửi.')
on conflict (key) do nothing;

-- Ticket gắn buổi (hiện chỉ báo vận hành dùng). Cột không nhạy cảm: cấp đọc như các cột ticket khác (migration 740 cấp theo cột).
alter table app.ticket add column session_id uuid references app.class_session (id);
comment on column app.ticket.session_id is 'Buổi học của ticket «Báo vận hành» (migration 757). Ticket khác để trống.';
grant select (session_id) on app.ticket to authenticated;
-- app.ticket_rows_redacted: chép bản 20261130000740, chỉ thêm t.session_id ở cuối (dòng dựng lại phải đủ cột của app.ticket theo thứ tự).
create or replace function app.ticket_rows_redacted()
returns setof app.ticket
language sql
stable
set search_path = ''
as $$
  select (t.id, t.code, t.ticket_type, t.branch_id, t.title, t.description, t.channel_code, t.category_code, t.priority_code, t.status_code, t.team_code, t.assignee_id, t.parent_id, t.sender_user_id, t.student_id, t.class_id, t.enrollment_id, null::uuid, t.related_ticket_id, null::smallint, t.resolution, t.cancel_reason, t.response_due_at, t.resolve_due_at, t.first_response_at, t.resolved_at, t.closed_at, t.paused_at, t.created_at, t.created_by, t.updated_at, t.updated_by, t.complaint_date, null::text, null::text, null::text, t.escalation_level, t.escalated_at, t.escalated_by, t.is_demo, t.session_id)::app.ticket from app.ticket t;
$$;
-- Chỉ mục (lý do): khoá ngoại session_id.
create index ticket_session_idx on app.ticket (session_id) where session_id is not null;
-- Luật chống trùng (Chat chốt 30/11): mỗi buổi chỉ một báo vận hành đang mở.
create unique index ticket_ops_report_open_uidx on app.ticket (session_id)
  where category_code = 'GV_10_07' and status_code in ('MOI', 'DA_GIAO', 'DANG_XU_LY', 'CHO_THONG_TIN');

-- app.teacher_report_session_ops(buổi, ghi chú thêm) -> {id, code, existing}. existing = true: buổi đã có báo vận hành đang mở, trả báo đó.
-- Ai gọi: giáo viên, trợ giảng của chính buổi (R-GV-08). Điều kiện: buổi Nháp (chưa chốt danh sách), đã tới giờ học.
-- Ticket: loại Ticket giáo viên, nhóm con GV_10_07, mức theo nhóm con (Cao), Mới, chưa gán đội (ai nhận thì giao), hạn xử lý = lúc gửi + ops_report_resolve_hours
--   (tham số theo cơ sở của buổi); hạn phản hồi không muộn hơn hạn xử lý. Nội dung điền sẵn theo khung, thêm ghi chú nếu có.
-- Lỗi: HMT_KHONG_TIM_THAY, HMT_KHONG_CO_QUYEN, HMT_BUOI_DA_CHOT, HMT_CHUA_TOI_GIO_HOC, HMT_PHAN_HE_CHUA_BAT, HMT_TICKET_NHOM_SAI (nhóm con đã Ngừng).
create or replace function app.teacher_report_session_ops(p_session_id uuid, p_note text default null)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  s app.class_session;
  v_note text := nullif(btrim(coalesce(p_note, '')), '');
  v_found app.ticket;
  v_result jsonb;
  v_id uuid;
begin
  select * into s from app.class_session where id = p_session_id;
  if s.id is null then
    perform app.raise_error('HMT_KHONG_TIM_THAY', 'Không tìm thấy buổi.');
  end if;
  -- Luật R-GV-08: chỉ giáo viên, trợ giảng của buổi.
  if not app.has_role_or_admin(array['TEACHER', 'TA'])
     or ((select auth.uid()) is distinct from s.teacher_id and (select auth.uid()) is distinct from s.assistant_id) then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Chỉ giáo viên, trợ giảng của buổi báo vận hành được cho buổi này.');
  end if;
  perform app.require_feature('AFTERSALE', s.branch_id);
  if s.status_code <> 'NHAP' then
    perform app.raise_error('HMT_BUOI_DA_CHOT', 'Buổi không còn ở trạng thái Nháp (danh sách đã chốt): không cần báo vận hành.');
  end if;
  if now() < app.session_starts_at(s.id) then
    perform app.raise_error('HMT_CHUA_TOI_GIO_HOC', 'Chưa tới giờ học: danh sách sẽ được chốt trước giờ học.');
  end if;
  -- Luật chống trùng: buổi đã có báo vận hành đang mở thì trả báo đó.
  select * into v_found from app.ticket t
   where t.session_id = s.id and t.category_code = 'GV_10_07' and t.status_code in ('MOI', 'DA_GIAO', 'DANG_XU_LY', 'CHO_THONG_TIN');
  if v_found.id is not null then
    return jsonb_build_object('id', v_found.id, 'code', v_found.code, 'existing', true);
  end if;
  begin
    v_result := app.create_ticket(jsonb_build_object(
      'ticket_type', 'GV', 'channel_code', 'GIAO_VIEN_BAO', 'branch_id', s.branch_id, 'class_id', s.class_id, 'category_code', 'GV_10_07',
      'title', format('Báo vận hành · %s · Buổi %s', (select k.code from app.class k where k.id = s.class_id), s.session_no),
      'description', concat_ws(E'\n', 'Đã tới giờ học, danh sách học sinh chưa chốt', 'Ghi chú thêm: ' || v_note)));
    v_id := (v_result ->> 'id')::uuid;
    update app.ticket t
       set session_id = s.id,
           resolve_due_at = t.created_at + make_interval(hours => app.get_setting_int('ops_report_resolve_hours', s.branch_id)::integer),
           response_due_at = least(t.response_due_at, t.created_at + make_interval(hours => app.get_setting_int('ops_report_resolve_hours', s.branch_id)::integer))
     where t.id = v_id;
  exception when unique_violation then
    -- Hai lần bấm cùng lúc: lần sau trả báo đã có (chỉ mục ticket_ops_report_open_uidx).
    select * into v_found from app.ticket t
     where t.session_id = s.id and t.category_code = 'GV_10_07' and t.status_code in ('MOI', 'DA_GIAO', 'DANG_XU_LY', 'CHO_THONG_TIN');
    return jsonb_build_object('id', v_found.id, 'code', v_found.code, 'existing', true);
  end;
  return jsonb_build_object('id', v_id, 'code', v_result ->> 'code', 'existing', false);
end;
$$;
revoke execute on function app.teacher_report_session_ops(uuid, text) from public, anon, authenticated;
grant execute on function app.teacher_report_session_ops(uuid, text) to authenticated;

-- app.teacher_ticket_options: chép bản 20261129000729, thêm (757): ẩn nhóm con GV_10_07 «Báo vận hành» (gửi từ màn Buổi dạy).
create or replace function app.teacher_ticket_options()
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_branch uuid := app.current_branch_id();
begin
  -- Chỉ giáo viên, trợ giảng (R-CS-10, AS-05).
  if not app.has_role_or_admin(array['TEACHER', 'TA']) then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Chỉ giáo viên, trợ giảng dùng được màn này.');
  end if;
  perform app.require_feature('AFTERSALE', v_branch);
  return jsonb_build_object(
    'categories', coalesce((select jsonb_agg(jsonb_build_object(
        'code', c.code, 'name', c.name, 'group_code', g.code, 'group_name', g.name, 'nature_code', c.nature_code,
        'requires_student', c.requires_student, 'requires_class', c.requires_class) order by g.sort_order, c.sort_order)
      from app.ticket_category c join app.ticket_category g on g.code = c.parent_code
     where c.kind = 'SUBGROUP' and c.ticket_type = 'GV' and c.is_active and g.is_active
       -- Tạm ẩn nhóm con sửa sau Done cho tới khi form có ô Buổi.
       and c.edit_target is null
       -- 757: «Báo vận hành» chỉ gửi từ màn Buổi dạy (cần buổi), không hiện ở form GV-14.
       and c.code <> 'GV_10_07'), '[]'::jsonb),
    'classes', coalesce((select jsonb_agg(jsonb_build_object(
        'id', k.id, 'code', k.code,
        'subject_name', (select ci.name from app.catalog_item ci where ci.catalog_code = 'SUBJECT' and ci.code = k.subject_code),
        'students', coalesce((select jsonb_agg(jsonb_build_object('id', s.id, 'name', s.full_name) order by s.full_name)
                                from app.student s
                               where s.id in (select e.student_id from app.enrollment_class ec join app.enrollment e on e.id = ec.enrollment_id
                                               where ec.class_id = k.id and ec.end_date is null)), '[]'::jsonb)) order by k.code)
      from app.class k where k.status_code = 'DA_DUYET' and k.branch_id = v_branch and (app.has_role_or_admin('{}') or app.is_assigned_to_class(k.id))), '[]'::jsonb));
end;
$$;

select set_config('hmt.migration', '', false);
