// Khối «Buổi Kiểm tra (nếu có)» ở màn Nội dung buổi (artifact S06, Chat 19:22 14/12): giáo viên tự tích «Đây là buổi Kiểm tra»
// (thay R-V2-20, mig 874). Hàm DB set_session_exam_flag làm mọi luật (chặn khi đã có điểm, buổi Done…); màn chỉ gọi và hiện lỗi.
import { useQueryClient } from '@tanstack/react-query';
import { useState } from 'react';
import { errorOf, rpc, useDb } from '../../lib/db';
import { cn } from '../../ui/cn';
import { Checkbox } from '../../ui/Field';
import { TINTED_PANEL } from './panelClass';
import { SessionBlock } from './SessionBlock';
import { useToast } from '../../ui/toastContext';
import { refreshSession } from './sessionCache';
import type { SessionOverview } from './sessionContent';

/** Loại buổi giáo viên được đánh dấu: buổi chính, củng cố (chưa đánh dấu) và Kiểm tra. Loại khác do vận hành đặt nên không hiện. */
const FLAGGABLE = ['CHINH', 'CUNG_CO', 'KIEM_TRA'];

export function ExamFlagCard({
  overview,
  editable,
}: {
  overview: SessionOverview;
  editable: boolean;
}) {
  const supabase = useDb();
  const client = useQueryClient();
  const toast = useToast();
  const [busy, setBusy] = useState(false);
  if (!FLAGGABLE.includes(overview.type_code)) return null;
  const checked = overview.type_code === 'KIEM_TRA';

  async function toggle(next: boolean) {
    setBusy(true);
    try {
      await rpc(supabase, 'set_session_exam_flag', {
        p_session_id: overview.session_id,
        p_is_exam: next,
      });
      await refreshSession(client, overview.session_id);
    } catch (error) {
      toast({ tone: 'danger', title: errorOf(error).message });
    } finally {
      setBusy(false);
    }
  }

  return (
    <SessionBlock
      id="gv06-exam-flag"
      icon="examFlag"
      tone="success"
      title="Buổi Kiểm tra (nếu có)"
      hint={
        <span className="text-caption text-fg-muted">
          Chỉ cần tích chọn. Phạm vi và điểm tối đa do vận hành nhập; điểm nhập ở bước Chấm điểm.
        </span>
      }
      className={cn(TINTED_PANEL, 'border-success-subtle bg-success-subtle/40')}
    >
      <Checkbox
        label="Đây là buổi Kiểm tra"
        checked={checked}
        disabled={!editable || busy}
        onChange={(event) => void toggle(event.target.checked)}
      />
    </SessionBlock>
  );
}
