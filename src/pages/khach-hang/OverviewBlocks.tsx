// Tab «Tổng quan» của hồ sơ phụ huynh, học sinh (D-30-07, cách B): hai cột, mỗi khối có tiêu đề; chế độ xem ẩn dòng trống, liệt kê ở dòng «Chưa có: …»
// kèm nút «Hiện dòng trống»; chế độ Sửa hiện đủ. Lệch khung a8d7 (khung chỉ một tiêu đề). Hẹp thì một cột (đo theo bề rộng vùng nội dung, không theo màn hình,
// vì cạnh đó còn cột ghi chú).
import { Children, isValidElement, useState, type ReactElement, type ReactNode } from 'react';
import { DetailSection, type DetailMode } from '../../record/Detail';
import { cn } from '../../ui/cn';

type FieldProps = { label: string; value: ReactNode };

const isField = (node: ReactNode): node is ReactElement<FieldProps> =>
  isValidElement<Partial<FieldProps>>(node) && typeof node.props.label === 'string';

const isEmpty = (value: ReactNode) => value === '' || value === null || value === undefined;

export function OverviewGrid({ left, right }: { left: ReactNode; right: ReactNode }) {
  // Một cột: hai cột bọc dùng `contents` để thứ tự khối theo `order` của từng khối; hai cột: mỗi bên xếp dọc.
  return (
    <div className="@container pt-3">
      <div className="flex flex-col gap-4 @[32rem]:grid @[32rem]:grid-cols-2 @[32rem]:items-start @[32rem]:gap-6">
        <div className="contents @[32rem]:flex @[32rem]:min-w-0 @[32rem]:flex-col @[32rem]:gap-4">
          {left}
        </div>
        <div className="contents @[32rem]:flex @[32rem]:min-w-0 @[32rem]:flex-col @[32rem]:gap-4">
          {right}
        </div>
      </div>
    </div>
  );
}

/** `children`: các `DetailField`. `order`: lớp thứ tự khi xếp một cột. */
export function OverviewBlock({
  title,
  mode,
  order,
  children,
}: {
  title: string;
  mode: DetailMode;
  order: string;
  children: ReactNode;
}) {
  const [showEmpty, setShowEmpty] = useState(false);
  const items = Children.toArray(children);
  const empty = mode === 'view' ? items.filter(isField).filter((f) => isEmpty(f.props.value)) : [];
  const shown = showEmpty ? items : items.filter((i) => !(empty as ReactNode[]).includes(i));
  return (
    // Cột hẹp: nhãn dành ít chỗ hơn để giá trị đủ rộng.
    <div className={cn('min-w-0 @[32rem]:[&_dl>div]:grid-cols-[112px_minmax(0,1fr)]', order)}>
      <DetailSection title={title}>{shown}</DetailSection>
      {empty.length > 0 && (
        <p className="flex flex-wrap items-center gap-x-2 text-caption text-fg-muted">
          {!showEmpty && <span>Chưa có: {empty.map((f) => f.props.label).join(', ')}</span>}
          <button
            type="button"
            className="focus-ring inline-flex min-h-11 items-center text-link hover:underline"
            aria-expanded={showEmpty}
            aria-label={`${showEmpty ? 'Ẩn' : 'Hiện'} dòng trống: ${title}`}
            onClick={() => setShowEmpty((v) => !v)}
          >
            {showEmpty ? 'Ẩn dòng trống' : 'Hiện dòng trống'}
          </button>
        </p>
      )}
    </div>
  );
}
