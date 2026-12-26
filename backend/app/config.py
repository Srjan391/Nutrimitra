from pydantic_settings import BaseSettings, SettingsConfigDict


class Settings(BaseSettings):
    model_config = SettingsConfigDict(env_file=".env", extra="ignore")

    database_url: str = "postgresql+psycopg://nutrimitra:nutrimitra@localhost:5432/nutrimitra"
    jwt_secret: str = "change-me"
    jwt_expire_days: int = 7
    admin_session_secret: str = "change-me-too"
    open_food_facts_url: str = "https://world.openfoodfacts.org/api/v2/product"
    open_food_facts_user_agent: str = "NutriMitra/0.1 (student project)"
    dish_confidence_threshold: float = 0.6


settings = Settings()
