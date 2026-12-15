-- Migration 886 (Code E, 16/12/2026, Chat cấp số 23:55 15/12; anh Trường OK bộ ngưỡng 23:26 15/12): xếp loại trên ba phiếu gửi phụ huynh.
-- Ngưỡng là THAM SỐ (QT-09, nhóm Cổng giáo viên), không viết cứng; máy chủ trả nhãn, trình duyệt không tính.
--   1. Chín tham số ngưỡng (điểm kiểm tra, TB nhóm tiêu chí, BTVN).
--   2. app.grade_label(loại, điểm, cơ sở) → nhãn xếp loại.
--   3. app.session_parent_reports (mig 885) cộng thêm nhãn: students[].exam_label, students[].homework_label, class_review.groups[].label.
--      Bản 885 đổi tên thành app.session_parent_reports_base (nội bộ, không cấp cho người dùng), để không chép lại thân hàm.
-- Không thêm bảng, chỉ mục. Không đụng tiền, giờ, ma trận quyền.

-- ---------------------------------------------------------------------------
-- 1. Tham số ngưỡng (anh chốt 23:26 15/12). Mức trên ⇒ mức dưới: điểm ≥ ngưỡng thì nhận nhãn đó, xét từ ngưỡng cao xuống.
--    Thang 10 cho điểm kiểm tra và BTVN (điểm quy về thang 10 theo thang của buổi, của BTVN); thang 1–5 cho TB nhóm tiêu chí.
-- ---------------------------------------------------------------------------
select set_config('hmt.migration', 'on', false);
insert into app.setting_def (key, name, value_type, unit, min_value, max_value, value, allow_branch_override, module, legacy_ref, description)
values
  ('grade_exam_gioi_min', 'Xếp loại kiểm tra: ngưỡng Giỏi', 'NUMERIC', 'điểm (thang 10)', 0, 10, '8.0', false, 'CONG_GIAO_VIEN', null,
   'Phiếu Kết quả kiểm tra: điểm (quy về thang 10) từ ngưỡng này trở lên xếp loại Giỏi.'),
  ('grade_exam_kha_min', 'Xếp loại kiểm tra: ngưỡng Khá', 'NUMERIC', 'điểm (thang 10)', 0, 10, '6.5', false, 'CONG_GIAO_VIEN', null,
   'Phiếu Kết quả kiểm tra: điểm từ ngưỡng này đến dưới ngưỡng Giỏi xếp loại Khá.'),
  ('grade_exam_tb_min', 'Xếp loại kiểm tra: ngưỡng Trung bình', 'NUMERIC', 'điểm (thang 10)', 0, 10, '5.0', false, 'CONG_GIAO_VIEN', null,
   'Phiếu Kết quả kiểm tra: điểm từ ngưỡng này đến dưới ngưỡng Khá xếp loại Trung bình; dưới ngưỡng này là Cần cố gắng.'),
  ('grade_review_rat_tot_min', 'Xếp loại TB nhóm tiêu chí: ngưỡng Rất tốt', 'NUMERIC', 'mức (thang 1–5)', 1, 5, '4.5', false, 'CONG_GIAO_VIEN', null,
   'Báo cáo lớp: TB một nhóm tiêu chí từ ngưỡng này trở lên ghi Rất tốt.'),
  ('grade_review_tot_min', 'Xếp loại TB nhóm tiêu chí: ngưỡng Tốt', 'NUMERIC', 'mức (thang 1–5)', 1, 5, '4.0', false, 'CONG_GIAO_VIEN', null,
   'Báo cáo lớp: TB nhóm từ ngưỡng này đến dưới ngưỡng Rất tốt ghi Tốt.'),
  ('grade_review_kha_min', 'Xếp loại TB nhóm tiêu chí: ngưỡng Khá', 'NUMERIC', 'mức (thang 1–5)', 1, 5, '3.0', false, 'CONG_GIAO_VIEN', null,
   'Báo cáo lớp: TB nhóm từ ngưỡng này đến dưới ngưỡng Tốt ghi Khá; dưới ngưỡng này là Cần cố gắng.'),
  ('grade_homework_tot_min', 'Xếp loại BTVN: ngưỡng Tốt', 'NUMERIC', 'điểm (thang 10)', 0, 10, '8.0', false, 'CONG_GIAO_VIEN', null,
   'Phiếu nhận xét: điểm BTVN (quy về thang 10) từ ngưỡng này trở lên ghi Tốt.'),
  ('grade_homework_kha_min', 'Xếp loại BTVN: ngưỡng Khá', 'NUMERIC', 'điểm (thang 10)', 0, 10, '6.5', false, 'CONG_GIAO_VIEN', null,
   'Phiếu nhận xét: điểm BTVN từ ngưỡng này đến dưới ngưỡng Tốt ghi Khá.'),
  ('grade_homework_dat_min', 'Xếp loại BTVN: ngưỡng Đạt', 'NUMERIC', 'điểm (thang 10)', 0, 10, '5.0', false, 'CONG_GIAO_VIEN', null,
   'Phiếu nhận xét: điểm BTVN từ ngưỡng này đến dưới ngưỡng Khá ghi Đạt; dưới ngưỡng này là Cần cố gắng.')
on conflict (key) do nothing;
select set_config('hmt.migration', '', false);

-- ---------------------------------------------------------------------------
-- 2. app.grade_label(p_kind, p_score, p_branch_id) → text
--    Làm gì: trả nhãn xếp loại của một điểm theo ba ngưỡng tham số của loại đó (anh chốt 23:26 15/12).
--    Ai gọi: hàm đọc phiếu; người đã đăng nhập gọi được (chỉ đọc tham số công khai, không đọc dữ liệu học sinh), khách thì không.
--    Đầu vào: p_kind KIEM_TRA (thang 10) | NHOM_TIEU_CHI (thang 1–5) | BTVN (thang 10); p_score đã quy về đúng thang; p_branch_id để đọc
--      tham số (hiện không cho ghi đè theo cơ sở, giữ đầu vào cho đồng bộ với app.get_setting).
--    Kết quả: nhãn tiếng Việt; điểm null (chưa chấm, vắng) thì null, không xếp loại (R-V2-20: ô trống khác điểm thấp).
--    Lỗi: HMT_LOAI_XEP_LOAI_SAI khi p_kind không thuộc ba loại trên.
-- ---------------------------------------------------------------------------
create or replace function app.grade_label(p_kind text, p_score numeric, p_branch_id uuid default null)
returns text
language plpgsql
stable
set search_path = ''
as $$
declare
  v_keys text[];
  v_labels text[];
begin
  -- Luật: loại xếp loại phải là một trong ba loại đã chốt.
  if p_kind = 'KIEM_TRA' then
    v_keys := array['grade_exam_gioi_min', 'grade_exam_kha_min', 'grade_exam_tb_min'];
    v_labels := array['Giỏi', 'Khá', 'Trung bình', 'Cần cố gắng'];
  elsif p_kind = 'NHOM_TIEU_CHI' then
    v_keys := array['grade_review_rat_tot_min', 'grade_review_tot_min', 'grade_review_kha_min'];
    v_labels := array['Rất tốt', 'Tốt', 'Khá', 'Cần cố gắng'];
  elsif p_kind = 'BTVN' then
    v_keys := array['grade_homework_tot_min', 'grade_homework_kha_min', 'grade_homework_dat_min'];
    v_labels := array['Tốt', 'Khá', 'Đạt', 'Cần cố gắng'];
  else
    perform app.raise_error('HMT_LOAI_XEP_LOAI_SAI', 'Loại xếp loại không đúng (chỉ có điểm kiểm tra, nhóm tiêu chí, BTVN).');
  end if;

  -- Luật R-V2-20: chưa có điểm thì không xếp loại.
  if p_score is null then
    return null;
  end if;

  -- Luật ngưỡng: xét từ ngưỡng cao xuống, điểm bằng đúng ngưỡng nhận nhãn của ngưỡng đó.
  for i in 1 .. array_length(v_keys, 1) loop
    if p_score >= app.get_setting_numeric(v_keys[i], p_branch_id) then
      return v_labels[i];
    end if;
  end loop;
  return v_labels[array_length(v_labels, 1)];
end;
$$;
comment on function app.grade_label(text, numeric, uuid) is 'Nhãn xếp loại của một điểm (KIEM_TRA, BTVN thang 10; NHOM_TIEU_CHI thang 1–5) theo ngưỡng tham số grade_*; điểm null thì null.';
revoke execute on function app.grade_label(text, numeric, uuid) from public, anon;
grant execute on function app.grade_label(text, numeric, uuid) to authenticated;

-- ---------------------------------------------------------------------------
-- 3. Hàm đọc phiếu: bản 885 thành hàm nội bộ, bản mới cộng nhãn.
-- ---------------------------------------------------------------------------
alter function app.session_parent_reports(uuid) rename to session_parent_reports_base;
revoke execute on function app.session_parent_reports_base(uuid) from public, anon, authenticated;
comment on function app.session_parent_reports_base(uuid) is 'Nội bộ (mig 885, đổi tên ở 886): dữ liệu ba mẫu phiếu chưa có nhãn xếp loại; gọi qua app.session_parent_reports.';

-- app.session_parent_reports(buổi) → jsonb: như mig 885, cộng thêm (anh chốt 23:26 15/12, hiện lại «Xếp loại» và «Tốt/Khá» trên phiếu):
--   students[].exam_label: buổi kiểm tra, nhãn của tổng điểm quy về thang 10 theo thang của buổi; chưa chấm, vắng, chưa đặt thang: null.
--   students[].homework_label: nhãn điểm BTVN buổi trước quy về thang 10 theo tham số homework_max_score (mig 875); không có điểm: null.
--   class_review.groups[].label: nhãn TB từng nhóm tiêu chí của lớp (thang 1–5); nhóm chưa có TB: null.
-- Ai gọi, lỗi: như mig 885 (app.assert_session_export_access trong hàm nội bộ).
create or replace function app.session_parent_reports(p_session_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v jsonb;
  v_branch uuid;
  v_exam_max numeric;
  v_hw_max numeric := app.get_setting_numeric('homework_max_score');
  v_students jsonb;
  v_groups jsonb;
begin
  -- Quyền và dữ liệu: đúng một nguồn (mig 885 → 748).
  v := app.session_parent_reports_base(p_session_id);
  v_branch := (select cs.branch_id from app.class_session cs where cs.id = p_session_id);
  v_exam_max := nullif((v -> 'exam' ->> 'max_score')::numeric, 0);

  -- Luật xếp loại kiểm tra và BTVN: quy điểm về thang 10 rồi xét ngưỡng; thiếu điểm hoặc thiếu thang thì không xếp loại.
  select coalesce(jsonb_agg(x.item || jsonb_build_object(
           'exam_label', app.grade_label('KIEM_TRA',
              (x.item ->> 'exam_total')::numeric / v_exam_max * 10, v_branch), -- allow-number: quy về thang 10
           'homework_label', app.grade_label('BTVN',
              (x.item -> 'prev_homework' ->> 'score')::numeric / nullif(v_hw_max, 0) * 10, v_branch)) -- allow-number: quy về thang 10
         order by x.ord), '[]'::jsonb)
    into v_students
    from jsonb_array_elements(v -> 'students') with ordinality as x (item, ord);

  -- Luật xếp loại TB nhóm tiêu chí của lớp (thang 1–5).
  select coalesce(jsonb_agg(g.item || jsonb_build_object(
           'label', app.grade_label('NHOM_TIEU_CHI', (g.item ->> 'avg')::numeric, v_branch)) order by g.ord), '[]'::jsonb)
    into v_groups
    from jsonb_array_elements(coalesce(v -> 'class_review' -> 'groups', '[]'::jsonb)) with ordinality as g (item, ord);

  return v || jsonb_build_object(
    'students', v_students,
    -- Chưa có nhận xét lớp (class_review null) thì giữ null như mig 885.
    'class_review', case when jsonb_typeof(v -> 'class_review') = 'object'
                         then (v -> 'class_review') || jsonb_build_object('groups', v_groups)
                         else v -> 'class_review' end);
end;
$$;
comment on function app.session_parent_reports(uuid) is 'Màn Gửi phụ huynh (bước 6 buổi dạy): dữ liệu ba mẫu phiếu của buổi trong một lần gọi (mig 885) + nhãn xếp loại theo ngưỡng tham số (mig 886). Chỉ đọc.';
revoke execute on function app.session_parent_reports(uuid) from public, anon, authenticated;
grant execute on function app.session_parent_reports(uuid) to authenticated;
