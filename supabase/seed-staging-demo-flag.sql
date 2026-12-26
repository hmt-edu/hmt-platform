-- Bật «Dữ liệu mẫu của tôi» CHỈ trên hmt-staging (E-23-32; anh Trường duyệt trên GitHub trước khi gộp).
-- Làm gì: (1) ghi khoá môi trường STAGING vào app.deployment_env; (2) đặt tham số demo_data_enabled = true (giá trị chung);
-- (3) staff_idle_logout_minutes = 1440 (Q-203).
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
-- Q-203 (anh OK 15:06 26/12/2026, «giữ luôn»): nhân viên tự đăng xuất sau 1440 phút (mức cao nhất của tham số) không thao tác, CHỈ trên hmt-staging.
-- Tài khoản thử dùng chung qua nhiều lượt Chrome cách nhau hơn 60 phút (mặc định mig 0011) nên phiên mất giữa chừng (22:36 25/12).
-- Bản chạy thật giữ 60 phút vì hmt-deploy không chạy file này. Đó là chốt chặn DUY NHẤT: chính file này ghi dòng STAGING ở câu trên
-- nên không chốt thêm bằng dòng đó được (chạy nhầm file này ở đâu thì nơi đó cũng thành STAGING, như công tắc dữ liệu mẫu).
-- Mỗi lần deploy staging đặt lại 1440 (sửa tay ở Cài đặt tham số sẽ bị ghi đè). Không nới khoảng 5–1440, không thêm đường tắt hẳn trong code.
update app.setting_def set value = '1440' -- allow-number: Q-203, chỉ staging
 where key = 'staff_idle_logout_minutes';
commit;
