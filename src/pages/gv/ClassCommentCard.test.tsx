import { fireEvent, render, screen } from '@testing-library/react';
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import { ToastProvider } from '../../ui/Toast';
import { ClassCommentCard } from './ClassCommentCard';
import type { SessionOverview } from './sessionContent';

const mutateAsync = vi.fn((input: unknown) => Promise.resolve(input ? 1 : 0));
vi.mock('./useSessionContent', () => ({
  useSaveSessionContent: () => ({ mutateAsync, isPending: false }),
}));

const overview = (over: Partial<SessionOverview> = {}) =>
  ({
    session_id: 's',
    status_code: 'DA_CHOT',
    review_form: 'TIEU_CHI',
    lines: ['Hằng đẳng thức'],
    homework_text: 'Bài 1',
    homework_mode: 'GIAO',
    class_comment: 'Cũ',
    content_version: 3,
    ...over,
  }) as SessionOverview;

const onSaveState = vi.fn();
const show = (o: SessionOverview) =>
  render(
    <ToastProvider>
      <ClassCommentCard overview={o} reload={() => undefined} onSaveState={onSaveState} />
    </ToastProvider>,
  );
const box = () => screen.getByLabelText<HTMLTextAreaElement>('Nhận xét chung cả lớp');

describe('R-GV-21: «Nhận xét chung cả lớp» nhập ở bước Nhận xét HS (Chat 02:42 20/12)', () => {
  beforeEach(() => vi.useFakeTimers());
  afterEach(() => {
    vi.useRealTimers();
    vi.clearAllMocks();
  });

  it('hiện chữ đang lưu; sửa thì tự lưu, gửi kèm nguyên nội dung và BTVN đang có, đúng phiên bản', async () => {
    show(overview());
    expect(box().value).toBe('Cũ');
    fireEvent.change(box(), { target: { value: 'Lớp làm bài tốt' } });
    expect(onSaveState).toHaveBeenLastCalledWith(expect.objectContaining({ unsaved: true }));
    await vi.runAllTimersAsync();
    expect(mutateAsync).toHaveBeenCalledTimes(1);
    expect(mutateAsync).toHaveBeenCalledWith({
      lines: ['Hằng đẳng thức'],
      homework: 'Bài 1',
      homeworkMode: 'GIAO',
      version: 3,
      classComment: 'Lớp làm bài tốt',
    });
  });

  it('chưa có dòng nội dung thì không gửi, nói rõ chưa lưu được', async () => {
    show(overview({ lines: [] }));
    fireEvent.change(box(), { target: { value: 'Tốt' } });
    await vi.runAllTimersAsync();
    expect(mutateAsync).not.toHaveBeenCalled();
    expect(screen.getByRole('alert').textContent).toContain('Chưa lưu được nhận xét chung');
  });

  it('buổi đã Hoàn thành thì chỉ xem', () => {
    show(overview({ status_code: 'DONE' }));
    expect(box().disabled).toBe(true);
  });
});
