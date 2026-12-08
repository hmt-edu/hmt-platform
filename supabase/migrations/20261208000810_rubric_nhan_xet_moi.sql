-- 2.6 Rubric nhận xét mới (anh Trường duyệt 08/12/2026 15:27; nguồn HOP-THU/RUBRIC-08-12.md). Mức CAO: cấu hình nhận xét buổi học.
-- Làm gì: một bộ rubric cho MỌI môn (bỏ chọn bộ theo môn Toán / môn phụ của Q-189): 3 nhóm, 9 tiêu chí, mô tả 5 mức, gợi ý theo môn.
-- Cách làm (cơ chế phiên bản của migration 503, KHÔNG sửa đè bản cũ):
--   1. Phiên bản thêm phạm vi «CHUNG». Bản CHUNG 1 Đang dùng; bản Đang dùng của TOAN, MON_PHU chuyển Ngừng (giữ nguyên dòng mô tả cũ).
--   2. Sáu tiêu chí mới dùng chung (bộ MOI_MON): Nhớ, Hiểu, Vận dụng (mã nhóm TIEP_THU, hiển thị «Kiến thức»); Tư duy, Thao tác, Trình bày
--      (mã nhóm VAN_DUNG, hiển thị «Kỹ năng»). 12 tiêu chí riêng bộ cũ chuyển Ngừng (không xoá). Ba tiêu chí Thái độ giữ mã, tên; mô tả mới nằm ở bản CHUNG.
--   3. Gợi ý theo môn (review_hint) cho 6 tiêu chí mới, 10 môn (Toán, Đại số, Hình học dùng chung một dòng gợi ý).
--   4. app.active_rubric_version(môn): bản Đang dùng cho buổi (CHUNG nếu có, không thì bản của bộ môn như cũ). open_session_review và
--      hàm dữ liệu mẫu demo_make_sessions dùng hàm này. get_rubric nhận CHUNG; create_rubric_version chỉ tạo bản CHUNG.
-- Buổi đã mở nhận xét giữ tiêu chí và mô tả đã chụp (session_review_criterion); chỉ buổi mở sau dùng bộ mới. Giữ nguyên: 4 trạng thái ô, nút Cả lớp,
--   ngưỡng lời nhắn, 24 mẫu câu (R-V2-39).
-- Chỉ mục: không thêm (bảng cũ đã có chỉ mục; chỉ mục duy nhất «một bản Đang dùng mỗi phạm vi» của 503 áp luôn cho CHUNG).
select set_config('hmt.migration', 'on', false);

-- 1. Phạm vi phiên bản CHUNG.
alter table app.review_rubric_version drop constraint review_rubric_version_subject_set_check;
alter table app.review_rubric_version add constraint review_rubric_version_subject_set_check
  check (subject_set in ('TOAN', 'MON_PHU', 'CHUNG'));
comment on column app.review_rubric_version.subject_set is
  'Phạm vi phiên bản: CHUNG (một bộ mọi môn, từ 08/12/2026, migration 810); TOAN, MON_PHU là bộ theo môn cũ (Q-189), chỉ còn để xem và cho buổi cũ.';

-- Bộ cũ ngừng (bản cũ chỉ xem; buổi đã chụp giữ nguyên).
update app.review_rubric_version set status = 'NGUNG' where subject_set in ('TOAN', 'MON_PHU') and status = 'DANG_DUNG';
insert into app.review_rubric_version (subject_set, version_no, status, note)
values ('CHUNG', 1, 'DANG_DUNG', 'Rubric mới một bộ cho mọi môn (anh Trường duyệt 08/12/2026)');

-- 2. Sáu tiêu chí mới dùng chung; tiêu chí riêng bộ cũ Ngừng.
insert into app.review_criterion (code, group_code, subject_set, name, sort_order) values
  ('KT_NHO', 'TIEP_THU', 'MOI_MON', 'Nhớ', 4),
  ('KT_HIEU', 'TIEP_THU', 'MOI_MON', 'Hiểu', 5),
  ('KT_VAN_DUNG', 'TIEP_THU', 'MOI_MON', 'Vận dụng', 6),
  ('KN_TU_DUY', 'VAN_DUNG', 'MOI_MON', 'Tư duy', 7),
  ('KN_THAO_TAC', 'VAN_DUNG', 'MOI_MON', 'Thao tác', 8),
  ('KN_TRINH_BAY', 'VAN_DUNG', 'MOI_MON', 'Trình bày', 9);
update app.review_criterion set is_active = false where subject_set in ('TOAN', 'MON_PHU') and is_active;

-- Mô tả 5 mức của 9 tiêu chí trong bản CHUNG 1.
insert into app.review_level_desc (version_id, criterion_id, level, description)
select (select id from app.review_rubric_version where subject_set = 'CHUNG' and version_no = 1), rc.id, v.level, v.description
  from (values
  ('TD_TAP_TRUNG', 1, 'Thường làm việc riêng, bỏ lỡ phần lớn hướng dẫn'),
  ('TD_TAP_TRUNG', 2, 'Hay mất tập trung, phải nhắc nhiều lần mới theo kịp'),
  ('TD_TAP_TRUNG', 3, 'Theo dõi bài phần lớn buổi, đôi lúc cần nhắc'),
  ('TD_TAP_TRUNG', 4, 'Theo dõi bài suốt buổi, hầu như không cần nhắc'),
  ('TD_TAP_TRUNG', 5, 'Tập trung cả ở phần khó, tự ghi lại ý chính'),
  ('TD_CHU_DONG', 1, 'Không lên tiếng, kể cả khi chưa hiểu'),
  ('TD_CHU_DONG', 2, 'Chỉ trả lời khi được gọi tên'),
  ('TD_CHU_DONG', 3, 'Thỉnh thoảng tự phát biểu, hỏi khi được gợi ý'),
  ('TD_CHU_DONG', 4, 'Thường tự hỏi chỗ chưa hiểu, xung phong phát biểu'),
  ('TD_CHU_DONG', 5, 'Đặt câu hỏi sâu, đề xuất cách làm, giúp bạn'),
  ('TD_TU_GIAC', 1, 'Không bắt tay vào việc được giao, dễ bỏ cuộc'),
  ('TD_TU_GIAC', 2, 'Chỉ làm khi được thúc, dừng khi gặp khó'),
  ('TD_TU_GIAC', 3, 'Tự làm việc được giao, xong phần cơ bản'),
  ('TD_TU_GIAC', 4, 'Tự làm hết việc được giao, kiên trì với câu khó'),
  ('TD_TU_GIAC', 5, 'Làm xong còn tự kiểm tra, sửa lỗi, làm thêm'),
  ('KT_NHO', 1, 'Chưa nhớ kiến thức cơ bản của bài'),
  ('KT_NHO', 2, 'Nhớ một phần, còn nhầm lẫn'),
  ('KT_NHO', 3, 'Nhớ đúng kiến thức cơ bản'),
  ('KT_NHO', 4, 'Nhớ chắc, nhắc lại đúng không cần xem lại'),
  ('KT_NHO', 5, 'Nhớ chắc, nối được với kiến thức bài cũ'),
  ('KT_HIEU', 1, 'Chưa hiểu dù đã được hướng dẫn'),
  ('KT_HIEU', 2, 'Hiểu từng phần, cần giải thích nhiều lần'),
  ('KT_HIEU', 3, 'Hiểu ý chính sau khi được hướng dẫn'),
  ('KT_HIEU', 4, 'Giải thích lại được bằng lời của mình'),
  ('KT_HIEU', 5, 'Giải thích được vì sao, phân biệt được chỗ dễ nhầm'),
  ('KT_VAN_DUNG', 1, 'Chưa đem kiến thức vào được bài cơ bản'),
  ('KT_VAN_DUNG', 2, 'Làm được khi có mẫu hoặc gợi ý từng bước'),
  ('KT_VAN_DUNG', 3, 'Tự làm được bài cùng dạng đã học'),
  ('KT_VAN_DUNG', 4, 'Nhận ra dạng và làm được bài biến đổi'),
  ('KT_VAN_DUNG', 5, 'Vận dụng linh hoạt vào bài mới, ít gặp'),
  ('KN_TU_DUY', 1, 'Chưa có hướng làm'),
  ('KN_TU_DUY', 2, 'Có hướng nhưng lập luận rời rạc, thiếu căn cứ'),
  ('KN_TU_DUY', 3, 'Lập luận đúng ở bài cơ bản'),
  ('KN_TU_DUY', 4, 'Tự tìm hướng, lập luận chặt chẽ, có căn cứ'),
  ('KN_TU_DUY', 5, 'Tìm được nhiều cách, chọn được cách tốt nhất'),
  ('KN_THAO_TAC', 1, 'Sai nhiều ở các bước cơ bản'),
  ('KN_THAO_TAC', 2, 'Làm được nhưng còn sai lặt vặt, chậm'),
  ('KN_THAO_TAC', 3, 'Làm đúng các bước cơ bản, ít sai'),
  ('KN_THAO_TAC', 4, 'Làm chính xác, tốc độ ổn'),
  ('KN_THAO_TAC', 5, 'Chính xác, nhanh, tự phát hiện và sửa sai'),
  ('KN_TRINH_BAY', 1, 'Rời rạc, khó đọc, nhiều lỗi'),
  ('KN_TRINH_BAY', 2, 'Còn thiếu bước hoặc sai ký hiệu'),
  ('KN_TRINH_BAY', 3, 'Đủ bước chính, ít lỗi'),
  ('KN_TRINH_BAY', 4, 'Rõ ràng, đủ bước, đúng ký hiệu'),
  ('KN_TRINH_BAY', 5, 'Gọn, mạch lạc, người khác đọc là hiểu ngay')
  ) as v (code, level, description)
  join app.review_criterion rc on rc.code = v.code;

-- 3. Gợi ý theo môn của 6 tiêu chí mới.
insert into app.review_hint (criterion_id, subject_code, hint)
select rc.id, v.subject_code, v.hint
  from (values
  ('TOAN', 'KT_NHO', 'Công thức, định lý, tính chất'),
  ('TOAN', 'KT_HIEU', 'Bản chất khái niệm, vì sao công thức đúng'),
  ('TOAN', 'KT_VAN_DUNG', 'Giải đúng dạng bài đã học và dạng biến đổi'),
  ('TOAN', 'KN_TU_DUY', 'Tìm hướng giải, chứng minh, xét trường hợp'),
  ('TOAN', 'KN_THAO_TAC', 'Tính toán, biến đổi, vẽ hình'),
  ('TOAN', 'KN_TRINH_BAY', 'Lời giải đủ bước, ký hiệu đúng'),
  ('DAI', 'KT_NHO', 'Công thức, định lý, tính chất'),
  ('DAI', 'KT_HIEU', 'Bản chất khái niệm, vì sao công thức đúng'),
  ('DAI', 'KT_VAN_DUNG', 'Giải đúng dạng bài đã học và dạng biến đổi'),
  ('DAI', 'KN_TU_DUY', 'Tìm hướng giải, chứng minh, xét trường hợp'),
  ('DAI', 'KN_THAO_TAC', 'Tính toán, biến đổi, vẽ hình'),
  ('DAI', 'KN_TRINH_BAY', 'Lời giải đủ bước, ký hiệu đúng'),
  ('HINH', 'KT_NHO', 'Công thức, định lý, tính chất'),
  ('HINH', 'KT_HIEU', 'Bản chất khái niệm, vì sao công thức đúng'),
  ('HINH', 'KT_VAN_DUNG', 'Giải đúng dạng bài đã học và dạng biến đổi'),
  ('HINH', 'KN_TU_DUY', 'Tìm hướng giải, chứng minh, xét trường hợp'),
  ('HINH', 'KN_THAO_TAC', 'Tính toán, biến đổi, vẽ hình'),
  ('HINH', 'KN_TRINH_BAY', 'Lời giải đủ bước, ký hiệu đúng'),
  ('LY', 'KT_NHO', 'Công thức, định luật, đơn vị'),
  ('LY', 'KT_HIEU', 'Hiện tượng, ý nghĩa đại lượng'),
  ('LY', 'KT_VAN_DUNG', 'Chọn đúng định luật cho bài'),
  ('LY', 'KN_TU_DUY', 'Lập luận từ hiện tượng tới kết quả'),
  ('LY', 'KN_THAO_TAC', 'Tính toán, đổi đơn vị'),
  ('LY', 'KN_TRINH_BAY', 'Đơn vị, lời giải đủ bước'),
  ('HOA', 'KT_NHO', 'Công thức, tính chất, phương trình'),
  ('HOA', 'KT_HIEU', 'Cơ chế phản ứng'),
  ('HOA', 'KT_VAN_DUNG', 'Giải bài tập hoá đúng dạng'),
  ('HOA', 'KN_TU_DUY', 'Suy luận từ dữ kiện thí nghiệm'),
  ('HOA', 'KN_THAO_TAC', 'Cân bằng phương trình, tính toán'),
  ('HOA', 'KN_TRINH_BAY', 'Ký hiệu, phương trình đúng'),
  ('KHTN', 'KT_NHO', 'Khái niệm, kiến thức nền'),
  ('KHTN', 'KT_HIEU', 'Hiện tượng, quy luật'),
  ('KHTN', 'KT_VAN_DUNG', 'Đem kiến thức vào tình huống'),
  ('KHTN', 'KN_TU_DUY', 'Giải thích, dự đoán'),
  ('KHTN', 'KN_THAO_TAC', 'Đo, tính, làm thí nghiệm'),
  ('KHTN', 'KN_TRINH_BAY', 'Dùng đúng thuật ngữ'),
  ('ANH', 'KT_NHO', 'Từ vựng, cấu trúc'),
  ('ANH', 'KT_HIEU', 'Quy tắc, ngữ cảnh dùng'),
  ('ANH', 'KT_VAN_DUNG', 'Dùng đúng trong bài tập'),
  ('ANH', 'KN_TU_DUY', 'Suy luận từ ngữ cảnh, đọc hiểu'),
  ('ANH', 'KN_THAO_TAC', 'Nghe, phát âm, đặt câu'),
  ('ANH', 'KN_TRINH_BAY', 'Chính tả, ngữ pháp, diễn đạt'),
  ('VAN', 'KT_NHO', 'Tác phẩm, tác giả, thể loại'),
  ('VAN', 'KT_HIEU', 'Nội dung, ý nghĩa'),
  ('VAN', 'KT_VAN_DUNG', 'Làm đúng kiểu bài'),
  ('VAN', 'KN_TU_DUY', 'Lập luận, chọn dẫn chứng'),
  ('VAN', 'KN_THAO_TAC', 'Đọc hiểu, viết đoạn'),
  ('VAN', 'KN_TRINH_BAY', 'Bố cục, diễn đạt, dùng từ'),
  ('TRUNG', 'KT_NHO', 'Chữ, từ vựng, ngữ pháp'),
  ('TRUNG', 'KT_HIEU', 'Quy tắc, ngữ cảnh dùng'),
  ('TRUNG', 'KT_VAN_DUNG', 'Dùng đúng mẫu câu'),
  ('TRUNG', 'KN_TU_DUY', 'Suy luận từ ngữ cảnh'),
  ('TRUNG', 'KN_THAO_TAC', 'Phát âm, viết chữ'),
  ('TRUNG', 'KN_TRINH_BAY', 'Chữ viết, ngữ pháp đúng'),
  ('SAT', 'KT_NHO', 'Quy tắc, kiến thức cần nhớ'),
  ('SAT', 'KT_HIEU', 'Bản chất câu hỏi'),
  ('SAT', 'KT_VAN_DUNG', 'Nhận dạng và giải câu SAT'),
  ('SAT', 'KN_TU_DUY', 'Chọn đáp án có căn cứ'),
  ('SAT', 'KN_THAO_TAC', 'Làm đề đúng giờ'),
  ('SAT', 'KN_TRINH_BAY', 'Chính xác, tránh lỗi cẩu thả')
  ) as v (subject_code, code, hint)
  join app.review_criterion rc on rc.code = v.code;

-- 4. app.active_rubric_version(p_subject_code) -> uuid: bản rubric Đang dùng cho buổi của môn này.
-- Ai gọi: nội bộ (open_session_review, dữ liệu mẫu). Luật 2.6 (08/12/2026): có bản CHUNG Đang dùng thì mọi môn dùng bản đó;
-- không có (chưa nạp) thì theo bộ của môn như CH-07 cũ (Q-189).
create or replace function app.active_rubric_version(p_subject_code text)
returns uuid
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce(
    (select v.id from app.review_rubric_version v where v.status = 'DANG_DUNG' and v.subject_set = 'CHUNG'),
    (select v.id from app.review_rubric_version v
      where v.status = 'DANG_DUNG'
        and v.subject_set = coalesce((select ss.subject_set from app.review_subject_set ss where ss.subject_code = p_subject_code), 'MON_PHU')));
$$;
revoke all on function app.active_rubric_version(text) from public, anon, authenticated;

-- app.open_session_review: như migration 503, bản Đang dùng lấy qua app.active_rubric_version; buổi đã có tiêu chí thì không chụp thêm.
create or replace function app.open_session_review(p_session_id uuid)
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
  s app.class_session;
  v_subject text;
  v_version uuid;
begin
  s := app.assert_review_writable(p_session_id, false);
  -- Luật 2.6: buổi đã mở nhận xét giữ đúng bộ tiêu chí đã chụp; mở lại không thêm tiêu chí của bộ mới (không thành 15 tiêu chí).
  if exists (select from app.session_review_criterion where session_id = p_session_id) then
    return (select count(*) from app.session_review_criterion where session_id = p_session_id);
  end if;
  select subject_code into v_subject from app.class where id = s.class_id;
  -- Luật CH-07, 2.6: buổi chụp bản Đang dùng tại thời điểm mở (bộ CHUNG cho mọi môn).
  v_version := app.active_rubric_version(v_subject);
  insert into app.session_review_criterion (session_id, branch_id, criterion_id, group_code, name, sort_order, rubric_version_id, level_descs)
  select s.id, s.branch_id, rc.id, rc.group_code, rc.name, rc.sort_order, v_version,
         coalesce((select jsonb_object_agg(d.level::text, d.description) from app.review_level_desc d
                    where d.version_id = v_version and d.criterion_id = rc.id), '{}'::jsonb)
    from app.review_criteria_for_subject(v_subject) rc
  on conflict (session_id, criterion_id) do nothing;
  return (select count(*) from app.session_review_criterion where session_id = p_session_id);
end;
$$;

-- app.get_rubric(p_subject_set, p_version_id): như migration 503, nhận thêm phạm vi CHUNG (tiêu chí dùng chung MOI_MON).
-- Ai gọi: Admin (Quản trị · Xem). Không truyền bản thì lấy bản Đang dùng của phạm vi.
create or replace function app.get_rubric(p_subject_set text, p_version_id uuid default null)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v app.review_rubric_version;
begin
  if not app.has_permission('ADMIN', 'XEM') then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Chỉ quản trị viên xem được rubric nhận xét.');
  end if;
  if p_subject_set is null or p_subject_set not in ('CHUNG', 'TOAN', 'MON_PHU') then
    perform app.raise_error('HMT_THAM_SO_SAI', 'Phạm vi rubric phải là CHUNG, TOAN hoặc MON_PHU.');
  end if;
  if p_version_id is null then
    select * into v from app.review_rubric_version where subject_set = p_subject_set and status = 'DANG_DUNG';
  else
    select * into v from app.review_rubric_version where id = p_version_id and subject_set = p_subject_set;
  end if;
  -- Bộ cũ đã ngừng hết: không truyền bản thì xem bản mới nhất của bộ đó.
  if v.id is null and p_version_id is null then
    select * into v from app.review_rubric_version where subject_set = p_subject_set order by version_no desc limit 1;
  end if;
  if v.id is null then
    perform app.raise_error('HMT_KHONG_TIM_THAY', 'Không tìm thấy phiên bản rubric.');
  end if;
  return jsonb_build_object(
    'version', jsonb_build_object('id', v.id, 'version_no', v.version_no, 'status', v.status, 'note', v.note, 'created_at', v.created_at),
    'versions', (select coalesce(jsonb_agg(jsonb_build_object('id', x.id, 'version_no', x.version_no, 'status', x.status, 'created_at', x.created_at)
                                            order by x.version_no desc), '[]'::jsonb)
                   from app.review_rubric_version x where x.subject_set = p_subject_set),
    'criteria', (select coalesce(jsonb_agg(jsonb_build_object(
                    'id', c.id, 'code', c.code, 'group_code', c.group_code, 'subject_set', c.subject_set, 'name', c.name,
                    'sort_order', c.sort_order, 'is_active', c.is_active,
                    'levels', coalesce((select jsonb_object_agg(d.level::text, d.description) from app.review_level_desc d
                                         where d.version_id = v.id and d.criterion_id = c.id), '{}'::jsonb))
                  order by c.sort_order, c.code), '[]'::jsonb)
                   from app.review_criterion c
                  -- Tiêu chí có mô tả trong bản đang xem; bản CHUNG thêm mọi tiêu chí dùng chung (MOI_MON) còn dùng.
                  where exists (select from app.review_level_desc d where d.version_id = v.id and d.criterion_id = c.id)
                     or (v.subject_set = 'CHUNG' and c.subject_set = 'MOI_MON' and c.is_active)));
end;
$$;

-- app.create_rubric_version(p_subject_set, p_note): như migration 503; từ 2.6 chỉ tạo bản cho phạm vi CHUNG (bộ theo môn đã ngừng).
create or replace function app.create_rubric_version(p_subject_set text, p_note text default null)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_old app.review_rubric_version;
  v_new uuid;
begin
  perform app.assert_config_writer();
  -- Luật 2.6: một bộ rubric cho mọi môn; không mở lại bộ Toán / môn phụ.
  if p_subject_set is distinct from 'CHUNG' then
    perform app.raise_error('HMT_THAM_SO_SAI', 'Rubric dùng một bộ chung cho mọi môn; chỉ tạo phiên bản cho bộ chung.');
  end if;
  select * into v_old from app.review_rubric_version where subject_set = p_subject_set and status = 'DANG_DUNG' for update;
  if v_old.id is null then
    perform app.raise_error('HMT_KHONG_TIM_THAY', 'Chưa có phiên bản đang dùng để sao chép.');
  end if;
  update app.review_rubric_version set status = 'NGUNG' where id = v_old.id;
  insert into app.review_rubric_version (subject_set, version_no, status, note)
  values (p_subject_set, (select max(version_no) + 1 from app.review_rubric_version where subject_set = p_subject_set), 'DANG_DUNG',
          nullif(btrim(coalesce(p_note, '')), ''))
  returning id into v_new;
  insert into app.review_level_desc (version_id, criterion_id, level, description)
  select v_new, d.criterion_id, d.level, d.description from app.review_level_desc d where d.version_id = v_old.id;
  return v_new;
end;
$$;

-- 5. Dữ liệu mẫu staging: như migration 660, chỉ đổi chỗ lấy bản rubric sang app.active_rubric_version.
create or replace function app.demo_make_sessions(p_set_id uuid, p_branch_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user uuid := auth.uid();
  v_today date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
  v_class app.class;
  v_sessions uuid[];
  v_session uuid;
  v_date date;
  v_students uuid[];
  v_version uuid;
  v_n integer;
  v_k integer;
  v_att uuid;
  v_status text;
  v_crit uuid;
  v_review constant text[] := array['Tập trung nghe giảng, làm bài tốt.', 'Hiểu bài, cần làm thêm bài tập vận dụng.', 'Tiến bộ rõ so với buổi trước.'];
  v_lines constant text[] := array['[MẪU] Ôn lại kiến thức buổi trước', '[MẪU] Bài mới: ví dụ và bài tập trên lớp'];
  v_back integer;
begin
  perform app.demo_assert_caller_set(p_set_id, p_branch_id, null);
  -- Lớp mẫu đã duyệt của bộ (mảnh 657 duyệt đúng một lớp); không có thì bỏ qua, không báo lỗi cả bộ.
  select c.* into v_class from app.class c
    join app.demo_data_item i on i.entity_type = 'CLASS' and i.entity_id = c.id and i.set_id = p_set_id
   where c.is_demo and c.status_code = 'DA_DUYET' order by c.created_at limit 1;
  if v_class.id is null then
    return;
  end if;
  -- Mỗi bộ chỉ đổ một lần: buổi đã có điểm danh thì dừng.
  if exists (select 1 from app.session_attendance a join app.class_session s on s.id = a.session_id where s.class_id = v_class.id) then
    return;
  end if;
  select array_agg(x.id order by x.session_date, x.session_no) into v_sessions
    from (select s.id, s.session_date, s.session_no from app.class_session s
           where s.class_id = v_class.id and s.is_demo order by s.session_date, s.session_no limit 2) x;  -- allow-number: hai buổi đầu có dữ liệu mẫu
  select array_agg(e.student_id order by e.created_at, e.id) into v_students
    from app.enrollment e join app.enrollment_class ec on ec.enrollment_id = e.id and ec.class_id = v_class.id
   where e.is_demo;
  if coalesce(array_length(v_sessions, 1), 0) < 2 or coalesce(array_length(v_students, 1), 0) < 1 then  -- allow-number: kế hoạch dữ liệu mẫu: 2 buổi đầu có dữ liệu
    return;
  end if;
  -- Ngày em vào lớp dời về trước buổi đầu (khớp buổi quá khứ).
  update app.enrollment_class ec set start_date = v_today - 21  -- allow-number: dời mốc về quá khứ cho dữ liệu mẫu
   where ec.class_id = v_class.id and ec.enrollment_id in (select id from app.enrollment where is_demo);
  -- 2.6 (810): bản rubric Đang dùng qua hàm chung (bộ CHUNG cho mọi môn).
  v_version := app.active_rubric_version(v_class.subject_code);

  for v_n in 1 .. 2 loop  -- allow-number: hai buổi mẫu
    v_session := v_sessions[v_n];
    v_back := case v_n when 1 then 14 else 7 end;  -- allow-number: buổi 1 cách 2 tuần, buổi 2 cách 1 tuần
    v_date := v_today - v_back;
    update app.class_session set session_date = v_date, is_manual = true where id = v_session;

    -- Điểm danh (giáo viên): buổi 2 em thứ ba vắng có phép, còn lại có mặt (đi muộn một em ở buổi 1).
    for v_k in 1 .. array_length(v_students, 1) loop
      v_status := case when v_n = 2 and v_k = 3 then 'VANG_CO_PHEP' when v_n = 1 and v_k = 2 then 'DI_MUON' else 'CO_MAT' end;  -- allow-number: vị trí em trong kế hoạch mẫu
      insert into app.session_attendance (session_id, class_id, branch_id, student_id, enrollment_id, teacher_status_code, teacher_marked_by, teacher_marked_at, created_by, updated_by)
      select v_session, v_class.id, p_branch_id, st, e.id, v_status, v_user, now(), v_user, v_user
        from (select v_students[v_k] as st) q
        join app.enrollment e on e.student_id = q.st and e.is_demo
       order by e.created_at limit 1;
    end loop;

    -- Nội dung buổi và bài tập về nhà.
    insert into app.session_content (session_id, branch_id, homework_text, created_by, updated_by)
    values (v_session, p_branch_id, '[MẪU] Làm các bài tập 1 đến 5 trong phiếu bài tập.', v_user, v_user);
    insert into app.session_content_line (session_id, branch_id, sort_order, line_text, created_by, updated_by)
    select v_session, p_branch_id, o::integer, t, v_user, v_user from unnest(v_lines) with ordinality as x (t, o);

    -- Buổi 1: nhận xét + điểm cho từng em có mặt, đã gửi phụ huynh (CSKH đánh dấu), buổi Done. Buổi 2: Đã chốt, chưa chấm.
    if v_n = 1 then
      -- Tiêu chí của buổi: bản Đang dùng của bộ tiêu chí môn (cùng cách app.open_session_review, không qua kiểm quyền).
      insert into app.session_review_criterion (session_id, branch_id, criterion_id, group_code, name, sort_order, rubric_version_id, level_descs, created_by, updated_by)
      select v_session, p_branch_id, rc.id, rc.group_code, rc.name, rc.sort_order, v_version,
             coalesce((select jsonb_object_agg(d.level::text, d.description) from app.review_level_desc d
                        where d.version_id = v_version and d.criterion_id = rc.id), '{}'::jsonb), v_user, v_user
        from app.review_criteria_for_subject(v_class.subject_code) rc;
      for v_att in select a.id from app.session_attendance a where a.session_id = v_session and a.teacher_status_code in ('CO_MAT', 'DI_MUON') loop
        for v_crit in select sc.id from app.session_review_criterion sc where sc.session_id = v_session loop
          insert into app.session_review_score (session_id, branch_id, session_criterion_id, attendance_id, state, score, created_by, updated_by)
          values (v_session, p_branch_id, v_crit, v_att, 'DA_DANH_GIA', 3 + (abs(hashtext(v_att::text || v_crit::text)) % 3), v_user, v_user);  -- allow-number: điểm mẫu 3 đến 5 trên thang 1 đến 5
        end loop;
        insert into app.session_student_review (attendance_id, session_id, branch_id, teacher_comment, improvement_note, parent_sent_at, parent_sent_by, created_by, updated_by)
        values (v_att, v_session, p_branch_id, '[MẪU] ' || v_review[1 + (abs(hashtext(v_att::text)) % array_length(v_review, 1))], '[MẪU] Làm thêm bài tập về nhà đều đặn.', now(), v_user, v_user, v_user);
      end loop;
    else
      -- Buổi 2: chấm bài tập về nhà của buổi 1 cho các em có mặt buổi 1 (Đã chấm, một em Làm chưa xong).
      insert into app.homework_result (session_id, branch_id, student_id, status_code, score, note, graded_session_id, created_by, updated_by)
      select v_sessions[1], p_branch_id, a.student_id,
             case when a.student_id = v_students[1] then 'DA_CHAM' else 'LAM_CHUA_XONG' end, case when a.student_id = v_students[1] then 5 else 3 end,  -- allow-number: điểm mẫu
             '[MẪU] Chấm ở buổi 2', v_session, v_user, v_user
        from app.session_attendance a where a.session_id = v_sessions[1] and a.teacher_status_code in ('CO_MAT', 'DI_MUON');
    end if;
  end loop;

  -- Trạng thái: buổi 1 Done (đã đủ bốn bước), buổi 2 Đã chốt. Ghi trực tiếp, KHÔNG gọi mark_session_done nên không trừ giờ.
  update app.class_session set status_code = 'DONE' where id = v_sessions[1];
  update app.class_session set status_code = 'DA_CHOT' where id = v_sessions[2];  -- allow-number: chỉ số buổi 2 trong mảng
end;
$$;
revoke all on function app.demo_make_sessions(uuid, uuid) from public, anon, authenticated;
