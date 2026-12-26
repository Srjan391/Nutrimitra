from datetime import date, datetime
from typing import Literal

from pydantic import BaseModel, ConfigDict, EmailStr, Field, model_validator

Sex = Literal["male", "female"]
ActivityLevel = Literal["sedentary", "light", "moderate", "active", "very_active"]
Goal = Literal["lose", "maintain", "gain"]
MealType = Literal["breakfast", "lunch", "dinner", "snack"]
EntryMethod = Literal["photo", "barcode", "label", "search"]
NutrientField = Literal["kcal_100g", "protein_100g", "carb_100g", "fat_100g"]


class ORM(BaseModel):
    model_config = ConfigDict(from_attributes=True)


# --- auth ---

class Credentials(BaseModel):
    email: EmailStr
    password: str = Field(min_length=8, max_length=128)


class LoginRequest(BaseModel):
    email: EmailStr
    password: str


class TokenOut(BaseModel):
    access_token: str
    token_type: str = "bearer"


class UserOut(ORM):
    id: int
    email: str
    role: str
    has_profile: bool


# --- profile & targets ---

class ProfileIn(BaseModel):
    sex: Sex
    date_of_birth: date
    height_cm: float = Field(gt=80, lt=250)
    weight_kg: float = Field(gt=25, lt=300)
    activity_level: ActivityLevel
    goal: Goal


class ProfileOut(ORM, ProfileIn):
    pass


class TargetOut(ORM):
    kcal: int
    protein_g: int
    carb_g: int
    fat_g: int
    effective_from: date


class ProfileWithTarget(BaseModel):
    profile: ProfileOut
    target: TargetOut


# --- foods ---

class FoodOut(BaseModel):
    """A dish or a product, in one shape so the app can show both in one list."""

    kind: Literal["dish", "product"]
    id: int
    name: str
    name_ne: str = ""
    brand: str = ""
    serving_g: float
    kcal_100g: float
    protein_100g: float
    carb_100g: float
    fat_100g: float
    status: str = "approved"


class LabelSubmission(BaseModel):
    barcode: str | None = Field(default=None, max_length=32)
    name: str = Field(min_length=1, max_length=200)
    brand: str = Field(default="", max_length=120)
    serving_g: float = Field(default=100, gt=0)
    kcal_100g: float = Field(ge=0, le=900)
    protein_100g: float = Field(ge=0, le=100)
    carb_100g: float = Field(ge=0, le=100)
    fat_100g: float = Field(ge=0, le=100)
    uncertain_fields: list[NutrientField] = []


# --- dish predictions ---

class Guess(BaseModel):
    label: str
    confidence: float = Field(ge=0, le=1)


class PredictionIn(BaseModel):
    guesses: list[Guess] = Field(min_length=1, max_length=3)


class GuessOut(BaseModel):
    label: str
    confidence: float
    dish: FoodOut | None


class PredictionOut(BaseModel):
    id: int
    top_confidence: float
    # "confirm": show the guesses; "search": confidence too low, go straight to manual search
    action: Literal["confirm", "search"]
    guesses: list[GuessOut]


class PredictionResolve(BaseModel):
    # Set when the user picked a dish (one of the guesses, or one found by manual search).
    dish_id: int | None = None


# --- logging ---

class LogIn(BaseModel):
    log_date: date
    meal_type: MealType
    entry_method: EntryMethod
    grams: float = Field(gt=0, le=5000)
    dish_id: int | None = None
    product_id: int | None = None
    prediction_id: int | None = None

    @model_validator(mode="after")
    def exactly_one_food(self):
        if (self.dish_id is None) == (self.product_id is None):
            raise ValueError("Give exactly one of dish_id or product_id")
        return self


class LogOut(ORM):
    id: int
    log_date: date
    meal_type: str
    entry_method: str
    food_name: str
    dish_id: int | None
    product_id: int | None
    grams: float
    kcal: float
    protein_g: float
    carb_g: float
    fat_g: float


class Totals(BaseModel):
    kcal: float = 0
    protein_g: float = 0
    carb_g: float = 0
    fat_g: float = 0


class MealOut(BaseModel):
    meal_type: MealType
    totals: Totals
    entries: list[LogOut]


class DaySummary(BaseModel):
    date: date
    target: TargetOut | None
    eaten: Totals
    kcal_left: float | None
    meals: list[MealOut]


class HistoryDay(BaseModel):
    date: date
    kcal: float
    target_kcal: int | None
    rolling_avg_kcal: float


class HistoryOut(BaseModel):
    days: list[HistoryDay]
    average_kcal: float


# --- weight ---

class WeightIn(BaseModel):
    weight_kg: float = Field(gt=25, lt=300)


class WeightOut(ORM):
    id: int
    weight_kg: float
    logged_at: datetime


class WeightHistory(BaseModel):
    entries: list[WeightOut]
    change_4_weeks_kg: float | None
