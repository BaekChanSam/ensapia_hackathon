import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import 'common.dart';
import 'theme.dart';

/// 3D 무대 그림에서 블록 하나가 차지하는 자리. 좌표는 그림 크기에 대한 0~1 값입니다.
class StageTile {
  const StageTile({
    required this.id,
    required this.poly,
    required this.top,
    this.anchor = Offset.zero,
    this.level = 0,
    this.grade = 3,
  });

  /// 블록 묶음으로 세운 무대에서만 씁니다: 블록 바닥 가운데의 자리(0~1),
  /// 높이 단계, 민감 등급(0 높음 ~ 3 없음).
  final Offset anchor;
  final int level;
  final int grade;

  /// 자료 id.
  final String id;

  /// 블록이 화면에서 차지하는 다각형.
  final List<Offset> poly;

  /// 블록 윗면의 가운데.
  final Offset top;

  bool contains(Offset p) {
    var inside = false;
    for (var i = 0, j = poly.length - 1; i < poly.length; j = i++) {
      final a = poly[i], b = poly[j];
      if ((a.dy > p.dy) != (b.dy > p.dy) &&
          p.dx < (b.dx - a.dx) * (p.dy - a.dy) / (b.dy - a.dy) + a.dx) {
        inside = !inside;
      }
    }
    return inside;
  }
}

/// 블록 그림 한 장의 자리. assets/stage/kit.json 에서 읽습니다.
class KitSprite {
  const KitSprite(this.src, this.anchor, this.unit);

  /// 묶음 그림 안에서의 자리(픽셀).
  final Rect src;

  /// 블록 바닥 가운데가 [src] 안에서 놓이는 자리(픽셀).
  final Offset anchor;

  /// 블록 한 변이 차지하는 픽셀 수.
  final double unit;
}

/// Blender 로 한 개씩 뽑아 둔 블록 그림 묶음. tool/stage/render_kit.py 가 만듭니다.
class StageKit {
  const StageKit({
    required this.heights,
    required this.viewY,
    required this.viewZ,
    required this.day,
    required this.night,
  });

  /// 높이 단계마다의 블록 높이(블록 한 변 = 1).
  final List<double> heights;

  /// 깊이 1, 높이 1 이 화면에서 위로 올라가는 정도.
  final double viewY;
  final double viewZ;

  /// 그림 이름 -> 자리. 'base_3'(꺼진 블록), 'g0_3'(등급 0 으로 켜진 블록), 'shadow_3'.
  final Map<String, KitSprite> day;
  final Map<String, KitSprite> night;

  factory StageKit.fromJson(Map<String, dynamic> j) {
    Map<String, KitSprite> sprites(String mode) => {
      for (final e in (j[mode]['sprites'] as Map<String, dynamic>).entries)
        e.key: () {
          final v = [for (final n in e.value as List) (n as num).toDouble()];
          return KitSprite(
            Rect.fromLTWH(v[0], v[1], v[2], v[3]),
            Offset(v[4], v[5]),
            v[6],
          );
        }(),
    };
    return StageKit(
      heights: [for (final h in j['heights'] as List) (h as num).toDouble()],
      viewY: (j['view']['y'] as num).toDouble(),
      viewZ: (j['view']['z'] as num).toDouble(),
      day: sprites('day'),
      night: sprites('night'),
    );
  }
}

/// assets/stage/tiles.json. tool/stage/render_stage.py 가 그림과 함께 만듭니다.
class StageLayout {
  StageLayout({
    required this.aspect,
    required this.tiles,
    this.kit,
    this.unit = 0,
  }) : _byId = {for (final t in tiles) t.id: t};

  /// 그림 한 장 대신 블록 그림을 줄 세워 그리는 무대면 그 블록 묶음.
  /// 드라이브 스캔처럼 자료 수가 정해져 있지 않을 때 씁니다.
  final StageKit? kit;

  /// 블록 한 변의 길이(무대 폭에 대한 비율). [kit] 이 있을 때만 씁니다.
  final double unit;

  /// 옆 블록과의 거리(블록 한 변 = 1). 그림 한 장짜리 무대(render_stage.py)와 같습니다.
  static const _pitch = 1.3;

  /// 줄 사이 거리. 원근이 없는 그림이라, 뒷줄이 앞줄에 덜 가리도록 조금 더 벌립니다.
  static const _depth = 1.6;

  /// 자료를 [kit] 의 블록으로 줄 세운 무대를 계산합니다.
  /// [order] 의 앞쪽 자료일수록 앞줄에 놓입니다. [level] 은 높이 단계, [grade] 는 민감 등급입니다.
  factory StageLayout.fromKit(
    StageKit kit,
    List<String> order,
    int Function(String id) level,
    int Function(String id) grade,
  ) {
    final n = order.length;
    if (n == 0) return StageLayout(aspect: 2, tiles: const [], kit: kit);
    final tallest = kit.heights.last;
    // 여백: 양옆과 아래는 조금, 위는 말풍선이 들어갈 만큼.
    const side = 0.9, above = 1.5, below = 0.7, aspect = 2.0;
    double width(int cols) => (cols - 1) * _pitch + 1 + side * 2;
    double height(int rows) =>
        kit.viewY * ((rows - 1) * _depth + 1) +
        kit.viewZ * tallest +
        above +
        below;
    // 2:1 무대 안에서 블록이 가장 크게 보이는 줄 수를 고릅니다.
    var cols = 3;
    var best = double.infinity;
    for (var c = 3; c <= 16; c++) {
      final need = math.max(width(c), height((n / c).ceil()) * aspect);
      if (need < best) {
        best = need;
        cols = c;
      }
    }
    final rows = (n / cols).ceil();
    // 화면 좌표(블록 한 변 = 1, 아래가 +). 줄이 뒤로 갈수록, 블록이 높을수록 위로 갑니다.
    Offset at(double x, double depth, double z) =>
        Offset(x, -(kit.viewY * depth + kit.viewZ * z));

    final raw = <(String, Offset, List<Offset>, Offset, int, int)>[];
    for (var k = 0; k < n; k++) {
      final row = k ~/ cols, col = k % cols;
      // 마지막 줄이 덜 차면 가운데로 모읍니다.
      final inRow = row == rows - 1 ? n - row * cols : cols;
      final x = (col - (inRow - 1) / 2) * _pitch;
      final depth = row * _depth;
      final lv = level(order[k]).clamp(0, kit.heights.length - 1);
      final h = kit.heights[lv];
      raw.add((
        order[k],
        at(x, depth, 0),
        [
          at(x - 0.5, depth + 0.5, h),
          at(x + 0.5, depth + 0.5, h),
          at(x + 0.5, depth - 0.5, 0),
          at(x - 0.5, depth - 0.5, 0),
        ],
        at(x, depth, h),
        lv,
        grade(order[k]),
      ));
    }
    // 가로는 가운데 정렬로 2:1 틀을 잡습니다.
    final w = math.max(width(cols), height(rows) * aspect), h = w / aspect;
    final left = -w / 2;
    // 남는 높이는 위아래로 나눕니다.
    final spare = h - height(rows);
    final bottom = kit.viewY * 0.5 + below + spare * 0.4;
    final top = bottom - h;
    Offset norm(Offset p) => Offset((p.dx - left) / w, (p.dy - top) / h);
    return StageLayout(
      aspect: aspect,
      kit: kit,
      unit: 1 / w,
      tiles: [
        for (final r in raw)
          StageTile(
            id: r.$1,
            anchor: norm(r.$2),
            poly: [for (final p in r.$3) norm(p)],
            top: norm(r.$4),
            level: r.$5,
            grade: r.$6,
          ),
      ],
    );
  }

  /// 그림의 가로/세로 비율.
  final double aspect;

  /// 카메라에 가까운 앞줄부터, 한 줄에 [columns]개씩.
  final List<StageTile> tiles;
  final Map<String, StageTile> _byId;

  static const columns = 8;

  StageTile? tile(String id) => _byId[id];

  /// [p]에 있는 블록. 겹치는 자리에서는 앞줄 블록이 가립니다.
  StageTile? hit(Offset p) {
    for (final t in tiles) {
      if (t.contains(p)) return t;
    }
    return null;
  }

  factory StageLayout.fromJson(Map<String, dynamic> j) => StageLayout(
    aspect: (j['aspect'] as num).toDouble(),
    tiles: [
      for (final t in j['tiles'] as List)
        StageTile(
          id: t['id'] as String,
          poly: [
            for (final p in t['poly'] as List)
              Offset((p[0] as num).toDouble(), (p[1] as num).toDouble()),
          ],
          top: Offset(
            (t['top'][0] as num).toDouble(),
            (t['top'][1] as num).toDouble(),
          ),
        ),
    ],
  );
}

/// 블록 위에 띄우는 말풍선.
class StageCallout {
  const StageCallout({
    required this.id,
    required this.title,
    required this.body,
    required this.color,
  });

  final String id;
  final String title;
  final String body;

  /// 테두리와 점선 색(민감 등급 색).
  final Color color;
}

/// 자료 40개를 블록으로 세운 3D 무대.
///
/// 불 꺼진 그림 위에, [levels] 값만큼 불 켜진 그림을 블록 자리에만 겹쳐 그립니다.
/// 값이 바뀌면 블록마다 부드럽게 켜지고 꺼집니다.
class BlockStage extends StatefulWidget {
  const BlockStage({
    super.key,
    required this.layout,
    required this.levels,
    required this.colors,
    required this.describe,
    this.night = false,
    this.pinned = const [],
    this.onTap,
    this.semanticLabel,
    this.view = const Rect.fromLTRB(0, 0, 1, 1),
    this.radius = 0,
  });

  final StageLayout layout;

  /// 자료 id -> 켜진 정도(0~1). 없으면 0.
  final Map<String, double> levels;

  /// 자료 id -> 등급 색. 그림을 아직 읽지 못했을 때 블록을 이 색으로 칠합니다.
  final Map<String, Color> colors;

  /// 마우스를 올린 블록의 말풍선 내용.
  final StageCallout Function(String id) describe;

  /// 어두운 유리 무대를 쓸지.
  final bool night;

  /// 항상 띄워 두는 말풍선.
  final List<StageCallout> pinned;
  final ValueChanged<String>? onTap;
  final String? semanticLabel;

  /// 그림에서 보여 줄 부분(0~1). 빈 바닥을 잘라 블록을 더 크게 보여 줍니다.
  final Rect view;

  /// 그림 모서리의 둥글기.
  final double radius;

  @override
  State<BlockStage> createState() => _BlockStageState();
}

class _BlockStageState extends State<BlockStage>
    with SingleTickerProviderStateMixin {
  ui.Image? _base;
  ui.Image? _lit;
  final _streams = <ImageStream, ImageStreamListener>{};

  late Map<String, double> _from = {...widget.levels};
  late Map<String, double> _shown = {...widget.levels};
  late final Ticker _ticker = createTicker(_tick);
  Duration _start = Duration.zero;
  Duration? _last;

  String? _hover;

  Size? _maskSize;
  Rect? _maskView;
  List<Path> _masks = const [];

  static const _fade = Duration(milliseconds: 420);

  /// 그림 좌표(0~1)를 화면 좌표로.
  Offset _place(Offset p, Size size) => Offset(
    (p.dx - widget.view.left) / widget.view.width * size.width,
    (p.dy - widget.view.top) / widget.view.height * size.height,
  );

  /// 블록마다 그 블록만 보이는 영역. 앞줄 블록에 가려지는 부분은 뺍니다.
  /// 크기가 바뀔 때만 다시 계산합니다.
  List<Path> _masksFor(Size size) {
    if (_maskSize == size && _maskView == widget.view) return _masks;
    final tiles = widget.layout.tiles;
    if (widget.layout.kit != null) {
      _maskSize = size;
      _maskView = widget.view;
      return _masks = [
        for (final t in tiles)
          Path()..addPolygon([for (final p in t.poly) _place(p, size)], true),
      ];
    }
    final raw = [
      for (final t in tiles)
        Path()..addPolygon([for (final p in t.poly) _place(p, size)], true),
    ];
    const cols = StageLayout.columns;
    final out = <Path>[];
    for (var i = 0; i < raw.length; i++) {
      var p = raw[i];
      for (var j = 0; j < i; j++) {
        if (j ~/ cols < i ~/ cols && (j % cols - i % cols).abs() <= 1) {
          p = Path.combine(PathOperation.difference, p, raw[j]);
        }
      }
      out.add(p);
    }
    _maskSize = size;
    _maskView = widget.view;
    return _masks = out;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _load();
  }

  @override
  void didUpdateWidget(BlockStage old) {
    super.didUpdateWidget(old);
    if (old.night != widget.night) _load();
    if (!_same(old.levels, widget.levels)) {
      if (MediaQuery.disableAnimationsOf(context)) {
        _shown = {...widget.levels};
      } else {
        _from = {..._shown};
        _start = _last ?? Duration.zero;
        if (!_ticker.isActive) {
          _last = null;
          _start = Duration.zero;
          _ticker.start();
        }
      }
    }
  }

  static bool _same(Map<String, double> a, Map<String, double> b) {
    if (a.length != b.length) return false;
    for (final e in a.entries) {
      if (b[e.key] != e.value) return false;
    }
    return true;
  }

  void _tick(Duration now) {
    _last = now;
    final t = ((now - _start).inMicroseconds / _fade.inMicroseconds).clamp(
      0.0,
      1.0,
    );
    final e = Curves.easeOutCubic.transform(t);
    final ids = {..._from.keys, ...widget.levels.keys};
    setState(() {
      _shown = {
        for (final id in ids)
          id: ui.lerpDouble(_from[id] ?? 0, widget.levels[id] ?? 0, e)!,
      };
    });
    if (t >= 1) {
      _ticker.stop();
      _last = null;
    }
  }

  void _load() {
    _unlisten();
    final name = widget.night ? 'night' : 'day';
    void listen(String file, void Function(ui.Image) set) {
      final stream = AssetImage('assets/stage/$file')
          .resolve(createLocalImageConfiguration(context));
      final listener = ImageStreamListener((info, _) {
        if (mounted) setState(() => set(info.image));
      }, onError: (_, _) {});
      stream.addListener(listener);
      _streams[stream] = listener;
    }

    if (widget.layout.kit != null) {
      // 블록 묶음은 그림 한 장에 꺼진 블록과 켜진 블록이 함께 있습니다.
      listen('kit_$name.webp', (i) => _base = _lit = i);
      return;
    }
    listen('${name}_base.jpg', (i) => _base = i);
    listen('${name}_lit.jpg', (i) => _lit = i);
  }

  void _unlisten() {
    _streams.forEach((s, l) => s.removeListener(l));
    _streams.clear();
  }

  @override
  void dispose() {
    _unlisten();
    _ticker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final layout = widget.layout;
    final view = widget.view;
    return AspectRatio(
      aspectRatio: layout.aspect * view.width / view.height,
      child: LayoutBuilder(
        builder: (context, c) {
          final size = c.biggest;
          Offset norm(Offset p) => Offset(
            view.left + p.dx / size.width * view.width,
            view.top + p.dy / size.height * view.height,
          );
          final hovered = _hover == null ? null : widget.describe(_hover!);
          // 마우스를 올린 블록이 있으면 그 말풍선만, 없으면 고정 말풍선을 띄웁니다.
          final callouts = hovered != null ? [hovered] : widget.pinned;

          return Semantics(
            label: widget.semanticLabel,
            image: true,
            child: MouseRegion(
              cursor: _hover != null && widget.onTap != null
                  ? SystemMouseCursors.click
                  : MouseCursor.defer,
              onHover: (e) {
                final id = layout.hit(norm(e.localPosition))?.id;
                if (id != _hover) setState(() => _hover = id);
              },
              onExit: (_) {
                if (_hover != null) setState(() => _hover = null);
              },
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapUp: (d) {
                  final id = layout.hit(norm(d.localPosition))?.id;
                  if (id != null) widget.onTap?.call(id);
                },
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Positioned.fill(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(widget.radius),
                        child: RepaintBoundary(
                          child: CustomPaint(
                            painter: _StagePainter(
                              layout: layout,
                              masks: _masksFor(size),
                              imageRect: Rect.fromLTWH(
                                -view.left / view.width * size.width,
                                -view.top / view.height * size.height,
                                size.width / view.width,
                                size.height / view.height,
                              ),
                              base: _base,
                              lit: _lit,
                              levels: _shown,
                              colors: widget.colors,
                              night: widget.night,
                              hover: _hover,
                            ),
                          ),
                        ),
                      ),
                    ),
                    if (layout.tiles.isEmpty)
                      Positioned.fill(
                        child: Center(
                          child: Text(
                            '세울 자료가 없습니다.\n드라이브가 비어 있거나 폴더와 사진만 있습니다.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 17,
                              height: 1.6,
                              color: widget.night
                                  ? const Color(0x99FFFFFF)
                                  : const Color(0x99000000),
                            ),
                          ),
                        ),
                      ),
                    for (var i = 0; i < callouts.length; i++)
                      if (layout.tile(callouts[i].id) case final tile?)
                        _CalloutLayer(
                          key: ValueKey(callouts[i].id),
                          callout: callouts[i],
                          anchor: _place(tile.top, size),
                          stage: size,
                          // 여러 개가 겹치지 않게 높이를 엇갈립니다.
                          rise: 30.0 + (i % 3) * 52,
                          night: widget.night,
                        ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _StagePainter extends CustomPainter {
  _StagePainter({
    required this.layout,
    required this.masks,
    required this.imageRect,
    required this.base,
    required this.lit,
    required this.levels,
    required this.colors,
    required this.night,
    required this.hover,
  });

  final StageLayout layout;
  final List<Path> masks;

  /// 그림 전체가 놓일 자리. 보여 줄 범위를 잘랐다면 화면보다 큽니다.
  final Rect imageRect;
  final ui.Image? base;
  final ui.Image? lit;
  final Map<String, double> levels;
  final Map<String, Color> colors;
  final bool night;
  final String? hover;

  @override
  void paint(Canvas canvas, Size size) {
    final bounds = Offset.zero & size;
    canvas.clipRect(bounds);

    if (base == null || lit == null) {
      // 그림을 읽기 전: 같은 자리에 납작한 블록을 칠해 둡니다.
      canvas.drawRect(
        bounds,
        Paint()..color = night ? Colors.black : const Color(0xFFDCD8CF),
      );
      for (var i = layout.tiles.length - 1; i >= 0; i--) {
        final id = layout.tiles[i].id;
        canvas.drawPath(
          masks[i],
          Paint()
            ..color = Color.lerp(
              night ? const Color(0xFF1C1C1E) : const Color(0xFFC9C5BD),
              colors[id] ?? inkFaint,
              (levels[id] ?? 0).clamp(0.0, 1.0),
            )!,
        );
      }
      return;
    }

    if (layout.kit case final kit?) {
      _paintKit(canvas, size, kit, base!);
      return;
    }

    Rect src(ui.Image i) =>
        Rect.fromLTWH(0, 0, i.width.toDouble(), i.height.toDouble());
    canvas.drawImageRect(
      base!,
      src(base!),
      imageRect,
      Paint()..filterQuality = FilterQuality.medium,
    );

    // 켜진 블록 자리만 남긴 가림막을 그린 뒤, 그 안에만 불 켜진 그림을 얹습니다.
    canvas.saveLayer(bounds, Paint());
    final blur = night ? size.width / 300 : size.width / 1400;
    for (var i = 0; i < masks.length; i++) {
      final level = levels[layout.tiles[i].id] ?? 0;
      if (level <= 0.002) continue;
      final paint = Paint()
        ..color = Colors.white.withValues(alpha: level.clamp(0.0, 1.0));
      // 아주 작은 흐림은 그리기 엔진에 따라 면이 사라질 수 있어 생략합니다.
      if (blur >= 0.5) {
        paint.maskFilter = MaskFilter.blur(BlurStyle.normal, blur);
      }
      canvas.drawPath(masks[i], paint);
    }
    canvas.drawImageRect(
      lit!,
      src(lit!),
      imageRect,
      Paint()
        ..blendMode = BlendMode.srcIn
        ..filterQuality = FilterQuality.medium,
    );
    canvas.restore();

    if (hover != null) {
      final i = layout.tiles.indexWhere((t) => t.id == hover);
      if (i >= 0) {
        canvas.drawPath(
          masks[i],
          Paint()
            ..color = (night ? Colors.white : Colors.black).withValues(
              alpha: 0.10,
            ),
        );
      }
    }
  }

  /// 블록 묶음으로 세운 무대. 그림자를 먼저 깔고, 뒷줄부터 블록을 놓아 앞줄이 뒷줄을 가리게 합니다.
  void _paintKit(Canvas canvas, Size size, StageKit kit, ui.Image atlas) {
    canvas.drawRect(
      Offset.zero & size,
      // 그림 한 장짜리 무대의 바닥과 같은 색.
      Paint()..color = night ? Colors.black : const Color(0xFFDCD8CF),
    );
    final sprites = night ? kit.night : kit.day;
    final unit = layout.unit * imageRect.width; // 블록 한 변의 화면 픽셀 수
    void draw(String key, StageTile t, Paint paint) {
      final s = sprites[key];
      if (s == null) return;
      final k = unit / s.unit;
      final at = Offset(
        imageRect.left + t.anchor.dx * imageRect.width,
        imageRect.top + t.anchor.dy * imageRect.height,
      );
      canvas.drawImageRect(
        atlas,
        s.src,
        (at - s.anchor * k) & (s.src.size * k),
        paint..filterQuality = FilterQuality.medium,
      );
    }

    final tiles = layout.tiles;
    for (final t in tiles) {
      // 그림 한 장짜리 무대의 그림자 농도에 맞춰 옅게 깝니다.
      draw(
        'shadow_${t.level}',
        t,
        Paint()..color = Colors.white.withValues(alpha: 0.42),
      );
    }
    for (var i = tiles.length - 1; i >= 0; i--) {
      final t = tiles[i];
      final level = (levels[t.id] ?? 0).clamp(0.0, 1.0);
      if (level < 0.998) draw('base_${t.level}', t, Paint());
      if (level > 0.002) {
        draw(
          'g${t.grade}_${t.level}',
          t,
          Paint()..color = Colors.white.withValues(alpha: level),
        );
      }
      if (t.id == hover) {
        // 마우스를 올린 블록은 같은 그림을 옅은 흰색(검은 무대) 또는 검은색으로 한 번 더 덮습니다.
        draw(
          'base_${t.level}',
          t,
          Paint()
            ..colorFilter = ColorFilter.mode(
              (night ? Colors.white : Colors.black).withValues(alpha: 0.12),
              BlendMode.srcIn,
            ),
        );
      }
    }
  }

  @override
  bool shouldRepaint(_StagePainter old) =>
      old.base != base ||
      old.lit != lit ||
      old.masks != masks ||
      old.levels != levels ||
      old.hover != hover ||
      old.night != night;
}

/// 말풍선 하나와, 블록까지 내려가는 점선.
class _CalloutLayer extends StatelessWidget {
  const _CalloutLayer({
    super.key,
    required this.callout,
    required this.anchor,
    required this.stage,
    required this.rise,
    required this.night,
  });

  final StageCallout callout;

  /// 가리키는 블록 윗면의 위치.
  final Offset anchor;
  final Size stage;

  /// 블록에서 말풍선 아래까지의 높이.
  final double rise;
  final bool night;

  static const _width = 216.0;

  @override
  Widget build(BuildContext context) {
    // 말풍선은 블록 위에 두되 무대 밖으로 나가지 않게 좌우를 맞춥니다.
    final left = (anchor.dx - _width * 0.3).clamp(
      12.0,
      stage.width - _width - 12,
    );
    final bottom = stage.height - anchor.dy + rise;
    return Positioned(
      left: 0,
      top: 0,
      right: 0,
      bottom: 0,
      child: IgnorePointer(
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: 1),
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : const Duration(milliseconds: 220),
          curve: Curves.easeOut,
          builder: (context, t, child) => Opacity(
            opacity: t,
            child: Transform.translate(
              offset: Offset(0, 6 * (1 - t)),
              child: child,
            ),
          ),
          child: Stack(
            children: [
              Positioned.fill(
                child: CustomPaint(
                  painter: _DotLinePainter(
                    from: anchor,
                    to: Offset(
                      (left + 28).clamp(anchor.dx - 60, anchor.dx + 60),
                      anchor.dy - rise,
                    ),
                    color: callout.color,
                  ),
                ),
              ),
              Positioned(
                left: left,
                bottom: bottom,
                width: _width,
                child: Glass(
                  radius: 16,
                  thick: !night,
                  shadow: true,
                  borderColor: callout.color,
                  dark: night,
                  padding: const EdgeInsets.fromLTRB(14, 10, 14, 11),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      KText(
                        callout.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: tsSub.copyWith(
                          color: night ? onNight : ink,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      KText(
                        callout.body,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: tsCaption.copyWith(
                          color: night ? onNightSoft : inkSoft,
                          fontFeatures: tabular,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DotLinePainter extends CustomPainter {
  _DotLinePainter({required this.from, required this.to, required this.color});

  final Offset from;
  final Offset to;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(from.dx, from.dy)
      ..quadraticBezierTo(from.dx, (from.dy + to.dy) / 2, to.dx, to.dy);
    final paint = Paint()..color = color;
    for (final m in path.computeMetrics()) {
      for (var d = 0.0; d < m.length; d += 7) {
        final p = m.getTangentForOffset(d)?.position;
        if (p != null) canvas.drawCircle(p, 1.6, paint);
      }
    }
    canvas.drawCircle(from, 4.5, Paint()..color = Colors.white);
    canvas.drawCircle(from, 3, paint);
  }

  @override
  bool shouldRepaint(_DotLinePainter old) =>
      old.from != from || old.to != to || old.color != color;
}
