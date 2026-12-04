package main

import (
	"context"
	"log"
	"net/http"
	"os"
	"strconv"
	"time"

	"github.com/gin-gonic/gin"
	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgxpool"
)

type orderItem struct {
	SKU       string  `json:"sku"`
	Quantity  int     `json:"quantity"`
	UnitPrice float64 `json:"unitPrice"`
}

type orderRequest struct {
	OrderID         string      `json:"orderId"`
	CustomerID      string      `json:"customerId"`
	Currency        string      `json:"currency"`
	Status          string      `json:"status"`
	CreatedAt       string      `json:"createdAt"`
	Items           []orderItem `json:"items"`
	ShippingCountry string      `json:"shippingCountry"`
	ShippingCity    string      `json:"shippingCity"`
	ShippingZip     string      `json:"shippingZip"`
	CouponCode      string      `json:"couponCode"`
	Notes           string      `json:"notes"`
	Priority        int         `json:"priority"`
}

type auditRequest struct {
	Actor    string  `json:"actor"`
	Action   string  `json:"action"`
	Metadata *string `json:"metadata"`
}

func main() {
	gin.SetMode(gin.ReleaseMode)
	r := gin.New()
	r.Use(gin.Recovery())

	dbURL := "postgres://" + env("DB_USER", "bench") + ":" + env("DB_PASS", "benchpassword") +
		"@" + env("DB_HOST", "localhost") + ":" + env("DB_PORT", "5432") + "/" + env("DB_NAME", "benchdb")
	cfg, err := pgxpool.ParseConfig(dbURL)
	if err != nil {
		log.Fatal(err)
	}
	cfg.MaxConns = 20
	cfg.MinConns = 20
	pool, err := pgxpool.NewWithConfig(context.Background(), cfg)
	if err != nil {
		log.Fatal(err)
	}
	defer pool.Close()

	r.GET("/api/v1/ping", func(c *gin.Context) {
		c.JSON(http.StatusOK, gin.H{"status": "ok"})
	})

	r.POST("/api/v1/orders/validate", func(c *gin.Context) {
		var req orderRequest
		if err := c.ShouldBindJSON(&req); err != nil {
			c.JSON(http.StatusBadRequest, gin.H{"error": "invalid json"})
			return
		}
		if req.OrderID == "" || req.CustomerID == "" || req.Currency == "" || req.Status == "" || req.CreatedAt == "" {
			c.JSON(http.StatusBadRequest, gin.H{"error": "required string field is empty"})
			return
		}
		if req.ShippingCountry == "" || req.ShippingCity == "" || req.ShippingZip == "" {
			c.JSON(http.StatusBadRequest, gin.H{"error": "shipping address is incomplete"})
			return
		}
		if req.Priority < 0 || req.Priority > 9 {
			c.JSON(http.StatusBadRequest, gin.H{"error": "priority out of range"})
			return
		}
		if len(req.Items) == 0 {
			c.JSON(http.StatusBadRequest, gin.H{"error": "order must contain at least one item"})
			return
		}
		var subtotal float64
		for _, item := range req.Items {
			if item.SKU == "" || item.Quantity <= 0 || item.UnitPrice <= 0 {
				c.JSON(http.StatusBadRequest, gin.H{"error": "invalid line item"})
				return
			}
			subtotal += float64(item.Quantity) * item.UnitPrice
		}
		discount := 0.0
		if req.CouponCode == "SAVE10" {
			discount = subtotal * 0.10
		}
		total := float64(int((subtotal-discount)*100+0.5)) / 100
		c.JSON(http.StatusOK, gin.H{
			"valid":     true,
			"total":     total,
			"currency":  req.Currency,
			"itemCount": len(req.Items),
		})
	})

	r.GET("/api/v1/users/:id", func(c *gin.Context) {
		id, err := strconv.Atoi(c.Param("id"))
		if err != nil {
			c.JSON(http.StatusBadRequest, gin.H{"error": "invalid id"})
			return
		}
		var (
			uid    int
			name   string
			email  string
			active bool
		)
		err = pool.QueryRow(context.Background(),
			"SELECT id, name, email, active FROM users WHERE id = $1", id,
		).Scan(&uid, &name, &email, &active)
		if err == pgx.ErrNoRows {
			c.JSON(http.StatusNotFound, gin.H{"error": "not found"})
			return
		}
		if err != nil {
			c.JSON(http.StatusInternalServerError, gin.H{"error": "db error"})
			return
		}
		c.JSON(http.StatusOK, gin.H{"id": uid, "name": name, "email": email, "active": active})
	})

	r.POST("/api/v1/audit", func(c *gin.Context) {
		var req auditRequest
		if err := c.ShouldBindJSON(&req); err != nil {
			c.JSON(http.StatusBadRequest, gin.H{"error": "invalid json"})
			return
		}
		tx, err := pool.Begin(context.Background())
		if err != nil {
			c.JSON(http.StatusInternalServerError, gin.H{"error": "db error"})
			return
		}
		defer tx.Rollback(context.Background())
		var id int
		err = tx.QueryRow(context.Background(),
			"INSERT INTO audit_events(actor, action, metadata, created_at) VALUES ($1, $2, $3, NOW()) RETURNING id",
			req.Actor, req.Action, req.Metadata,
		).Scan(&id)
		if err != nil {
			c.JSON(http.StatusInternalServerError, gin.H{"error": "db error"})
			return
		}
		if err := tx.Commit(context.Background()); err != nil {
			c.JSON(http.StatusInternalServerError, gin.H{"error": "db error"})
			return
		}
		c.JSON(http.StatusCreated, gin.H{"id": id})
	})

	srv := &http.Server{Addr: ":8080", Handler: r, ReadHeaderTimeout: 5 * time.Second}
	if err := srv.ListenAndServe(); err != nil && err != http.ErrServerClosed {
		log.Fatal(err)
	}
}

func env(key, fallback string) string {
	if v := os.Getenv(key); v != "" {
		return v
	}
	return fallback
}
