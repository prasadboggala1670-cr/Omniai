from pathlib import Path

import joblib

MODEL_PATH = Path(__file__).resolve().parents[1] / "models" / "complaint_classifier.joblib"


def load_model():
    if not MODEL_PATH.is_file():
        return None
    return joblib.load(MODEL_PATH)


MODEL = load_model()


def predict(text: str) -> tuple[str, float]:
    if MODEL is None:
        raise RuntimeError("The classifier model is not trained. Run train.py first.")
    probabilities = MODEL.predict_proba([text])[0]
    best_index = int(probabilities.argmax())
    return str(MODEL.classes_[best_index]), float(probabilities[best_index])