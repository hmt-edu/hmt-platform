// Soi UX Đào tạo 59 (Chat 17:45 24/12): màn Điểm danh một buổi có ô «Ghi chú gửi giáo viên» riêng (R-DD-05), lưu khi rời ô.
import { fireEvent, render, screen } from '@testing-library/react';
import { describe, expect, it, vi } from 'vitest';
import type { OpsStudent } from './sessionTypes';

const mutate = vi.fn();
vi.mock('../diem-danh/useAttendanceData', () => ({
  useSaveVisibleNote: () => ({ mutate, isPending: false }),
  useVisibleNotes: () => ({ data: new Map() }),
}));
vi.mock('../../ui/toastContext', () => ({ useToast: () => vi.fn() }));

const { VisibleNoteField } = await import('./SessionOpsPage');

const st: OpsStudent = {
  student_id: 'hs1',
  student_code: 'HS-GIA-01',
  full_name: 'Học sinh giả Một',
  ops_status_code: null,
  contact_reason_code: null,
  ops_note: null,
  teacher_status_code: null,
};

describe('Ô «Ghi chú gửi giáo viên» ở Điểm danh một buổi', () => {
  it('gõ rồi rời ô thì lưu đúng em, đúng buổi', () => {
    mutate.mockClear();
    render(<VisibleNoteField sessionId="b1" st={st} saved={null} disabled={false} />);
    const box = screen.getByRole('textbox', { name: 'Ghi chú gửi giáo viên · Học sinh giả Một' });
    fireEvent.change(box, { target: { value: '  Em cần ôn phân số  ' } });
    fireEvent.blur(box);
    expect(mutate).toHaveBeenCalledWith(
      { sessionId: 'b1', studentId: 'hs1', note: 'Em cần ôn phân số' },
      expect.anything(),
    );
  });
  it('chặn: chưa đổi chữ thì không lưu; đang tải thì khoá ô', () => {
    mutate.mockClear();
    const { rerender } = render(
      <VisibleNoteField sessionId="b1" st={st} saved="Đã nhắc" disabled={false} />,
    );
    fireEvent.blur(screen.getByRole('textbox'));
    expect(mutate).not.toHaveBeenCalled();
    rerender(<VisibleNoteField sessionId="b1" st={st} saved={undefined} disabled={false} />);
    expect(screen.getByRole<HTMLInputElement>('textbox').disabled).toBe(true);
  });
});
