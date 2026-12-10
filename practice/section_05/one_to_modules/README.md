# Refactoring Root Module Resources into Modules with `moved`

This example shows how to move resources that were created directly in the
root module into **separate child modules**, without destroying and recreating
them.

Two resources were first created in the root module:

- an IAM user `user01` (`aws_iam_user.user`)
- a security group `sg01` (`aws_security_group.sg`)

The configuration was then split into two local modules, `modules/user` and
`modules/sg`. Two
[`moved` blocks](https://developer.hashicorp.com/terraform/language/modules/develop/refactoring)
tell Terraform that the existing objects now live at the module addresses.

It is the multi-resource, multi-module version of
[`refactor_s3_to_module`](../refactor_s3_to_module/README.md). Here the modules
are kept **inside the project** (`./modules/...`).

## The Problem

Terraform tracks every resource by its **address** in the state. Moving a
resource into a module adds a `module.<NAME>.` prefix:

| Before                  | After                               |
| ----------------------- | ----------------------------------- |
| `aws_iam_user.user`     | `module.user.aws_iam_user.user`     |
| `aws_security_group.sg` | `module.sg.aws_security_group.sg`   |

Without the `moved` blocks, Terraform sees two resources removed and two new
ones added:

```
  # aws_iam_user.user will be destroyed
  # aws_security_group.sg will be destroyed
  # module.sg.aws_security_group.sg will be created
  # module.user.aws_iam_user.user will be created

Plan: 2 to add, 0 to change, 2 to destroy.
```

Recreating them is not harmless:

- The IAM user would be deleted and created again. Everything attached to it
  outside this configuration (access keys, console password, group
  memberships, policies) would be lost. Deleting fails if such items exist.
- The security group would get a new ID. Instances or other resources that use
  the group would have to be changed, and AWS does not delete a group that is
  still in use.

The `moved` blocks tell Terraform that the old and new addresses are the same
objects, so only the state is updated.

## Project Layout

```
one_to_modules/
├── versions.tf               # required_providers: aws >= 6.0
├── main.tf                   # provider, original resources (commented out), module calls, moved blocks
└── modules/
    ├── user/
    │   ├── main.tf           # aws_iam_user.user
    │   ├── variables.tf      # user_name
    │   └── versions.tf       # required_providers: aws >= 6.0
    └── sg/
        ├── main.tf           # aws_security_group.sg
        ├── variables.tf      # sg_name
        └── versions.tf       # required_providers: aws >= 6.0
```

| File                       | Purpose                                                                                   |
| -------------------------- | ----------------------------------------------------------------------------------------- |
| `versions.tf`              | Requires `hashicorp/aws` `>= 6.0`. The lock file fixes the installed version (`6.75.0`).  |
| `main.tf`                  | The `aws` provider (`us-east-1`), the original resources (commented out), the `module "user"` and `module "sg"` calls, and the two `moved` blocks. |
| `modules/user/main.tf`     | `resource "aws_iam_user" "user"` with `name = var.user_name`.                             |
| `modules/user/variables.tf`| Required input `user_name` (`string`).                                                    |
| `modules/user/versions.tf` | Requires `hashicorp/aws` `>= 6.0`.                                                        |
| `modules/sg/main.tf`       | `resource "aws_security_group" "sg"` with `name = var.sg_name`.                           |
| `modules/sg/variables.tf`  | Required input `sg_name` (`string`).                                                      |
| `modules/sg/versions.tf`   | Requires `hashicorp/aws` `>= 6.0`.                                                        |
| `terraform.tfstate`        | Local state.                                                                              |
| `terraform.tfstate.backup` | Previous state. It shows the resources at `module.user.aws_iam_user.user` and `module.sg.aws_security_group.sg` after the move. |
| `.terraform/`              | Created by `terraform init`: the provider plugin and `modules/modules.json` (both local modules). |
| `.terraform.lock.hcl`      | Dependency lock file.                                                                     |

## The Configuration

### Step A: the original configuration (resources in the root module)

```hcl
provider "aws" {
  region = "us-east-1"
}

resource "aws_iam_user" "user" {
  name = "user01"
}

resource "aws_security_group" "sg" {
  name = "sg01"
}
```

### Step B: the refactored configuration (current `main.tf`)

```hcl
provider "aws" {
  region = "us-east-1"
}

module "user" {
  source    = "./modules/user/"
  user_name = "user01"
}

module "sg" {
  source  = "./modules/sg/"
  sg_name = "sg01"
}

moved {
  from = aws_iam_user.user
  to   = module.user.aws_iam_user.user
}

moved {
  from = aws_security_group.sg
  to   = module.sg.aws_security_group.sg
}
```

- The original resource blocks are removed (here commented out).
- Each module creates one of the resources. The values passed as inputs
  (`user_name = "user01"`, `sg_name = "sg01"`) are the **same** as the
  hard-coded values in Step A, so the resources do not change after the move.
  A different name would force a replacement for both resource types.
- `source = "./modules/user/"` is a local path inside the project. Local paths
  must start with `./` or `../`.
- One `moved` block per resource, from the root address to the module address:

| `from`                  | `to`                              |
| ----------------------- | --------------------------------- |
| `aws_iam_user.user`     | `module.user.aws_iam_user.user`   |
| `aws_security_group.sg` | `module.sg.aws_security_group.sg` |

The `to` address is `module.<MODULE NAME>.<TYPE>.<NAME inside the module>`.
The resource names inside the modules (`user`, `sg`) happen to match the old
names, but they do not have to.

### The modules

`modules/user`:

```hcl
# main.tf
resource "aws_iam_user" "user" {
  name = var.user_name
}

# variables.tf
variable "user_name" {
  type        = string
  description = "Name of the user"
}
```

`modules/sg`:

```hcl
# main.tf
resource "aws_security_group" "sg" {
  name = var.sg_name
}

# variables.tf
variable "sg_name" {
  type        = string
  description = "Name of the sg"
}
```

Both modules also have the same `versions.tf`:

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

The modules have no `provider` blocks. They inherit the default `aws` provider
(`us-east-1`) from the root module. Each module declares the provider it needs
with a **minimum** version. Terraform combines these constraints with the root
module's `>= 6.0`, and the lock file fixes the installed version (`6.75.0`):

```
$ terraform providers
Providers required by configuration:
.
├── provider[registry.terraform.io/hashicorp/aws] >= 6.0.0
├── module.sg
│   └── provider[registry.terraform.io/hashicorp/aws] >= 6.0.0
└── module.user
    └── provider[registry.terraform.io/hashicorp/aws] >= 6.0.0
```

The security group has no `vpc_id`, so it is created in the default VPC of
`us-east-1`. IAM users are global, so the region does not matter for them.

## Prerequisites

- Terraform `1.1` or newer (`moved` blocks were added in 1.1). Tested with
  `1.15.9`.
- AWS credentials that can create, read and delete IAM users and security
  groups
- A default VPC in `us-east-1`
- The IAM user name `user01` must not exist yet in the account (Step A creates
  it), and the security group name `sg01` must not exist in the default VPC

## Step-by-Step Process

### 1. Create the resources in the root module

Use the Step A configuration in `main.tf` (resource blocks active, no `module`
and no `moved` blocks), then:

```bash
terraform init
terraform apply
terraform state list
# aws_iam_user.user
# aws_security_group.sg
```

### 2. Refactor to modules

Create `modules/user` and `modules/sg` (`main.tf`, `variables.tf` and
`versions.tf` in each), and change `main.tf` to the Step B
configuration: comment out the resources, add the two `module` blocks and the
two `moved` blocks. New modules were added, so run `init` again:

```bash
terraform init
```

Without this, `plan` stops with `Module not installed`.

### 3. Plan: the resources are moved, not replaced

```bash
terraform plan
```

```
  # aws_security_group.sg has moved to module.sg.aws_security_group.sg
    resource "aws_security_group" "sg" {
        id                     = "sg-0c858779e19f09a28"
        name                   = "sg01"
        tags                   = {}
        # (10 unchanged attributes hidden)
    }

  # aws_iam_user.user has moved to module.user.aws_iam_user.user
    resource "aws_iam_user" "user" {
        id                   = "user01"
        name                 = "user01"
        tags                 = {}
        # (6 unchanged attributes hidden)
    }

Plan: 0 to add, 0 to change, 0 to destroy.
```

The IDs stay the same, and `0 to add, 0 to destroy` confirms that nothing is
replaced. Compare with the plan without the `moved` blocks in
[The Problem](#the-problem): `2 to add, 0 to change, 2 to destroy`.

### 4. Apply the move

```bash
terraform apply
```

Only the state is updated. No AWS resource is changed.

### 5. Check the result

```bash
terraform state list
# module.sg.aws_security_group.sg
# module.user.aws_iam_user.user

terraform plan
# No changes. Your infrastructure matches the configuration.
```

### 6. Clean up

```bash
terraform destroy
```

Both resources are deleted.

## Keeping or Removing the `moved` Blocks

After the move has been applied, the `moved` blocks have nothing left to do in
this working directory. They can stay as a record of the change, or be removed.
Keep them while other states (environments, workspaces, team members) may still
contain the old addresses.

The CLI alternative, without a plan or a record in the code, is:

```bash
terraform state mv aws_iam_user.user module.user.aws_iam_user.user
terraform state mv aws_security_group.sg module.sg.aws_security_group.sg
```

## Key Takeaways

- Moving a resource from the root module into a child module changes its
  address from `<TYPE>.<NAME>` to `module.<MODULE>.<TYPE>.<NAME>`. Without
  help, Terraform plans to destroy and recreate it.
- Add one `moved` block per resource. Several resources can move into several
  modules in the same plan.
- Pass the same values to the modules as the resources had before, or the plan
  shows updates or replacements after the move.
- Run `terraform init` after adding the `module` blocks.
- Modules inherit the provider configuration from the root module and declare
  only a minimum provider version in `required_providers`.
- Check the plan for `has moved to` and `0 to add, 0 to destroy` before
  applying. The resource IDs stay the same.
