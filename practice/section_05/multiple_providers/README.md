# Multiple Provider Configurations: Provider Aliases and Passing Providers to Modules

This example shows how to use **several configurations of the same provider**
(here the `aws` provider in three regions) and how to **pass specific provider
configurations to a module**.

The root module `create_sgs` defines three `aws` provider configurations:

| Provider configuration | Region      | Used for                     |
| ---------------------- | ----------- | ---------------------------- |
| `aws` (default)        | `us-east-1` | Not used by any resource here |
| `aws.dev`              | `us-west-1` | The dev security group        |
| `aws.prod`             | `us-west-2` | The prod security group       |

It calls the child module `modules/sg`, which creates two security groups. The
module declares that it needs two provider configurations, `aws.dev` and
`aws.prod`, and the root module maps its own configurations to them with the
`providers` argument. The result is one security group in `us-west-1` and one
in `us-west-2`, created by the same `terraform apply`.

## Project Layout

```
multiple_providers/
├── create_sgs/               # root module (run terraform here)
│   └── main.tf               # 3 provider "aws" blocks + module "sg" with providers = { ... }
└── modules/
    └── sg/                   # child module
        ├── main.tf           # aws_security_group.sg_dev (aws.dev), aws_security_group.sg_prod (aws.prod)
        ├── variables.tf      # dev_sg_name, prod_sg_name
        └── versions.tf       # required_providers with configuration_aliases = [aws.dev, aws.prod]
```

| File                          | Purpose                                                                                     |
| ----------------------------- | ------------------------------------------------------------------------------------------- |
| `create_sgs/main.tf`          | The three `aws` provider configurations and the `module "sg"` call that passes `aws.dev` and `aws.prod`. |
| `create_sgs/.terraform.lock.hcl` | Dependency lock file. Fixes the installed version of `hashicorp/aws` (`6.75.0`).        |
| `create_sgs/terraform.tfstate` | Local state. The `.backup` file holds the previous state with both security groups.        |
| `modules/sg/versions.tf`      | Declares `hashicorp/aws` `>= 6.0` and the provider aliases the module expects (`configuration_aliases`). |
| `modules/sg/main.tf`          | Two `aws_security_group` resources, each pinned to one aliased provider with the `provider` meta-argument. |
| `modules/sg/variables.tf`     | Required inputs `dev_sg_name` and `prod_sg_name`.                                           |

The module directory has no `.terraform/` or lock file. A child module is not
initialized on its own. `create_sgs` runs `terraform init` and keeps its own
`.terraform/` and `.terraform.lock.hcl`.

## Concepts

### Default and aliased provider configurations

- A `provider` block **without** `alias` is the **default** configuration for
  that provider. Resources use it unless they say otherwise.
- A `provider` block **with** `alias` is an additional configuration. It is
  referenced as `<PROVIDER>.<ALIAS>`, for example `aws.dev`.
- A resource selects a non-default configuration with the `provider`
  meta-argument: `provider = aws.dev`. The value is a reference, not a string.

Typical uses are several regions, several AWS accounts (different credentials or
`assume_role`), or several endpoints of the same service.

### Providers and modules

- By default, a child module **inherits only the default** provider
  configurations of its caller (here `aws`, `us-east-1`).
- **Aliased** configurations are never inherited automatically. They must be
  passed with the `providers` argument of the `module` block.
- A module that needs aliased configurations declares them in
  `required_providers` with `configuration_aliases`. Terraform then checks that
  the caller passes them, and the module can use `aws.dev` / `aws.prod`
  without defining any `provider` blocks itself.

## The Configuration

### Root module: `create_sgs/main.tf`

```hcl
provider "aws" {
  region = "us-east-1"
}

provider "aws" {
  region = "us-west-1"
  alias  = "dev"
}

provider "aws" {
  region = "us-west-2"
  alias  = "prod"
}

module "sg" {
  source       = "../modules/sg/"
  dev_sg_name  = "sg_dev"
  prod_sg_name = "sg_prod"
  providers = {
    aws.dev  = aws.dev
    aws.prod = aws.prod
  }
}
```

- Three `provider "aws"` blocks: one default and two with an `alias`.
- `providers` is a map. The **key** is the provider name **inside the module**
  (one of its `configuration_aliases`). The **value** is a provider
  configuration **in the root module**. Here the names happen to be the same,
  but they do not have to be. For example, `aws.dev = aws` would create the
  "dev" security group with the default `us-east-1` configuration.
- When a `providers` map is given, the module receives **only** the
  configurations in the map. The default `aws` is not added implicitly.
- The root module has no `required_providers` block, so `aws` means
  `hashicorp/aws`. The only version constraint (`>= 6.0`) comes from the
  module, and the installed version (`6.75.0`) is fixed by the root module's
  `.terraform.lock.hcl`.

### Child module: `modules/sg/versions.tf`

```hcl
terraform {
  required_providers {
    aws = {
      source                = "hashicorp/aws"
      version               = ">= 6.0"
      configuration_aliases = [aws.dev, aws.prod]
    }
  }
}
```

`version = ">= 6.0"` is a **minimum** version. The module states what it needs
and leaves the exact version to the root module and its lock file, so callers
are not forced to use one specific version.

`configuration_aliases` lists the aliased `aws` configurations that the module
expects from its caller. If the caller does not pass one of them in `providers`,
`terraform validate` / `plan` fails.

### Child module: `modules/sg/main.tf`

```hcl
resource "aws_security_group" "sg_dev" {
  name     = var.dev_sg_name
  provider = aws.dev
}

resource "aws_security_group" "sg_prod" {
  name     = var.prod_sg_name
  provider = aws.prod
}
```

Each resource selects its configuration with the `provider` meta-argument. No
`vpc_id` is set, so each security group is created in the **default VPC of its
region**. With no rules defined, AWS adds its default "allow all outbound" rule
and no inbound rules.

### Child module: `modules/sg/variables.tf`

| Name           | Type     | Description             | Value from `create_sgs` |
| -------------- | -------- | ----------------------- | ----------------------- |
| `dev_sg_name`  | `string` | Name of the dev sg      | `"sg_dev"`              |
| `prod_sg_name` | `string` | Name of the prod sg     | `"sg_prod"`             |

## Prerequisites

- Terraform installed (tested with `1.15.9`)
- AWS credentials that can create, describe and delete security groups in
  `us-west-1` and `us-west-2`
- A default VPC in `us-west-1` and in `us-west-2`

## Step-by-Step Process

### 1. Initialize

```bash
cd multiple_providers/create_sgs
terraform init
```

One provider plugin is installed: the version in the lock file (`6.75.0`),
which satisfies the module's `>= 6.0`. All three configurations use the same
binary, just with different settings. `terraform init -upgrade` would move to
the newest version that matches `>= 6.0`.

```bash
terraform providers
```

```
Providers required by configuration:
.
├── provider[registry.terraform.io/hashicorp/aws]
└── module.sg
    └── provider[registry.terraform.io/hashicorp/aws] >= 6.0.0
```

### 2. Plan

```bash
terraform plan
```

Each security group shows the region of the provider configuration it uses:

```
  # module.sg.aws_security_group.sg_dev will be created
      + name                   = "sg_dev"
      + region                 = "us-west-1"
  # module.sg.aws_security_group.sg_prod will be created
      + name                   = "sg_prod"
      + region                 = "us-west-2"

Plan: 2 to add, 0 to change, 0 to destroy.
```

### 3. Apply and verify

```bash
terraform apply
terraform state list
# module.sg.aws_security_group.sg_dev
# module.sg.aws_security_group.sg_prod
```

The state records which provider configuration manages each resource:

```bash
terraform state show module.sg.aws_security_group.sg_dev | grep -E 'arn|region'
```

| Resource                                | Provider in state                                   | ARN region  |
| --------------------------------------- | --------------------------------------------------- | ----------- |
| `module.sg.aws_security_group.sg_dev`   | `provider["registry.terraform.io/hashicorp/aws"].dev`  | `us-west-1` |
| `module.sg.aws_security_group.sg_prod`  | `provider["registry.terraform.io/hashicorp/aws"].prod` | `us-west-2` |

Check with the AWS CLI:

```bash
aws ec2 describe-security-groups --region us-west-1 --filters Name=group-name,Values=sg_dev
aws ec2 describe-security-groups --region us-west-2 --filters Name=group-name,Values=sg_prod
```

### 4. (Optional) See what happens without `providers`

Remove the `providers` map from the `module "sg"` block and run
`terraform validate`. Aliased configurations are not inherited automatically,
so Terraform reports one error for `aws.dev` and one for `aws.prod`:

```
Error: Missing required provider configuration

  on main.tf line 15:
  15: module "sg" {

The child module requires an additional configuration for provider
hashicorp/aws, with the local name "aws.dev".
...
add an entry for aws.dev in the "providers" meta-argument in the module block
```

Restore the map afterwards.

### 5. Clean up

```bash
terraform destroy
```

Both security groups are deleted, each through its own provider configuration.
Keep the `provider` blocks in the configuration until the destroy has finished.
Terraform needs them to delete the resources.

## Key Takeaways

- A `provider` block without `alias` is the default configuration. Blocks with
  `alias` add more configurations, referenced as `<PROVIDER>.<ALIAS>`.
- Resources choose a configuration with `provider = aws.<ALIAS>`.
- Child modules inherit only default provider configurations. Aliased ones
  must be passed with `providers = { <name in module> = <name in caller> }`.
- A module declares the aliased configurations it needs with
  `configuration_aliases` in `required_providers`, sets only a minimum provider
  version, and does not define its own `provider` blocks.
- One provider plugin serves all configurations. The state records which
  configuration manages each resource.
- Do not remove a provider configuration while resources in the state still
  use it. Destroy or move those resources first.
