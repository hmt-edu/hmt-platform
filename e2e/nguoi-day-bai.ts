// Người dạy giả riêng của bài e2e ĐANG chạy (file bài + project lấy từ test.info()), xem e2e/nguoi-day-rieng.ts (KHO 2.2, luật 808).
import { test } from '@playwright/test';
import pg from 'pg';
import { DB_URL } from './bao-gia-seed';
import { DOMAIN } from './helpers';
import { BAI_CO_BUOI, baiTuFile, nguoiDay, type VaiDay } from './nguoi-day-rieng';

/** Khoá tài khoản (phần trước @) của người dạy riêng của bài đang chạy, dùng cho loginStaff, enterAs… */
export function nguoiDayBai(vai: VaiDay = 'gv'): string {
  const info = test.info();
  return nguoiDay(baiTuFile(info.file), info.project.name, vai);
}

/** Email của người dạy riêng của bài đang chạy (để tra id trong DB). */
export function emailNguoiDayBai(vai: VaiDay = 'gv'): string {
  return `${nguoiDayBai(vai)}@${DOMAIN}`;
}

/**
 * Gọi ĐẦU beforeAll, trước khi dựng lớp, buổi: huỷ mọi buổi còn sống (Nháp, Chốt lịch, Hoàn thành) mà người dạy riêng của bài này
 * đang dạy hoặc trợ giảng (dư từ lần chạy trước, lần thử lại), để buổi dựng mới không chồng giờ (R-LOP-08, 08/12/2026).
 * Chỉ đụng người dạy của chính bài này (file + project), không đụng bài khác chạy song song. Dữ liệu giả.
 */
export async function donBuoiCuCuaBai(): Promise<void> {
  const info = test.info();
  const bai = baiTuFile(info.file);
  const emails = (BAI_CO_BUOI[bai] ?? []).map(
    (vai) => `${nguoiDay(bai, info.project.name, vai)}@${DOMAIN}`,
  );
  const db = new pg.Client({ connectionString: DB_URL });
  await db.connect();
  try {
    await db.query(
      `update app.class_session s set status_code = 'HUY_KHONG_PHI'
        where s.status_code in ('NHAP', 'DA_CHOT', 'DONE')
          and exists (select from auth.users u where u.email = any($1::text[]) and u.id in (s.teacher_id, s.assistant_id))`,
      [emails],
    );
  } finally {
    await db.end();
  }
}
