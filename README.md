# Online Newsfeed — DevOps Assessment

Containerised deployment of a microservices-based online newsfeed application, consisting of three Clojure services (**quotes**, **newsfeed**, **front-end**) and a static asset server.

## Architecture Overview

```
┌─────────────────────────────────────────────────────┐
│                    EC2 Instance                       │
 │                                                      │
 │  ┌────────────┐  ┌────────────┐  ┌──────────────┐  │
 │  │   quotes   │  │  newsfeed  │  │    static    │  │
 │  │   :8080    │  │   :8080    │  │  (nginx:80)  │  │
 │  └─────┬──────┘  └─────┬──────┘  └──────┬───────┘  │
 │        │                │                │          │
 │        └────────┬───────┘                │          │
 │                 │                        │          │
 │         ┌───────▼────────┐               │          │
 │         │   front-end    │◄──────────────┘          │
 │         │    :8080       │                          │
 │         └───────┬────────┘                          │
 │                 │                                    │
 └─────────────────┼────────────────────────────────────┘
                   │
             Port 8080 exposed
                   │
               Internet
```

## Prerequisites

- **Docker** (>= 20.10) & **Docker Compose** (>= 2.0)
- **Terraform** (>= 1.0) — for cloud deployment
- **AWS CLI** configured with credentials — for cloud deployment
- An **EC2 Key Pair** in your target AWS region

## User Story 1: Local Development Environment

### Quick Start

```bash
# Clone the repository
git clone https://github.com/mkhle/melio-infra-problem.git
cd melio-infra-problem

# Build and start all services
docker compose up --build

# The front-end will be available at:
# http://localhost:8080
```

### Verifying the Services

| Service    | URL                          | Health Check              |
|-----------|------------------------------|---------------------------|
| Front-end | http://localhost:8080         | http://localhost:8080/ping |
| Quotes    | http://localhost:8081         | http://localhost:8081/ping |
| Newsfeed  | http://localhost:8082         | http://localhost:8082/ping |
| Static    | http://localhost:8000/css/    | http://localhost:8000/     |

### Stopping the Environment

```bash
docker compose down
```

### Rebuilding After Code Changes

```bash
docker compose up --build
```

### Notes

- First build takes ~5 minutes (downloading Clojure dependencies). Subsequent builds are faster due to Docker layer caching.
- The local environment uses the same Docker images that run in the cloud, ensuring dev/prod parity.
- The `NEWSFEED_SERVICE_TOKEN` is configured in docker-compose.yml. In production, this should be injected via a secrets manager.

---

## User Story 2: Cloud Deployment (AWS)

### Prerequisites

1. **AWS CLI** installed and configured (`aws configure`)
2. **Terraform** installed (https://developer.hashicorp.com/terraform/install)
3. An **EC2 Key Pair** created in your target region:
   ```bash
   aws ec2 create-key-pair --key-name newsfeed-key --query 'KeyMaterial' \
     --output text > ~/.ssh/newsfeed-key.pem
   chmod 400 ~/.ssh/newsfeed-key.pem
   ```

### Deployment Steps

```bash
cd terraform

# Copy and configure variables
cp terraform.tfvars.example terraform.tfvars
# Edit terraform.tfvars with your key pair name and IP

# Initialise Terraform
terraform init

# Review the plan
terraform plan

# Deploy
terraform apply
```

After `terraform apply` completes, you'll see output like:

```
application_url = "http://<public-ip>:8080"
ssh_command     = "ssh -i <your-key>.pem ec2-user@<public-ip>"
```

**Note:** The application takes approximately 5-8 minutes to become available after the instance launches (Docker builds happen on the instance via user-data).

### Verifying the Deployment

```bash
# Check if the front-end is responding
curl http://<public-ip>:8080/ping

# Or open in your browser
open http://<public-ip>:8080
```

### SSH into the Instance (for debugging)

```bash
ssh -i ~/.ssh/newsfeed-key.pem ec2-user@<public-ip>

# Check service status
sudo /usr/local/bin/docker-compose -f /opt/app/docker-compose.yml ps
sudo /usr/local/bin/docker-compose -f /opt/app/docker-compose.yml logs
```

### Tearing Down

```bash
cd terraform
terraform destroy
```

---

## Optional: CI/CD Pipeline

A GitHub Actions workflow is included at `.github/workflows/build.yml`. It:

1. **Builds** container images for all four services in parallel
2. **Pushes** images to GitHub Container Registry (GHCR) on push to main/develop
3. **Runs integration tests** — spins up all services via Docker Compose and verifies HTTP responses

To use it, just push to GitHub. The workflow uses `GITHUB_TOKEN` so no additional secrets are needed for image publishing.

---

## Project Structure

```
.
├── README.md                  # This file
├── ADR.md                     # Architecture Decision Record
├── docker-compose.yml         # Local development compose file
├── Makefile                   # Original build system (Leiningen)
├── common-utils/              # Shared Clojure library
├── quotes/                    # Quote microservice
│   └── Dockerfile
├── newsfeed/                  # Newsfeed aggregator microservice
│   └── Dockerfile
├── front-end/                 # Front-end web app
│   └── Dockerfile
├── static/                    # Nginx static asset server
│   ├── Dockerfile
│   └── nginx.conf
├── terraform/                 # AWS infrastructure as code
│   ├── main.tf
│   ├── variables.tf
│   ├── outputs.tf
│   ├── user-data.sh
│   └── terraform.tfvars.example
└── .github/workflows/
    └── build.yml              # CI/CD pipeline
```
