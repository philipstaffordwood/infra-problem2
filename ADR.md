# Architecture Decision Record

## 1. What I Chose and Why

### Containerisation: Docker with multi-stage builds

Each microservice gets its own Dockerfile using a two-stage pattern:
- **Build stage** (`clojure:temurin-8-lein`): Compiles the uberjar. The project requires `common-utils` installed first as a shared library, then each service is built independently.
- **Runtime stage** (`eclipse-temurin:8-jre-jammy`): A minimal JRE image that runs the compiled JAR.

**Why**: Multi-stage builds keep runtime images small (~200MB vs ~500MB with build tools), reduce attack surface, and the same images run identically in development and production. Both base images are multi-architecture (amd64 + arm64), so any developer on Intel or Apple Silicon can run the project without modification.

### Local orchestration: Docker Compose

Docker Compose provides single-command startup (`docker compose up --build`) with service networking, environment variable injection, health checks, and dependency ordering.

**Why**: It's the standard for multi-container local development, requires no additional infrastructure, and directly satisfies the acceptance criterion that local execution be consistent with cloud execution.

### Infrastructure as Code: Terraform targeting AWS EC2

A single EC2 instance (t3.medium) running Docker Compose, provisioned via Terraform with:
- Custom VPC with public subnet and internet gateway
- Security groups restricting SSH and exposing only required ports
- User-data script that installs Docker and starts the application on boot

**Why**:
- **Terraform** is cloud-agnostic and the most widely adopted IaC tool — another developer can follow the docs without prior experience.
- **EC2** satisfies the IaaS requirement explicitly. The CIO ruled out PaaS (ECS, AppEngine, Heroku). A plain VM with Docker is the most portable option — the exact same containers run on any VM from any provider.
- **Single instance** is appropriate for an MVP shared test environment under time constraints.

### Static assets: Nginx sidecar container

Rather than the Python `serve.py` script from the original repo, I use nginx in a dedicated container to serve CSS with CORS headers.

**Why**: Nginx is production-grade, handles CORS consistently, and matches how static assets would be served in any real deployment (CDN or reverse proxy).

---

## 2. What I Considered and Ruled Out

| Alternative | Why I ruled it out |
|---|---|
| **ECS/Fargate** | Explicitly excluded by the CIO's IaaS-only constraint. Also adds AWS-specific abstractions that reduce portability. |
| **Kubernetes (EKS/k3s)** | Overkill for 3 microservices in an MVP. Adds complexity (manifests, ingress, service discovery) without proportional benefit at this scale. Would be my choice if scaling to many services. |
| **Ansible for provisioning** | Adds another tool to the stack. Terraform's `user_data` script handles instance bootstrap adequately for a single machine. Ansible becomes valuable when managing configuration drift across a fleet. |
| **Pulumi** | Less widely known than Terraform. Since the brief says "a developer unfamiliar with your tools should be able to run it," Terraform's broader community familiarity wins. |
| **CloudFormation** | Vendor-locked to AWS. Terraform supports the same AWS resources while being portable to Azure/GCP if needed. |
| **Pre-built images from a registry** | Would speed up cloud deployment but adds registry management. For an MVP test environment, building on the instance keeps the solution self-contained with fewer moving parts. |

---

## 3. Tradeoffs I Accepted

### Single instance (no high availability)
All services run on one EC2 instance. If it fails, everything fails. **Acceptable** because this is a shared test environment for an MVP, not production.

### Building images on the instance
The EC2 user-data script clones the repo and builds Docker images on first boot (~5-8 minutes). **Acceptable** for an MVP; in production I'd pull pre-built images from ECR.

### No HTTPS/TLS
The application serves over plain HTTP. **Acceptable** for internal team testing. Production would use an ALB with ACM certificates.

### Token in plaintext
The `NEWSFEED_SERVICE_TOKEN` appears in docker-compose.yml and Terraform user-data. **Acceptable** under time constraint. Production would use AWS Secrets Manager with IAM-based injection.

### No auto-scaling or load balancing
A single instance with no redundancy. **Acceptable** for a small team testing features together.

---

## 4. What I Would Address First With More Time

1. **Pre-built images via CI/CD → ECR** — Push immutable images on merge, pull on deploy. Eliminates slow first-boot builds and ensures what's tested is exactly what's deployed.

2. **HTTPS via ALB + ACM** — Place an Application Load Balancer in front with a certificate. Also enables zero-downtime rolling deploys.

3. **Secrets management** — Move the newsfeed token to AWS Secrets Manager; inject at runtime via instance IAM role.

4. **Multi-AZ deployment** — Auto Scaling Group with min 2 instances across availability zones for high availability.

5. **Monitoring** — CloudWatch agent, structured logging, health check alarms, and a dashboard.

6. **Environment separation** — Terraform workspaces or separate state files for dev/staging/prod, with stricter security groups and private subnets for backend services.

7. **Container orchestration at scale** — Migrate from Docker Compose on EC2 to Kubernetes (k3s or EKS). Still IaaS-compatible since you manage the cluster yourself.
