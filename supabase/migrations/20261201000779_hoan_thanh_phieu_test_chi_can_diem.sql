-- Migration 779: app.complete_student_test (Hoàn thành phiếu kiểm tra) chỉ còn đòi ĐIỂM (anh Trường chốt 01/12/2026).
-- Trước đó còn đòi giáo viên chấm và nhận xét (bản migration 067). Chép nguyên bản 067, chỉ bỏ hai điều kiện đó.
-- Giữ nguyên: quyền Sửa (app.test_for_update), chỉ từ Chờ giáo viên chấm, mã lỗi HMT_THIEU_KET_QUA, luật R-CRM-13 (L6B).
-- create or replace nên quyền gọi hàm không đổi.

create or replace function app.complete_student_test(p_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_test app.student_test := app.test_for_update(p_id, 'SUA');
  v_opp app.opportunity;
  v_opp_order integer;
  v_l5_order integer;
begin
  if v_test.status_code <> 'TEACHER_REVIEW' then
    perform app.raise_error('HMT_PHIEU_TRANG_THAI_SAI', 'Chỉ hoàn thành được phiếu ở trạng thái Chờ giáo viên chấm.');
  end if;
  -- 01/12 (anh Trường): chỉ cần có điểm; giáo viên chấm, nhận xét để trống vẫn Hoàn thành được.
  if v_test.score is null then
    perform app.raise_error('HMT_THIEU_KET_QUA', 'Chưa hoàn thành được: phiếu còn thiếu điểm.');
  end if;
  update app.student_test set status_code = 'COMPLETED', completed_at = now(), completed_by = auth.uid(), status_reason = null
   where id = p_id;

  -- Luật R-CRM-13: có kết quả → L6B (từ L5 trở xuống, hoặc đang L6A do nộp bài).
  select * into v_opp from app.opportunity where id = v_test.opportunity_id for update;
  select sort_order into v_opp_order from app.catalog_item where catalog_code = 'OPP_STAGE' and code = v_opp.stage_code;
  select sort_order into v_l5_order from app.catalog_item where catalog_code = 'OPP_STAGE' and code = 'L5';
  if v_opp_order <= v_l5_order then
    update app.opportunity set stage_code = 'L6', substage_code = 'L6B' where id = v_opp.id;
  elsif v_opp.stage_code = 'L6' and v_opp.substage_code = 'L6A' then
    update app.opportunity set substage_code = 'L6B' where id = v_opp.id;
  end if;
end;
$$;
