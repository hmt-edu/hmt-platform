// Đầu hồ sơ 360° (canvas a8d7): hàng «Làm nhanh» chỉ còn «Báo giá tái tục» ở hồ sơ phụ huynh (anh Trường 30/11 bỏ cả hàng ở hồ sơ học sinh; 05/12 bỏ Gọi, Hẹn, Ghi chú, Tạo ticket vì đã có ở khối «Ghi chú & hoạt động» và tab Ticket), thẻ tóm tắt, cờ cảnh báo. Một lần gọi cho mỗi hồ sơ (app.get_*_summary).
import { useNavigate } from 'react-router';
import { useAccess } from '../../nav/AccessContext';
import { Button } from '../../ui/Button';
import { BlockedButton } from '../../ui/BlockedButton';
import { cn } from '../../ui/cn';
import {
  hasHiddenMoney,
  parentCards,
  parentFlags,
  studentCards,
  studentFlags,
  type FlagTarget,
  type ParentSummary,
  type StudentSummary,
  type SummaryCard,
  type SummaryFlag,
} from './summaryLogic';
import { useRecordSummary } from './useRecordSummary';

type Props = {
  entityType: 'PARENT' | 'STUDENT';
  entityId: string;
  /** Hồ sơ đã gộp chỉ xem: tắt các nút làm nhanh. */
  readOnly: boolean;
  onFlag: (target: Exclude<FlagTarget, 'contacts'>) => void;
  onChatter: (target: 'note' | 'contacts') => void;
};

export function RecordSummary(props: Props) {
  const { entityType, entityId, readOnly } = props;
  const access = useAccess();
  const navigate = useNavigate();
  const query = useRecordSummary(entityType, entityId);
  const data = query.data;
  const view = data ? toView(data) : null;
  // Không có quyền xem tái tục thì không hiện nút (UX-G02); có quyền mà chưa có phiếu thì nút báo lý do khi bấm (HMT-13).
  const canSeeUpsale = access.can('UPSALE', 'XEM');
  const upsalePath = data?.upsale_id && canSeeUpsale ? `/crm/tai-tuc/${data.upsale_id}` : null;

  const flag = (target: FlagTarget) => {
    if (target === 'contacts') props.onChatter('contacts');
    else props.onFlag(target);
  };

  return (
    <div className="flex flex-col gap-3">
      {entityType === 'PARENT' && !readOnly && canSeeUpsale && data && (
        <div role="group" aria-label="Làm nhanh" className="flex flex-wrap items-center gap-2">
          {upsalePath ? (
            <Button size="sm" onClick={() => void navigate(upsalePath)}>
              Báo giá tái tục
            </Button>
          ) : (
            <BlockedButton
              size="sm"
              dialogTitle="Chưa làm được báo giá tái tục"
              reasons={[{ text: 'Phụ huynh này chưa có phiếu tái tục.' }]}
            >
              Báo giá tái tục
            </BlockedButton>
          )}
        </div>
      )}
      {query.isError && (
        <p role="alert" className="flex flex-wrap items-center gap-2 text-fg-muted">
          Không tải được phần tóm tắt.
          <Button size="sm" onClick={() => void query.refetch()}>
            Thử lại
          </Button>
        </p>
      )}
      {view && (
        <>
          <Cards cards={view.cards} />
          {view.hidden && (
            <p className="text-caption text-fg-muted">
              Bạn không có quyền xem tiền nên các ô tiền được ẩn.
            </p>
          )}
          <Flags flags={view.flags} onOpen={flag} />
        </>
      )}
    </div>
  );
}

function toView(data: ParentSummary | StudentSummary) {
  return 'money' in data
    ? { cards: parentCards(data), flags: parentFlags(data), hidden: hasHiddenMoney(data) }
    : { cards: studentCards(data), flags: studentFlags(data), hidden: false };
}

function Cards({ cards }: { cards: SummaryCard[] }) {
  return (
    <dl aria-label="Tóm tắt" className="grid grid-cols-2 gap-2 md:grid-cols-3">
      {cards.map((c) => (
        <div key={c.key} className="rounded-box border border-border bg-surface px-3 py-2">
          <dt className="text-caption text-fg-muted">{c.label}</dt>
          <dd className="tabular font-semibold">{c.value}</dd>
          {c.note && (
            <dd className={cn('text-caption', c.danger ? 'text-danger' : 'text-fg-muted')}>
              {c.note}
            </dd>
          )}
        </div>
      ))}
    </dl>
  );
}

function Flags({ flags, onOpen }: { flags: SummaryFlag[]; onOpen: (t: FlagTarget) => void }) {
  if (flags.length === 0)
    return <p className="text-fg-muted">Không có cảnh báo nào. Hồ sơ đang ổn.</p>;
  return (
    <div role="group" aria-label="Cần chú ý" className="flex flex-wrap items-center gap-2">
      <span className="text-caption font-semibold text-fg-muted">Cần chú ý</span>
      {flags.map((f) => (
        <Button key={f.target} size="sm" onClick={() => onOpen(f.target)}>
          {f.label} ›
        </Button>
      ))}
    </div>
  );
}
