import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../constants/app_colors.dart';
import '../constants/doctor_theme.dart';
import '../models/consultation_model.dart';
import '../routes/app_routes.dart';
import '../services/consultation_service.dart';
import '../utils/app_date_formatter.dart';
import 'konsultasi/chat_dokter_screen.dart';

/// Halaman Notifikasi Pengguna LAMON (Modern & Formal Design System)
/// Memuat notifikasi:
/// 1. Alarm Pengingat Jam Makan
/// 2. Waktunya Catat Makanan
/// 3. Notifikasi Balasan dari Chat Dokter
class UserNotificationsScreen extends StatefulWidget {
  const UserNotificationsScreen({super.key});

  @override
  State<UserNotificationsScreen> createState() =>
      _UserNotificationsScreenState();
}

class _UserNotificationsScreenState extends State<UserNotificationsScreen> {
  final ConsultationService _consultationService = ConsultationService();
  Set<String> _readNotifIds = {};
  String? _uid;

  @override
  void initState() {
    super.initState();
    _uid = FirebaseAuth.instance.currentUser?.uid ?? 'guest';
    _loadReadStatus();
  }

  Future<void> _loadReadStatus() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final list = prefs.getStringList('user_read_notifs_$_uid') ?? [];
      if (mounted) {
        setState(() {
          _readNotifIds = list.toSet();
        });
      }
    } catch (_) {}
  }

  Future<void> _markAllAsRead(List<_UserNotificationItem> allItems) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final updatedSet = {..._readNotifIds};
      for (final item in allItems) {
        updatedSet.add(item.id);
      }
      await prefs.setStringList(
        'user_read_notifs_$_uid',
        updatedSet.toList(),
      );
      if (mounted) {
        setState(() {
          _readNotifIds = updatedSet;
        });
      }
    } catch (e) {
      debugPrint('[UserNotifications] Error marking all read: $e');
    }
  }

  Future<void> _markSingleAsRead(String id) async {
    if (_readNotifIds.contains(id)) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final updatedSet = {..._readNotifIds, id};
      await prefs.setStringList(
        'user_read_notifs_$_uid',
        updatedSet.toList(),
      );
      if (mounted) {
        setState(() {
          _readNotifIds = updatedSet;
        });
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bgGradientTop,
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              AppColors.bgGradientTop,
              AppColors.bgGradientMiddle,
              AppColors.bgGradientBottom,
            ],
          ),
        ),
        child: SafeArea(
          child: StreamBuilder<List<ConsultationModel>>(
            stream: _consultationService.watchAllPatientConsultations(
              patientUid: _uid,
            ),
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting &&
                  !snapshot.hasData) {
                return Column(
                  children: [
                    _buildHeader(context, const [], false),
                    const Expanded(
                      child: Center(
                        child: CircularProgressIndicator(
                          color: AppColors.textPrimary,
                          strokeWidth: 2.5,
                        ),
                      ),
                    ),
                  ],
                );
              }

              if (snapshot.hasError) {
                return Column(
                  children: [
                    _buildHeader(context, const [], false),
                    Expanded(child: _buildErrorState()),
                  ],
                );
              }

              final consultations = snapshot.data ?? [];
              final items = _buildNotificationItems(consultations);

              final unreadItems = items
                  .where((item) =>
                      !item.isAlwaysPrevious && !_readNotifIds.contains(item.id))
                  .toList();
              final previousItems = items
                  .where((item) =>
                      item.isAlwaysPrevious || _readNotifIds.contains(item.id))
                  .toList();
              final hasUnread = unreadItems.isNotEmpty;

              return Column(
                children: [
                  _buildHeader(context, items, hasUnread),
                  if (items.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            hasUnread
                                ? '${unreadItems.length} belum dibaca'
                                : 'Semua notifikasi sudah dibaca',
                            style: GoogleFonts.poppins(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: hasUnread
                                  ? AppColors.textPrimary
                                  : AppColors.textSecondary,
                            ),
                          ),
                          TextButton.icon(
                            onPressed:
                                hasUnread ? () => _markAllAsRead(items) : null,
                            style: TextButton.styleFrom(
                              foregroundColor: AppColors.textPrimary,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 6,
                              ),
                              minimumSize: Size.zero,
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            ),
                            icon: Icon(
                              Icons.done_all_rounded,
                              size: 16,
                              color: hasUnread
                                  ? AppColors.textPrimary
                                  : AppColors.textSecondary
                                      .withValues(alpha: 0.5),
                            ),
                            label: Text(
                              'Tandai dibaca',
                              style: GoogleFonts.poppins(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: hasUnread
                                    ? AppColors.textPrimary
                                    : AppColors.textSecondary
                                        .withValues(alpha: 0.5),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  Expanded(
                    child: items.isEmpty
                        ? _buildEmptyState()
                        : ListView(
                            padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
                            children: [
                              if (unreadItems.isNotEmpty) ...[
                                Padding(
                                  padding: const EdgeInsets.only(
                                      bottom: 10, left: 2),
                                  child: Text(
                                    'Baru',
                                    style: GoogleFonts.poppins(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.textPrimary,
                                    ),
                                  ),
                                ),
                                for (int i = 0; i < unreadItems.length; i++) ...[
                                  _buildNotificationCard(
                                    context,
                                    unreadItems[i],
                                    isUnread: true,
                                  ),
                                  if (i < unreadItems.length - 1)
                                    const SizedBox(height: 12),
                                ],
                              ],
                              if (unreadItems.isNotEmpty &&
                                  previousItems.isNotEmpty)
                                const SizedBox(height: 20),
                              if (previousItems.isNotEmpty) ...[
                                Padding(
                                  padding: const EdgeInsets.only(
                                      bottom: 10, left: 2),
                                  child: Text(
                                    'Sebelumnya',
                                    style: GoogleFonts.poppins(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.textPrimary,
                                    ),
                                  ),
                                ),
                                for (int i = 0;
                                    i < previousItems.length;
                                    i++) ...[
                                  _buildNotificationCard(
                                    context,
                                    previousItems[i],
                                    isUnread: false,
                                  ),
                                  if (i < previousItems.length - 1)
                                    const SizedBox(height: 12),
                                ],
                              ],
                            ],
                          ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(
    BuildContext context,
    List<_UserNotificationItem> allItems,
    bool hasUnread,
  ) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          // Tombol Kembali (bulat putih, sama dengan Notifikasi Admin)
          InkWell(
            onTap: () => Navigator.of(context).pop(),
            borderRadius: BorderRadius.circular(24),
            child: Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: AppColors.surfaceCard,
                shape: BoxShape.circle,
                border: Border.all(color: AppColors.softBlue, width: 1.2),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.05),
                    blurRadius: 10,
                    offset: const Offset(0, 3),
                  ),
                ],
              ),
              child: const Center(
                child: Icon(
                  Icons.arrow_back_rounded,
                  color: AppColors.textPrimary,
                  size: 22,
                ),
              ),
            ),
          ),

          // Pill Judul: sama persis dengan Notifikasi Admin
          Expanded(
            child: Center(
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFF7D6),
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(
                    color: const Color(0xFFE8D7A5),
                    width: 1.2,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.04),
                      blurRadius: 6,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: Text(
                  'Notifikasi',
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.poppins(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFF1C4E68),
                  ),
                ),
              ),
            ),
          ),

          // Penyeimbang kanan agar pill tetap berada tepat di tengah
          const SizedBox(width: 40, height: 40),
        ],
      ),
    );
  }

  Widget _buildNotificationCard(
    BuildContext context,
    _UserNotificationItem item, {
    required bool isUnread,
  }) {
    final Color borderColor = isUnread
        ? AppColors.softBlue
        : AppColors.softBlue.withValues(alpha: 0.7);

    return GestureDetector(
      onTap: () {
        _markSingleAsRead(item.id);
        item.onTap?.call();
      },
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppColors.surfaceCard,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: borderColor,
            width: isUnread ? 1.4 : 1.0,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.05),
              blurRadius: 10,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Kiri: Lingkaran Ikon 42x42 berlatar softBlue dengan ikon textPrimary
            Container(
              width: 42,
              height: 42,
              decoration: const BoxDecoration(
                color: AppColors.softBlue,
                shape: BoxShape.circle,
              ),
              child: Center(
                child: Icon(
                  item.icon,
                  size: 21,
                  color: AppColors.textPrimary,
                ),
              ),
            ),
            const SizedBox(width: 12),

            // Tengah: Chip jenis seragam + Judul + Keterangan
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    margin: const EdgeInsets.only(bottom: 5),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2.5,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.softBlue,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      item.categoryLabel,
                      style: GoogleFonts.poppins(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                  Text(
                    item.title,
                    style: GoogleFonts.poppins(
                      fontSize: 13.5,
                      fontWeight: isUnread ? FontWeight.w700 : FontWeight.w600,
                      color: AppColors.textPrimary,
                      height: 1.35,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    item.subtitle,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.poppins(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w400,
                      color: AppColors.textSecondary,
                      height: 1.4,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),

            // Kanan: Waktu (12sp) + Penanda belum dibaca
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  item.timeString,
                  style: GoogleFonts.poppins(
                    fontSize: 12,
                    fontWeight: isUnread ? FontWeight.w600 : FontWeight.w400,
                    color: AppColors.textSecondary,
                  ),
                ),
                if (isUnread) ...[
                  const SizedBox(height: 8),
                  Container(
                    width: 8,
                    height: 8,
                    decoration: const BoxDecoration(
                      color: AppColors.textPrimary,
                      shape: BoxShape.circle,
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 36),
          decoration: BoxDecoration(
            color: AppColors.surfaceCard,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppColors.softBlue, width: 1.2),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.05),
                blurRadius: 10,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 54,
                height: 54,
                decoration: const BoxDecoration(
                  color: AppColors.softBlue,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.notifications_none_rounded,
                  size: 28,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 14),
              Text(
                'Belum ada notifikasi',
                textAlign: TextAlign.center,
                style: GoogleFonts.poppins(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Pengingat jam makan, waktu catat makanan, dan balasan chat dokter Anda akan muncul di sini.',
                textAlign: TextAlign.center,
                style: GoogleFonts.poppins(
                  fontSize: 12.5,
                  color: AppColors.textSecondary,
                  height: 1.4,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildErrorState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: AppColors.surfaceCard,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppColors.softBlue, width: 1.2),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.info_outline_rounded,
                size: 32,
                color: AppColors.textPrimary,
              ),
              const SizedBox(height: 12),
              Text(
                'Gagal memuat notifikasi',
                style: GoogleFonts.poppins(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  List<_UserNotificationItem> _buildNotificationItems(
    List<ConsultationModel> consultations,
  ) {
    final list = <_UserNotificationItem>[];
    final now = DateTime.now();
    final todayKey =
        '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';

    // ─────────────────────────────────────────────────────────────────────────
    // 1. Notifikasi Balasan dari Chat Dokter
    // ─────────────────────────────────────────────────────────────────────────
    final activeDoctorChats = consultations.where((c) {
      return c.paymentStatus == PaymentStatus.paid &&
          !c.isCompleted &&
          (c.unreadForPatient > 0 || c.lastMessageSenderType == 'doctor');
    }).toList();

    for (final c in activeDoctorChats) {
      final lastTime = c.lastMessageAt ?? c.createdAt;
      final docName =
          c.doctorName.isNotEmpty ? c.doctorName : 'Dokter Spesialis';
      list.add(
        _UserNotificationItem(
          id: 'doc_reply_${c.id}_${lastTime.millisecondsSinceEpoch}',
          icon: Icons.chat_bubble_outline_rounded,
          iconBgColor: const Color(0xFFEAF3F8),
          iconColor: const Color(0xFF1F5C7A),
          categoryLabel: 'Chat Dokter',
          chipBgColor: const Color(0xFFDCEBF3),
          chipTextColor: const Color(0xFF1F5C7A),
          title: '$docName membalas pesan',
          subtitle: c.lastMessageText?.isNotEmpty == true
              ? c.lastMessageText!
              : 'Dokter telah mengirim balasan baru terkait konsultasi Anda.',
          timeString:
              AppDateFormatter.formatConversationListTimestamp(lastTime),
          timestamp: lastTime,
          isAlwaysPrevious: false,
          onTap: () {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => ChatDokterScreen(
                  consultationId: c.id,
                  isDoctor: false,
                  patientUid: c.patientUid,
                  initialConsultation: c,
                ),
              ),
            );
          },
        ),
      );
    }

    // ─────────────────────────────────────────────────────────────────────────
    // 2. Alarm Pengingat Jam Makan
    // ─────────────────────────────────────────────────────────────────────────
    // Sesi Makan Siang
    list.add(
      _UserNotificationItem(
        id: 'alarm_lunch_$todayKey',
        icon: Icons.alarm_rounded,
        iconBgColor: const Color(0xFFFFF4E5),
        iconColor: const Color(0xFFE65100),
        categoryLabel: 'Alarm Makan',
        chipBgColor: const Color(0xFFFFF0D4),
        chipTextColor: const Color(0xFFD97706),
        title: 'Waktunya Makan Siang',
        subtitle:
            'Jadwal 12.00 – 13.00 WIB · Istirahat sejenak dan makan tepat waktu agar lambung tetap nyaman.',
        timeString: '12.00',
        timestamp: DateTime(now.year, now.month, now.day, 12, 0),
        isAlwaysPrevious: now.hour < 12 ? false : false,
        onTap: () {
          Navigator.pop(context);
        },
      ),
    );

    // Sesi Sarapan
    list.add(
      _UserNotificationItem(
        id: 'alarm_breakfast_$todayKey',
        icon: Icons.alarm_rounded,
        iconBgColor: const Color(0xFFFFF4E5),
        iconColor: const Color(0xFFE65100),
        categoryLabel: 'Alarm Makan',
        chipBgColor: const Color(0xFFFFF0D4),
        chipTextColor: const Color(0xFFD97706),
        title: 'Waktunya Sarapan Pagi',
        subtitle:
            'Jadwal 06.00 – 08.00 WIB · Awali hari dengan sarapan teratur untuk mencegah peningkatan asam lambung.',
        timeString: '07.00',
        timestamp: DateTime(now.year, now.month, now.day, 7, 0),
        isAlwaysPrevious: false,
        onTap: () {
          Navigator.pop(context);
        },
      ),
    );

    // Sesi Makan Malam
    list.add(
      _UserNotificationItem(
        id: 'alarm_dinner_$todayKey',
        icon: Icons.alarm_rounded,
        iconBgColor: const Color(0xFFFFF4E5),
        iconColor: const Color(0xFFE65100),
        categoryLabel: 'Alarm Makan',
        chipBgColor: const Color(0xFFFFF0D4),
        chipTextColor: const Color(0xFFD97706),
        title: 'Waktunya Makan Malam',
        subtitle:
            'Jadwal 18.00 – 19.00 WIB · Hindari makan larut malam untuk mencegah refluks saat tidur.',
        timeString: '18.00',
        timestamp: DateTime(now.year, now.month, now.day, 18, 0),
        isAlwaysPrevious: false,
        onTap: () {
          Navigator.pop(context);
        },
      ),
    );

    // ─────────────────────────────────────────────────────────────────────────
    // 3. Waktunya Catat Makanan
    // ─────────────────────────────────────────────────────────────────────────
    // Catat Makan Siang
    list.add(
      _UserNotificationItem(
        id: 'food_record_lunch_$todayKey',
        icon: Icons.restaurant_menu_rounded,
        iconBgColor: const Color(0xFFE8F5E9),
        iconColor: const Color(0xFF2E7D32),
        categoryLabel: 'Catat Makanan',
        chipBgColor: const Color(0xFFE0F2E9),
        chipTextColor: const Color(0xFF2E7D32),
        title: 'Waktunya Catat Makanan Siang',
        subtitle:
            'Sudah makan siang? Yuk catat menu makananmu sekarang untuk memantau pemicu asam lambung.',
        timeString: '13.00',
        timestamp: DateTime(now.year, now.month, now.day, 13, 0),
        isAlwaysPrevious: false,
        onTap: () {
          Navigator.pushNamed(context, AppRoutes.catatMakanan);
        },
      ),
    );

    // Catat Sarapan
    list.add(
      _UserNotificationItem(
        id: 'food_record_breakfast_$todayKey',
        icon: Icons.restaurant_menu_rounded,
        iconBgColor: const Color(0xFFE8F5E9),
        iconColor: const Color(0xFF2E7D32),
        categoryLabel: 'Catat Makanan',
        chipBgColor: const Color(0xFFE0F2E9),
        chipTextColor: const Color(0xFF2E7D32),
        title: 'Catat Menu Sarapan Pagi',
        subtitle:
            'Lengkapi catatan menu sarapan Anda untuk evaluasi nutrisi dan kesehatan lambung harian.',
        timeString: '08.00',
        timestamp: DateTime(now.year, now.month, now.day, 8, 0),
        isAlwaysPrevious: false,
        onTap: () {
          Navigator.pushNamed(context, AppRoutes.catatMakanan);
        },
      ),
    );

    // ─────────────────────────────────────────────────────────────────────────
    // Konsultasi Selesai (Jika ada, masuk ke kategori Selesai di Sebelumnya)
    // ─────────────────────────────────────────────────────────────────────────
    final completedChats = consultations.where((c) => c.isCompleted).toList();
    for (final c in completedChats) {
      final time = c.completedAt ?? c.createdAt;
      final docName =
          c.doctorName.isNotEmpty ? c.doctorName : 'Dokter Spesialis';
      list.add(
        _UserNotificationItem(
          id: 'user_done_${c.id}',
          icon: Icons.check_rounded,
          iconBgColor: DoctorTheme.selesaiPurpleBg,
          iconColor: DoctorTheme.selesaiPurple,
          categoryLabel: 'Selesai',
          chipBgColor: DoctorTheme.selesaiPurpleBg,
          chipTextColor: DoctorTheme.selesaiPurple,
          title: 'Konsultasi dengan $docName selesai',
          subtitle:
              'Terima kasih telah berkonsultasi. Rekomendasi dokter tersimpan dalam riwayat.',
          timeString: AppDateFormatter.formatConversationListTimestamp(time),
          timestamp: time,
          isAlwaysPrevious: true,
          onTap: () {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => ChatDokterScreen(
                  consultationId: c.id,
                  isDoctor: false,
                  patientUid: c.patientUid,
                  initialConsultation: c,
                  readOnly: true,
                ),
              ),
            );
          },
        ),
      );
    }

    // Jika belum ada chat dokter sama sekali, berikan kartu informasi panduan konsultasi
    if (activeDoctorChats.isEmpty && completedChats.isEmpty) {
      list.add(
        _UserNotificationItem(
          id: 'doc_info_general',
          icon: Icons.medical_services_outlined,
          iconBgColor: const Color(0xFFEAF3F8),
          iconColor: const Color(0xFF1F5C7A),
          categoryLabel: 'Konsultasi',
          chipBgColor: const Color(0xFFDCEBF3),
          chipTextColor: const Color(0xFF1F5C7A),
          title: 'Konsultasi Dokter Spesialis',
          subtitle:
              'Keluhan asam lambung belum reda? Mulai konsultasi langsung dengan dokter spesialis kami.',
          timeString: 'Hari ini',
          timestamp: now.subtract(const Duration(minutes: 10)),
          isAlwaysPrevious: false,
          onTap: () {
            Navigator.pushNamed(context, AppRoutes.konsultasi);
          },
        ),
      );
    }

    // Urutkan: terbaru berdasarkan timestamp
    list.sort((a, b) => b.timestamp.compareTo(a.timestamp));
    return list;
  }
}

class _UserNotificationItem {
  final String id;
  final IconData icon;
  final Color iconBgColor;
  final Color iconColor;
  final String categoryLabel;
  final Color chipBgColor;
  final Color chipTextColor;
  final String title;
  final String subtitle;
  final String timeString;
  final DateTime timestamp;
  final bool isAlwaysPrevious;
  final VoidCallback? onTap;

  const _UserNotificationItem({
    required this.id,
    required this.icon,
    required this.iconBgColor,
    required this.iconColor,
    required this.categoryLabel,
    required this.chipBgColor,
    required this.chipTextColor,
    required this.title,
    required this.subtitle,
    required this.timeString,
    required this.timestamp,
    required this.isAlwaysPrevious,
    this.onTap,
  });
}
