import os
from contextlib import asynccontextmanager

import asyncpg
from fastapi import FastAPI, Request
from fastapi.responses import JSONResponse

pool: asyncpg.Pool | None = None


@asynccontextmanager
async def lifespan(app: FastAPI):
    global pool
    pool = await asyncpg.create_pool(
        host=os.getenv("DB_HOST", "localhost"),
        port=int(os.getenv("DB_PORT", "5432")),
        database=os.getenv("DB_NAME", "benchdb"),
        user=os.getenv("DB_USER", "bench"),
        password=os.getenv("DB_PASS", "benchpassword"),
        min_size=20,
        max_size=20,
    )
    yield
    await pool.close()


app = FastAPI(lifespan=lifespan, docs_url=None, redoc_url=None, openapi_url=None)


@app.get("/api/v1/ping")
async def ping():
    return {"status": "ok"}


@app.post("/api/v1/orders/validate")
async def validate(request: Request):
    try:
        body = await request.json()
    except Exception:
        return JSONResponse({"error": "invalid json"}, status_code=400)

    for field in ["orderId", "customerId", "currency", "status", "createdAt"]:
        if not body.get(field):
            return JSONResponse({"error": "required string field is empty"}, status_code=400)
    for field in ["shippingCountry", "shippingCity", "shippingZip"]:
        if not body.get(field):
            return JSONResponse({"error": "shipping address is incomplete"}, status_code=400)

    priority = body.get("priority", 0)
    if not isinstance(priority, int) or priority < 0 or priority > 9:
        return JSONResponse({"error": "priority out of range"}, status_code=400)

    items = body.get("items")
    if not isinstance(items, list) or len(items) == 0:
        return JSONResponse({"error": "order must contain at least one item"}, status_code=400)

    subtotal = 0.0
    for item in items:
        sku = item.get("sku")
        quantity = item.get("quantity")
        unit_price = item.get("unitPrice")
        if not sku or not isinstance(quantity, int) or quantity <= 0 or not isinstance(unit_price, (int, float)) or unit_price <= 0:
            return JSONResponse({"error": "invalid line item"}, status_code=400)
        subtotal += quantity * float(unit_price)

    discount = subtotal * 0.10 if body.get("couponCode") == "SAVE10" else 0.0
    total = round(subtotal - discount + 1e-9, 2)
    return {"valid": True, "total": total, "currency": body["currency"], "itemCount": len(items)}


@app.get("/api/v1/users/{user_id}")
async def get_user(user_id: str):
    try:
        uid = int(user_id)
    except ValueError:
        return JSONResponse({"error": "invalid id"}, status_code=400)
    assert pool is not None
    row = await pool.fetchrow("SELECT id, name, email, active FROM users WHERE id = $1", uid)
    if row is None:
        return JSONResponse({"error": "not found"}, status_code=404)
    return {"id": int(row["id"]), "name": row["name"], "email": row["email"], "active": bool(row["active"])}


@app.post("/api/v1/audit")
async def audit(request: Request):
    try:
        body = await request.json()
    except Exception:
        return JSONResponse({"error": "invalid json"}, status_code=400)
    assert pool is not None
    async with pool.acquire() as conn:
        async with conn.transaction():
            row = await conn.fetchrow(
                "INSERT INTO audit_events(actor, action, metadata, created_at) VALUES ($1, $2, $3, NOW()) RETURNING id",
                body.get("actor", ""),
                body.get("action", ""),
                body.get("metadata"),
            )
    return JSONResponse({"id": int(row["id"])}, status_code=201)
