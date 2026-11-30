import 'dart:async';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../services/notification_service.dart';

enum TopNotificationType {
  success,
  error,
  warning,
  info,
}

/// Sistem notifikasi mengambang (Top Notification / In-App Banner)
/// yang muncul dari bagian atas layar dengan animasi halus,
/// sesuai standar antarmuka aplikasi mobile modern.
class TopNotification {
  static OverlayEntry? _currentEntry;
  static Timer? _dismissTimer;
  static GlobalKey<_TopNotificationWidgetState>? _widgetKey;

  /// Menampilkan notifikasi di bagian atas layar.
  static void show(
    BuildContext? context, {
    required String message,
    String? title,
    String? subMessage,
    TopNotificationType type = TopNotificationType.info,
    bool isSuccess = false,
    bool isError = false,
    bool isWarning = false,
    Duration duration = const Duration(seconds: 3, milliseconds: 600),
    VoidCallback? onTap,
    String? actionLabel,
    VoidCallback? onActionPressed,
  }) {
    // Tentukan tipe notifikasi berdasarkan flag boolean atau enum
    TopNotificationType finalType = type;
    if (isSuccess) {
      finalType = TopNotificationType.success;
    } else if (isError) {
      finalType = TopNotificationType.error;
    } else if (isWarning) {
      finalType = TopNotificationType.warning;
    }

    // Cari OverlayState terbaik (utamakan rootOverlay dari context atau navigatorKey global)
    OverlayState? overlayState;
    if (context != null && context.mounted) {
      overlayState = Overlay.maybeOf(context, rootOverlay: true) ??
          Overlay.maybeOf(context);
    }
    overlayState ??= ChatInAppNotificationService.navigatorKey.currentState?.overlay;

    // Jika overlay tidak ditemukan (misal konteks belum siap), fallback ke SnackBar
    if (overlayState == null) {
      _showFallbackSnackBar(
        context,
        message: message,
        type: finalType,
        duration: duration,
      );
      return;
    }

    // Hapus notifikasi aktif sebelumnya jika ada
    dismiss();

    _widgetKey = GlobalKey<_TopNotificationWidgetState>();
    final entry = OverlayEntry(
      builder: (ctx) => _TopNotificationWidget(
        key: _widgetKey,
        title: title,
        message: message,
        subMessage: subMessage,
        type: finalType,
        onTap: onTap,
        actionLabel: actionLabel,
        onActionPressed: onActionPressed,
        onDismiss: () => dismiss(),
      ),
    );

    _currentEntry = entry;
    overlayState.insert(entry);

    _dismissTimer = Timer(duration, () {
      _animateAndDismiss();
    });
  }

  /// Helper untuk notifikasi sukses (hijau)
  static void showSuccess(
    BuildContext? context,
    String message, {
    String? title,
    String? subMessage,
    Duration duration = const Duration(seconds: 3, milliseconds: 500),
    VoidCallback? onTap,
    String? actionLabel,
    VoidCallback? onActionPressed,
  }) {
    show(
      context,
      message: message,
      title: title,
      subMessage: subMessage,
      type: TopNotificationType.success,
      duration: duration,
      onTap: onTap,
      actionLabel: actionLabel,
      onActionPressed: onActionPressed,
    );
  }

  /// Helper untuk notifikasi galat / error (merah)
  static void showError(
    BuildContext? context,
    String message, {
    String? title,
    String? subMessage,
    Duration duration = const Duration(seconds: 4),
    VoidCallback? onTap,
    String? actionLabel,
    VoidCallback? onActionPressed,
  }) {
    show(
      context,
      message: message,
      title: title,
      subMessage: subMessage,
      type: TopNotificationType.error,
      duration: duration,
      onTap: onTap,
      actionLabel: actionLabel,
      onActionPressed: onActionPressed,
    );
  }

  /// Helper untuk notifikasi peringatan / warning (oranye/kuning)
  static void showWarning(
    BuildContext? context,
    String message, {
    String? title,
    String? subMessage,
    Duration duration = const Duration(seconds: 3, milliseconds: 800),
    VoidCallback? onTap,
    String? actionLabel,
    VoidCallback? onActionPressed,
  }) {
    show(
      context,
      message: message,
      title: title,
      subMessage: subMessage,
      type: TopNotificationType.warning,
      duration: duration,
      onTap: onTap,
      actionLabel: actionLabel,
      onActionPressed: onActionPressed,
    );
  }

  /// Helper untuk notifikasi info (biru tema LAMON)
  static void showInfo(
    BuildContext? context,
    String message, {
    String? title,
    String? subMessage,
    Duration duration = const Duration(seconds: 3, milliseconds: 500),
    VoidCallback? onTap,
    String? actionLabel,
    VoidCallback? onActionPressed,
  }) {
    show(
      context,
      message: message,
      title: title,
      subMessage: subMessage,
      type: TopNotificationType.info,
      duration: duration,
      onTap: onTap,
      actionLabel: actionLabel,
      onActionPressed: onActionPressed,
    );
  }

  /// Menutup notifikasi dengan animasi keluar
  static Future<void> _animateAndDismiss() async {
    if (_widgetKey?.currentState != null) {
      await _widgetKey!.currentState!.reverseAnimation();
    }
    dismiss();
  }

  /// Menghapus overlay langsung tanpa menunggu animasi
  static void dismiss() {
    _dismissTimer?.cancel();
    _dismissTimer = null;
    _currentEntry?.remove();
    _currentEntry = null;
    _widgetKey = null;
  }

  static void _showFallbackSnackBar(
    BuildContext? context, {
    required String message,
    required TopNotificationType type,
    required Duration duration,
  }) {
    Color bg;
    switch (type) {
      case TopNotificationType.success:
        bg = const Color(0xFF2E7D32);
        break;
      case TopNotificationType.error:
        bg = const Color(0xFFD32F2F);
        break;
      case TopNotificationType.warning:
        bg = const Color(0xFFE65100);
        break;
      case TopNotificationType.info:
        bg = const Color(0xFF1F5C7A);
        break;
    }

    final messenger = (context != null && context.mounted)
        ? ScaffoldMessenger.maybeOf(context)
        : ChatInAppNotificationService.messengerKey.currentState;

    messenger?.clearSnackBars();
    messenger?.showSnackBar(
      SnackBar(
        content: Text(
          message,
          style: GoogleFonts.poppins(color: Colors.white, fontSize: 13),
        ),
        backgroundColor: bg,
        duration: duration,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }
}

/// Shortcut global untuk menampilkan top notification
void showTopNotification(
  BuildContext? context, {
  required String message,
  String? title,
  String? subMessage,
  bool isSuccess = false,
  bool isError = false,
  bool isWarning = false,
  Duration duration = const Duration(seconds: 3, milliseconds: 600),
  VoidCallback? onTap,
  String? actionLabel,
  VoidCallback? onActionPressed,
}) {
  TopNotification.show(
    context,
    message: message,
    title: title,
    subMessage: subMessage,
    isSuccess: isSuccess,
    isError: isError,
    isWarning: isWarning,
    duration: duration,
    onTap: onTap,
    actionLabel: actionLabel,
    onActionPressed: onActionPressed,
  );
}

class _TopNotificationWidget extends StatefulWidget {
  final String? title;
  final String message;
  final String? subMessage;
  final TopNotificationType type;
  final VoidCallback? onTap;
  final String? actionLabel;
  final VoidCallback? onActionPressed;
  final VoidCallback onDismiss;

  const _TopNotificationWidget({
    super.key,
    this.title,
    required this.message,
    this.subMessage,
    required this.type,
    this.onTap,
    this.actionLabel,
    this.onActionPressed,
    required this.onDismiss,
  });

  @override
  State<_TopNotificationWidget> createState() => _TopNotificationWidgetState();
}

class _TopNotificationWidgetState extends State<_TopNotificationWidget>
    with SingleTickerProviderStateMixin {
  late final AnimationController _animCtrl;
  late final Animation<Offset> _slideAnim;
  late final Animation<double> _fadeAnim;

  @override
  void initState() {
    super.initState();
    _animCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 320),
    );
    _slideAnim = Tween<Offset>(
      begin: const Offset(0, -1.1),
      end: Offset.zero,
    ).animate(CurvedAnimation(
      parent: _animCtrl,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    ));
    _fadeAnim = CurvedAnimation(
      parent: _animCtrl,
      curve: Curves.easeOut,
      reverseCurve: Curves.easeIn,
    );

    _animCtrl.forward();
  }

  Future<void> reverseAnimation() async {
    if (mounted && _animCtrl.status != AnimationStatus.dismissed) {
      await _animCtrl.reverse();
    }
  }

  @override
  void dispose() {
    _animCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    Color bgGradientStart;
    Color bgGradientEnd;
    Color borderColor;
    Color iconBg;
    IconData iconData;

    switch (widget.type) {
      case TopNotificationType.success:
        bgGradientStart = const Color(0xFF1E6B47);
        bgGradientEnd = const Color(0xFF2E7D32);
        borderColor = const Color(0xFF43A047).withValues(alpha: 0.6);
        iconBg = const Color(0xFF155336);
        iconData = Icons.check_circle_rounded;
        break;
      case TopNotificationType.error:
        bgGradientStart = const Color(0xFFB71C1C);
        bgGradientEnd = const Color(0xFFD32F2F);
        borderColor = const Color(0xFFEF5350).withValues(alpha: 0.6);
        iconBg = const Color(0xFF8E1515);
        iconData = Icons.error_outline_rounded;
        break;
      case TopNotificationType.warning:
        bgGradientStart = const Color(0xFFD97706);
        bgGradientEnd = const Color(0xFFE65100);
        borderColor = const Color(0xFFFFB74D).withValues(alpha: 0.6);
        iconBg = const Color(0xFFB45309);
        iconData = Icons.warning_amber_rounded;
        break;
      case TopNotificationType.info:
        bgGradientStart = const Color(0xFF134563);
        bgGradientEnd = const Color(0xFF276F8F);
        borderColor = const Color(0xFF5B95AF).withValues(alpha: 0.6);
        iconBg = const Color(0xFF0F364E);
        iconData = Icons.info_outline_rounded;
        break;
    }

    return Positioned(
      top: 0,
      left: 0,
      right: 0,
      child: SafeArea(
        child: SlideTransition(
          position: _slideAnim,
          child: FadeTransition(
            opacity: _fadeAnim,
            child: Dismissible(
              key: const Key('top_notification_dismissible'),
              direction: DismissDirection.up,
              onDismissed: (_) {
                widget.onDismiss();
              },
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    onTap: () async {
                      if (widget.onTap != null) {
                        await reverseAnimation();
                        widget.onDismiss();
                        widget.onTap!();
                      } else {
                        await reverseAnimation();
                        widget.onDismiss();
                      }
                    },
                    borderRadius: BorderRadius.circular(16),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [bgGradientStart, bgGradientEnd],
                        ),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: borderColor,
                          width: 1.2,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.22),
                            blurRadius: 18,
                            spreadRadius: 1,
                            offset: const Offset(0, 7),
                          ),
                        ],
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          // Ikon dengan container melingkar
                          Container(
                            width: 36,
                            height: 36,
                            decoration: BoxDecoration(
                              color: iconBg,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.25),
                                width: 1,
                              ),
                            ),
                            child: Icon(
                              iconData,
                              color: Colors.white,
                              size: 20,
                            ),
                          ),
                          const SizedBox(width: 12),

                          // Teks Pesan & Sub-pesan
                          Expanded(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                if (widget.title != null &&
                                    widget.title!.isNotEmpty) ...[
                                  Text(
                                    widget.title!,
                                    style: GoogleFonts.poppins(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                      color: Colors.white,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                ],
                                Text(
                                  widget.message,
                                  style: GoogleFonts.poppins(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                    color: Colors.white,
                                    height: 1.25,
                                  ),
                                ),
                                if (widget.subMessage != null &&
                                    widget.subMessage!.isNotEmpty) ...[
                                  const SizedBox(height: 3),
                                  Text(
                                    widget.subMessage!,
                                    style: GoogleFonts.poppins(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w400,
                                      color: Colors.white.withValues(alpha: 0.9),
                                      height: 1.2,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),

                          // Tombol Aksi jika ada
                          if (widget.actionLabel != null &&
                              widget.onActionPressed != null) ...[
                            const SizedBox(width: 8),
                            InkWell(
                              onTap: () async {
                                await reverseAnimation();
                                widget.onDismiss();
                                widget.onActionPressed!();
                              },
                              borderRadius: BorderRadius.circular(8),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 6,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.2),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  widget.actionLabel!,
                                  style: GoogleFonts.poppins(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: const Color(0xFFFFF3BF),
                                  ),
                                ),
                              ),
                            ),
                          ] else ...[
                            // Tombol close kecil
                            const SizedBox(width: 6),
                            InkWell(
                              onTap: () async {
                                await reverseAnimation();
                                widget.onDismiss();
                              },
                              borderRadius: BorderRadius.circular(16),
                              child: Padding(
                                padding: const EdgeInsets.all(4),
                                child: Icon(
                                  Icons.close_rounded,
                                  size: 18,
                                  color: Colors.white.withValues(alpha: 0.75),
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
