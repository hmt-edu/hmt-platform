import { cleanup, render, screen, within } from '@testing-library/react';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { Chatter } from './Chatter';

afterEach(cleanup);

describe('Chatter: dòng thời gian mặc định tab «Ghi chú» (F-26-02)', () => {
  it('mở bản ghi thì «Ghi chú» đang chọn, «Tất cả» chưa chọn', () => {
    render(
      <Chatter
        status="ready"
        entries={[]}
        onSend={vi.fn()}
        searchPeople={vi.fn().mockResolvedValue([])}
      />,
    );
    expect(screen.getByRole('button', { name: 'Ghi chú' }).getAttribute('aria-pressed')).toBe(
      'true',
    );
    expect(screen.getByRole('button', { name: 'Tất cả' }).getAttribute('aria-pressed')).toBe(
      'false',
    );
  });
  it('hồ sơ có ghi nhận liên hệ (phụ huynh, học sinh) mở ở «Tất cả» (D-30-07, khung a8d7)', () => {
    const view = render(
      <Chatter
        contacts
        status="ready"
        entries={[]}
        onSend={vi.fn()}
        searchPeople={vi.fn().mockResolvedValue([])}
      />,
    );
    expect(
      within(view.container).getByRole('button', { name: 'Tất cả' }).getAttribute('aria-pressed'),
    ).toBe('true');
  });
});
