-- Dữ liệu giả cho local và môi trường thử nghiệm (hmt-staging). KHÔNG chạy trên bản chạy thật.
-- CHỈ dữ liệu giả: không bao giờ đưa tên, số điện thoại thật của học sinh, phụ huynh vào đây.
-- Chạy lại nhiều lần không nhân đôi dữ liệu (on conflict do nothing / where not exists).

-- Chốt chặn môi trường (15/12/2026, Chat giao 03:12, trước mốc deploy bản chạy thật CS4). Viết bằng SQL thuần (không lệnh psql) vì
-- `supabase db reset` chạy file này bằng trình chạy seed của Supabase CLI, không phải psql. Chỉ chạy khi:
--   (1) DB mang khoá STAGING (app.deployment_env; deploy-staging.yml ghi khoá này trước mọi bước dữ liệu giả), hoặc
--   (2) DB local / CI: `supabase db reset` chạy seed-cho-phep-local.sql ngay trước, cùng phiên, đặt biến hmt.cho_phep_seed_local.
-- Ngoài hai trường hợp trên (chạy nhầm vào bản chạy thật): báo lỗi và dừng trước khi ghi bất cứ gì.
do $$
begin
  if not exists (select from app.deployment_env where env_code = 'STAGING')
     and coalesce(current_setting('hmt.cho_phep_seed_local', true), '') <> 'on' then
    raise exception 'seed.sql: DB không có khoá môi trường STAGING và không phải DB local, dừng, không ghi gì.';
  end if;
end
$$;

-- Phòng học: 5 phòng tạm mỗi cơ sở dạy học (CSx-T1-01 ...) do migration 071 tạo, không cần seed ở đây.

-- Cơ sở thử của seed: CS9 «Thử nghiệm» khi có (chỉ staging, 16.3: CS5 staging là dữ liệu thật HMT5), không thì CS5 (local, CI).
-- Ngày nghỉ giả để thử: một ngày chung, một ngày riêng cơ sở thử.
insert into app.holiday (holiday_date, name, branch_id)
values (date '2026-11-20', 'Ngày Nhà giáo (thử nghiệm)', null)
on conflict (holiday_date, branch_id) do nothing;
insert into app.holiday (holiday_date, name, branch_id)
-- Ngày cách hôm nay rất xa (không cứng): ngày cứng 24/12/2026 từng trùng buổi khai giảng của lớp mẫu (hôm nay + 7)
-- nên buổi đầu bị bỏ qua và dữ liệu mẫu báo HMT_NGAY_VAO_LOP_SAI từ 17/12/2026.
select current_date + 1000, 'Nghỉ riêng cơ sở thử (thử nghiệm)', id from app.branch where code = (case when exists (select 1 from app.branch where code = 'CS9') then 'CS9' else 'CS5' end)  -- allow-number: cách xa mọi ngày lớp mẫu sinh buổi
on conflict (holiday_date, branch_id) do nothing;

-- Bật thử phân hệ Bán hàng ở cơ sở thử để thử công tắc.
insert into app.feature_flag (module_code, branch_id, enabled)
select 'BAN_HANG', id, true from app.branch where code = (case when exists (select 1 from app.branch where code = 'CS9') then 'CS9' else 'CS5' end)
on conflict (module_code, branch_id) do nothing;

-- Ghi đè thử một tham số cho cơ sở thử.
insert into app.setting_branch (setting_key, branch_id, value)
select 'quotation_validity_days', id, '7' from app.branch where code = (case when exists (select 1 from app.branch where code = 'CS9') then 'CS9' else 'CS5' end)
on conflict (setting_key, branch_id) do nothing;

-- Ghi chú giả gắn vào phòng CS1-T1-01 của CS1.
insert into app.note (entity_type, entity_id, body)
select 'ROOM', r.id, 'Ghi chú thử nghiệm: máy chiếu phòng này cần kiểm tra.'
  from app.room r join app.branch b on b.id = r.branch_id
 where b.code = 'CS1' and r.code = 'CS1_T1_01'
   and not exists (select from app.note n where n.entity_type = 'ROOM' and n.entity_id = r.id);

-- ---------------------------------------------------------------------------
-- Cấu hình bán hàng giả (P5a-DB0): vài gói, giá, chính sách, điều khoản để thử. Giá thật nạp ở bước chuyển dữ liệu.
-- ---------------------------------------------------------------------------
insert into app.sales_package (code, name, package_type_code, subject_code, grade_from_code, grade_to_code)
values ('LC-TOAN-K09', 'Lớp chung Toán 9', 'LC', 'TOAN', 'K09', null),
       ('VIP-TOAN-K03K07', 'VIP Toán 3 đến 7', 'VIP', 'TOAN', 'K03', 'K07'),
       ('VNN-TOAN-K09', 'VIP nhóm nhỏ Toán 9', 'VNN', 'TOAN', 'K09', null)
on conflict (code) do nothing;
insert into app.sales_package (code, name, package_type_code) values
  ('DV-CSGK', 'Dịch vụ chăm sóc giữa kỳ', 'DV'), ('TL-MATOAN', 'Bộ tài liệu Toán', 'TL')
on conflict (code) do nothing;
insert into app.package_price (package_id, delivery_mode_code, unit_price, effective_from)
select p.id, v.mode, v.price, date '2026-09-01'
  from (values ('LC-TOAN-K09', 'OFF', 220000), ('LC-TOAN-K09', 'ONL', 120000), ('VIP-TOAN-K03K07', 'ONL', 500000),
               ('VNN-TOAN-K09', 'OFF', 300000), ('DV-CSGK', 'OFF', 300000), ('TL-MATOAN', 'OFF', 150000)) v(code, mode, price)
  join app.sales_package p on p.code = v.code
on conflict (package_id, delivery_mode_code, effective_from) do nothing;
insert into app.discount_policy (code, name, kind, max_value, fixed_value, requires_approval, valid_from)
values ('GIAM_6_THANG', 'Giảm khi đóng lộ trình', 'PERCENT', 5, true, false, date '2026-09-01'),
       ('GIAM_THUONG_LUONG', 'Giảm thương lượng', 'PERCENT', 10, false, true, date '2026-09-01'),
       ('TANG_GIO', 'Tặng giờ học', 'GIFT_HOURS', 4, false, false, date '2026-09-01')
on conflict (code) do nothing;
insert into app.gift_policy (code, name, gift_package_id, max_quantity, valid_from)
select 'QUA_TAI_LIEU', 'Tặng bộ tài liệu Toán', p.id, 1, date '2026-09-01' from app.sales_package p where p.code = 'TL-MATOAN'
on conflict (code) do nothing;
insert into app.payment_term (code, version, name, valid_from) values
  ('COC_VA_CHIA_DOT', 1, 'Cọc rồi đóng phần còn lại', date '2026-09-01'), ('CHIA_3_DOT', 1, 'Chia ba đợt', date '2026-09-01'),
  ('THANH_TOAN_MOT_LAN', 1, 'Thanh toán một lần', date '2026-12-01')
on conflict (code, version) do nothing;
insert into app.payment_term_installment (term_id, seq, share_percent, fixed_amount, due_days)
select t.id, v.seq, v.pct, v.amt, v.due
  from (values ('COC_VA_CHIA_DOT', 1, null::numeric, 1000000::bigint, 0), ('COC_VA_CHIA_DOT', 2, 100::numeric, null::bigint, 30),
               ('CHIA_3_DOT', 1, 40::numeric, null::bigint, 0), ('CHIA_3_DOT', 2, 30::numeric, null::bigint, 30),
               ('CHIA_3_DOT', 3, 30::numeric, null::bigint, 60),
               -- Một đợt đủ 100%; hạn 0 ngày = hạn đúng ngày duyệt đơn (số ngày đến hạn bắt buộc có, không để trống được).
               ('THANH_TOAN_MOT_LAN', 1, 100::numeric, null::bigint, 0)) v(code, seq, pct, amt, due)
  join app.payment_term t on t.code = v.code and t.version = 1
on conflict (term_id, seq) do nothing;

-- Mig 973 (dòng 119, Chat chọn B 22/12): CHỈ local và CI (biến hmt.cho_phep_seed_local, không có trên staging) cho người trình tự duyệt lớp,
-- để các bài kiểm thử cũ dựng lớp bằng một tài khoản chạy được. Staging, chạy thật theo mặc định: chặn.
do $$
begin
  if coalesce(current_setting('hmt.cho_phep_seed_local', true), '') = 'on' then
    update app.setting_def set value = 'true' where key = 'class_self_approval_allowed';
  end if;
end
$$;
