// Cột ghim của bảng (Soi UX Đào tạo dòng 62): tính vị trí trái của từng ô ghim từ bề rộng đo được.
/** Vị trí trái của từng ô ghim: cộng dồn bề rộng các ô ghim đứng trước. */
export function pinnedLefts(widths: number[]): number[] {
  let acc = 0;
  return widths.map((w) => {
    const left = acc;
    acc += w;
    return left;
  });
}
