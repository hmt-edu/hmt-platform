import { Fragment } from 'react';

/**
 * Mã lớp trong thẻ buổi (Lịch dạy: Tuần, Tháng, Kanban). Anh Trường chốt 15/12 23:26: mã XUỐNG DÒNG ở dấu «-», không cắt «…».
 * Chèn `<wbr>` sau mỗi «-» để trình duyệt có chỗ ngắt đẹp; văn bản (đọc màn hình, tìm chữ) vẫn là mã nguyên.
 */
export function ClassCode({ code }: { code: string }) {
  const parts = code.split('-');
  return (
    <>
      {parts.map((part, i) => (
        <Fragment key={i}>
          {i > 0 && '-'}
          {i > 0 && <wbr />}
          {part}
        </Fragment>
      ))}
    </>
  );
}
