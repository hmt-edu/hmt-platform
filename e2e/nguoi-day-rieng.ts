// Người dạy giả RIÊNG cho từng bài e2e có dựng buổi học (KHO 2.2, Chat chọn E1 08/12/2026).
// Luật R-LOP-08 (anh chốt 08/12/2026): giáo viên VÀ trợ giảng không được có hai buổi chồng giờ. Bài e2e chạy song song (fullyParallel,
// hai project máy tính, điện thoại, CI thử lại), nên mỗi cặp (file bài, project) dùng giáo viên, trợ giảng giả của riêng mình; trước khi dựng,
// bài huỷ buổi còn sống của CHÍNH những người này (dư từ lần chạy trước, lần thử lại), không đụng bài khác đang chạy.
// File này KHÔNG import gì: scripts/seed-users.ts đọc danh sách để tạo tài khoản (local, CI, staging). Dữ liệu giả.

/** Vai của người dạy giả: gv = giáo viên chính của bài; gvk = giáo viên «người khác»; tg = trợ giảng. */
export type VaiDay = 'gv' | 'gvk' | 'tg';

const DU_BA_VAI: VaiDay[] = ['gv', 'gvk', 'tg'];
const CHI_GV: VaiDay[] = ['gv'];

/** Tên file bài (bỏ .spec.ts) → các vai cần tài khoản riêng. Thêm bài mới có dựng buổi thì thêm vào đây. */
export const BAI_CO_BUOI: Record<string, VaiDay[]> = {
  // Dùng seedAttendance (gv-diem-danh-seed.ts): buổi của tôi, buổi có trợ giảng, buổi của người khác.
  'buoi-a': DU_BA_VAI,
  'buoi-b': DU_BA_VAI,
  'buoi-done': DU_BA_VAI,
  'buoi-doi-giao-vien': DU_BA_VAI,
  'buoi-sua-diem-danh': DU_BA_VAI,
  'diem-danh': DU_BA_VAI,
  'gv-diem-danh': DU_BA_VAI,
  'gv-hop-thoai': DU_BA_VAI,
  'gv-lms-cham-bai': DU_BA_VAI,
  'gv-lms-giao-bai': DU_BA_VAI,
  'gv-gio-day': DU_BA_VAI,
  'gv-lich-day': DU_BA_VAI,
  'gv-lop-cua-toi': DU_BA_VAI,
  'gv-chi-tiet-lop': DU_BA_VAI,
  'soi-ux-dien-thoai': DU_BA_VAI,
  // Dựng lớp, buổi riêng trong bài, chỉ một giáo viên.
  'buoi-g1-giu-cho-gio': CHI_GV,
  'buoi-hoc-thu': CHI_GV,
  'duong-di-hoc-sinh': CHI_GV,
  'gv-bao-cao-lop': CHI_GV,
  'gv-cham-btvn': CHI_GV,
  'gv-cham-kiem-tra': CHI_GV,
  'gv-gui-phu-huynh': CHI_GV,
  'gv-hoan-tat': CHI_GV,
  'gv-noi-dung': CHI_GV,
  'gv-ticket': CHI_GV,
  'gv-viec-can-lam': CHI_GV,
  'sap-het-gio': CHI_GV,
  't4-duong-hoc-sinh-moi': CHI_GV,
  'yeu-cau-buoi': CHI_GV,
};

/** Mã ngắn của project Playwright trong tên tài khoản. */
const PROJECT: Record<string, string> = { 'may-tinh': 'mt', 'dien-thoai': 'dt' };

const TEN_VAI: Record<VaiDay, string> = { gv: 'Giáo viên', gvk: 'Giáo viên khác', tg: 'Trợ giảng' };

/** Tên file bài từ đường dẫn (testInfo.file): «…/e2e/buoi-a.spec.ts» → «buoi-a». */
export function baiTuFile(file: string): string {
  return (file.split('/').pop() ?? file).replace(/\.spec\.ts$/, '');
}

/** Khoá tài khoản (phần trước @) của người dạy riêng: «gv.buoi-a.mt.cs5». Bài hoặc vai chưa khai ở BAI_CO_BUOI thì báo lỗi ngay. */
export function nguoiDay(bai: string, project: string, vai: VaiDay = 'gv'): string {
  const p = PROJECT[project];
  if (!p) throw new Error(`Project Playwright lạ: ${project}`);
  if (!BAI_CO_BUOI[bai]?.includes(vai)) {
    throw new Error(`Bài ${bai} chưa khai vai ${vai} ở e2e/nguoi-day-rieng.ts (BAI_CO_BUOI).`);
  }
  return `${vai}.${bai}.${p}.cs5`;
}

/** Mọi tài khoản người dạy riêng, cho scripts/seed-users.ts (cơ sở CS5). */
export function taiKhoanNguoiDayRieng(): {
  key: string;
  name: string;
  branch: string;
  roles: string[];
}[] {
  const out: { key: string; name: string; branch: string; roles: string[] }[] = [];
  for (const [bai, vais] of Object.entries(BAI_CO_BUOI)) {
    for (const [project, p] of Object.entries(PROJECT)) {
      for (const vai of vais) {
        out.push({
          key: nguoiDay(bai, project, vai),
          name: `${TEN_VAI[vai]} e2e ${bai} ${p} (giả)`,
          branch: 'CS5',
          roles: [vai === 'tg' ? 'TA' : 'TEACHER'],
        });
      }
    }
  }
  return out;
}
