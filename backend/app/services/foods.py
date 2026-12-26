from sqlalchemy import or_, select
from sqlalchemy.orm import Session

from app.models import Dish, Product, User
from app.schemas import FoodOut


def dish_out(d: Dish) -> FoodOut:
    return FoodOut(
        kind="dish", id=d.id, name=d.name_en, name_ne=d.name_ne, serving_g=d.default_serving_g,
        kcal_100g=d.kcal_100g, protein_100g=d.protein_100g, carb_100g=d.carb_100g, fat_100g=d.fat_100g,
    )


def product_out(p: Product) -> FoodOut:
    return FoodOut(
        kind="product", id=p.id, name=p.name, brand=p.brand, serving_g=p.serving_g,
        kcal_100g=p.kcal_100g, protein_100g=p.protein_100g, carb_100g=p.carb_100g, fat_100g=p.fat_100g,
        status=p.status,
    )


def visible_products(user: User):
    """Approved products, plus the user's own submissions that are still waiting for review."""
    return or_(Product.status == "approved", (Product.status == "pending") & (Product.submitted_by == user.id))


def product_for_user(db: Session, product_id: int, user: User) -> Product | None:
    return db.scalar(select(Product).where(Product.id == product_id, visible_products(user)))
