import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../screens/splash_screen.dart';
import '../screens/login_screen.dart';
import '../screens/register_screen.dart';
import '../screens/google_auth_screen.dart';
import '../screens/beranda_screen.dart';
import '../screens/placeholder_screen.dart';
import '../screens/screening/screening_gender_screen.dart';
import '../screens/screening/screening_birthdate_screen.dart';
import '../screens/screening/screening_history_screen.dart';
import '../screens/screening/screening_success_screen.dart';
import '../screens/prediction/disease_prediction_intro_screen.dart';
import '../screens/prediction/disease_prediction_screen.dart';
import '../screens/prediction/disease_prediction_result_screen.dart';
import '../screens/prediction/disease_prediction_history_screen.dart';
import '../screens/prediction/disease_prediction_history_detail_screen.dart';
import '../screens/food/catat_makanan_screen.dart';
import '../screens/food/ringkasan_makanan_screen.dart';
import '../screens/gastropedia/gastropedia_screen.dart';
import '../screens/gastropedia/gastropedia_category_screen.dart';
import '../screens/gastropedia/gastropedia_detail_screen.dart';
import '../screens/konsultasi/daftar_dokter_screen.dart';
import '../screens/konsultasi/detail_dokter_screen.dart';
import '../screens/konsultasi/ringkasan_pembayaran_screen.dart';
import '../screens/konsultasi/virtual_account_screen.dart';
import '../screens/konsultasi/payment_success_screen.dart';
import '../screens/konsultasi/chat_dokter_screen.dart';
import '../screens/konsultasi/riwayat_konsultasi_screen.dart';
import '../screens/berita/berita_list_screen.dart';
import '../screens/berita/berita_detail_screen.dart';
import '../models/reflux_prediction_model.dart';
import '../models/gastropedia_item_model.dart';
import '../models/doctor_model.dart';
import '../models/consultation_model.dart';
import '../screens/dashboard_dokter_screen.dart';
import '../screens/dashboard_admin_screen.dart';
import '../screens/admin/ensiklopedia_list_screen.dart';
import '../screens/admin/ensiklopedia_form_screen.dart';
import '../screens/admin/ensiklopedia_detail_screen.dart';
import '../screens/admin/berita_list_admin_screen.dart';
import '../screens/admin/berita_form_screen.dart';
import '../models/berita_article_model.dart';
import '../screens/admin/admin_profile_screen.dart';
import '../screens/admin/admin_notification_screen.dart';
import '../screens/admin/pemantauan_penilaian_screen.dart';
import '../screens/user_profile_screen.dart';
import '../screens/user_notifications_screen.dart';
import '../auth/biometric_gate.dart';

class AppRoutes {
  static const String initial = '/splash';
  static const String splash = '/splash';
  static const String login = '/login';
  static const String register = '/register';
  static const String googleAuth = '/google-auth';
  static const String beranda = '/beranda';
  static const String userNotifications = '/notifikasi';
  static const String notifikasi = '/notifikasi';
  static const String dokter = '/dokter';
  static const String doctorDashboard = '/doctor-dashboard';
  static const String adminDashboard = '/admin-dashboard';
  static const String userProfile = '/profil';
  static const String placeholder = '/placeholder';

  // Screening Flow Routes
  static const String screeningGender = '/screening/gender';
  static const String screeningBirthdate = '/screening/birthdate';
  static const String screeningHistory = '/screening/history';
  static const String screeningSuccess = '/screening/success';

  // Disease Prediction Routes
  static const String diseasePrediction = '/prediksi-penyakit';
  static const String diseasePredictionForm = '/prediksi-penyakit/form';
  static const String diseasePredictionResult = '/prediksi-penyakit/result';
  static const String diseasePredictionHistory = '/prediksi-penyakit/riwayat';
  static const String diseasePredictionHistoryLegacy = '/prediksi-penyakit/history';

  // Catat Makanan Route
  static const String catatMakanan = '/catat-makananmu';
  static const String ringkasanMakanan = '/ringkasan-makanan';

  // Gastropedia Routes
  static const String gastropedia = '/gastropedia';
  static const String gastropediaCategory = '/gastropedia/kategori';
  static const String gastropediaDetail = '/gastropedia/detail';

  // Konsultasi Dokter Routes
  static const String konsultasi = '/konsultasi';
  static const String konsulDokterAlias = '/konsul-dokter'; // alias dari menu beranda
  static const String consultationHistory = '/konsultasi/riwayat';
  // Route dinamis konsultasi — path parameter di-parse di onGenerateRoute:
  // /konsultasi/dokter/:doctorId
  // /konsultasi/pembayaran/:doctorId
  // /konsultasi/virtual-account/:consultationId
  // /konsultasi/payment-success/:consultationId
  // /konsultasi/chat/:consultationId

  // Berita Routes
  static const String berita = '/berita';
  static const String beritaDetail = '/berita/detail';

  // Admin Ensiklopedia Routes
  static const String adminEnsiklopedia = '/admin/ensiklopedia';
  static const String adminEnsiklopediaForm = '/admin/ensiklopedia/form';
  static const String adminEnsiklopediaDetail = '/admin/ensiklopedia/detail';

  // Admin Berita Routes
  static const String adminBerita = '/admin/berita';
  static const String adminBeritaForm = '/admin/berita/form';
  static const String adminProfile = '/admin/profil';
  static const String adminPenilaian = '/admin/penilaian';
  static const String adminNotifikasi = '/admin/notifikasi';

  /// Widget wrapper guard untuk rute admin.
  /// Jika bukan admin, tampilkan layar yang redirect ke login.
  static Widget _adminGuard(Widget child) {
    return _AdminRouteGuard(child: child);
  }

  /// Helper untuk membuat transisi halaman yang halus (fade + subtle slide 450ms)
  static PageRouteBuilder<T> _createSmoothRoute<T>(
    Widget page, {
    RouteSettings? settings,
    bool isFadeOnly = false,
  }) {
    return PageRouteBuilder<T>(
      settings: settings,
      transitionDuration: const Duration(milliseconds: 450),
      reverseTransitionDuration: const Duration(milliseconds: 350),
      pageBuilder: (context, animation, secondaryAnimation) => page,
      transitionsBuilder: (context, animation, secondaryAnimation, child) {
        final curved = CurvedAnimation(
          parent: animation,
          curve: Curves.easeInOutCubic,
        );

        if (isFadeOnly) {
          return FadeTransition(opacity: curved, child: child);
        }

        // Transisi slide halus ke atas/samping + fade
        return SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0.06, 0.0),
            end: Offset.zero,
          ).animate(curved),
          child: FadeTransition(opacity: curved, child: child),
        );
      },
    );
  }

  static Route<dynamic> onGenerateRoute(RouteSettings settings) {
    final rawName = settings.name ?? '';
    final uri = Uri.parse(rawName);

    // ── Konsultasi: Dynamic Routes ─────────────────────────────────────────

    // /konsultasi/dokter/:doctorId → Detail Dokter
    if (uri.pathSegments.length == 3 &&
        uri.pathSegments[0] == 'konsultasi' &&
        uri.pathSegments[1] == 'dokter') {
      final doctorId = uri.pathSegments[2];
      final initialDoctor = settings.arguments is DoctorModel
          ? settings.arguments as DoctorModel
          : null;
      return _createSmoothRoute(
        DetailDokterScreen(doctorId: doctorId, initialDoctor: initialDoctor),
        settings: settings,
      );
    }

    // /konsultasi/pembayaran/:doctorId → Ringkasan Pembayaran
    if (uri.pathSegments.length == 3 &&
        uri.pathSegments[0] == 'konsultasi' &&
        uri.pathSegments[1] == 'pembayaran') {
      final doctor = settings.arguments is DoctorModel
          ? settings.arguments as DoctorModel
          : null;
      if (doctor != null) {
        return _createSmoothRoute(
          RingkasanPembayaranScreen(doctor: doctor),
          settings: settings,
        );
      }
      // Fallback jika tidak ada argumen dokter
      return _createSmoothRoute(
        const DaftarDokterScreen(),
        settings: settings,
      );
    }

    // /konsultasi/virtual-account/:consultationId → Virtual Account
    if (uri.pathSegments.length == 3 &&
        uri.pathSegments[0] == 'konsultasi' &&
        uri.pathSegments[1] == 'virtual-account') {
      final consultationId = uri.pathSegments[2];
      return _createSmoothRoute(
        VirtualAccountScreen(consultationId: consultationId),
        settings: settings,
      );
    }

    // /konsultasi/payment-success/:consultationId → Payment Success
    if (uri.pathSegments.length == 3 &&
        uri.pathSegments[0] == 'konsultasi' &&
        uri.pathSegments[1] == 'payment-success') {
      final consultationId = uri.pathSegments[2];
      final initialConsultation = settings.arguments is ConsultationModel
          ? settings.arguments as ConsultationModel
          : null;
      return _createSmoothRoute(
        PaymentSuccessScreen(
          consultationId: consultationId,
          initialConsultation: initialConsultation,
        ),
        settings: settings,
        isFadeOnly: true,
      );
    }

    // /konsultasi/chat/:consultationId → Chat Dokter
    if (uri.pathSegments.length == 3 &&
        uri.pathSegments[0] == 'konsultasi' &&
        uri.pathSegments[1] == 'chat') {
      final consultationId = uri.pathSegments[2];
      bool isDoctor = false;
      String? patientUid;
      ConsultationModel? initialConsultation;
      bool readOnly = false;

      if (settings.arguments is Map<String, dynamic>) {
        final args = settings.arguments as Map<String, dynamic>;
        isDoctor = args['isDoctor'] as bool? ?? false;
        patientUid = args['patientUid'] as String?;
        initialConsultation = args['initialConsultation'] as ConsultationModel?;
        readOnly = args['readOnly'] as bool? ?? false;
      }

      return _createSmoothRoute(
        ChatDokterScreen(
          consultationId: consultationId,
          isDoctor: isDoctor,
          patientUid: patientUid,
          initialConsultation: initialConsultation,
          readOnly: readOnly,
        ),
        settings: settings,
      );
    }

    // /konsultasi/riwayat → Riwayat Konsultasi Pasien
    if (uri.path == consultationHistory ||
        (uri.pathSegments.length == 2 &&
            uri.pathSegments[0] == 'konsultasi' &&
            uri.pathSegments[1] == 'riwayat')) {
      return _createSmoothRoute(
        const RiwayatKonsultasiScreen(),
        settings: settings,
      );
    }

    // ── Prediksi: Dynamic Routes ───────────────────────────────────────────

    // Dynamic Route untuk Detail Riwayat: /prediksi-penyakit/riwayat/:id atau /prediksi-penyakit/history/:id
    if (uri.pathSegments.length == 3 &&
        uri.pathSegments[0] == 'prediksi-penyakit' &&
        (uri.pathSegments[1] == 'riwayat' || uri.pathSegments[1] == 'history')) {
      final predictionId = uri.pathSegments[2];
      final initialResult = settings.arguments is RefluxPredictionResult
          ? settings.arguments as RefluxPredictionResult
          : null;

      return _createSmoothRoute(
        DiseasePredictionHistoryDetailScreen(
          predictionId: predictionId,
          initialResult: initialResult,
        ),
        settings: settings,
      );
    }

    // Dynamic Route untuk Daftar Riwayat
    if (uri.path == diseasePredictionHistory ||
        uri.path == diseasePredictionHistoryLegacy) {
      final args = settings.arguments is Map<String, dynamic>
          ? settings.arguments as Map<String, dynamic>
          : null;
      final newId = args?['newId'] as String?;
      return _createSmoothRoute(
        DiseasePredictionHistoryScreen(newId: newId),
        settings: settings,
      );
    }

    switch (settings.name) {
      case splash:
        return _createSmoothRoute(
          const SplashScreen(),
          settings: settings,
          isFadeOnly: true,
        );
      case login:
        return _createSmoothRoute(
          const LoginScreen(),
          settings: settings,
          isFadeOnly: true,
        );
      case register:
        return _createSmoothRoute(
          const RegisterScreen(),
          settings: settings,
        );
      case googleAuth:
        return _createSmoothRoute(
          const GoogleAuthScreen(),
          settings: settings,
        );
      case screeningGender:
        return _createSmoothRoute(
          const ScreeningGenderScreen(),
          settings: settings,
        );
      case screeningBirthdate:
        return _createSmoothRoute(
          const ScreeningBirthdateScreen(),
          settings: settings,
        );
      case screeningHistory:
        return _createSmoothRoute(
          const ScreeningHistoryScreen(),
          settings: settings,
        );
      case screeningSuccess:
        return _createSmoothRoute(
          const ScreeningSuccessScreen(),
          settings: settings,
          isFadeOnly: true,
        );
      case beranda:
        return _createSmoothRoute(
          const ExitConfirmScope(child: BerandaScreen()),
          settings: settings,
          isFadeOnly: true,
        );
      case userNotifications:
        return _createSmoothRoute(
          const UserNotificationsScreen(),
          settings: settings,
        );
      case dokter:
      case doctorDashboard:
        return _createSmoothRoute(
          const DoctorDashboardScreen(),
          settings: settings,
          isFadeOnly: true,
        );
      case adminDashboard:
        return _createSmoothRoute(
          const AdminDashboardScreen(),
          settings: settings,
          isFadeOnly: true,
        );
      case catatMakanan:
        return _createSmoothRoute(
          const CatatMakananScreen(),
          settings: settings,
        );
      case ringkasanMakanan:
        return _createSmoothRoute(
          const RingkasanMakananScreen(),
          settings: settings,
        );
      case diseasePrediction:
        return _createSmoothRoute(
          const DiseasePredictionIntroScreen(),
          settings: settings,
        );
      case diseasePredictionForm:
        return _createSmoothRoute(
          const DiseasePredictionScreen(),
          settings: settings,
        );
      case diseasePredictionHistory:
      case diseasePredictionHistoryLegacy:
        final histArgs = settings.arguments is Map<String, dynamic>
            ? settings.arguments as Map<String, dynamic>
            : null;
        final newId = histArgs?['newId'] as String?;
        return _createSmoothRoute(
          DiseasePredictionHistoryScreen(newId: newId),
          settings: settings,
        );
      case diseasePredictionResult:
        final args = settings.arguments as Map<String, dynamic>? ?? {};
        final result = args['result'] as RefluxPredictionResult?;
        final dietInput = args['dietInput'] as UserDietInput?;
        final alreadySaved = args['alreadySaved'] as bool? ?? false;
        if (result != null) {
          return _createSmoothRoute(
            DiseasePredictionResultScreen(
              result: result,
              dietInput: dietInput,
              alreadySaved: alreadySaved,
            ),
            settings: settings,
          );
        }
        return _createSmoothRoute(
          const DiseasePredictionScreen(),
          settings: settings,
        );
      case placeholder:
        final args = settings.arguments as Map<String, dynamic>? ?? {};
        return _createSmoothRoute(
          PlaceholderScreen(
            title: args['title'] as String? ?? 'Halaman Menu',
            description: args['description'] as String?,
          ),
          settings: settings,
        );
      case userProfile:
        return _createSmoothRoute(
          const UserProfileScreen(),
          settings: settings,
        );
      case gastropedia:
        return _createSmoothRoute(
          const GastropediaScreen(),
          settings: settings,
        );
      case gastropediaCategory:
        final isRec = settings.arguments == 'rekomendasi';
        final category = settings.arguments is GastropediaCategory
            ? settings.arguments as GastropediaCategory
            : (isRec ? null : GastropediaCategory.makanan);
        return _createSmoothRoute(
          GastropediaCategoryScreen(
            category: category,
            isRecommendationMode: isRec,
          ),
          settings: settings,
        );
      case gastropediaDetail:
        final item = settings.arguments is GastropediaItem
            ? settings.arguments as GastropediaItem
            : GastropediaData.items.first;
        return _createSmoothRoute(
          GastropediaDetailScreen(item: item),
          settings: settings,
        );
      // ── Konsultasi Dokter Routes ──────────────────────────────────────────
      case konsultasi:
      case konsulDokterAlias: // alias dari menu beranda (/konsul-dokter)
        return _createSmoothRoute(
          const DaftarDokterScreen(),
          settings: settings,
        );
      case berita:
        return _createSmoothRoute(
          const BeritaListScreen(),
          settings: settings,
        );
      case beritaDetail:
        final beritaId = settings.arguments is String
            ? settings.arguments as String
            : '';
        return _createSmoothRoute(
          BeritaDetailScreen(articleId: beritaId),
          settings: settings,
        );

      // ── Admin Ensiklopedia Routes (dengan guard role) ──────────────────────
      case adminEnsiklopedia:
        return _createSmoothRoute(
          _adminGuard(const EnsiklopediaListScreen()),
          settings: settings,
        );
      case adminEnsiklopediaForm:
        final args = settings.arguments as Map<String, dynamic>? ?? {};
        final adminName = args['adminName'] as String? ?? 'Admin';
        final adminId = args['adminId'] as String? ?? '';
        final initialEntry = args['initialEntry'];
        return _createSmoothRoute(
          _adminGuard(EnsiklopediaFormScreen(
            adminName: adminName,
            adminId: adminId,
            initialEntry: initialEntry,
          )),
          settings: settings,
        );
      case adminEnsiklopediaDetail:
        final detailArgs = settings.arguments as Map<String, dynamic>? ?? {};
        final entryId = detailArgs['entryId'] as String? ?? '';
        final adminName = detailArgs['adminName'] as String? ?? 'Admin';
        final adminId = detailArgs['adminId'] as String? ?? '';
        return _createSmoothRoute(
          _adminGuard(EnsiklopediaDetailScreen(
            entryId: entryId,
            adminName: adminName,
            adminId: adminId,
          )),
          settings: settings,
        );

      // ── Admin Berita Routes (dengan guard role) ────────────────────────────
      case adminBerita:
        final args = settings.arguments as Map<String, dynamic>? ?? {};
        final adminName = args['adminName'] as String? ?? 'Admin';
        final adminId = args['adminId'] as String? ?? '';
        return _createSmoothRoute(
          _adminGuard(BeritaListAdminScreen(
            adminName: adminName,
            adminId: adminId,
          )),
          settings: settings,
        );
      case adminBeritaForm:
        final args = settings.arguments as Map<String, dynamic>? ?? {};
        final adminName = args['adminName'] as String? ?? 'Admin';
        final adminId = args['adminId'] as String? ?? '';
        final initialArtikel = args['initialArtikel'] as BeritaArticle?;
        return _createSmoothRoute(
          _adminGuard(BeritaFormScreen(
            adminName: adminName,
            adminId: adminId,
            initialArtikel: initialArtikel,
          )),
          settings: settings,
        );
      case adminProfile:
        return _createSmoothRoute(
          _adminGuard(const AdminProfileScreen()),
          settings: settings,
        );
      case adminPenilaian:
        return _createSmoothRoute(
          _adminGuard(const PemantauanPenilaianScreen()),
          settings: settings,
        );
      case adminNotifikasi:
        final args = settings.arguments as Map<String, dynamic>? ?? {};
        final adminName = args['adminName'] as String? ?? 'Admin';
        final adminId = args['adminId'] as String? ?? '';
        return _createSmoothRoute(
          _adminGuard(AdminNotificationScreen(
            adminName: adminName,
            adminId: adminId,
          )),
          settings: settings,
        );

      default:
        return _createSmoothRoute(
          const LoginScreen(),
          settings: settings,
        );
    }
  }
}

/// Widget guard: hanya tampil jika user login sebagai admin.
/// Dokter / user biasa akan di-redirect ke halaman sesuai role-nya.
class _AdminRouteGuard extends StatefulWidget {
  final Widget child;
  const _AdminRouteGuard({required this.child});

  @override
  State<_AdminRouteGuard> createState() => _AdminRouteGuardState();
}

class _AdminRouteGuardState extends State<_AdminRouteGuard> {
  late Future<String?> _roleFuture;

  @override
  void initState() {
    super.initState();
    _roleFuture = _fetchRole();
  }

  Future<String?> _fetchRole() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return null;
    try {
      final doc = await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .get();
      return doc.data()?['role'] as String?;
    } catch (_) {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<String?>(
      future: _roleFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Scaffold(
            backgroundColor: Color(0xFFFAF4C8),
            body: Center(
              child: CircularProgressIndicator(color: Color(0xFF337AA3)),
            ),
          );
        }

        final role = snapshot.data;
        if (role == 'admin') {
          return widget.child;
        }

        // Redirect otomatis setelah frame pertama selesai
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          if (role == 'doctor' || role == 'dokter') {
            Navigator.pushNamedAndRemoveUntil(
                context, AppRoutes.doctorDashboard, (r) => false);
          } else {
            Navigator.pushNamedAndRemoveUntil(
                context, AppRoutes.login, (r) => false);
          }
        });

        return const Scaffold(
          backgroundColor: Color(0xFFFAF4C8),
          body: Center(
            child: CircularProgressIndicator(color: Color(0xFF337AA3)),
          ),
        );
      },
    );
  }
}
