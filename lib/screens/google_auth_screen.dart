import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:google_fonts/google_fonts.dart';
import '../constants/app_colors.dart';
import '../constants/app_assets.dart';
import '../firebase_options.dart';
import '../providers/app_state.dart';
import '../auth/biometric_service.dart';
import '../widgets/top_notification.dart';

class GoogleAuthScreen extends StatefulWidget {
  const GoogleAuthScreen({super.key});

  @override
  State<GoogleAuthScreen> createState() => _GoogleAuthScreenState();
}

class _GoogleAuthScreenState extends State<GoogleAuthScreen> {
  bool _isLoading = false;
  static bool _isGoogleSignInInitialized = false;

  static const String _webClientId =
      '360000290906-hsn7ebeukuas0bq56a1avq2m00nduknr.apps.googleusercontent.com';

  Future<void> _ensureGoogleSignInInitialized() async {
    if (!_isGoogleSignInInitialized) {
      await GoogleSignIn.instance.initialize(
        serverClientId: _webClientId,
      );
      _isGoogleSignInInitialized = true;
    }
  }

  bool _isSha1OrConfigError(String text) {
    final lower = text.toLowerCase();
    return lower.contains('28444') ||
        lower.contains('developer console') ||
        lower.contains('developer_error') ||
        lower.contains('account reauth failed') ||
        lower.contains('[16]') ||
        lower.contains('apiexception: 10') ||
        lower.contains('sign_in_failed') ||
        lower.contains('app-not-authorized') ||
        lower.contains('invalid-app-credential');
  }

  bool _isFirebaseAuthCanceled(FirebaseAuthException e) {
    final code = e.code.toLowerCase();
    final msg = (e.message ?? '').toLowerCase();
    return code == 'web-context-canceled' ||
        code == 'canceled' ||
        code == 'cancelled' ||
        code == 'popup-closed-by-user' ||
        code == 'cancelled-popup-request' ||
        msg.contains('canceled by the user') ||
        msg.contains('cancelled by the user');
  }

  Future<UserCredential> _authenticateWithFirebaseProvider() async {
    final googleProvider = GoogleAuthProvider()
      ..addScope('email')
      ..addScope('profile')
      ..setCustomParameters({'prompt': 'select_account'});

    if (kIsWeb) {
      return FirebaseAuth.instance.signInWithPopup(googleProvider);
    }
    return FirebaseAuth.instance.signInWithProvider(googleProvider);
  }

  Future<void> _signInWithGoogle() async {
    setState(() {
      _isLoading = true;
    });

    bool hadNativeConfigIssue = false;

    try {
      // Pastikan Firebase sudah terinisialisasi sebelum proses login
      if (Firebase.apps.isEmpty) {
        await Firebase.initializeApp(
          options: DefaultFirebaseOptions.currentPlatform,
        );
      }

      UserCredential userCredential;
      String? fallbackEmail;
      String? fallbackDisplayName;

      if (kIsWeb || !GoogleSignIn.instance.supportsAuthenticate()) {
        // Web / platform tanpa dukungan authenticate() langsung pakai Firebase OAuth
        userCredential = await _authenticateWithFirebaseProvider();
      } else {
        // Coba alur native Credential Manager terlebih dahulu
        await _ensureGoogleSignInInitialized();
        final attemptStart = DateTime.now();

        try {
          final googleUser = await GoogleSignIn.instance.authenticate();
          final GoogleSignInAuthentication googleAuth = googleUser.authentication;
          final String? idToken = googleAuth.idToken;

          if (idToken == null || idToken.isEmpty) {
            debugPrint('[GoogleAuth] ID token kosong, beralih ke Firebase OAuth provider.');
            userCredential = await _authenticateWithFirebaseProvider();
          } else {
            fallbackEmail = googleUser.email;
            fallbackDisplayName = googleUser.displayName;
            final OAuthCredential credential = GoogleAuthProvider.credential(
              idToken: idToken,
            );
            userCredential =
                await FirebaseAuth.instance.signInWithCredential(credential);
          }
        } on GoogleSignInException catch (e, s) {
          final elapsedMs =
              DateTime.now().difference(attemptStart).inMilliseconds;
          final desc = '${e.description ?? ''} ${e.code}';
          debugPrint(
            '[GoogleAuth] GoogleSignInException (${elapsedMs}ms): code=${e.code}, desc=${e.description}\n$s',
          );

          hadNativeConfigIssue = _isSha1OrConfigError(desc);

          // Hanya anggap batal manual jika pengguna memang menutup dialog picker,
          // bukan abort instan Credential Manager (< 700ms) atau error konfigurasi.
          final isGenuineUserCancel =
              e.code == GoogleSignInExceptionCode.canceled &&
              !hadNativeConfigIssue &&
              elapsedMs >= 700;

          if (isGenuineUserCancel) {
            if (!mounted) return;
            setState(() => _isLoading = false);
            return;
          }

          // Fallback ke Firebase OAuth (Chrome Custom Tab) agar pilihan akun Google tetap muncul
          // pada perangkat yang bermasalah dengan Android Credential Manager.
          debugPrint(
            '[GoogleAuth] Native Credential Manager gagal (${e.code}), mencoba fallback Firebase OAuth...',
          );
          userCredential = await _authenticateWithFirebaseProvider();
        } on UnsupportedError catch (e) {
          debugPrint('[GoogleAuth] UnsupportedError pada native sign-in ($e), memakai fallback.');
          userCredential = await _authenticateWithFirebaseProvider();
        }
      }

      if (userCredential.user != null) {
        final uid = userCredential.user!.uid;
        final email = userCredential.user!.email ?? fallbackEmail ?? '';

        // Simpan riwayat login ke Firestore (dibalut try-catch agar kegagalan log tidak memblokir login)
        try {
          await FirebaseFirestore.instance.collection('login_history').add({
            'user_id': uid,
            'email': email,
            'waktu_login': Timestamp.now(),
          }).timeout(const Duration(seconds: 5));
        } catch (e) {
          debugPrint('[GoogleAuth] Gagal mencatat login history: $e');
        }

        bool hasCompletedScreening = false;
        final defaultName =
            email.contains('@') ? email.split('@')[0] : 'Pengguna';
        String userName = userCredential.user?.displayName ??
            fallbackDisplayName ??
            defaultName;
        if (userName.isNotEmpty && userName == defaultName) {
          userName = userName[0].toUpperCase() + userName.substring(1);
        }

        // Cek dan ambil dokumen user dari Firestore
        final userDocRef = FirebaseFirestore.instance.collection('users').doc(uid);
        DocumentSnapshot<Map<String, dynamic>>? userDoc;
        try {
          userDoc = await userDocRef.get().timeout(const Duration(seconds: 10));
        } catch (e) {
          debugPrint('[GoogleAuth] Gagal membaca data user dari Firestore: $e');
        }

        if (userDoc == null || !userDoc.exists) {
          // Pengguna baru mendaftar lewat Google -> set role 'pengguna'
          try {
            await userDocRef.set({
              'nama': userName,
              'email': email,
              'role': 'pengguna',
              'tanggal_daftar': Timestamp.now(),
              'hasCompletedScreening': false,
            }, SetOptions(merge: true));
          } catch (e) {
            debugPrint('[GoogleAuth] Gagal membuat dokumen user di Firestore: $e');
          }
        } else {
          // Dokumen user sudah ada
          final data = userDoc.data();
          if (data != null) {
            final rawRole = data['role'] as String?;
            if (rawRole == 'doctor' || rawRole == 'dokter') {
              if (!mounted) return;
              setState(() => _isLoading = false);
              Navigator.pushNamedAndRemoveUntil(context, '/dokter', (route) => false);
              return;
            } else if (rawRole == 'admin') {
              if (!mounted) return;
              setState(() => _isLoading = false);
              Navigator.pushNamedAndRemoveUntil(context, '/admin-dashboard', (route) => false);
              return;
            }
            hasCompletedScreening = data['hasCompletedScreening'] == true;
            userName = data['nama'] ?? userName;
          }
        }

        if (!mounted) return;

        final appState = AppState.of(context);
        appState.loginWithGoogle(userName, email);

        setState(() {
          _isLoading = false;
        });

        await BiometricService.instance.maybeOfferBiometricAfterLogin(context, uid: uid);
        if (!mounted) return;

        if (!hasCompletedScreening) {
          Navigator.pushNamedAndRemoveUntil(context, '/screening/gender', (route) => false);
        } else {
          Navigator.pushNamedAndRemoveUntil(context, '/beranda', (route) => false);
        }
      } else {
        if (!mounted) return;
        setState(() => _isLoading = false);
        TopNotification.showError(context, 'Gagal mengautentikasi pengguna.');
      }
    } on FirebaseAuthException catch (e, s) {
      debugPrint(
        '[GoogleAuth] FirebaseAuthException: code=${e.code}, msg=${e.message}\n$s',
      );
      if (!mounted) return;
      setState(() {
        _isLoading = false;
      });

      if (_isFirebaseAuthCanceled(e)) {
        return;
      }

      final detail = '${e.code} ${e.message ?? ''}';
      String msg = 'Terjadi kendala saat login dengan Google (${e.code}).';
      if (hadNativeConfigIssue || _isSha1OrConfigError(detail)) {
        msg = 'Gagal login Google: SHA-1 keystore laptop ini belum terdaftar di Firebase Console.';
      } else if (e.code == 'network-request-failed') {
        msg = 'Koneksi jaringan bermasalah. Periksa internet Anda.';
      } else if (e.code == 'operation-not-allowed') {
        msg = 'Login Google belum diaktifkan di Firebase Authentication.';
      }

      TopNotification.showError(context, msg);
    } on GoogleSignInException catch (e, s) {
      debugPrint('[GoogleAuth] GoogleSignInException: code=${e.code}, desc=${e.description}\n$s');
      if (!mounted) return;
      setState(() {
        _isLoading = false;
      });

      final desc = '${e.description ?? ''} ${e.code}';
      String msg = 'Terjadi kendala saat login dengan Google.';
      if (hadNativeConfigIssue || _isSha1OrConfigError(desc)) {
        msg = 'Gagal login Google: SHA-1 keystore laptop ini belum terdaftar di Firebase Console.';
      }

      TopNotification.showError(context, msg);
    } catch (e, s) {
      debugPrint('[GoogleAuth] General Exception: $e\n$s');
      if (!mounted) return;
      setState(() {
        _isLoading = false;
      });

      final errStr = e.toString();
      String msg = 'Terjadi kendala saat login dengan Google. Silakan coba kembali.';
      if (hadNativeConfigIssue || _isSha1OrConfigError(errStr)) {
        msg = 'Gagal login Google: SHA-1 keystore laptop ini belum terdaftar di Firebase Console.';
      } else if (errStr.toLowerCase().contains('network')) {
        msg = 'Koneksi jaringan bermasalah. Periksa internet Anda.';
      }

      TopNotification.showError(context, msg);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.paddingOf(context).bottom;

    return Scaffold(
      body: Container(
        width: double.infinity,
        height: double.infinity,
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Color(0xFFFCFBF7),
              Color(0xFFF7F4EB),
              Color(0xFFF2EEDB),
            ],
          ),
        ),
        child: SafeArea(
          bottom: false,
          child: LayoutBuilder(
            builder: (context, constraints) {
              return SingleChildScrollView(
                physics: const BouncingScrollPhysics(),
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: constraints.maxHeight),
                  child: IntrinsicHeight(
                    child: Column(
                      children: [
                        // Bagian Atas (50% Layar): Logo LAMON Diperbesar & Presisi di Tengah
                        Expanded(
                          flex: 5,
                          child: Center(
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Container(
                                    width: 170,
                                    height: 170,
                                    padding: const EdgeInsets.all(20),
                                    decoration: BoxDecoration(
                                      color: Colors.white,
                                      shape: BoxShape.circle,
                                      border: Border.all(
                                        color: const Color(0xFF276F8F).withValues(alpha: 0.20),
                                        width: 3.0,
                                      ),
                                      boxShadow: [
                                        BoxShadow(
                                          color: const Color(0xFF1C4E68).withValues(alpha: 0.10),
                                          blurRadius: 28,
                                          offset: const Offset(0, 10),
                                        ),
                                      ],
                                    ),
                                    child: Image.asset(AppAssets.logo, fit: BoxFit.contain),
                                  ),
                                  const SizedBox(height: 14),
                                  Text(
                                    'LAMON',
                                    style: GoogleFonts.poppins(
                                      fontSize: 22,
                                      fontWeight: FontWeight.w800,
                                      color: const Color(0xFF1C4E68),
                                      letterSpacing: 1.5,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),

                        // Bagian Bawah (50% Layar): Card Putih Melengkung Selaras di Tengah Rata Atas-Bawah
                        Expanded(
                          flex: 5,
                          child: Container(
                            width: double.infinity,
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: const BorderRadius.vertical(top: Radius.circular(36)),
                              border: Border.all(color: const Color(0xFFEBE3D0), width: 1.2),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.05),
                                  blurRadius: 20,
                                  offset: const Offset(0, -6),
                                ),
                              ],
                            ),
                            padding: EdgeInsets.fromLTRB(26, 28, 26, 24 + bottomInset),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: [
                                Column(
                                  children: [
                                    Text(
                                      'Login Google',
                                      textAlign: TextAlign.center,
                                      style: GoogleFonts.poppins(
                                        fontSize: 24,
                                        fontWeight: FontWeight.w800,
                                        color: const Color(0xFF1C4E68),
                                        letterSpacing: -0.3,
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      'Untuk Melanjutkan ke LAMON',
                                      textAlign: TextAlign.center,
                                      style: GoogleFonts.poppins(
                                        fontSize: 14.5,
                                        fontWeight: FontWeight.w600,
                                        color: const Color(0xFF276F8F),
                                        height: 1.4,
                                      ),
                                    ),
                                  ],
                                ),

                                // Tombol Solid Teal: Lanjutkan dengan Google
                                SizedBox(
                                  width: double.infinity,
                                  height: 54,
                                  child: ElevatedButton(
                                    onPressed: _isLoading ? null : _signInWithGoogle,
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: const Color(0xFF276F8F),
                                      foregroundColor: Colors.white,
                                      disabledBackgroundColor: const Color(0xFF276F8F).withValues(alpha: 0.5),
                                      elevation: 1.5,
                                      shadowColor: const Color(0xFF276F8F).withValues(alpha: 0.35),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(16),
                                      ),
                                    ),
                                    child: _isLoading
                                        ? const SizedBox(
                                            width: 22,
                                            height: 22,
                                            child: CircularProgressIndicator(
                                              strokeWidth: 2.4,
                                              valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                                            ),
                                          )
                                        : Text(
                                            'Lanjutkan dengan Google',
                                            style: GoogleFonts.poppins(
                                              fontSize: 15,
                                              fontWeight: FontWeight.w700,
                                              letterSpacing: 0.2,
                                            ),
                                          ),
                                  ),
                                ),

                                // Tulisan-tulisan Kebijakan Privasi di Bawah Tombol
                                Text(
                                  'Untuk melanjutkan, Google akan membagikan nama, alamat email, dan foto profil Anda ke LAMON. Sebelum menggunakan aplikasi ini, tinjau kebijakan privasi dan persyaratan layanan-nya',
                                  textAlign: TextAlign.center,
                                  style: GoogleFonts.poppins(
                                    fontSize: 12.5,
                                    height: 1.5,
                                    color: const Color(0xFF5A7184),
                                    fontWeight: FontWeight.w400,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}
