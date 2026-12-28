-- Migration 1131 (Code D, 28/12/2026; Chat 19:55, 19:58; KHO-VIEC mục 10). Nạp Phiếu Test nhận kết quả và người phụ trách; người phụ trách
-- của bộ nạp Cơ hội và Phiếu Test khớp thêm theo email. Bảng tên cột: HT.NAP trong LEAD-MKT-2027/v7/HenTest.gs (tab «Hẹn test»).
--
-- 1) app.import_find_owner(text) (mới, nội bộ): tìm tài khoản NHÂN VIÊN theo thứ tự legacy_ref (tên đăng nhập cũ), username, rồi email
--    (login_name), không phân biệt hoa thường. Bậc nào khớp đúng một người thì lấy; khớp từ hai người trở lên thì lỗi dòng
--    HMT_NGUOI_PHU_TRACH_TRUNG (không đoán); không bậc nào khớp thì trả trống. Không khớp theo họ tên.
-- 2) app.import_one_opportunity: thay câu tra người phụ trách (legacy_ref hoặc username, lấy người tạo trước) bằng import_find_owner.
--    Các luật sau đó (thiếu, chưa có tài khoản, khác cơ sở mig 1049, tài khoản khoá) giữ nguyên.
-- 3) app.import_one_student_test (thân mig 815 + 1129), cột mới không bắt buộc, ghi đúng chỗ màn «Nhập kết quả» ghi:
--    trinh_do  → suggested_level_code (danh mục LEVEL: S, A, B, C); giá trị ngoài danh mục: HMT_NAP_TRINH_DO_SAI;
--    phan_loai → suggested_framework_code (danh mục FRAMEWORK_LEVEL: Cơ bản, Nâng cao); ngoài danh mục: HMT_NAP_PHAN_LOAI_SAI;
--    nhan_xet  → result_note (ô Nhận xét). Trước đây result_note lấy cột ghi_chu: không có nhan_xet thì vẫn lấy ghi_chu như cũ;
--                có cả hai thì nhận xét vào result_note, ghi chú thành một ghi chú của phiếu (app.note, STUDENT_TEST), không mất chữ nào;
--    nguoi_phu_trach → owner_id; trống: người phụ trách của cơ hội (như cũ); không tìm thấy: HMT_NGUOI_PHU_TRACH_SAI; trùng: _TRUNG.
--    Trống thì bỏ qua. Không có cột đề test (Chat 19:55).
--    co_so_test (mig 1129) nhận thêm TÊN cơ sở (so sánh bỏ dấu, hoa thường): danh sách chọn của tab Hẹn test ghi tên, không ghi mã (Chat 20:48).
-- Vá thẳng thân đang chạy (pg_get_functiondef), mỗi chỗ thay khớp đúng một lần, không thì dừng; SQL động bắt buộc vì lý do này.
-- Chỉ mục: không thêm. app.user_account nhỏ (vài trăm nhân viên), tra một lần mỗi dòng nạp; login_name, legacy_ref đã có chỉ mục duy nhất.

select set_config('hmt.migration', 'on', false);

-- ============ 1) Tra người phụ trách ============
-- Tìm nhân viên theo legacy_ref, username, rồi email; không phân biệt hoa thường. Nội bộ (bộ nạp gọi). Trùng thì lỗi, không thấy thì trống.
create or replace function app.import_find_owner(p_text text)
returns uuid
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_key text := lower(btrim(coalesce(p_text, '')));
  v_ids uuid[];
begin
  if v_key = '' then
    return null;
  end if;
  -- Bậc 1: tên đăng nhập cũ (legacy_ref).
  select array_agg(id) into v_ids from app.user_account
   where lower(legacy_ref) = v_key and student_code is null and parent_code is null;
  -- Bậc 2: tên đăng nhập hiện tại (username).
  if v_ids is null then
    select array_agg(id) into v_ids from app.user_account
     where lower(username) = v_key and student_code is null and parent_code is null;
  end if;
  -- Bậc 3: email (login_name).
  if v_ids is null then
    select array_agg(id) into v_ids from app.user_account
     where lower(login_name) = v_key and student_code is null and parent_code is null;
  end if;
  -- Luật: hai người cùng khớp một bậc thì không đoán.
  if cardinality(v_ids) > 1 then
    perform app.raise_error('HMT_NGUOI_PHU_TRACH_TRUNG', 'Người phụ trách khớp từ hai tài khoản trở lên; ghi mã cũ hoặc email cho rõ.');
  end if;
  return v_ids[1];
end;
$$;
revoke execute on function app.import_find_owner(text) from public, anon, authenticated;

create function pg_temp.patch_fn(p_fn regprocedure, p_pairs text[]) returns void language plpgsql as $f$
declare
  v_def text := pg_get_functiondef(p_fn);
  v_n int;
begin
  for i in 1 .. array_length(p_pairs, 1) / 2 loop -- allow-number: mảng xếp cặp (chữ cũ, chữ mới)
    v_n := (length(v_def) - length(replace(v_def, p_pairs[2 * i - 1], ''))) / length(p_pairs[2 * i - 1]); -- allow-number: chữ cũ ở vị trí lẻ
    if v_n <> 1 then
      raise exception 'Mig 1131: % chỗ thay thứ % khớp % lần (phải đúng 1): thân hàm đã khác, xem lại', p_fn, i, v_n;
    end if;
    v_def := replace(v_def, p_pairs[2 * i - 1], p_pairs[2 * i]); -- allow-number: chữ mới ở vị trí chẵn
  end loop;
  execute v_def;
end $f$;

-- ============ 2) Bộ nạp Cơ hội ============
select pg_temp.patch_fn('app.import_one_opportunity(jsonb)'::regprocedure, array[
  $o1$  select id into v_owner from app.user_account
   where (legacy_ref = v_owner_name or lower(username) = lower(v_owner_name)) and student_code is null and parent_code is null
   order by (legacy_ref = v_owner_name) desc, created_at, id limit 1;
$o1$,
  $n1$  -- Mig 1131: tra theo legacy_ref, username, rồi email (không phân biệt hoa thường); trùng thì lỗi dòng.
  v_owner := app.import_find_owner(v_owner_name);
$n1$
]);

-- ============ 3) Bộ nạp Phiếu Test ============
select pg_temp.patch_fn('app.import_one_student_test(jsonb)'::regprocedure, array[
  -- (a) biến
  $o1$  v_test_branch uuid; -- mig 1129: cơ sở test từ cột co_so_test (trống: cơ sở của cơ hội)
$o1$,
  $n1$  v_test_branch uuid; -- mig 1129: cơ sở test từ cột co_so_test (trống: cơ sở của cơ hội)
  v_owner uuid;          -- mig 1131: người phụ trách từ cột nguoi_phu_trach (trống: người phụ trách của cơ hội)
  v_sug_level text;      -- mig 1131: trình độ đề xuất (trinh_do)
  v_sug_framework text;  -- mig 1131: phân loại đề xuất (phan_loai)
  v_comment text := app.import_txt(p_row, 'nhan_xet');
  v_extra_note text;
$n1$,
  -- (b) luật từng cột mới
  $o2$  v_code := app.issue_crm_code('PKT');
$o2$,
  $n2$  -- Mig 1131: trình độ đề xuất theo danh mục LEVEL; trống bỏ qua, ngoài danh mục thì lỗi dòng.
  if app.import_txt(p_row, 'trinh_do') is not null then
    v_sug_level := app.import_match_catalog('LEVEL', app.import_txt(p_row, 'trinh_do'));
    if v_sug_level is null then
      perform app.raise_error('HMT_NAP_TRINH_DO_SAI', 'Cột trinh_do không có trong danh mục trình độ (S, A, B, C).');
    end if;
  end if;
  -- Mig 1131: phân loại đề xuất theo danh mục FRAMEWORK_LEVEL; trống bỏ qua, ngoài danh mục thì lỗi dòng.
  if app.import_txt(p_row, 'phan_loai') is not null then
    v_sug_framework := app.import_match_catalog('FRAMEWORK_LEVEL', app.import_txt(p_row, 'phan_loai'));
    if v_sug_framework is null then
      perform app.raise_error('HMT_NAP_PHAN_LOAI_SAI', 'Cột phan_loai không có trong danh mục phân loại (Cơ bản, Nâng cao).');
    end if;
  end if;
  -- Mig 1131: người phụ trách; trống theo cơ hội, không thấy thì lỗi dòng (trùng: import_find_owner báo lỗi).
  if app.import_txt(p_row, 'nguoi_phu_trach') is not null then
    v_owner := app.import_find_owner(app.import_txt(p_row, 'nguoi_phu_trach'));
    if v_owner is null then
      perform app.raise_error('HMT_NGUOI_PHU_TRACH_SAI', 'Người phụ trách chưa có tài khoản (nạp Người dùng trước).');
    end if;
  end if;
  -- Mig 1131: nhận xét vào result_note; không có nhận xét thì ghi chú vào result_note như cũ; có cả hai thì ghi chú thành ghi chú phiếu.
  if v_comment is not null then
    v_extra_note := app.import_txt(p_row, 'ghi_chu');
  else
    v_comment := app.import_txt(p_row, 'ghi_chu');
  end if;
  v_code := app.issue_crm_code('PKT');
$n2$,
  -- (c) cột ghi thêm
  $o3$cancel_reason_code, cancelled_at, completed_at, score, result_note, legacy_ref)$o3$,
  $n3$cancel_reason_code, cancelled_at, completed_at, score, result_note, legacy_ref,
                                suggested_level_code, suggested_framework_code)$n3$,
  $o4$v_opp.owner_id, v_grader,$o4$,
  $n4$coalesce(v_owner, v_opp.owner_id), v_grader,$n4$,
  -- (e) Cơ sở test (mig 1129) nhận cả TÊN cơ sở: danh sách chọn trên Sheet ghi tên («Hà Đông»), không ghi mã (Chat 20:48).
  $o6$    select b.id into v_test_branch from app.branch b where b.code = upper(app.import_txt(p_row, 'co_so_test'));
    if v_test_branch is null then
      perform app.raise_error('HMT_NAP_CO_SO_TEST_SAI', 'Cột co_so_test không đúng mã cơ sở (ví dụ CS5).');$o6$,
  $n6$    select b.id into v_test_branch from app.branch b
     where b.code = upper(app.import_txt(p_row, 'co_so_test')) or app.fold_text(b.name) = app.fold_text(app.import_txt(p_row, 'co_so_test'))
     order by (b.code = upper(app.import_txt(p_row, 'co_so_test'))) desc, b.sort_order limit 1;
    if v_test_branch is null then
      perform app.raise_error('HMT_NAP_CO_SO_TEST_SAI', 'Cột co_so_test không đúng mã hoặc tên cơ sở (ví dụ CS5 hoặc Mỹ Đình).');$n6$,
  $o5$          app.import_txt(p_row, 'ghi_chu'), v_legacy)
  returning id into v_id;
$o5$,
  $n5$          v_comment, v_legacy, v_sug_level, v_sug_framework)
  returning id into v_id;
  if v_extra_note is not null then
    insert into app.note (entity_type, entity_id, body) values ('STUDENT_TEST', v_id, v_extra_note);
  end if;
$n5$
]);

drop function pg_temp.patch_fn(regprocedure, text[]);

select set_config('hmt.migration', '', false);
