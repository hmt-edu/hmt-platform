// GV2-02 Phiếu từng em: vẽ ảnh rộng 1080px (canvas, khung GV2-02_phieu_em) hoặc trang in A4 một trang (khung GV2-02_phieu_a4_t1, PDF qua hộp thoại in).
// Biểu đồ radar 3 trục (3 nhóm tiêu chí): buổi này (tô) và trung bình N buổi trước (nét đứt). Không thêm thư viện; tệp tạo trên trình duyệt (R-V2-40).
import { wrapText } from './exportCard';
import { LEVELS } from './review';
import { radarPoint, type CardRadar, type StudentCard } from './studentCard';

const CENTER_NAME = 'Hòa Ma Toán';
const WIDTH = 1080; // allow-number: ảnh rộng 1080px (R-GV-22)
const PAD = 56; // allow-number: lề ảnh (px)
const FONT = '"Be Vietnam Pro", "Inter", system-ui, sans-serif';
const INK = '#211C16';
const MUTED = '#6B6258';
const BRAND = '#EF6925';
const INFO = '#2F6FB3';
const LINE_COLOR = '#E3DDD5';
const SOFT = '#FAF7F3';
const REGULAR = 400; // allow-number: độ đậm chữ thường (CSS font-weight)
const SCALE = LEVELS.length;
const RADAR_R = 150; // allow-number: bán kính radar trên ảnh (px)

type Op = { h: number; draw: (g: CanvasRenderingContext2D, y: number) => void };

function escapeHtml(t: string): string {
  return t
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;');
}

function polygon(radar: CardRadar, values: (number | null)[], r: number): [number, number][] {
  return values.map((v, i) => radarPoint(i, radar.axes.length, v ?? 0, r, SCALE));
}

function drawRadar(g: CanvasRenderingContext2D, radar: CardRadar, cx: number, cy: number) {
  const n = radar.axes.length;
  g.strokeStyle = LINE_COLOR;
  g.lineWidth = 1;
  for (const level of LEVELS) {
    g.beginPath();
    for (let i = 0; i < n; i++) {
      const [x, y] = radarPoint(i, n, level, RADAR_R, SCALE);
      if (i === 0) g.moveTo(cx + x, cy + y);
      else g.lineTo(cx + x, cy + y);
    }
    g.closePath();
    g.stroke();
  }
  const path = (pts: [number, number][]) => {
    g.beginPath();
    pts.forEach(([x, y], i) => (i === 0 ? g.moveTo(cx + x, cy + y) : g.lineTo(cx + x, cy + y)));
    g.closePath();
  };
  if (radar.previous) {
    g.setLineDash([8, 6]); // allow-number: nét đứt (px)
    g.strokeStyle = MUTED;
    g.lineWidth = 3; // allow-number: nét vẽ (px)
    path(polygon(radar, radar.previous, RADAR_R));
    g.stroke();
    g.setLineDash([]);
  }
  path(polygon(radar, radar.current, RADAR_R));
  g.fillStyle = 'rgba(47, 111, 179, 0.25)';
  g.fill();
  g.strokeStyle = INFO;
  g.lineWidth = 3; // allow-number: nét vẽ (px)
  g.stroke();
  g.font = `600 22px ${FONT}`; // allow-number: cỡ chữ nhãn trục (px)
  g.fillStyle = INK;
  g.textAlign = 'center';
  radar.axes.forEach((label, i) => {
    const [x, y] = radarPoint(i, n, SCALE, RADAR_R + 34, SCALE); // allow-number: khoảng nhãn ngoài vòng (px)
    g.fillText(label, cx + x, cy + y + 8); // allow-number: căn giữa chữ theo chiều dọc (px)
  });
  g.textAlign = 'left';
}

/** Vẽ phiếu một em lên canvas mới (chiều cao theo nội dung). `logo` null thì in tên trung tâm. */
export function drawStudentCard(
  card: StudentCard,
  logo: HTMLImageElement | null,
): HTMLCanvasElement {
  const probe = document.createElement('canvas').getContext('2d');
  if (!probe) throw new Error('Trình duyệt không hỗ trợ vẽ ảnh.');
  const inner = WIDTH - PAD * 2;
  const font = (size: number, weight = REGULAR) => `${weight} ${size}px ${FONT}`;
  const ops: Op[] = [];
  const text = (t: string, size: number, color = INK, weight = REGULAR, indent = 0) => {
    probe.font = font(size, weight);
    const lines = wrapText(t, inner - indent, (x) => probe.measureText(x).width);
    const step = Math.round(size * 1.5); // allow-number: giãn dòng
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

  ops.push({
    h: 64, // allow-number: cao vùng logo (px)
    draw: (g, y) => {
      if (logo)
        g.drawImage(logo, PAD, y, (logo.width / logo.height) * 56, 56); // allow-number: cao logo (px)
      else {
        g.font = font(28, 700); // allow-number: cỡ chữ, độ đậm
        g.fillStyle = BRAND;
        g.fillText(CENTER_NAME, PAD, y + 40); // allow-number: căn chữ (px)
      }
    },
  });
  gap(24); // allow-number: khoảng cách bố cục (px)
  text(card.heading, 22, MUTED, 600); // allow-number: cỡ chữ, độ đậm
  text(card.name, 42, INK, 700); // allow-number: cỡ chữ, độ đậm
  gap(8); // allow-number: khoảng cách bố cục (px)
  card.info.forEach((r) => text(`${r.label}: ${r.value}`, 24, INK)); // allow-number: cỡ chữ
  text(card.attendance, 26, BRAND, 700); // allow-number: cỡ chữ, độ đậm
  if (card.prevHomework) text(card.prevHomework, 24, INK, 600); // allow-number: cỡ chữ, độ đậm
  if (card.contentLines.length > 0) {
    gap(20); // allow-number: khoảng cách bố cục (px)
    rule();
    gap(20); // allow-number: khoảng cách bố cục (px)
    text('Nội dung buổi học', 26, INK, 700); // allow-number: cỡ chữ, độ đậm
    card.contentLines.forEach((l) => text(`• ${l}`, 24, INK, REGULAR, 8)); // allow-number: cỡ chữ, thụt lề
  }
  gap(20); // allow-number: khoảng cách bố cục (px)
  rule();
  gap(20); // allow-number: khoảng cách bố cục (px)
  text('Đánh giá theo tiêu chí (mức 1 đến 5)', 26, INK, 700); // allow-number: cỡ chữ, độ đậm
  for (const grp of card.groups) {
    gap(10); // allow-number: khoảng cách bố cục (px)
    text(grp.average ? `${grp.label} · TB nhóm ${grp.average}` : grp.label, 24, BRAND, 700); // allow-number: cỡ chữ, độ đậm
    for (const c of grp.criteria) {
      text(c.name, 23, INK, 600, 16); // allow-number: cỡ chữ, độ đậm, thụt lề
      text(c.level, 22, MUTED, REGULAR, 16); // allow-number: cỡ chữ, thụt lề
    }
  }
  if (card.radar) {
    const radar = card.radar;
    gap(20); // allow-number: khoảng cách bố cục (px)
    text(card.compareTitle, 26, INK, 700); // allow-number: cỡ chữ, độ đậm
    if (card.average) {
      text(
        `Điểm TB nhận xét ${card.average}${card.previousAverage ? ` · ${radar.previousLabel} ${card.previousAverage}` : ''}`,
        23, // allow-number: cỡ chữ
        INK,
      );
    }
    const box = RADAR_R * 2 + 120; // allow-number: chỗ cho nhãn trục (px)
    ops.push({ h: box, draw: (g, y) => drawRadar(g, radar, WIDTH / 2, y + box / 2) });
    text(
      radar.previous ? `Tô xanh: buổi này · Nét đứt: ${radar.previousLabel}` : 'Tô xanh: buổi này',
      21,
      MUTED,
    ); // allow-number: cỡ chữ
  }
  if (card.message) {
    gap(20); // allow-number: khoảng cách bố cục (px)
    text('Nhận xét của thầy cô', 26, INK, 700); // allow-number: cỡ chữ, độ đậm
    text(card.message, 24); // allow-number: cỡ chữ
  }
  if (card.homework) {
    gap(20); // allow-number: khoảng cách bố cục (px)
    text('Bài tập về nhà mới', 26, INK, 700); // allow-number: cỡ chữ, độ đậm
    text(card.homework, 24); // allow-number: cỡ chữ
    if (card.homeworkDue) text(`Hạn nộp: ${card.homeworkDue}`, 24, INK, 600); // allow-number: cỡ chữ, độ đậm
  }
  gap(28); // allow-number: khoảng cách bố cục (px)
  rule();
  gap(16); // allow-number: khoảng cách bố cục (px)
  text(`${card.footer} · ${CENTER_NAME}`, 20, MUTED); // allow-number: cỡ chữ

  const height = PAD * 2 + ops.reduce((sum, o) => sum + o.h, 0);
  const canvas = document.createElement('canvas');
  canvas.width = WIDTH;
  canvas.height = height;
  const g = canvas.getContext('2d');
  if (!g) throw new Error('Trình duyệt không hỗ trợ vẽ ảnh.');
  g.fillStyle = SOFT;
  g.fillRect(0, 0, WIDTH, height);
  let y = PAD;
  for (const o of ops) {
    o.draw(g, y);
    y += o.h;
  }
  return canvas;
}

function radarSvg(radar: CardRadar): string {
  const r = 70; // allow-number: bán kính radar trên trang in (px)
  const c = 100; // allow-number: tâm khung 200px
  const pts = (values: (number | null)[]) =>
    polygon(radar, values, r)
      .map(([x, y]) => `${(c + x).toFixed(1)},${(c + y).toFixed(1)}`)
      .join(' ');
  const grid = LEVELS.map(
    (level) =>
      `<polygon points="${radar.axes
        .map((_, i) => radarPoint(i, radar.axes.length, level, r, SCALE))
        .map(([x, y]) => `${(c + x).toFixed(1)},${(c + y).toFixed(1)}`)
        .join(' ')}" fill="none" stroke="${LINE_COLOR}"/>`,
  ).join('');
  const labels = radar.axes
    .map((label, i) => {
      const [x, y] = radarPoint(i, radar.axes.length, SCALE, r + 16, SCALE); // allow-number: khoảng nhãn (px)
      return `<text x="${(c + x).toFixed(1)}" y="${(c + y + 4).toFixed(1)}" text-anchor="middle" font-size="11" font-weight="600">${escapeHtml(label)}</text>`;
    })
    .join('');
  const prev = radar.previous
    ? `<polygon points="${pts(radar.previous)}" fill="none" stroke="${MUTED}" stroke-width="2" stroke-dasharray="4 3"/>`
    : '';
  return `<svg viewBox="0 0 200 200" width="200" height="200" role="img" aria-label="Biểu đồ ba nhóm tiêu chí">${grid}${prev}<polygon points="${pts(radar.current)}" fill="rgba(47,111,179,.25)" stroke="${INFO}" stroke-width="2"/>${labels}</svg>`;
}

/** Trang in A4, mỗi em bắt đầu trang mới (Lưu thành PDF ở hộp thoại in). Phiếu dài thì sang trang 2, không cắt chữ (RS-30-42 (6)). */
export function studentCardsToPrintHtml(cards: StudentCard[], logoUrl: string): string {
  const e = escapeHtml;
  const page = (card: StudentCard) => {
    const groups = card.groups
      .map(
        (grp) =>
          `<div class="g"><h4>${e(grp.label)}${grp.average ? ` · TB nhóm ${e(grp.average)}` : ''}</h4>${grp.criteria
            .map((c) => `<div class="c"><b>${e(c.name)}</b> <span>${e(c.level)}</span></div>`)
            .join('')}</div>`,
      )
      .join('');
    const radar = card.radar
      ? `<div class="r"><h3>${e(card.compareTitle)}</h3>${
          card.average
            ? `<p>Điểm TB nhận xét ${e(card.average)}${card.previousAverage ? ` · ${e(card.radar.previousLabel)} ${e(card.previousAverage)}` : ''}</p>`
            : ''
        }${radarSvg(card.radar)}<p class="m">${card.radar.previous ? `Tô xanh: buổi này · Nét đứt: ${e(card.radar.previousLabel)}` : 'Tô xanh: buổi này'}</p></div>`
      : '';
    return `<section class="p"><header><img src="${e(logoUrl)}" alt="${e(CENTER_NAME)}"></header>
<p class="m">${e(card.heading)}</p><h1>${e(card.name)}</h1>
<p>${card.info.map((r) => `${e(r.label)}: <b>${e(r.value)}</b>`).join(' · ')}</p>
<p class="a">${e(card.attendance)}${card.prevHomework ? ` · <span>${e(card.prevHomework)}</span>` : ''}</p>
${card.contentLines.length ? `<h3>Nội dung buổi học</h3><ul>${card.contentLines.map((l) => `<li>${e(l)}</li>`).join('')}</ul>` : ''}
<div class="row"><div class="crit"><h3>Đánh giá theo tiêu chí (mức 1 đến 5)</h3>${groups}</div>${radar}</div>
${card.message ? `<h3>Nhận xét của thầy cô</h3><p>${e(card.message).replace(/\n/g, '<br>')}</p>` : ''}
${card.homework ? `<h3>Bài tập về nhà mới</h3><p>${e(card.homework).replace(/\n/g, '<br>')}</p>${card.homeworkDue ? `<p><b>Hạn nộp: ${e(card.homeworkDue)}</b></p>` : ''}` : ''}
<footer>${e(card.footer)} · ${e(CENTER_NAME)}</footer></section>`;
  };
  return `<!doctype html><html lang="vi"><head><meta charset="utf-8"><title>Phiếu nhận xét</title><style>
@page{size:A4;margin:12mm}body{font-family:${FONT};color:${INK};margin:0;font-size:12px}
.p{page-break-after:always}.p:last-child{page-break-after:auto}
h3,h4{break-after:avoid}li,.c,.row,footer{break-inside:avoid}
header img{height:32px}h1{font-size:20px;margin:2px 0 4px}h3{font-size:13px;margin:10px 0 4px}h4{font-size:12px;color:${BRAND};margin:6px 0 2px}
p{margin:2px 0;line-height:1.45}.m{color:${MUTED}}.a{color:${BRAND};font-weight:700}.a span{color:${INK};font-weight:600}
ul{margin:0;padding-left:16px}.row{display:flex;gap:16px;align-items:flex-start}.crit{flex:1}.r{width:210px;text-align:center}
.c{margin:1px 0}.c span{color:${MUTED}}footer{color:${MUTED};margin-top:10px;border-top:1px solid ${LINE_COLOR};padding-top:4px}
</style></head><body>${cards.map(page).join('')}</body></html>`;
}
