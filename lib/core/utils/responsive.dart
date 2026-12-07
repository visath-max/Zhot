/// Responsive breakpoint helpers so Zhot adapts cleanly across compact phones,
/// standard phones, foldables, and tablets without overflow.
class ZhotResponsive {
  const ZhotResponsive._();

  static double horizontalPadding(double width) {
    if (width >= 900) return 32;
    if (width >= 600) return 24;
    if (width < 360) return 14;
    return 18;
  }

  static int screenshotGridColumns(double width) {
    if (width >= 1000) return 5;
    if (width >= 720) return 4;
    if (width >= 430) return 3;
    return 2;
  }

  static int categoryGridColumns(double width) {
    if (width >= 720) return 4;
    if (width >= 500) return 3;
    return 2;
  }

  static double maxContentWidth(double width) {
    return width >= 960 ? 920 : width;
  }
}

/// Formats byte sizes cleanly using standard decimal units.
String formatBytes(int bytes) {
  if (bytes <= 0) return '0 B';
  const units = ['B', 'KB', 'MB', 'GB'];
  double value = bytes.toDouble();
  int unitIndex = 0;
  while (value >= 1024 && unitIndex < units.length - 1) {
    value /= 1024;
    unitIndex++;
  }
  if (unitIndex == 0) {
    return '${value.round()} ${units[unitIndex]}';
  }
  return '${value.toStringAsFixed(value >= 100 ? 0 : 1)} ${units[unitIndex]}';
}
