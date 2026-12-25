// Shared media limits and object-key rules.
//
// One table, one source of truth. The upload gate (media-upload-url) and the
// post-upload check (media-verify) must agree on the limit for a given file:
// before this file existed the upload used per-type limits while verify applied
// one flat 150MB ceiling to everything, so a 149MB "text/plain" passed both.
//
// The limit is keyed by mime type; verify only knows the object key, so it goes
// through the extension map to the same number.

export const MB = 1024 * 1024;

export const IMAGE_MAX = 200 * MB;
export const AUDIO_MAX = 25 * MB;
export const DOC_MAX = 50 * MB;
export const TEXT_MAX = 5 * MB;
export const VIDEO_MAX = 150 * MB;

/// Widest limit we accept anywhere. Used only when verify sees an extension it
/// does not know (legacy objects written before the map covered everything).
export const UNKNOWN_MAX = VIDEO_MAX;

export const LIMITS = new Map<string, number>([
  ["image/jpeg", IMAGE_MAX],
  ["image/png", IMAGE_MAX],
  ["image/webp", IMAGE_MAX],
  ["image/gif", IMAGE_MAX],
  ["audio/mp4", AUDIO_MAX],
  ["audio/aac", AUDIO_MAX],
  ["audio/ogg", AUDIO_MAX],
  ["audio/mpeg", AUDIO_MAX],
  ["application/pdf", DOC_MAX],
  ["application/msword", DOC_MAX],
  ["application/vnd.openxmlformats-officedocument.wordprocessingml.document", DOC_MAX],
  ["application/vnd.openxmlformats-officedocument.spreadsheetml.sheet", DOC_MAX],
  ["text/plain", TEXT_MAX],
  ["video/mp4", VIDEO_MAX],
  ["video/quicktime", VIDEO_MAX],
  ["video/x-m4v", VIDEO_MAX],
  ["video/webm", VIDEO_MAX],
]);

export const BY_EXT = new Map<string, string>([
  ["jpg", "image/jpeg"], ["jpeg", "image/jpeg"], ["png", "image/png"], ["webp", "image/webp"],
  ["gif", "image/gif"],
  ["m4a", "audio/mp4"], ["aac", "audio/aac"], ["ogg", "audio/ogg"], ["mp3", "audio/mpeg"],
  ["pdf", "application/pdf"], ["doc", "application/msword"],
  ["docx", "application/vnd.openxmlformats-officedocument.wordprocessingml.document"],
  ["xlsx", "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet"],
  ["txt", "text/plain"],
  ["mp4", "video/mp4"], ["mov", "video/quicktime"], ["m4v", "video/x-m4v"], ["webm", "video/webm"],
]);

/// Byte limit for a declared mime type, or null when the type is not allowed.
export function limitForMime(mime: string): number | null {
  return LIMITS.get(mime.toLowerCase()) ?? null;
}

/// Byte limit for an object key's extension, or null when the extension is unknown.
export function limitForExt(ext: string): number | null {
  const mime = BY_EXT.get(ext.toLowerCase());
  if (!mime) return null;
  return LIMITS.get(mime) ?? null;
}

/// الامتداد من آخر نقطة بس. `split(".").pop()` كان بيرجّع الاسم نفسه لما مفيش
/// نقطة ("mp4" → "mp4"، يعني ملف اسمه mp4 كان بيتحسب فيديو)، و"file." كان
/// بيرجّع "". نقطة في الأول (ملف مخفي) مش امتداد.
export function extOf(fileName: string): string {
  const dot = fileName.lastIndexOf(".");
  if (dot <= 0 || dot === fileName.length - 1) return "";
  return fileName.slice(dot + 1).toLowerCase();
}

// `?` and `#` would end the path early inside a signed URL, `%` would make a
// second decoding round ambiguous, `\` and control characters never belong in a
// key, and a `..`/`.` segment lets one object key address another prefix.
const FORBIDDEN = /[?#%\\\u0000-\u001f\u007f]/;

export type PathCheck = { ok: true; path: string } | { ok: false; reason: string };

export function safeKeyPath(raw: unknown): PathCheck {
  // المدخل بييجي من JSON، يعني ممكن يكون رقم أو أوبجكت: `123.replace` كان بيرمي
  // استثناء غير متوقع → 500 بدل 400.
  if (raw === undefined || raw === null) return { ok: false, reason: "empty" };
  if (typeof raw !== "string") return { ok: false, reason: "bad_type" };
  const path = raw.replace(/^\/+/, "");
  if (!path) return { ok: false, reason: "empty" };
  if (path.length > 512) return { ok: false, reason: "too_long" };
  if (FORBIDDEN.test(path)) return { ok: false, reason: "forbidden_char" };
  for (const segment of path.split("/")) {
    if (!segment) return { ok: false, reason: "empty_segment" };
    if (segment === "." || segment === "..") return { ok: false, reason: "dot_segment" };
  }
  return { ok: true, path };
}
