# DentiScan — Dental Practice Management & Clinical Diagnostic Platform

[![Flutter](https://img.shields.io/badge/Flutter-3.24-02569B?logo=flutter&logoColor=white)](https://flutter.dev)
[![FastAPI](https://img.shields.io/badge/FastAPI-0.109-009688?logo=fastapi&logoColor=white)](https://fastapi.tiangolo.com)
[![Python](https://img.shields.io/badge/Python-3.11-3776AB?logo=python&logoColor=white)](https://www.python.org)
[![PostgreSQL](https://img.shields.io/badge/PostgreSQL-16-336791?logo=postgresql&logoColor=white)](https://www.postgresql.org)
[![Docker](https://img.shields.io/badge/Docker-Compose-2496ED?logo=docker&logoColor=white)](https://www.docker.com)
[![Architecture](https://img.shields.io/badge/Architecture-Microservices-8A2BE2)](https://github.com/dentiscan/monorepository-)

**DentiScan** is an end-to-end, multi-tier dental practice management and clinical diagnostic monorepository. It combines a cross-platform Flutter application (supporting both dentists and patients) with a distributed microservices backend built on FastAPI and PostgreSQL 16.

---

## 1. System Architecture

The monorepository is organized around domain-driven design, clean architecture, and strict service boundary isolation:

```
├── backend/                       # FastAPI Microservices Ecosystem
│   ├── gateway/                   # Central API Gateway, JWT verification, Routing & SAGA Orchestrator (Port 8000)
│   ├── identity_service/          # User authentication, Argon2id hashing, token_version session revocation (Port 8001)
│   ├── professional_service/      # Dentist profile, COP license validation, clinical credentials (Port 8002)
│   ├── clinic_service/            # Clinic management, pricing catalog, operating hours & scheduling (Port 8003)
│   └── subscription_service/      # Multi-tier plans, invoice generation, DEMO checkout isolation (Port 8004)
├── frontend/                      # Multi-platform Flutter Application (Dentist & Patient portals)
│   ├── lib/
│   │   ├── core/                  # Design system tokens, network client, routing, secure storage
│   │   └── features/              # Feature modules: auth, account, clinic, procedures, registration, subscriptions
│   ├── test/                      # Unit and widget test suites
│   └── integration_test/          # End-to-end user journey tests
├── base_de_datos/                 # PostgreSQL multi-schema init scripts (least-privilege service roles)
├── docs/                          # Technical specifications, Figma mappings, QA closure reports & visual evidence
├── scripts/                       # Local development and database verification utilities
├── tests/                         # Pytest backend integration and security test suites
├── docker-compose.yml             # Container orchestration with internal network segregation
└── .env.example                   # Sanitized configuration template for local development
```

### Database Multi-Schema Isolation
PostgreSQL 16 isolates each domain boundary into independent schemas managed by dedicated service accounts:
- `identity_schema` owned by `identity_user`
- `professional_schema` owned by `prof_user`
- `clinic_schema` owned by `clinic_user`
- `subscription_schema` owned by `subs_user`
- `saga_schema` owned by `gateway_user`

---

## 2. Key Modules & Features

### A. Subscriptions & Payment Methods (DEMO Simulation Mode)
- **14 Screens Implemented:** Full user journey compliant with Figma specifications (O-038 Settings, O-041 Link Yape, O-042 Add Card, O-083 Activation, O-084 Plans, O-085 Checkout, O-086 Unauthorized/Rejected, O-087 Receipt, O-088 Invoices, O-089 Error, O-124 Load Error, O-133 Receipt Ready, O-134 Receipt Sent).
- **DEMO Checkout Isolation:** Mock card and Yape transactions operate strictly in simulation mode without executing unverified third-party credit card charges or corrupting production fiscal tables.
- **Local Payment Method Persistence:** Saved card metadata (last 4 digits, brand) and linked Yape phone numbers are stored encrypted locally per dentist ID.
- **Cancellation & Grace Period Management:** Subscription cancellation transitions to `CANCELLED (DEMO)` while preserving access until the current billing cycle expires, preventing premature service disruption.

### B. Identity, Security & Immediate Session Revocation
- **Cryptographic Password Hashing:** User passwords are encrypted using Argon2id.
- **Token Versioning (`token_version`):** When a dentist or patient rotates their password or logs out, the database increments their `token_version`. Any previously issued JWT tokens are rejected immediately at the API Gateway.
- **COP License Verification:** Professional COP numbers are validated against regulatory formats.

### C. Clinical Operations & Scheduling
- **Procedures & Pricing Catalog:** Multi-category dental treatment catalog with live price management.
- **Operating Hours & Chair Availability:** Weekday and weekend schedule configuration, holiday exceptions, and chair allocation.

---

## 3. Getting Started

### Prerequisites
- **Docker & Docker Compose:** Version 24+
- **Flutter SDK:** Version 3.24+ (Channel stable)
- **Python:** Version 3.10+ or 3.11+
- **Android Studio / Xcode:** For mobile emulators

### Step 1: Environment Configuration
Copy the provided sanitized template to create your local environment file:
```bash
cp .env.example .env.local
```
*(Customize passwords and secrets in `.env.local` as needed for your local workstation. Never commit `.env.local` to source control).*

### Step 2: Launch Backend Microservices
Start the PostgreSQL database and all FastAPI services via Docker Compose:
```bash
docker compose --env-file .env.local up -d --build
```

Verify service health:
```bash
docker compose ps
```

The API Gateway will be available at `http://localhost:8000` and its OpenAPI documentation at `http://localhost:8000/docs`.

### Step 3: Run the Flutter Frontend
Navigate to the `frontend/` directory, fetch dependencies, and launch the application:
```bash
cd frontend
flutter pub get
flutter run
```

---

## 4. Automated Testing

### Frontend (Unit & Widget Tests)
```bash
cd frontend
flutter test test/payment_methods_and_cancellation_test.dart
flutter test test/hu0034_to_hu0038_subscriptions_test.dart
```

### Backend (Integration & Security Tests)
Ensure backend services are running in Docker, then execute the pytest test suites:
```bash
pytest tests/ -v
```

---

## 5. Security & Compliance Policy

- **No Hardcoded Credentials:** All credentials, database connection strings, and JWT secret keys are injected strictly via environment variables.
- **Anonymization & PHI Protection:** Patient identifiers and clinical notes comply with medical data privacy guidelines.
- **Network Segregation:** Microservices communicate via internal Docker bridge networks (`dentiscan_internal_net`), exposing only the API Gateway (`dentiscan-gateway:8000`) to host consumers.

---

## 6. Academic License & Attribution

This project is developed as part of the professional degree thesis in Software Engineering. All rights reserved by the DentiScan development team and project stakeholders.
