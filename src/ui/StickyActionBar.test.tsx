// Chân S07 tràn hai dòng ở 1440px sau thang chữ cổng GV (#1393) cộng «↺ Làm lại» (#1406): e2e gv-cham-btvn:313 «đáy» 52px.
// GvStepFooter giữ chân một dòng trên laptop bằng lớp thêm của StickyActionBar.
import { render, screen } from '@testing-library/react';
import { describe, expect, it } from 'vitest';
import { StickyActionBar } from './StickyActionBar';

describe('StickyActionBar', () => {
  it('nhận lớp thêm (chân một dòng trên laptop)', () => {
    render(
      <StickyActionBar className="xl:flex-nowrap">
        <button type="button">Đánh dấu đã xong</button>
      </StickyActionBar>,
    );
    const bar = screen.getByRole('button').parentElement!;
    expect(bar.className).toContain('xl:flex-nowrap');
    expect(bar.className).toContain('flex-wrap');
  });
});
