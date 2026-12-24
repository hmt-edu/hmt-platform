import { render, screen } from '@testing-library/react';
import { describe, expect, it } from 'vitest';
import { defaultColumnKeys } from '../../list/state';
import type { AccessView } from '../../nav/access';
import { buildRequestConfig } from './requestConfig';
import type { RequestRow } from './requestLogic';

// Lỗi e2e #1720: khuôn K03 mặc định chỉ hiện vài cột, mất «Tình trạng» và «Xử lý» (nút Duyệt, Từ chối, dòng «chỉ Trưởng cơ sở duyệt»).
describe('YC-01 cột mặc định', () => {
  it('hiện đủ Tình trạng và Xử lý như bảng cũ', () => {
    const access = { seesAllBranches: false, teachingBranches: [] } as unknown as AccessView;
    const keys = defaultColumnKeys(buildRequestConfig(access, () => null));
    expect(keys).toContain('status');
    expect(keys).toContain('actions');
  });
});

// Soi UX Đào tạo 165 (tester 24/12): «Ngày đề nghị» có thứ như cột Ngày giờ.
describe('YC-01 Ngày đề nghị', () => {
  it('hiện thứ kèm ngày', () => {
    const access = { seesAllBranches: false, teachingBranches: [] } as unknown as AccessView;
    const col = buildRequestConfig(access, () => null).columns.find((c) => c.key === 'created');
    const row = { created_at: '2026-12-22T03:00:00Z' } as unknown as RequestRow;
    render(<>{col?.render(row)}</>);
    expect(screen.getByText(/^T3 22\/12\/2026$/)).toBeTruthy();
  });
});
