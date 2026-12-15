// Hộp «Mô tả tiêu chí nhận xét» (artifact S07, nút chân «Xem mô tả tiêu chí»; thư Chat 02:56 15/12 mục 5).
// Mỗi nhóm một tab; bảng mức 5 → 1 × các tiêu chí của nhóm. Nội dung lấy từ khung rubric của buổi (levels, R-V2-19), không viết cứng.
import { useState } from 'react';
import { Button } from '../../ui/Button';
import { cn } from '../../ui/cn';
import { Dialog, Tabs } from '../../ui/Overlays';
import { GROUP_LABEL, GROUP_ORDER, LEVELS, type ReviewCriterion } from './review';
import { LEVEL_FILL } from './reviewLook';

export function CriteriaDialog({
  criteria,
  open,
  onOpenChange,
}: {
  criteria: ReviewCriterion[];
  open: boolean;
  onOpenChange: (open: boolean) => void;
}) {
  const groups = GROUP_ORDER.map((code) => ({
    code,
    label: GROUP_LABEL[code] ?? code,
    items: criteria.filter((c) => c.group_code === code && c.levels && c.levels.length > 0),
  })).filter((g) => g.items.length > 0);
  const [tab, setTab] = useState(groups[0]?.code ?? '');
  const low = LEVELS[0];
  const high = LEVELS[LEVELS.length - 1];
  return (
    <Dialog
      open={open}
      onOpenChange={onOpenChange}
      wide
      title="Mô tả tiêu chí nhận xét"
      description={`Thang ${low}–${high}, dùng chung cho mọi học sinh. Chọn nhóm để xem mô tả từng mức.`}
      footer={
        <>
          <span className="mr-auto self-center text-caption text-fg-muted">
            Mô tả chỉ để giáo viên tham khảo khi chấm.
          </span>
          <Button variant="primary" onClick={() => onOpenChange(false)}>
            Đóng
          </Button>
        </>
      }
    >
      {groups.length === 0 ? (
        <p className="text-fg-muted">Khung nhận xét của buổi này chưa có mô tả mức.</p>
      ) : (
        <Tabs
          label="Nhóm tiêu chí"
          value={tab}
          onChange={setTab}
          items={groups.map((g) => ({
            value: g.code,
            label: g.label,
            content: <LevelTable items={g.items} />,
          }))}
        />
      )}
    </Dialog>
  );
}

function LevelTable({ items }: { items: ReviewCriterion[] }) {
  return (
    <table className="w-full table-fixed border-collapse text-body">
      <colgroup>
        <col className="w-20" />
      </colgroup>
      <thead>
        <tr className="bg-brand-50">
          <th className="px-3 py-2 text-left text-caption font-semibold text-fg-muted">Mức</th>
          {items.map((c) => (
            <th key={c.criterion_id} className="border-l-2 border-surface px-3 py-2 text-left">
              {c.name}
            </th>
          ))}
        </tr>
      </thead>
      <tbody>
        {[...LEVELS].reverse().map((level, row) => (
          <tr key={level} className={cn(row % 2 === 1 && 'bg-surface-subtle')}>
            <td className="px-3 py-2 align-top">
              <span
                className={cn(
                  'inline-flex size-8 items-center justify-center rounded-control font-bold tabular',
                  LEVEL_FILL[level - 1],
                )}
              >
                {level}
              </span>
            </td>
            {items.map((c) => (
              <td key={c.criterion_id} className="border-l border-border px-3 py-2 align-top">
                {c.levels?.[level - 1] ?? '—'}
              </td>
            ))}
          </tr>
        ))}
      </tbody>
    </table>
  );
}
