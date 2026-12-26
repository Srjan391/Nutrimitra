from datetime import date, timedelta

from fastapi import APIRouter, Depends, HTTPException, Query, status
from sqlalchemy import func, select
from sqlalchemy.orm import Session

from app.database import get_db
from app.models import DailyTarget, Dish, FoodLog, Prediction, User
from app.routers.profile import target_on
from app.schemas import DaySummary, HistoryDay, HistoryOut, LogIn, LogOut, MealOut, TargetOut, Totals
from app.security import current_user
from app.services.foods import product_for_user
from app.services.nutrition import scale_per_100g

router = APIRouter(tags=["food log"])

MEALS = ("breakfast", "lunch", "dinner", "snack")


@router.post("/logs", response_model=LogOut, status_code=status.HTTP_201_CREATED)
def add_entry(body: LogIn, user: User = Depends(current_user), db: Session = Depends(get_db)):
    if body.dish_id is not None:
        food = db.get(Dish, body.dish_id)
        name = food.name_en if food else None
    else:
        food = product_for_user(db, body.product_id, user)
        name = food.name if food else None
    if food is None:
        raise HTTPException(status.HTTP_404_NOT_FOUND, "Food not found")

    if body.prediction_id is not None:
        prediction = db.get(Prediction, body.prediction_id)
        if prediction is None or prediction.user_id != user.id:
            raise HTTPException(status.HTTP_404_NOT_FOUND, "Prediction not found")

    entry = FoodLog(user_id=user.id, food_name=name, **body.model_dump(), **scale_per_100g(food, body.grams))
    db.add(entry)
    db.commit()
    return entry


@router.delete("/logs/{log_id}", status_code=status.HTTP_204_NO_CONTENT)
def delete_entry(log_id: int, user: User = Depends(current_user), db: Session = Depends(get_db)):
    entry = db.get(FoodLog, log_id)
    if entry is None or entry.user_id != user.id:
        raise HTTPException(status.HTTP_404_NOT_FOUND, "Entry not found")
    db.delete(entry)
    db.commit()


def _totals(entries) -> Totals:
    return Totals(
        kcal=round(sum(e.kcal for e in entries), 1),
        protein_g=round(sum(e.protein_g for e in entries), 1),
        carb_g=round(sum(e.carb_g for e in entries), 1),
        fat_g=round(sum(e.fat_g for e in entries), 1),
    )


@router.get("/summary", response_model=DaySummary)
def day_summary(
    day: date | None = Query(default=None, alias="date"),
    user: User = Depends(current_user),
    db: Session = Depends(get_db),
):
    day = day or date.today()
    entries = db.scalars(
        select(FoodLog).where(FoodLog.user_id == user.id, FoodLog.log_date == day).order_by(FoodLog.created_at)
    ).all()
    target = target_on(db, user.id, day)
    eaten = _totals(entries)
    return DaySummary(
        date=day,
        target=TargetOut.model_validate(target) if target else None,
        eaten=eaten,
        kcal_left=round(target.kcal - eaten.kcal, 1) if target else None,
        meals=[
            MealOut(
                meal_type=meal,
                totals=_totals([e for e in entries if e.meal_type == meal]),
                entries=[LogOut.model_validate(e) for e in entries if e.meal_type == meal],
            )
            for meal in MEALS
        ],
    )


@router.get("/history", response_model=HistoryOut)
def history(
    days: int = 7,
    user: User = Depends(current_user),
    db: Session = Depends(get_db),
):
    """Calories per day for the last 7 or 30 days, with the goal in force each day and a 7-day rolling average."""
    if days not in (7, 30):
        raise HTTPException(status.HTTP_422_UNPROCESSABLE_ENTITY, "days must be 7 or 30")
    today = date.today()
    start = today - timedelta(days=days - 1)
    # Look back 6 extra days so the first rolling-average points are full 7-day windows.
    window_start = start - timedelta(days=6)
    kcal_by_day = dict(
        db.execute(
            select(FoodLog.log_date, func.sum(FoodLog.kcal))
            .where(FoodLog.user_id == user.id, FoodLog.log_date >= window_start, FoodLog.log_date <= today)
            .group_by(FoodLog.log_date)
        ).all()
    )
    targets = db.scalars(
        select(DailyTarget).where(DailyTarget.user_id == user.id).order_by(DailyTarget.effective_from, DailyTarget.id)
    ).all()

    def target_kcal(day: date) -> int | None:
        current = None
        for t in targets:
            if t.effective_from <= day:
                current = t.kcal
        return current

    out = []
    for i in range(days):
        day = start + timedelta(days=i)
        window = [float(kcal_by_day.get(day - timedelta(days=k), 0)) for k in range(7)]
        out.append(
            HistoryDay(
                date=day,
                kcal=round(float(kcal_by_day.get(day, 0)), 1),
                target_kcal=target_kcal(day),
                rolling_avg_kcal=round(sum(window) / 7, 1),
            )
        )
    return HistoryOut(days=out, average_kcal=round(sum(d.kcal for d in out) / days, 1))
