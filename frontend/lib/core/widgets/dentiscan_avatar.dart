import 'package:flutter/material.dart';
import '../config/api_config.dart';
import '../constants/app_colors.dart';
import '../network/media_headers.dart';

class DentiScanAvatar extends StatelessWidget {
  final String? photoUrl;
  final String? name;
  final String? initials;
  final double radius;
  final Color? backgroundColor;
  final Color? textColor;
  final BoxBorder? border;
  final double? fontSize;
  final FontWeight fontWeight;
  final VoidCallback? onTap;

  const DentiScanAvatar({
    super.key,
    this.photoUrl,
    this.name,
    this.initials,
    this.radius = 20.0,
    this.backgroundColor,
    this.textColor,
    this.border,
    this.fontSize,
    this.fontWeight = FontWeight.w600,
    this.onTap,
  });

  static String computeInitials(String? name, {String? explicitInitials}) {
    if (explicitInitials != null && explicitInitials.trim().isNotEmpty) {
      return explicitInitials.trim().toUpperCase();
    }
    if (name == null || name.trim().isEmpty) return '?';
    final parts = name.trim().split(RegExp(r'\s+'));
    if (parts.isEmpty) return '?';
    if (parts.length == 1) {
      final w = parts[0];
      return w.isNotEmpty ? w.substring(0, 1).toUpperCase() : '?';
    }
    final first = parts[0].isNotEmpty ? parts[0].substring(0, 1).toUpperCase() : '';
    final second = parts[1].isNotEmpty ? parts[1].substring(0, 1).toUpperCase() : '';
    final res = '$first$second';
    return res.isNotEmpty ? res : '?';
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final effectiveBg = backgroundColor ??
        (isDark ? AppColors.darkCardElevated : const Color(0xFFE0F2FE));
    final effectiveText = textColor ??
        (isDark ? AppColors.darkTextPrimary : const Color(0xFF0369A1));
    final effectiveFontSize = fontSize ?? (radius * 0.75);
    final fallbackInitials = computeInitials(name, explicitInitials: initials);

    final cleanPhoto = (photoUrl != null && photoUrl!.trim().isNotEmpty && photoUrl != 'null')
        ? photoUrl!.trim()
        : null;

    Widget avatarContent;
    if (cleanPhoto != null) {
      final fullUrl = ApiConfig.fullMediaUrl(cleanPhoto);
      avatarContent = Image.network(
        fullUrl,
        headers: buildMediaAuthHeaders(fullUrl),
        width: radius * 2,
        height: radius * 2,
        fit: BoxFit.cover,
        errorBuilder: (context, error, stackTrace) {
          return Center(
            child: Text(
              fallbackInitials,
              style: TextStyle(
                color: effectiveText,
                fontSize: effectiveFontSize,
                fontWeight: fontWeight,
              ),
            ),
          );
        },
        loadingBuilder: (context, child, loadingProgress) {
          if (loadingProgress == null) return child;
          return Center(
            child: SizedBox(
              width: radius * 0.8,
              height: radius * 0.8,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: effectiveText.withValues(alpha: 0.5),
              ),
            ),
          );
        },
      );
    } else {
      avatarContent = Center(
        child: Text(
          fallbackInitials,
          style: TextStyle(
            color: effectiveText,
            fontSize: effectiveFontSize,
            fontWeight: fontWeight,
          ),
        ),
      );
    }

    Widget circle = Container(
      width: radius * 2,
      height: radius * 2,
      decoration: BoxDecoration(
        color: effectiveBg,
        shape: BoxShape.circle,
        border: border,
      ),
      child: ClipOval(
        child: avatarContent,
      ),
    );

    if (onTap != null) {
      return GestureDetector(
        onTap: onTap,
        child: circle,
      );
    }
    return circle;
  }
}
