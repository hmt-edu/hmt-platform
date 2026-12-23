// Artifact S09 (Chat 12:18 15/12): chân màn Chấm BTVN ghi «Đã lưu tự động ✓», giờ lưu ở chữ rê chuột; màn khác giữ «Đã lưu hh:mm».
import { render, screen } from '@testing-library/react';
import { describe, expect, it } from 'vitest';
import { AutoSaveStatusView } from './AutoSaveStatusView';

const saved = { state: 'saved', at: new Date('2026-12-15T05:30:00Z') } as const;

describe('AutoSaveStatusView', () => {
  it('kiểu S09: luôn ghi «Đã lưu tự động», giờ lưu ở chữ rê chuột', () => {
    render(<AutoSaveStatusView status={saved} onRetry={() => undefined} autoLabel />);
    expect(screen.getByText('Đã lưu tự động')).toBeTruthy();
    expect(screen.getByTitle('Đã lưu 12:30')).toBeTruthy();
  });

  it('kiểu S09 khi đang lưu vẫn ghi «Đang lưu…»', () => {
    render(<AutoSaveStatusView status={{ state: 'saving' }} onRetry={() => undefined} autoLabel />);
    expect(screen.getByText('Đang lưu…')).toBeTruthy();
    expect(screen.queryByText('Đã lưu tự động')).toBeNull();
  });

  it('còn ô sai chưa lưu thì không ghi «Đã lưu tự động»', () => {
    render(
      <AutoSaveStatusView
        status={saved}
        onRetry={() => undefined}
        autoLabel
        unsavedNote="Còn 1 ô chưa lưu"
      />,
    );
    expect(screen.getByText('Còn 1 ô chưa lưu')).toBeTruthy();
    expect(screen.queryByText('Đã lưu tự động')).toBeNull();
  });

  it('màn khác giữ «Đã lưu hh:mm»', () => {
    render(<AutoSaveStatusView status={saved} onRetry={() => undefined} />);
    expect(screen.getByText('Đã lưu 12:30')).toBeTruthy();
  });
});
