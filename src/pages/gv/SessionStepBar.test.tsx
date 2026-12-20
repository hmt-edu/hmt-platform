import { fireEvent, render, screen } from '@testing-library/react';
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

  it('gạch cam chỉ nằm trong ô của bước đang mở, không gồm đường nối; chữ bước đó màu cam (6.10)', () => {
    const { container } = render(<SessionStepBar current={2} />);
    const lines = container.querySelectorAll('[data-step-underline]');
    expect(lines).toHaveLength(1);
    const box = lines[0]?.parentElement;
    expect(box?.textContent).toContain('Nội dung buổi');
    const item = screen.getAllByRole('listitem')[2];
    expect(box).not.toBe(item);
    expect(item?.className).toContain('text-action');
    expect(item?.className).not.toContain('border-action');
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
  it('bước từ «Nội dung buổi» trở đi không còn là liên kết, rê chuột hiện lý do; Chấm BTVN cũ vẫn mở (anh Trường 00:17 16/12)', () => {
    render(
      <MemoryRouter>
        <SessionStepBar sessionId="s" current={1} lock={{ from: 2, reason: 'Hãy điểm danh đủ' }} />
      </MemoryRouter>,
    );
    const links = screen.getAllByRole('link').map((a) => a.getAttribute('href'));
    expect(links).toEqual(['/gv/buoi/s', '/gv/buoi/s/cham-btvn']);
    expect(screen.getByText('Nội dung buổi').closest('button')?.getAttribute('title')).toBe(
      'Còn thiếu: Điểm danh (Hãy điểm danh đủ)',
    );
  });
  it('bấm bước bị chặn thì hộp báo nêu thiếu gì, có «Mở bước …» và «Sang Chấm BTVN cũ»', async () => {
    render(
      <MemoryRouter>
        <SessionStepBar
          sessionId="s"
          current={1}
          lock={{ from: 2, reason: '2 em chưa điểm danh' }}
        />
      </MemoryRouter>,
    );
    fireEvent.click(screen.getByText('Gửi phụ huynh'));
    expect(await screen.findByText('Chưa mở được bước Gửi phụ huynh')).toBeTruthy();
    expect(screen.getByRole('link', { name: 'Sang Chấm BTVN cũ' }).getAttribute('href')).toBe(
      '/gv/buoi/s/cham-btvn',
    );
    expect(screen.getByRole('link', { name: 'Mở bước Điểm danh' }).getAttribute('href')).toBe(
      '/gv/buoi/s/diem-danh',
    );
  });
  it('đi vòng: đang ở Chấm BTVN cũ, bấm lùi vào Nhận xét HS khi còn thiếu bước trước thì vẫn bị chặn (Ra soát 16:56)', async () => {
    render(
      <MemoryRouter>
        <SessionStepBar
          sessionId="s"
          current={4}
          lock={{ from: 2, reason: '2 em chưa điểm danh' }}
        />
      </MemoryRouter>,
    );
    fireEvent.click(screen.getByText('Nhận xét HS'));
    expect(await screen.findByText('Chưa mở được bước Nhận xét HS')).toBeTruthy();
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
