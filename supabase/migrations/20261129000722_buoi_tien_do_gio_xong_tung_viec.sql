-- Migration 722 (Code B, 29/11/2026, B-29-01): tiến độ buổi và giờ xong từng việc (BA Cổng Giáo viên bản 1 mục 2, 3; anh Trường OK 29/11 21:25).
-- (1) Cột mới ở app.class_session, hệ thống ghi MỘT lần (lần đầu việc đủ), không ai sửa tay; buổi cũ để trống, không suy ngược:
--     closed_at (lúc chốt danh sách: hạn điểm danh tính từ lúc chốt nếu chốt muộn), attendance_done_at (giáo viên điểm danh đủ),
--     review_done_at (nhận xét hoặc điểm kiểm tra đủ các em có mặt), homework_done_at (chấm BTVN buổi trước đủ; buổi trước không giao thì để trống),
--     parent_sent_at (đã xuất phiếu cho đủ các em có mặt, R-V2-38). Dùng cho báo cáo tháng tách khâu (R-GV-06). KHÔNG đổi dấu Đúng/Trễ hạn (R-GV-05)
--     và KHÔNG đổi 5 trạng thái buổi.
-- (2) app.session_progress(buổi): số đếm tiến độ, MỘT nơi tính cho nhãn (migration 723), cổng GV và CRM.
-- (3) app.stamp_session_tasks(buổi): ghi các cột ở (1); trigger cấp câu lệnh trên các bảng điểm danh, nhận xét, điểm kiểm tra, cờ đã xuất, kết quả BTVN
--     gọi hàm này cho mỗi buổi bị đụng, nên mọi hàm ghi hiện có (giáo viên, vận hành, nhập thay) đều được ghi giờ mà không phải sửa từng hàm.
select set_config('hmt.migration', 'on', false);
alter table app.class_session
  add column closed_at timestamptz,
  add column attendance_done_at timestamptz,
  add column review_done_at timestamptz,
  add column homework_done_at timestamptz,
  add column parent_sent_at timestamptz;
comment on column app.class_session.closed_at is 'Lúc buổi chuyển Nháp sang Đã chốt (hệ thống ghi). Null: chốt trước 29/11/2026.';
comment on column app.class_session.attendance_done_at is 'Lần đầu giáo viên điểm danh đủ mọi dòng (hệ thống ghi một lần).';
comment on column app.class_session.review_done_at is 'Lần đầu nhận xét (hoặc điểm kiểm tra) đủ mọi em có mặt (hệ thống ghi một lần).';
comment on column app.class_session.homework_done_at is 'Lần đầu chấm BTVN buổi trước đủ mọi em có mặt; null khi buổi trước không giao (hệ thống ghi một lần).';
comment on column app.class_session.parent_sent_at is 'Lần đầu đã xuất phiếu nhận xét cho đủ mọi em có mặt (R-V2-38; hệ thống ghi một lần).';
select set_config('hmt.migration', '', false);

-- Trigger ghi lúc chốt: buổi chuyển NHAP sang DA_CHOT (tự chốt hay chốt tay) thì ghi closed_at nếu chưa có.
create or replace function app.tg_session_closed_at()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if new.status_code = 'DA_CHOT' and old.status_code = 'NHAP' and new.closed_at is null then
    new.closed_at := now();
  end if;
  return new;
end;
$$;
create trigger class_session_closed_at before update of status_code on app.class_session
  for each row execute function app.tg_session_closed_at();

-- app.session_progress(buổi): tiến độ một buổi (nội bộ, gọi từ hàm security definer đã kiểm quyền).
-- Kết quả jsonb: attendance_done/attendance_total (dòng đang hiệu lực giáo viên đã tích / mọi dòng), content_done (có ít nhất một dòng nội dung;
-- buổi kiểm tra không đòi nên luôn true, Q-252), review_done/review_total (em có mặt, đi muộn đã nhận xét đủ tiêu chí đang bật hoặc đã chấm điểm kiểm tra
-- / số em có mặt, đi muộn), homework_state, homework_done/homework_total (chấm BTVN buổi trước, theo app.homework_progress; DAU_LOP, KHONG_GIAO: 0/0),
-- exported_done/exported_total (em có mặt đã xuất phiếu / số em có mặt, R-V2-38), mismatch (số dòng hai cột giáo viên, vận hành đều có và khác nhau, R-DD-06).
create or replace function app.session_progress(p_session app.class_session)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_exam boolean := app.session_is_exam(p_session);
  v_att_total integer;
  v_att_done integer;
  v_present integer;
  v_reviewed integer;
  v_exported integer;
  v_mismatch integer;
  v_hw jsonb;
begin
  select count(*),
         count(*) filter (where a.teacher_status_code is not null),
         count(*) filter (where a.present),
         count(*) filter (where a.present and a.reviewed),
         count(*) filter (where a.present and a.exported),
         count(*) filter (where a.teacher_status_code is not null and a.ops_status_code is not null
                            and a.ops_status_code <> a.teacher_status_code)
    into v_att_total, v_att_done, v_present, v_reviewed, v_exported, v_mismatch
    from (
      select sa.teacher_status_code, sa.ops_status_code,
             sa.teacher_status_code in ('CO_MAT', 'DI_MUON') as present,
             -- Luật R-V2-20: buổi kiểm tra đủ khi em đã được chấm điểm.
             -- Luật R-V2-19, R-GV-04: buổi thường đủ khi có tiêu chí đang bật và không còn ô Chưa đánh giá.
             case when v_exam then exists (select from app.exam_score es where es.attendance_id = sa.id and es.graded)
                  else exists (select from app.session_review_criterion rc where rc.session_id = sa.session_id and rc.enabled)
                       and not exists (select from app.session_review_criterion rc
                                        where rc.session_id = sa.session_id and rc.enabled
                                          and not exists (select from app.session_review_score sc
                                                           where sc.attendance_id = sa.id and sc.session_criterion_id = rc.id
                                                             and sc.state <> 'CHUA_DANH_GIA')) end as reviewed,
             -- Luật R-V2-38: một cờ Đã xuất cho mỗi em mỗi buổi.
             coalesce((select r.exported from app.session_student_review r where r.attendance_id = sa.id), false) as exported
        from app.session_attendance sa
       where sa.session_id = p_session.id and sa.is_active
    ) a;
  -- Luật R-GV-10, R-GV-11, R-V2-35: chấm BTVN buổi trước chỉ khi buổi trước có giao.
  v_hw := app.homework_progress(p_session.id);
  return jsonb_build_object(
    'attendance_done', v_att_done, 'attendance_total', v_att_total,
    'content_done', v_exam or app.session_has_content(p_session.id),
    'review_done', v_reviewed, 'review_total', v_present, 'is_exam', v_exam,
    'homework_state', v_hw ->> 'state',
    'homework_done', case when v_hw ->> 'state' = 'CAN_CHAM' then (v_hw ->> 'done')::integer else 0 end,
    'homework_total', case when v_hw ->> 'state' = 'CAN_CHAM' then (v_hw ->> 'present')::integer else 0 end,
    'exported_done', v_exported, 'exported_total', v_present,
    'mismatch', v_mismatch);
end;
$$;

-- app.stamp_session_tasks(buổi): ghi lần đầu giờ xong từng việc (nội bộ; trigger gọi). Chỉ buổi Đã chốt hoặc Done; cột đã có giá trị thì giữ nguyên
-- (bỏ tích sau đó không xoá giờ đã ghi). Giờ gửi phụ huynh ghi được cả sau Done vì phiếu xuất sau khi buổi hoàn tất (R-V2-38).
create or replace function app.stamp_session_tasks(p_session_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  s app.class_session;
  p jsonb;
begin
  select * into s from app.class_session where id = p_session_id;
  if s.id is null or s.status_code not in ('DA_CHOT', 'DONE') then
    return;
  end if;
  if s.attendance_done_at is not null and s.review_done_at is not null and s.parent_sent_at is not null
     and (s.homework_done_at is not null or s.status_code = 'DONE') then
    return;
  end if;
  p := app.session_progress(s);
  update app.class_session
     set -- Luật: điểm danh xong khi mọi dòng đang hiệu lực có ô giáo viên.
         attendance_done_at = case when attendance_done_at is null and (p ->> 'attendance_total')::integer > 0
                                        and (p ->> 'attendance_done')::integer = (p ->> 'attendance_total')::integer
                                   then now() else attendance_done_at end,
         -- Luật: nhận xét xong khi mọi em có mặt, đi muộn đã đủ (có ít nhất một em).
         review_done_at = case when review_done_at is null and (p ->> 'review_total')::integer > 0
                                    and (p ->> 'review_done')::integer = (p ->> 'review_total')::integer
                               then now() else review_done_at end,
         -- Luật: chấm BTVN buổi trước xong khi buổi trước có giao và đủ mọi em có mặt.
         homework_done_at = case when homework_done_at is null and (p ->> 'homework_total')::integer > 0
                                      and (p ->> 'homework_done')::integer = (p ->> 'homework_total')::integer
                                 then now() else homework_done_at end,
         -- Luật: gửi phụ huynh xong khi mọi em có mặt đã có cờ Đã xuất.
         parent_sent_at = case when parent_sent_at is null and (p ->> 'exported_total')::integer > 0
                                    and (p ->> 'exported_done')::integer = (p ->> 'exported_total')::integer
                               then now() else parent_sent_at end
   where id = s.id
     and (attendance_done_at is null or review_done_at is null or homework_done_at is null or parent_sent_at is null);
end;
$$;

-- Trigger cấp câu lệnh: mỗi buổi bị đụng gọi stamp_session_tasks một lần (không lặp theo từng dòng).
create or replace function app.tg_stamp_session_tasks()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_id uuid;
begin
  for v_id in select distinct session_id from new_rows where session_id is not null loop
    perform app.stamp_session_tasks(v_id);
  end loop;
  return null;
end;
$$;
-- Kết quả BTVN gắn với buổi giao bài; buổi được ghi giờ là buổi chấm (graded_session_id).
create or replace function app.tg_stamp_session_tasks_homework()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_id uuid;
begin
  for v_id in select distinct graded_session_id from new_rows where graded_session_id is not null loop
    perform app.stamp_session_tasks(v_id);
  end loop;
  return null;
end;
$$;
revoke execute on function app.session_progress(app.class_session), app.stamp_session_tasks(uuid), app.tg_session_closed_at(),
  app.tg_stamp_session_tasks(), app.tg_stamp_session_tasks_homework() from public, anon, authenticated;

create trigger session_attendance_stamp_ins after insert on app.session_attendance
  referencing new table as new_rows for each statement execute function app.tg_stamp_session_tasks();
create trigger session_attendance_stamp_upd after update on app.session_attendance
  referencing new table as new_rows for each statement execute function app.tg_stamp_session_tasks();
create trigger session_review_score_stamp_ins after insert on app.session_review_score
  referencing new table as new_rows for each statement execute function app.tg_stamp_session_tasks();
create trigger session_review_score_stamp_upd after update on app.session_review_score
  referencing new table as new_rows for each statement execute function app.tg_stamp_session_tasks();
create trigger exam_score_stamp_ins after insert on app.exam_score
  referencing new table as new_rows for each statement execute function app.tg_stamp_session_tasks();
create trigger exam_score_stamp_upd after update on app.exam_score
  referencing new table as new_rows for each statement execute function app.tg_stamp_session_tasks();
create trigger session_student_review_stamp_ins after insert on app.session_student_review
  referencing new table as new_rows for each statement execute function app.tg_stamp_session_tasks();
create trigger session_student_review_stamp_upd after update on app.session_student_review
  referencing new table as new_rows for each statement execute function app.tg_stamp_session_tasks();
create trigger homework_result_stamp_ins after insert on app.homework_result
  referencing new table as new_rows for each statement execute function app.tg_stamp_session_tasks_homework();
create trigger homework_result_stamp_upd after update on app.homework_result
  referencing new table as new_rows for each statement execute function app.tg_stamp_session_tasks_homework();
