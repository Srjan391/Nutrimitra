from datetime import date, datetime, timedelta, timezone

from app.models import Prediction, Product, WeightLog
from app.services import openfoodfacts
from app.services.nutrition import daily_targets
from tests.conftest import dish_id, register


# US-01 register and log in

def test_register_login_and_me(client):
    headers = register(client, "Asha@Example.com")
    me = client.get("/auth/me", headers=headers).json()
    assert me["email"] == "asha@example.com" and me["has_profile"] is False

    assert client.post("/auth/login", json={"email": "asha@example.com", "password": "password123"}).status_code == 200


def test_register_rejects_short_password_and_duplicate(client, auth):
    assert client.post("/auth/register", json={"email": "x@example.com", "password": "short"}).status_code == 422
    assert client.post("/auth/register", json={"email": "user@example.com", "password": "password123"}).status_code == 409


def test_login_error_is_generic(client, auth):
    wrong_pw = client.post("/auth/login", json={"email": "user@example.com", "password": "wrongpass1"})
    no_user = client.post("/auth/login", json={"email": "nobody@example.com", "password": "password123"})
    assert wrong_pw.status_code == no_user.status_code == 401
    assert wrong_pw.json() == no_user.json()


def test_endpoints_need_token(client):
    assert client.get("/summary").status_code == 401
    assert client.get("/summary", headers={"Authorization": "Bearer nonsense"}).status_code == 401


# US-02 profile and targets

def test_mifflin_st_jeor_targets():
    # 30-year-old male, 70 kg, 175 cm: BMR = 700 + 1093.75 - 150 + 5 = 1648.75; x1.55 = 2555.6
    t = daily_targets("male", date(1995, 1, 1), 175, 70, "moderate", "maintain", date(2025, 6, 1))
    assert t["kcal"] == 2556
    assert t["protein_g"] == round(2556 * 0.2 / 4)
    # Weight-loss targets never go below the floor.
    assert daily_targets("female", date(1990, 1, 1), 150, 40, "sedentary", "lose", date(2025, 6, 1))["kcal"] == 1200


def test_profile_update_records_new_target(client, auth, profile, db):
    assert client.get("/auth/me", headers=auth).json()["has_profile"] is True
    first = profile["target"]["kcal"]
    resp = client.put("/profile", headers=auth, json={**profile["profile"], "goal": "lose"})
    assert resp.json()["target"]["kcal"] < first
    assert resp.json()["target"]["effective_from"] == date.today().isoformat()


def test_profile_rejects_children(client, auth):
    resp = client.put("/profile", headers=auth, json={
        "sex": "male", "date_of_birth": (date.today() - timedelta(days=365 * 10)).isoformat(),
        "height_cm": 140, "weight_kg": 35, "activity_level": "active", "goal": "maintain",
    })
    assert resp.status_code == 422


# US-03 / US-04 dish photo

def test_high_confidence_prediction_then_confirm(client, auth, db):
    resp = client.post("/predictions", headers=auth, json={"guesses": [
        {"label": "dal", "confidence": 0.10}, {"label": "momo", "confidence": 0.82}, {"label": "sel_roti", "confidence": 0.05},
    ]}).json()
    assert resp["action"] == "confirm"
    assert [g["label"] for g in resp["guesses"]] == ["momo", "dal", "sel_roti"]
    assert resp["guesses"][0]["dish"]["name"] == "Momo (buff)"

    momo = dish_id(db, "momo")
    assert client.post(f"/predictions/{resp['id']}/resolve", headers=auth, json={"dish_id": momo}).status_code == 204
    db.expire_all()
    assert db.get(Prediction, resp["id"]).status == "confirmed"


def test_low_confidence_goes_to_search(client, auth):
    resp = client.post("/predictions", headers=auth, json={"guesses": [{"label": "momo", "confidence": 0.59}]}).json()
    assert resp["action"] == "search"


def test_wrong_guess_corrected_by_manual_search(client, auth, db):
    resp = client.post("/predictions", headers=auth, json={"guesses": [{"label": "momo", "confidence": 0.7}]}).json()
    client.post(f"/predictions/{resp['id']}/resolve", headers=auth, json={"dish_id": dish_id(db, "thukpa")})
    db.expire_all()
    p = db.get(Prediction, resp["id"])
    assert p.status == "corrected" and p.confirmed_dish_id == dish_id(db, "thukpa")


def test_cannot_resolve_someone_elses_prediction(client, auth):
    pid = client.post("/predictions", headers=auth, json={"guesses": [{"label": "momo", "confidence": 0.9}]}).json()["id"]
    other = register(client, "other@example.com")
    assert client.post(f"/predictions/{pid}/resolve", headers=other, json={"dish_id": None}).status_code == 404


# US-05 / US-06 barcode

def test_barcode_found_on_open_food_facts_is_cached(client, auth, monkeypatch):
    calls = []

    def fake_lookup(code):
        calls.append(code)
        return {"name": "Wai Wai Noodles", "brand": "CG", "serving_g": 75, "kcal_100g": 470,
                "protein_100g": 9, "carb_100g": 60, "fat_100g": 21}

    monkeypatch.setattr(openfoodfacts, "lookup", fake_lookup)
    first = client.get("/products/barcode/8901234567890", headers=auth)
    second = client.get("/products/barcode/8901234567890", headers=auth)
    assert first.status_code == second.status_code == 200
    assert second.json()["name"] == "Wai Wai Noodles"
    assert calls == ["8901234567890"]


def test_unknown_barcode_is_404(client, auth, monkeypatch):
    monkeypatch.setattr(openfoodfacts, "lookup", lambda code: None)
    assert client.get("/products/barcode/000", headers=auth).status_code == 404


def test_open_food_facts_down_is_503(client, auth, monkeypatch):
    def down(code):
        raise openfoodfacts.OpenFoodFactsUnavailable("timeout")

    monkeypatch.setattr(openfoodfacts, "lookup", down)
    assert client.get("/products/barcode/000", headers=auth).status_code == 503


def test_parse_open_food_facts_kj_only():
    parsed = openfoodfacts.parse_product({"status": 1, "product": {
        "product_name": "Biscuit", "brands": "Bourbon, X", "nutriments": {"energy_100g": 2092, "fat_100g": 20}}})
    assert parsed["kcal_100g"] == 500.0 and parsed["brand"] == "Bourbon" and parsed["protein_100g"] == 0
    assert openfoodfacts.parse_product({"status": 0}) is None
    assert openfoodfacts.parse_product({"status": 1, "product": {"product_name": "No energy", "nutriments": {}}}) is None


# US-07 / US-14 label scan and review

def label(barcode="111", **overrides):
    return {"barcode": barcode, "name": "Local Chips", "kcal_100g": 520, "protein_100g": 6,
            "carb_100g": 55, "fat_100g": 30, "uncertain_fields": ["fat_100g"], **overrides}


def test_label_submission_is_private_until_approved(client, auth, db, monkeypatch):
    monkeypatch.setattr(openfoodfacts, "lookup", lambda code: None)
    product = client.post("/products/label", headers=auth, json=label()).json()
    assert product["status"] == "pending"

    # The submitter can find and log it straight away...
    assert client.get("/products/barcode/111", headers=auth).status_code == 200
    assert any(f["name"] == "Local Chips" for f in client.get("/foods/search?q=chips", headers=auth).json())
    # ...other users can't, until an admin approves it.
    other = register(client, "other@example.com")
    assert client.get("/products/barcode/111", headers=other).status_code == 404
    assert client.get("/foods/search?q=chips", headers=other).json() == []
    assert client.post("/products/label", headers=other, json=label()).status_code == 409

    db.get(Product, product["id"]).status = "approved"
    db.commit()
    assert client.get("/products/barcode/111", headers=other).status_code == 200


def test_label_values_are_validated(client, auth):
    assert client.post("/products/label", headers=auth, json=label(fat_100g=150)).status_code == 422
    assert client.post("/products/label", headers=auth, json=label(uncertain_fields=["sugar"])).status_code == 422


# US-08 / US-09 logging, search, recent, daily summary

def test_log_and_daily_summary(client, auth, profile, db):
    momo = dish_id(db, "momo")
    resp = client.post("/logs", headers=auth, json={
        "log_date": date.today().isoformat(), "meal_type": "lunch", "entry_method": "search", "dish_id": momo, "grams": 300,
    })
    assert resp.status_code == 201
    assert resp.json()["kcal"] == 660.0  # 220 kcal/100 g x 3

    summary = client.get("/summary", headers=auth).json()
    assert summary["eaten"]["kcal"] == 660.0
    assert summary["kcal_left"] == profile["target"]["kcal"] - 660
    meals = {m["meal_type"]: m for m in summary["meals"]}
    assert len(meals["lunch"]["entries"]) == 1 and meals["breakfast"]["entries"] == []


def test_log_needs_exactly_one_food(client, auth, db):
    base = {"log_date": date.today().isoformat(), "meal_type": "lunch", "entry_method": "search", "grams": 100}
    assert client.post("/logs", headers=auth, json=base).status_code == 422
    assert client.post("/logs", headers=auth, json={**base, "dish_id": 1, "product_id": 1}).status_code == 422


def test_search_and_recent(client, auth, db):
    results = client.get("/foods/search?q=momo", headers=auth).json()
    assert len(results) == 3 and all(r["kind"] == "dish" for r in results)
    assert client.get("/foods/search?q=मःम", headers=auth).json()

    dal = dish_id(db, "dal")
    for grams in (150, 180):
        client.post("/logs", headers=auth, json={"log_date": date.today().isoformat(), "meal_type": "dinner",
                                                  "entry_method": "search", "dish_id": dal, "grams": grams})
    recent = client.get("/foods/recent", headers=auth).json()
    assert recent[0]["id"] == dal and recent[0]["serving_g"] == 180


def test_delete_only_own_entry(client, auth, db):
    entry = client.post("/logs", headers=auth, json={"log_date": date.today().isoformat(), "meal_type": "snack",
                                                       "entry_method": "search", "dish_id": dish_id(db, "samosa"), "grams": 100}).json()
    other = register(client, "other@example.com")
    assert client.delete(f"/logs/{entry['id']}", headers=other).status_code == 404
    assert client.delete(f"/logs/{entry['id']}", headers=auth).status_code == 204


# US-10 history

def test_history_rolling_average(client, auth, profile, db):
    momo = dish_id(db, "momo")
    for days_ago in range(3):
        client.post("/logs", headers=auth, json={"log_date": (date.today() - timedelta(days=days_ago)).isoformat(),
                                                  "meal_type": "lunch", "entry_method": "search", "dish_id": momo, "grams": 700})
    history = client.get("/history?days=7", headers=auth).json()
    assert len(history["days"]) == 7
    today = history["days"][-1]
    assert today["kcal"] == 1540.0
    assert today["rolling_avg_kcal"] == round(1540 * 3 / 7, 1)
    assert today["target_kcal"] == profile["target"]["kcal"]
    assert client.get("/history?days=14", headers=auth).status_code == 422


# US-11 weight

def test_weight_change_over_four_weeks(client, auth, db):
    assert client.get("/weights", headers=auth).json()["change_4_weeks_kg"] is None
    db.add(WeightLog(user_id=1, weight_kg=60, logged_at=datetime.now(timezone.utc) - timedelta(weeks=6)))
    db.add(WeightLog(user_id=1, weight_kg=59, logged_at=datetime.now(timezone.utc) - timedelta(weeks=5)))
    db.commit()
    client.post("/weights", headers=auth, json={"weight_kg": 57.5})
    data = client.get("/weights", headers=auth).json()
    assert len(data["entries"]) == 3 and data["change_4_weeks_kg"] == -1.5
