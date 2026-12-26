"""Server-rendered admin panel: dish database, review of label-scanned products, model accuracy."""

import secrets
from datetime import datetime, timedelta, timezone
from pathlib import Path

from fastapi import APIRouter, Depends, Form, HTTPException, Request, status
from fastapi.responses import RedirectResponse
from fastapi.templating import Jinja2Templates
from sqlalchemy import func, select
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session

from app.database import get_db
from app.models import Dish, Prediction, Product, ProductReview, User
from app.security import verify_password

router = APIRouter(prefix="/admin", include_in_schema=False)
templates = Jinja2Templates(directory=Path(__file__).resolve().parent.parent / "templates")

NUTRIENTS = [("kcal_100g", "Energy (kcal)"), ("protein_100g", "Protein (g)"), ("carb_100g", "Carbohydrate (g)"), ("fat_100g", "Fat (g)")]


def _redirect(url: str) -> RedirectResponse:
    return RedirectResponse(url, status_code=status.HTTP_303_SEE_OTHER)


def _csrf_token(request: Request) -> str:
    if "csrf" not in request.session:
        request.session["csrf"] = secrets.token_urlsafe(32)
    return request.session["csrf"]


def _render(request: Request, name: str, **context):
    return templates.TemplateResponse(request, name, {"csrf": _csrf_token(request), "nutrients": NUTRIENTS, **context})


def require_admin(request: Request, db: Session = Depends(get_db)) -> User:
    user_id = request.session.get("admin_id")
    user = db.get(User, user_id) if user_id else None
    if user is None or user.role != "admin":
        raise HTTPException(status.HTTP_303_SEE_OTHER, headers={"Location": "/admin/login"})
    return user


async def check_csrf(request: Request) -> None:
    form = await request.form()
    expected = request.session.get("csrf")
    if not expected or not secrets.compare_digest(str(form.get("csrf", "")), expected):
        raise HTTPException(status.HTTP_403_FORBIDDEN, "Form expired, go back and reload the page")


# --- login ---

@router.get("/login")
def login_page(request: Request):
    return _render(request, "login.html", error=None)


@router.post("/login", dependencies=[Depends(check_csrf)])
def login(request: Request, email: str = Form(), password: str = Form(), db: Session = Depends(get_db)):
    user = db.scalar(select(User).where(User.email == email.strip().lower()))
    if user is None or user.role != "admin" or not verify_password(password, user.password_hash):
        return _render(request, "login.html", error="Incorrect email or password, or not an admin account")
    request.session.clear()
    request.session["admin_id"] = user.id
    return _redirect("/admin")


@router.post("/logout", dependencies=[Depends(check_csrf)])
def logout(request: Request):
    request.session.clear()
    return _redirect("/admin/login")


@router.get("")
def dashboard(request: Request, admin: User = Depends(require_admin), db: Session = Depends(get_db)):
    return _render(
        request,
        "dashboard.html",
        admin=admin,
        dish_count=db.scalar(select(func.count()).select_from(Dish)),
        pending_count=db.scalar(select(func.count()).select_from(Product).where(Product.status == "pending")),
        accuracy=_accuracy(db),
    )


# --- dishes ---

@router.get("/dishes")
def list_dishes(request: Request, q: str = "", admin: User = Depends(require_admin), db: Session = Depends(get_db)):
    stmt = select(Dish).order_by(Dish.name_en)
    if q:
        stmt = stmt.where(Dish.name_en.ilike(f"%{q}%") | Dish.name_ne.ilike(f"%{q}%"))
    return _render(request, "dishes.html", admin=admin, dishes=db.scalars(stmt).all(), q=q)


@router.get("/dishes/new")
def new_dish(request: Request, admin: User = Depends(require_admin)):
    return _render(request, "dish_form.html", admin=admin, dish=None, error=None)


@router.get("/dishes/{dish_id}")
def edit_dish(request: Request, dish_id: int, admin: User = Depends(require_admin), db: Session = Depends(get_db)):
    dish = db.get(Dish, dish_id)
    if dish is None:
        raise HTTPException(status.HTTP_404_NOT_FOUND)
    return _render(request, "dish_form.html", admin=admin, dish=dish, error=None)


@router.post("/dishes", dependencies=[Depends(check_csrf)])
@router.post("/dishes/{dish_id}", dependencies=[Depends(check_csrf)])
def save_dish(
    request: Request,
    dish_id: int | None = None,
    name_en: str = Form(),
    name_ne: str = Form(""),
    default_serving_g: float = Form(gt=0),
    kcal_100g: float = Form(ge=0),
    protein_100g: float = Form(ge=0),
    carb_100g: float = Form(ge=0),
    fat_100g: float = Form(ge=0),
    model_label: str = Form(""),
    admin: User = Depends(require_admin),
    db: Session = Depends(get_db),
):
    dish = db.get(Dish, dish_id) if dish_id else Dish()
    if dish is None:
        raise HTTPException(status.HTTP_404_NOT_FOUND)
    dish.name_en, dish.name_ne = name_en.strip(), name_ne.strip()
    dish.default_serving_g = default_serving_g
    dish.kcal_100g, dish.protein_100g, dish.carb_100g, dish.fat_100g = kcal_100g, protein_100g, carb_100g, fat_100g
    dish.model_label = model_label.strip() or None
    db.add(dish)
    try:
        db.commit()
    except IntegrityError:
        db.rollback()
        return _render(request, "dish_form.html", admin=admin, dish=dish, error="Another dish already uses that model label")
    return _redirect("/admin/dishes")


@router.post("/dishes/{dish_id}/delete", dependencies=[Depends(check_csrf)])
def delete_dish(dish_id: int, admin: User = Depends(require_admin), db: Session = Depends(get_db)):
    dish = db.get(Dish, dish_id)
    if dish is not None:
        db.delete(dish)
        db.commit()
    return _redirect("/admin/dishes")


# --- submitted products ---

@router.get("/products")
def pending_products(request: Request, admin: User = Depends(require_admin), db: Session = Depends(get_db)):
    products = db.scalars(select(Product).where(Product.status == "pending").order_by(Product.created_at)).all()
    return _render(request, "products.html", admin=admin, products=products)


@router.get("/products/{product_id}")
def edit_product(request: Request, product_id: int, admin: User = Depends(require_admin), db: Session = Depends(get_db)):
    product = db.get(Product, product_id)
    if product is None:
        raise HTTPException(status.HTTP_404_NOT_FOUND)
    return _render(request, "product_form.html", admin=admin, product=product)


def _review(db: Session, product: Product, admin: User, action: str) -> None:
    db.add(ProductReview(product_id=product.id, admin_id=admin.id, action=action))
    db.commit()


@router.post("/products/{product_id}/approve", dependencies=[Depends(check_csrf)])
def approve_product(product_id: int, admin: User = Depends(require_admin), db: Session = Depends(get_db)):
    product = db.get(Product, product_id)
    if product is None:
        raise HTTPException(status.HTTP_404_NOT_FOUND)
    product.status = "approved"
    _review(db, product, admin, "approved")
    return _redirect("/admin/products")


@router.post("/products/{product_id}/reject", dependencies=[Depends(check_csrf)])
def reject_product(product_id: int, admin: User = Depends(require_admin), db: Session = Depends(get_db)):
    product = db.get(Product, product_id)
    if product is None:
        raise HTTPException(status.HTTP_404_NOT_FOUND)
    product.status = "rejected"
    _review(db, product, admin, "rejected")
    return _redirect("/admin/products")


@router.post("/products/{product_id}", dependencies=[Depends(check_csrf)])
def correct_and_approve(
    product_id: int,
    name: str = Form(),
    brand: str = Form(""),
    kcal_100g: float = Form(ge=0),
    protein_100g: float = Form(ge=0),
    carb_100g: float = Form(ge=0),
    fat_100g: float = Form(ge=0),
    admin: User = Depends(require_admin),
    db: Session = Depends(get_db),
):
    product = db.get(Product, product_id)
    if product is None:
        raise HTTPException(status.HTTP_404_NOT_FOUND)
    product.name, product.brand = name.strip(), brand.strip()
    product.kcal_100g, product.protein_100g, product.carb_100g, product.fat_100g = kcal_100g, protein_100g, carb_100g, fat_100g
    product.uncertain_fields = []
    product.status = "approved"
    _review(db, product, admin, "edited")
    return _redirect("/admin/products")


# --- model accuracy ---

def _accuracy(db: Session) -> dict:
    """Top-1 and top-3 accuracy over the last 30 days, counting only predictions the user confirmed or corrected."""
    since = datetime.now(timezone.utc) - timedelta(days=30)
    rows = db.scalars(
        select(Prediction).where(Prediction.created_at >= since, Prediction.status.in_(("confirmed", "corrected")))
    ).all()
    total = len(rows)
    top1 = sum(1 for p in rows if p.status == "confirmed")
    top3 = sum(1 for p in rows if p.confirmed_dish_id in {g.get("dish_id") for g in p.top3})
    discarded = db.scalar(
        select(func.count()).select_from(Prediction).where(Prediction.created_at >= since, Prediction.status == "discarded")
    )
    return {
        "total": total,
        "top1_pct": round(100 * top1 / total, 1) if total else None,
        "top3_pct": round(100 * top3 / total, 1) if total else None,
        "discarded": discarded,
    }


@router.get("/accuracy")
def accuracy(request: Request, admin: User = Depends(require_admin), db: Session = Depends(get_db)):
    since = datetime.now(timezone.utc) - timedelta(days=30)
    rows = db.execute(
        select(Dish.name_en, Prediction.status)
        .join(Dish, Dish.id == Prediction.confirmed_dish_id)
        .where(Prediction.created_at >= since, Prediction.status.in_(("confirmed", "corrected")))
    ).all()
    per_dish: dict[str, dict] = {}
    for name, status_ in rows:
        stats = per_dish.setdefault(name, {"total": 0, "correct": 0})
        stats["total"] += 1
        stats["correct"] += status_ == "confirmed"
    per_dish_rows = sorted(
        ({"name": n, **s, "pct": round(100 * s["correct"] / s["total"], 1)} for n, s in per_dish.items()),
        key=lambda r: r["pct"],
    )
    return _render(request, "accuracy.html", admin=admin, accuracy=_accuracy(db), per_dish=per_dish_rows)
