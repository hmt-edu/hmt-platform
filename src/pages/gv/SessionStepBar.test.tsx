import { render, screen } from '@testing-library/react';
import { MemoryRouter } from 'react-router';
import { describe, expect, it, vi } from 'vitest';
import { SessionStepBar } from './SessionStepBar';
import { doneStepNumbers } from './sessionSteps';

vi.mock('./useSessionContent', () => ({ useSessionOverview: () => ({ data: undefined }) }));

describe('Thanh sáu bước của buổi (canvas S03, S05; bước 6 «Gửi phụ huynh» artifact 15/12)', () => {
  it('hiện đủ sáu bước, đánh dấu bước hiện tại', () => {
    render(<SessionStepBar current={2} />);
    const items = screen.getAllByRole('listitem');
    expect(items).toHaveLength(6);
    expect(items[2]?.getAttribute('aria-current')).toBe('step');
    expect(items[1]?.getAttribute('aria-current')).toBeNull();
    expect(screen.getByText('Chấm BTVN cũ')).toBeTruthy();
    expect(items[5]?.textContent).toContain('Gửi phụ huynh');
  });

  it('bước 6 dẫn sang màn Gửi phụ huynh của buổi', () => {
    render(
      <MemoryRouter>
        <SessionStepBar sessionId="s" current={4} />
      </MemoryRouter>,
    );
    expect(screen.getByRole('link', { name: /Gửi phụ huynh/ }).getAttribute('href')).toBe(
      '/gv/buoi/s/gui-phu-huynh',
    );
  });

  it('bước đã xong có chữ «xong» cho người đọc màn hình', () => {
    render(<SessionStepBar current={2} done={[1]} />);
    // «Buổi dạy» cũng tính là xong khi đã sang bước sau (RS-511 L12).
    expect(screen.getAllByText('(xong)')).toHaveLength(2);
  });
});

describe('V3: bước xong lấy từ một nguồn', () => {
  it('doneStepNumbers: bước Xong của buổi đã làm đủ đều được tick', () => {
    const steps = [
      { key: 'attendance', title: '', state: 'DONE', detail: '' },
      { key: 'content', title: '', state: 'DONE', detail: '' },
      { key: 'grading', title: '', state: 'DOING', detail: '' },
      { key: 'homework', title: '', state: 'SKIP', detail: '' },
    ] as const;
    expect(doneStepNumbers([...steps])).toEqual([1, 2]);
  });
});

describe('S05: chưa điểm danh đủ thì khoá các bước sau (artifact, Ra soát 03:48 15/12)', () => {
  it('bước từ «Nội dung buổi» trở đi không còn là liên kết, rê chuột hiện lý do', () => {
    render(
      <MemoryRouter>
        <SessionStepBar sessionId="s" current={1} lock={{ from: 2, reason: 'Hãy điểm danh đủ' }} />
      </MemoryRouter>,
    );
    const links = screen.getAllByRole('link').map((a) => a.getAttribute('href'));
    expect(links).toEqual(['/gv/buoi/s']);
    expect(
      screen.getByText('Nội dung buổi').closest('[aria-disabled="true"]')?.getAttribute('title'),
    ).toBe('Hãy điểm danh đủ');
  });
  it('không khoá thì mọi bước khác bước đang mở đều là liên kết', () => {
    render(
      <MemoryRouter>
        <SessionStepBar sessionId="s" current={1} />
      </MemoryRouter>,
    );
    expect(screen.getAllByRole('link')).toHaveLength(5);
  });
});
