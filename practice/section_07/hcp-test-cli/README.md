# HCP Terraform: CLI-Driven Workflow

This example shows how to connect a local Terraform configuration to
**HCP Terraform** (formerly Terraform Cloud) with the `cloud` block and run it
with the **CLI-driven workflow**. You type `terraform plan` / `apply` on your
machine, but the run executes **remotely** in an HCP Terraform workspace, and
the state is stored there.

```
your machine                                HCP Terraform (app.terraform.io)
────────────                                ─────────────────────────────────
main.tf                                     organization: blas-org
terraform login   ── API token ──────────►    project: test-project
terraform plan    ── uploads config ─────►      workspace: test-cli (remote execution)
                  ◄─ streams run output ───       variable set "aws" (AWS_* env vars)
terraform apply                                   state (terraform.tfstate)
                                                  │
                                                  ▼
                                               AWS us-east-1: aws_security_group.sg (sg01)
```

The configuration creates one security group, `sg01`. The AWS credentials and
region are **not** on your machine or in the code. They come from a variable set
in HCP Terraform.

## Project Layout

```
hcp-test-cli/
├── main.tf                     # terraform { cloud { ... } } + aws_security_group.sg
└── .terraform/                 # created by terraform init
    ├── environment             # current workspace name: test-cli
    └── terraform.tfstate       # backend settings (type "cloud"), not the infrastructure state
```

| File                           | Purpose                                                                         |
| ------------------------------ | ------------------------------------------------------------------------------- |
| `main.tf`                      | Connects to the `test-cli` workspace in the `blas-org` organization and creates a security group. |
| `.terraform/environment`       | The selected workspace (`test-cli`).                                            |
| `.terraform/terraform.tfstate` | Records the `cloud` settings used at `terraform init`. It holds **no** resources. |

There is no local `terraform.tfstate`. The resource state lives in the HCP
Terraform workspace. There is also no `.terraform.lock.hcl` and no
`.terraform/providers/` yet. Run `terraform init` again (see below) to install
the `aws` provider and create the lock file.

The settings outside the project:

| Location                                  | Content                                                          |
| ----------------------------------------- | ---------------------------------------------------------------- |
| `~/.terraform.d/credentials.tfrc.json`    | API token for `app.terraform.io`, written by `terraform login` (mode `600`) |
| HCP Terraform workspace `test-cli`        | Execution mode `remote`, Terraform `1.17.3`, auto-apply off      |
| HCP Terraform variable set `aws` (global) | `AWS_ACCESS_KEY_ID` (sensitive), `AWS_SECRET_ACCESS_KEY` (sensitive), `AWS_REGION = us-east-1` |

## Concepts

### HCP Terraform objects

| Object           | Here           | Description                                                        |
| ---------------- | -------------- | ------------------------------------------------------------------ |
| **Organization** | `blas-org`     | Top-level container: users, teams, billing, settings               |
| **Project**      | `test-project` | Groups workspaces and controls access to them                      |
| **Workspace**    | `test-cli`     | One configuration's state, variables, run history and settings     |
| **Variable set** | `aws`          | Variables shared by several (or, if global, all) workspaces        |

### Workflows

A workspace is created with one of three workflows:

| Workflow           | Runs are started by                              |
| ------------------ | ------------------------------------------------ |
| Version control    | Commits and pull requests in a connected Git repo |
| **CLI-driven**     | `terraform plan` / `apply` on your machine (this example) |
| API-driven         | Your own tooling calling the HCP Terraform API   |

### Execution modes

| Mode         | Where plan/apply runs        | State stored in | Variables used from             |
| ------------ | ---------------------------- | --------------- | ------------------------------- |
| **Remote**   | HCP Terraform workers (this example) | HCP Terraform | The workspace and variable sets |
| Local        | Your machine                 | HCP Terraform   | Your machine (env vars, `*.tfvars`) |
| Agent        | Your own HCP Terraform agents | HCP Terraform  | The workspace and variable sets |

With **remote** execution:

- `terraform plan` uploads the configuration directory and streams the output
  of a run that executes in HCP Terraform.
- AWS credentials must be available **in HCP Terraform** (workspace variables,
  a variable set, or dynamic provider credentials). Your local `~/.aws` files and
  `AWS_*` environment variables are **not** used.
- The Terraform version is the **workspace** setting (`1.17.3`), not the local
  binary (`1.15.9`).
- Runs are recorded in the workspace UI with the message "Triggered via CLI".

### The `cloud` block

```hcl
terraform {
  cloud {
    organization = "blas-org"
    workspaces {
      name = "test-cli"
    }
  }
}
```

- `organization` is the HCP Terraform organization.
- `workspaces { name = "..." }` maps this directory to **one** workspace.
  Instead, `workspaces { tags = ["app"] }` maps it to every workspace with that
  tag (select one with `terraform workspace select`).
- `hostname` (optional) defaults to `app.terraform.io`. Set it for HCP Terraform
  Europe or for Terraform Enterprise.
- The `cloud` block is the replacement for `backend "remote"`. A configuration
  can have a `cloud` block or a `backend` block, but not both.
- Everything can also come from environment variables: `TF_CLOUD_ORGANIZATION`,
  `TF_WORKSPACE`, `TF_CLOUD_HOSTNAME`, `TF_CLOUD_PROJECT`.

## The Configuration

### `main.tf`

```hcl
terraform {
  cloud {

    organization = "blas-org"

    workspaces {
      name = "test-cli"
    }
  }
}

resource "aws_security_group" "sg" {
  name = "sg01"
}
```

- There is no `required_providers` block, so Terraform installs the latest
  `hashicorp/aws`. Add a `required_providers` block with a version constraint to
  pin it.
- There is no `provider "aws"` block. The provider gets its credentials and
  region from the `AWS_ACCESS_KEY_ID`, `AWS_SECRET_ACCESS_KEY` and `AWS_REGION`
  environment variables that HCP Terraform sets in the run.
- `sg01` is created in the default VPC of `us-east-1`.

## Setting Up HCP Terraform

Do this once in the HCP Terraform UI (<https://app.terraform.io>).

### 1. Organization and project

1. Sign up or sign in.
2. Create an organization (here `blas-org`). The name must be unique in HCP
   Terraform.
3. **Projects** → **New project** → `test-project` (optional, the `Default
   Project` also works).

### 2. Workspace (CLI-driven)

1. **Workspaces** → **New** → **Workspace**.
2. Choose **CLI-Driven Workflow**.
3. Name: `test-cli`. Project: `test-project`. **Create**.
4. In **Settings** → **General**, check that **Execution Mode** is **Remote**,
   and choose the **Terraform Version**. Leave **Auto-apply** off to confirm every
   apply.

### 3. AWS credentials as a variable set

1. **Organization settings** → **Variable sets** → **Create variable set**.
2. Name: `aws`. Scope: **Apply globally** (or apply it only to `test-cli`).
3. Add three **Environment variables**:

| Key                     | Value                 | Sensitive |
| ----------------------- | --------------------- | --------- |
| `AWS_ACCESS_KEY_ID`     | access key ID         | Yes       |
| `AWS_SECRET_ACCESS_KEY` | secret access key     | Yes       |
| `AWS_REGION`            | `us-east-1`           | No        |

Sensitive values can be written and used, but never read back from the UI or API.

> Variables have two categories. **Environment variables** are set in the shell of
> the run, which is how providers read credentials. **Terraform variables** set
> values for `variable` blocks, like a `*.tfvars` file. Workspace variables
> override variable set variables with the same key.
>
> Instead of long-lived keys, HCP Terraform can use **dynamic provider
> credentials**. The run gets short-lived credentials by assuming an IAM role
> through OIDC.

### 4. Log in from the CLI

```bash
terraform login
```

Terraform opens `https://app.terraform.io/app/settings/tokens` to create an API
token. Paste the token at the prompt. It is saved in
`~/.terraform.d/credentials.tfrc.json`:

```json
{
  "credentials": {
    "app.terraform.io": {
      "token": "xxxxxxxxxxxxxx.atlasv1.xxxxxxxxxxxxxxxxxxxx"
    }
  }
}
```

Instead of a file, CI systems usually set the environment variable
`TF_TOKEN_app_terraform_io`. `terraform logout` removes the saved token.

## Prerequisites

- Terraform installed (tested with `1.15.9` locally, `1.17.3` in the workspace)
- An HCP Terraform account with the organization, workspace and variable set
  described above
- `terraform login` done for `app.terraform.io`
- AWS credentials (in the variable set) that can create, describe and delete
  security groups in `us-east-1`, and a default VPC there

## Step-by-Step Process

### 1. Initialize

```bash
cd section_07/hcp-test-cli
terraform init
```

Terraform connects to HCP Terraform, checks the organization and workspace, and
installs the `aws` provider locally:

```
Initializing HCP Terraform...
...
HCP Terraform has been successfully initialized!
```

`.terraform/environment` contains `test-cli`. You can check it with:

```bash
terraform workspace show
# test-cli
```

### 2. Plan (runs remotely)

```bash
terraform plan
```

```
Running plan in HCP Terraform. Output will stream here. Pressing Ctrl-C
will stop streaming the logs, but will not stop the plan running remotely.

Preparing the remote plan...

To view this run in a browser, visit:
https://app.terraform.io/app/blas-org/test-cli/runs/run-xxxxxxxxxxxxxxxx

Waiting for the plan to start...

Terraform v1.17.3
...
  # aws_security_group.sg will be created
...
Plan: 1 to add, 0 to change, 0 to destroy.
```

The plan is a **speculative plan**. It appears in the workspace's run list but
cannot be applied.

### 3. Apply

```bash
terraform apply
```

A new run is queued in the workspace. The plan output streams to your terminal,
and Terraform asks for confirmation (auto-apply is off). Type `yes` in the
terminal or click **Confirm & apply** in the UI.

```
Plan: 1 to add, 0 to change, 0 to destroy.
...
Apply complete! Resources: 1 added, 0 changed, 0 destroyed.
```

### 4. Verify

The state is in HCP Terraform, but state commands work from the CLI:

```bash
terraform state list
# aws_security_group.sg
```

In the UI, the workspace shows the run ("Triggered via CLI"), its plan and apply
logs, **States** (each state version), and **Resources** (1).

### 5. Clean up

```bash
terraform destroy
```

This runs a destroy run in the workspace. Type `yes` to confirm.

The run history of `test-cli` shows this whole lifecycle:

| Run                 | Type    | Plan                       | Status    |
| ------------------- | ------- | -------------------------- | --------- |
| Triggered via CLI   | apply   | 1 to add                   | `applied` |
| Triggered via CLI   | destroy | 1 to destroy               | `applied` |

The workspace resource count is now `0`. To remove the workspace too:
**Settings** → **Destruction and Deletion** → **Delete from HCP Terraform**.

## Key Takeaways

- The `cloud` block (`organization` + `workspaces`) connects a configuration to
  HCP Terraform. It replaces `backend "remote"`.
- `terraform login` saves an API token in `~/.terraform.d/credentials.tfrc.json`.
  In CI, use `TF_TOKEN_app_terraform_io`.
- In the CLI-driven workflow with **remote** execution, the CLI uploads the
  configuration and streams the output. The run, the variables, the Terraform
  version and the state are all in HCP Terraform.
- Provider credentials must be set in HCP Terraform as **environment variables**
  (workspace variables or variable sets) or with dynamic credentials. Local
  `~/.aws` files are not used.
- `terraform plan` creates a speculative plan. `terraform apply` creates a run
  that needs confirmation unless auto-apply is on.
