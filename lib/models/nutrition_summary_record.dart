import 'package:cloud_firestore/cloud_firestore.dart';
import 'food_entry_model.dart';
import '../utils/food_summary_calculator.dart';

/// Metrik beban harian (Beban Pikiran atau Beban Aktivitas) untuk satu hari.
class DailyLoadMetric {
  final int percentage;
  final double average;
  final bool hasData;

  const DailyLoadMetric({
    required this.percentage,
    required this.average,
    required this.hasData,
  });

  Map<String, dynamic> toMap() {
    return {
      'percentage': percentage,
      'average': double.parse(average.toStringAsFixed(1)),
      'hasData': hasData,
    };
  }

  factory DailyLoadMetric.fromMap(Map<String, dynamic>? data) {
    if (data == null) {
      return const DailyLoadMetric(percentage: 0, average: 0.0, hasData: false);
    }
    return DailyLoadMetric(
      percentage: (data['percentage'] as num?)?.toInt() ?? 0,
      average: (data['average'] as num?)?.toDouble() ?? 0.0,
      hasData: data['hasData'] as bool? ?? false,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is DailyLoadMetric &&
        other.percentage == percentage &&
        other.average.toStringAsFixed(1) == average.toStringAsFixed(1) &&
        other.hasData == hasData;
  }

  @override
  int get hashCode =>
      Object.hash(percentage, average.toStringAsFixed(1), hasData);
}

/// Model hasil kalkulasi Ringkasan Nutrisi Harian per tanggal yang disimpan
/// ke Cloud Firestore.
///
/// Menyimpan seluruh hasil evaluasi dan persentase dari 3 sesi makan harian
/// (Sarapan, Makan Siang, Makan Malam):
/// - Status risiko kesehatan lambung (skor, level, label, faktor pemicu)
/// - Asupan nutrisi harian (kalori, protein, karbohidrat, lemak & persentasenya)
/// - Komposisi makanan (persentase Junk Food vs Homemade, sumber protein)
/// - Kebiasaan minum (persentase Kopi, Soda, Lainnya) & pola rasa dominan
/// - Beban harian (persentase & rata-rata Beban Pikiran dan Beban Aktivitas)
class NutritionSummaryRecord {
  final String id;
  final String userId;
  final String? userEmail;

  /// Tanggal ringkasan dalam format "yyyy-MM-dd".
  final String tanggal;

  /// Label tanggal yang mudah dibaca, misalnya "1 Desember 2026".
  final String dateLabel;

  /// Jumlah sesi makan yang tercatat pada tanggal ini (0–3).
  final int totalEntries;

  /// Daftar sesi makan yang sudah tercatat (['sarapan', 'makan_siang', 'makan_malam']).
  final List<String> completedSessions;

  /// Daftar document ID `food_entries` yang menjadi sumber perhitungan.
  final List<String> entryIds;

  /// 1. Status kesehatan lambung
  final LambungRiskResult lambungRisk;

  /// 2. Asupan nutrisi harian (nilai aktual, target, dan persentase)
  final DailyNutritionSummary dailyNutrition;

  /// 3. Komposisi olahan makanan (Junk Food % & Homemade %)
  final Map<String, int> jenisMakananStats;

  /// 3b. Distribusi sumber protein (terurut dari persentase tertinggi)
  final List<MapEntry<String, int>> proteinStats;

  /// 4. Konsumsi minuman (Kopi %, Soda %, Lainnya %)
  final Map<String, int> minumanStats;

  /// 4b. Pola rasa dominan (terurut dari persentase tertinggi)
  final List<MapEntry<String, int>> rasaDominanStats;

  /// 5. Beban harian (pikiran & aktivitas)
  final DailyLoadMetric bebanPikiran;
  final DailyLoadMetric bebanAktivitas;

  /// Waktu terakhir ringkasan diperbarui.
  final DateTime? updatedAt;

  const NutritionSummaryRecord({
    required this.id,
    required this.userId,
    this.userEmail,
    required this.tanggal,
    required this.dateLabel,
    required this.totalEntries,
    required this.completedSessions,
    required this.entryIds,
    required this.lambungRisk,
    required this.dailyNutrition,
    required this.jenisMakananStats,
    required this.proteinStats,
    required this.minumanStats,
    required this.rasaDominanStats,
    required this.bebanPikiran,
    required this.bebanAktivitas,
    this.updatedAt,
  });

  /// True jika ketiga sesi makan (Sarapan, Makan Siang, Makan Malam) sudah lengkap.
  bool get isComplete => completedSessions.length >= 3;

  /// Membentuk document ID deterministik untuk koleksi top-level.
  static String buildDocId(String userId, String tanggal) {
    if (userId.isEmpty) return tanggal;
    return '${userId}_$tanggal';
  }

  /// Membangun [NutritionSummaryRecord] dari hasil kalkulasi [FoodSummaryCalculator]
  /// untuk satu tanggal tertentu.
  factory NutritionSummaryRecord.fromCalculator({
    required String tanggal,
    required FoodSummaryCalculator calculator,
    String userId = '',
    String? userEmail,
    DateTime? updatedAt,
  }) {
    final sessionOrder = <String, int>{
      MealSession.sarapan.firestoreKey: 0,
      MealSession.makanSiang.firestoreKey: 1,
      MealSession.makanMalam.firestoreKey: 2,
    };

    final sessions = calculator.entries
        .map((e) => e.sesi.firestoreKey)
        .toSet()
        .toList()
      ..sort((a, b) => (sessionOrder[a] ?? 99).compareTo(sessionOrder[b] ?? 99));

    final entryIds = calculator.entries
        .map((e) => e.id)
        .where((id) => id.isNotEmpty)
        .toSet()
        .toList()
      ..sort();

    final bebanStats = calculator.bebanHarianStats;
    final pikiranMap = bebanStats['Beban Pikiran'];
    final aktivitasMap = bebanStats['Beban Aktivitas'];

    final sortedProtein = List<MapEntry<String, int>>.from(calculator.proteinStats)
      ..sort((a, b) {
        final cmp = b.value.compareTo(a.value);
        if (cmp != 0) return cmp;
        return a.key.compareTo(b.key);
      });
    final sortedRasa =
        List<MapEntry<String, int>>.from(calculator.rasaDominanStats)
          ..sort((a, b) {
            final cmp = b.value.compareTo(a.value);
            if (cmp != 0) return cmp;
            return a.key.compareTo(b.key);
          });

    return NutritionSummaryRecord(
      id: buildDocId(userId, tanggal),
      userId: userId,
      userEmail: userEmail,
      tanggal: tanggal,
      dateLabel: calculator.dateRangeString,
      totalEntries: calculator.totalEntries,
      completedSessions: sessions,
      entryIds: entryIds,
      lambungRisk: calculator.calculateLambungRiskScore(),
      dailyNutrition: calculator.calculateDailyNutrition(),
      jenisMakananStats: Map<String, int>.from(calculator.jenisMakananStats),
      proteinStats: sortedProtein,
      minumanStats: Map<String, int>.from(calculator.minumanStats),
      rasaDominanStats: sortedRasa,
      bebanPikiran: DailyLoadMetric.fromMap(pikiranMap),
      bebanAktivitas: DailyLoadMetric.fromMap(aktivitasMap),
      updatedAt: updatedAt,
    );
  }

  /// Serialisasi ke Map untuk pengujian atau penyimpanan lokal (tanpa FieldValue).
  Map<String, dynamic> toJson({
    String? userId,
    String? userEmail,
  }) {
    final resolvedUserId =
        (userId != null && userId.isNotEmpty) ? userId : this.userId;
    final resolvedEmail =
        (userEmail != null && userEmail.isNotEmpty) ? userEmail : this.userEmail;
    final resolvedId =
        resolvedUserId.isNotEmpty ? buildDocId(resolvedUserId, tanggal) : id;

    return {
      'id': resolvedId,
      'userId': resolvedUserId,
      if (resolvedEmail != null && resolvedEmail.isNotEmpty)
        'userEmail': resolvedEmail,
      'tanggal': tanggal,
      'dateLabel': dateLabel,
      'totalEntries': totalEntries,
      'completedSessions': completedSessions,
      'isComplete': isComplete,
      'entryIds': entryIds,
      'lambungRisk': {
        'level': lambungRisk.level.name,
        'label': lambungRisk.label,
        'score': double.parse(lambungRisk.score.toStringAsFixed(2)),
        'explanation': lambungRisk.explanation,
        'triggerFactors': lambungRisk.triggerFactors,
      },
      'asupanNutrisi': {
        'calories': dailyNutrition.calories,
        'caloriesTarget': dailyNutrition.target.calories,
        'caloriesPercentage': dailyNutrition.caloriesPercentage,
        'protein': double.parse(dailyNutrition.protein.toStringAsFixed(1)),
        'proteinTarget': dailyNutrition.target.protein,
        'proteinPercentage': dailyNutrition.proteinPercentage,
        'carbs': double.parse(dailyNutrition.carbs.toStringAsFixed(1)),
        'carbsTarget': dailyNutrition.target.carbs,
        'carbsPercentage': dailyNutrition.carbsPercentage,
        'fat': double.parse(dailyNutrition.fat.toStringAsFixed(1)),
        'fatTarget': dailyNutrition.target.fat,
        'fatPercentage': dailyNutrition.fatPercentage,
      },
      'jenisMakananPercentage': {
        'Junk Food': jenisMakananStats['Junk Food'] ?? 0,
        'Homemade': jenisMakananStats['Homemade'] ?? 0,
      },
      'proteinSourcePercentage': {
        for (final entry in proteinStats) entry.key: entry.value,
      },
      'minumanPercentage': {
        'Kopi': minumanStats['Kopi'] ?? 0,
        'Soda': minumanStats['Soda'] ?? 0,
        'Lainnya': minumanStats['Lainnya'] ?? 0,
      },
      'rasaDominanPercentage': {
        for (final entry in rasaDominanStats) entry.key: entry.value,
      },
      'bebanHarian': {
        'bebanPikiran': bebanPikiran.toMap(),
        'bebanAktivitas': bebanAktivitas.toMap(),
      },
      if (updatedAt != null) 'updatedAt': updatedAt!.toIso8601String(),
    };
  }

  /// Serialisasi ke Cloud Firestore dengan server timestamp pada `updatedAt`.
  Map<String, dynamic> toFirestore({
    String? userId,
    String? userEmail,
  }) {
    final map = toJson(userId: userId, userEmail: userEmail);
    map['updatedAt'] = FieldValue.serverTimestamp();
    return map;
  }

  factory NutritionSummaryRecord.fromFirestore(
    DocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    final data = doc.data() ?? {};
    return NutritionSummaryRecord.fromMap(data, fallbackId: doc.id);
  }

  factory NutritionSummaryRecord.fromMap(
    Map<String, dynamic> data, {
    String? fallbackId,
  }) {
    final tanggal = data['tanggal'] as String? ?? fallbackId ?? '';
    final userId = data['userId'] as String? ?? '';

    final riskMap = _asMap(data['lambungRisk']);
    final riskLevel = _parseRiskLevel(riskMap['level'] as String?);
    final lambungRisk = LambungRiskResult(
      level: riskLevel,
      label: riskMap['label'] as String? ?? riskLevel.label,
      explanation: riskMap['explanation'] as String? ?? '',
      triggerFactors: List<String>.from(riskMap['triggerFactors'] as List? ?? []),
      score: (riskMap['score'] as num?)?.toDouble() ?? 0.0,
    );

    final nutMap = _asMap(data['asupanNutrisi']);
    final target = NutritionTarget(
      calories: (nutMap['caloriesTarget'] as num?)?.toInt() ?? 2000,
      protein: (nutMap['proteinTarget'] as num?)?.toDouble() ?? 60.0,
      carbs: (nutMap['carbsTarget'] as num?)?.toDouble() ?? 300.0,
      fat: (nutMap['fatTarget'] as num?)?.toDouble() ?? 65.0,
    );
    final dailyNutrition = DailyNutritionSummary(
      calories: (nutMap['calories'] as num?)?.toInt() ?? 0,
      protein: (nutMap['protein'] as num?)?.toDouble() ?? 0.0,
      carbs: (nutMap['carbs'] as num?)?.toDouble() ?? 0.0,
      fat: (nutMap['fat'] as num?)?.toDouble() ?? 0.0,
      target: target,
    );

    final jenisRaw = _asMap(data['jenisMakananPercentage']);
    final jenisStats = <String, int>{
      'Junk Food': (jenisRaw['Junk Food'] as num?)?.toInt() ?? 0,
      'Homemade': (jenisRaw['Homemade'] as num?)?.toInt() ?? 0,
    };

    final proteinStats = _parseSortedEntries(_asMap(data['proteinSourcePercentage']));

    final minumanRaw = _asMap(data['minumanPercentage']);
    final minumanStats = <String, int>{
      'Kopi': (minumanRaw['Kopi'] as num?)?.toInt() ?? 0,
      'Soda': (minumanRaw['Soda'] as num?)?.toInt() ?? 0,
      'Lainnya': (minumanRaw['Lainnya'] as num?)?.toInt() ?? 0,
    };

    final rasaStats = _parseSortedEntries(_asMap(data['rasaDominanPercentage']));

    final bebanMap = _asMap(data['bebanHarian']);
    final bebanPikiran = DailyLoadMetric.fromMap(_asMap(bebanMap['bebanPikiran']));
    final bebanAktivitas =
        DailyLoadMetric.fromMap(_asMap(bebanMap['bebanAktivitas']));

    DateTime? updatedAt;
    final rawUpdatedAt = data['updatedAt'];
    if (rawUpdatedAt is Timestamp) {
      updatedAt = rawUpdatedAt.toDate();
    } else if (rawUpdatedAt is String) {
      updatedAt = DateTime.tryParse(rawUpdatedAt);
    }

    return NutritionSummaryRecord(
      id: data['id'] as String? ?? fallbackId ?? buildDocId(userId, tanggal),
      userId: userId,
      userEmail: data['userEmail'] as String?,
      tanggal: tanggal,
      dateLabel: data['dateLabel'] as String? ?? tanggal,
      totalEntries: (data['totalEntries'] as num?)?.toInt() ?? 0,
      completedSessions:
          List<String>.from(data['completedSessions'] as List? ?? []),
      entryIds: List<String>.from(data['entryIds'] as List? ?? []),
      lambungRisk: lambungRisk,
      dailyNutrition: dailyNutrition,
      jenisMakananStats: jenisStats,
      proteinStats: proteinStats,
      minumanStats: minumanStats,
      rasaDominanStats: rasaStats,
      bebanPikiran: bebanPikiran,
      bebanAktivitas: bebanAktivitas,
      updatedAt: updatedAt,
    );
  }

  /// Membandingkan seluruh metrik penting untuk mencegah penulisan ulang
  /// ke Firestore bila ringkasan pada tanggal tersebut tidak berubah.
  bool hasSameMetricsAs(NutritionSummaryRecord other) {
    if (tanggal != other.tanggal ||
        totalEntries != other.totalEntries ||
        dateLabel != other.dateLabel) {
      return false;
    }

    if (!_listEquals(completedSessions, other.completedSessions) ||
        !_listEquals(entryIds, other.entryIds)) {
      return false;
    }

    if (lambungRisk.level != other.lambungRisk.level ||
        lambungRisk.score.toStringAsFixed(2) !=
            other.lambungRisk.score.toStringAsFixed(2) ||
        !_listEquals(
            lambungRisk.triggerFactors, other.lambungRisk.triggerFactors)) {
      return false;
    }

    if (dailyNutrition.calories != other.dailyNutrition.calories ||
        dailyNutrition.caloriesPercentage !=
            other.dailyNutrition.caloriesPercentage ||
        dailyNutrition.proteinPercentage !=
            other.dailyNutrition.proteinPercentage ||
        dailyNutrition.carbsPercentage !=
            other.dailyNutrition.carbsPercentage ||
        dailyNutrition.fatPercentage != other.dailyNutrition.fatPercentage) {
      return false;
    }

    if (!_intMapEquals(jenisMakananStats, other.jenisMakananStats) ||
        !_intMapEquals(minumanStats, other.minumanStats) ||
        !_entryListEquals(proteinStats, other.proteinStats) ||
        !_entryListEquals(rasaDominanStats, other.rasaDominanStats)) {
      return false;
    }

    if (bebanPikiran != other.bebanPikiran ||
        bebanAktivitas != other.bebanAktivitas) {
      return false;
    }

    return true;
  }

  static LambungRiskLevel _parseRiskLevel(String? raw) {
    switch (raw) {
      case 'perluDiperhatikan':
        return LambungRiskLevel.perluDiperhatikan;
      case 'berisiko':
        return LambungRiskLevel.berisiko;
      case 'aman':
      default:
        return LambungRiskLevel.aman;
    }
  }

  static Map<String, dynamic> _asMap(dynamic value) {
    if (value is Map<String, dynamic>) return value;
    if (value is Map) return Map<String, dynamic>.from(value);
    return const {};
  }

  static List<MapEntry<String, int>> _parseSortedEntries(
    Map<String, dynamic> raw,
  ) {
    final entries = raw.entries
        .map((e) => MapEntry(e.key, (e.value as num?)?.toInt() ?? 0))
        .where((e) => e.value > 0)
        .toList();
    entries.sort((a, b) {
      final cmp = b.value.compareTo(a.value);
      if (cmp != 0) return cmp;
      return a.key.compareTo(b.key);
    });
    return entries;
  }

  static bool _listEquals(List<String> a, List<String> b) {
    if (a.length != b.length) return false;
    for (int i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  static bool _intMapEquals(Map<String, int> a, Map<String, int> b) {
    if (a.length != b.length) return false;
    for (final entry in a.entries) {
      if (b[entry.key] != entry.value) return false;
    }
    return true;
  }

  static bool _entryListEquals(
    List<MapEntry<String, int>> a,
    List<MapEntry<String, int>> b,
  ) {
    if (a.length != b.length) return false;
    final mapA = {for (final e in a) e.key: e.value};
    final mapB = {for (final e in b) e.key: e.value};
    return _intMapEquals(mapA, mapB);
  }
}
