// Ghim cổng Giáo viên ra màn hình điện thoại như một ứng dụng (E-30-07, PWA nhẹ: KHÔNG service worker, không ngoại tuyến, không thông báo đẩy).
// Cả ba cổng dùng chung index.html, nên thẻ chỉ được gắn khi đang ở khung cổng Giáo viên: ghim /crm hay /hoc không thành «HMT Giáo viên».
import { useEffect } from 'react';
import { TEACHER_APP_TAGS } from './teacherAppTags';

export function useTeacherApp() {
  useEffect(() => {
    const added = TEACHER_APP_TAGS.map(({ tag, attrs }) => {
      const el = document.createElement(tag);
      for (const [key, value] of Object.entries(attrs)) el.setAttribute(key, value);
      document.head.appendChild(el);
      return el;
    });
    return () => added.forEach((el) => el.remove());
  }, []);
}
