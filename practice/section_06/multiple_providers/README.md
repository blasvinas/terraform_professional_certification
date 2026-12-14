# Multiple Provider Configurations: Provider Aliases

This example shows how to define **several configurations of the same provider**
in one root module with the `alias` argument. Each resource chooses one of them
with the `provider` meta-argument.

The configuration defines three `aws` provider configurations. With one
`terraform apply`, it creates two security groups in two different regions:

| Provider configuration | Region      | Used by                      |
| ---------------------- | ----------- | ---------------------------- |
| `aws` (default)        | `us-east-1` | No resource in this example  |
| `aws.east`             | `us-east-2` | `aws_security_group.sg_east` |
| `aws.west`             | `us-west-1` | `aws_security_group.sg_west` |

Everything here is in the root module. To pass aliased configurations into a
child module, see
[`section_05/multiple_providers`](../../section_05/multiple_providers/README.md).

## Project Layout

```
multiple_providers/
├── main.tf                    # 3 provider "aws" blocks (default, east, west) + 2 security groups
├── versions.tf                # required_providers: hashicorp/aws >= 6.0
├── .terraform.lock.hcl        # dependency lock file (hashicorp/aws 6.75.0)
├── terraform.tfstate          # local state (empty after destroy)
└── terraform.tfstate.backup   # previous state, with sg_east and sg_west
```

| File                       | Purpose                                                                                      |
| -------------------------- | -------------------------------------------------------------------------------------------- |
| `versions.tf`              | Declares the `hashicorp/aws` provider with a minimum version of `6.0`.                       |
| `main.tf`                  | The default and two aliased `aws` provider configurations, and one security group per alias. |
| `.terraform.lock.hcl`      | Created by `terraform init`. Fixes the installed version of `hashicorp/aws` (`6.75.0`).      |
| `terraform.tfstate`        | Local state. Empty because both security groups have been destroyed.                         |
| `terraform.tfstate.backup` | Previous state. `sg_east` in `us-east-2` (provider `aws.east`) and `sg_west` in `us-west-1` (provider `aws.west`). |

## Concepts

### Default and aliased provider configurations

- A `provider` block **without** `alias` is the **default** configuration.
  Resources use it unless they say otherwise. There can be only one per
  provider.
- A `provider` block **with** `alias` is an extra configuration. It is
  referenced as `<PROVIDER>.<ALIAS>`, for example `aws.east`. Each alias must be
  unique for that provider.
- A resource or data source uses an aliased configuration with the
  `provider` meta-argument: `provider = aws.east`. The value is a reference,
  not a string (no quotes).
- All configurations use the **same provider plugin**. `terraform init`
  downloads it once, and each configuration runs with its own settings.

Typical uses are several regions (this example), several accounts, or several
endpoints of the same service.

### What happens if you leave out the default configuration

If you remove the default `provider "aws"` block, Terraform creates an **empty**
default configuration. That configuration takes its settings from the
environment, for example `AWS_REGION`. This does no harm while every resource
sets `provider = aws.<ALIAS>`. But a resource that has no `provider` argument
would silently use that empty configuration. Keeping an explicit default block,
as `main.tf` does, makes it clear which region such resources use.

## The Configuration

### `versions.tf`

```hcl
terraform {
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.0"
    }
  }
}
```

### `main.tf`

```hcl
provider "aws" {
  region = "us-east-1"
}

provider "aws" {
  alias  = "east"
  region = "us-east-2"
}

provider "aws" {
  alias  = "west"
  region = "us-west-1"
}

resource "aws_security_group" "sg_east" {
  name     = "sg_east"
  provider = aws.east
}

resource "aws_security_group" "sg_west" {
  name     = "sg_west"
  provider = aws.west
}
```

- The three blocks differ only in `alias` and `region`. They all use the same
  credentials.
- `sg_east` is created with `aws.east` in `us-east-2`, and `sg_west` with
  `aws.west` in `us-west-1`.
- Neither security group sets `vpc_id`, so each is created in the **default VPC
  of its region**. With no rules defined, AWS adds its default "allow all
  outbound" rule and no inbound rules.

## Prerequisites

- Terraform installed (tested with `1.15.9`)
- AWS credentials that can create, describe and delete security groups in
  `us-east-2` and `us-west-1`
- A default VPC in `us-east-2` and in `us-west-1`

## Step-by-Step Process

### 1. Initialize

```bash
cd section_06/multiple_providers
terraform init
```

One plugin is installed (`hashicorp/aws` `6.75.0`, from the lock file) and used
by all three configurations:

```bash
terraform providers
```

```
Providers required by configuration:
.
└── provider[registry.terraform.io/hashicorp/aws] >= 6.0.0
```

### 2. Plan

```bash
terraform plan
```

Each security group shows the region of the configuration it uses:

```
  # aws_security_group.sg_east will be created
      + name                   = "sg_east"
      + region                 = "us-east-2"
  # aws_security_group.sg_west will be created
      + name                   = "sg_west"
      + region                 = "us-west-1"

Plan: 2 to add, 0 to change, 0 to destroy.
```

### 3. Apply and verify

```bash
terraform apply
terraform state list
# aws_security_group.sg_east
# aws_security_group.sg_west
```

The state records which provider configuration manages each resource:

| Resource                     | Provider in state                                      | Region      |
| ---------------------------- | ------------------------------------------------------ | ----------- |
| `aws_security_group.sg_east` | `provider["registry.terraform.io/hashicorp/aws"].east` | `us-east-2` |
| `aws_security_group.sg_west` | `provider["registry.terraform.io/hashicorp/aws"].west` | `us-west-1` |

Check with the AWS CLI:

```bash
aws ec2 describe-security-groups --region us-east-2 --filters Name=group-name,Values=sg_east
aws ec2 describe-security-groups --region us-west-1 --filters Name=group-name,Values=sg_west
```

### 4. Clean up

```bash
terraform destroy
```

Both security groups are deleted, each through its own configuration. Keep the
`provider` blocks in `main.tf` until the destroy has finished. Terraform needs
them to delete the resources. If you remove a block while resources in the state
still use it, `plan` fails with `Provider configuration not present`.

## Key Takeaways

- One provider can have several configurations: one default (no `alias`) and
  any number with `alias`, referenced as `<PROVIDER>.<ALIAS>`.
- A resource selects a configuration with `provider = aws.<ALIAS>`. Without it,
  the default configuration is used.
- One provider plugin serves all configurations. The state records which
  configuration manages each resource.
- Do not remove a provider configuration while resources in the state still use
  it. Destroy or move those resources first.
- To use aliased configurations inside a child module, pass them with the
  `providers` argument of the `module` block (see
  [`section_05/multiple_providers`](../../section_05/multiple_providers/README.md)).
