-- Điều khoản giả «Thanh toán một lần» trong seed.sql (local, hmt-staging): một đợt đủ 100%, hạn 0 ngày, đang dùng.
begin;
select plan(3);

select is(
  (select name || ' · ' || valid_from || ' · ' || is_active from app.payment_term where code = 'THANH_TOAN_MOT_LAN' and version = 1),
  'Thanh toán một lần · 2026-12-01 · true',
  'Điều khoản có tên đúng, hiệu lực từ 01/12/2026, đang dùng');
select is(
  (select string_agg(i.seq || ':' || i.share_percent::int || '%:' || i.due_days, ',' order by i.seq)
     from app.payment_term_installment i join app.payment_term t on t.id = i.term_id
    where t.code = 'THANH_TOAN_MOT_LAN' and t.version = 1),
  '1:100%:0',
  'Đúng một đợt 100%, hạn 0 ngày');
select is(
  (select string_agg(a.seq || ':' || a.amount || ':' || a.due_days, ',' order by a.seq)
     from app.payment_term t, lateral app.payment_term_amounts(t.id, 1234567) a
    where t.code = 'THANH_TOAN_MOT_LAN' and t.version = 1),
  '1:1234567:0',
  'Chia đợt ra đúng một đợt bằng tổng đơn');

select * from finish();
rollback;
