// Thẻ ghim cổng Giáo viên (E-30-07). Tách riêng, không đụng DOM, để bài kiểm chạy bằng Node đọc được.

export const TEACHER_APP_NAME = 'HMT Giáo viên';

/** Thẻ gắn vào <head>: manifest, biểu tượng iPhone, màu thanh trạng thái (giá trị màu trùng manifest). */
export const TEACHER_APP_TAGS: readonly { tag: 'link' | 'meta'; attrs: Record<string, string> }[] =
  [
    { tag: 'link', attrs: { rel: 'manifest', href: '/gv-app/manifest.webmanifest' } },
    { tag: 'link', attrs: { rel: 'apple-touch-icon', href: '/gv-app/apple-touch-icon.png' } },
    { tag: 'meta', attrs: { name: 'theme-color', content: '#EF6925' } },
    { tag: 'meta', attrs: { name: 'mobile-web-app-capable', content: 'yes' } },
    { tag: 'meta', attrs: { name: 'apple-mobile-web-app-capable', content: 'yes' } },
    { tag: 'meta', attrs: { name: 'apple-mobile-web-app-title', content: TEACHER_APP_NAME } },
  ];
