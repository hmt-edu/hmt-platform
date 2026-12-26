-- Bật «Dữ liệu mẫu của tôi» CHỈ trên hmt-staging (E-23-32; anh Trường duyệt trên GitHub trước khi gộp).
-- Làm gì: (1) ghi khoá môi trường STAGING vào app.deployment_env; (2) đặt tham số demo_data_enabled = true (giá trị chung);
-- (3) staff_idle_logout_minutes = 480 (Q-203).
-- Chỉ deploy-staging.yml chạy file này, bằng STAGING_DB_URL. hmt-deploy (chạy thật) KHÔNG có bước này nên chạy thật không có dòng STAGING:
-- hàm tạo/xoá bộ luôn từ chối (HMT_DEMO_TAT) dù công tắc có bị bật nhầm. Chạy lại nhiều lần không sao (ghi đè cùng giá trị).
-- Tắt lại: sửa demo_data_enabled về «false» ở màn Cài đặt tham số, hoặc bỏ bước này khỏi deploy-staging.yml rồi xoá dòng deployment_env.
-- KHÔNG đưa file này vào seed.sql: seed.sql cũng chạy ở local và CI (bài pgTAP 648 tự chèn dòng STAGING, có sẵn thì trùng khoá).
\set ON_ERROR_STOP on
begin;
select set_config('hmt.migration', 'on', true);
insert into app.deployment_env (singleton, env_code) values (true, 'STAGING')
on conflict (singleton) do update set env_code = 'STAGING';
update app.setting_def set value = 'true' where key = 'demo_data_enabled';
-- Q-203 (Chat 10:21 26/12/2026, CHỜ anh OK): nhân viên tự đăng xuất sau 480 phút không thao tác, CHỈ trên hmt-staging.
-- Tài khoản thử dùng chung qua nhiều lượt Chrome cách nhau hơn 60 phút (mặc định mig 0011) nên phiên mất giữa chừng (22:36 25/12).
-- Bản chạy thật giữ 60 phút: hmt-deploy không chạy file này; thêm chốt dòng STAGING để chạy nhầm ở nơi khác cũng không đổi gì.
-- Mỗi lần deploy staging đặt lại 480 (sửa tay ở Cài đặt tham số sẽ bị ghi đè). 480 nằm trong khoảng min/max của tham số (5–1440).
update app.setting_def set value = '480' -- allow-number: Q-203, chỉ staging
 where key = 'staff_idle_logout_minutes'
   and exists (select 1 from app.deployment_env e where e.env_code = 'STAGING');
commit;
