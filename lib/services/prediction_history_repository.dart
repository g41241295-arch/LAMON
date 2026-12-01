import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import '../models/reflux_prediction_model.dart';

/// Repository untuk mengelola penyimpanan dan pengambilan data prediksi
/// refluks asam lambung pada Cloud Firestore.
///
/// Perhitungan probabilitas risiko tetap berjalan secara lokal (on-device)
/// menggunakan file model Random Forest (`assets/ml/random_forest_model.bin`),
/// sedangkan Cloud Firestore menyimpan:
/// 1. Variabel input yang dipilih pengguna (`selectedVariables` & `dietInput`)
/// 2. Hasil prediksi penyakit dalam persentase (`riskPercentage`, `riskCategory`)
/// 3. Faktor dominan dan rekomendasi
///
/// Struktur koleksi Firestore (ditulis secara atomik via WriteBatch):
/// - Koleksi utama   : `prediksi_penyakit/{predictionId}`
/// - Sub-koleksi user: `users/{uid}/prediction_history/{predictionId}`
class PredictionHistoryRepository {
  /// Nama koleksi top-level Firestore untuk data prediksi penyakit.
  static const String predictionCollection = 'prediksi_penyakit';

  final FirebaseFirestore? _customDb;
  final FirebaseAuth? _customAuth;

  PredictionHistoryRepository({
    FirebaseFirestore? firestore,
    FirebaseAuth? auth,
  })  : _customDb = firestore,
        _customAuth = auth;

  /// Cek apakah Firebase sudah terinisialisasi
  bool get isFirebaseAvailable {
    try {
      return Firebase.apps.isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  FirebaseFirestore? get _db {
    if (_customDb != null) return _customDb;
    try {
      if (!isFirebaseAvailable) return null;
      return FirebaseFirestore.instance;
    } catch (_) {
      return null;
    }
  }

  FirebaseAuth? get _auth {
    if (_customAuth != null) return _customAuth;
    try {
      if (!isFirebaseAvailable) return null;
      return FirebaseAuth.instance;
    } catch (_) {
      return null;
    }
  }

  /// Mendapatkan referensi sub-koleksi prediction_history milik user yang aktif.
  CollectionReference<Map<String, dynamic>>? get _historyRef {
    final uid = _auth?.currentUser?.uid;
    final db = _db;
    if (uid == null || db == null) return null;
    return db.collection('users').doc(uid).collection('prediction_history');
  }

  /// Mendapatkan referensi koleksi top-level `prediksi_penyakit`.
  CollectionReference<Map<String, dynamic>>? get _predictionsRef {
    final db = _db;
    if (db == null) return null;
    return db.collection(predictionCollection);
  }

  /// ID user yang saat ini sedang login, jika ada.
  String? get currentUserId => _auth?.currentUser?.uid;

  /// Apakah user sedang terautentikasi.
  bool get isAuthenticated => _auth?.currentUser != null;

  /// Menyimpan satu hasil prediksi (variabel pilihan pengguna + hasil persentase)
  /// ke Firestore secara atomik di:
  /// 1. `prediksi_penyakit/{docId}` (koleksi utama)
  /// 2. `users/{uid}/prediction_history/{docId}` (riwayat pribadi user)
  ///
  /// Menggunakan [result.id] sebagai document ID untuk mencegah duplikasi.
  /// Melempar [Exception] jika user belum login atau penyimpanan gagal.
  Future<void> save(RefluxPredictionResult result) async {
    try {
      final db = _db;
      final user = _auth?.currentUser;
      final historyRef = _historyRef;
      final predictionsRef = _predictionsRef;
      if (db == null || user == null || historyRef == null || predictionsRef == null) {
        throw Exception('User belum login. Silakan login terlebih dahulu.');
      }

      final docId = result.id.isNotEmpty
          ? result.id
          : 'pred_${result.createdAt.millisecondsSinceEpoch}';

      final payload = result.toFirestore(
        userId: user.uid,
        userEmail: user.email,
      );

      final batch = db.batch();
      batch.set(historyRef.doc(docId), payload);
      batch.set(predictionsRef.doc(docId), payload);
      await batch.commit();

      debugPrint(
        '[PredictionHistoryRepository] Berhasil menyimpan ke Firestore '
        '(prediksi_penyakit/$docId & users/${user.uid}/prediction_history/$docId)',
      );
    } catch (e) {
      if (e is FirebaseException) {
        debugPrint(
          '[PredictionHistoryRepository] FirebaseException: ${e.code} - ${e.message}',
        );
        throw Exception('Gagal menyimpan ke Firestore (${e.code}): ${e.message}');
      } else {
        debugPrint('[PredictionHistoryRepository] Error: $e');
        rethrow;
      }
    }
  }

  /// Menyimpan otomatis hasil prediksi ke Firestore jika pengguna sedang login.
  /// Tidak melempar error jika user belum login atau perangkat sedang offline,
  /// sehingga hasil prediksi lokal Random Forest tetap langsung tampil.
  Future<bool> autoSaveIfAuthenticated(RefluxPredictionResult result) async {
    if (!isFirebaseAvailable || !isAuthenticated) {
      return false;
    }
    try {
      await save(result);
      return true;
    } catch (e) {
      debugPrint('[PredictionHistoryRepository] Auto-save dilewati: $e');
      return false;
    }
  }

  /// Mengambil semua riwayat pemeriksaan milik user saat ini,
  /// diurutkan dari yang paling baru (`createdAt` descending).
  Future<List<RefluxPredictionResult>> fetchAll() async {
    try {
      final ref = _historyRef;
      if (ref == null) {
        debugPrint(
          '[PredictionHistoryRepository] fetchAll: Tidak ada user yang login.',
        );
        return [];
      }

      final snapshot = await ref.orderBy('createdAt', descending: true).get();

      return snapshot.docs
          .map((doc) => RefluxPredictionResult.fromFirestore(doc))
          .toList();
    } catch (e) {
      debugPrint('[PredictionHistoryRepository] GAGAL mengambil riwayat: $e');
      rethrow;
    }
  }

  /// Stream realtime untuk memantau perubahan daftar riwayat milik user aktif.
  Stream<List<RefluxPredictionResult>> watchAll() {
    final ref = _historyRef;
    if (ref == null) {
      return Stream.value(<RefluxPredictionResult>[]);
    }

    return ref
        .orderBy('createdAt', descending: true)
        .snapshots()
        .map((snapshot) {
      return snapshot.docs
          .map((doc) => RefluxPredictionResult.fromFirestore(doc))
          .toList();
    });
  }

  /// Mengambil satu riwayat spesifik berdasarkan document ID.
  /// Digunakan oleh halaman detail jika dibuka tanpa argumen memori.
  Future<RefluxPredictionResult?> fetchById(String id) async {
    try {
      final ref = _historyRef;
      if (ref == null) return null;

      final doc = await ref.doc(id).get();
      if (!doc.exists || doc.data() == null) {
        return null;
      }

      return RefluxPredictionResult.fromFirestore(doc);
    } catch (e) {
      debugPrint('[PredictionHistoryRepository] GAGAL mengambil riwayat $id: $e');
      return null;
    }
  }
}
