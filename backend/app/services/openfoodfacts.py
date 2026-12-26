"""Barcode fallback: look a product up on Open Food Facts when it is not in the local table."""

import httpx

from app.config import settings

KJ_PER_KCAL = 4.184


class OpenFoodFactsUnavailable(Exception):
    pass


def lookup(barcode: str) -> dict | None:
    """Return per-100g nutrition for the barcode, or None if Open Food Facts has no usable entry."""
    try:
        resp = httpx.get(
            f"{settings.open_food_facts_url}/{barcode}",
            params={"fields": "product_name,brands,nutriments,serving_quantity"},
            headers={"User-Agent": settings.open_food_facts_user_agent},
            timeout=8,
        )
    except httpx.HTTPError as exc:
        raise OpenFoodFactsUnavailable(str(exc)) from exc
    if resp.status_code == 404:
        return None
    if resp.status_code != 200:
        raise OpenFoodFactsUnavailable(f"HTTP {resp.status_code}")
    return parse_product(resp.json())


def parse_product(body: dict) -> dict | None:
    if body.get("status") != 1:
        return None
    product = body.get("product") or {}
    n = product.get("nutriments") or {}

    kcal = n.get("energy-kcal_100g")
    if kcal is None and n.get("energy_100g") is not None:
        kcal = float(n["energy_100g"]) / KJ_PER_KCAL
    name = (product.get("product_name") or "").strip()
    # Without a name or energy value the entry is no use for logging; treat it as not found.
    if kcal is None or not name:
        return None

    return {
        "name": name,
        "brand": (product.get("brands") or "").split(",")[0].strip(),
        "serving_g": float(product.get("serving_quantity") or 100),
        "kcal_100g": round(float(kcal), 1),
        "protein_100g": round(float(n.get("proteins_100g") or 0), 1),
        "carb_100g": round(float(n.get("carbohydrates_100g") or 0), 1),
        "fat_100g": round(float(n.get("fat_100g") or 0), 1),
    }
