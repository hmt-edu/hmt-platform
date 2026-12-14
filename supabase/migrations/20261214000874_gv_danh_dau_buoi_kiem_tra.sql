-- Giáo viên tự đánh dấu «Đây là buổi Kiểm tra» (Code C, 14/12/2026, Chat giao 11:20, anh chốt 11:03 và 11:32 H3). Thay R-V2-20 «loại buổi do vận hành đặt».
-- Luật: R-V2-20 (sửa), R-GV-08 (chỉ người được phân công), R-GV-23 (Done rồi thì giáo viên không đổi), R-GIO-04 (trừ giờ không đổi).
-- Làm gì:
--   1. Cột mới app.class_session.base_type_code: loại buổi trước khi đánh dấu, để bỏ dấu thì quay về đúng loại cũ (buổi chính hoặc củng cố).
--   2. Hàm app.set_session_exam_flag(buổi, là kiểm tra?): đổi type_code giữa CHINH hoặc CUNG_CO và KIEM_TRA.
--      Trigger class_session_review_form tự đổi form nhận xét (TIEU_CHI ↔ DIEM). Buổi chính, củng cố, kiểm tra cùng trừ giờ và cùng được đánh số
--      (app.session_type_deducts_hours, app.session_type_numbered) nên giờ học và số buổi không đổi.
--   Không đổi: buổi học bù, bổ trợ (khác trừ giờ, đánh số), kiểm tra giữa kỳ, cuối kỳ (do vận hành đặt).
--   Chặn khi đã có điểm của form hiện tại (HMT_BUOI_DA_CO_DIEM): đã có điểm kiểm tra khi bỏ dấu; đã có điểm nhận xét tiêu chí khi bật dấu.
--   Bật dấu: tự tạo cấu hình mặc định (điểm tổng, tối đa theo tham số exam_default_max_score); vận hành chỉnh phạm vi, điểm tối đa ở set_exam_config.
-- Chỉ mục: không cần, cột chỉ đọc theo buổi.

alter table app.class_session add column base_type_code text;
comment on column app.class_session.base_type_code is 'Loại buổi trước khi giáo viên đánh dấu Kiểm tra (CHINH hoặc CUNG_CO); null nếu chưa từng đánh dấu. Dùng để bỏ dấu quay về đúng loại cũ.';

-- app.set_session_exam_flag(buổi, là_kiểm_tra): ai gọi: người được xem là có quyền sửa buổi (giáo viên, trợ giảng được phân công; vận hành có Điểm danh · Sửa).
-- Kết quả: {type_code, review_form, is_exam}.
create or replace function app.set_session_exam_flag(p_session_id uuid, p_is_exam boolean)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  s app.class_session;
begin
  s := app.assert_session_access(p_session_id, 'ATTENDANCE', 'SUA');
  -- Luật R-GV-23: buổi Done thì chặn; huỷ hoặc đã thay thì không đổi.
  if s.status_code = 'DONE' then
    perform app.raise_error('HMT_BUOI_DA_DONE', 'Buổi đã Done: giáo viên không đổi loại buổi. Nhờ quản lý đào tạo sửa.');
  end if;
  if s.status_code not in ('NHAP', 'DA_CHOT') then
    perform app.raise_error('HMT_BUOI_KHONG_SUA', 'Buổi đã huỷ hoặc đã được thay bằng lịch mới nên không đổi loại buổi.');
  end if;
  if p_is_exam is null then
    perform app.raise_error('HMT_THIEU_THONG_TIN', 'Cần cho biết có phải buổi Kiểm tra hay không.');
  end if;
  if p_is_exam then
    -- Đã là buổi kiểm tra (kể cả giữa kỳ, cuối kỳ): không làm gì.
    if app.session_is_exam(s) then
      return jsonb_build_object('type_code', s.type_code, 'review_form', s.review_form, 'is_exam', true);
    end if;
    -- Luật R-V2-20 (14/12): chỉ buổi chính, củng cố; học bù, bổ trợ khác cách trừ giờ và đánh số nên giữ nguyên loại.
    if s.type_code not in ('CHINH', 'CUNG_CO') then
      perform app.raise_error('HMT_SAI_LOAI_BUOI', 'Chỉ buổi chính hoặc buổi củng cố mới đánh dấu là buổi Kiểm tra.');
    end if;
    -- Đã chấm nhận xét theo tiêu chí thì đổi sang form điểm sẽ làm mất chỗ nhìn các điểm đó: chặn.
    if exists (select from app.session_review_score where session_id = s.id and state <> 'CHUA_DANH_GIA') then
      perform app.raise_error('HMT_BUOI_DA_CO_DIEM', 'Buổi đã có điểm nhận xét theo tiêu chí, không đổi thành buổi Kiểm tra được.');
    end if;
    update app.class_session set base_type_code = s.type_code, type_code = 'KIEM_TRA' where id = s.id;
    -- Cấu hình mặc định để màn chấm điểm dùng được ngay; có sẵn thì giữ.
    insert into app.session_exam (session_id, branch_id, max_score, entry_mode)
    values (s.id, s.branch_id, app.get_setting_int('exam_default_max_score', s.branch_id), 'TONG')
    on conflict (session_id) do nothing;
  else
    if not app.session_is_exam(s) then
      return jsonb_build_object('type_code', s.type_code, 'review_form', s.review_form, 'is_exam', false);
    end if;
    -- Kiểm tra giữa kỳ, cuối kỳ do vận hành đặt: giáo viên không bỏ dấu.
    if s.type_code <> 'KIEM_TRA' then
      perform app.raise_error('HMT_SAI_LOAI_BUOI', 'Loại buổi này do vận hành đặt, giáo viên không bỏ dấu Kiểm tra được.');
    end if;
    -- Buổi Kiểm tra do vận hành xếp (thi bù, kiểm tra từ yêu cầu củng cố) không có loại gốc: chỉ bỏ được dấu chính giáo viên đã đặt.
    if s.base_type_code is null then
      perform app.raise_error('HMT_SAI_LOAI_BUOI', 'Buổi Kiểm tra này do vận hành xếp, giáo viên không bỏ dấu được.');
    end if;
    if exists (select from app.exam_score where session_id = s.id and graded) then
      perform app.raise_error('HMT_BUOI_DA_CO_DIEM', 'Buổi đã có điểm kiểm tra, không bỏ dấu Kiểm tra được.');
    end if;
    update app.class_session set type_code = s.base_type_code where id = s.id;
  end if;
  return (select jsonb_build_object('type_code', c.type_code, 'review_form', c.review_form, 'is_exam', c.review_form = 'DIEM')
            from app.class_session c where c.id = s.id);
end;
$$;
revoke all on function app.set_session_exam_flag(uuid, boolean) from public, anon;
grant execute on function app.set_session_exam_flag(uuid, boolean) to authenticated;
