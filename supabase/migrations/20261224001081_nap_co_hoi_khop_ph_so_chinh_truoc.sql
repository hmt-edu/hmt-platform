-- Mig 1081 (Chat 10:06, 10:24 24/12; rủi ro CAO: nạp dữ liệu Cơ hội). Phần «thứ tự khớp» của lỗi ghép nhầm phụ huynh (vòng 8 staging).
-- Lỗi: app.import_one_opportunity tìm phụ huynh theo `phone in (sdt_ph, sdt_2) or phone_2 in (sdt_ph, sdt_2)` và chỉ xếp theo
--   record_status, created_at. Khi nhiều hồ sơ cùng khớp, cơ hội gắn vào hồ sơ CŨ NHẤT, kể cả khi đã có hồ sơ mà số chính đúng bằng
--   SĐT PH của dòng (ví dụ hồ sơ khác chỉ có số thứ hai trùng). Nạp học sinh đã ưu tiên số chính từ mig 946 (luật H1); cơ hội thì chưa.
-- Sửa (chỉ thứ tự chọn, KHÔNG đổi luật R-V2-04 «khớp theo số chính hoặc số thứ hai», anh chốt 27/11 và 05/11):
--   ưu tiên 1: số chính của hồ sơ = SĐT PH của dòng; 2: số thứ hai của hồ sơ = SĐT PH; 3: số chính = SĐT 2 của dòng; 4: số thứ hai = SĐT 2.
--   Cùng mức thì như cũ (hồ sơ Đang dùng trước, rồi hồ sơ cũ hơn). Không có hồ sơ nào khớp thì tạo mới như cũ.
-- Không sửa ở đây (chờ anh, Q-180): ca SĐT PH không là số chính của ai nhưng là số thứ hai của hồ sơ khác, hoặc SĐT 2 của dòng là số chính
--   của hồ sơ khác: vẫn GẮN vào hồ sơ đó theo luật hiện hành. Không hồi tố dữ liệu đã nạp.
-- Cách vá: pg_get_functiondef trên thân đang chạy (mig 936, vá động 1006, 1044, 1049); chỗ thay phải khớp đúng một lần, không thì dừng.
--   SQL động có chủ đích (bài học #1733: chép thân từ file sẽ đè các vá động).
-- Chỉ mục: không thêm (parent(phone), parent(phone_2) có sẵn; câu chỉ đổi thứ tự sắp trong tập đã lọc). Quyền giữ nguyên.
select set_config('hmt.migration', 'on', false);

do $$
declare
  v_fn regprocedure := 'app.import_one_opportunity(jsonb)'::regprocedure;
  v_def text := pg_get_functiondef(v_fn);
  v_old constant text := $o$   where p.phone in (v_phone, coalesce(v_phone_2, v_phone)) or p.phone_2 in (v_phone, coalesce(v_phone_2, v_phone))
   order by (p.record_status = 'DANG_DUNG') desc, p.created_at, p.id limit 1;$o$;
  v_new constant text := $n$   where p.phone in (v_phone, coalesce(v_phone_2, v_phone)) or p.phone_2 in (v_phone, coalesce(v_phone_2, v_phone))
   -- Mig 1081: hồ sơ có số chính đúng SĐT PH của dòng trước, rồi số thứ hai = SĐT PH, rồi khớp theo SĐT 2 của dòng (phone_2 có thể trống).
   order by (p.phone = v_phone) desc, coalesce(p.phone_2 = v_phone, false) desc, (p.phone = v_phone_2) is true desc,
            (p.record_status = 'DANG_DUNG') desc, p.created_at, p.id limit 1;$n$;
  v_n integer := (length(v_def) - length(replace(v_def, v_old, ''))) / length(v_old);
begin
  if v_n <> 1 then
    raise exception 'Mig 1081: % chỗ thay khớp % lần (phải đúng 1): thân hàm đã khác, xem lại', v_fn, v_n;
  end if;
  execute replace(v_def, v_old, v_new);
end $$;

select set_config('hmt.migration', '', false);
