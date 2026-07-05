import 'dart:io';
import 'package:flutter/material.dart';
import '../theme/app_palette.dart';

/// Small square preview for a transferred file: a real decoded thumbnail for
/// images, a badged icon for videos/audio/other types. Falls back to the
/// generic icon whenever the path is unknown or the file no longer exists.
class FileThumbnail extends StatelessWidget {
  final String fileName;
  final String filePath;
  final double size;
  final IconData fallbackIcon;
  final Color? fallbackColor;

  const FileThumbnail({
    super.key,
    required this.fileName,
    this.filePath = '',
    this.size = 40,
    this.fallbackIcon = Icons.insert_drive_file_outlined,
    this.fallbackColor,
  });

  static const _imageExts = {
    'jpg',
    'jpeg',
    'png',
    'gif',
    'webp',
    'bmp',
    'heic',
    'heif',
  };
  static const _videoExts = {'mp4', 'mkv', 'mov', 'avi', 'webm', 'm4v', '3gp'};
  static const _audioExts = {'mp3', 'wav', 'flac', 'm4a', 'aac', 'ogg'};

  static String _ext(String name) {
    final dot = name.lastIndexOf('.');
    return dot >= 0 ? name.substring(dot + 1).toLowerCase() : '';
  }

  /// Type-hinted icon used when no pixel thumbnail is possible.
  static IconData iconFor(String fileName) {
    final ext = _ext(fileName);
    if (_imageExts.contains(ext)) return Icons.image_outlined;
    if (_videoExts.contains(ext)) return Icons.videocam_outlined;
    if (_audioExts.contains(ext)) return Icons.audiotrack_outlined;
    if (ext == 'pdf') return Icons.picture_as_pdf_outlined;
    if (ext == 'apk') return Icons.android_outlined;
    if ({'zip', 'rar', '7z', 'tar', 'gz'}.contains(ext)) {
      return Icons.folder_zip_outlined;
    }
    if ({'xls', 'xlsx', 'csv'}.contains(ext)) return Icons.table_chart_outlined;
    if ({'doc', 'docx', 'txt', 'md'}.contains(ext)) {
      return Icons.description_outlined;
    }
    return Icons.insert_drive_file_outlined;
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final ext = _ext(fileName);
    final radius = BorderRadius.circular(size * 0.25);

    // Real pixel thumbnail only for images with a resolvable local file.
    // (Video frame extraction would need a per-platform plugin; videos get a
    // clearly badged icon instead.)
    if (_imageExts.contains(ext) && filePath.isNotEmpty) {
      final file = File(filePath);
      if (file.existsSync()) {
        return ClipRRect(
          borderRadius: radius,
          child: Image.file(
            file,
            width: size,
            height: size,
            fit: BoxFit.cover,
            // Decode small: avoids loading multi-MB photos for a 40px square.
            cacheWidth: (size * 3).round(),
            errorBuilder: (_, __, ___) => _iconBox(p, radius),
          ),
        );
      }
    }

    return _iconBox(p, radius);
  }

  Widget _iconBox(AppPalette p, BorderRadius radius) {
    final icon = iconFor(fileName);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: p.glassBgStrong,
        borderRadius: radius,
        border: Border.all(color: p.glassStroke),
      ),
      child: Icon(
        icon,
        size: size * 0.5,
        color: fallbackColor ?? p.azureBright,
      ),
    );
  }
}
