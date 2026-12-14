/**
 * HMT · Bộ gửi email đặt mật khẩu (Web app của Apps Script). Thẻ A-1512-MAIL-GAS.
 *
 * Làm gì: nhận POST từ Supabase (Edge Function), gửi email đặt mật khẩu tới người dùng mới bằng MailApp.
 * Ai gọi: CHỈ Edge Function của HMT, ký HMAC bằng khoá bí mật. Web app là địa chỉ công khai, nên KHÔNG ký đúng = công cụ giả danh HMT.
 *
 * Đầu vào (JSON): { items_raw, expires_hours, ts, nonce, sig }; items_raw là CHUỖI JSON của [{ email, name, link }] (tối đa MAX_ITEMS);
 *   ts = mili giây từ 1970; nonce = chuỗi ngẫu nhiên dùng một lần; sig = hex HMAC-SHA256(khoá, ts.nonce.items_raw.expires_hours).
 * Kết quả (JSON): { ok, sent, failed, failed_index?, error? }  — error là mã: SIG, BODY, QUOTA, LINK, EMAIL, MAIL;
 * failed_index: vị trí (từ 0) của các dòng gửi lỗi trong items, KHÔNG trả email, để bên gọi biết ai chưa nhận.
 *
 * Luật bảo mật:
 *  - Khoá nằm ở Script Properties HMT_MAIL_KEY, chữ ký so thời gian cố định; sai chữ ký, lệch giờ, nonce lặp: không làm gì, một mã SIG chung.
 *  - Liên kết phải bắt đầu bằng một tiền tố cho phép (Script Properties HMT_LINK_PREFIXES, cách nhau dấu phẩy): chặn việc dùng
 *    bộ gửi này để chèn liên kết lừa đảo dù khoá bị lộ.
 *  - KHÔNG ghi nội dung lời gọi vào nhật ký (không email, tên, liên kết, khoá). Nhật ký chỉ có: số người, giờ, kết quả.
 */
var MAX_ITEMS = 50;
var MAX_SKEW_MS = 5 * 60 * 1000;
var NONCE_TTL_SECONDS = 600;
var DEFAULT_EXPIRES_HOURS = 24;
var MAX_EXPIRES_HOURS = 168;
var EMAIL_RE = /^[^\s@<>()"',;:\\]+@[^\s@<>()"',;:\\]+\.[^\s@<>()"',;:\\]+$/;

function doPost(e) {
  var props = PropertiesService.getScriptProperties();
  var body;
  try {
    body = JSON.parse((e && e.postData && e.postData.contents) || '');
  } catch (err) {
    return reply_({ ok: false, sent: 0, failed: 0, error: 'BODY' });
  }
  // Ký HMAC (thỏa thuận với code-c 15/12): thân {items_raw, expires_hours, ts, nonce, sig}; không còn khoá trần trong thân.
  // sig = hex HMAC-SHA256(HMT_MAIL_KEY, ts + "." + nonce + "." + items_raw + "." + expires_hours). Ký trên CHÍNH chuỗi items_raw
  // nhận được (không ký lại JSON đã parse) để hai bên cùng một chuỗi.
  if (!body || typeof body !== 'object' || !signatureOk_(body, props.getProperty('HMT_MAIL_KEY'))) {
    return fail_('SIG');
  }
  // Chống phát lại: lệch giờ quá 5 phút hoặc nonce đã thấy trong 10 phút thì từ chối.
  if (Math.abs(Date.now() - Number(body.ts)) > MAX_SKEW_MS) return fail_('SIG');
  var cache = CacheService.getScriptCache();
  var nonceKey = 'n:' + String(body.nonce);
  if (cache.get(nonceKey)) return fail_('SIG');
  cache.put(nonceKey, '1', NONCE_TTL_SECONDS);
  var items;
  try {
    items = JSON.parse(String(body.items_raw));
  } catch (err3) {
    return reply_({ ok: false, sent: 0, failed: 0, error: 'BODY' });
  }
  if (!Array.isArray(items) || items.length === 0 || items.length > MAX_ITEMS) {
    return reply_({ ok: false, sent: 0, failed: 0, error: 'BODY' });
  }
  var hours = Number(body.expires_hours || DEFAULT_EXPIRES_HOURS);
  if (!(hours >= 1 && hours <= MAX_EXPIRES_HOURS)) hours = DEFAULT_EXPIRES_HOURS;
  var prefixes = String(props.getProperty('HMT_LINK_PREFIXES') || '')
    .split(',')
    .map(function (p) {
      return p.trim();
    })
    .filter(function (p) {
      return p !== '';
    });

  // Soát hết trước khi gửi: một dòng sai thì không gửi ai (tránh gửi dở rồi không biết ai đã nhận).
  for (var i = 0; i < items.length; i++) {
    var it = items[i] || {};
    if (!EMAIL_RE.test(String(it.email || ''))) return fail_('EMAIL');
    if (!linkAllowed_(String(it.link || ''), prefixes)) return fail_('LINK');
  }
  if (MailApp.getRemainingDailyQuota() < items.length) return fail_('QUOTA');

  var sent = 0;
  var failed = 0;
  var failedIndex = [];
  // noReply chỉ dùng được với Google Workspace; Gmail thường mà bật thì MailApp báo lỗi. Mặc định TẮT (Script Property HMT_NO_REPLY=1 để bật).
  var noReply = props.getProperty('HMT_NO_REPLY') === '1';
  for (var j = 0; j < items.length; j++) {
    try {
      var mail = buildMail_(String(items[j].name || ''), String(items[j].link), hours);
      var options = {
        to: String(items[j].email),
        subject: mail.subject,
        body: mail.text,
        htmlBody: mail.html,
        name: 'HMT',
      };
      if (noReply) options.noReply = true;
      MailApp.sendEmail(options);
      sent++;
    } catch (err2) {
      failed++;
      failedIndex.push(j);
    }
  }
  log_(sent, failed === 0 ? 'OK' : 'MAIL');
  return reply_({
    ok: failed === 0,
    sent: sent,
    failed: failed,
    failed_index: failed === 0 ? undefined : failedIndex,
    error: failed === 0 ? undefined : 'MAIL',
  });
}

/** Chỉ cho liên kết https bắt đầu bằng tiền tố đã khai; chưa khai tiền tố nào thì từ chối hết (an toàn mặc định). */
function linkAllowed_(link, prefixes) {
  if (link.indexOf('https://') !== 0 || /[\s"'<>]/.test(link)) return false;
  for (var i = 0; i < prefixes.length; i++) if (link.indexOf(prefixes[i]) === 0) return true;
  return false;
}

/** Kiểm chữ ký HMAC-SHA256 hex của lời gọi. Khoá chưa đặt hoặc thiếu trường thì luôn sai. */
function signatureOk_(body, key) {
  if (!key || !body.items_raw || !body.ts || !body.nonce || !body.sig) return false;
  var message = [
    String(body.ts),
    String(body.nonce),
    String(body.items_raw),
    String(body.expires_hours),
  ].join('.');
  // Nói rõ UTF-8 cho cả nội dung lẫn khoá: tên có dấu phải ký cùng chuỗi byte với phía Edge (WebCrypto luôn UTF-8).
  var bytes = Utilities.computeHmacSha256Signature(message, key, Utilities.Charset.UTF_8);
  var hex = bytes
    .map(function (b) {
      return ((b < 0 ? b + 256 : b) + 256).toString(16).slice(1);
    })
    .join('');
  return sameSecret_(String(body.sig).toLowerCase(), hex);
}

/** So hai chuỗi trong thời gian không phụ thuộc vị trí khác nhau đầu tiên. Khoá chưa đặt thì luôn sai. */
function sameSecret_(given, expected) {
  if (!expected) return false;
  var diff = given.length === expected.length ? 0 : 1;
  var n = Math.max(given.length, expected.length);
  for (var i = 0; i < n; i++) diff |= (given.charCodeAt(i) || 0) ^ (expected.charCodeAt(i) || 0);
  return diff === 0;
}

function escapeHtml_(s) {
  return s
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;');
}

/** Email tiếng Việt gọn: chào tên, đây là tài khoản HMT, liên kết đặt mật khẩu, hạn, «không phải bạn thì bỏ qua». */
function buildMail_(name, link, hours) {
  var who = name.trim().slice(0, 80) || 'bạn';
  var expiry = 'Liên kết hết hạn sau ' + hours + ' giờ.';
  var text =
    'Chào ' +
    who +
    ',\n\n' +
    'HMT vừa tạo tài khoản cho bạn. Bấm vào liên kết dưới đây để đặt mật khẩu:\n' +
    link +
    '\n\n' +
    expiry +
    '\nNếu không phải bạn, hãy bỏ qua thư này.\n\nHMT';
  var html =
    '<p>Chào ' +
    escapeHtml_(who) +
    ',</p>' +
    '<p>HMT vừa tạo tài khoản cho bạn. Bấm vào nút dưới đây để đặt mật khẩu:</p>' +
    '<p><a href="' +
    escapeHtml_(link) +
    '" style="background:#EF6925;color:#fff;padding:10px 18px;border-radius:6px;text-decoration:none">Đặt mật khẩu</a></p>' +
    '<p>' +
    expiry +
    '<br>Nếu không phải bạn, hãy bỏ qua thư này.</p><p>HMT</p>';
  return { subject: 'HMT: đặt mật khẩu cho tài khoản của bạn', text: text, html: html };
}

function fail_(code) {
  log_(0, code);
  return reply_({ ok: false, sent: 0, failed: 0, error: code });
}

/** Nhật ký chỉ: số người, giờ, kết quả. Không ghi bất cứ thứ gì từ nội dung lời gọi. */
function log_(count, result) {
  console.log(
    'gui-email ' + new Date().toISOString() + ' so_nguoi=' + count + ' ket_qua=' + result,
  );
}

function reply_(obj) {
  return ContentService.createTextOutput(JSON.stringify(obj)).setMimeType(
    ContentService.MimeType.JSON,
  );
}
