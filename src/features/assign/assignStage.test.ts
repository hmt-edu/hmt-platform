import { describe, expect, it } from 'vitest';
import {
  assignStageOptions,
  assignSubstageOptions,
  assignSummary,
  needsIrreversibleConfirm,
  skippedListTruncated,
  skippedReasonLines,
  substageRequired,
} from './assignStage';

// Danh mục giả (mã và tên minh hoạ), cùng hình với useLeadCatalogs.
const stages: Record<string, string[]> = {
  OPP_STAGE: ['L1', 'L4', 'L5', 'L6', 'L7', 'L8'],
  LEAD_STAGE: ['C1', 'C2', 'C4'],
};
const children: Record<string, string[]> = {
  L5: ['L5A', 'L5B'],
  L6: ['L6A', 'L6B', 'L6C'],
  L7: ['L7A', 'L7M'],
  L8: ['L8A'],
  C2: ['C2A', 'C2B'],
  C4: ['C4C', 'C4D'],
};
const catalogs = {
  options: (catalog: string) =>
    (stages[catalog] ?? []).map((c) => ({ value: c, label: `Tên ${c}` })),
  childrenOf: (_c: string, _p: string, parent: string | null | undefined) =>
    (children[parent ?? ''] ?? []).map((c) => ({ value: c, label: `Tên ${c}` })),
};
const values = (o: { value: string }[]) => o.map((x) => x.value);

describe('hộp Giao kèm Stage (việc 7.3)', () => {
  it('R-CRM-13: cơ hội không mời chọn L6 (hệ thống chuyển); lead đủ giai đoạn', () => {
    expect(values(assignStageOptions('OPPORTUNITY', catalogs))).toEqual([
      'L1',
      'L4',
      'L5',
      'L7',
      'L8',
    ]);
    expect(values(assignStageOptions('LEAD', catalogs))).toEqual(['C1', 'C2', 'C4']);
    expect(assignStageOptions('LEAD', catalogs)[0]?.label).toBe('C1 Tên C1');
  });

  it('R-CRM-15, 16: sang L5, L8 không chọn nhóm con; L7 chọn được', () => {
    expect(assignSubstageOptions('OPPORTUNITY', catalogs, 'L5')).toEqual([]);
    expect(assignSubstageOptions('OPPORTUNITY', catalogs, 'L8')).toEqual([]);
    expect(values(assignSubstageOptions('OPPORTUNITY', catalogs, 'L7'))).toEqual(['L7A', 'L7M']);
    expect(assignSubstageOptions('OPPORTUNITY', catalogs, '')).toEqual([]);
  });

  it('R-CRM-09, 41: lead bỏ C4D, giai đoạn có nhóm con thì bắt chọn; cơ hội không bắt', () => {
    expect(values(assignSubstageOptions('LEAD', catalogs, 'C4'))).toEqual(['C4C']);
    expect(substageRequired('LEAD', assignSubstageOptions('LEAD', catalogs, 'C2'))).toBe(true);
    expect(substageRequired('LEAD', assignSubstageOptions('LEAD', catalogs, 'C1'))).toBe(false);
    expect(
      substageRequired('OPPORTUNITY', assignSubstageOptions('OPPORTUNITY', catalogs, 'L7')),
    ).toBe(false);
  });

  it('R-CRM-16: chỉ cơ hội sang L8 phải xác nhận không hoàn tác', () => {
    expect(needsIrreversibleConfirm('OPPORTUNITY', 'L8')).toBe(true);
    expect(needsIrreversibleConfirm('OPPORTUNITY', 'L7')).toBe(false);
    expect(needsIrreversibleConfirm('LEAD', 'L8')).toBe(false);
  });

  it('báo số đã giao, số bỏ qua', () => {
    expect(assignSummary('cơ hội', 'A', { assigned: 2, skipped: [] })).toBe(
      'Đã giao 2 cơ hội cho A.',
    );
    expect(
      assignSummary('cơ hội', 'A', { assigned: 1, skipped: [{ code: 'CO1', reason: 'Lý do.' }] }),
    ).toBe('Đã giao 1 cơ hội cho A, bỏ qua 1');
  });

  it('gom bản ghi bỏ qua theo lý do, đủ mọi bản ghi, lý do nhiều nhất trước', () => {
    const result = {
      assigned: 0,
      skipped: [
        { code: 'CO1', reason: 'Lý do B.' },
        { code: 'CO2', reason: 'Lý do A.' },
        { code: null, reason: 'Lý do A.' },
        { code: 'CO4', reason: 'Lý do A.' },
        { code: 'CO5', reason: 'Lý do C.' },
      ],
    };
    expect(skippedReasonLines(result)).toEqual([
      'Lý do A (3): CO2, không xem được mã, CO4',
      'Lý do B (1): CO1',
      'Lý do C (1): CO5',
    ]);
    expect(skippedListTruncated(result)).toBe(false);
  });

  it('quá 10 mã trong một lý do: hiện 10 mã đầu, còn lại «và k mã khác», mời xuất danh sách', () => {
    const skipped = (n: number) =>
      Array.from({ length: n }, (_, i) => ({ code: `CO${i + 1}`, reason: 'Lý do.' }));
    expect(skippedListTruncated({ assigned: 0, skipped: skipped(10) })).toBe(false);
    const twelve = { assigned: 0, skipped: skipped(12) };
    expect(skippedListTruncated(twelve)).toBe(true);
    expect(skippedReasonLines(twelve)).toEqual([
      'Lý do (12): CO1, CO2, CO3, CO4, CO5, CO6, CO7, CO8, CO9, CO10 và 2 mã khác',
    ]);
  });
});
