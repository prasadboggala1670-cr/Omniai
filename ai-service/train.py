import csv
import os
from collections import Counter
from pathlib import Path

import joblib
from sklearn.feature_extraction.text import TfidfVectorizer
from sklearn.linear_model import LogisticRegression
from sklearn.pipeline import Pipeline

ROOT = Path(__file__).resolve().parent
DATA_PATH = ROOT / "data" / "complaints.csv"
MODEL_PATH = ROOT / "models" / "complaint_classifier.joblib"
CATEGORIES = {"WATER", "ELECTRICITY", "ROADS", "SANITATION", "HEALTH", "OTHER"}


def read_training_data() -> tuple[list[str], list[str]]:
    with DATA_PATH.open(encoding="utf-8", newline="") as source:
        rows = list(csv.DictReader(source))
    if len(rows) != 150:
        raise ValueError(f"Expected exactly 150 training rows, found {len(rows)}.")
    if any(not row.get("text", "").strip() or not row.get("category", "").strip() for row in rows):
        raise ValueError("Every training row must have non-empty text and category.")
    counts = Counter(row["category"] for row in rows)
    if set(counts) != CATEGORIES or set(counts.values()) != {25}:
        raise ValueError("Training data must contain 25 rows for each of the six categories.")
    return [row["text"] for row in rows], [row["category"] for row in rows]


def build_model() -> Pipeline:
    return Pipeline(
        [
            ("tfidf", TfidfVectorizer(ngram_range=(1, 2), sublinear_tf=True, strip_accents="unicode")),
            ("classifier", LogisticRegression(max_iter=1000, class_weight="balanced", random_state=17)),
        ]
    )


def train() -> Path:
    texts, labels = read_training_data()
    model = build_model()
    model.fit(texts, labels)
    MODEL_PATH.parent.mkdir(parents=True, exist_ok=True)
    temporary_path = MODEL_PATH.with_suffix(".joblib.tmp")
    joblib.dump(model, temporary_path)
    os.replace(temporary_path, MODEL_PATH)
    print(f"Trained on {len(texts)} labeled complaints across {len(set(labels))} categories.")
    print(f"Saved model: {MODEL_PATH.relative_to(ROOT)}")
    return MODEL_PATH


if __name__ == "__main__":
    train()
