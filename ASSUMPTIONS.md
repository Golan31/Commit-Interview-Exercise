# Assumptions

Meridian did not reply to the clarification email. These are the decisions we are building against. The email is unchanged.

Each resolution below corresponds to a question or objection in `CLARIFICATIONS.md`. Further assumptions are the choices we deliberately left out of that email.

## Resolutions of the email

### Networking

**Decision.** A custom-mode VPC in this project, one subnet in the deployment region, Private Google Access enabled, and no default-allow rules for SSH, RDP, or Postgres. Cloud SQL for PostgreSQL has public IP disabled and is exposed only through a Private Service Connect endpoint in that subnet. No Shared VPC, no use of the default network.

**Reasoning.** The brief's claim that private IP places the database in the application VPC is incorrect, and the default VPC adds subnets outside the EU plus firewall rules that allow SSH and RDP from the internet. Private Service Connect is the production pattern: the application reaches an endpoint we control, and a later network can get its own endpoint without re-peering. Private Service Access remains the fallback only if PSC blocks the build. The slice still does not go into the default VPC in that case.

### CI credentials and service accounts

**Decision.** We will not use the service account Meridian says they have already created. We will create two service accounts in this project:

- A deployer identity for Terraform, used from GitHub Actions through Workload Identity Federation.
- A runtime identity for the API, limited to connecting to Cloud SQL and reading the two secrets.

No JSON key is created for either account. GitHub holds no GCP credential. Federation is bound to this repository, and apply is limited to the protected branch. Until the repository is on GitHub, local applies use the operator's own Application Default Credentials.

**Reasoning.** They did not send an address or a role list, and we would not accept an unseen account or a key file. Two identities keep Terraform's privilege off the running service. Workload Identity Federation is the production credential pattern; copying the estate's long-lived keys is the thing this slice is meant to replace.

### Migrations

**Decision.** Direct access from a developer laptop is not mandatory. We will not build a bastion, IAP tunnel, VPN, or authorized-network exception. Schema migrations run as a Cloud Run Job on the private path, under its own service account, which can connect to Cloud SQL and read the database password only.

**Reasoning.** The brief requires the database to be unreachable from the internet. A laptop cannot route to a private PSC endpoint, and a public IP would fail that requirement even behind the Auth Proxy. They did not say laptop access was mandatory. A job inside GCP gives developers a way to run migrations without opening a database port to the internet.

### Region

**Decision.** Deploy the slice in `europe-west3` (Frankfurt). One region only. No US resources, no multi-region database, no cross-region replica.

**Reasoning.** The email offered `europe-west1` if they had no residency preference, and asked them to require Frankfurt for the German customer base. They did not reply. Frankfurt is the region we would defend for a payments company with customers in Germany: the data stays in the EEA, in Germany. Serving US customers later is a separate decision about whether payment data can leave the EEA, and it is out of this slice. The health endpoint reports `europe-west3`.

### Data in this project

**Decision.** The project holds no cardholder data and no production payment data. It is outside PCI scope. The database contains a trivial schema and synthetic rows only. The third-party token is a placeholder generated for this exercise, and the service does not call that provider.

**Reasoning.** They did not correct the statement in the email. A proof of concept inside PCI scope would be a different design (dedicated controls, a different review), and we will not invent that scope. The health check only has to query Cloud SQL and read a secret.

### Compute

**Decision.** Cloud Run is the compute platform for this slice. One stateless service, ingress open so `/health` has a public HTTPS URL, Direct VPC egress into the subnet that holds the PSC endpoint. We will not build a Serverless VPC Access connector, Cloud NAT, or GKE.

**Reasoning.** They did not name a GKE standard. Cloud Run matches one containerized HTTP API, gives the public URL the evaluation needs, and has a real runtime service account. Direct VPC egress reaches the PSC endpoint without an always-on connector or NAT gateway. GKE would not fit the time box and is not required to prove the pattern.

### What the public service is allowed to do

**Decision.** `GET /health` is unauthenticated (`allUsers` invoke on that service). There is no Cloud Armor policy and no Identity-Aware Proxy. The database password and the placeholder API token are stored in Secret Manager and read by the runtime service account when a request is handled. Neither value is in the repository or the image.

**Reasoning.** The acceptance test is a public URL. Authentication and Cloud Armor are the production front door, and they are not required to prove the data path. The brief requires both values to stay out of the code and to be read under the application's own identity.

## Further assumptions

These were left out of the email because they do not need a customer answer. Each one is the choice the build will follow.

### Project and delivery

- The slice runs in a dedicated project on our own Google Cloud account. We do not have Meridian's organization, folders, or org policies. We still behave as if public IP on Cloud SQL and service-account key creation were prohibited: we will not create either.
- Resource names use the prefix `meridian-`.
- The candidate name reported by `/health` is Golan Cohen.
- The short git SHA reported by `/health` is the commit actually deployed, injected at build or deploy time. `db` and `secret` are the result of a live query and a live secret read on that request. Neither field is hardcoded.
- The public URL is the default Cloud Run URL. No custom domain.
- Container images live in Artifact Registry in `europe-west3`.
- After the review, the environment is destroyed. Deletion protection stays off so that teardown is possible. The environment stays up until the review is finished.

### Network detail

- One subnet, `10.10.0.0/24`, in `europe-west3`. The range is only for this slice.
- The PSC endpoint takes an address from that subnet. Cloud Run reaches Postgres at that address over TCP 5432, with TLS.
- No ingress rule allows `0.0.0.0/0` onto SSH, RDP, or Postgres. Cloud Run's public HTTPS endpoint is the only internet entry.
- Private Google Access is on for the subnet, so workloads in the VPC reach Google APIs without a public VM address.

### Cloud SQL shape

- PostgreSQL 16, zonal, the smallest tier that supports a private-IP PSC instance. No high availability, no read replica.
- Automated backups are on, with the default short retention. Point-in-time recovery is off.
- Encryption uses Google-managed keys. No CMEK.
- The application connects with a username and password. IAM database authentication is the right production follow-on, because it removes the long-lived database password. This slice stores the password, because the brief and the health contract require a database secret that the application reads.
- One database, one application user, and a migration that creates a trivial table. `SELECT 1` is a successful query for the health check. The migration exists so the job is real, not because the schema is interesting.

### Secrets and Terraform state

- Secret Manager holds two secrets: the database password and the placeholder API token. The runtime service account has `secretAccessor` on those two secrets and on nothing else.
- Terraform generates both values and writes the secret versions. Meridian did not provide a real token. In a real engagement the provider token would be added out of band so that it never entered Terraform state.
- Remote state is a GCS bucket with uniform bucket-level access, public access prevention, versioning, and IAM limited to the deployer and the operator. The state file will contain the generated secret values, which is why the bucket is locked down.
- The state bucket, the deployer service account, and the Workload Identity Pool are created by a bootstrap root. The application root uses that bucket as its backend. The bucket cannot be created by the same state that depends on it. Nothing is created by clicking in the console.
- No long-lived credential is committed. No `.tfvars` file with secret values is committed.

### Application

- The API is a small Python service. The language is irrelevant to the pattern; Python keeps the health handler obvious. One container, one endpoint that matters (`GET /health`).
- Cloud Run scales to zero, with a low maximum instance count. Cloud SQL is the cost driver, not the API.
- The service reads the password from Secret Manager per health request and opens a short query to Cloud SQL. A failure of either check returns a non-`ok` value for that field.

### CI

- The bonus pipeline is a GitHub Actions workflow that authenticates with Workload Identity Federation and runs `terraform plan` on a pull request. Apply on the protected branch is the production shape; plan on a pull request is the part this time box owes. If the workflow is not finished, the README describes the wiring, including the `id-token: write` permission and the repository condition on the pool.

### Production controls we are not building

Recorded so the review can separate this slice from the production target.

- **Availability.** Production Cloud SQL would be regional (high availability) with point-in-time recovery and a stated maintenance window. This slice is zonal.
- **Encryption keys.** Production would evaluate CMEK for Cloud SQL, Secret Manager, and the state bucket. This slice uses Google-managed keys.
- **VPC Service Controls.** A production perimeter would cover Cloud SQL, Secret Manager, and the state bucket. It is not in this slice. The data is synthetic, and a perimeter would consume the time box without changing the pattern.
- **Audit logs.** Production would enable Data Access audit logs for Cloud SQL and Secret Manager, plus an uptime check on `/health`. This slice keeps the default Admin Activity audit logs.
- **Edge.** Production would put authentication and Cloud Armor in front of the API and remove `allUsers`. This slice leaves `/health` public for the evaluation.
- **Database identity.** Production would move the application to IAM database authentication and drop the long-lived database password. This slice keeps the password in Secret Manager because that is the contract under test.
- **Org policy.** Production would enforce `sql.restrictPublicIp`, `iam.disableServiceAccountKeyCreation`, and skipping the default network. We do not control the organization, so we enforce the same outcomes by what we create.
