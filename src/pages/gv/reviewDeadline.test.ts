import { expect, it } from 'vitest';
import { deadlineText } from './review';

it('nhãn Hạn ghi ngày dd/mm, giờ Việt Nam', () => {
  expect(deadlineText(new Date('2026-12-09T20:30:00Z'))).toBe('03:30 10/12');
});
