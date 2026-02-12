import 'package:flutter/material.dart';
import 'package:toastification/toastification.dart';
import 'package:burj/presentation/shared/app_theme.dart';

/// Helper class for showing toast notifications
class ToastHelper {
  static const Duration _defaultDuration = Duration(seconds: 3);
  static final Color _backgroundColor =
      BurjColors.deepNavy.withOpacity(0.85);

  /// Show a success toast
  static void showSuccess(BuildContext context, String message) {
    const primaryColor = BurjColors.success;
    toastification.show(
      context: context,
      type: ToastificationType.success,
      style: ToastificationStyle.flatColored,
      title: Text(
        message,
        style: const TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w500,
          color: Colors.white,
        ),
        maxLines: 3,
        overflow: TextOverflow.ellipsis,
      ),
      autoCloseDuration: _defaultDuration,
      alignment: Alignment.topCenter,
      animationDuration: const Duration(milliseconds: 300),
      icon: const Icon(Icons.check_circle_rounded, color: primaryColor, size: 22),
      primaryColor: primaryColor,
      backgroundColor: _backgroundColor,
      foregroundColor: Colors.white,
      borderRadius: BorderRadius.circular(16),
      borderSide: const BorderSide(color: primaryColor, width: 1.5),
      boxShadow: [
        BoxShadow(
          color: primaryColor.withOpacity(0.15),
          blurRadius: 6,
          offset: const Offset(0, 4),
        ),
      ],
      showProgressBar: false,
      closeOnClick: true,
      pauseOnHover: true,
    );
  }

  /// Show an error toast
  static void showError(BuildContext context, String message) {
    const primaryColor = BurjColors.error;
    toastification.show(
      context: context,
      type: ToastificationType.error,
      style: ToastificationStyle.flatColored,
      title: Text(
        message,
        style: const TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w500,
          color: Colors.white,
        ),
        maxLines: 3,
        overflow: TextOverflow.ellipsis,
      ),
      autoCloseDuration: _defaultDuration,
      alignment: Alignment.topCenter,
      animationDuration: const Duration(milliseconds: 300),
      icon: const Icon(Icons.error_rounded, color: primaryColor, size: 22),
      primaryColor: primaryColor,
      backgroundColor: _backgroundColor,
      foregroundColor: Colors.white,
      borderRadius: BorderRadius.circular(16),
      borderSide: const BorderSide(color: primaryColor, width: 1.5),
      boxShadow: [
        BoxShadow(
          color: primaryColor.withOpacity(0.15),
          blurRadius: 6,
          offset: const Offset(0, 4),
        ),
      ],
      showProgressBar: false,
      closeOnClick: true,
      pauseOnHover: true,
    );
  }

  /// Show a warning toast
  static void showWarning(BuildContext context, String message) {
    const primaryColor = BurjColors.warning;
    toastification.show(
      context: context,
      type: ToastificationType.warning,
      style: ToastificationStyle.flatColored,
      title: Text(
        message,
        style: const TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w500,
          color: Colors.white,
        ),
        maxLines: 3,
        overflow: TextOverflow.ellipsis,
      ),
      autoCloseDuration: _defaultDuration,
      alignment: Alignment.topCenter,
      animationDuration: const Duration(milliseconds: 300),
      icon: const Icon(Icons.warning_rounded, color: primaryColor, size: 22),
      primaryColor: primaryColor,
      backgroundColor: _backgroundColor,
      foregroundColor: Colors.white,
      borderRadius: BorderRadius.circular(16),
      borderSide: const BorderSide(color: primaryColor, width: 1.5),
      boxShadow: [
        BoxShadow(
          color: primaryColor.withOpacity(0.15),
          blurRadius: 6,
          offset: const Offset(0, 4),
        ),
      ],
      showProgressBar: false,
      closeOnClick: true,
      pauseOnHover: true,
    );
  }

  /// Show an info toast
  static void showInfo(BuildContext context, String message) {
    const primaryColor = BurjColors.info;
    toastification.show(
      context: context,
      type: ToastificationType.info,
      style: ToastificationStyle.flatColored,
      title: Text(
        message,
        style: const TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w500,
          color: Colors.white,
        ),
        maxLines: 3,
        overflow: TextOverflow.ellipsis,
      ),
      autoCloseDuration: _defaultDuration,
      alignment: Alignment.topCenter,
      animationDuration: const Duration(milliseconds: 300),
      icon: const Icon(Icons.info_rounded, color: primaryColor, size: 22),
      primaryColor: primaryColor,
      backgroundColor: _backgroundColor,
      foregroundColor: Colors.white,
      borderRadius: BorderRadius.circular(16),
      borderSide: const BorderSide(color: primaryColor, width: 1.5),
      boxShadow: [
        BoxShadow(
          color: primaryColor.withOpacity(0.15),
          blurRadius: 6,
          offset: const Offset(0, 4),
        ),
      ],
      showProgressBar: false,
      closeOnClick: true,
      pauseOnHover: true,
    );
  }
}
