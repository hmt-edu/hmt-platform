// BUOI-08 «Xem trước dời nhãn bài» (khung BUOI08_tao): nhãn bài đi theo số buổi nên bảng hiện số buổi trước và sau khi chèn.
import { formatDateWeekday } from '../../lib/format';
import { useClassRecord } from '../lop/useClassData';
import { shiftedSessions } from './requestLogic';

const SHOWN = 3; // allow-number: khung chỉ hiện vài buổi đầu, không phải luật nghiệp vụ

export function ShiftPreview({
  classId,
  date,
  start,
}: {
  classId: string;
  date: string;
  start: string;
}) {
  const record = useClassRecord(classId);
  const rows = shiftedSessions(record.data?.sessions ?? [], date, start);
  if (rows.length === 0) return null;
  return (
    <section className="flex flex-col gap-1">
      <h2 className="text-body font-semibold">Xem trước dời nhãn bài</h2>
      <table aria-label="Xem trước dời nhãn bài" className="w-full text-body">
        <thead>
          <tr className="text-left text-fg-muted">
            <th className="py-1 font-medium">Ngày</th>
            <th className="py-1 font-medium">Số buổi hiện tại</th>
            <th className="py-1 font-medium">Sau khi chèn</th>
          </tr>
        </thead>
        <tbody>
          {rows.slice(0, SHOWN).map((s) => (
            <tr key={s.id} className="border-t border-border">
              {/* Soi UX Đào tạo dòng 155: ngày kèm thứ (HMT-11) như các màn khác. */}
              <td className="py-1">{formatDateWeekday(s.session_date)}</td>
              <td className="py-1">Buổi {s.session_no}</td>
              <td className="py-1">Buổi {s.session_no + 1}</td>
            </tr>
          ))}
        </tbody>
      </table>
      {rows.length > SHOWN && (
        <p className="text-caption text-fg-muted">
          Hiện {SHOWN} buổi đầu; các buổi sau cũng dời một số.
        </p>
      )}
    </section>
  );
}
