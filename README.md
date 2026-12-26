# NutriMitra

Food and nutrition tracking for adults in Nepal. Log meals by photographing a Nepali dish, scanning a
barcode, photographing a nutrition label, or searching by name, and compare each day with a personal target.

| Folder | What it is |
|---|---|
| `mobile/` | Flutter app (Riverpod, ML Kit barcode + text recognition, TensorFlow Lite dish classifier) |
| `backend/` | FastAPI + PostgreSQL API, and the Jinja admin web panel at `/admin` |
| `ml/` | Training script for the MobileNetV2 dish classifier |

## 1. Backend

Needs Python 3.12+ and Docker Desktop (for PostgreSQL).

```powershell
cd backend
docker compose up -d                       # PostgreSQL 16 on localhost:5432
py -3.13 -m venv .venv
.venv\Scripts\pip install -r requirements.txt
copy .env.example .env                     # then change the two secrets
.venv\Scripts\python manage.py init-db     # creates the 9 tables
.venv\Scripts\python manage.py seed        # starter list of 30 Nepali dishes
.venv\Scripts\python manage.py create-admin you@example.com a-strong-password
.venv\Scripts\uvicorn app.main:app --reload --host 0.0.0.0
```

- API docs: http://localhost:8000/docs
- Admin panel: http://localhost:8000/admin
- Tests: `.venv\Scripts\python -m pytest`

The seeded dish nutrition values are **approximate placeholders**. Replace them with values from the
Nepalese Food Composition Table in the admin panel before testing with real users.

### Database (9 tables)

`users`, `profiles`, `daily_targets` (a new row each time the profile changes, so old days keep their
target), `dishes`, `products` (local, Open Food Facts, or user-scanned labels with a review status),
`predictions` (dish-photo guesses and what the dish really was), `food_logs`, `weight_logs`,
`product_reviews` (admin approve/edit/reject history).

## 2. Mobile app

Needs the Flutter SDK (installed at `C:\src\flutter` on this machine; add `C:\src\flutter\bin` to PATH)
and Android Studio with an emulator, or a phone.

```powershell
cd mobile
flutter pub get
flutter test
flutter run                                                    # Android emulator → http://10.0.2.2:8000
flutter run --dart-define=API_BASE_URL=http://192.168.1.10:8000   # real phone: use your PC's IP
```

Until the dish classifier is trained, "Photo of a dish" explains that the model isn't installed and opens search instead.

## 3. Dish classifier

1. Put photos in `ml/data/<model_label>/` — one folder per dish, at least 20 photos each (more is better).
   Folder names must match the dishes' model labels (see `mobile/assets/models/labels.txt`).
2. `pip install -r ml/requirements.txt`, then `python ml/train_dish_classifier.py`.
3. It prints held-out top-1/top-3 accuracy (target: 80% top-3) and writes `dish_classifier.tflite` and
   `labels.txt` into `mobile/assets/models/`. Rebuild the app.

## User stories → where they live

| Story | Backend | App |
|---|---|---|
| US-01 Register / log in | `routers/auth.py` | `login_screen.dart` |
| US-02 Profile and targets | `routers/profile.py`, `services/nutrition.py` | `profile_screen.dart` |
| US-03 Dish photo | `routers/predictions.py` | `dish_photo_screen.dart`, `services/dish_classifier.dart` |
| US-04 Correct a wrong guess | `predictions/{id}/resolve` | "None of these? Search manually" |
| US-05 Barcode | `routers/foods.py`, `services/openfoodfacts.py` | `barcode_screen.dart` |
| US-06 Unknown barcode | 404 from barcode lookup | "Scan the nutrition label" option |
| US-07 Nutrition label | `POST /products/label` | `label_scan_screen.dart`, `services/label_parser.dart` |
| US-08 Search / recent | `/foods/search`, `/foods/recent` | `search_food_screen.dart` |
| US-09 Daily summary | `/summary` | `today_screen.dart` |
| US-10 History | `/history` | `history_screen.dart` |
| US-11 Body weight | `/weights` | `weight_screen.dart` |
| US-12 Admin login | `routers/admin.py` | web |
| US-13 Dish database | `/admin/dishes` | web |
| US-14 Review products | `/admin/products` | web |
| US-15 Accuracy report | `/admin/accuracy` | web |
