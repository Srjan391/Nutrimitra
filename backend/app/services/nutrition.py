"""Daily target calculation (Mifflin-St Jeor) and per-portion nutrition."""

from datetime import date

ACTIVITY_FACTORS = {
    "sedentary": 1.2,
    "light": 1.375,
    "moderate": 1.55,
    "active": 1.725,
    "very_active": 1.9,
}

GOAL_ADJUSTMENT_KCAL = {
    "lose": -500,
    "maintain": 0,
    "gain": 300,
}

# Share of daily energy from each macronutrient, and kcal per gram.
MACRO_SPLIT = {"protein": (0.20, 4), "carb": (0.50, 4), "fat": (0.30, 9)}

# Never set a weight-loss target below these floors.
MIN_KCAL = {"male": 1500, "female": 1200}


def age_on(dob: date, today: date) -> int:
    return today.year - dob.year - ((today.month, today.day) < (dob.month, dob.day))


def bmr_mifflin_st_jeor(sex: str, weight_kg: float, height_cm: float, age: int) -> float:
    base = 10 * weight_kg + 6.25 * height_cm - 5 * age
    return base + 5 if sex == "male" else base - 161


def daily_targets(
    sex: str, date_of_birth: date, height_cm: float, weight_kg: float, activity_level: str, goal: str, today: date
) -> dict[str, int]:
    bmr = bmr_mifflin_st_jeor(sex, weight_kg, height_cm, age_on(date_of_birth, today))
    kcal = bmr * ACTIVITY_FACTORS[activity_level] + GOAL_ADJUSTMENT_KCAL[goal]
    kcal = round(max(kcal, MIN_KCAL[sex]))
    grams = {name: round(kcal * share / per_g) for name, (share, per_g) in MACRO_SPLIT.items()}
    return {"kcal": kcal, "protein_g": grams["protein"], "carb_g": grams["carb"], "fat_g": grams["fat"]}


def scale_per_100g(food, grams: float) -> dict[str, float]:
    factor = grams / 100
    return {
        "kcal": round(food.kcal_100g * factor, 1),
        "protein_g": round(food.protein_100g * factor, 1),
        "carb_g": round(food.carb_100g * factor, 1),
        "fat_g": round(food.fat_100g * factor, 1),
    }
