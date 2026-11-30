import { describe, expect, it } from 'vitest';
import { sessionLabel } from './studentProfileLogic';

describe('hồ sơ học sinh', () => {
  it('sessionLabel: Buổi n · dd/mm', () => {
    expect(sessionLabel({ session_no: 5, session_date: '2026-10-24' })).toBe('Buổi 5 · 24/10');
    expect(sessionLabel({ session_no: null, session_date: '2026-10-24' })).toBe('Buổi · 24/10');
  });
});
