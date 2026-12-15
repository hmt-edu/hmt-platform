// Xuất phiếu gửi phụ huynh ngay trên trình duyệt (R-V2-40: không lưu tệp lên máy chủ; giáo viên tự gửi vào nhóm Zalo).
// PNG gấp đôi (phiếu 794px → ảnh 1588px) bằng html-to-image; PDF khổ A4 mỗi phiếu một trang bằng jspdf; ZIP bằng jszip.
// Ba thư viện (miễn phí, MIT) chỉ tải khi bấm xuất (import động), không vào gói đầu của cổng.
import { saveBlob } from '../../../print/canvasFile';

const PIXEL_RATIO = 2; // Chat 15:25: PNG 2x
const PAPER = '#FDF7EF'; // màu nền phiếu (artifact --nen)
const A4_MM = { w: 210, h: 297 }; // allow-number: khổ giấy A4 tính bằng mm

export type PhieuFile = { node: HTMLElement; fileName: string };

let fontCss: Promise<string> | null = null;

/** Nhúng phông một lần cho mọi ảnh của màn (đỡ tải lại phông mỗi phiếu). */
async function fontsFor(node: HTMLElement): Promise<string> {
  if (!fontCss) {
    const { getFontEmbedCSS } = await import('html-to-image');
    fontCss = getFontEmbedCSS(node).catch((e: unknown) => {
      fontCss = null;
      throw e;
    });
  }
  return fontCss;
}

/** Ảnh PNG của một phiếu. */
export async function phieuToPng(node: HTMLElement): Promise<Blob> {
  const { toBlob } = await import('html-to-image');
  await document.fonts?.ready;
  const blob = await toBlob(node, {
    pixelRatio: PIXEL_RATIO,
    backgroundColor: PAPER,
    // Bản chụp không mang lề căn giữa của trang (margin:auto tính ra số px theo bề ngang cửa sổ làm ảnh lệch).
    width: node.offsetWidth,
    height: node.offsetHeight,
    style: { margin: '0' },
    fontEmbedCSS: await fontsFor(node),
  });
  if (!blob) throw new Error('Không tạo được ảnh phiếu.');
  return blob;
}

function blobToDataUrl(blob: Blob): Promise<string> {
  return new Promise((resolve, reject) => {
    const reader = new FileReader();
    reader.onload = () =>
      typeof reader.result === 'string'
        ? resolve(reader.result)
        : reject(new Error('Không đọc được ảnh.'));
    reader.onerror = () => reject(reader.error ?? new Error('Không đọc được ảnh.'));
    reader.readAsDataURL(blob);
  });
}

/** PDF khổ A4, mỗi phiếu một trang, ảnh thu vừa trang và căn giữa (không cắt). */
export async function phieuToPdf(nodes: HTMLElement[]): Promise<Blob> {
  const { jsPDF } = await import('jspdf');
  const pdf = new jsPDF({ unit: 'mm', format: 'a4', orientation: 'portrait', compress: true });
  let first = true;
  for (const node of nodes) {
    const url = await blobToDataUrl(await phieuToPng(node));
    const ratio = node.offsetHeight / Math.max(1, node.offsetWidth);
    const width = Math.min(A4_MM.w, A4_MM.h / ratio);
    const height = width * ratio;
    if (!first) pdf.addPage();
    first = false;
    pdf.addImage(url, 'PNG', (A4_MM.w - width) / 2, (A4_MM.h - height) / 2, width, height);
  }
  return pdf.output('blob');
}

export async function downloadPng(file: PhieuFile): Promise<void> {
  saveBlob(await phieuToPng(file.node), file.fileName);
}

export async function downloadPdf(nodes: HTMLElement[], fileName: string): Promise<void> {
  saveBlob(await phieuToPdf(nodes), fileName);
}

/** Một tệp ZIP chứa ảnh PNG của mọi phiếu (tải một lần, trình duyệt không hỏi «cho phép tải nhiều tệp»). */
export async function downloadPngZip(files: PhieuFile[], zipName: string): Promise<void> {
  const { default: JSZip } = await import('jszip');
  const zip = new JSZip();
  for (const f of files) zip.file(f.fileName, await phieuToPng(f.node));
  saveBlob(await zip.generateAsync({ type: 'blob' }), zipName);
}
