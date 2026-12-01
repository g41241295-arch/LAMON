import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import '../models/food_entry_model.dart';
import '../models/nutrition_summary_record.dart';
import '../utils/food_summary_calculator.dart';

/// Repository untuk menyambungkan dan menyinkronkan hasil persentase
/// Ringkasan Nutrisi Harian ke Cloud Firestore.
///
/// Struktur koleksi Firestore (ditulis secara atomik via WriteBatch):
/// - Koleksi utama   : `ringkasan_nutrisi_harian/{uid}_{tanggal}`
/// - Sub-koleksi user: `users/{uid}/nutrition_summaries/{tanggal}`
///
/// Dengan struktur ganda ini (konsisten dengan `prediksi_penyakit` &
/// `users/{uid}/prediction_history`), setiap hasil persentase harian mudah
/// dipantau baik dari root Firebase Console maupun dari profil masing-masing user.
class NutritionSummaryRepository {
  /// Nama koleksi top-level Firestore untuk ringkasan nutrisi harian.
  static const String summaryCollection = 'ringkasan_nutrisi_harian';

  /// Nama sub-koleksi di bawah `users/{uid}`.
  static const String userSubcollection = 'nutrition_summaries';

  final FirebaseFirestore? _customDb;
  final FirebaseAuth? _customAuth;

  NutritionSummaryRepository({
    FirebaseFirestore? firestore,
    FirebaseAuth? auth,
  })  : _customDb = firestore,
        _customAuth = auth;

  /// Cek apakah Firebase sudah terinisialisasi.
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

  /// Referensi sub-koleksi `users/{uid}/nutrition_summaries` milik user aktif.
  CollectionReference<Map<String, dynamic>>? get _userSummariesRef {
    final uid = _auth?.currentUser?.uid;
    final db = _db;
    if (uid == null || db == null) return null;
    return db.collection('users').doc(uid).collection(userSubcollection);
  }

  /// Referensi koleksi top-level `ringkasan_nutrisi_harian`.
  CollectionReference<Map<String, dynamic>>? get _topLevelSummariesRef {
    final db = _db;
    if (db == null) return null;
    return db.collection(summaryCollection);
  }

  String? get currentUserId => _auth?.currentUser?.uid;

  bool get isAuthenticated => _auth?.currentUser != null;

  /// Menyimpan satu dokumen ringkasan nutrisi harian secara atomik ke:
  /// 1. `users/{uid}/nutrition_summaries/{tanggal}`
  /// 2. `ringkasan_nutrisi_harian/{uid}_{tanggal}`
  Future<void> save(NutritionSummaryRecord record) async {
    try {
      final db = _db;
      final user = _auth?.currentUser;
      final userRef = _userSummariesRef;
      final topRef = _topLevelSummariesRef;
      if (db == null || user == null || userRef == null || topRef == null) {
        throw Exception('User belum login. Silakan login terlebih dahulu.');
      }
      if (record.tanggal.isEmpty) {
        throw Exception('Tanggal ringkasan tidak valid.');
      }

      final topDocId = NutritionSummaryRecord.buildDocId(
        user.uid,
        record.tanggal,
      );
      final payload = record.toFirestore(
        userId: user.uid,
        userEmail: user.email,
      );

      final batch = db.batch();
      batch.set(userRef.doc(record.tanggal), payload);
      batch.set(topRef.doc(topDocId), payload);
      await batch.commit();

      debugPrint(
        '[NutritionSummaryRepository] Berhasil menyimpan ringkasan ke Firestore '
        '($summaryCollection/$topDocId & users/${user.uid}/$userSubcollection/${record.tanggal})',
      );
    } catch (e) {
      if (e is FirebaseException) {
        debugPrint(
          '[NutritionSummaryRepository] FirebaseException: ${e.code} - ${e.message}',
        );
        throw Exception('Gagal menyimpan ke Firestore (${e.code}): ${e.message}');
      } else {
        debugPrint('[NutritionSummaryRepository] Error: $e');
        rethrow;
      }
    }
  }

  /// Menyimpan otomatis ringkasan harian jika pengguna login & Firebase siap.
  /// Tidak melempar error agar tidak mengganggu alur UI jika sedang offline.
  Future<bool> autoSaveIfAuthenticated(NutritionSummaryRecord record) async {
    if (!isFirebaseAvailable || !isAuthenticated) {
      return false;
    }
    try {
      await save(record);
      return true;
    } catch (e) {
      debugPrint('[NutritionSummaryRepository] Auto-save dilewati: $e');
      return false;
    }
  }

  /// Menghitung dan menyinkronkan ringkasan untuk satu tanggal dari daftar
  /// [FoodEntry] pada tanggal tersebut.
  Future<NutritionSummaryRecord?> syncDateFromEntries({
    required String tanggal,
    required List<FoodEntry> dayEntries,
  }) async {
    if (tanggal.isEmpty || dayEntries.isEmpty) return null;

    final user = _auth?.currentUser;
    final calc = FoodSummaryCalculator(
      entries: dayEntries,
      uniqueDates: [tanggal],
    );
    final record = NutritionSummaryRecord.fromCalculator(
      tanggal: tanggal,
      calculator: calc,
      userId: user?.uid ?? '',
      userEmail: user?.email,
      updatedAt: DateTime.now(),
    );

    await autoSaveIfAuthenticated(record);
    return record;
  }

  /// Mengelompokkan seluruh [allEntries] berdasarkan tanggal, menghitung
  /// ringkasan harian masing-masing tanggal, dan menyinkronkan tanggal yang
  /// belum tersimpan atau mengalami perubahan ke Firestore secara batch.
  ///
  /// Mengembalikan jumlah tanggal yang berhasil ditulis ke Firestore.
  Future<int> syncAllDailySummaries({
    required List<FoodEntry> allEntries,
    Map<String, NutritionSummaryRecord>? existingByDate,
  }) async {
    if (!isFirebaseAvailable || !isAuthenticated || allEntries.isEmpty) {
      return 0;
    }

    final db = _db;
    final user = _auth?.currentUser;
    final userRef = _userSummariesRef;
    final topRef = _topLevelSummariesRef;
    if (db == null || user == null || userRef == null || topRef == null) {
      return 0;
    }

    final grouped = <String, List<FoodEntry>>{};
    for (final entry in allEntries) {
      if (entry.tanggal.isEmpty) continue;
      grouped.putIfAbsent(entry.tanggal, () => []).add(entry);
    }
    if (grouped.isEmpty) return 0;

    Map<String, NutritionSummaryRecord> existingMap;
    if (existingByDate != null) {
      existingMap = existingByDate;
    } else {
      final fetched = await fetchAllSafe();
      existingMap = {for (final r in fetched) r.tanggal: r};
    }

    final toWrite = <NutritionSummaryRecord>[];
    for (final mapEntry in grouped.entries) {
      final tanggal = mapEntry.key;
      final dayEntries = mapEntry.value;
      final calc = FoodSummaryCalculator(
        entries: dayEntries,
        uniqueDates: [tanggal],
      );
      final computed = NutritionSummaryRecord.fromCalculator(
        tanggal: tanggal,
        calculator: calc,
        userId: user.uid,
        userEmail: user.email,
        updatedAt: DateTime.now(),
      );

      final existing = existingMap[tanggal];
      if (existing == null || !computed.hasSameMetricsAs(existing)) {
        toWrite.add(computed);
      }
    }

    if (toWrite.isEmpty) {
      return 0;
    }

    // Setiap record menghasilkan 2 operasi batch (user subcollection + top-level).
    // Batas Firestore adalah 500 operasi per batch → gunakan chunk maksimal 200 record.
    const chunkSize = 200;
    int syncedCount = 0;

    for (int i = 0; i < toWrite.length; i += chunkSize) {
      final chunk = toWrite.sublist(
        i,
        (i + chunkSize > toWrite.length) ? toWrite.length : i + chunkSize,
      );
      final batch = db.batch();
      for (final record in chunk) {
        final topDocId = NutritionSummaryRecord.buildDocId(
          user.uid,
          record.tanggal,
        );
        final payload = record.toFirestore(
          userId: user.uid,
          userEmail: user.email,
        );
        batch.set(userRef.doc(record.tanggal), payload);
        batch.set(topRef.doc(topDocId), payload);
      }
      await batch.commit();
      syncedCount += chunk.length;
    }

    debugPrint(
      '[NutritionSummaryRepository] Sinkronisasi batch selesai: '
      '$syncedCount tanggal diperbarui di Firestore.',
    );
    return syncedCount;
  }

  /// Mengambil semua ringkasan nutrisi harian milik user saat ini dari
  /// `users/{uid}/nutrition_summaries`, terurut descending berdasarkan `tanggal`.
  Future<List<NutritionSummaryRecord>> fetchAll() async {
    try {
      final ref = _userSummariesRef;
      if (ref == null) {
        debugPrint(
          '[NutritionSummaryRepository] fetchAll: Tidak ada user yang login.',
        );
        return [];
      }

      final snapshot = await ref.get();
      final records = snapshot.docs
          .map((doc) => NutritionSummaryRecord.fromFirestore(doc))
          .where((r) => r.tanggal.isNotEmpty)
          .toList()
        ..sort((a, b) => b.tanggal.compareTo(a.tanggal));

      return records;
    } catch (e) {
      debugPrint('[NutritionSummaryRepository] GAGAL mengambil ringkasan: $e');
      rethrow;
    }
  }

  /// Versi aman dari [fetchAll] yang mengembalikan list kosong bila gagal.
  Future<List<NutritionSummaryRecord>> fetchAllSafe() async {
    try {
      return await fetchAll();
    } catch (_) {
      return [];
    }
  }

  /// Mengambil ringkasan nutrisi untuk satu tanggal spesifik (`yyyy-MM-dd`).
  Future<NutritionSummaryRecord?> fetchByDate(String tanggal) async {
    try {
      final ref = _userSummariesRef;
      if (ref == null || tanggal.isEmpty) return null;

      final doc = await ref.doc(tanggal).get();
      if (!doc.exists || doc.data() == null) return null;

      return NutritionSummaryRecord.fromFirestore(doc);
    } catch (e) {
      debugPrint(
        '[NutritionSummaryRepository] GAGAL mengambil ringkasan $tanggal: $e',
      );
      return null;
    }
  }

  /// Stream realtime untuk memantau perubahan ringkasan nutrisi harian milik user.
  Stream<List<NutritionSummaryRecord>> watchAll() {
    final ref = _userSummariesRef;
    if (ref == null) {
      return Stream.value(const <NutritionSummaryRecord>[]);
    }

    return ref.snapshots().map((snapshot) {
      final records = snapshot.docs
          .map((doc) => NutritionSummaryRecord.fromFirestore(doc))
          .where((r) => r.tanggal.isNotEmpty)
          .toList()
        ..sort((a, b) => b.tanggal.compareTo(a.tanggal));
      return records;
    });
  }

  /// Menghapus dokumen ringkasan harian untuk daftar tanggal tertentu dari
  /// kedua koleksi Firestore.
  Future<void> deleteByDates(Iterable<String> dates) async {
    final db = _db;
    final user = _auth?.currentUser;
    final userRef = _userSummariesRef;
    final topRef = _topLevelSummariesRef;
    if (db == null || user == null || userRef == null || topRef == null) {
      return;
    }

    final uniqueDates = dates.where((d) => d.isNotEmpty).toSet().toList();
    if (uniqueDates.isEmpty) return;

    const chunkSize = 200;
    for (int i = 0; i < uniqueDates.length; i += chunkSize) {
      final chunk = uniqueDates.sublist(
        i,
        (i + chunkSize > uniqueDates.length) ? uniqueDates.length : i + chunkSize,
      );
      final batch = db.batch();
      for (final tanggal in chunk) {
        final topDocId = NutritionSummaryRecord.buildDocId(user.uid, tanggal);
        batch.delete(userRef.doc(tanggal));
        batch.delete(topRef.doc(topDocId));
      }
      await batch.commit();
    }
  }
}
