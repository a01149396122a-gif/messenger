import 'dart:math' as math;
import 'dart:ui';

/// طبقة تفاصيل داخلية لأيقونة نقشة.
///
/// أيقونات المكتبات (24×24) بسيطة: مسار واحد قصير لكل شكل، فطول المسار لكل
/// وحدة مساحة أقل من رسومات واتساب بحوالي ٢٫٣ مرة. الطبقة دي بتضيف محيطاً
/// متداخلاً وخطوط تظليل مقصوصة داخل المساحات الكبيرة، فطول المسار يتضاعف من
/// غير ما الشكل يتحول لبقعة — وده اللي بيسمح بسُمك خط رفيع (1dp زي واتساب)
/// مع تغطية ٢٥٪.
class DoodleIcon {
  const DoodleIcon({required this.base, required this.detail});

  final Path base;
  final Path detail;
}

class DoodleDetailBuilder {
  const DoodleDetailBuilder({
    this.targetMultiplier = 3.1,
    this.sampleStep = 1.2,
    this.insetDist = 1.7,
    this.minInsetArea = 6.0,
    this.minHatchArea = 12.0,
    this.hatchSpacing = 2.2,
    this.hatchTrim = 1.0,
  });

  final double targetMultiplier;
  final double sampleStep;
  final double insetDist;
  final double minInsetArea;
  final double minHatchArea;
  final double hatchSpacing;
  final double hatchTrim;

  DoodleIcon build(Path source) {
    final Path detail = Path();
    double baseLen = 0;
    final List<_Contour> closed = <_Contour>[];

    for (final PathMetric m in source.computeMetrics()) {
      baseLen += m.length;
      // الأيقونات في المكتبات كتير منها مش مقفول صريح (lineTo من غير close)،
      // فبنعامله كقُفل — الشكل أصلاً بيقفل بصرياً لما يترسم بالخط.
      if (m.length < 1.0) continue;
      final _Contour? c = _sample(m);
      if (c != null) closed.add(c);
    }
    if (baseLen <= 0) return DoodleIcon(base: source, detail: detail);

    final double target = baseLen * (targetMultiplier - 1);
    double added = 0;

    for (final _Contour c in closed) {
      if (c.area < minInsetArea) continue;
      final Path? inset = _inset(c);
      if (inset == null) continue;
      detail.addPath(inset, Offset.zero);
      added += _len(inset);
    }

    if (added < target) {
      for (final _Contour c in closed) {
        if (added >= target) break;
        if (c.area < minHatchArea) continue;
        final Path h = _hatch(c);
        final double l = _len(h);
        if (l > 0) {
          detail.addPath(h, Offset.zero);
          added += l;
        }
      }
    }
    return DoodleIcon(base: source, detail: detail);
  }

  _Contour? _sample(PathMetric m) {
    final double len = m.length;
    final int n = (len / sampleStep).round().clamp(10, 56);
    final List<Offset> pts = <Offset>[];
    for (int i = 0; i < n; i++) {
      final Tangent? t = m.getTangentForOffset((i / n) * len);
      if (t != null) pts.add(t.position);
    }
    if (pts.length < 4) return null;
    double a2 = 0, cx = 0, cy = 0;
    for (int i = 0; i < pts.length; i++) {
      final Offset a = pts[i];
      final Offset b = pts[(i + 1) % pts.length];
      final double cr = a.dx * b.dy - b.dx * a.dy;
      a2 += cr;
      cx += (a.dx + b.dx) * cr;
      cy += (a.dy + b.dy) * cr;
    }
    final double signed = a2 * 0.5;
    if (signed.abs() < 1.0) return null;
    return _Contour(
      points: pts,
      area: signed.abs(),
      clockwise: signed > 0,
      centroid: Offset(cx / (3 * a2), cy / (3 * a2)),
    );
  }

  Path? _inset(_Contour c) {
    final List<Offset> pts = c.points;
    final int n = pts.length;
    final double step = c.area == 0 ? 1 : 1;
    final int window = math.max(3, (insetDist * 2.5 / math.max(step, 0.1)).ceil());
    final double clearSq = (insetDist * 0.72) * (insetDist * 0.72);
    final bool check = n > window * 2 + 2;
    final List<Offset> out = <Offset>[];
    final List<bool> ok = List<bool>.filled(n, false);

    for (int i = 0; i < n; i++) {
      final Offset prev = pts[(i - 1 + n) % n];
      final Offset curr = pts[i];
      final Offset next = pts[(i + 1) % n];
      final double tx = next.dx - prev.dx;
      final double ty = next.dy - prev.dy;
      final double tl = math.sqrt(tx * tx + ty * ty);
      if (tl < 1e-5) {
        // نقطة مكررة: مكانها محفوظ عشان الفهارس تفضل متطابقة، بس مش
        // داخلة في المسار.
        out.add(Offset.zero);
        continue;
      }
      final double ux = tx / tl;
      final double uy = ty / tl;
      final double nx = c.clockwise ? -uy : uy;
      final double ny = c.clockwise ? ux : -ux;
      final Offset cand = Offset(curr.dx + nx * insetDist, curr.dy + ny * insetDist);
      if (!_inside(cand, pts)) {
        out.add(Offset.zero);
        continue;
      }
      bool bad = false;
      if (check) {
        for (int k = 0; k < n; k++) {
          final int d = (k - i).abs();
          if (math.min(d, n - d) <= window) continue;
          if (_distSq(cand, pts[k], pts[(k + 1) % n]) < clearSq) {
            bad = true;
            break;
          }
        }
      }
      if (!bad) {
        ok[i] = true;
        out.add(cand);
      } else {
        out.add(Offset.zero);
      }
    }

    final Path path = Path();
    if (ok.every((bool v) => v)) {
      path.moveTo(out[0].dx, out[0].dy);
      for (int i = 1; i < n; i++) {
        path.lineTo(out[i].dx, out[i].dy);
      }
      path.close();
      return path;
    }
    final int start = ok.indexOf(false);
    if (start < 0) return null;
    List<Offset> arc = <Offset>[];
    for (int s = 1; s <= n; s++) {
      final int i = (start + s) % n;
      if (ok[i]) {
        arc.add(out[i]);
      } else {
        _flush(path, arc);
        arc = <Offset>[];
      }
    }
    _flush(path, arc);
    return _len(path) > 0.5 ? path : null;
  }

  void _flush(Path path, List<Offset> arc) {
    if (arc.length < 2) return;
    path.moveTo(arc.first.dx, arc.first.dy);
    for (int i = 1; i < arc.length; i++) {
      path.lineTo(arc[i].dx, arc[i].dy);
    }
  }

  Path _hatch(_Contour c) {
    final List<Offset> pts = c.points;
    final Path out = Path();
    double minY = double.infinity;
    double maxY = -double.infinity;
    for (final Offset p in pts) {
      if (p.dy < minY) minY = p.dy;
      if (p.dy > maxY) maxY = p.dy;
    }
    for (double y = minY + hatchSpacing * 0.6; y < maxY - hatchSpacing * 0.4; y += hatchSpacing) {
      final List<double> xs = <double>[];
      for (int i = 0; i < pts.length; i++) {
        final Offset a = pts[i];
        final Offset b = pts[(i + 1) % pts.length];
        if ((a.dy <= y && b.dy > y) || (b.dy <= y && a.dy > y)) {
          final double t = (y - a.dy) / (b.dy - a.dy);
          xs.add(a.dx + t * (b.dx - a.dx));
        }
      }
      xs.sort();
      for (int i = 0; i + 1 < xs.length; i += 2) {
        final double x0 = xs[i] + hatchTrim;
        final double x1 = xs[i + 1] - hatchTrim;
        if (x1 - x0 >= 1.8) {
          out.moveTo(x0, y);
          out.lineTo(x1, y);
        }
      }
    }
    return out;
  }

  bool _inside(Offset q, List<Offset> poly) {
    bool inside = false;
    for (int i = 0, j = poly.length - 1; i < poly.length; j = i++) {
      final Offset a = poly[i];
      final Offset b = poly[j];
      if (((a.dy > q.dy) != (b.dy > q.dy)) &&
          (q.dx < (b.dx - a.dx) * (q.dy - a.dy) / (b.dy - a.dy) + a.dx)) {
        inside = !inside;
      }
    }
    return inside;
  }

  double _distSq(Offset p, Offset a, Offset b) {
    final double dx = b.dx - a.dx;
    final double dy = b.dy - a.dy;
    final double l2 = dx * dx + dy * dy;
    if (l2 < 1e-9) return (p - a).distanceSquared;
    final double t = (((p.dx - a.dx) * dx + (p.dy - a.dy) * dy) / l2).clamp(0.0, 1.0);
    final double ex = p.dx - (a.dx + t * dx);
    final double ey = p.dy - (a.dy + t * dy);
    return ex * ex + ey * ey;
  }

  double _len(Path p) {
    double total = 0;
    for (final PathMetric m in p.computeMetrics()) {
      total += m.length;
    }
    return total;
  }
}

class _Contour {
  const _Contour({
    required this.points,
    required this.area,
    required this.clockwise,
    required this.centroid,
  });

  final List<Offset> points;
  final double area;
  final bool clockwise;
  final Offset centroid;
}
