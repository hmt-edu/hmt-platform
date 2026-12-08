-- Migration 819 (KHO 4.2, anh Trường chốt 08/12/2026 23:44; Chat cấp số và chốt cách làm 23:57): nhận xét BẮT BUỘC chọn mức 1–5 cho mọi tiêu chí.
-- Bỏ lựa chọn «Chưa đủ căn cứ» (CHUA_DU_CAN_CU) ở hàm lưu của giáo viên: từ nay một ô chỉ là Đã đánh giá (1–5) hoặc Chưa đánh giá (bỏ chọn).
-- Đổi luật R-V2-19 / R-GV-04 (bỏ trạng thái ô «Chưa đủ căn cứ» khỏi lựa chọn của giáo viên). Dữ liệu cũ GIỮ NGUYÊN: ô đã ghi CHUA_DU_CAN_CU
-- trước migration này không sửa, các hàm đếm tiến độ, điều kiện Hoàn thành giữ như cũ (không viết lại); buổi mới không còn ghi được trạng thái này
-- nên «đủ» của buổi mới là đủ mọi tiêu chí đang bật có mức 1–5. Cột, ràng buộc kiểm tra của bảng giữ nguyên (không xoá giá trị cũ).

-- app.set_review_scores(buổi, [{student_id, criterion_id, state, score}]): giáo viên chấm. Chỉ em có mặt hoặc đi muộn (R-GV-04: em vắng không chấm).
-- Ai gọi: giáo viên, trợ giảng được phân công buổi Chốt lịch (kiểm trong app.assert_review_writable). Kết quả: số ô đã ghi.
-- state: DA_DANH_GIA (score 1 đến 5) hoặc CHUA_DANH_GIA (bỏ chọn). KHONG_AP_DUNG do công tắc tiêu chí, không đặt từng em.
create or replace function app.set_review_scores(p_session_id uuid, p_items jsonb)
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
  s app.class_session;
  e jsonb;
  v_state text;
  v_score smallint;
  v_att uuid;
  v_crit uuid;
  v_n integer := 0;
begin
  s := app.assert_review_writable(p_session_id, false);
  for e in select * from jsonb_array_elements(coalesce(p_items, '[]'::jsonb)) loop
    v_state := e ->> 'state';
    v_score := nullif(e ->> 'score', '')::smallint;
    -- Luật 08/12/2026 (mig 819): không còn «Chưa đủ căn cứ»; giáo viên phải chọn mức 1–5.
    if v_state = 'CHUA_DU_CAN_CU' then
      perform app.raise_error('HMT_NHAN_XET_PHAI_CHON_MUC', 'Chọn mức 1–5 cho tiêu chí này. Không còn lựa chọn «Chưa đủ căn cứ».');
    end if;
    if v_state is null or v_state not in ('DA_DANH_GIA', 'CHUA_DANH_GIA') then
      perform app.raise_error('HMT_TRANG_THAI_CHAM_SAI', 'Trạng thái chấm không hợp lệ.');
    end if;
    -- Luật R-V2-19: Đã đánh giá cần điểm 1 đến 5; Chưa đánh giá không có điểm.
    if (v_state = 'DA_DANH_GIA') and (v_score is null or v_score not between 1 and 5) then -- allow-number: thang điểm 1 đến 5 cố định (R-V2-19)
      perform app.raise_error('HMT_DIEM_KHONG_HOP_LE', 'Điểm phải từ 1 đến 5.');
    end if;
    if v_state <> 'DA_DANH_GIA' then
      v_score := null;
    end if;
    -- Luật R-GV-04: chỉ chấm em có mặt hoặc đi muộn.
    select sa.id into v_att from app.session_attendance sa
     where sa.session_id = p_session_id and sa.student_id = (e ->> 'student_id')::uuid and sa.is_active
       and sa.teacher_status_code in ('CO_MAT', 'DI_MUON');
    if v_att is null then
      perform app.raise_error('HMT_EM_KHONG_CO_MAT', 'Chỉ chấm em có mặt trong buổi.');
    end if;
    -- Tiêu chí phải đang bật trong buổi.
    select id into v_crit from app.session_review_criterion
     where session_id = p_session_id and criterion_id = (e ->> 'criterion_id')::uuid and enabled;
    if v_crit is null then
      perform app.raise_error('HMT_TIEU_CHI_KHONG_TIM_THAY', 'Tiêu chí không có hoặc đang tắt trong buổi này.');
    end if;
    insert into app.session_review_score (session_id, branch_id, session_criterion_id, attendance_id, state, score)
    values (p_session_id, s.branch_id, v_crit, v_att, v_state, v_score)
    on conflict (session_criterion_id, attendance_id) do update set state = excluded.state, score = excluded.score;
    v_n := v_n + 1;
  end loop;
  return v_n;
end;
$$;
