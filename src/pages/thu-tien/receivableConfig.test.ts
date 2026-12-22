// TC-13 Công nợ (KT-02 soi UX 22/12): mở màn phải thấy ngay cột Còn nợ và Tình trạng, không phải bật ở «Cột».
import { describe, expect, it } from 'vitest';
import { defaultColumnKeys } from '../../list/state';
import type { AccessView } from '../../nav/access';
import { buildReceivableConfig } from './treasuryConfig';

describe('TC-13 cột Công nợ mặc định', () => {
  for (const seesAllBranches of [true, false]) {
    it(`hiện Còn nợ và Tình trạng (xem ${seesAllBranches ? 'nhiều cơ sở' : 'một cơ sở'})`, () => {
      const config = buildReceivableConfig({
        seesAllBranches,
        teachingBranches: [],
      } as unknown as AccessView);
      const keys = defaultColumnKeys(config);
      expect(keys).toContain('owed');
      expect(keys).toContain('status');
      expect(keys).toHaveLength(config.columns.length);
    });
  }
});
