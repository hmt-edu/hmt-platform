// Hộp Lọc nâng cao: ô chữ có khuôn riêng (năm sinh) gõ sai thì báo ngay ở ô và chưa áp dụng (Ra soát V1, 19/12).
import { fireEvent, render, screen } from '@testing-library/react';
import { describe, expect, it, vi } from 'vitest';
import type { AccessView } from '../nav/access';
import { buildOppConfig } from '../pages/co-hoi/oppConfig';
import type { LeadCatalogs } from '../pages/lead/useCatalogs';
import { AdvancedDialog } from './Panels';
import { defaultColumnKeys } from './state';

const config = buildOppConfig(
  {
    name: (_: string, code: string) => code,
    options: () => [{ value: 'DUNG', label: 'Đang dùng' }],
    filterOptions: () => [{ value: 'CU', label: 'Nạp dữ liệu cũ (ngừng)' }],
    campaigns: [],
  } as unknown as LeadCatalogs,
  { seesAllBranches: false, teachingBranches: [] } as unknown as AccessView,
);

function open(value: string) {
  const onApply = vi.fn();
  render(
    <AdvancedDialog
      open
      onOpenChange={() => undefined}
      config={config}
      conditions={[{ id: 'a', field: 'birth_year_from', op: 'eq', value }]}
      onApply={onApply}
    />,
  );
  return onApply;
}

describe('Lọc nâng cao: kiểm giá trị trước khi áp dụng', () => {
  it('năm sinh không phải số: báo lỗi, không áp dụng; sửa đúng thì áp dụng', () => {
    const onApply = open('abc');
    expect(screen.queryByRole('alert')).toBeNull();
    fireEvent.click(screen.getByRole('button', { name: 'Áp dụng' }));
    expect(onApply).not.toHaveBeenCalled();
    expect(screen.getByRole('alert').textContent).toContain('bốn chữ số');
    fireEvent.change(screen.getByRole('textbox', { name: 'Giá trị, điều kiện 1' }), {
      target: { value: '2012' },
    });
    expect(screen.queryByRole('alert')).toBeNull();
    fireEvent.click(screen.getByRole('button', { name: 'Áp dụng' }));
    expect(onApply).toHaveBeenCalledOnce();
  });

  it('ô để trống vẫn áp dụng được (điều kiện trống không lọc gì)', () => {
    const onApply = open('');
    fireEvent.click(screen.getByRole('button', { name: 'Áp dụng' }));
    expect(onApply).toHaveBeenCalledOnce();
  });
});

describe('Cấu hình Cơ hội (V1)', () => {
  it('lý do bỏ qua test lọc được cả mục đã Ngừng', () => {
    const field = config.filterFields.find((f) => f.key === 'skip_reason');
    expect(field?.options?.map((o) => o.value)).toEqual(['CU']);
  });
  it('nhãn Campaign giống nhau ở lọc và Group By', () => {
    expect(config.filterFields.find((f) => f.key === 'campaign')?.label).toBe('Campaign');
    expect(config.groupFields.find((f) => f.key === 'campaign')?.label).toBe('Campaign');
  });
  it('hai cột mốc mới có ở nút «Cột», mặc định ẩn', () => {
    const keys = config.columns.map((c) => c.key);
    expect(keys).toEqual(expect.arrayContaining(['stage_changed', 'last_activity']));
    expect(defaultColumnKeys(config)).not.toContain('stage_changed');
    expect(defaultColumnKeys(config)).not.toContain('last_activity');
  });
});
