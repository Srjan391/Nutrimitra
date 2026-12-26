import pytest
from fastapi.testclient import TestClient
from sqlalchemy import create_engine
from sqlalchemy.orm import sessionmaker
from sqlalchemy.pool import StaticPool

from app.database import Base, get_db
from app.main import app
from app.models import Dish, User
from app.security import hash_password
from app.seed_dishes import DISHES


@pytest.fixture
def db():
    engine = create_engine("sqlite://", connect_args={"check_same_thread": False}, poolclass=StaticPool)
    Base.metadata.create_all(engine)
    Session = sessionmaker(bind=engine, autoflush=False, expire_on_commit=False)
    session = Session()
    for name_en, name_ne, serving, kcal, protein, carb, fat, label in DISHES:
        session.add(Dish(name_en=name_en, name_ne=name_ne, default_serving_g=serving, kcal_100g=kcal,
                         protein_100g=protein, carb_100g=carb, fat_100g=fat, model_label=label))
    session.commit()

    def override():
        s = Session()
        try:
            yield s
        finally:
            s.close()

    app.dependency_overrides[get_db] = override
    yield session
    app.dependency_overrides.clear()
    session.close()


@pytest.fixture
def client(db):
    return TestClient(app)


def register(client, email="user@example.com", password="password123") -> dict:
    resp = client.post("/auth/register", json={"email": email, "password": password})
    assert resp.status_code == 201, resp.text
    return {"Authorization": f"Bearer {resp.json()['access_token']}"}


@pytest.fixture
def auth(client):
    return register(client)


@pytest.fixture
def profile(client, auth):
    resp = client.put("/profile", headers=auth, json={
        "sex": "female", "date_of_birth": "1998-05-10", "height_cm": 160, "weight_kg": 55,
        "activity_level": "light", "goal": "maintain",
    })
    assert resp.status_code == 200, resp.text
    return resp.json()


@pytest.fixture
def admin(db):
    user = User(email="admin@example.com", password_hash=hash_password("adminpass1"), role="admin")
    db.add(user)
    db.commit()
    return user


def dish_id(db, label: str) -> int:
    return db.query(Dish).filter_by(model_label=label).one().id
