"""
Pelatihan dan Ekspor Model Tunggal Random Forest (Identik dengan Google Colab)
==============================================================================
Dataset : scripts/ml/reflux_dataset_clean.csv (2.538 baris bersih, 0 duplikasi, 0 null)
Model   : 1 model saja -> RandomForestClassifier(n_estimators=200, random_state=42, class_weight='balanced')
Split   : 80% Training (2.030 baris) / 20% Testing (508 baris), stratified, random_state=42
Akurasi : 79.33% (0.7933) pada data uji (identik dengan notebook Google Colab)

Output yang ditanam ke aplikasi Flutter:
- assets/ml/random_forest_model.bin     : File biner model Random Forest (200 estimator)
- assets/ml/random_forest_metadata.json : Metadata akurasi, distribusi data & feature importances
- scripts/ml/training_report.json       : Laporan lengkap evaluasi model

Cara menjalankan ulang:
    python scripts/ml/train_random_forest.py
"""

from pathlib import Path
import json
import struct
import numpy as np
import pandas as pd
from sklearn.ensemble import RandomForestClassifier
from sklearn.model_selection import StratifiedKFold, cross_val_score, train_test_split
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
ASSET_DIR = ROOT / "assets" / "ml"
BIN_OUTPUT_PATH = ASSET_DIR / "random_forest_model.bin"
META_OUTPUT_PATH = ASSET_DIR / "random_forest_metadata.json"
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

# Persis sama dengan konfigurasi Google Colab (Cell 7)
MODEL_PARAMS = dict(
    n_estimators=200,
    random_state=42,
    class_weight="balanced",
)

MAGIC_HEADER = b"RFM1"


def export_random_forest_binary(rf: RandomForestClassifier, out_path: Path):
    """Mengekspor seluruh estimator Random Forest ke format biner ringkas (.bin)."""
    out_path.parent.mkdir(parents=True, exist_ok=True)
    buf = bytearray()
    buf.extend(MAGIC_HEADER)
    buf.extend(struct.pack("<I", len(rf.estimators_)))

    total_nodes = 0
    max_nodes_per_tree = 0

    for est in rf.estimators_:
        tree = est.tree_
        n_nodes = int(tree.node_count)
        assert n_nodes < 32767, f"Node count {n_nodes} melebihi batas int16"
        total_nodes += n_nodes
        if n_nodes > max_nodes_per_tree:
            max_nodes_per_tree = n_nodes

        buf.extend(struct.pack("<I", n_nodes))
        for i in range(n_nodes):
            feat = int(tree.feature[i])
            if feat >= 0:
                left = int(tree.children_left[i])
                right = int(tree.children_right[i])
                val = float(tree.threshold[i])
            else:
                feat = -1
                left = -1
                right = -1
                counts = tree.value[i][0]
                total = float(counts.sum())
                val = float(counts[1] / total) if total > 0 else 0.0
            # Little-endian: int8 feature, int16 left, int16 right, float32 threshold/prob (9 bytes/node)
            buf.extend(struct.pack("<bhhf", feat, left, right, val))

    out_path.write_bytes(bytes(buf))
    return total_nodes, max_nodes_per_tree, len(buf)


def verify_binary_parity(bin_path: Path, rf: RandomForestClassifier, X_sample: np.ndarray):
    """Membaca ulang file .bin dan memastikan probabilitas 100% cocok dengan scikit-learn."""
    raw = bin_path.read_bytes()
    assert raw[:4] == MAGIC_HEADER
    num_trees = struct.unpack_from("<I", raw, 4)[0]
    offset = 8
    trees = []
    for _ in range(num_trees):
        n_nodes = struct.unpack_from("<I", raw, offset)[0]
        offset += 4
        feats = []
        lefts = []
        rights = []
        vals = []
        for _ in range(n_nodes):
            f, l, r, v = struct.unpack_from("<bhhf", raw, offset)
            offset += 9
            feats.append(f)
            lefts.append(l)
            rights.append(r)
            vals.append(v)
        trees.append((feats, lefts, rights, vals))
    assert offset == len(raw)

    sk_probs = rf.predict_proba(X_sample)[:, 1]
    bin_probs = []
    for row in X_sample:
        s = 0.0
        for feats, lefts, rights, vals in trees:
            node = 0
            while feats[node] >= 0:
                if row[feats[node]] <= vals[node]:
                    node = lefts[node]
                else:
                    node = rights[node]
            s += vals[node]
        bin_probs.append(s / num_trees)

    max_diff = float(np.max(np.abs(sk_probs - np.array(bin_probs))))
    assert max_diff < 1e-5, f"Paritas binary vs sklearn gagal: max_diff={max_diff}"
    return max_diff


def main():
    df = pd.read_csv(DATASET_PATH)

    assert list(df.columns[:-1]) == EXPECTED_FEATURES
    assert df.columns[-1] == TARGET_COL
    assert int(df.isnull().sum().sum()) == 0
    assert int(df.duplicated().sum()) == 0

    X = df[EXPECTED_FEATURES].copy()
    y = df[TARGET_COL].copy()

    # Persis sama dengan Google Colab Cell 6
    X_train, X_test, y_train, y_test = train_test_split(
        X, y, test_size=0.2, random_state=42, stratify=y
    )

    # Persis sama dengan Google Colab Cell 7 & 8 (1 model saja: Random Forest)
    model = RandomForestClassifier(**MODEL_PARAMS)
    model.fit(X_train, y_train)

    y_pred = model.predict(X_test)
    y_proba = model.predict_proba(X_test)[:, 1]

    acc = float(accuracy_score(y_test, y_pred))
    prec = float(precision_score(y_test, y_pred, zero_division=0))
    rec = float(recall_score(y_test, y_pred, zero_division=0))
    f1 = float(f1_score(y_test, y_pred, zero_division=0))
    auc = float(roc_auc_score(y_test, y_proba))
    cm = confusion_matrix(y_test, y_pred).tolist()

    # 5-Fold Stratified Cross-Validation (sesuai Google Colab Cell 12)
    cv = StratifiedKFold(n_splits=5, shuffle=True, random_state=42)
    cv_acc = cross_val_score(
        RandomForestClassifier(**MODEL_PARAMS), X, y, cv=cv, scoring="accuracy"
    )
    cv_rec = cross_val_score(
        RandomForestClassifier(**MODEL_PARAMS), X, y, cv=cv, scoring="recall"
    )
    cv_f1 = cross_val_score(
        RandomForestClassifier(**MODEL_PARAMS), X, y, cv=cv, scoring="f1"
    )
    cv_auc = cross_val_score(
        RandomForestClassifier(**MODEL_PARAMS), X, y, cv=cv, scoring="roc_auc"
    )

    total_nodes, max_nodes, file_bytes = export_random_forest_binary(
        model, BIN_OUTPUT_PATH
    )
    max_diff = verify_binary_parity(BIN_OUTPUT_PATH, model, X_test.values.astype(float))

    # Cari contoh kasus risiko tinggi dari dataset uji untuk unit test
    max_idx = int(np.argmax(y_proba))
    highest_test_row = [int(v) for v in X_test.iloc[max_idx].tolist()]
    highest_test_prob = float(y_proba[max_idx])

    colab_cell14_row = [int(v) for v in X_test.iloc[0].tolist()]
    colab_cell14_prob = float(model.predict_proba(X_test.iloc[[0]])[0, 1])

    colab_cell15_row = [1, 0, 0, 2, 3, 2, 1, 2, 3, 2, 1, 3, 3]
    colab_cell15_prob = float(
        model.predict_proba(pd.DataFrame([colab_cell15_row], columns=EXPECTED_FEATURES))[0, 1]
    )

    importances = {
        fname: round(float(imp), 6)
        for fname, imp in sorted(
            zip(EXPECTED_FEATURES, model.feature_importances_),
            key=lambda kv: -kv[1],
        )
    }

    metadata = {
        "model_name": "Random Forest",
        "algorithm": "RandomForestClassifier",
        "n_estimators": MODEL_PARAMS["n_estimators"],
        "class_weight": MODEL_PARAMS["class_weight"],
        "random_state": MODEL_PARAMS["random_state"],
        "dataset_total_rows": int(len(df)),
        "train_rows": int(len(X_train)),
        "test_rows": int(len(X_test)),
        "duplicates_removed": 2219,
        "accuracy": round(acc, 4),
        "precision": round(prec, 4),
        "recall": round(rec, 4),
        "f1_score": round(f1, 4),
        "roc_auc": round(auc, 4),
        "confusion_matrix": cm,
        "features": EXPECTED_FEATURES,
        "feature_importances": importances,
    }
    META_OUTPUT_PATH.write_text(json.dumps(metadata, indent=2), encoding="utf-8")

    report = {
        **metadata,
        "binary_asset_path": str(BIN_OUTPUT_PATH.relative_to(ROOT)),
        "binary_size_bytes": file_bytes,
        "total_nodes": total_nodes,
        "max_nodes_per_estimator": max_nodes,
        "binary_vs_sklearn_max_diff": max_diff,
        "cross_validation_5fold": {
            "accuracy_mean": round(float(cv_acc.mean()), 4),
            "recall_mean": round(float(cv_rec.mean()), 4),
            "f1_mean": round(float(cv_f1.mean()), 4),
            "roc_auc_mean": round(float(cv_auc.mean()), 4),
        },
        "verification_samples": {
            "colab_cell14_row0": {
                "features": colab_cell14_row,
                "probability": round(colab_cell14_prob, 6),
                "percentage": round(colab_cell14_prob * 100, 2),
            },
            "colab_cell15_manual": {
                "features": colab_cell15_row,
                "probability": round(colab_cell15_prob, 6),
                "percentage": round(colab_cell15_prob * 100, 2),
            },
            "highest_risk_test_sample": {
                "features": highest_test_row,
                "probability": round(highest_test_prob, 6),
                "percentage": round(highest_test_prob * 100, 2),
            },
        },
    }
    REPORT_OUTPUT_PATH.write_text(json.dumps(report, indent=2), encoding="utf-8")

    print("=== MODEL TUNGGAL RANDOM FOREST (IDENTIK COLAB) BERHASIL DIEKSPOR ===")
    print(f"Dataset bersih : {len(df)} baris (train={len(X_train)}, test={len(X_test)})")
    print(f"Accuracy (test): {acc * 100:.2f}% ({acc:.4f})")
    print(f"Confusion Mat  : {cm}")
    print(f"Binary asset   : {BIN_OUTPUT_PATH} ({file_bytes / 1024:.1f} KB, {total_nodes} nodes)")
    print(f"Max parity diff: {max_diff:.8f}")
    print("Colab Cell 14  :", report["verification_samples"]["colab_cell14_row0"])
    print("Colab Cell 15  :", report["verification_samples"]["colab_cell15_manual"])
    print("Highest Test   :", report["verification_samples"]["highest_risk_test_sample"])


if __name__ == "__main__":
    main()
