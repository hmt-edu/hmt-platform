import { fireEvent, render, screen } from '@testing-library/react';
import { useState } from 'react';
import { describe, expect, it } from 'vitest';
import { ColumnsPanel } from './Panels';
import type { ListConfig, ListState } from './types';

type Row = { id: string };
const config = {
  columns: ['a', 'b', 'c', 'd', 'e'].map((key) => ({
    key,
    label: `Cột ${key}`,
    cell: () => key,
  })),
} as unknown as ListConfig<Row>;

const seen: { columns: string[] } = { columns: [] };

function Host() {
  const [state, setState] = useState<ListState>({
    columns: ['a', 'b', 'c'],
  } as unknown as ListState);
  return (
    <ColumnsPanel
      config={config}
      state={state}
      onChange={(next) => {
        seen.columns = next.columns;
        setState(next);
      }}
    />
  );
}

const labels = () => screen.getAllByRole('checkbox').map((c) => c.closest('label')?.textContent);

describe('Bảng «Cột»: tick không làm mục nhảy chỗ (Tester 24/12)', () => {
  it('hiện cột đang ẩn rồi ẩn cột đang hiện: thứ tự mục đứng yên, cột hiện đúng', () => {
    render(<Host />);
    const before = labels();
    fireEvent.click(screen.getByRole('checkbox', { name: 'Cột e' }));
    expect(labels()).toEqual(before);
    fireEvent.click(screen.getByRole('checkbox', { name: 'Cột b' }));
    expect(labels()).toEqual(before);
    expect(seen.columns).toEqual(['a', 'c', 'e']);
  });
});
