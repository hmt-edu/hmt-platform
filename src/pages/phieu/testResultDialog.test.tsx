// Hộp Nhập kết quả (anh Trường 01/12): chỉ «Điểm» bắt buộc, «Nhận xét» để trống vẫn lưu được.
import { cleanup, fireEvent, render, screen } from '@testing-library/react';
import { afterEach, expect, it, vi } from 'vitest';
import type { LeadCatalogs } from '../lead/useCatalogs';
import { ResultDialog } from './TestDialogs';
import type { TestRecord } from './testTypes';

afterEach(cleanup);

const record = {
  code: 'PKT000001',
  student_name: 'Học sinh thử',
  score: null,
  result_note: null,
  suggested_level_code: null,
  suggested_framework_code: null,
  grader_id: null,
  grader_name: null,
} as unknown as TestRecord;

const catalogs = {
  name: () => undefined,
  options: () => [],
  filterOptions: () => [],
  optionsFor: () => [],
} as unknown as LeadCatalogs;

it('chỉ cần điểm là bấm được «Lưu kết quả», nhận xét để trống', () => {
  const onSubmit = vi.fn(() => Promise.resolve());
  render(
    <ResultDialog
      open
      onOpenChange={() => undefined}
      record={record}
      catalogs={catalogs}
      graders={[]}
      onSubmit={onSubmit}
    />,
  );
  const save = screen.getByRole<HTMLButtonElement>('button', { name: 'Lưu kết quả' });
  expect(save.disabled).toBe(true);
  fireEvent.change(screen.getByLabelText(/^Điểm/), { target: { value: '7,5' } });
  expect(save.disabled).toBe(false);
  expect(screen.getByLabelText<HTMLTextAreaElement>(/^Nhận xét/).required).toBe(false);
  fireEvent.click(save);
  expect(onSubmit).toHaveBeenCalledWith({
    score: 7.5,
    note: '',
    levelCode: null,
    frameworkCode: null,
    graderId: null,
  });
});
