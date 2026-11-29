from fastapi import FastAPI, HTTPException
from pydantic import BaseModel, Field

from app.model import MODEL, predict

app = FastAPI(title="Omniai Complaint Classifier", version="1.0.0")


class PredictionRequest(BaseModel):
    text: str = Field(min_length=8, max_length=4000)


class PredictionResponse(BaseModel):
    category: str
    confidence: float


@app.get("/health")
def health() -> dict[str, str | bool]:
    loaded = MODEL is not None
    return {"status": "ok" if loaded else "model_not_trained", "model_loaded": loaded}


@app.post("/predict", response_model=PredictionResponse)
def predict_complaint(request: PredictionRequest) -> PredictionResponse:
    try:
        category, confidence = predict(request.text)
    except RuntimeError as error:
        raise HTTPException(status_code=503, detail=str(error)) from error
    return PredictionResponse(category=category, confidence=confidence)