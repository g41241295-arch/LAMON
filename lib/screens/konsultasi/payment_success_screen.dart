import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../constants/consultation_theme.dart';
import '../../models/consultation_model.dart';
import '../../services/consultation_service.dart';
import '../../utils/app_date_formatter.dart';
import '../../utils/currency_formatter.dart';
import 'widgets/doctor_avatar.dart';

/// Layar konfirmasi setelah pembayaran berhasil dikonfirmasi.
/// Menampilkan animasi centang sukses, ringkasan pemesanan dokter,
/// serta tombol interaktif bagi pengguna untuk melanjutkan ke ruang konsultasi.
class PaymentSuccessScreen extends StatefulWidget {
  final String consultationId;
  final ConsultationModel? initialConsultation;

  const PaymentSuccessScreen({
    super.key,
    required this.consultationId,
    this.initialConsultation,
  });

  @override
  State<PaymentSuccessScreen> createState() => _PaymentSuccessScreenState();
}

class _PaymentSuccessScreenState extends State<PaymentSuccessScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _scaleAnim;
  late final Animation<double> _fadeAnim;

  ConsultationModel? _consultation;
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    _consultation = widget.initialConsultation;

    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
    _scaleAnim = CurvedAnimation(
      parent: _controller,
      curve: Curves.elasticOut,
    );
    _fadeAnim = CurvedAnimation(
      parent: _controller,
      curve: Curves.easeIn,
    );
    _controller.forward();

    // Jika data konsultasi belum dioper, ambil dari Firestore
    if (_consultation == null) {
      _loadConsultation();
    }
  }

  Future<void> _loadConsultation() async {
    setState(() => _isLoading = true);
    try {
      final data =
          await ConsultationService().fetchById(widget.consultationId);
      if (mounted) {
        setState(() {
          _consultation = data;
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _onLanjutChat() {
    final c = _consultation;
    Navigator.pushNamedAndRemoveUntil(
      context,
      '/konsultasi/chat/${widget.consultationId}',
      (route) => route.settings.name == '/beranda' || route.isFirst,
      arguments: c != null
          ? {
              'initialConsultation': c,
              'patientUid': c.patientUid,
            }
          : null,
    );
  }

  void _onKembaliBeranda() {
    Navigator.of(context).popUntil(
      (route) => route.settings.name == '/beranda' || route.isFirst,
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = _consultation;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) _onKembaliBeranda();
      },
      child: Scaffold(
        backgroundColor: ConsultationTheme.scaffoldBg,
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
              child: FadeTransition(
                opacity: _fadeAnim,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // ── 1. Ikon Centang Animasi ──
                    ScaleTransition(
                      scale: _scaleAnim,
                      child: Container(
                        width: 105,
                        height: 105,
                        decoration: BoxDecoration(
                          color: ConsultationTheme.greenBg,
                          shape: BoxShape.circle,
                          boxShadow: [
                            BoxShadow(
                              color: ConsultationTheme.green.withValues(alpha: 0.2),
                              blurRadius: 20,
                              offset: const Offset(0, 8),
                            ),
                          ],
                        ),
                        child: const Icon(
                          Icons.check_circle_rounded,
                          size: 70,
                          color: ConsultationTheme.green,
                        ),
                      ),
                    ),
                    const SizedBox(height: 24),

                    // ── 2. Teks Judul & Subjudul ──
                    Text(
                      'PEMBAYARAN BERHASIL',
                      style: GoogleFonts.poppins(
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                        color: ConsultationTheme.primary,
                        letterSpacing: 1.1,
                      ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 8),

                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Text(
                        'Jadwal konsultasi Anda telah dikonfirmasi. Dokter siap melayani sesi konsultasi online Anda.',
                        textAlign: TextAlign.center,
                        style: GoogleFonts.poppins(
                          fontSize: 13,
                          color: ConsultationTheme.secondaryText,
                          height: 1.4,
                        ),
                      ),
                    ),
                    const SizedBox(height: 24),

                    // ── 3. Kartu Ringkasan Pemesanan Dokter ──
                    if (c != null) ...[
                      Container(
                        padding: const EdgeInsets.all(18),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(
                            color: ConsultationTheme.cardBorder,
                            width: 1.2,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.04),
                              blurRadius: 12,
                              offset: const Offset(0, 4),
                            ),
                          ],
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // Info Dokter
                            Row(
                              children: [
                                DoctorAvatar(
                                  photoUrl: c.effectiveDoctorPhotoUrl,
                                  doctorId: c.doctorId,
                                  doctorName: c.doctorName,
                                  size: 48,
                                  borderRadius: 14,
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        c.doctorName,
                                        style: GoogleFonts.poppins(
                                          fontSize: 14.5,
                                          fontWeight: FontWeight.w700,
                                          color: ConsultationTheme.primary,
                                        ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        c.doctorSpecialty,
                                        style: GoogleFonts.poppins(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w500,
                                          color:
                                              ConsultationTheme.secondaryText,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 14),
                            const Divider(
                              height: 1,
                              color: ConsultationTheme.divider,
                            ),
                            const SizedBox(height: 12),

                            // Tanggal & Jam
                            Row(
                              mainAxisAlignment:
                                  MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  'Waktu Sesi',
                                  style: GoogleFonts.poppins(
                                    fontSize: 12.5,
                                    color: ConsultationTheme.secondaryText,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    '${AppDateFormatter.formatDateKey(c.effectiveScheduledDate)} (${c.scheduledTime})',
                                    textAlign: TextAlign.end,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: GoogleFonts.poppins(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w600,
                                      color: ConsultationTheme.primary,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),

                            // Total Tagihan
                            Row(
                              mainAxisAlignment:
                                  MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  'Total Tagihan',
                                  style: GoogleFonts.poppins(
                                    fontSize: 12.5,
                                    color: ConsultationTheme.secondaryText,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Flexible(
                                  child: Text(
                                    formatRupiah(c.totalFee),
                                    textAlign: TextAlign.end,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: GoogleFonts.poppins(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                      color: ConsultationTheme.teal,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),

                            // Status Tagihan
                            Row(
                              mainAxisAlignment:
                                  MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  'Status',
                                  style: GoogleFonts.poppins(
                                    fontSize: 12.5,
                                    color: ConsultationTheme.secondaryText,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 9, vertical: 3),
                                  decoration: BoxDecoration(
                                    color: ConsultationTheme.greenBg,
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Icon(
                                        Icons.check_rounded,
                                        size: 14,
                                        color: ConsultationTheme.green,
                                      ),
                                      const SizedBox(width: 4),
                                      Text(
                                        'LUNAS',
                                        style: GoogleFonts.poppins(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w700,
                                          color: ConsultationTheme.green,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 28),
                    ] else if (_isLoading) ...[
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 24),
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          valueColor: AlwaysStoppedAnimation<Color>(
                              ConsultationTheme.primary),
                        ),
                      ),
                    ] else ...[
                      const SizedBox(height: 16),
                    ],

                    // ── 4. Tombol Interaktif ──
                    // Tombol Utama: Lanjut Chat Dokter
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        onPressed: _onLanjutChat,
                        icon: const Icon(
                          Icons.chat_bubble_rounded,
                          size: 18,
                        ),
                        label: Text(
                          'Lanjut Chat Dokter',
                          style: GoogleFonts.poppins(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.3,
                          ),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: ConsultationTheme.primary,
                          foregroundColor: Colors.white,
                          elevation: 0,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),

                    // Tombol Sekunder: Kembali ke Beranda
                    SizedBox(
                      width: double.infinity,
                      child: TextButton.icon(
                        onPressed: _onKembaliBeranda,
                        icon: const Icon(
                          Icons.home_outlined,
                          size: 18,
                          color: ConsultationTheme.secondaryText,
                        ),
                        label: Text(
                          'Kembali ke Beranda',
                          style: GoogleFonts.poppins(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                            color: ConsultationTheme.secondaryText,
                          ),
                        ),
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
