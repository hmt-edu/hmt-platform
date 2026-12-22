-- Migration 965 (Code D, 22/12/2026, Chat cấp số 17:26; Soi UX BUOI-01 dao-tao dòng 47, Đào tạo Lô 3): xem trước Done hàng loạt.
-- Vì sao: hộp «Hoàn thành hàng loạt» (BUOI-12) hứa «Hoàn thành N buổi» nhưng chỉ sau khi bấm mới biết buổi nào bị loại (ví dụ giáo viên
-- chưa điểm danh đủ), có lượt ra 0 buổi. Nay hộp gọi app.bulk_finish_sessions_preview khi mở để nêu trước «sẽ hoàn thành / bị loại, lý do».
-- Cách làm: chạy ĐÚNG app.bulk_finish_one (luật loại buổi của R-GIO-12 chỉ nằm một chỗ) trong giao dịch con rồi luôn hoàn lại bằng một
-- lỗi riêng, nên không ghi gì (sổ giờ, trạng thái buổi, nhật ký đều bị hoàn lại). Không trigger nào của buổi gọi ra ngoài DB (pg_net).
-- Quyền như Done hàng loạt (app.assert_bulk_finish_input: Điểm danh · Duyệt theo cơ sở của từng buổi, tối đa session_bulk_done_max).
-- Không đổi app.bulk_finish_sessions. Chỉ mục: không thêm (đọc class_session theo khoá chính).

-- app.bulk_finish_sessions_preview(p_session_ids): kết quả {ready: [{session_id, class_code, session_no}], skipped: [{…, reason}]}.
-- Ai gọi: người có Điểm danh · Duyệt (như Done hàng loạt). Không ghi dữ liệu.
create or replace function app.bulk_finish_sessions_preview(p_session_ids uuid[])
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  r record;
  -- Lý do giả chỉ để qua bước kiểm đầu vào; không được lưu vì mọi thứ bị hoàn lại.
  v_reason constant text := 'Xem trước';
  v_max integer := app.get_setting_int('session_bulk_done_max', null)::integer;
  v_sentinel constant text := 'HMT_XEM_TRUOC_HOAN_LAI';
  v_why text;
  v_msg text;
  v_ready jsonb := '[]'::jsonb;
  v_skipped jsonb := '[]'::jsonb;
begin
  -- Luật quyền và số buổi tối đa: như Done hàng loạt.
  perform app.assert_bulk_finish_input(p_session_ids, v_reason, v_max);
  for r in select s.id, s.session_no, c.code as class_code
             from app.class_session s join app.class c on c.id = s.class_id
            where s.id = any (p_session_ids) order by c.code, s.session_no loop
    v_why := null;
    -- Chạy thử trong giao dịch con; luôn ném lỗi riêng để hoàn lại. Biến v_why giữ kết quả vì biến không bị hoàn lại.
    begin
      v_why := app.bulk_finish_one(r.id, v_reason);
      raise exception '%', v_sentinel;
    exception when others then
      get stacked diagnostics v_msg = message_text;
      if v_msg is distinct from v_sentinel then
        v_why := v_msg;
      end if;
    end;
    if v_why is null then
      v_ready := v_ready || jsonb_build_object('session_id', r.id, 'class_code', r.class_code, 'session_no', r.session_no);
    else
      v_skipped := v_skipped || jsonb_build_object('session_id', r.id, 'class_code', r.class_code, 'session_no', r.session_no, 'reason', v_why);
    end if;
  end loop;
  return jsonb_build_object('ready', v_ready, 'skipped', v_skipped);
end;
$$;

revoke execute on function app.bulk_finish_sessions_preview(uuid[]) from public, anon;
grant execute on function app.bulk_finish_sessions_preview(uuid[]) to authenticated;
