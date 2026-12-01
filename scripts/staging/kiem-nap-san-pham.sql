-- Kiểm tệp supabase/seed-staging-san-pham.sql sau khi chạy (CI chạy trên DB local sau pgTAP). CHỈ ĐỌC: không ghi gì; sai thì báo lỗi.
-- Số đúng theo file cấu hình 01/12: 72 mã mới (27 Toán, 9 mỗi môn Anh, Văn, Lý, Hoá, KHTN), 3 mã Ngừng bán, 8 chính sách ưu đãi, 1 chính sách Tặng.
do $$
declare
  v_new integer;
  v_off integer;
  v_unpriced integer;
  v_policy integer;
  v_gift integer;
begin
  select count(*) into v_new from app.sales_package
   where code ~ '^(TOAN|ANH|VAN|LY|HOA|KHTN)-';
  select count(*) into v_off from app.sales_package where code ~ '^(TOAN|ANH|VAN|LY|HOA|KHTN)-' and not is_active;
  select count(*) into v_unpriced from app.sales_package p
   where p.code ~ '^(TOAN|ANH|VAN|LY|HOA|KHTN)-'
     and not exists (select from app.package_price pr where pr.package_id = p.id and pr.delivery_mode_code = 'OFF');
  select count(*) into v_policy from app.discount_policy
   where code in ('CK_TANG100', 'CK_LT05', 'CK_LT10', 'CK_SOM05', 'CK_ANHEM05', 'CK_TAITUC05', 'CK_CS', 'CK_BGD');
  select count(*) into v_gift from app.discount_policy where code = 'CK_TANG100' and is_gift and is_active;
  raise notice 'Sản phẩm mới %, ngừng bán %, thiếu giá Offline %, chính sách %, chính sách Tặng %', v_new, v_off, v_unpriced, v_policy, v_gift;
  if v_new <> 72 or v_off <> 3 or v_unpriced <> 0 or v_policy <> 8 or v_gift <> 1 then
    raise exception 'Tệp nạp sản phẩm staging sai số (cần 72, 3, 0, 8, 1)';
  end if;
end $$;
