// @vitest-environment jsdom
import { cleanup, fireEvent, render, screen } from '@testing-library/react';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { accountingActionColumn, type QueueAction } from './accountingQueueColumn';
import type { ReceiptRow } from './receiptTypes';

afterEach(cleanup);

const row = (bank_matched: boolean) => ({ id: 'r1', code: 'PT-X-1', bank_matched }) as ReceiptRow;

describe('TC-04 cột «Xử lý»', () => {
  it('Đã khớp sao kê: bấm Duyệt gọi hộp duyệt, không mở bản ghi', () => {
    const onAction = vi.fn<(a: QueueAction) => void>();
    const onRow = vi.fn();
    render(<div onClick={onRow}>{accountingActionColumn(onAction).render(row(true))}</div>);
    fireEvent.click(screen.getByRole('button', { name: 'Duyệt phiếu thu PT-X-1' }));
    expect(onAction).toHaveBeenCalledWith({ kind: 'approve', row: row(true) });
    expect(onRow).not.toHaveBeenCalled();
  });

  it('Chưa khớp sao kê: nút Duyệt bị khoá, Từ chối vẫn bấm được', () => {
    const onAction = vi.fn<(a: QueueAction) => void>();
    render(<>{accountingActionColumn(onAction).render(row(false))}</>);
    const approve = screen.getByRole('button', { name: 'Duyệt phiếu thu PT-X-1' });
    expect((approve as HTMLButtonElement).disabled).toBe(true);
    fireEvent.click(screen.getByRole('button', { name: 'Từ chối phiếu thu PT-X-1' }));
    expect(onAction).toHaveBeenCalledWith({ kind: 'reject', row: row(false) });
  });
});
