import 'sw_cache_stub.dart' if (dart.library.js_interop) 'sw_cache_web.dart' as impl;

/// Clear the PWA service worker cache. No-op off the web.
void clearServiceWorkerCache() => impl.clearServiceWorkerCache();
