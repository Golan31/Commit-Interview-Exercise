Subject: Meridian API proof of concept — decisions before we build

Hello,

We are ready to build the slice you described: one API service on Google Cloud, talking to PostgreSQL, in the shape you would run in production. A few points in the brief would take the design somewhere we would not ship for a payments workload. This is where we will depart from it, and what we will do if we have not heard back before we start.

**Networking.** Cloud SQL with a private IP does not place the database in the application VPC. The instance sits in a Google-managed network. With Private Service Access, that network is peered to one VPC, and the peering is not transitive, so the application needs a route into the VPC that holds it. That constraint is about the client network. It does not put the database in the VPC, and it is not a reason to use the default VPC. Private Service Connect is the pattern we would run in production: the application connects to an endpoint in a VPC we choose, and another network can get its own endpoint later without re-peering.

We will not use the default VPC. It already has subnets in every region, including outside the EU, and its preset firewall rules allow SSH and RDP from the internet. We will create a custom-mode VPC in this project, with a single EU subnet and no default-allow rules, and we will attach Cloud SQL through Private Service Connect with public IP disabled. That stays in this project. It does not need Shared VPC or a separate networking project. The default VPC would also do nothing for developers on laptops, because those laptops are not on it.

**CI credentials.** We will not store a service account JSON key as a GitHub secret. A key does not expire, and from GitHub it gets copied into logs, forks, and the next workflow. We will use Workload Identity Federation: GitHub Actions exchanges its OIDC token for short-lived credentials, bound to this repository, with apply limited to the protected branch. Matching the rest of the estate would copy the current credential pattern. This slice is meant to reflect the target, so that is what we will build. If you want us to reuse the service account you have already created, send its email address and the roles bound to it. Please do not send a key. We will split identity in two: one service account for Terraform, and a runtime service account that can only connect to Cloud SQL and read the two secrets.

**Migrations.** The database will not be reachable from the internet. A public IP, with or without authorized networks, is still an internet endpoint, and so is the Auth Proxy in front of a public IP. The proxy does not create a network path. It can reach a private instance only from somewhere that can already route to it, and a developer laptop cannot. We will leave public IP disabled. Developers will run schema migrations by triggering a job that executes inside GCP, on the private path, under its own identity. If direct access from a laptop is mandatory, the production answer is IAP to a bastion or a VPN, and we will not build that in this slice unless you say so.

**Region.** We will deploy in europe-west1 (Belgium), in the EEA. Tell us if the German customer base means this has to run in Frankfurt (europe-west3) instead. We will not add a US region. Serving US customers later is a decision about whether payment data can leave the EEA, and it is separate work.

**Data in this project.** We are treating this environment as holding no cardholder data and no production payment data, and as outside PCI scope. If that is wrong, tell us before we build. A proof of concept inside PCI scope is a different design.

The API will run on Cloud Run: one stateless service, a public HTTPS URL, and a dedicated runtime service account. Say if this has to follow an existing GKE standard instead. The public endpoint will be unauthenticated, so you can test the slice; authentication and Cloud Armor belong on the production front door. The database password and the third-party API token will be stored in Secret Manager and read by the runtime identity when a request is handled. They will not be in the repository or the image.

We will start on this basis unless you want to change any of the points above.

Regards,
Golan Cohen
Commit Google Cloud
