// Ô lý do đi muộn, vắng ở bước Điểm danh (R-DD-08): gửi gì, khi nào. Ô chọn thay bằng <select> thường (Radix không chạy được trong jsdom).
import { QueryClient, QueryClientProvider } from '@tanstack/react-query';
import { cleanup, fireEvent, render, screen, waitFor } from '@testing-library/react';
import { afterEach, beforeEach, expect, it, vi } from 'vitest';
import type { AttendanceStudent } from './attendanceLogic';
import { TeacherReasonCell } from './TeacherReasonCell';

const rpc = vi.fn();
const toast = vi.fn();
vi.mock('../../lib/db', () => ({
  useDb: () => ({}),
  rpc: (...args: unknown[]) => rpc(...args) as unknown,
  errorOf: (e: Error) => ({ code: 'X', message: e.message }),
}));
vi.mock('./sessionCache', () => ({ refreshSession: () => Promise.resolve() }));
vi.mock('../../ui/toastContext', () => ({ useToast: () => toast }));
vi.mock('../../ui/OptionalSelect', () => ({
  OptionalSelect: (p: {
    label: string;
    value: string;
    placeholder: string;
    options: { value: string; label: string }[];
    onChange: (v: string) => void;
  }) => (
    <select aria-label={p.label} value={p.value} onChange={(e) => p.onChange(e.target.value)}>
      <option value="">{p.placeholder}</option>
      {p.options.map((o) => (
        <option key={o.value} value={o.value}>
          {o.label}
        </option>
      ))}
    </select>
  ),
}));

const reasons = [
  { code: 'OM', name: 'Ốm', requires_note: false },
  { code: 'KHAC', name: 'Khác', requires_note: true },
];
const beforeSave = vi.fn(() => Promise.resolve(true));

function show(status: string | null, student: Partial<AttendanceStudent> = {}, list = reasons) {
  render(
    <QueryClientProvider client={new QueryClient()}>
      <TeacherReasonCell
        sessionId="s1"
        student={{ student_id: 'h1', full_name: 'Em giả A', ...student } as AttendanceStudent}
        status={status}
        reasons={list}
        disabled={false}
        beforeSave={beforeSave}
      />
    </QueryClientProvider>,
  );
}
const select = () => screen.queryByLabelText('Lý do của Em giả A');
const note = () => screen.queryByLabelText('Ghi chú của Em giả A');
const entries = () => rpc.mock.calls.map((c) => (c[2] as { p_entries: unknown[] }).p_entries[0]);

beforeEach(() => {
  rpc.mockReset().mockResolvedValue(1);
  beforeSave.mockClear().mockResolvedValue(true);
  toast.mockClear();
});
afterEach(cleanup);

it('em Có mặt, chưa điểm danh, hoặc máy chủ chưa có danh sách lý do: chỉ có ô ghi chú như trước', () => {
  show('CO_MAT');
  expect(select()).toBeNull();
  expect(note()).toBeTruthy();
  cleanup();
  show(null);
  expect(select()).toBeNull();
  cleanup();
  show('DI_MUON', {}, []);
  expect(select()).toBeNull();
  expect(note()).toBeTruthy();
});

it('em Vắng: chọn lý do là lưu ngay, sau khi trạng thái đã lưu xong', async () => {
  show('VANG_CO_PHEP');
  fireEvent.change(select()!, { target: { value: 'OM' } });
  await waitFor(() => expect(entries()).toEqual([{ student_id: 'h1', reason_code: 'OM' }]));
  expect(beforeSave.mock.invocationCallOrder[0]).toBeLessThan(rpc.mock.invocationCallOrder[0]!);
});

it('em Vắng không chọn lý do, chỉ gõ ghi chú thì lưu được (lý do không bắt buộc, Q-56)', async () => {
  show('VANG_KHONG_PHEP');
  fireEvent.change(note()!, { target: { value: 'Chưa liên lạc được' } });
  fireEvent.blur(note()!);
  await waitFor(() =>
    expect(entries()).toEqual([{ student_id: 'h1', note: 'Chưa liên lạc được' }]),
  );
  expect(screen.queryByText(/Cần ghi chú/)).toBeNull();
});

it('trạng thái chưa lưu được thì không gửi lý do', async () => {
  beforeSave.mockResolvedValue(false);
  show('VANG_CO_PHEP');
  fireEvent.change(select()!, { target: { value: 'OM' } });
  await waitFor(() => expect((select() as HTMLSelectElement).value).toBe(''));
  expect(rpc).not.toHaveBeenCalled();
});

it('«Khác» chờ có ghi chú mới gửi, gửi cùng lúc cả hai (R-HT-04)', async () => {
  show('DI_MUON');
  fireEvent.change(select()!, { target: { value: 'KHAC' } });
  expect(screen.getByText('Cần ghi chú để lưu lý do này')).toBeTruthy();
  fireEvent.blur(note()!);
  expect(rpc).not.toHaveBeenCalled();
  fireEvent.change(note()!, { target: { value: ' Đi thi đấu ' } });
  fireEvent.blur(note()!);
  await waitFor(() =>
    expect(entries()).toEqual([{ student_id: 'h1', note: 'Đi thi đấu', reason_code: 'KHAC' }]),
  );
});

it('đang là «Khác» mà xoá trắng ghi chú: nhắc tại ô, không gửi', () => {
  show('DI_MUON', { teacher_reason_code: 'KHAC', teacher_note: 'Đi thi đấu' });
  expect(screen.queryByText(/Cần ghi chú/)).toBeNull();
  fireEvent.change(note()!, { target: { value: '' } });
  fireEvent.blur(note()!);
  expect(screen.getByText(/Cần ghi chú/)).toBeTruthy();
  expect(rpc).not.toHaveBeenCalled();
});

it('mục đã Ngừng vẫn hiện đúng tên ở dòng cũ; ghi chú cũ vẫn hiện', () => {
  show('VANG_CO_PHEP', {
    teacher_reason_code: 'CU',
    teacher_reason_name: 'Lý do cũ',
    teacher_note: 'Ghi chú cũ',
  });
  expect((select() as HTMLSelectElement).selectedOptions[0]?.textContent).toBe('Lý do cũ');
  expect((note() as HTMLInputElement).value).toBe('Ghi chú cũ');
});

it('máy chủ từ chối: báo lỗi và trả ô về lý do đã lưu', async () => {
  rpc.mockRejectedValue(new Error('Buổi đã Done'));
  show('VANG_CO_PHEP');
  fireEvent.change(select()!, { target: { value: 'OM' } });
  await waitFor(() => expect(toast).toHaveBeenCalled());
  expect((select() as HTMLSelectElement).value).toBe('');
});

it('gõ ghi chú rồi chọn lý do ngay: lần lưu ghi chú không gửi kèm lý do trống để khỏi đè lý do vừa chọn', async () => {
  show('VANG_CO_PHEP');
  fireEvent.change(note()!, { target: { value: 'Sốt' } });
  fireEvent.blur(note()!);
  fireEvent.change(select()!, { target: { value: 'OM' } });
  await waitFor(() => expect(rpc).toHaveBeenCalledTimes(2));
  expect(entries()).toEqual([
    { student_id: 'h1', note: 'Sốt' },
    { student_id: 'h1', note: 'Sốt', reason_code: 'OM' },
  ]);
});

it('ghi chú đang lưu dở mà chọn «Khác»: vẫn gửi lý do kèm ghi chú, không mất âm thầm (Ra soát 18:06 20/12)', async () => {
  let finish: (n: number) => void = () => undefined;
  rpc.mockImplementationOnce(() => new Promise((resolve) => (finish = resolve)));
  show('VANG_CO_PHEP');
  fireEvent.change(note()!, { target: { value: 'Đi thi đấu' } });
  fireEvent.blur(note()!);
  await waitFor(() => expect(rpc).toHaveBeenCalledTimes(1));
  fireEvent.change(select()!, { target: { value: 'KHAC' } });
  expect(screen.queryByText(/Cần ghi chú/)).toBeNull();
  finish(1);
  await waitFor(() => expect(rpc).toHaveBeenCalledTimes(2));
  expect(entries()[1]).toEqual({ student_id: 'h1', note: 'Đi thi đấu', reason_code: 'KHAC' });
});

it('hai lần chọn liên tiếp đi lần lượt, lần sau không bị lần trước đè', async () => {
  let finish: (n: number) => void = () => undefined;
  rpc.mockImplementationOnce(() => new Promise((resolve) => (finish = resolve)));
  show('VANG_CO_PHEP', { teacher_note: 'Sốt' });
  fireEvent.change(select()!, { target: { value: 'OM' } });
  fireEvent.change(select()!, { target: { value: 'KHAC' } });
  await waitFor(() => expect(rpc).toHaveBeenCalledTimes(1));
  finish(1);
  await waitFor(() => expect(rpc).toHaveBeenCalledTimes(2));
  expect(entries().map((e) => (e as { reason_code: string }).reason_code)).toEqual(['OM', 'KHAC']);
});

it('đang là «Khác», xoá trắng ghi chú rồi đổi sang «Ốm»: xoá luôn ghi chú cũ ở máy chủ', async () => {
  show('VANG_CO_PHEP', { teacher_reason_code: 'KHAC', teacher_note: 'Đi thi đấu' });
  fireEvent.change(note()!, { target: { value: '' } });
  fireEvent.blur(note()!);
  fireEvent.change(select()!, { target: { value: 'OM' } });
  await waitFor(() =>
    expect(entries()).toEqual([{ student_id: 'h1', note: '', reason_code: 'OM' }]),
  );
});
