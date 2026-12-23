-- Migration 1049 (Chat 14:53 23/12, cấp số 1049; rủi ro CAO: nạp dữ liệu Cơ hội, đổi luật người phụ trách lúc nạp).
-- Quyết định: Q-157. File thật có Sale của một cơ sở giữ cơ hội của cơ sở khác (Sale CS2 giữ cơ hội CS1, CS5: 203 dòng ở vòng 7).
-- Trước mig này: app.import_one_opportunity (thân mig 936, vá ngày VN mig 1006) chặn dòng bằng HMT_NGUOI_PHU_TRACH_SAI
-- «Người phụ trách không thuộc cơ sở của dòng này» khi tài khoản người phụ trách có branch_id khác cơ sở của dòng.
-- Sửa (chỉ hàm nạp):
--   Người phụ trách là nhân viên (tra như cũ: legacy_ref hoặc username, không phải tài khoản học sinh, phụ huynh) mà không thuộc cơ sở
--   của dòng (cơ sở chính hoặc thành viên cơ sở, cùng điều kiện app.user_in_branch của mig 861) thì KHÔNG lỗi: dòng vẫn nạp, giữ
--   người phụ trách đó, kèm cảnh báo «Người phụ trách thuộc cơ sở khác (CSx)» (CSx = cơ sở chính của tài khoản).
--   Người phụ trách là phụ huynh, học sinh hoặc chưa có tài khoản: vẫn lỗi như cũ (câu «chưa có tài khoản»).
-- Không đổi: app.assert_staff_in_branch và mọi hàm gán, tạo thường (giao diện vẫn chỉ gán người của đúng cơ sở); không thêm
-- app.branch_member; không mở quyền xem (RLS cơ hội giữ nguyên theo cơ sở). Không hồi tố dữ liệu đã nạp.
-- Cách vá: pg_get_functiondef trên thân đang chạy (mig 1006 đã vá thân này bằng cách đó, mig 1044 cũng vá cùng hàm ở chỗ khác);
-- chỗ thay phải khớp đúng một lần, không thì dừng. SQL động có chủ đích (bài học #1733: chép thân từ file sẽ đè các vá động).
-- Chỉ mục: không thêm (tra user_account theo khoá chính, branch theo khoá chính). Quyền giữ nguyên (create or replace không đổi grant).
select set_config('hmt.migration', 'on', false);

do $$
declare
  v_fn regprocedure := 'app.import_one_opportunity(jsonb)'::regprocedure;
  v_def text := pg_get_functiondef(v_fn);
  v_old constant text := $o$  if not exists (select from app.user_account where id = v_owner and branch_id = v_branch) then
    perform app.raise_error('HMT_NGUOI_PHU_TRACH_SAI', 'Người phụ trách không thuộc cơ sở của dòng này.');
  end if;$o$;
  v_new constant text := $n$  -- Mig 1049 (Q-157): người phụ trách là nhân viên cơ sở khác vẫn nạp, kèm cảnh báo; không lỗi, không thêm thành viên cơ sở.
  if not app.user_in_branch(v_owner, v_branch) then
    v_warnings := v_warnings || to_jsonb('Người phụ trách thuộc cơ sở khác ('
      || coalesce((select b.code from app.user_account a join app.branch b on b.id = a.branch_id where a.id = v_owner), 'chưa gắn cơ sở')
      || ').'::text);
  end if;$n$;
  v_n integer := (length(v_def) - length(replace(v_def, v_old, ''))) / length(v_old);
begin
  if v_n <> 1 then
    raise exception 'Mig 1049: % chỗ thay khớp % lần (phải đúng 1): thân hàm đã khác, xem lại', v_fn, v_n;
  end if;
  execute replace(v_def, v_old, v_new);
end $$;

select set_config('hmt.migration', '', false);
