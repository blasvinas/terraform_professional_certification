# EC2 Instance Module

A small reusable [Terraform module](https://developer.hashicorp.com/terraform/language/modules)
that creates one AWS EC2 instance. The caller chooses the AMI, the instance
type and the `Name` tag. The module returns the public IP address of the
instance.

The project `section_05/using_ec2_module` is an example of a root module that
calls this module.

## What Is a Module

- A **module** is a directory of `.tf` files. Every configuration is a module.
  The directory where you run `terraform` is the **root module**.
- A root module uses another module (a **child module**) with a `module`
  block.
- Child modules get values through **input variables** (`variable` blocks) and
  return values through **outputs** (`output` blocks). The caller can only see
  what the module exposes as outputs.
- A module is not applied on its own. It is applied as part of the root module
  that calls it.

## Files

| File           | Purpose                                                                 |
| -------------- | ----------------------------------------------------------------------- |
| `main.tf`      | The `aws_instance.server` resource.                                     |
| `variables.tf` | The module inputs: `ami`, `instance_type` and `instance_name`.          |
| `outputs.tf`   | The module output: `public_ip`.                                         |
| `versions.tf`  | Declares the required provider: `hashicorp/aws` `>= 6.0`.               |

There is no `.terraform/` directory or `.terraform.lock.hcl` here. A child
module is not initialized on its own. The root module that calls it runs
`terraform init` and keeps its own `.terraform/` and lock file.

## Resources

| Resource                   | Description                                                                  |
| -------------------------- | ---------------------------------------------------------------------------- |
| `aws_instance.server`      | An EC2 instance using `var.ami` and `var.instance_type`, tagged `Name = var.instance_name`. |

```hcl
resource "aws_instance" "server" {
  ami           = var.ami
  instance_type = var.instance_type

  tags = {
    Name = var.instance_name
  }
}
```

The instance is created in the default VPC and default subnet of the region,
with the default security group, because the module does not set a subnet or
security groups.

## Inputs

All inputs are required (no defaults).

| Name            | Type     | Description           | Example                   |
| --------------- | -------- | --------------------- | ------------------------- |
| `ami`           | `string` | AMI of the instance   | `"ami-03131b864b200af53"` |
| `instance_type` | `string` | Type of the instance  | `"t3.micro"`              |
| `instance_name` | `string` | Name of the instance (value of the `Name` tag) | `"server01"` |

AMI IDs are specific to a region. The AMI must exist in the region of the AWS
provider used by the caller.

## Outputs

| Name        | Description                                                                                 |
| ----------- | ------------------------------------------------------------------------------------------- |
| `public_ip` | Public IPv4 address of the instance (`aws_instance.server.public_ip`). Empty if the subnet does not assign public IPs. |

The caller reads it as `module.<NAME>.public_ip`.

## Providers

The module uses the `aws` provider but does **not** configure it. There is no
`provider "aws"` block, so the module inherits the default `aws` provider of
the root module. This is the recommended practice: provider configuration
(region, credentials) belongs in the root module, so the same module can be
used in any region or account.

The module declares its provider requirements in `versions.tf`:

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

The module sets a **minimum** version, not an exact one. It states what it
needs (any `6.x` or newer), and leaves the choice of the exact version to the
root module. Terraform combines the version constraints of the root module and
all child modules and picks a version that satisfies all of them. If the module
pinned an exact version, every caller would be forced to use it, and
`terraform init` would fail for any caller that requires a different one.

The exact version that is used is recorded in the root module's
`.terraform.lock.hcl` (`6.75.0` in `using_ec2_module`).

## Usage

Example from `section_05/using_ec2_module` (see its README for details):

```hcl
# main.tf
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

```hcl
# outputs.tf
output "public_ip" {
  value = module.server.public_ip
}
```

- `module "server"`: `server` is the local name of this module instance. Its
  resources appear in the state as `module.server.aws_instance.server`.
- `source`: where the module code is. The other arguments are the module
  inputs.
- The root module output re-exports `module.server.public_ip`. Outputs of a
  child module are not shown by `terraform apply` unless the root module
  outputs them.

### About `source`

The example uses a **relative local path**. It must start with `./` or `../`
and is resolved from the root module directory. It works for anyone who clones
the repository. An absolute path (such as `/home/<user>/.../modules/ec2`) would
also work, but only on one machine.

Other common sources are the Terraform Registry
(`source = "terraform-aws-modules/ec2-instance/aws"` with `version = "..."`),
Git (`source = "git::https://example.com/modules.git//ec2?ref=v1.0.0"`) and S3.
The `version` argument only works with registry modules.

### Running the example

```bash
cd ../../using_ec2_module
terraform init      # installs the module (.terraform/modules/) and the aws provider
terraform plan
terraform apply
terraform output public_ip
terraform state list
# module.server.aws_instance.server
terraform destroy
```

Run `terraform init` again whenever a `module` block is added or its `source`
changes. For a relative path, Terraform uses the module directory directly
(`.terraform/modules/modules.json` records `"Dir": "../modules/ec2"`), so
changes to the module files are used on the next `plan` without running `init`
again.

## Possible Improvements

- Add optional inputs with defaults, such as `subnet_id`,
  `vpc_security_group_ids` or extra `tags`.
- Add more outputs, such as `id`, `arn` and `private_ip`.
- Add `validation` blocks, for example to check that `ami` starts with `ami-`.

## Key Takeaways

- A module is a directory of `.tf` files with inputs (`variable`) and outputs
  (`output`).
- Callers use it with a `module` block. `source` tells Terraform where the code
  is, and the other arguments set the inputs.
- Module outputs are read as `module.<NAME>.<OUTPUT>`. Resources inside the
  module are addressed as `module.<NAME>.<TYPE>.<NAME>`.
- Modules should not configure providers. They inherit them from the root
  module. They should declare their `required_providers` with a minimum version
  (`>= 6.0`), not an exact one.
- Run `terraform init` after adding a module or changing its `source`.
