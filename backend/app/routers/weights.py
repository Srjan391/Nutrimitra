from datetime import datetime, timedelta, timezone

from fastapi import APIRouter, Depends, status
from sqlalchemy import select
from sqlalchemy.orm import Session

from app.database import get_db
from app.models import User, WeightLog
from app.schemas import WeightHistory, WeightIn, WeightOut
from app.security import current_user

router = APIRouter(prefix="/weights", tags=["weight"])


@router.post("", response_model=WeightOut, status_code=status.HTTP_201_CREATED)
def add_weight(body: WeightIn, user: User = Depends(current_user), db: Session = Depends(get_db)):
    entry = WeightLog(user_id=user.id, weight_kg=body.weight_kg)
    db.add(entry)
    db.commit()
    return entry


@router.get("", response_model=WeightHistory)
def list_weights(user: User = Depends(current_user), db: Session = Depends(get_db)):
    entries = db.scalars(select(WeightLog).where(WeightLog.user_id == user.id).order_by(WeightLog.logged_at)).all()

    # Change = latest weight minus the last weight recorded on or before 4 weeks ago
    # (or the earliest one, if the user started less than 4 weeks ago).
    change = None
    if len(entries) >= 2:
        cutoff = datetime.now(timezone.utc) - timedelta(weeks=4)
        older = [e for e in entries if _aware(e.logged_at) <= cutoff]
        baseline = older[-1] if older else entries[0]
        change = round(entries[-1].weight_kg - baseline.weight_kg, 1)
    return WeightHistory(entries=[WeightOut.model_validate(e) for e in entries], change_4_weeks_kg=change)


def _aware(dt: datetime) -> datetime:
    # SQLite (used in tests) drops the timezone; PostgreSQL keeps it.
    return dt if dt.tzinfo else dt.replace(tzinfo=timezone.utc)
