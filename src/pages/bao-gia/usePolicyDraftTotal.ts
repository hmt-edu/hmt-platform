// Tổng ưu đãi trong hộp «Chọn chính sách ưu đãi» khi đang tích (Soi UX Bán hàng BH-L3, dòng 4: tích 4 chính sách mà chân
// hộp vẫn «0%», phải Áp dụng mới biết vượt trần). Gửi riêng dòng đang mở, kèm các chính sách đang tích, cho cùng hàm xem thử
// với lưới (app.preview_quotation_lines): tổng % và cờ vượt trần do máy chủ tính, trình duyệt không cộng số.
import { useEffect, useState } from 'react';
import { errorOf, rpc, useDb } from '../../lib/db';
import type { EditRow } from './quoteEdit';
import { previewCandidates } from './quotePreview';
import type { PolicyChoice } from './QuotePolicyDialog';

const DEBOUNCE_MS = 300; // allow-number: chờ người dùng ngừng tích, gõ rồi mới gọi máy chủ

type PreviewLine = { total_discount_percent: number; over_cap: boolean };

export type DraftTotal =
  /** Dòng chưa đủ em, gói, hình thức, số lượng: chưa tính được. */
  | { status: 'none' }
  | { status: 'pending' }
  | { status: 'ok'; percent: number; overCap: boolean }
  | { status: 'error'; message: string };

/** Dòng đang mở với các chính sách đang tích (giữ tên, trường khác của chính sách đã có trên dòng). */
export function draftRow(row: EditRow, choices: PolicyChoice[]): EditRow {
  return {
    ...row,
    discounts: choices.map(({ policyId, value }) => {
      const had = row.discounts.find((d) => d.policyId === policyId);
      return had ? { ...had, value } : { policyId, name: '', value };
    }),
  };
}

export function usePolicyDraftTotal(
  opportunityId: string,
  row: EditRow | undefined,
  choices: PolicyChoice[],
): DraftTotal {
  const supabase = useDb();
  const line = row ? (previewCandidates([draftRow(row, choices)])[0]?.line ?? null) : null;
  const key = JSON.stringify(line);
  const [result, setResult] = useState<{ key: string; total: DraftTotal } | null>(null);

  useEffect(() => {
    if (line === null) return;
    let live = true;
    const timer = window.setTimeout(() => {
      rpc<{ lines: PreviewLine[] }>(supabase, 'preview_quotation_lines', {
        p_opportunity_id: opportunityId,
        p_lines: [line],
      }).then(
        (res) => {
          const l = res.lines[0];
          if (live)
            setResult({
              key,
              total: l
                ? { status: 'ok', percent: l.total_discount_percent, overCap: l.over_cap }
                : { status: 'none' },
            });
        },
        (e: unknown) => {
          if (live) setResult({ key, total: { status: 'error', message: errorOf(e).message } });
        },
      );
    }, DEBOUNCE_MS);
    return () => {
      live = false;
      window.clearTimeout(timer);
    };
    // `line` đổi theo `key`; chỉ gọi lại khi việc cần tính đổi.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [key, opportunityId, supabase]);

  if (line === null) return { status: 'none' };
  return result?.key === key ? result.total : { status: 'pending' };
}
