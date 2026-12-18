# CloudCart - E-Commerce Microservices on Kubernetes (kOps + AWS)

![Kubernetes](https://img.shields.io/badge/Kubernetes-kOps-326CE5?logo=kubernetes&logoColor=white)
![Docker](https://img.shields.io/badge/Docker-2496ED?logo=docker&logoColor=white)
![AWS](https://img.shields.io/badge/AWS-EC2%20%7C%20ELB%20%7C%20EBS%20%7C%20S3-FF9900?logo=amazonaws&logoColor=white)
![Node.js](https://img.shields.io/badge/Node.js-Express-339933?logo=nodedotjs&logoColor=white)
![React](https://img.shields.io/badge/React-61DAFB?logo=react&logoColor=black)
![Prometheus](https://img.shields.io/badge/Prometheus-E6522C?logo=prometheus&logoColor=white)
![Grafana](https://img.shields.io/badge/Grafana-F46800?logo=grafana&logoColor=white)

CloudCart is a production-style **e-commerce microservices platform** running on a **Kubernetes cluster created with kOps on AWS**.
A React frontend talks to an **API Gateway**, which routes requests to **10 independent Node.js microservices**. Data lives in **MySQL (StatefulSet + EBS volume)** and **Redis**. Traffic enters through an **AWS Load Balancer + NGINX Ingress**, and the platform is observed with **Prometheus and Grafana**.

> **Credits:** The application code and concept come from a training project by **Reyaz Sir**.
> My part is the **DevOps side**: creating the kOps cluster, building and pushing the images, deploying everything on Kubernetes, setting up ingress, autoscaling, Prometheus alerts and the Grafana dashboard, then testing and troubleshooting it end to end.

## Architecture

![Architecture](docs/images/architecture.png)

**Request flow:** User -> AWS Load Balancer -> NGINX Ingress -> `/` Frontend (React + NGINX) or `/api` API Gateway -> microservice -> MySQL / Redis -> response.

## Screenshots

| Application | Grafana dashboard |
|---|---|
| ![App](docs/images/app-home.png) | ![Grafana](docs/images/grafana-dashboard.png) |

## Components

| Component | Job | Store |
|---|---|---|
| frontend | React UI served by NGINX | - |
| api-gateway | Single entry point, routes `/api/*` | - |
| auth-service | Register / login (JWT) | auth_db |
| user-service | User profiles | user_db |
| product-service | Catalog, admin product creation | product_db + Redis cache |
| inventory-service | Stock | inventory_db |
| cart-service | Cart | Redis |
| order-service | Order orchestration (Inventory, Payment, Shipping, Notification) | order_db |
| payment-service | Mock payment (card `1111` succeeds, `0000` fails) | payment_db |
| shipping-service | Shipments and tracking numbers | shipping_db |
| notification-service | Order notifications | notification_db |
| review-service | Product reviews | review_db |

## What is used

- **Kubernetes objects:** Namespace, Deployments, Services, StatefulSet (MySQL), PVC (EBS gp3), ConfigMap, Secret, Ingress, HPA
- **Containers:** one Dockerfile per service, multi-stage build for the frontend
- **Ingress:** NGINX Ingress Controller (Helm) behind an AWS Load Balancer
- **Observability:** kube-prometheus-stack, ServiceMonitor, 6 alert rules, 9-panel Grafana dashboard
- **Autoscaling:** Metrics Server + HPA on api-gateway, product-service and order-service (2 to 5 pods at 60% CPU)

## Repository structure

```
.
├── database/init.sql          # creates all service databases and seed data
├── docs/images/               # architecture and screenshots
├── frontend/                  # React app + NGINX config + Dockerfile
├── infra/kops/                # kOps cluster creation script
├── k8s/                       # all Kubernetes manifests (+ hpa.yaml, monitoring.yaml)
├── monitoring/                # Helm values + importable Grafana dashboard
├── scripts/                   # build-push.sh, deploy.sh, verify.sh, test-api.sh
└── services/                  # 11 Node.js services (api-gateway + 10 microservices)
```

## Quick start

**Prerequisites:** AWS account, an EC2 "kOps server" with an admin IAM role, Docker, Helm, kubectl, a Docker Hub account.

### 1. Create the cluster
```bash
export BUCKET=<globally-unique-name>.k8s.local
./infra/kops/create-cluster.sh
kubectl get nodes
```
Use bigger nodes (for example `m7i-flex.large`, 50 GB disk). Very small nodes run out of memory.

### 2. Build and push the images
```bash
export DOCKER_USER=<your-dockerhub-username>
export IMAGE_TAG=v1
docker login
./scripts/build-push.sh
```
Then replace the image owner in the manifests:
```bash
sed -i "s|YOUR_DOCKERHUB_USERNAME|$DOCKER_USER|g" k8s/backend.yaml k8s/frontend.yaml
```

### 3. Install NGINX Ingress and the monitoring stack
```bash
helm repo add ingress-nginx https://kubernetes.github.io/ingress-nginx
helm repo add prometheus-community https://prometheus-community.github.io/helm-charts
helm repo update

helm upgrade --install ingress-nginx ingress-nginx/ingress-nginx -n ingress-nginx --create-namespace

helm upgrade --install kube-prometheus-stack prometheus-community/kube-prometheus-stack \
  -n monitoring --create-namespace -f monitoring/values-monitoring.yaml
```

### 4. Deploy CloudCart
```bash
./scripts/deploy.sh
kubectl get pods -n ecommerce
kubectl get svc -n ingress-nginx      # EXTERNAL-IP is your application URL
```

### 5. Test
```bash
export APP_URL=http://<INGRESS-LOADBALANCER-DNS>
./scripts/test-api.sh
```

### 6. Monitoring and autoscaling
```bash
# label only the backend services (the frontend has no /metrics endpoint)
kubectl label svc api-gateway auth-service user-service product-service inventory-service \
  cart-service order-service payment-service shipping-service notification-service review-service \
  -n ecommerce cloudcart-monitor=true --overwrite

kubectl apply -f k8s/monitoring.yaml

kubectl apply -f https://github.com/kubernetes-sigs/metrics-server/releases/latest/download/high-availability-1.21+.yaml
kubectl apply -f k8s/hpa.yaml
```

**Grafana:** get the admin password and open Grafana:
```bash
kubectl get secret kube-prometheus-stack-grafana -n monitoring -o jsonpath="{.data.admin-password}" | base64 -d
kubectl port-forward svc/kube-prometheus-stack-grafana -n monitoring 3000:80
```
Then **Dashboards > New > Import > Upload** `monitoring/grafana-dashboard.json` and choose your Prometheus data source.

## API overview

| Method | Endpoint | Service |
|---|---|---|
| GET | `/api/products` | product |
| POST | `/api/auth/register`, `/api/auth/login` | auth |
| GET | `/api/inventory/:productId` | inventory |
| POST | `/api/cart/add` | cart |
| GET | `/api/cart/:userId` | cart |
| POST | `/api/orders` | order |
| GET | `/api/notifications` | notification |
| POST | `/api/reviews` | review |
| GET | `/api/reviews/product/:productId` | review |

## Alerts

CloudCartServiceDown, CloudCartHighApiGateway5xx, CloudCartPaymentFailures, CloudCartPodRestarts, CloudCartHighMemoryUsage, CloudCartHighCPUUsage.
Test the payment alert by placing a few orders with card number `0000`.

## Security note

The credentials in `k8s/mysql-secret.yaml` (and the defaults in the service code) are **demo values only**.
For a real environment use AWS Secrets Manager, External Secrets or Sealed Secrets, and never commit real passwords.

## Cleanup

```bash
kubectl delete namespace ecommerce
helm uninstall kube-prometheus-stack -n monitoring
helm uninstall ingress-nginx -n ingress-nginx
export KOPS_STATE_STORE=s3://$BUCKET
kops delete cluster --name cloudcart.k8s.local --yes
```
Delete the ingress first so the AWS Load Balancer is removed cleanly, otherwise it keeps costing money.

## Troubleshooting (common issues and fixes)

| Problem | Cause | Fix |
|---|---|---|
| `ImagePullBackOff` | Image name wrong or placeholder not replaced | Run the `sed` command in step 2, check `docker pull` |
| MySQL tables missing | Init script runs only on first start | Delete the StatefulSet and PVC, apply `k8s/mysql.yaml` again |
| Frontend loads but APIs fail | API Gateway or `/api` ingress rule | `kubectl logs deploy/api-gateway`, `kubectl describe ingress` |
| Grafana shows "No data" | No traffic yet or targets not scraped | Generate traffic, check Prometheus Status > Targets |
| HPA shows `<unknown>` | Metrics Server not working | `kubectl top nodes` must work first |

## Author

**Vaibhav Sudhakar Ingle** - Multicloud DevOps Engineer
