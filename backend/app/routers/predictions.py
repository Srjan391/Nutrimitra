from datetime import datetime, timezone

from fastapi import APIRouter, Depends, HTTPException, status
from sqlalchemy import select
from sqlalchemy.orm import Session

from app.config import settings
from app.database import get_db
from app.models import Dish, Prediction, User
from app.schemas import GuessOut, PredictionIn, PredictionOut, PredictionResolve
from app.security import current_user
from app.services.foods import dish_out

router = APIRouter(prefix="/predictions", tags=["dish photo"])


@router.post("", response_model=PredictionOut, status_code=status.HTTP_201_CREATED)
def record(body: PredictionIn, user: User = Depends(current_user), db: Session = Depends(get_db)):
    """Store the phone's top-3 guesses, map labels to dishes, and say whether to confirm or go to search."""
    guesses = sorted(body.guesses, key=lambda g: g.confidence, reverse=True)
    dishes = {d.model_label: d for d in db.scalars(select(Dish).where(Dish.model_label.in_([g.label for g in guesses])))}

    top_confidence = guesses[0].confidence
    top1 = dishes.get(guesses[0].label)
    prediction = Prediction(
        user_id=user.id,
        top3=[{"label": g.label, "confidence": g.confidence, "dish_id": d.id if (d := dishes.get(g.label)) else None} for g in guesses],
        top_confidence=top_confidence,
        top1_dish_id=top1.id if top1 else None,
    )
    db.add(prediction)
    db.commit()

    return PredictionOut(
        id=prediction.id,
        top_confidence=top_confidence,
        action="confirm" if top_confidence >= settings.dish_confidence_threshold else "search",
        guesses=[
            GuessOut(label=g.label, confidence=g.confidence, dish=dish_out(d) if (d := dishes.get(g.label)) else None)
            for g in guesses
        ],
    )


@router.post("/{prediction_id}/resolve", status_code=status.HTTP_204_NO_CONTENT)
def resolve(
    prediction_id: int, body: PredictionResolve, user: User = Depends(current_user), db: Session = Depends(get_db)
):
    """Record what the dish really was. No dish_id means the user gave up on the photo."""
    prediction = db.get(Prediction, prediction_id)
    if prediction is None or prediction.user_id != user.id:
        raise HTTPException(status.HTTP_404_NOT_FOUND, "Prediction not found")
    if body.dish_id is not None and db.get(Dish, body.dish_id) is None:
        raise HTTPException(status.HTTP_404_NOT_FOUND, "Dish not found")

    prediction.confirmed_dish_id = body.dish_id
    if body.dish_id is None:
        prediction.status = "discarded"
    elif body.dish_id == prediction.top1_dish_id:
        prediction.status = "confirmed"
    else:
        prediction.status = "corrected"
    prediction.resolved_at = datetime.now(timezone.utc)
    db.commit()
