// Menu trái cổng GV: màn Buổi dạy (/gv/buoi/…) sáng «Lịch dạy» (artifact S03, Chat 23:30 15/12).
import { expect, it } from 'vitest';
import { TEACHER_MENU } from '../nav/teacherNav';
import { tabActive } from './tabActive';

const lit = (pathname: string) =>
  TEACHER_MENU.filter((t) =>
    tabActive(t, t.end ? pathname === t.to : pathname.startsWith(t.to), pathname),
  ).map((t) => t.label);

it('màn buổi dạy và các bước sáng đúng một mục «Lịch dạy»', () => {
  expect(lit('/gv/buoi/abc')).toEqual(['Lịch dạy']);
  expect(lit('/gv/buoi/abc/diem-danh')).toEqual(['Lịch dạy']);
});

it('màn khác không bị ảnh hưởng', () => {
  expect(lit('/gv')).toEqual(['Trang chủ']);
  expect(lit('/gv/lop/x')).toEqual(['Lớp của tôi']);
});
