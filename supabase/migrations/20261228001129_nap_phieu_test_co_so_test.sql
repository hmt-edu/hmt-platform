-- Migration 1129 (Code D, 28/12/2026; Chat 19:09, anh OK Q-213): bộ nạp Phiếu Test nhận cột co_so_test (mã cơ sở nơi test).
-- Bối cảnh: file Lead MKT 2027 có tab Hẹn test, sau này nạp vào Phiếu Test; em có thể test ở cơ sở khác cơ sở của cơ hội.
-- Hiện trạng (thân mig 815, chưa bản nào thay sau): hình thức (hinh_thuc_test, TEST_MODE) và cấp đề (cap_de, TEST_LEVEL) ĐÃ nhận
-- từ file, trống là «Không rõ (dữ liệu cũ)»; cơ sở test luôn lấy cơ sở của cơ hội. Mig này chỉ thêm co_so_test:
--   trống: giữ như cũ (cơ sở của cơ hội); có giá trị: khớp app.branch.code (không phân biệt hoa thường), không có thì lỗi HMT_NAP_CO_SO_TEST_SAI.
-- branch_id, created_branch_id của phiếu vẫn là cơ sở của cơ hội (phạm vi xem theo cơ hội không đổi).
-- Sửa thẳng trên thân đang chạy (pg_get_functiondef), không chép file: mỗi chỗ thay phải khớp đúng một lần, không thì dừng.
-- SQL động bắt buộc vì lý do này. Không thêm bảng, không thêm chỉ mục (tra app.branch theo code đã có khoá duy nhất).

select set_config('hmt.migration', 'on', false);

create function pg_temp.patch_fn(p_fn regprocedure, p_pairs text[]) returns void language plpgsql as $f$
declare
  v_def text := pg_get_functiondef(p_fn);
  v_n int;
begin
  for i in 1 .. array_length(p_pairs, 1) / 2 loop -- allow-number: mảng xếp cặp (chữ cũ, chữ mới)
    v_n := (length(v_def) - length(replace(v_def, p_pairs[2 * i - 1], ''))) / length(p_pairs[2 * i - 1]); -- allow-number: chữ cũ ở vị trí lẻ
    if v_n <> 1 then
      raise exception 'Mig 1129: % chỗ thay thứ % khớp % lần (phải đúng 1): thân hàm đã khác, xem lại', p_fn, i, v_n;
    end if;
    v_def := replace(v_def, p_pairs[2 * i - 1], p_pairs[2 * i]); -- allow-number: chữ mới ở vị trí chẵn
  end loop;
  execute v_def;
end $f$;

select pg_temp.patch_fn('app.import_one_student_test(jsonb)'::regprocedure, array[
  -- (a) biến cơ sở test
  $o1$  v_grader uuid;
  v_id uuid;
$o1$,
  $n1$  v_grader uuid;
  v_id uuid;
  v_test_branch uuid; -- mig 1129: cơ sở test từ cột co_so_test (trống: cơ sở của cơ hội)
$n1$,
  -- (b) luật: co_so_test có giá trị thì phải là mã cơ sở có thật
  $o2$  v_code := app.issue_crm_code('PKT');
$o2$,
  $n2$  -- Mig 1129: cơ sở test (cột co_so_test, không bắt buộc). Trống giữ như cũ; mã lạ thì báo lỗi, không đoán.
  if app.import_txt(p_row, 'co_so_test') is not null then
    select b.id into v_test_branch from app.branch b where b.code = upper(app.import_txt(p_row, 'co_so_test'));
    if v_test_branch is null then
      perform app.raise_error('HMT_NAP_CO_SO_TEST_SAI', 'Cột co_so_test không đúng mã cơ sở (ví dụ CS5).');
    end if;
  end if;
  v_code := app.issue_crm_code('PKT');
$n2$,
  -- (c) ghi cơ sở test
  $o3$  values (v_code, v_opp.id, v_student, v_opp.branch_id, v_opp.branch_id, v_opp.branch_id, v_subject,$o3$,
  $n3$  values (v_code, v_opp.id, v_student, v_opp.branch_id, coalesce(v_test_branch, v_opp.branch_id), v_opp.branch_id, v_subject,$n3$
]);

drop function pg_temp.patch_fn(regprocedure, text[]);

select set_config('hmt.migration', '', false);
