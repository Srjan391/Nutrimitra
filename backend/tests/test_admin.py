import re

from app.models import Dish, Prediction, Product, ProductReview
from tests.conftest import dish_id, register


def csrf(client, url="/admin/login") -> str:
    return re.search(r'name="csrf" value="([^"]+)"', client.get(url).text).group(1)


def login(client, email="admin@example.com", password="adminpass1"):
    return client.post("/admin/login", data={"email": email, "password": password, "csrf": csrf(client)}, follow_redirects=False)


# US-12 admin login

def test_admin_login(client, admin):
    assert login(client).status_code == 303
    assert "Overview" in client.get("/admin").text


def test_admin_pages_need_admin(client, admin):
    assert client.get("/admin/dishes", follow_redirects=False).headers["location"] == "/admin/login"
    register(client, "plain@example.com")
    resp = login(client, "plain@example.com", "password123")
    assert "not an admin account" in resp.text
    assert client.get("/admin", follow_redirects=False).status_code == 303


def test_forms_need_csrf_token(client, admin):
    login(client)
    resp = client.post("/admin/dishes", data={"name_en": "X", "default_serving_g": 1, "kcal_100g": 1,
                                              "protein_100g": 1, "carb_100g": 1, "fat_100g": 1})
    assert resp.status_code == 403


# US-13 dish database

def test_add_edit_delete_dish(client, admin, db):
    login(client)
    token = csrf(client, "/admin/dishes/new")
    fields = {"name_en": "Kwati", "name_ne": "क्वाँटी", "default_serving_g": 250, "kcal_100g": 95,
              "protein_100g": 6, "carb_100g": 14, "fat_100g": 1.5, "model_label": "kwati", "csrf": token}
    assert client.post("/admin/dishes", data=fields, follow_redirects=False).status_code == 303
    kwati_id = db.query(Dish).filter_by(name_en="Kwati").one().id

    client.post(f"/admin/dishes/{kwati_id}", data={**fields, "kcal_100g": 100})
    db.expire_all()
    assert db.get(Dish, kwati_id).kcal_100g == 100

    dup = client.post("/admin/dishes", data={**fields, "name_en": "Other"})
    assert "already uses that model label" in dup.text

    client.post(f"/admin/dishes/{kwati_id}/delete", data={"csrf": token})
    db.expire_all()
    assert db.get(Dish, kwati_id) is None


# US-14 product review

def test_review_products(client, admin, db):
    user = register(client)
    for i in range(3):
        client.post("/products/label", headers=user, json={"barcode": str(i), "name": f"P{i}", "kcal_100g": 400,
                                                             "protein_100g": 5, "carb_100g": 60, "fat_100g": 15,
                                                             "uncertain_fields": ["fat_100g"]})
    login(client)
    page = client.get("/admin/products").text
    assert "P0" in page and 'class="flag"' in page
    token = csrf(client, "/admin/products")

    client.post("/admin/products/1/approve", data={"csrf": token})
    client.post("/admin/products/2/reject", data={"csrf": token})
    client.post("/admin/products/3", data={"csrf": token, "name": "P2 fixed", "brand": "", "kcal_100g": 410,
                                           "protein_100g": 5, "carb_100g": 60, "fat_100g": 16})
    db.expire_all()
    assert [db.get(Product, i).status for i in (1, 2, 3)] == ["approved", "rejected", "approved"]
    assert db.get(Product, 3).name == "P2 fixed" and db.get(Product, 3).uncertain_fields == []
    assert [r.action for r in db.query(ProductReview).order_by(ProductReview.id)] == ["approved", "rejected", "edited"]


# US-15 accuracy report

def test_accuracy_counts_only_confirmed_and_corrected(client, admin, db):
    user = register(client)
    momo, thukpa = dish_id(db, "momo"), dish_id(db, "thukpa")

    def photo(resolve_to):
        pid = client.post("/predictions", headers=user, json={"guesses": [
            {"label": "momo", "confidence": 0.8}, {"label": "thukpa", "confidence": 0.1}]}).json()["id"]
        if resolve_to != "pending":
            client.post(f"/predictions/{pid}/resolve", headers=user, json={"dish_id": resolve_to})

    photo(momo)      # confirmed, top-1 right
    photo(momo)      # confirmed
    photo(thukpa)    # corrected, but in top 3
    photo(None)      # discarded, not counted
    photo("pending") # never resolved, not counted

    login(client)
    page = client.get("/admin/accuracy").text
    assert "66.7%" in page   # top-1: 2 of 3
    assert "100.0%" in page  # top-3: 3 of 3
    assert db.query(Prediction).count() == 5
