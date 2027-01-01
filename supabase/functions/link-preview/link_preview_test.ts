// اختبارات الأجزاء النقية من دالة link-preview.
//   deno test supabase/functions/link-preview/link_preview_test.ts
import { assertEquals, assert } from "jsr:@std/assert@1";
import {
  hostnameIsBlocked,
  ipv4IsBlocked,
  ipv6IsBlocked,
  normalizeUrl,
  parseIpv4,
  parsePreview,
} from "./link_preview.ts";

Deno.test("تنضيف اللينك: http/https بس", () => {
  assertEquals(normalizeUrl("https://example.com/a/"), "https://example.com/a");
  assertEquals(normalizeUrl("https://Example.com/a#x"), "https://example.com/a");
  assertEquals(normalizeUrl("ftp://example.com/a"), null);
  assertEquals(normalizeUrl("javascript:alert(1)"), null);
  assertEquals(normalizeUrl("https://user:pass@example.com/a"), null);
  assertEquals(normalizeUrl(""), null);
});

Deno.test("العناوين الخاصة في IPv4", () => {
  for (const ip of ["127.0.0.1", "10.1.2.3", "172.16.0.1", "172.31.255.255", "192.168.1.1", "169.254.169.254", "0.0.0.0", "100.64.0.1"]) {
    const octets = parseIpv4(ip);
    assert(octets !== null, ip);
    assertEquals(ipv4IsBlocked(octets!), true, ip);
  }
  for (const ip of ["8.8.8.8", "1.1.1.1", "172.32.0.1", "93.184.216.34"]) {
    const octets = parseIpv4(ip);
    assert(octets !== null, ip);
    assertEquals(ipv4IsBlocked(octets!), false, ip);
  }
});

Deno.test("العناوين الخاصة في IPv6", () => {
  for (const ip of ["::1", "::", "fc00::1", "fd12:3456::1", "fe80::1", "::ffff:127.0.0.1", "::ffff:10.0.0.5"]) {
    assertEquals(ipv6IsBlocked(ip), true, ip);
  }
  for (const ip of ["2001:4860:4860::8888", "2a00:1450:4001::200e"]) {
    assertEquals(ipv6IsBlocked(ip), false, ip);
  }
});

Deno.test("أسماء داخلية معروفة", () => {
  for (const host of ["localhost", "app.localhost", "printer.local", "db.internal", "router.home.arpa"]) {
    assertEquals(hostnameIsBlocked(host), true, host);
  }
  assertEquals(hostnameIsBlocked("example.com"), false);
});

Deno.test("قراءة الـ Open Graph", () => {
  const html = `<!doctype html><html><head>
    <title>عنوان الصفحة</title>
    <meta property="og:title" content="عنوان الأوبن جراف &amp; كمان" />
    <meta property="og:description" content="وصف   فيه مسافات كتير" />
    <meta property="og:site_name" content="مثال" />
    <meta property="og:image" content="/img/cover.png" />
  </head><body></body></html>`;
  const preview = parsePreview(html, "https://example.com/post/1");
  assertEquals(preview.title, "عنوان الأوبن جراف & كمان");
  assertEquals(preview.description, "وصف فيه مسافات كتير");
  assertEquals(preview.site_name, "مثال");
  assertEquals(preview.image, "https://example.com/img/cover.png");
});

Deno.test("من غير أوبن جراف بنرجع للعنوان والوصف العاديين", () => {
  const html = `<html><head><title>  عنوان عادي </title>
    <meta name="description" content="وصف عادي"></head></html>`;
  const preview = parsePreview(html, "https://www.example.com/x");
  assertEquals(preview.title, "عنوان عادي");
  assertEquals(preview.description, "وصف عادي");
  assertEquals(preview.site_name, "example.com");
  assertEquals(preview.image, null);
});

Deno.test("صفحة من غير أي بيانات بترجع معاينة فاضية", () => {
  const preview = parsePreview("<html><body>مفيش حاجة</body></html>", "https://example.com/");
  assertEquals(preview.title, null);
  assertEquals(preview.description, null);
  assertEquals(preview.image, null);
});
