from datetime import date, timedelta

from fastapi import APIRouter, Depends, HTTPException, Query, status
from sqlalchemy import func, or_, select
from sqlalchemy.orm import Session

from app.database import get_db
from app.models import Dish, FoodLog, Product, User
from app.schemas import FoodOut, LabelSubmission
from app.security import current_user
from app.services import openfoodfacts
from app.services.foods import dish_out, product_for_user, product_out, visible_products

router = APIRouter(tags=["foods"])


@router.get("/foods/search", response_model=list[FoodOut])
def search(
    q: str = Query(min_length=1, max_length=100),
    user: User = Depends(current_user),
    db: Session = Depends(get_db),
):
    pattern = f"%{q.strip()}%"
    dishes = db.scalars(
        select(Dish).where(or_(Dish.name_en.ilike(pattern), Dish.name_ne.ilike(pattern))).order_by(Dish.name_en).limit(20)
    ).all()
    products = db.scalars(
        select(Product)
        .where(visible_products(user), or_(Product.name.ilike(pattern), Product.brand.ilike(pattern)))
        .order_by(Product.name)
        .limit(20)
    ).all()
    return [dish_out(d) for d in dishes] + [product_out(p) for p in products]


@router.get("/foods/recent", response_model=list[FoodOut])
def recent(user: User = Depends(current_user), db: Session = Depends(get_db)):
    """Foods this user logged in the last 30 days, most frequent first."""
    since = date.today() - timedelta(days=30)
    rows = db.execute(
        select(FoodLog.dish_id, FoodLog.product_id, func.count().label("n"), func.max(FoodLog.created_at).label("last"))
        .where(FoodLog.user_id == user.id, FoodLog.log_date >= since)
        .group_by(FoodLog.dish_id, FoodLog.product_id)
        .order_by(func.count().desc(), func.max(FoodLog.created_at).desc())
        .limit(10)
    ).all()

    foods: list[FoodOut] = []
    for dish_id, product_id, _, _ in rows:
        if dish_id is not None and (dish := db.get(Dish, dish_id)):
            food = dish_out(dish)
        elif product_id is not None and (product := product_for_user(db, product_id, user)):
            food = product_out(product)
        else:
            continue
        # One-tap re-add uses the portion the user chose last time.
        last_grams = db.scalar(
            select(FoodLog.grams)
            .where(FoodLog.user_id == user.id, FoodLog.dish_id == dish_id, FoodLog.product_id == product_id)
            .order_by(FoodLog.created_at.desc())
            .limit(1)
        )
        foods.append(food.model_copy(update={"serving_g": last_grams or food.serving_g}))
    return foods


@router.get("/dishes/{dish_id}", response_model=FoodOut)
def get_dish(dish_id: int, user: User = Depends(current_user), db: Session = Depends(get_db)):
    dish = db.get(Dish, dish_id)
    if dish is None:
        raise HTTPException(status.HTTP_404_NOT_FOUND, "Dish not found")
    return dish_out(dish)


@router.get("/products/barcode/{barcode}", response_model=FoodOut)
def by_barcode(barcode: str, user: User = Depends(current_user), db: Session = Depends(get_db)):
    """Local table first, then Open Food Facts. 404 means nobody knows it: the app offers a label scan."""
    product = db.scalar(select(Product).where(Product.barcode == barcode))
    if product is not None and product.status == "approved":
        return product_out(product)
    if product is not None and product.status == "pending":
        if product.submitted_by == user.id:
            return product_out(product)
        raise HTTPException(status.HTTP_404_NOT_FOUND, "This product was submitted by another user and is waiting for review")

    try:
        found = openfoodfacts.lookup(barcode)
    except openfoodfacts.OpenFoodFactsUnavailable:
        raise HTTPException(status.HTTP_503_SERVICE_UNAVAILABLE, "Product database unreachable, try again or scan the label")
    if found is None:
        raise HTTPException(status.HTTP_404_NOT_FOUND, "Product not found")

    # Cache it so the next scan of this barcode is answered locally. A rejected row is overwritten.
    product = product or Product(barcode=barcode)
    for field, value in found.items():
        setattr(product, field, value)
    product.source = "open_food_facts"
    product.status = "approved"
    product.uncertain_fields = []
    product.submitted_by = None
    db.add(product)
    db.commit()
    return product_out(product)


@router.post("/products/label", response_model=FoodOut, status_code=status.HTTP_201_CREATED)
def submit_label(body: LabelSubmission, user: User = Depends(current_user), db: Session = Depends(get_db)):
    """A product read from a photographed nutrition label. Others can't see it until an admin approves it."""
    product = None
    if body.barcode:
        product = db.scalar(select(Product).where(Product.barcode == body.barcode))
        if product is not None and product.status != "rejected":
            raise HTTPException(status.HTTP_409_CONFLICT, "A product with this barcode already exists")

    product = product or Product()
    for field, value in body.model_dump().items():
        setattr(product, field, value)
    product.source = "user_label"
    product.status = "pending"
    product.submitted_by = user.id
    db.add(product)
    db.commit()
    return product_out(product)
