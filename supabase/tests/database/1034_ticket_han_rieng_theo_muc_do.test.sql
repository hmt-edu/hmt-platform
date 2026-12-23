-- Mig 1034 (viết lại mig 955 #1632; Chat 15:47 22/12, mục (c)): hạn riêng của nhóm con áp cho mức mặc định và thấp hơn; mức cao hơn lấy số nhỏ hơn.
-- Số giờ lấy từ bảng cấu hình, không viết cứng trong bài.
begin;
create extension if not exists pgtap with schema extensions;
select no_plan();

create function pg_temp.rule(p_type text, p_priority text) returns integer language sql stable as
  $$ select resolve_hours from app.ticket_sla_rule where ticket_type = p_type and priority_code = p_priority $$;

-- Nền: nhóm con DN_01_06 (Dừng học), mức mặc định Thường. Đặt hạn riêng dài hơn mọi dòng bảng của loại DN để thấy rõ luật.
update app.ticket_category set default_priority = 'THUONG',
       resolve_hours_override = (select max(resolve_hours) from app.ticket_sla_rule where ticket_type = 'DN') + 24 -- allow-number: dữ liệu thử, dài hơn bảng
 where code = 'DN_01_06';
create temp table ov as select resolve_hours_override h from app.ticket_category where code = 'DN_01_06';

select is(app.ticket_resolve_hours('DN', 'THUONG', 'DN_01_06'), (select h from ov), 'Đúng: mức mặc định (Thường) lấy hạn riêng');
select is(app.ticket_resolve_hours('DN', 'THAP', 'DN_01_06'), (select h from ov), 'Đúng: mức thấp hơn mặc định lấy hạn riêng');
select is(app.ticket_resolve_hours('DN', 'KHAN', 'DN_01_06'), pg_temp.rule('DN', 'KHAN'),
          'Chặn hạn dài: Khẩn (cao hơn mặc định) lấy hạn bảng khi bảng ngắn hơn hạn riêng');
select is(app.ticket_resolve_hours('DN', 'CAO', 'DN_01_06'), pg_temp.rule('DN', 'CAO'),
          'Chặn hạn dài: Cao cùng số giờ với Thường trong bảng vẫn là mức cao hơn (so theo thứ tự danh mục)');

-- Hạn riêng ngắn hơn bảng: mức cao hơn vẫn lấy số nhỏ hơn, tức hạn riêng.
update app.ticket_category set resolve_hours_override = pg_temp.rule('DN', 'KHAN') - 1 where code = 'DN_01_06';
select is(app.ticket_resolve_hours('DN', 'KHAN', 'DN_01_06'), pg_temp.rule('DN', 'KHAN') - 1, 'Mức cao hơn lấy số nhỏ hơn: hạn riêng ngắn hơn bảng thì giữ hạn riêng');

-- Không có hạn riêng: theo bảng như cũ.
update app.ticket_category set resolve_hours_override = null where code = 'DN_01_06';
select is(app.ticket_resolve_hours('DN', 'THAP', 'DN_01_06'), pg_temp.rule('DN', 'THAP'), 'Không hạn riêng: theo bảng loại × mức độ');

select * from finish();
rollback;
