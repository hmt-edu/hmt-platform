#!/usr/bin/env python3
"""Tạo bộ 4 file xlsx GIẢ để thử công cụ gom CS4 Phase 1 (A-1313). KHÔNG có dữ liệu thật.

Chạy: python3 scripts/apps-script/chuan-bi-nap/thu/tao-du-lieu-gia.py [thư_mục_ra]
Mặc định ghi ra ~/VanPhongAI/hmt-ca/DU-LIEU-GIA/ (ngoài repo; không commit file xlsx).
Cần: pip install openpyxl. Tiêu đề cột lấy từ Khuon.gs (bản mẫu COT_NGUON_MAU) để khớp công cụ gom.
Tên, SĐT bịa: SĐT dạng 0900000xxx. Người tư vấn: Tư vấn Một, Tư vấn Hai và vài «nhân sự cũ» bịa.
"""
import datetime
import os
import re
import sys

from openpyxl import Workbook

QUAY = os.path.dirname(os.path.abspath(__file__))
KHUON = os.path.join(QUAY, '..', 'Khuon.gs')
RA = os.path.expanduser(sys.argv[1] if len(sys.argv) > 1 else '~/VanPhongAI/hmt-ca/DU-LIEU-GIA')

TUYET, AN = 'Tư vấn Một', 'Tư vấn Hai'
CU1, CU2 = 'Nhân sự cũ Một', 'Nhân sự cũ Hai'  # nhân sự cũ bịa (QUY_DOI NHAN_VIEN → «*»)


def tieu_de_mau(nhom):
    """Các cột và tiêu đề đầu tiên của một nhóm trong COT_NGUON_MAU (Khuon.gs)."""
    ra = []
    for m in re.finditer(r"^\s*\['%s', '([a-z_0-9]+)', '[A-Z_]+', '([^']*)', (\d+), '([^']*)'" % nhom, open(KHUON, encoding='utf-8').read(), re.M):
        ra.append((m.group(1), m.group(4).split(';')[0].strip()))
    return ra


_sdt = [0]


def sdt():
    _sdt[0] += 1
    return '0900000%03d' % _sdt[0]


def ngay(d, m, y=2026):
    return datetime.date(y, m, d)


def luu(wb, ten):
    os.makedirs(RA, exist_ok=True)
    p = os.path.join(RA, ten)
    wb.save(p)
    return p


# ---------------------------------------------------------------- File 1: Các lớp (26-27)
def file_cac_lop(hs_sdt):
    wb = Workbook()
    ws = wb.active
    ws.title = 'LỊCH LỚP'
    ws.append([t for _, t in tieu_de_mau('LOP')] + ['Khối', 'QLLH', 'Link'])
    ws.append(['Điền đủ'] + ['Hàm'] * (len(tieu_de_mau('LOP')) + 2))  # dòng 2 ghi chú như file thật, dữ liệu từ dòng 3
    for ma, mon, lich in [('4M1', 'TOÁN', 'Thứ 7 (14h30-17h)'), ('6M1', 'TOÁN', 'Thứ 5 (19h-21h)'), ('8V1', 'VĂN', 'Chủ nhật (8h-10h)')]:
        d = {k: '' for k, _ in tieu_de_mau('LOP')}
        d.update(nhom_lop='LỚP CHUNG', mon=mon, lop=ma, lich_hoc=lich, thoi_luong=2, giao_vien='Giáo viên Mẫu', ngay_kg=ngay(18, 7, 2026), si_so=12, tinh_trang='Mở', so_buoi=20, nam_hoc='2627')
        ws.append([d[k] for k, _ in tieu_de_mau('LOP')] + ['4', '0040-Quản lý Mẫu', ''])
    cot = tieu_de_mau('HOC_SINH')
    w = wb.create_sheet('1. Thông tin HS')
    w.append([t for _, t in cot])
    w.append(['Hàm'] * len(cot))  # dòng 2 ghi chú, dữ liệu từ dòng 3
    for s, ten_hs in hs_sdt:
        d = {k: '' for k, _ in cot}
        d.update(sdt1=s, ten_hs=ten_hs, ph1='Phụ huynh của ' + ten_hs, ma_lop='4M1', tinh_trang='Đang học', khoi='4')
        w.append([d[k] for k, _ in cot])
    return luu(wb, '1_CAC_LOP_26-27_GIA.xlsx')


# ---------------------------------------------------------------- File 4: Học phí
def file_hoc_phi(hs, dang_hoc_sdt):
    wb = Workbook()
    ws = wb.active
    ws.title = 'Thông tin HS'
    cot = tieu_de_mau('HOC_PHI')
    ws.append([t for _, t in cot])
    for s, ten in hs:
        d = dict(sdt=s, ten_hs=ten, con_phai_tt=1500, hoc_phi_con_du=0)
        ws.append([d.get(k, '') for k, _ in cot])
    # Tab «3. Đang học» của file Học phí (file thật): tiêu đề dòng 1, dòng 2 là «x», dữ liệu từ dòng 3.
    w = wb.create_sheet('3. Đang học')
    w.append(['Họ tên', 'Khối', 'SĐT(1)', 'SĐT(2)', 'Môn', 'Loại lớp'])
    w.append(['x'] * 6)
    for s, ten in dang_hoc_sdt:
        w.append([ten, '4', s, '', 'TOÁN', 'LỚP CHUNG'])
    return luu(wb, '4_HOC_PHI_GIA.xlsx')


# ---------------------------------------------------------------- File 2: Lead MKT (tiêu đề ở dòng 3)
MKT_HEAD = ['Ngày', 'Time', 'Họ và tên HS', 'Lớp', 'Trường', 'SĐT HS', 'Họ và tên PH', 'SĐT PH', 'Địa chỉ ', 'Địa chỉ', 'Nhu cầu KH', 'Nguồn',
            'Cơ sở', 'Người call', 'Người phụ trách', 'Tình trạng', 'Column 31', 'Số điều chuyển', 'Ngày điều chuyển', 'Note Marketing',
            'Liên hệ Lần 1', 'Note TVTS', 'Column 30', 'Column 29', 'Liên hệ lần 2', 'Liên hệ Lần 3', 'Chi tiết', 'Valid']


def mkt_dong(ngay_v, hs, lop, sdt_ph, ph, nguon, co_so, nguoi, tinh_trang, note='', sdt_hs=''):
    r = {h: '' for h in MKT_HEAD}
    r.update({'Ngày': ngay_v, 'Time': '09:30', 'Họ và tên HS': hs, 'Lớp': lop, 'Trường': 'Trường Mẫu', 'SĐT HS': sdt_hs, 'Họ và tên PH': ph,
              'SĐT PH': sdt_ph, 'Nhu cầu KH': 'Học thêm', 'Nguồn': nguon, 'Cơ sở': co_so, 'Người phụ trách': nguoi, 'Tình trạng': tinh_trang,
              'Note Marketing': note, 'Valid': 'TRUE'})
    return r


def file_mkt(ca):
    wb = Workbook()
    wb.remove(wb.active)
    tabs = {}
    for t in list(range(1, 13)):
        tabs[t] = wb.create_sheet('Lead MKT T%d-2026' % t)
    cu = wb.create_sheet('Lead MKT T12-2025')
    la1 = wb.create_sheet('Lead MKT Ebook 2026')
    la2 = wb.create_sheet('Lead MKT Học miễn phí 2026')
    # Tab ngoài mẫu «Lead MKT T*-2026» của file thật (Báo cáo, Chi tiết, Lead Workshop): có SĐT nhưng KHÔNG được đọc.
    ngoai = [wb.create_sheet(t) for t in ('Báo cáo Lead MKT T1-2026', 'Chi tiết Lead MKT T1-2026', 'Lead Workshop T3-2026')]
    for w in list(tabs.values()) + [cu, la1, la2] + ngoai:
        w.append(['LƯU Ý: dữ liệu GIẢ để thử công cụ gom'])
        w.append([])
        w.append([''] + MKT_HEAD)
    for thang, r in ca:
        w = tabs.get(thang) if isinstance(thang, int) else {'T12-2025': cu, 'Ebook': la1, 'MienPhi': la2}[thang]
        w.append(['Tên người (bỏ qua)'] + [r[h] for h in MKT_HEAD])
    for i, w in enumerate(ngoai):
        w.append(['Tên người (bỏ qua)'] + [mkt_dong(3, 'Em Ngoài mẫu', '6', '09000009%02d' % (90 + i), 'PH Ngoài mẫu', 'Page T9', 'HMT4', '', 'Chốt')[h] for h in MKT_HEAD])
    return luu(wb, '2_LEAD_MKT_GIA.xlsx')


# ---------------------------------------------------------------- File 3: Hẹn test
HEN_OFF = ['Thứ', 'Ngày', 'Giờ', 'Họ và tên con', 'Lớp ', 'Trường ', 'Phụ huynh', 'SĐT ', 'Nguồn', 'Điểm test', 'Người tư vấn', 'Tình trạng', 'Note', 'GV trực chấm test', 'ID test']
HEN_2526 = ['Thứ', 'Ngày', 'Giờ', 'Họ và tên con', 'Lớp ', 'Trường ', 'Phụ huynh', 'SĐT ', 'Nguồn', 'Điểm test', 'Người hẹn', 'Người tư vấn', 'Tình trạng', 'Chi tiết', 'GV trực chấm test']
HEN_Q34 = ['Thứ', 'Ngày', 'Giờ', 'Họ và tên con', 'Lớp ', 'Trường ', 'Phụ huynh', 'SĐT ', 'Nguồn', 'Điểm test', 'Người tư vấn', 'Tình trạng', 'Call sale ', 'GV trực chấm test']


def so_mat_0(x):
    """Sheet làm mất số 0 đầu: SĐT 10 số thành ô số 9 chữ số (file thật)."""
    return int(x) if isinstance(x, str) and x.isdigit() and x.startswith('0') else x


def file_hen_test(off, onl, t2526, q34):
    wb = Workbook()
    ws = wb.active
    ws.title = '2026 - OFF'
    ws.append(HEN_OFF)
    ws.append([])  # dòng 2 trống như file thật, dữ liệu từ dòng 3
    for r in off:  # ngay, gio, con, lop, ph, sdt, nguon, diem, nguoi, tinh_trang, note
        ws.append(['T4', r[0], r[1], r[2], r[3], 'Trường Mẫu', r[4], so_mat_0(r[5]), r[6], r[7], r[8], r[9], r[10], 'Giáo viên Mẫu', ''])
    w2 = wb.create_sheet('2026 - ONL')
    w2.append(HEN_OFF)
    w2.append([])
    # tiêu đề giống OFF, nhưng dữ liệu KHÔNG có cột «Người tư vấn» (lệch cột)
    for r in onl:
        w2.append(['T4', r[0], r[1], r[2], r[3], 'Trường Mẫu', r[4], so_mat_0(r[5]), r[6], r[7], r[9], r[10], 'Giáo viên Mẫu'])
    w3 = wb.create_sheet('HMT4.Hẹn test (25-26)')
    w3.append(HEN_2526)
    w3.append([])
    for r in t2526:
        w3.append(['T4', r[0], r[1], r[2], r[3], 'Trường Mẫu', r[4], so_mat_0(r[5]), r[6], r[7], 'Người hẹn Mẫu', r[8], r[9], r[10], 'Giáo viên Mẫu'])
    w4 = wb.create_sheet('Quý 3- 4.2025')
    w4.append(HEN_Q34)
    w4.append([])
    for r in q34:
        w4.append(['T4', r[0], r[1], r[2], r[3], 'Trường Mẫu', r[4], so_mat_0(r[5]), r[6], r[7], r[8], r[9], '', 'Giáo viên Mẫu'])
    # Bên phải có bảng báo cáo: KHÔNG được đọc.
    ws['R1'] = 'BÁO CÁO TỈ LỆ'
    ws['R2'] = 'Tỷ lệ nguồn'
    return luu(wb, '3_HEN_TEST_GIA.xlsx')


def main():
    mo = {}  # tên ca → SĐT, để ghi mô tả
    ca_mkt = []
    # (tháng, dòng). Ngày chỉ có số (ngày) hoặc d/m/yy hoặc ngày thật.
    s = sdt(); mo['MKT 2 tháng cùng SĐT: T1 Tiềm năng, T3 Chốt (không là học sinh → L8/L8D)'] = s
    ca_mkt += [(1, mkt_dong(5, 'Em Mẫu A', '6', s, 'PH Mẫu A', 'Page T9', 'HMT4', TUYET, 'Tiềm năng LV1')),
               (3, mkt_dong(20, 'Em Mẫu A', '6', s, 'PH Mẫu A', 'Page T9', 'HMT4', '', 'Chốt'))]
    s = sdt(); mo['SĐT 9 số (thiếu số 0 đầu), người cũ → quản lý'] = s
    ca_mkt.append((1, mkt_dong(7, 'Em Mẫu B', '7', s[1:], 'PH Mẫu B', 'TNC', 'HMT4', CU1, 'Tiềm năng LV1')))
    s = sdt(); mo['Nguồn ACE'] = s
    ca_mkt.append((2, mkt_dong(9, 'Em Mẫu C', '8', s, 'PH Mẫu C', 'ACE', 'HMT4', AN, 'Tiềm năng LV2')))
    s = sdt(); mo['Nguồn HSC, ngày dạng d/m/yy'] = s
    ca_mkt.append((2, mkt_dong('11/2/26', 'Em Mẫu D', '9', s, 'PH Mẫu D', 'HSC', 'HMT4', TUYET, 'Tiềm năng LV1')))
    s = sdt(); mo['Nguồn Lạnh'] = s
    ca_mkt.append((4, mkt_dong(3, 'Em Mẫu E', '6', s, 'PH Mẫu E', 'Lạnh', 'HMT4', AN, 'Không nghe máy')))
    s = sdt(); mo['Nguồn Chuyển ngang (QUY_DOI mẫu → Marketing|Transfer|Sibling Transfer)'] = s
    ca_mkt.append((4, mkt_dong(8, 'Em Mẫu F', '7', s, 'PH Mẫu F', 'Chuyển ngang', 'HMT4', TUYET, 'Tiềm năng LV1')))
    s = sdt(); mo['Nguồn lạ chưa có quy đổi (nguồn để trống + Cần người xem)'] = s
    ca_mkt.append((4, mkt_dong(9, 'Em Mẫu F2', '7', s, 'PH Mẫu F2', 'Nguồn lạ Mẫu', 'HMT4', TUYET, 'Tiềm năng LV1')))
    s = sdt(); mo['Nguồn PH/HS GT'] = s
    ca_mkt.append((5, mkt_dong(12, 'Em Mẫu G', '6', s, 'PH Mẫu G', 'PH/HS GT', 'HMT4', AN, 'Tiềm năng LV1')))
    s = sdt(); mo['Dòng Cơ sở = ONLINE (không tự gán)'] = s
    ca_mkt.append((5, mkt_dong(14, 'Em Mẫu H', '7', s, 'PH Mẫu H', 'Page T9', 'ONLINE', TUYET, 'Tiềm năng LV1')))
    s = sdt(); mo['Dòng của cơ sở khác (HMT1)'] = s
    ca_mkt.append((5, mkt_dong(15, 'Em Mẫu I', '8', s, 'PH Mẫu I', 'Page T9', 'HMT1', TUYET, 'Tiềm năng LV1')))
    mo['Dòng thiếu SĐT (MKT)'] = '(trống)'
    ca_mkt.append((6, mkt_dong(2, 'Em Mẫu J', '6', '', 'PH Mẫu J', 'Page T9', 'HMT4', TUYET, 'Tiềm năng LV1')))
    s_hs1 = sdt(); mo['SĐT đã là học sinh (tab «1. Thông tin HS») → loại'] = s_hs1
    ca_mkt.append((6, mkt_dong(4, 'Em Mẫu K', '6', s_hs1, 'PH Mẫu K', 'Page T9', 'HMT4', AN, 'Chốt')))
    s_hs2 = sdt(); mo['SĐT đã là học sinh (tab «3. Đang học» của file Học phí) → loại'] = s_hs2
    ca_mkt.append((6, mkt_dong(6, 'Em Mẫu L', '7', s_hs2, 'PH Mẫu L', 'Page T9', 'HMT4', AN, 'Tiềm năng LV1')))
    s = sdt(); mo['Dòng MKT năm 2025 (tab T12-2025, không đọc)'] = s
    ca_mkt.append(('T12-2025', mkt_dong(20, 'Em Mẫu M', '6', s, 'PH Mẫu M', 'Page T9', 'HMT4', TUYET, 'Tiềm năng LV1')))
    s = sdt(); mo['Tab lạ Ebook (không đọc)'] = s
    ca_mkt.append(('Ebook', mkt_dong(3, 'Em Mẫu N', '6', s, 'PH Mẫu N', 'Page T9', 'HMT4', TUYET, 'Tiềm năng LV1')))
    s_chung = sdt(); mo['Trùng SĐT giữa MKT (T2) và Hẹn test (OFF, mới hơn)'] = s_chung
    ca_mkt.append((2, mkt_dong(16, 'Em Mẫu O', '6', s_chung, 'PH Mẫu O', 'Page T9', 'HMT4', AN, 'Tiềm năng LV1')))
    s_chung2 = sdt(); mo['Trùng SĐT: Hẹn test (OFF, cũ) rồi MKT T5 mới nhất'] = s_chung2
    ca_mkt.append((5, mkt_dong(21, 'Em Mẫu P', '6', s_chung2, 'PH Mẫu P', 'Page T9', 'HMT4', '', 'Tiềm năng LV1')))
    s = sdt(); mo['Dòng MKT trước tu_ngay (ngày thật 15/12/2025 ở tab 2026)'] = s
    ca_mkt.append((1, mkt_dong('15/12/2025', 'Em Mẫu Q', '6', s, 'PH Mẫu Q', 'Page T9', 'HMT4', TUYET, 'Tiềm năng LV1')))
    s = sdt(); mo['Dòng MKT: cột Valid = FALSE'] = s
    r = mkt_dong(18, 'Em Mẫu R', '6', s, 'PH Mẫu R', 'Page T9', 'HMT4', TUYET, 'Tiềm năng LV1')
    r['Valid'] = 'FALSE'
    ca_mkt.append((7, r))
    # ---- Hẹn test: ngay, gio, con, lop, ph, sdt, nguon, diem, nguoi, tinh_trang, note
    off = [
        ('20/2/26', '17h30', 'Em Mẫu O', '6', 'PH Mẫu O', s_chung, 'Page T9', '8,5', TUYET, 'Đã test', ''),
        ('20/2/26', '17h30', 'Em Mẫu O', '6', 'PH Mẫu O', s_chung, 'Page T9', '8,5', TUYET, 'Đã test', 'dòng trùng cùng ngày'),
    ]
    s_chi_test = sdt(); mo['Cơ hội CHỈ có dòng Hẹn test (không có MKT)'] = s_chi_test
    off.append(('10/3/26', '18h', 'Em Mẫu S', '7', 'PH Mẫu S', s_chi_test, 'Page T9', '', AN, 'Đã test', ''))
    mo['Dòng Hẹn test thiếu SĐT'] = '(trống)'
    off.append(('12/3/26', '18h', 'Em Mẫu T', '7', 'PH Mẫu T', '', 'Page T9', '', AN, 'Hẹn test', ''))
    s = sdt(); mo['Hẹn test Hủy'] = s
    off.append(('15/3/26', '19h', 'Em Mẫu U', '8', 'PH Mẫu U', s, 'ACE', '', TUYET, 'Hủy test', ''))
    off.append(('18/3/26', '16h -16h30', 'Em Mẫu K', '6', 'PH Mẫu K', s_hs1, 'Page T9', '7', TUYET, 'Đã test', 'em đã là học sinh → loại'))
    off.append(('2/4/26', '18h', 'Em Mẫu P', '6', 'PH Mẫu P', s_chung2, 'Page T9', '', CU2, 'Đã test', ''))
    off[-1] = ('2/4/26', '18h', 'Em Mẫu P', '6', 'PH Mẫu P', s_chung2, 'Page T9', '', CU2, 'Đã test', '')
    onl = [('22/4/26', '19h', 'Em Mẫu V', '9', 'PH Mẫu V', sdt(), 'Page T9', '', '', 'Đã test', 'ONL lệch cột')]
    onl.append(('25/4/26', '19h30', 'Em Mẫu W', '9', 'PH Mẫu W', sdt(), 'Page T9', '7', '', 'Hẹn test', 'ONL lệch cột 2'))
    mo['Hẹn test ONL lệch cột (không có Người tư vấn)'] = onl[0][5]
    t2526 = [('5/12/25', '18h', 'Em Mẫu X', '6', 'PH Mẫu X', sdt(), 'Page T9', '', TUYET, 'Đã test', 'trước tu_ngay')]
    q34 = [('15/9', '18h', 'Em Mẫu Y', '6', 'PH Mẫu Y', sdt(), 'Page T9', '', AN, 'Đã test')]
    mo['Hẹn test năm 2025 (tab HMT4.Hẹn test (25-26) và Quý 3- 4.2025: trước tu_ngay)'] = '%s, %s' % (t2526[0][5], q34[0][5])

    p1 = file_cac_lop([(s_hs1, 'Em Mẫu K'), (sdt(), 'Em Mẫu Z1')])
    p4 = file_hoc_phi([(s_hs1, 'Em Mẫu K'), (s_hs2, 'Em Mẫu L')], [(s_hs2, 'Em Mẫu L'), (sdt(), 'Em Mẫu Z2')])
    p2 = file_mkt(ca_mkt)
    p3 = file_hen_test(off, onl, t2526, q34)
    md = os.path.join(RA, 'MO-TA-CA-KHO.md')
    with open(md, 'w', encoding='utf-8') as f:
        f.write('# Bộ dữ liệu GIẢ thử công cụ gom CS4 Phase 1\n\nTất cả tên, SĐT là bịa (0900000xxx). Cấu hình thử: CS4, ten_goi = HMT4, phase = 1, tu_ngay = 2026-01-01.\n\n')
        f.write('Các file: ' + ', '.join(os.path.basename(p) for p in (p1, p2, p3, p4)) + '\n\n| Ca khó | SĐT |\n|---|---|\n')
        for k, v in mo.items():
            f.write('| %s | %s |\n' % (k, v))
        f.write('\nGợi ý QUY_DOI để thử: NHAN_VIEN «%s», «%s» → *; «%s» → tu_van_mot; «%s» → tu_van_hai. CO_HOI: Tiềm năng LV1 → L4|L4A, Tiềm năng LV2 → L5, Chốt → L8, Không nghe máy → L2 (anh sửa theo thực tế).\n' % (CU1, CU2, TUYET, AN))
    with open(md, 'a', encoding='utf-8') as f:
        f.write('\nKhuôn như file thật (14/12): MKT tiêu đề dòng 3, dữ liệu từ dòng 4; Hẹn test tiêu đề dòng 1, dòng 2 trống, dữ liệu từ dòng 3, SĐT là ô số mất số 0; LỊCH LỚP và Thông tin HS tiêu đề dòng 1, dòng 2 ghi chú, dữ liệu từ dòng 3. Dòng Valid = FALSE (tab T7) không tạo cơ hội. Tab ngoài mẫu (Báo cáo, Chi tiết, Lead Workshop) có SĐT 09000009xx: phải KHÔNG có trong kết quả.\n')
    print('Đã ghi vào', RA)
    for p in (p1, p2, p3, p4, md):
        print(' -', os.path.basename(p))


if __name__ == '__main__':
    main()
