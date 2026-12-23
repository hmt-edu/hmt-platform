-- Migration 1006: các hàm tiền và nạp so «hôm nay» theo ngày Việt Nam (app.vn_today, mig 999), không theo current_date (UTC).
-- Tái hiện lỗi bằng cách đọc thân hàm: xanh ở mọi giờ (lỗi chỉ lộ ra từ 00:00 tới 07:00 giờ VN). Hành vi ngày VN của app.vn_today có ở bài 999.
begin;
create extension if not exists pgtap with schema extensions;
select no_plan();

create function pg_temp.has_utc(p_fn text) returns boolean language sql stable as $$
  select pg_get_functiondef(p_fn::regprocedure) ~* '\mcurrent_date\M' $$;
create function pg_temp.has_vn(p_fn text) returns boolean language sql stable as $$
  select position('app.vn_today()' in pg_get_functiondef(p_fn::regprocedure)) > 0 $$;

-- Phiếu thu theo đơn: ngày thu hôm nay (VN) không bị coi là tương lai; bỏ trống thì lấy hôm nay VN.
select ok(not pg_temp.has_utc('app.receipt_normalize(app.sales_order, jsonb, uuid)'), 'Phiếu thu theo đơn: không còn so ngày thu với current_date');
select ok(pg_temp.has_vn('app.receipt_normalize(app.sales_order, jsonb, uuid)'), 'Phiếu thu theo đơn: so ngày thu với ngày Việt Nam');
-- Duyệt phiếu nợ đầu kỳ, hoàn tác khoản tiền vào: ngày ghi sổ số dư là ngày VN.
select ok(not pg_temp.has_utc('app.approve_opening_debt_receipt(uuid)'), 'Duyệt phiếu nợ đầu kỳ: ngày ghi sổ không theo current_date');
select ok(pg_temp.has_vn('app.approve_opening_debt_receipt(uuid)'), 'Duyệt phiếu nợ đầu kỳ: ngày ghi sổ theo ngày Việt Nam');
select ok(not pg_temp.has_utc('app.reverse_money_in(uuid, text, text)'), 'Hoàn tác khoản tiền vào: ngày ghi sổ không theo current_date');
select ok(pg_temp.has_vn('app.reverse_money_in(uuid, text, text)'), 'Hoàn tác khoản tiền vào: ngày ghi sổ theo ngày Việt Nam');
-- Nạp cơ hội: ngày tạo, ngày chốt L8D hôm nay (VN) không bị chặn «tương lai».
select ok(not pg_temp.has_utc('app.import_one_opportunity(jsonb)'), 'Nạp cơ hội: không còn so ngày với current_date');
select ok(pg_temp.has_vn('app.import_one_opportunity(jsonb)'), 'Nạp cơ hội: so ngày tạo, ngày L8D với ngày Việt Nam');

-- Bị chặn (giữ nguyên): ngày ở tương lai theo ngày VN vẫn bị chặn; thấy ở bài 064 (2999-01-01), 063 dòng 17, 999.
select * from finish();
rollback;
