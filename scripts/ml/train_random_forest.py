"""
Pelatihan dan Ekspor Model Random Forest untuk Prediksi Risiko Refluks Asam Lambung (GERD)
========================================================================================
Dataset : scripts/ml/reflux_dataset_clean.csv (2.538 baris bersih tanpa duplikasi & null)
Target  : Reflu (0 = Tidak Refluks, 1 = Refluks)
Output  : lib/services/random_forest_model.dart (50 Decision Trees terlatih secara on-device)

Cara menjalankan ulang:
    python scripts/ml/train_random_forest.py
"""

from pathlib import Path
import json
import numpy as np
import pandas as pd
from sklearn.ensemble import RandomForestClassifier
from sklearn.model_selection import StratifiedKFold, cross_validate, train_test_split
from sklearn.metrics import (
    accuracy_score,
    confusion_matrix,
    f1_score,
    precision_score,
    recall_score,
    roc_auc_score,
)

ROOT = Path(__file__).resolve().parents[2]
DATASET_PATH = ROOT / "scripts" / "ml" / "reflux_dataset_clean.csv"
DART_OUTPUT_PATH = ROOT / "lib" / "services" / "random_forest_model.dart"
REPORT_OUTPUT_PATH = ROOT / "scripts" / "ml" / "training_report.json"

EXPECTED_FEATURES = [
    "diet_Omn",
    "diet_Veg",
    "diet_Vegt",
    "fruit_frequency_encoded",
    "high_fat_red_meat_frequency_enc",
    "homecooked_meals_frequency_enc",
    "vegetable_frequency_enc",
    "alcohol_frequency_enc",
    "frozen_dessert_frequency_enc",
    "milk_cheese_frequency_enc",
    "one_liter_of_water_a_day_frequency_enc",
    "salted_snacks_frequency_enc",
    "red_meat_frequency_enc",
]
TARGET_COL = "Reflu"

# Hyperparameter Random Forest (seimbang terhadap ketidakseimbangan kelas 81.8% vs 18.2%)
MODEL_PARAMS = dict(
    n_estimators=50,
    max_depth=6,
    min_samples_leaf=20,
    class_weight="balanced",
    random_state=42,
    n_jobs=1,
)


def extract_tree_arrays(estimator):
    """Mengekstrak satu pohon keputusan sklearn menjadi 4 array datar."""
    tree = estimator.tree_
    n_nodes = tree.node_count
    features = []
    lefts = []
    rights = []
    threshold_or_value = []

    for i in range(n_nodes):
        f = int(tree.feature[i])
        if f >= 0:
            features.append(f)
            lefts.append(int(tree.children_left[i]))
            rights.append(int(tree.children_right[i]))
            threshold_or_value.append(round(float(tree.threshold[i]), 6))
        else:
            # Leaf node: simpan probabilitas kelas 1 (Reflu = 1)
            counts = tree.value[i][0]
            total = float(counts.sum())
            prob_class_1 = float(counts[1] / total) if total > 0 else 0.0
            features.append(-1)
            lefts.append(-1)
            rights.append(-1)
            threshold_or_value.append(round(prob_class_1, 6))

    return features, lefts, rights, threshold_or_value


def simulate_dart_predict(trees_data, x_row):
    """Simulasi persis algoritma inferensi Dart untuk verifikasi paritas numerik."""
    total_prob = 0.0
    for features, lefts, rights, tv in trees_data:
        node = 0
        while features[node] >= 0:
            if x_row[features[node]] <= tv[node]:
                node = lefts[node]
            else:
                node = rights[node]
        total_prob += tv[node]
    return total_prob / len(trees_data)


def generate_dart_code(rf, trees_data, report):
    """Menghasilkan kode Dart lengkap untuk lib/services/random_forest_model.dart."""
    importances_lines = []
    for fname, imp in sorted(
        zip(EXPECTED_FEATURES, rf.feature_importances_), key=lambda kv: -kv[1]
    ):
        importances_lines.append(f"    '{fname}': {imp:.6f},")
    importances_block = "\n".join(importances_lines)

    tree_blocks = []
    for idx, (features, lefts, rights, tv) in enumerate(trees_data):
        f_str = ", ".join(str(v) for v in features)
        l_str = ", ".join(str(v) for v in lefts)
        r_str = ", ".join(str(v) for v in rights)
        tv_str = ", ".join(f"{v:.6f}" for v in tv)
        tree_blocks.append(
            f"    // Tree {idx + 1} ({len(features)} nodes)\n"
            f"    _DecisionTree(\n"
            f"      feature: [{f_str}],\n"
            f"      left: [{l_str}],\n"
            f"      right: [{r_str}],\n"
            f"      thresholdOrValue: [{tv_str}],\n"
            f"    ),"
        )
    trees_code = "\n".join(tree_blocks)

    cv = report["cross_validation_5fold"]
    holdout = report["holdout_80_20"]

    return f"""// GENERATED CODE - TRAINED FROM CLEAN DATASET
// Script : scripts/ml/train_random_forest.py
// Dataset: scripts/ml/reflux_dataset_clean.csv ({report['dataset_rows']} baris bersih, 0 duplikasi, 0 missing values)
// Model  : scikit-learn RandomForestClassifier(n_estimators={MODEL_PARAMS['n_estimators']}, max_depth={MODEL_PARAMS['max_depth']}, min_samples_leaf={MODEL_PARAMS['min_samples_leaf']}, class_weight='{MODEL_PARAMS['class_weight']}', random_state={MODEL_PARAMS['random_state']})
// Eval   : 5-Fold Stratified CV -> Accuracy={cv['accuracy']:.4f}, ROC-AUC={cv['roc_auc']:.4f}, F1={cv['f1']:.4f}, Recall={cv['recall']:.4f}
//          80/20 Holdout Test   -> Accuracy={holdout['accuracy']:.4f}, ROC-AUC={holdout['roc_auc']:.4f}, F1={holdout['f1']:.4f}, Recall={holdout['recall']:.4f}

/// Struktur satu Decision Tree (CART) hasil ekspor dari scikit-learn.
///
/// Setiap node disimpan dalam 4 array paralel:
/// - [feature] >= 0 berarti internal split node (indeks fitur 0..12), -1 berarti leaf node.
/// - [left] & [right] menunjuk indeks child node jika internal node.
/// - [thresholdOrValue] menyimpan threshold split untuk internal node, atau
///   probabilitas kelas positif (Reflu = 1) untuk leaf node.
class _DecisionTree {{
  final List<int> feature;
  final List<int> left;
  final List<int> right;
  final List<double> thresholdOrValue;

  const _DecisionTree({{
    required this.feature,
    required this.left,
    required this.right,
    required this.thresholdOrValue,
  }});

  double predictProba(List<double> x) {{
    int node = 0;
    while (feature[node] >= 0) {{
      if (x[feature[node]] <= thresholdOrValue[node]) {{
        node = left[node];
      }} else {{
        node = right[node];
      }}
    }}
    return thresholdOrValue[node];
  }}
}}

/// Engine Model Random Forest (On-Device / Offline) untuk Prediksi Risiko
/// Refluks Asam Lambung (GERD).
///
/// Seluruh {MODEL_PARAMS['n_estimators']} pohon keputusan hasil pelatihan dari dataset bersih
/// ({report['dataset_rows']} baris unik) ditanam langsung di dalam aplikasi Flutter sehingga
/// inferensi berjalan lokal di perangkat tanpa memerlukan Firestore atau server API.
/// Firestore hanya digunakan untuk menyimpan riwayat hasil prediksi milik pengguna.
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
class RandomForestModel {{
  /// Jumlah data bersih (tanpa duplikasi) yang digunakan untuk melatih model.
  static const int trainedSampleCount = {report['dataset_rows']};

  /// Jumlah pohon keputusan (estimators) dalam ensemble Random Forest.
  static const int treeCount = {MODEL_PARAMS['n_estimators']};

  /// Bobot feature_importances_ global hasil pelatihan Random Forest pada dataset bersih.
  static const Map<String, double> featureImportances = {{
{importances_block}
  }};

  /// Melakukan inferensi probabilitas risiko refluks (0.0 sampai 1.0)
  /// secara lokal (on-device) dengan merata-ratakan probabilitas kelas positif
  /// dari seluruh {MODEL_PARAMS['n_estimators']} pohon keputusan Random Forest.
  static double predictProbability(List<double> x) {{
    assert(x.length >= 13, 'Feature vector must contain at least 13 features');

    double sumProb = 0.0;
    for (int i = 0; i < _trees.length; i++) {{
      sumProb += _trees[i].predictProba(x);
    }}
    return (sumProb / _trees.length).clamp(0.0, 1.0);
  }}

  /// Ensemble {MODEL_PARAMS['n_estimators']} pohon keputusan terlatih (total {report['total_nodes']} node).
  static const List<_DecisionTree> _trees = [
{trees_code}
  ];
}}
"""


def main():
    df = pd.read_csv(DATASET_PATH)

    # Validasi kolom & kebersihan data
    assert list(df.columns[:-1]) == EXPECTED_FEATURES, (
        f"Urutan kolom fitur tidak cocok: {list(df.columns[:-1])}"
    )
    assert df.columns[-1] == TARGET_COL, f"Kolom target tidak cocok: {df.columns[-1]}"
    assert df.isnull().sum().sum() == 0, "Dataset masih mengandung missing value!"
    dup_count = int(df.duplicated().sum())
    assert dup_count == 0, f"Dataset masih mengandung {dup_count} baris duplikat!"

    X = df[EXPECTED_FEATURES].values.astype(float)
    y = df[TARGET_COL].values.astype(int)

    # 1. Evaluasi 80/20 Stratified Holdout
    X_tr, X_te, y_tr, y_te = train_test_split(
        X, y, test_size=0.2, random_state=42, stratify=y
    )
    rf_holdout = RandomForestClassifier(**MODEL_PARAMS)
    rf_holdout.fit(X_tr, y_tr)
    y_prob_te = rf_holdout.predict_proba(X_te)[:, 1]
    y_pred_te = (y_prob_te >= 0.5).astype(int)
    cm = confusion_matrix(y_te, y_pred_te).tolist()

    # 2. Evaluasi 5-Fold Stratified Cross-Validation
    cv = StratifiedKFold(n_splits=5, shuffle=True, random_state=42)
    cv_scores = cross_validate(
        RandomForestClassifier(**MODEL_PARAMS),
        X,
        y,
        cv=cv,
        scoring=["accuracy", "precision", "recall", "f1", "roc_auc"],
    )

    # 3. Latih model final pada 100% data bersih (2.538 baris)
    rf_final = RandomForestClassifier(**MODEL_PARAMS)
    rf_final.fit(X, y)

    trees_data = [extract_tree_arrays(est) for est in rf_final.estimators_]
    total_nodes = sum(len(t[0]) for t in trees_data)

    # 4. Verifikasi paritas 100% antara sklearn predict_proba dan simulasi Dart
    sk_probs = rf_final.predict_proba(X)[:, 1]
    dart_probs = np.array([simulate_dart_predict(trees_data, row) for row in X])
    max_abs_diff = float(np.max(np.abs(sk_probs - dart_probs)))
    assert max_abs_diff < 1e-5, f"Paritas sklearn vs Dart gagal: max diff={max_abs_diff}"

    # Sample predictions untuk verifikasi & dokumentasi
    sample_inputs = {
        "high_risk_test": [1, 0, 0, 0, 1, 0, 0, 4, 4, 4, 0, 4, 4],
        "moderate_omnivora": [1, 0, 0, 2, 1, 2, 2, 2, 2, 2, 2, 2, 3],
        "healthy_omnivora": [1, 0, 0, 4, 0, 4, 4, 0, 0, 1, 4, 0, 1],
        "healthy_vegetarian": [0, 0, 1, 4, 0, 4, 4, 0, 0, 0, 4, 0, 0],
        "healthy_vegan": [0, 1, 0, 4, 0, 4, 4, 0, 0, 0, 4, 0, 0],
    }
    sample_outputs = {
        k: round(float(rf_final.predict_proba([v])[0, 1]), 6)
        for k, v in sample_inputs.items()
    }

    report = {
        "dataset_path": str(DATASET_PATH.relative_to(ROOT)),
        "dataset_rows": int(len(df)),
        "dataset_duplicates": dup_count,
        "dataset_nulls": 0,
        "class_distribution": {
            "Reflu_0": int((y == 0).sum()),
            "Reflu_1": int((y == 1).sum()),
        },
        "model_params": MODEL_PARAMS,
        "total_nodes": int(total_nodes),
        "sklearn_vs_dart_max_diff": max_abs_diff,
        "holdout_80_20": {
            "accuracy": round(float(accuracy_score(y_te, y_pred_te)), 4),
            "precision": round(float(precision_score(y_te, y_pred_te, zero_division=0)), 4),
            "recall": round(float(recall_score(y_te, y_pred_te, zero_division=0)), 4),
            "f1": round(float(f1_score(y_te, y_pred_te, zero_division=0)), 4),
            "roc_auc": round(float(roc_auc_score(y_te, y_prob_te)), 4),
            "confusion_matrix": cm,
        },
        "cross_validation_5fold": {
            "accuracy": round(float(cv_scores["test_accuracy"].mean()), 4),
            "precision": round(float(cv_scores["test_precision"].mean()), 4),
            "recall": round(float(cv_scores["test_recall"].mean()), 4),
            "f1": round(float(cv_scores["test_f1"].mean()), 4),
            "roc_auc": round(float(cv_scores["test_roc_auc"].mean()), 4),
        },
        "feature_importances": {
            fname: round(float(imp), 6)
            for fname, imp in sorted(
                zip(EXPECTED_FEATURES, rf_final.feature_importances_),
                key=lambda kv: -kv[1],
            )
        },
        "sample_predictions": sample_outputs,
    }

    dart_code = generate_dart_code(rf_final, trees_data, report)
    DART_OUTPUT_PATH.write_text(dart_code, encoding="utf-8")
    REPORT_OUTPUT_PATH.write_text(json.dumps(report, indent=2), encoding="utf-8")

    print("=== PELATIHAN & EKSPOR RANDOM FOREST SELESAI ===")
    print(f"Dataset bersih : {len(df)} baris (0 duplikat, 0 null)")
    print(f"Output Dart    : {DART_OUTPUT_PATH} ({len(dart_code):,} bytes)")
    print(f"Total pohon    : {len(trees_data)} trees ({total_nodes} nodes)")
    print(f"Max diff Dart  : {max_abs_diff:.8f} (100% cocok dengan scikit-learn)")
    print("5-Fold CV      :", report["cross_validation_5fold"])
    print("80/20 Holdout  :", report["holdout_80_20"])
    print("Sample Proba   :", sample_outputs)


if __name__ == "__main__":
    main()
