import { describe, expect, it } from 'vitest';
import { defaultColumnKeys } from '../../list/state';
import type { AccessView } from '../../nav/access';
import { buildRequestConfig } from './requestConfig';

// Lỗi e2e #1720: khuôn K03 mặc định chỉ hiện vài cột, mất «Tình trạng» và «Xử lý» (nút Duyệt, Từ chối, dòng «chỉ Trưởng cơ sở duyệt»).
describe('YC-01 cột mặc định', () => {
  it('hiện đủ Tình trạng và Xử lý như bảng cũ', () => {
    const access = { seesAllBranches: false, teachingBranches: [] } as unknown as AccessView;
    const keys = defaultColumnKeys(buildRequestConfig(access, () => null));
    expect(keys).toContain('status');
    expect(keys).toContain('actions');
  });
});
