using System.Text.Json;
using Npgsql;

var builder = WebApplication.CreateBuilder(args);
builder.Logging.SetMinimumLevel(LogLevel.Warning);

var connString = builder.Configuration.GetConnectionString("Postgres")
    ?? Environment.GetEnvironmentVariable("ConnectionStrings__Postgres")
    ?? "Host=localhost;Port=5432;Database=benchdb;Username=bench;Password=benchpassword;Maximum Pool Size=20";

var dataSourceBuilder = new NpgsqlDataSourceBuilder(connString);
await using var dataSource = dataSourceBuilder.Build();

var app = builder.Build();

app.MapGet("/api/v1/ping", () => Results.Ok(new { status = "ok" }));

app.MapPost("/api/v1/orders/validate", async (HttpRequest request) =>
{
    using var doc = await JsonDocument.ParseAsync(request.Body);
    var body = doc.RootElement;
    string? GetString(string name) => body.TryGetProperty(name, out var p) && p.ValueKind == JsonValueKind.String ? p.GetString() : null;
    foreach (var field in new[] { "orderId", "customerId", "currency", "status", "createdAt" })
        if (string.IsNullOrEmpty(GetString(field))) return Results.BadRequest(new { error = "required string field is empty" });
    foreach (var field in new[] { "shippingCountry", "shippingCity", "shippingZip" })
        if (string.IsNullOrEmpty(GetString(field))) return Results.BadRequest(new { error = "shipping address is incomplete" });
    if (!body.TryGetProperty("priority", out var pr) || pr.ValueKind != JsonValueKind.Number || !pr.TryGetInt32(out var priority) || priority < 0 || priority > 9)
        return Results.BadRequest(new { error = "priority out of range" });
    if (!body.TryGetProperty("items", out var itemsEl) || itemsEl.ValueKind != JsonValueKind.Array || itemsEl.GetArrayLength() == 0)
        return Results.BadRequest(new { error = "order must contain at least one item" });

    double subtotal = 0;
    var itemCount = 0;
    foreach (var item in itemsEl.EnumerateArray())
    {
        var sku = item.TryGetProperty("sku", out var s) && s.ValueKind == JsonValueKind.String ? s.GetString() : null;
        if (string.IsNullOrEmpty(sku)
            || !item.TryGetProperty("quantity", out var q) || q.ValueKind != JsonValueKind.Number || !q.TryGetInt32(out var qty) || qty <= 0
            || !item.TryGetProperty("unitPrice", out var up) || up.ValueKind != JsonValueKind.Number || !up.TryGetDouble(out var price) || price <= 0)
            return Results.BadRequest(new { error = "invalid line item" });
        subtotal += qty * price;
        itemCount++;
    }
    var discount = GetString("couponCode") == "SAVE10" ? subtotal * 0.10 : 0.0;
    var total = Math.Round(subtotal - discount, 2, MidpointRounding.AwayFromZero);
    return Results.Ok(new { valid = true, total, currency = GetString("currency"), itemCount });
});

app.MapGet("/api/v1/users/{id}", async (string id) =>
{
    if (!int.TryParse(id, out var uid)) return Results.BadRequest(new { error = "invalid id" });
    await using var cmd = dataSource.CreateCommand("SELECT id, name, email, active FROM users WHERE id = $1");
    cmd.Parameters.AddWithValue(uid);
    await using var reader = await cmd.ExecuteReaderAsync();
    if (!await reader.ReadAsync()) return Results.NotFound(new { error = "not found" });
    return Results.Ok(new { id = reader.GetInt32(0), name = reader.GetString(1), email = reader.GetString(2), active = reader.GetBoolean(3) });
});

app.MapPost("/api/v1/audit", async (HttpRequest request) =>
{
    using var doc = await JsonDocument.ParseAsync(request.Body);
    var body = doc.RootElement;
    var actor = body.TryGetProperty("actor", out var a) ? a.GetString() ?? "" : "";
    var action = body.TryGetProperty("action", out var ac) ? ac.GetString() ?? "" : "";
    string? metadata = body.TryGetProperty("metadata", out var m) && m.ValueKind == JsonValueKind.String ? m.GetString() : null;

    await using var conn = await dataSource.OpenConnectionAsync();
    await using var tx = await conn.BeginTransactionAsync();
    await using var cmd = new NpgsqlCommand("INSERT INTO audit_events(actor, action, metadata, created_at) VALUES ($1, $2, $3, NOW()) RETURNING id", conn, tx);
    cmd.Parameters.AddWithValue(actor);
    cmd.Parameters.AddWithValue(action);
    cmd.Parameters.AddWithValue((object?)metadata ?? DBNull.Value);
    var id = (int)(await cmd.ExecuteScalarAsync())!;
    await tx.CommitAsync();
    return Results.Json(new { id }, statusCode: 201);
});

app.Run("http://0.0.0.0:8080");
