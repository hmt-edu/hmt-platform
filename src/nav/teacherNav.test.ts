import { describe, expect, it } from 'vitest';
import { DEBT_PATH, TEACHER_MENU, teacherCrumbs } from './teacherNav';

const labels = (path: string, search = '', tail: string | null = null) =>
  teacherCrumbs(path, search, tail).map((c) => c.label);

describe('Menu cổng Giáo viên (BA mục 4)', () => {
  it('đúng 5 mục theo thứ tự, không còn «Cần làm» và «Tài khoản»', () => {
    expect(TEACHER_MENU.map((m) => m.label)).toEqual([
      'Trang chủ',
      'Lịch dạy',
      'Lớp học',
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
  });

  it('bộ lọc «Việc còn nợ» có mẩu riêng; phiếu Test quay về bộ lọc đó', () => {
    expect(labels('/gv/lich', '?loc=viec-con-no')).toEqual(['Lịch dạy', 'Việc còn nợ']);
    expect(labels('/gv/lich')).toEqual(['Lịch dạy']);
    expect(teacherCrumbs('/gv/phieu-test/t1', '', null)[1]?.to).toBe(DEBT_PATH);
  });

  it('lớp học: chi tiết, học sinh, bài giao, chấm bài', () => {
    expect(labels('/gv/lop')).toEqual(['Lớp học']);
    expect(labels('/gv/lop/c1', '', 'Toán 8')).toEqual(['Lớp học', 'Toán 8']);
    expect(labels('/gv/lop/c1/hoc-sinh/s1', '', 'Em A')).toEqual([
      'Lớp học',
      'Chi tiết lớp',
      'Em A',
    ]);
    expect(labels('/gv/lop/c1/bai-giao/a1/cham/s1')).toEqual([
      'Lớp học',
      'Chi tiết lớp',
      'Bài đã giao',
      'Bài giao',
      'Chấm bài nộp',
    ]);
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
