import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:file_saver/file_saver.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:image_gallery_saver_plus/image_gallery_saver_plus.dart';
import 'package:permission_handler/permission_handler.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Watermark Gallery',
      theme: ThemeData(colorSchemeSeed: Colors.indigo, useMaterial3: true),
      home: const HomePage(),
    );
  }
}

class HomePage extends StatelessWidget {
  const HomePage({super.key});

  static final List<String> imageUrls = <String>[
    'https://images.unsplash.com/photo-1500530855697-b586d89ba3ee?q=80&w=1600&auto=format&fit=crop',
    'https://images.unsplash.com/photo-1500534314209-a25ddb2bd429?q=80&w=1600&auto=format&fit=crop',
    'https://images.unsplash.com/photo-1491553895911-0055eca6402d?q=80&w=1600&auto=format&fit=crop',
    'https://images.unsplash.com/photo-1469474968028-56623f02e42e?q=80&w=1600&auto=format&fit=crop',
  ];

  @override
  Widget build(BuildContext context) {
    final isWide = MediaQuery.of(context).size.width >= 900;
    final columns = isWide ? 3 : 1;

    return Scaffold(
      appBar: AppBar(title: const Text('Watermark Gallery')),
      body: GridView.builder(
        padding: const EdgeInsets.all(16),
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: columns,
          crossAxisSpacing: 16,
          mainAxisSpacing: 16,
          childAspectRatio: 16 / 10,
        ),
        itemCount: imageUrls.length,
        itemBuilder: (_, i) =>
            ImageTile(imageUrl: imageUrls[i], watermarkText: '© MyBrand'),
      ),
    );
  }
}

class ImageTile extends StatefulWidget {
  const ImageTile({
    super.key,
    required this.imageUrl,
    required this.watermarkText,
  });

  final String imageUrl;
  final String watermarkText;

  @override
  State<ImageTile> createState() => _ImageTileState();
}

class _ImageTileState extends State<ImageTile> {
  bool _hovering = false;
  bool _busy = false;

  void _setHover(bool v) {
    if (!mounted) return;
    setState(() => _hovering = v);
  }

  Future<void> _downloadWithWatermark(BuildContext context) async {
    if (_busy) return;
    setState(() => _busy = true);

    try {
      // 1) Download original image bytes
      final resp = await http.get(Uri.parse(widget.imageUrl));
      if (resp.statusCode != 200) {
        throw Exception('HTTP ${resp.statusCode}');
      }

      // 2) Add watermark
      final watermarked = await addWatermarkToBytes(
        resp.bodyBytes,
        widget.watermarkText,
      );

      // 3) Save based on platform
      final filename =
          'watermarked_${DateTime.now().millisecondsSinceEpoch}.png';

      final savedWhere = await saveWatermarkedCrossPlatform(
        bytes: watermarked,
        filename: filename,
      );

      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Saved: $savedWhere')));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed: $e'),
          backgroundColor: Theme.of(context).colorScheme.error,
        ),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final overlay = _WatermarkOverlay(
      text: widget.watermarkText,
      visible: _hovering,
    );

    return MouseRegion(
      onEnter: (_) => _setHover(true),
      onExit: (_) => _setHover(false),
      child: GestureDetector(
        onLongPress: () => _setHover(!_hovering), // for touch screens
        child: ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: Stack(
            fit: StackFit.expand,
            children: [
              Ink.image(
                image: NetworkImage(widget.imageUrl),
                fit: BoxFit.cover,
                child: const SizedBox.expand(),
              ),
              overlay,
              Positioned(
                top: 8,
                right: 8,
                child: FilledButton.tonalIcon(
                  onPressed: _busy
                      ? null
                      : () => _downloadWithWatermark(context),
                  icon: _busy
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.download),
                  label: const Text('Download'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _WatermarkOverlay extends StatelessWidget {
  const _WatermarkOverlay({required this.text, required this.visible});

  final String text;
  final bool visible;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return IgnorePointer(
      ignoring: true,
      child: AnimatedOpacity(
        opacity: visible ? 1 : 0,
        duration: const Duration(milliseconds: 180),
        child: CustomPaint(
          painter: _DiagonalTextPainter(
            text: text,
            color: scheme.onSurface.withOpacity(0.15),
          ),
          child: Container(color: scheme.surface.withOpacity(0.02)),
        ),
      ),
    );
  }
}

class _DiagonalTextPainter extends CustomPainter {
  _DiagonalTextPainter({required this.text, required this.color});
  final String text;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final shortest = size.shortestSide;
    final fontSize = (shortest / 6).clamp(14.0, 64.0);

    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontSize: fontSize,
          fontWeight: FontWeight.w700,
          color: color,
          letterSpacing: 1.2,
          shadows: const [
            Shadow(blurRadius: 2, color: Colors.black45, offset: Offset(1, 1)),
          ],
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();

    canvas.save();
    canvas.translate(size.width / 2, size.height / 2);
    canvas.rotate(-math.pi / 4);
    tp.paint(canvas, Offset(-tp.width / 2, -tp.height / 2));
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _DiagonalTextPainter old) =>
      old.text != text || old.color != color;
}

/// Cross‑platform saver:
/// - Android/iOS: save to Gallery/Photos using image_gallery_saver (shows in Gallery immediately)
/// - Desktop/Web: use FileSaver (downloads/asks for a location)
Future<String> saveWatermarkedCrossPlatform({
  required Uint8List bytes,
  required String filename,
}) async {
  if (kIsWeb) {
    await FileSaver.instance.saveFile(
      name: filename,
      bytes: bytes,
      fileExtension: 'png',
      mimeType: MimeType.png,
    );
    return 'Browser Downloads';
  }

  switch (defaultTargetPlatform) {
    case TargetPlatform.android:
      await _ensureMobileGalleryPermission();
      final res = await ImageGallerySaverPlus.saveImage(
        bytes,
        quality: 100,
        name: filename.replaceAll('.png', ''),
      );
      final ok = (res is Map && res['isSuccess'] == true);
      if (!ok) throw Exception('ImageGallerySaverPlus failed: $res');
      return 'Gallery (Pictures)';

    case TargetPlatform.iOS:
      final res = await ImageGallerySaverPlus.saveImage(
        bytes,
        quality: 100,
        name: filename.replaceAll('.png', ''),
      );
      final ok = (res is Map && res['isSuccess'] == true);
      if (!ok) throw Exception('Photos save failed: $res');
      return 'Photos app';

    case TargetPlatform.macOS:
    case TargetPlatform.windows:
    case TargetPlatform.linux:
    case TargetPlatform.fuchsia:
      await FileSaver.instance.saveFile(
        name: filename,
        bytes: bytes,
        fileExtension: 'png',
        mimeType: MimeType.png,
      );
      return 'Chosen folder (e.g., Downloads)';
  }
}

/// Requests the right permission on Android only when needed.
/// - Android 13+ (API 33): READ_MEDIA_IMAGES
/// - Android 12- (API <= 32): may require READ permission; WRITE not needed when using MediaStore.
Future<void> _ensureMobileGalleryPermission() async {
  // On iOS, Photos add permission is handled automatically; the plugin will prompt the user.
  if (defaultTargetPlatform != TargetPlatform.android) return;

  // Try requesting the "photos" category where available.
  final status = await Permission.photos
      .request(); // on Android this maps appropriately
  if (status.isGranted) return;

  // Fallbacks for older SDKs:
  final storage = await Permission.storage.request();
  if (storage.isGranted) return;

  throw Exception('Permission to save images was denied.');
}

/// Adds a semi-transparent diagonal watermark to the image.
Future<Uint8List> addWatermarkToBytes(
  Uint8List srcBytes,
  String watermarkText, {
  double opacity = 0.22,
}) async {
  final codec = await ui.instantiateImageCodec(srcBytes);
  final frame = await codec.getNextFrame();
  final srcImage = frame.image;

  final width = srcImage.width;
  final height = srcImage.height;

  final recorder = ui.PictureRecorder();
  final canvas = Canvas(
    recorder,
    Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()),
  );

  // Draw original
  final paint = Paint();
  canvas.drawImage(srcImage, Offset.zero, paint);

  // Big center text
  final centerPainter = _buildWatermarkPainter(
    text: watermarkText,
    maxSide: math.min(width, height).toDouble(),
    opacity: opacity,
  );

  canvas.save();
  canvas.translate(width / 2, height / 2);
  canvas.rotate(-math.pi / 4);
  centerPainter.paint(
    canvas,
    Offset(-centerPainter.width / 2, -centerPainter.height / 2),
  );
  canvas.restore();

  // Light tiled pattern
  final smaller = _buildWatermarkPainter(
    text: watermarkText,
    maxSide: (math.min(width, height) / 3).toDouble(),
    opacity: opacity * 0.8,
  );
  final step = (math.min(width, height) / 1.8).floorToDouble();
  for (double y = step / 2; y < height; y += step) {
    for (double x = step / 2; x < width; x += step) {
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(-math.pi / 4);
      smaller.paint(canvas, Offset(-smaller.width / 2, -smaller.height / 2));
      canvas.restore();
    }
  }

  final picture = recorder.endRecording();
  final outImage = await picture.toImage(width, height);
  final byteData = await outImage.toByteData(format: ui.ImageByteFormat.png);
  return byteData!.buffer.asUint8List();
}

TextPainter _buildWatermarkPainter({
  required String text,
  required double maxSide,
  required double opacity,
}) {
  final fontSize = (maxSide / 6).clamp(18.0, 96.0);
  final style = TextStyle(
    fontSize: fontSize,
    fontWeight: FontWeight.w800,
    color: Colors.white.withOpacity(opacity),
    letterSpacing: 1.2,
    shadows: const [
      Shadow(blurRadius: 4, color: Colors.black54, offset: Offset(1, 1)),
    ],
  );

  final painter = TextPainter(
    text: TextSpan(text: text, style: style),
    textDirection: TextDirection.ltr,
  )..layout();

  return painter;
}
