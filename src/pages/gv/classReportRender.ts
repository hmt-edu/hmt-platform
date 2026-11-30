// GV2-02 Báo cáo lớp: vẽ thành MỘT ảnh dài rộng 1080px (canvas) hoặc trang in A4 (PDF qua hộp thoại in của trình duyệt), không thêm thư viện.
// File tạo trên trình duyệt, không lưu lên máy chủ (R-V2-40). Có logo Hòa Ma Toán (R-GV-22). Nội dung do classReport.ts dựng.
import { wrapText } from './exportCard';
import type { ClassReport } from './classReport';

const CENTER_NAME = 'Hòa Ma Toán';
const WIDTH = 1080; // allow-number: ảnh rộng 1080px (R-GV-22)
const PAD = 56; // allow-number: lề ảnh (px)
const FONT = '"Be Vietnam Pro", "Inter", system-ui, sans-serif';
const INK = '#211C16';
const MUTED = '#6B6258';
const BRAND = '#EF6925';
const LINE_COLOR = '#E3DDD5';
const SOFT = '#FAF7F3';
const REGULAR = 400; // allow-number: độ đậm chữ thường (CSS font-weight)

type Op = { h: number; draw: (g: CanvasRenderingContext2D, y: number) => void };

function escapeHtml(t: string): string {
  return t
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;');
}

/** Dựng danh sách khối (cao, cách vẽ) rồi vẽ một lượt: chiều cao ảnh theo nội dung. `logo` null thì in tên trung tâm. */
export function drawClassReport(
  report: ClassReport,
  logo: HTMLImageElement | null,
): HTMLCanvasElement {
  const probe = document.createElement('canvas').getContext('2d');
  if (!probe) throw new Error('Trình duyệt không hỗ trợ vẽ ảnh.');
  const inner = WIDTH - PAD * 2;
  const font = (size: number, weight = REGULAR) => `${weight} ${size}px ${FONT}`; // allow-number: cỡ chữ, độ đậm, khoảng cách bố cục ảnh (px)
  const wrap = (t: string, size: number, width = inner, weight = REGULAR) => {
    probe.font = font(size, weight);
    return wrapText(t, width, (s) => probe.measureText(s).width);
  };
  const ops: Op[] = [];
  const text = (t: string, size: number, color = INK, weight = REGULAR, indent = 0, lh = 1.5) => {
    const lines = wrap(t, size, inner - indent, weight);
    const step = Math.round(size * lh);
    ops.push({
      h: lines.length * step,
      draw: (g, y) => {
        g.font = font(size, weight);
        g.fillStyle = color;
        lines.forEach((l, i) => g.fillText(l, PAD + indent, y + size + i * step));
      },
    });
  };
  const gap = (h: number) => ops.push({ h, draw: () => {} });
  const rule = () =>
    ops.push({
      h: 1,
      draw: (g, y) => {
        g.fillStyle = LINE_COLOR;
        g.fillRect(PAD, y, inner, 1);
      },
    });
  const pairs = (rows: { label: string; value: string }[], size: number) =>
    ops.push({
      h: rows.length * Math.round(size * 1.7),
      draw: (g, y) => {
        rows.forEach((r, i) => {
          const base = y + size + i * Math.round(size * 1.7);
          g.font = font(size);
          g.fillStyle = MUTED;
          g.fillText(r.label, PAD, base);
          g.font = font(size, 600); // allow-number: cỡ chữ, độ đậm, khoảng cách bố cục ảnh (px)
          g.fillStyle = INK;
          g.fillText(r.value, PAD + 220, base); // allow-number: cột giá trị cách lề nhãn (px)
        });
      },
    });

  // Đầu ảnh: logo, tiêu đề.
  ops.push({
    h: 64,
    draw: (g, y) => {
      if (logo) {
        const h = 56;
        g.drawImage(logo, PAD, y, (logo.width / logo.height) * h, h);
      } else {
        g.font = font(28, 700); // allow-number: cỡ chữ, độ đậm, khoảng cách bố cục ảnh (px)
        g.fillStyle = BRAND;
        g.fillText(CENTER_NAME, PAD, y + 40);
      }
    },
  });
  gap(24);
  text(report.heading, 22, MUTED, 600); // allow-number: cỡ chữ, độ đậm, khoảng cách bố cục ảnh (px)
  text(report.title, 40, INK, 700, 0, 1.3); // allow-number: cỡ chữ, độ đậm, khoảng cách bố cục ảnh (px)
  gap(16);
  pairs(report.info, 24);
  gap(12);
  text(report.attendance, 26, BRAND, 700); // allow-number: cỡ chữ, độ đậm, khoảng cách bố cục ảnh (px)
  gap(20);
  rule();
  if (report.contentLines.length > 0) {
    gap(20);
    text('Nội dung buổi học', 26, INK, 700); // allow-number: cỡ chữ, độ đậm, khoảng cách bố cục ảnh (px)
    report.contentLines.forEach((l) => text(`• ${l}`, 24, INK, 400, 8)); // allow-number: cỡ chữ, độ đậm, khoảng cách bố cục ảnh (px)
  }
  if (report.classGroups.length > 0) {
    gap(20);
    text('Mức trung bình cả lớp (1 đến 5)', 26, INK, 700); // allow-number: cỡ chữ, độ đậm, khoảng cách bố cục ảnh (px)
    pairs(report.classGroups, 24);
  }
  if (report.classComment) {
    gap(20);
    text('Nhận xét chung cả lớp', 26, INK, 700); // allow-number: cỡ chữ, độ đậm, khoảng cách bố cục ảnh (px)
    text(report.classComment, 24);
  }
  gap(20);
  rule();
  gap(20);
  text('Nhận xét từng em', 26, INK, 700); // allow-number: cỡ chữ, độ đậm, khoảng cách bố cục ảnh (px)
  for (const st of report.students) {
    gap(12);
    text(`${st.no}. ${st.name} · ${st.attendance}`, 25, INK, 700); // allow-number: cỡ chữ, độ đậm, khoảng cách bố cục ảnh (px)
    if (st.present) {
      text(`Điểm TB nhận xét ${st.average ?? '—'}`, 23, BRAND, 600, 28); // allow-number: cỡ chữ, độ đậm, khoảng cách bố cục ảnh (px)
      if (st.groups.length > 0)
        text(st.groups.map((g) => `${g.label} ${g.value}`).join('   ·   '), 22, MUTED, 400, 28); // allow-number: cỡ chữ, độ đậm, khoảng cách bố cục ảnh (px)
      if (st.message) text(st.message, 23, INK, 400, 28); // allow-number: cỡ chữ, độ đậm, khoảng cách bố cục ảnh (px)
    }
  }
  if (report.homework) {
    gap(20);
    rule();
    gap(20);
    text('Bài tập về nhà mới', 26, INK, 700); // allow-number: cỡ chữ, độ đậm, khoảng cách bố cục ảnh (px)
    text(report.homework, 24);
    if (report.homeworkDue) text(`Hạn nộp: ${report.homeworkDue}`, 24, INK, 600); // allow-number: cỡ chữ, độ đậm, khoảng cách bố cục ảnh (px)
  }
  gap(28);
  rule();
  gap(16);
  text(`${report.footer} · ${CENTER_NAME}`, 20, MUTED);

  const height = PAD * 2 + ops.reduce((sum, o) => sum + o.h, 0);
  const canvas = document.createElement('canvas');
  canvas.width = WIDTH;
  canvas.height = height;
  const g = canvas.getContext('2d');
  if (!g) throw new Error('Trình duyệt không hỗ trợ vẽ ảnh.');
  g.fillStyle = SOFT;
  g.fillRect(0, 0, WIDTH, height);
  g.textBaseline = 'alphabetic';
  let y = PAD;
  for (const o of ops) {
    o.draw(g, y);
    y += o.h;
  }
  return canvas;
}

/** Trang in A4 (Lưu thành PDF ở hộp thoại in): cùng nội dung, cùng thứ tự với ảnh. */
export function classReportToPrintHtml(report: ClassReport, logoUrl: string): string {
  const e = escapeHtml;
  const rows = (items: { label: string; value: string }[]) =>
    `<table>${items.map((r) => `<tr><td>${e(r.label)}</td><td class="v">${e(r.value)}</td></tr>`).join('')}</table>`;
  const students = report.students
    .map(
      (st) =>
        `<div class="st"><b>${st.no}. ${e(st.name)}</b> <span class="m">· ${e(st.attendance)}</span>${
          st.present
            ? `<div class="avg">Điểm TB nhận xét ${e(st.average ?? '—')}</div>${
                st.groups.length
                  ? `<div class="m">${st.groups.map((g) => `${e(g.label)} ${e(g.value)}`).join(' · ')}</div>`
                  : ''
              }${st.message ? `<p>${e(st.message).replace(/\n/g, '<br>')}</p>` : ''}`
            : ''
        }</div>`,
    )
    .join('');
  const content = report.contentLines.length
    ? `<h3>Nội dung buổi học</h3><ul>${report.contentLines.map((l) => `<li>${e(l)}</li>`).join('')}</ul>`
    : '';
  const groups = report.classGroups.length
    ? `<h3>Mức trung bình cả lớp (1 đến 5)</h3>${rows(report.classGroups)}`
    : '';
  const comment = report.classComment
    ? `<h3>Nhận xét chung cả lớp</h3><p>${e(report.classComment).replace(/\n/g, '<br>')}</p>`
    : '';
  const homework = report.homework
    ? `<h3>Bài tập về nhà mới</h3><p>${e(report.homework).replace(/\n/g, '<br>')}</p>${
        report.homeworkDue ? `<p><b>Hạn nộp: ${e(report.homeworkDue)}</b></p>` : ''
      }`
    : '';
  return `<!doctype html><html lang="vi"><head><meta charset="utf-8"><title>${e(report.heading)}</title><style>
@page{size:A4;margin:14mm}body{font-family:${FONT};color:${INK};margin:0;font-size:13px}
header img{height:36px}h1{font-size:20px;margin:6px 0 2px}.k{color:${MUTED};margin:8px 0 0}.att{color:${BRAND};font-weight:700;margin:6px 0}
h3{font-size:14px;margin:14px 0 4px}table{border-collapse:collapse}td{padding:2px 16px 2px 0}.v{font-weight:600}
ul{margin:0;padding-left:18px}p{line-height:1.5;margin:2px 0}.st{break-inside:avoid;border-top:1px solid ${LINE_COLOR};padding:6px 0}
.m{color:${MUTED}}.avg{color:${BRAND};font-weight:600}footer{color:${MUTED};margin-top:14px;border-top:1px solid ${LINE_COLOR};padding-top:6px}
</style></head><body><header><img src="${e(logoUrl)}" alt="${e(CENTER_NAME)}"></header>
<p class="k">${e(report.heading)}</p><h1>${e(report.title)}</h1>${rows(report.info)}<p class="att">${e(report.attendance)}</p>
${content}${groups}${comment}<h3>Nhận xét từng em</h3>${students}${homework}<footer>${e(report.footer)} · ${e(CENTER_NAME)}</footer></body></html>`;
}
