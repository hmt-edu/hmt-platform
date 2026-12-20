// Menu và đường dẫn của cổng Giáo viên: 5 mục theo canvas 13/12 (Trang chủ, Lịch dạy, Lớp của tôi, Hỗ trợ, Báo cáo).
// Màn Buổi dạy và các bước không có mục riêng, nằm dưới «Lịch dạy».
import { mergeTrail, type Crumb } from '../layout/crumbTrail';
import type { IconName } from '../ui/icons';

export const TEACHER_MENU: {
  to: string;
  label: string;
  icon: IconName;
  end?: boolean;
  also?: string;
}[] = [
  // «Bài tập cần chấm» thuộc «Trang chủ» (Chat 20:21 17/12, 3a); ô lối nhanh đã bỏ theo artifact S01 (Chat 10:02 20/12).
  { to: '/gv', label: 'Trang chủ', icon: 'home', end: true, also: '/gv/bai-can-cham' },
  // Màn Buổi dạy và các bước (/gv/buoi/…) sáng «Lịch dạy» (artifact S03).
  { to: '/gv/lich', label: 'Lịch dạy', icon: 'calendar', also: '/gv/buoi/' },
  { to: '/gv/lop', label: 'Lớp của tôi', icon: 'customers' },
  { to: '/gv/ho-tro', label: 'Hỗ trợ', icon: 'headset' },
  { to: '/gv/bao-cao', label: 'Báo cáo', icon: 'results' },
];

/** «Việc còn nợ» theo canvas S02b: kiểu Danh sách lọc sẵn. */
export const DEBT_PATH = '/gv/lich?kieu=ds&goc=no';
/** Đường cũ «?loc=viec-con-no» (dấu trang): chuyển sang DEBT_PATH. */
export const DEBT_FILTER = 'viec-con-no';
/** Phiếu kiểm tra đầu vào chờ chấm: đường duy nhất tới màn chấm khi có từ hai phiếu (R-CRM-11). */
export const TESTS_FILTER = 'phieu-test';
export const TESTS_PATH = `/gv/lich?loc=${TESTS_FILTER}`;
const TESTS_LABEL = 'Phiếu chờ chấm';

/** Lịch dạy lọc theo một lớp (?lop=<id>): mở từ chi tiết lớp, kiểu Danh sách, chip «Lớp: …» bỏ được (Chat 00:02 02/12, G2). */
export const CLASS_FILTER = 'lop';
export const scheduleOfClass = (classId: string) => `/gv/lich?${CLASS_FILTER}=${classId}`;

const HOME: Crumb = { label: 'Trang chủ', to: '/gv' };
const SCHEDULE: Crumb = { label: 'Lịch dạy', to: '/gv/lich' };
const CLASSES: Crumb = { label: 'Lớp của tôi', to: '/gv/lop' };
const SUPPORT: Crumb = { label: 'Hỗ trợ', to: '/gv/ho-tro' };

const SESSION_STEPS: Record<string, string> = {
  'diem-danh': 'Điểm danh',
  'noi-dung': 'Nội dung buổi',
  'cham-btvn': 'Chấm BTVN buổi trước',
  'cham-nhan-xet': 'Chấm nhận xét',
  'cham-kiem-tra': 'Chấm kiểm tra',
};

function classCrumbs(rest: string[], tail: string | null, className: string | null): Crumb[] {
  const [classId, section, id, action, studentId] = rest;
  if (!classId) return [{ label: CLASSES.label }];
  if (!section) return [CLASSES, { label: tail ?? 'Chi tiết lớp' }];
  const detail = { label: className ?? 'Chi tiết lớp', to: `/gv/lop/${classId}` };
  if (section === 'hoc-sinh') return [CLASSES, detail, { label: tail ?? 'Học sinh' }];
  const list = { label: 'Bài đã giao', to: `/gv/lop/${classId}/bai-giao` };
  if (!id) return [CLASSES, detail, { label: list.label }];
  if (id === 'moi') return [CLASSES, detail, list, { label: 'Giao bài' }];
  const assignment = { label: 'Bài giao', to: `${list.to}/${id}` };
  if (!action) return [CLASSES, detail, list, { label: assignment.label }];
  const grading = { label: 'Chấm bài nộp', to: `${assignment.to}/${action}` };
  if (!studentId) return [CLASSES, detail, list, assignment, { label: grading.label }];
  // Chấm một em: «Chấm bài nộp» bấm được để về danh sách, mẩu cuối là tên em do trang đặt vào `tail`.
  return [CLASSES, detail, list, assignment, grading, { label: tail ?? 'Học sinh' }];
}

/** Trang Buổi dạy mở từ một trang lớp (`from` nằm trong lịch sử trình duyệt): giữ «Lớp học › <tên lớp>» thay «Lịch dạy» (G3). */
export function teacherTrail(from: Crumb[] | null, own: Crumb[], pathname: string): Crumb[] {
  const fromClass = from?.[0]?.to === CLASSES.to;
  return fromClass && /^\/gv\/buoi\/[^/]+$/.test(pathname) ? mergeTrail(from, own, pathname) : own;
}

/**
 * Đường dẫn trên thanh trên của cổng Giáo viên; `tail` là tên bản ghi do trang đang mở đặt (lớp, học sinh, buổi),
 * `className` là tên lớp cho mẩu cha của các trang con trong một lớp.
 */
export function teacherCrumbs(
  pathname: string,
  search: string,
  tail: string | null,
  className: string | null = null,
): Crumb[] {
  const [section = '', ...rest] = pathname.replace(/^\/gv\/?/, '').split('/');
  const [id, step] = rest;
  switch (section) {
    case '':
      return [{ label: HOME.label }];
    case 'lich': {
      const query = new URLSearchParams(search);
      if (query.get('loc') === TESTS_FILTER) return [SCHEDULE, { label: TESTS_LABEL }];
      // Đi từ lớp sang: «Lớp học › <tên lớp> › Lịch dạy»; trang Lịch dạy đặt tên lớp vào `tail`.
      const classId = query.get(CLASS_FILTER);
      return classId
        ? [
            CLASSES,
            { label: tail ?? 'Chi tiết lớp', to: `/gv/lop/${classId}` },
            { label: SCHEDULE.label },
          ]
        : [{ label: SCHEDULE.label }];
    }
    case 'buoi': {
      const name = step ? SESSION_STEPS[step] : undefined;
      // Màn bước của buổi (Chấm nhận xét…) đặt tên buổi thật vào `tail` («Buổi 21 · T3 01/12»), chưa có thì «Buổi dạy».
      return name
        ? [SCHEDULE, { label: tail ?? 'Buổi dạy', to: `/gv/buoi/${id}` }, { label: name }]
        : [SCHEDULE, { label: tail ?? 'Buổi dạy' }];
    }
    case 'phieu-test':
      return [SCHEDULE, { label: TESTS_LABEL, to: TESTS_PATH }, { label: tail ?? 'Phiếu Test' }];
    case 'lop':
      return classCrumbs(rest, tail, className);
    case 'ho-tro':
      return id === 'tao' ? [SUPPORT, { label: 'Tạo yêu cầu' }] : [{ label: SUPPORT.label }];
    case 'bao-cao':
      return [{ label: 'Báo cáo' }];
    case 'bai-can-cham':
      return [HOME, { label: 'Bài tập cần chấm' }];
    case 'thong-bao':
      return [HOME, { label: 'Thông báo' }];
    case 'tai-khoan':
      return [HOME, { label: 'Hồ sơ cá nhân' }];
    case 'huong-dan':
      return [HOME, { label: 'Hướng dẫn sử dụng' }];
    case 'du-lieu-mau':
      return [HOME, { label: 'Dữ liệu mẫu của tôi' }];
    default:
      return [HOME];
  }
}
