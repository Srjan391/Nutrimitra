"""Setup commands.

    python manage.py init-db                       create the 9 tables
    python manage.py seed                          add the starter Nepali dish list
    python manage.py create-admin EMAIL PASSWORD   create (or promote) an admin account
"""

import sys

from sqlalchemy import select

from app.database import Base, SessionLocal, engine
from app.models import Dish, User
from app.security import hash_password
from app.seed_dishes import DISHES


def init_db() -> None:
    Base.metadata.create_all(engine)
    print("Tables:", ", ".join(sorted(Base.metadata.tables)))


def seed() -> None:
    with SessionLocal() as db:
        existing = set(db.scalars(select(Dish.name_en)))
        added = 0
        for name_en, name_ne, serving, kcal, protein, carb, fat, label in DISHES:
            if name_en in existing:
                continue
            db.add(Dish(
                name_en=name_en, name_ne=name_ne, default_serving_g=serving, kcal_100g=kcal,
                protein_100g=protein, carb_100g=carb, fat_100g=fat, model_label=label,
            ))
            added += 1
        db.commit()
    print(f"Added {added} dishes ({len(DISHES) - added} already there)")


def create_admin(email: str, password: str) -> None:
    if len(password) < 8:
        sys.exit("Password must be at least 8 characters")
    with SessionLocal() as db:
        user = db.scalar(select(User).where(User.email == email.lower()))
        if user is None:
            user = User(email=email.lower(), password_hash=hash_password(password))
            db.add(user)
        else:
            user.password_hash = hash_password(password)
        user.role = "admin"
        db.commit()
    print(f"Admin ready: {email.lower()}")


if __name__ == "__main__":
    match sys.argv[1:]:
        case ["init-db"]:
            init_db()
        case ["seed"]:
            seed()
        case ["create-admin", email, password]:
            create_admin(email, password)
        case _:
            sys.exit(__doc__)
