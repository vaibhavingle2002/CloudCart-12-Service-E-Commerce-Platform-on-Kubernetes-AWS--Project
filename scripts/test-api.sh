#!/bin/bash
# Quick smoke test through the API Gateway.
# Usage: APP_URL=http://<INGRESS-LB-DNS> ./scripts/test-api.sh
set -u
APP_URL="${APP_URL:?export APP_URL=http://<ingress-loadbalancer-dns>}"
H='Content-Type: application/json'
echo "== Products";        curl -s "$APP_URL/api/products"; echo
echo "== Register";        curl -s -X POST "$APP_URL/api/auth/register" -H "$H" -d '{"name":"Demo","email":"demo@example.com","password":"password123"}'; echo
echo "== Login";           curl -s -X POST "$APP_URL/api/auth/login" -H "$H" -d '{"email":"demo@example.com","password":"password123"}'; echo
echo "== Inventory";       curl -s "$APP_URL/api/inventory/1"; echo
echo "== Add to cart";     curl -s -X POST "$APP_URL/api/cart/add" -H "$H" -d '{"userId":1,"productId":1,"name":"Laptop Pro 15","price":89999,"quantity":1}'; echo
echo "== Place order (payment success, card 1111)"; curl -s -X POST "$APP_URL/api/orders" -H "$H" -d '{"userId":1,"cardNumber":"1111","items":[{"productId":1,"name":"Laptop Pro 15","price":89999,"quantity":1}]}'; echo
echo "== Place order (payment failure, card 0000)"; curl -s -X POST "$APP_URL/api/orders" -H "$H" -d '{"userId":1,"cardNumber":"0000","items":[{"productId":2,"name":"Wireless Mouse","price":1499,"quantity":1}]}'; echo
echo "== Notifications";   curl -s "$APP_URL/api/notifications"; echo
