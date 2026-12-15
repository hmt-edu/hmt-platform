// S07 buổi rỗng (Chat 23:22 15/12): «Kiểm và hoàn tất» khoá như «Đánh dấu đã xong»: aria-disabled + title = lý do, bấm không mở hộp.
import { fireEvent, render, screen } from '@testing-library/react';
import { describe, expect, it, vi } from 'vitest';
import { NO_STUDENTS_REPORT } from './ClassReportExport';
import { ReviewSessionActions } from './ReviewSessionActions';

vi.mock('../../lib/db', () => ({ useBoolSetting: () => false }));
vi.mock('./useSessionContent', () => ({
  useSessionOverview: () => ({ data: { status_code: 'DA_CHOT' } }),
}));
vi.mock('./sessionProgress', () => ({ hasEnded: () => true }));
vi.mock('./ClassReportExport', () => ({
  NO_STUDENTS_REPORT: 'Buổi không có học sinh nào nên không có báo cáo lớp để xuất.',
  ClassReportExport: () => null,
}));
vi.mock('./CompleteDialog', () => ({
  CompleteDialog: ({ open }: { open: boolean }) =>
    open ? <div role="dialog">Hộp hoàn tất</div> : null,
}));
vi.mock('./SessionTicketDialogs', () => ({ EditTicketDialog: () => null }));

describe('ReviewSessionActions: Kiểm và hoàn tất khi buổi không có học sinh', () => {
  it('buổi rỗng: nút khoá, hiện lý do, bấm không mở hộp', () => {
    render(<ReviewSessionActions sessionId="s1" unsaved={false} blocked={NO_STUDENTS_REPORT} />);
    const button = screen.getByRole('button', { name: 'Kiểm và hoàn tất' });
    expect(button.getAttribute('aria-disabled')).toBe('true');
    expect(button.getAttribute('title')).toBe(NO_STUDENTS_REPORT);
    fireEvent.click(button);
    expect(screen.queryByRole('dialog')).toBeNull();
  });

  it('buổi có học sinh: nút mở hộp như cũ', () => {
    render(<ReviewSessionActions sessionId="s1" unsaved={false} />);
    const button = screen.getByRole('button', { name: 'Kiểm và hoàn tất' });
    expect(button.getAttribute('aria-disabled')).toBeNull();
    fireEvent.click(button);
    expect(screen.getByRole('dialog')).toBeTruthy();
  });
});
