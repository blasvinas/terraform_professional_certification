# Using a Local Module: `using_ec2_module`

This project is a **root module** that calls the local child module
[`../modules/ec2`](../modules/ec2/README.md) to create one EC2 instance. It
shows how to:

- call a module with a `module` block and a local `source` path
- pass values to the module's input variables
- read a module output (`module.server.public_ip`) and publish it as an output
  of the root module
- configure the provider in the root module, so the child module inherits it

## Project Layout

```
section_05/
├── modules/
│   └── ec2/                  # child module (reusable code)
│       ├── main.tf           # aws_instance.server
│       ├── variables.tf      # ami, instance_type, instance_name
│       ├── outputs.tf        # public_ip
│       └── versions.tf       # required_providers: aws >= 6.0
└── using_ec2_module/         # root module (this project, run terraform here)
    ├── main.tf               # provider "aws" (us-east-1) and module "server"
    └── outputs.tf            # output public_ip
```

## Files

| File                  | Purpose                                                                                    |
| --------------------- | ------------------------------------------------------------------------------------------ |
| `main.tf`             | The `provider "aws"` block (region `us-east-1`) and the `module "server"` block that calls `../modules/ec2`. |
| `outputs.tf`          | Re-exports the module output `public_ip`.                                                  |
| `.terraform.lock.hcl` | Dependency lock file. Records the selected `aws` provider version for the root and child modules. |
| `.terraform/`         | Created by `terraform init`. Holds the provider plugin and `modules/modules.json`, the list of installed modules. |
| `terraform.tfstate`   | Local state (no backend is configured). Module resources are stored under `module.server`. |

## The Configuration

### `main.tf`: configuring the provider and calling the module

```hcl
provider "aws" {
  region = "us-east-1"
}

module "server" {
  source        = "../modules/ec2"
  ami           = "ami-03131b864b200af53"
  instance_type = "t3.micro"
  instance_name = "server01"
}
```

| Argument        | Meaning                                                                                      |
| --------------- | -------------------------------------------------------------------------------------------- |
| `"server"`      | Local name of this module instance. Used in references (`module.server...`) and state addresses. |
| `source`        | Where the module code is. A relative local path must start with `./` or `../` and is resolved from this directory. |
| `ami`           | Module input: the AMI ID. AMI IDs are specific to a region; this one must exist in `us-east-1`. |
| `instance_type` | Module input: `t3.micro`.                                                                    |
| `instance_name` | Module input: the value of the instance `Name` tag, `server01`.                              |

#### The provider block

The `aws` provider is configured **only in the root module**. The child module
has no `provider` block, so it inherits this default `aws` provider and creates
the instance in `us-east-1`.

The root module has no `terraform { required_providers { ... } }` block.
Without it, Terraform assumes the local name `aws` means `hashicorp/aws`. The
only version constraint comes from the child module, which requires
`hashicorp/aws` `>= 6.0` in its `versions.tf`. You can see this with
`terraform providers`:

```
Providers required by configuration:
.
├── provider[registry.terraform.io/hashicorp/aws]
└── module.server
    └── provider[registry.terraform.io/hashicorp/aws] >= 6.0.0
```

#### Which version is installed

Any version `>= 6.0` is allowed, so the version actually used is fixed by the
dependency lock file `.terraform.lock.hcl`:

```hcl
provider "registry.terraform.io/hashicorp/aws" {
  version     = "6.75.0"
  ...
}
```

- `terraform init` reuses the locked version (`6.75.0`) as long as it still
  matches the constraints.
- `terraform init -upgrade` selects the newest version that matches `>= 6.0`
  and updates the lock file.
- On a fresh clone without the lock file, `init` would select the newest
  matching version. Commit `.terraform.lock.hcl` so everyone uses the same
  version.

To pin the exact version in the root module as well, add a `required_providers`
block here (for example `version = "6.75.0"`). Terraform then selects a version
that satisfies both the module (`>= 6.0`) and the root module.

All three inputs are required by the module (they have no defaults). Leaving
one out makes `terraform validate` or `plan` fail with
`Missing required argument`.

The same module can be called several times with different local names and
inputs, for example `module "web"` and `module "db"`, or with `count` /
`for_each` on the `module` block.

### `outputs.tf`: exposing a module output

```hcl
output "public_ip" {
  value = module.server.public_ip
}
```

Module outputs are only visible to the calling module. To show the IP after
`apply`, or to read it with `terraform output`, the root module must publish it
with its own `output` block.

## Prerequisites

- Terraform installed (tested with `1.15.9`)
- AWS credentials with permission to create, describe and terminate EC2
  instances in `us-east-1`
- A default VPC in `us-east-1`. The module does not set a subnet or security
  groups, so the instance uses the default subnet and default security group.

## Step-by-Step Process

### 1. Initialize

```bash
cd section_05/using_ec2_module
terraform init
```

Terraform finds the module and installs the `aws` provider version recorded
in the lock file (`6.75.0`), which satisfies the module's `>= 6.0`. The installed
modules are recorded in `.terraform/modules/modules.json`:

```json
{"Modules":[{"Key":"","Source":"","Dir":"."},{"Key":"server","Source":"../modules/ec2","Dir":"../modules/ec2"}]}
```

For a local path, Terraform uses the module directory directly. Nothing is
copied. Changes to files inside `../modules/ec2` are picked up by the next
`plan`. Run `terraform init` again only when you add a `module` block or change
its `source`. If you forget, `plan` stops and asks you to run `terraform init`
(`Module not installed` or `Module source has changed`).

### 2. Validate and plan

```bash
terraform validate
terraform plan
```

The plan shows the resource at its module address:

```
  # module.server.aws_instance.server will be created
  + resource "aws_instance" "server" {
      + ami                                  = "ami-03131b864b200af53"
      + instance_type                        = "t3.micro"
      + tags                                 = {
          + "Name" = "server01"
        }
      ...
    }

Plan: 1 to add, 0 to change, 0 to destroy.

Changes to Outputs:
  + public_ip = (known after apply)
```

### 3. Apply

```bash
terraform apply
```

```
Outputs:

public_ip = "x.x.x.x"
```

### 4. Inspect the module in state and outputs

```bash
terraform output public_ip
terraform state list
# module.server.aws_instance.server
terraform state show module.server.aws_instance.server
```

Resources created by a module are addressed as
`module.<MODULE_NAME>.<RESOURCE_TYPE>.<RESOURCE_NAME>`. The same address is used
with `-target`, `-replace`, `terraform state mv`, `moved` blocks and
`import` blocks.

### 5. Clean up

```bash
terraform destroy
```

The EC2 instance is billed while it runs, so destroy it when done.

## Key Takeaways

- The **root module** is the directory where Terraform runs. It calls child
  modules with `module` blocks.
- `source = "../modules/ec2"` is a local path. Local paths must start with
  `./` or `../`. They are used in place, so module changes are seen without
  `init`, but adding a module or changing `source` needs `terraform init`.
- The other arguments in the `module` block set the module's input variables.
  Required inputs must be given.
- Module outputs are read as `module.<NAME>.<OUTPUT>`. Re-export them with an
  `output` block to see them in the root module.
- Configure providers (`provider` block) in the root module. Child modules
  inherit them.
- Version constraints from all modules are combined. Here the only constraint,
  `>= 6.0`, comes from the child module, and the lock file fixes the installed
  version (`6.75.0`).
- Resources inside a module are addressed as `module.<NAME>.<TYPE>.<NAME>`.
