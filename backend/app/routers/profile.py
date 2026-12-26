from datetime import date

from fastapi import APIRouter, Depends, HTTPException, status
from sqlalchemy import select
from sqlalchemy.orm import Session

from app.database import get_db
from app.models import DailyTarget, Profile, User
from app.schemas import ProfileIn, ProfileOut, ProfileWithTarget, TargetOut
from app.security import current_user
from app.services.nutrition import age_on, daily_targets

router = APIRouter(prefix="/profile", tags=["profile"])


def target_on(db: Session, user_id: int, day: date) -> DailyTarget | None:
    """The target that was in force on a given day."""
    return db.scalar(
        select(DailyTarget)
        .where(DailyTarget.user_id == user_id, DailyTarget.effective_from <= day)
        .order_by(DailyTarget.effective_from.desc(), DailyTarget.id.desc())
        .limit(1)
    )


@router.get("", response_model=ProfileWithTarget)
def get_profile(user: User = Depends(current_user), db: Session = Depends(get_db)):
    if user.profile is None:
        raise HTTPException(status.HTTP_404_NOT_FOUND, "Profile not set up yet")
    return ProfileWithTarget(
        profile=ProfileOut.model_validate(user.profile),
        target=TargetOut.model_validate(target_on(db, user.id, date.today())),
    )


@router.put("", response_model=ProfileWithTarget)
def save_profile(body: ProfileIn, user: User = Depends(current_user), db: Session = Depends(get_db)):
    today = date.today()
    if age_on(body.date_of_birth, today) < 13:
        raise HTTPException(status.HTTP_422_UNPROCESSABLE_ENTITY, "NutriMitra is for users aged 13 and over")

    profile = user.profile or Profile(user_id=user.id)
    for field, value in body.model_dump().items():
        setattr(profile, field, value)
    db.add(profile)

    target = DailyTarget(user_id=user.id, effective_from=today, **daily_targets(**body.model_dump(), today=today))
    db.add(target)
    db.commit()
    db.refresh(user)
    return ProfileWithTarget(profile=ProfileOut.model_validate(profile), target=TargetOut.model_validate(target))
