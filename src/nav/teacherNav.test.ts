import { describe, expect, it } from 'vitest';
import {
  TESTS_PATH,
  TEACHER_MENU,
  scheduleOfClass,
  teacherCrumbs,
  teacherTrail,
} from './teacherNav';

const labels = (path: string, search = '', tail: string | null = null) =>
  teacherCrumbs(path, search, tail).map((c) => c.label);

describe('Menu cổng Giáo viên (BA mục 4)', () => {
  it('đúng 5 mục theo canvas 13/12, thứ tự cố định', () => {
    expect(TEACHER_MENU.map((m) => m.label)).toEqual([
      'Trang chủ',
      'Lịch dạy',
      'Lớp của tôi',
      'Hỗ trợ',
      'Báo cáo',
    ]);
  });

  it('buổi dạy và các bước nằm dưới «Lịch dạy», mẩu cha bấm được', () => {
    expect(teacherCrumbs('/gv/buoi/b1/diem-danh', '', null)).toEqual([
      { label: 'Lịch dạy', to: '/gv/lich' },
      { label: 'Buổi dạy', to: '/gv/buoi/b1' },
      { label: 'Điểm danh' },
    ]);
    expect(labels('/gv/buoi/b1', '', 'Buổi 3')).toEqual(['Lịch dạy', 'Buổi 3']);
    // Màn bước có tên buổi thật thì mẩu giữa là tên buổi, vẫn bấm về Buổi dạy (G3).
    expect(teacherCrumbs('/gv/buoi/b1/cham-nhan-xet', '', 'Buổi 21 · T3 01/12')).toEqual([
      { label: 'Lịch dạy', to: '/gv/lich' },
      { label: 'Buổi 21 · T3 01/12', to: '/gv/buoi/b1' },
      { label: 'Chấm nhận xét' },
    ]);
  });

  it('mở buổi từ lớp: đường dẫn giữ «Lớp học › <tên lớp>»; vào từ nơi khác giữ «Lịch dạy» (G3)', () => {
    const from = [
      { label: 'Lớp của tôi', to: '/gv/lop' },
      { label: 'Toán 8', to: '/gv/lop/c1' },
    ];
    const own = teacherCrumbs('/gv/buoi/b1', '', 'Buổi 3');
    expect(teacherTrail(from, own, '/gv/buoi/b1').map((c) => c.label)).toEqual([
      'Lớp của tôi',
      'Toán 8',
      'Buổi 3',
    ]);
    expect(teacherTrail(null, own, '/gv/buoi/b1')).toEqual(own);
    expect(teacherTrail(from, own, '/gv/buoi/b1/diem-danh')).toEqual(own);
  });

  it('Lịch dạy lọc theo lớp: «Lớp học › <tên lớp> › Lịch dạy», bấm tên lớp về đúng lớp (G2, G3)', () => {
    expect(scheduleOfClass('c1')).toBe('/gv/lich?lop=c1');
    expect(teacherCrumbs('/gv/lich', '?lop=c1', 'Toán 8 · CS4')).toEqual([
      { label: 'Lớp của tôi', to: '/gv/lop' },
      { label: 'Toán 8 · CS4', to: '/gv/lop/c1' },
      { label: 'Lịch dạy' },
    ]);
    expect(labels('/gv/lich', '?lop=c1')).toEqual(['Lớp của tôi', 'Chi tiết lớp', 'Lịch dạy']);
  });

  it('danh sách phiếu chờ chấm có mẩu riêng; phiếu Test quay về danh sách đó', () => {
    expect(labels('/gv/lich', '?loc=phieu-test')).toEqual(['Lịch dạy', 'Phiếu chờ chấm']);
    expect(labels('/gv/lich')).toEqual(['Lịch dạy']);
    expect(teacherCrumbs('/gv/phieu-test/t1', '', null)[1]?.to).toBe(TESTS_PATH);
  });

  it('Bài tập cần chấm: đầu trang đúng tên màn, nằm dưới Trang chủ, menu Trang chủ sáng', () => {
    expect(labels('/gv/bai-can-cham')).toEqual(['Trang chủ', 'Bài tập cần chấm']);
    expect(TEACHER_MENU.find((m) => m.to === '/gv')?.also).toBe('/gv/bai-can-cham');
  });

  it('lớp học: chi tiết, học sinh, bài giao, chấm bài', () => {
    expect(labels('/gv/lop')).toEqual(['Lớp của tôi']);
    expect(labels('/gv/lop/c1', '', 'Toán 8')).toEqual(['Lớp của tôi', 'Toán 8']);
    expect(labels('/gv/lop/c1/hoc-sinh/s1', '', 'Em A')).toEqual([
      'Lớp của tôi',
      'Chi tiết lớp',
      'Em A',
    ]);
    expect(labels('/gv/lop/c1/bai-giao/a1/cham')).toEqual([
      'Lớp của tôi',
      'Chi tiết lớp',
      'Bài đã giao',
      'Bài giao',
      'Chấm bài nộp',
    ]);
  });

  it('RS-1205-05: trang con của lớp ghi tên lớp thật, chấm một em quay được về danh sách', () => {
    const crumbs = teacherCrumbs('/gv/lop/c1/bai-giao/a1/cham/s1', '', 'Em A', 'Toán 8');
    expect(crumbs.map((c) => c.label)).toEqual([
      'Lớp của tôi',
      'Toán 8',
      'Bài đã giao',
      'Bài giao',
      'Chấm bài nộp',
      'Em A',
    ]);
    expect(crumbs[1]?.to).toBe('/gv/lop/c1');
    expect(crumbs[4]?.to).toBe('/gv/lop/c1/bai-giao/a1/cham');
  });

  it('mọi mẩu trừ mẩu cuối đều có địa chỉ', () => {
    for (const path of [
      '/gv/buoi/b1/noi-dung',
      '/gv/lop/c1/bai-giao/moi',
      '/gv/ho-tro/tao',
      '/gv/tai-khoan',
    ]) {
      expect(
        teacherCrumbs(path, '', null)
          .slice(0, -1)
          .every((c) => c.to),
      ).toBe(true);
    }
  });
});
