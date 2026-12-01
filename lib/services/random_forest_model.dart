import 'dart:typed_data';
import 'package:flutter/services.dart';

/// Struktur internal satu estimator pada ensemble Random Forest.
class _RandomForestEstimator {
  final Int8List feature;
  final Int16List left;
  final Int16List right;
  final Float32List thresholdOrValue;

  const _RandomForestEstimator({
    required this.feature,
    required this.left,
    required this.right,
    required this.thresholdOrValue,
  });

  double evaluate(List<double> x) {
    int node = 0;
    while (feature[node] >= 0) {
      if (x[feature[node]] <= thresholdOrValue[node]) {
        node = left[node];
      } else {
        node = right[node];
      }
    }
    return thresholdOrValue[node];
  }
}

/// Engine Model Tunggal **Random Forest** (On-Device / Offline) untuk Prediksi
/// Risiko Refluks Asam Lambung (GERD).
///
/// Model ini adalah 1 model tunggal `RandomForestClassifier` yang dilatih di
/// Google Colab / Python `scikit-learn` menggunakan dataset bersih (2.538 baris
/// tanpa duplikasi, 80% training = 2.030 baris, 20% testing = 508 baris):
/// - Algoritma    : Random Forest (`n_estimators = 200`, `class_weight = 'balanced'`, `random_state = 42`)
/// - Akurasi Uji  : 79,33% (`0.7933`)
/// - File Model   : `assets/ml/random_forest_model.bin` (ditanam langsung di aplikasi)
/// - Metadata     : `assets/ml/random_forest_metadata.json`
///
/// Seluruh perhitungan probabilitas berjalan secara lokal di perangkat pengguna
/// dari file asset model, sedangkan Cloud Firestore digunakan untuk menyimpan
/// variabel pilihan pengguna dan hasil persentase prediksi.
///
/// Urutan 13 fitur input (identik dengan [UserDietInput.toFeatureVector]):
/// [0] diet_Omn (0 atau 1)
/// [1] diet_Veg (0 atau 1)
/// [2] diet_Vegt (0 atau 1)
/// [3] fruit_frequency_encoded (0 - 4)
/// [4] high_fat_red_meat_frequency_enc (0 atau 1)
/// [5] homecooked_meals_frequency_enc (0 - 4)
/// [6] vegetable_frequency_enc (0 - 4)
/// [7] alcohol_frequency_enc (0 - 4)
/// [8] frozen_dessert_frequency_enc (0 - 4)
/// [9] milk_cheese_frequency_enc (0 - 4)
/// [10] one_liter_of_water_a_day_frequency_enc (0 - 4)
/// [11] salted_snacks_frequency_enc (0 - 4)
/// [12] red_meat_frequency_enc (0 - 4)
class RandomForestModel {
  /// Nama model tunggal yang digunakan.
  static const String modelName = 'Random Forest';

  /// Path file biner model Random Forest yang ditanam di dalam aplikasi.
  static const String modelAssetPath = 'assets/ml/random_forest_model.bin';

  /// Path file metadata evaluasi model Random Forest.
  static const String metadataAssetPath = 'assets/ml/random_forest_metadata.json';

  /// Jumlah total data bersih (tanpa duplikasi) pada dataset.
  static const int datasetSampleCount = 2538;

  /// Jumlah data latih (80% stratified split).
  static const int trainedSampleCount = 2030;

  /// Jumlah estimator dalam ensemble Random Forest (identik dengan Google Colab).
  static const int estimatorCount = 200;

  /// Akurasi evaluasi model Random Forest pada data uji (20% = 508 data).
  static const double testAccuracy = 0.7933;

  /// Bobot `feature_importances_` hasil pelatihan model Random Forest (dataset bersih).
  static const Map<String, double> featureImportances = {
    'alcohol_frequency_enc': 0.138717,
    'milk_cheese_frequency_enc': 0.127683,
    'salted_snacks_frequency_enc': 0.119614,
    'fruit_frequency_encoded': 0.118726,
    'one_liter_of_water_a_day_frequency_enc': 0.100617,
    'frozen_dessert_frequency_enc': 0.099818,
    'vegetable_frequency_enc': 0.082425,
    'homecooked_meals_frequency_enc': 0.081820,
    'red_meat_frequency_enc': 0.072044,
    'high_fat_red_meat_frequency_enc': 0.021481,
    'diet_Omn': 0.013905,
    'diet_Vegt': 0.013718,
    'diet_Veg': 0.009432,
  };

  static List<_RandomForestEstimator>? _estimators;
  static Future<void>? _loadingFuture;

  /// Apakah file model Random Forest sudah dimuat ke memori.
  static bool get isLoaded => _estimators != null;

  /// Memuat file model `assets/ml/random_forest_model.bin` ke memori sekali saja.
  static Future<void> ensureLoaded() async {
    if (_estimators != null) return;
    _loadingFuture ??= _loadFromAsset();
    try {
      await _loadingFuture;
    } catch (_) {
      _loadingFuture = null;
      rethrow;
    }
  }

  static Future<void> _loadFromAsset() async {
    final byteData = await rootBundle.load(modelAssetPath);
    loadFromBytes(byteData.buffer.asUint8List(
      byteData.offsetInBytes,
      byteData.lengthInBytes,
    ));
  }

  /// Memuat model Random Forest dari buffer bytes format biner `RFM1`.
  /// Berguna untuk pengujian maupun pemuatan dari `rootBundle`.
  static void loadFromBytes(Uint8List bytes) {
    if (bytes.length < 8 ||
        bytes[0] != 0x52 || // 'R'
        bytes[1] != 0x46 || // 'F'
        bytes[2] != 0x4D || // 'M'
        bytes[3] != 0x31) { // '1'
      throw const FormatException(
        'Header file model Random Forest tidak valid (diharapkan RFM1).',
      );
    }

    final data = ByteData.sublistView(bytes);
    final numEstimators = data.getUint32(4, Endian.little);
    int offset = 8;

    final loaded = <_RandomForestEstimator>[];
    for (int t = 0; t < numEstimators; t++) {
      final nodeCount = data.getUint32(offset, Endian.little);
      offset += 4;

      final feature = Int8List(nodeCount);
      final left = Int16List(nodeCount);
      final right = Int16List(nodeCount);
      final thresholdOrValue = Float32List(nodeCount);

      for (int i = 0; i < nodeCount; i++) {
        feature[i] = data.getInt8(offset);
        left[i] = data.getInt16(offset + 1, Endian.little);
        right[i] = data.getInt16(offset + 3, Endian.little);
        thresholdOrValue[i] = data.getFloat32(offset + 5, Endian.little);
        offset += 9;
      }

      loaded.add(_RandomForestEstimator(
        feature: feature,
        left: left,
        right: right,
        thresholdOrValue: thresholdOrValue,
      ));
    }

    _estimators = List<_RandomForestEstimator>.unmodifiable(loaded);
  }

  /// Inferensi asinkron probabilitas risiko refluks (0.0 sampai 1.0) secara lokal.
  /// Otomatis memuat file model `assets/ml/random_forest_model.bin` bila belum dimuat.
  static Future<double> predictProbabilityAsync(List<double> x) async {
    await ensureLoaded();
    return predictProbability(x);
  }

  /// Inferensi sinkron probabilitas risiko refluks (0.0 sampai 1.0)
  /// menggunakan 200 estimator Random Forest yang sudah dimuat di memori.
  static double predictProbability(List<double> x) {
    assert(x.length >= 13, 'Feature vector must contain at least 13 features');
    final estimators = _estimators;
    if (estimators == null || estimators.isEmpty) {
      throw StateError(
        'Model Random Forest belum dimuat. Panggil RandomForestModel.ensureLoaded() terlebih dahulu.',
      );
    }

    double sumProb = 0.0;
    for (int i = 0; i < estimators.length; i++) {
      sumProb += estimators[i].evaluate(x);
    }
    return (sumProb / estimators.length).clamp(0.0, 1.0);
  }
}
