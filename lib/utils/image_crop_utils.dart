import 'dart:typed_data';

import 'package:image/image.dart' as img;

/// Crops a PNG image down to the bounding box of its non-transparent
/// content, with a small padding margin.
///
/// This is used right after capturing a hand-drawn signature or freehand
/// annotation: the drawing canvas produces a PNG at the FULL size of the
/// widget (e.g. 600×400), but the actual strokes usually occupy only a
/// small portion of it, surrounded by transparent background. Without
/// cropping, that large transparent margin gets inserted into the PDF as
/// part of the annotation's bounding box, so resizing the annotation mostly
/// stretches empty space rather than the visible signature.
///
/// Returns the original bytes unchanged if the image can't be decoded or is
/// fully transparent (nothing drawn).
Uint8List cropToOpaqueContent(Uint8List pngBytes, {int padding = 10}) {
  final decoded = img.decodePng(pngBytes);
  if (decoded == null) return pngBytes;

  final width = decoded.width;
  final height = decoded.height;

  int minX = width, minY = height, maxX = -1, maxY = -1;

  // Treat pixels with alpha above this threshold as "real content" —
  // ignores near-invisible anti-aliasing fringes.
  const alphaThreshold = 10;

  for (final pixel in decoded) {
    if (pixel.a > alphaThreshold) {
      final x = pixel.x;
      final y = pixel.y;
      if (x < minX) minX = x;
      if (x > maxX) maxX = x;
      if (y < minY) minY = y;
      if (y > maxY) maxY = y;
    }
  }

  // Nothing drawn — return the original image untouched.
  if (maxX < minX || maxY < minY) return pngBytes;

  minX = (minX - padding).clamp(0, width - 1);
  minY = (minY - padding).clamp(0, height - 1);
  maxX = (maxX + padding).clamp(0, width - 1);
  maxY = (maxY + padding).clamp(0, height - 1);

  final cropWidth = maxX - minX + 1;
  final cropHeight = maxY - minY + 1;
  if (cropWidth <= 0 || cropHeight <= 0) return pngBytes;

  final cropped = img.copyCrop(
    decoded,
    x: minX,
    y: minY,
    width: cropWidth,
    height: cropHeight,
  );

  return Uint8List.fromList(img.encodePng(cropped));
}
