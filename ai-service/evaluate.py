import re
from collections import Counter

from sklearn.metrics import accuracy_score, confusion_matrix, precision_score, recall_score
from sklearn.model_selection import train_test_split

from train import build_model, read_training_data

RANDOM_SEED = 42
TEST_SIZE = 0.2


def normalize_text(text: str) -> str:
    return " ".join(re.findall(r"[a-z0-9]+", text.casefold()))


def evaluate() -> dict[str, object]:
    texts, labels = read_training_data()
    train_texts, test_texts, train_labels, test_labels = train_test_split(
        texts,
        labels,
        test_size=TEST_SIZE,
        random_state=RANDOM_SEED,
        stratify=labels,
    )

    training_sentences = {normalize_text(text) for text in train_texts}
    remaining = [
        (text, label)
        for text, label in zip(test_texts, test_labels, strict=True)
        if normalize_text(text) not in training_sentences
    ]
    removed_overlap_count = len(test_texts) - len(remaining)
    test_texts = [text for text, _ in remaining]
    test_labels = [label for _, label in remaining]

    if not test_texts:
        raise ValueError("No disjoint test sentences remain after removing training overlaps.")

    model = build_model()
    model.fit(train_texts, train_labels)
    predictions = model.predict(test_texts)
    categories = sorted(set(labels))
    matrix = confusion_matrix(test_labels, predictions, labels=categories)
    metrics: dict[str, object] = {
        "seed": RANDOM_SEED,
        "train_count": len(train_texts),
        "test_count": len(test_texts),
        "removed_overlap_count": removed_overlap_count,
        "test_distribution": dict(Counter(test_labels)),
        "accuracy": accuracy_score(test_labels, predictions),
        "macro_precision": precision_score(test_labels, predictions, average="macro", zero_division=0),
        "macro_recall": recall_score(test_labels, predictions, average="macro", zero_division=0),
        "categories": categories,
        "confusion_matrix": matrix,
    }

    print("Evaluation: stratified 80/20 split; small synthetic dataset")
    print(f"Random seed: {RANDOM_SEED}")
    print(f"Train rows: {len(train_texts)}; test rows after overlap removal: {len(test_texts)}")
    print(f"Removed test/training sentence overlaps: {removed_overlap_count}")
    print(f"Test rows by category: {dict(Counter(test_labels))}")
    print(f"Accuracy: {metrics['accuracy']:.4f}")
    print(f"Macro precision: {metrics['macro_precision']:.4f}")
    print(f"Macro recall: {metrics['macro_recall']:.4f}")
    print("Confusion matrix (rows=actual, columns=predicted):")
    print("actual\\predicted," + ",".join(categories))
    for category, row in zip(categories, matrix, strict=True):
        print(category + "," + ",".join(str(int(value)) for value in row))
    return metrics


if __name__ == "__main__":
    evaluate()
