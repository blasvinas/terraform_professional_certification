# Provider Configuration: `default_tags`

This example shows how to apply a common set of tags to **every taggable
resource** created by the `aws` provider, using a `default_tags` block in the
provider configuration. It also shows how a tag set on a resource **overrides**
a default tag with the same key.

The configuration creates two security groups in `us-east-1`:

| Resource                  | `tags` on the resource | Resulting tags (`tags_all`)     |
| ------------------------- | ---------------------- | ------------------------------- |
| `aws_security_group.sg01` | none                   | `Env = "Dev"`, `Team = "Linux"`  |
| `aws_security_group.sg02` | `Env = "Prod"`         | `Env = "Prod"`, `Team = "Linux"` |

## Project Layout

```
default_tags/
├── main.tf                    # provider "aws" with default_tags + 2 security groups
├── versions.tf                # required_providers: hashicorp/aws >= 6.0
├── .terraform.lock.hcl        # dependency lock file (hashicorp/aws 6.75.0)
├── terraform.tfstate          # local state (empty after destroy)
└── terraform.tfstate.backup   # previous state, with sg01 and sg02 and their tags
```

| File                       | Purpose                                                                                  |
| -------------------------- | ---------------------------------------------------------------------------------------- |
| `versions.tf`              | Declares the `hashicorp/aws` provider with a minimum version of `6.0`.                   |
| `main.tf`                  | Configures the provider with `default_tags` and creates two security groups.             |
| `.terraform.lock.hcl`      | Created by `terraform init`. Fixes the installed version of `hashicorp/aws` (`6.75.0`).  |
| `terraform.tfstate`        | Local state. Empty because both security groups have been destroyed.                     |
| `terraform.tfstate.backup` | Previous state. Shows `tags` and `tags_all` for both security groups (see below).        |

## Concepts

### `default_tags`

`default_tags` is a block inside `provider "aws"`. Its `tags` map is added to
every resource that the provider configuration creates and that supports tags.
You no longer need to repeat common tags (team, environment, cost center, owner)
in every resource.

```hcl
provider "aws" {
  default_tags {
    tags = {
      Team = "Linux"
    }
  }
}
```

### `tags` and `tags_all`

Each taggable AWS resource has two tag attributes:

| Attribute  | Set by                             | Content                                                  |
| ---------- | ---------------------------------- | -------------------------------------------------------- |
| `tags`     | You, in the resource block         | Only the tags written on the resource                    |
| `tags_all` | The provider (computed, read-only) | Provider `default_tags` merged with the resource `tags`. These are the tags applied in AWS |

### Merge and override rules

- The provider merges `default_tags` and the resource `tags` into `tags_all`.
- If the same key is in both, the **resource tag wins**. In this example,
  `sg02` sets `Env = "Prod"`, which replaces the default `Env = "Dev"`.
- Default tags with other keys (`Team = "Linux"`) are still added.
- Tag keys are case-sensitive. `env` and `Env` are two different tags.

### Scope and limits

- `default_tags` applies only to resources managed by **that provider
  configuration**. An aliased configuration (`provider "aws" { alias = ... }`)
  has its own `default_tags`. See [`multiple_providers`](../multiple_providers/README.md).
- It applies only to resources that have a `tags` argument. For example,
  `aws_autoscaling_group` uses `tag` blocks and is **not** covered.
- Default tags are not passed to resources that AWS creates for you outside
  Terraform, such as EBS volumes attached to an EC2 instance (use
  `volume_tags` or the volume's `tags`).
- Data sources do not get default tags, but `data "aws_default_tags"` can read
  the provider's default tags.
- Changing `default_tags` updates the tags of every affected resource in place
  on the next `apply`. It does not replace the resources.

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
  default_tags {
    tags = {
      Team = "Linux"
      Env  = "Dev"
    }
  }
}

resource "aws_security_group" "sg01" {
  name = "sg01"
}

resource "aws_security_group" "sg02" {
  name = "sg02"

  tags = {
    Env = "Prod"
  }
}
```

- The provider adds `Team = "Linux"` and `Env = "Dev"` to every taggable
  resource.
- `sg01` has no `tags`, so it gets only the default tags.
- `sg02` sets `Env = "Prod"`, which overrides the default `Env`. It still gets
  `Team = "Linux"`.
- Neither security group sets `vpc_id`, so both are created in the default VPC
  of `us-east-1`.

## Prerequisites

- Terraform installed (tested with `1.15.9`)
- AWS credentials that can create, describe, tag and delete security groups
  in `us-east-1`
- A default VPC in `us-east-1`

## Step-by-Step Process

### 1. Initialize

```bash
cd section_06/default_tags
terraform init
```

Installs `hashicorp/aws` `6.75.0`, as recorded in `.terraform.lock.hcl`.

### 2. Plan

```bash
terraform plan
```

`tags` shows only what is written on the resource. `tags_all` shows the merged
result:

```
  # aws_security_group.sg01 will be created
  + resource "aws_security_group" "sg01" {
      + name                   = "sg01"
      + region                 = "us-east-1"
      + tags_all               = {
          + "Env"  = "Dev"
          + "Team" = "Linux"
        }
    }

  # aws_security_group.sg02 will be created
  + resource "aws_security_group" "sg02" {
      + name                   = "sg02"
      + region                 = "us-east-1"
      + tags                   = {
          + "Env" = "Prod"
        }
      + tags_all               = {
          + "Env"  = "Prod"
          + "Team" = "Linux"
        }
    }

Plan: 2 to add, 0 to change, 0 to destroy.
```

### 3. Apply and verify

```bash
terraform apply
terraform state show aws_security_group.sg02
```

The state contains these values (also in `terraform.tfstate.backup`):

| Resource | `tags`               | `tags_all`                          |
| -------- | -------------------- | ----------------------------------- |
| `sg01`   | `null`               | `{ Env = "Dev",  Team = "Linux" }`  |
| `sg02`   | `{ Env = "Prod" }`   | `{ Env = "Prod", Team = "Linux" }`  |

Check the tags in AWS:

```bash
aws ec2 describe-security-groups --region us-east-1 \
  --filters Name=group-name,Values=sg01,sg02 \
  --query 'SecurityGroups[].{Name:GroupName,Tags:Tags}' --output json
```

Find every resource with a default tag:

```bash
aws ec2 describe-security-groups --region us-east-1 \
  --filters Name=tag:Team,Values=Linux \
  --query 'SecurityGroups[].GroupName' --output text
```

### 4. (Optional) Change a default tag

Change `Team = "Linux"` to `Team = "Platform"` in `default_tags` and run
`terraform plan`. Both security groups are **updated in place** (`~`), and only
`tags_all` changes. Restore the value or apply the change.

### 5. Clean up

```bash
terraform destroy
```

## Key Takeaways

- `default_tags { tags = { ... } }` in the `aws` provider block tags every
  taggable resource created by that provider configuration.
- `tags` holds the resource's own tags. `tags_all` (computed) holds the merged
  set that AWS gets.
- On a key conflict, the resource tag overrides the default tag. Other default
  tags are still added.
- Each provider configuration, including aliased ones, has its own
  `default_tags`.
- Changing default tags updates resources in place. It does not replace them.
