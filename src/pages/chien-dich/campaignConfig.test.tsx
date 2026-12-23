// Soi UX 2 (khung SOI2_TS08_danh_sach): danh sách Chiến dịch trên khuôn danh sách chung.
import { render } from '@testing-library/react';
import { MemoryRouter } from 'react-router';
import { describe, expect, it, vi } from 'vitest';
import { visibleColumnKeys } from '../../list/state';
import { buildCampaignConfig, EMPTY_CAMPAIGN_STATE } from './campaignConfig';
import type { CampaignRow } from './campaignLogic';

const row: CampaignRow = {
  id: 'c1',
  name: 'Chiến dịch giả',
  starts_on: '2026-12-01',
  ends_on: '2026-12-31',
  is_active: true,
  lead_count: 64,
  opportunity_count: 22,
  enrolled_count: 9,
  created_by_name: 'Người giả',
  can_toggle: true,
};

function cell(key: string, r: CampaignRow, onEdit = vi.fn()) {
  const config = buildCampaignConfig({ today: '2026-12-23', onEdit, rowAction: () => null });
  const column = config.columns.find((c) => c.key === key);
  return render(<MemoryRouter>{column?.render(r)}</MemoryRouter>).container;
}

describe('danh sách Chiến dịch (khung SOI2_TS08)', () => {
  it('cột hiện mặc định theo khung (bỏ Source, Medium, Cơ sở áp dụng theo Chat 15:12)', () => {
    const config = buildCampaignConfig({
      today: '2026-12-23',
      onEdit: vi.fn(),
      rowAction: () => null,
    });
    const shown = config.columns.filter((c) => c.defaultVisible !== false).map((c) => c.label);
    expect(shown).toEqual([
      'Tên',
      'Lead gắn',
      'Cơ hội',
      'Đăng ký học',
      'Tỉ lệ chuyển đổi',
      'Ngày chạy',
      'Tình trạng',
      // Cột thao tác có nhãn để bật, tắt được ở nút Cột (không khoá nữa).
      'Thao tác',
    ]);
  });
  it('Lead gắn mở Lead lọc theo Campaign; 0 lead thì không có liên kết', () => {
    expect(cell('leads', row).querySelector('a')?.getAttribute('href')).toBe(
      '/crm/lead?campaign=c1',
    );
    expect(cell('leads', { ...row, lead_count: 0 }).querySelector('a')).toBeNull();
  });
  it('tên bấm được để Sửa khi được phép; không được thì chỉ là chữ', () => {
    const onEdit = vi.fn();
    cell('name', row, onEdit).querySelector('button')?.click();
    expect(onEdit).toHaveBeenCalledWith(row);
    expect(cell('name', { ...row, can_toggle: false }).querySelector('button')).toBeNull();
  });
  it('tình trạng theo ngày; tỉ lệ chuyển đổi', () => {
    expect(cell('status', row).textContent).toBe('Đang chạy');
    expect(cell('status', { ...row, is_active: false }).textContent).toBe('Ngừng');
    expect(cell('rate', row).textContent).toBe('14%');
  });
});

describe('thứ tự cột Chiến dịch', () => {
  it('Tình trạng và Thao tác đứng cuối, không bị dồn lên sau Tên', () => {
    const config = buildCampaignConfig({
      today: '2026-12-23',
      onEdit: vi.fn(),
      rowAction: () => null,
    });
    const keys = visibleColumnKeys(config, EMPTY_CAMPAIGN_STATE);
    expect(keys[0]).toBe('name');
    expect(keys.slice(-2)).toEqual(['status', 'actions']);
  });
});
