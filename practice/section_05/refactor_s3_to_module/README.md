# Refactoring an Existing S3 Bucket into a Module with `moved`

This example shows how to move a resource that was created **without** a module
into a module, **without destroying and recreating it**.

An S3 bucket `blas-bucket-1234` was first created by a plain
`aws_s3_bucket` resource in the root module. The configuration was then changed
to create the same bucket through the local module
[`../modules/s3`](../modules/s3/README.md), and a
[`moved` block](https://developer.hashicorp.com/terraform/language/modules/develop/refactoring)
tells Terraform that the existing bucket now lives at the module address.

## The Problem

Terraform tracks every resource by its **address** in the state:

| Before                    | After                                   |
| ------------------------- | --------------------------------------- |
| `aws_s3_bucket.my_bucket` | `module.s3.aws_s3_bucket.my_bucket`     |

Moving the resource into a module changes its address. Without extra
information, Terraform sees one resource that was removed from the
configuration and a new one that was added, and plans to **destroy** the old
bucket and **create** a new one:

```
  # aws_s3_bucket.my_bucket will be destroyed
  # module.s3.aws_s3_bucket.my_bucket will be created

Plan: 1 to add, 0 to change, 1 to destroy.
```

For an S3 bucket this means losing the bucket and its data. If the bucket is
not empty, the destroy fails with `BucketNotEmpty`. In both cases the bucket
also briefly does not exist, and another AWS account could take the name.

The `moved` block fixes this by telling Terraform that the two addresses are the
same object. Terraform then only updates the address in the state.

## Files

| File                       | Purpose                                                                                  |
| -------------------------- | ---------------------------------------------------------------------------------------- |
| `main.tf`                  | The original resource (commented out), the `module "s3"` call, and the `moved` block.    |
| `outputs.tf`               | Re-exports the module output `regional_name`.                                            |
| `terraform.tfstate`        | Current local state. The bucket is at `module.s3.aws_s3_bucket.my_bucket`.               |
| `terraform.tfstate.backup` | Previous state, from before the move. The bucket was at `aws_s3_bucket.my_bucket`.       |
| `.terraform.lock.hcl`      | Dependency lock file (`hashicorp/aws` `6.75.0`).                                         |
| `.terraform/`              | Created by `terraform init`: the provider plugin and `modules/modules.json`.             |

The module used, `../modules/s3`:

| File           | Content                                                                                 |
| -------------- | --------------------------------------------------------------------------------------- |
| `main.tf`      | `resource "aws_s3_bucket" "my_bucket"` with `bucket = var.bucket_name`.                 |
| `variables.tf` | Required input `bucket_name` (`string`).                                                |
| `outputs.tf`   | Output `regional_name`: the bucket's regional domain name.                              |
| `versions.tf`  | Requires `hashicorp/aws` `>= 6.0`.                                                      |

## The Configuration

### Step A: the original configuration (before the refactor)

```hcl
resource "aws_s3_bucket" "my_bucket" {
  bucket = "blas-bucket-1234"
}
```

This created the bucket at address `aws_s3_bucket.my_bucket`.

### Step B: the refactored configuration (current `main.tf`)

```hcl
# resource "aws_s3_bucket" "my_bucket" {
# bucket = "blas-bucket-1234"
# }

module "s3" {
  source      = "../modules/s3"
  bucket_name = "blas-bucket-1234"
}

moved {
  from = aws_s3_bucket.my_bucket
  to   = module.s3.aws_s3_bucket.my_bucket
}
```

- The original resource block is removed (here commented out).
- `module "s3"` creates the same bucket through the module. It must produce
  the **same settings** (`bucket = "blas-bucket-1234"`), otherwise the plan
  shows changes after the move. A changed bucket name would even force a
  replacement.
- `moved` maps the old address to the new one:

| Argument | Value                                 | Meaning                                       |
| -------- | ------------------------------------- | --------------------------------------------- |
| `from`   | `aws_s3_bucket.my_bucket`             | The address in the existing state.            |
| `to`     | `module.s3.aws_s3_bucket.my_bucket`   | The new address: `module.<MODULE NAME>.<TYPE>.<NAME inside the module>`. |

The resource name inside the module (`my_bucket`) does not have to match the
old name. The `to` address just has to point to the resource as it is named in
the module.

### `outputs.tf`

```hcl
output "regional_name" {
  value = module.s3.regional_name
}
```

Re-exports the module output so it is shown after `apply` and by
`terraform output`, for example
`regional_name = "blas-bucket-1234.s3.us-east-1.amazonaws.com"`. Adding an
output changes no infrastructure. The plan only shows `Changes to Outputs`.

### Provider

The root module has no `provider "aws"` block, so the provider uses its default
settings: region and credentials come from the AWS CLI configuration
(`~/.aws/config`, region `us-east-1`) or `AWS_*` environment variables. The
only version constraint comes from the module, which requires `>= 6.0`. The
installed version (`6.75.0`) is fixed by `.terraform.lock.hcl`:

```
$ terraform providers
Providers required by configuration:
.
└── module.s3
    └── provider[registry.terraform.io/hashicorp/aws] >= 6.0.0
```

## Prerequisites

- Terraform `1.1` or newer (`moved` blocks were added in 1.1). Tested with
  `1.15.9`.
- AWS credentials and a default region (for example in `~/.aws/config`) with
  permission to create, read and delete S3 buckets.
- The bucket name `blas-bucket-1234` must be available. S3 bucket names are
  global. Change it in both steps if it is taken.

## Step-by-Step Process

### 1. Create the bucket without a module

Use the Step A configuration in `main.tf` (resource block active, no `module`
and no `moved` block), then:

```bash
terraform init
terraform apply
terraform state list
# aws_s3_bucket.my_bucket
```

### 2. Refactor to the module

Change `main.tf` to the Step B configuration: comment out the resource, add the
`module "s3"` block and the `moved` block. A new module was added, so run
`init` again:

```bash
terraform init
```

### 3. Plan: the bucket is moved, not replaced

```bash
terraform plan
```

```
  # aws_s3_bucket.my_bucket has moved to module.s3.aws_s3_bucket.my_bucket
    resource "aws_s3_bucket" "my_bucket" {
        id     = "blas-bucket-1234"
        # (... unchanged attributes hidden)
    }

Plan: 0 to add, 0 to change, 0 to destroy.
```

`0 to add` and `0 to destroy` confirm that the bucket is kept. Compare this with
the plan you get when the `moved` block is commented out:
`1 to add, 0 to change, 1 to destroy`.

### 4. Apply the move

```bash
terraform apply
```

The apply only rewrites the state. No AWS API call changes the bucket.

### 5. Check the result

```bash
terraform state list
# module.s3.aws_s3_bucket.my_bucket

terraform plan
# No changes. Your infrastructure matches the configuration.

terraform output regional_name
# "blas-bucket-1234.s3.us-east-1.amazonaws.com"
```

In this project, `terraform.tfstate.backup` still shows the state from before
the move (`aws_s3_bucket.my_bucket`), and `terraform.tfstate` shows the new
address (`module.s3.aws_s3_bucket.my_bucket`).

### 6. Clean up (optional)

```bash
terraform destroy
```

The bucket must be empty, or the destroy fails with `BucketNotEmpty`.

## Keeping or Removing the `moved` Block

After the move has been applied, the `moved` block has nothing left to do in
this working directory. It can stay as a record of the change, or be removed.

Keep it if anyone else applies this configuration against a state that may
still have the old address (other environments, workspaces, or team members),
or if the code is a module shared with others. Removing it too early makes
those states plan a destroy and create again.

## Alternative: `terraform state mv`

Before `moved` blocks existed, the same result was reached with a CLI command:

```bash
terraform state mv aws_s3_bucket.my_bucket module.s3.aws_s3_bucket.my_bucket
```

This changes the state immediately, without a plan, and leaves no record in
the code. The `moved` block is preferred because the move is reviewed in a
plan, applied like any other change, and works for every state that uses the
configuration.

## Key Takeaways

- Moving a resource into a module changes its address from `<TYPE>.<NAME>` to
  `module.<MODULE>.<TYPE>.<NAME>`. Without help, Terraform plans a destroy and
  create.
- A `moved` block (`from` = old address, `to` = new address) tells Terraform
  it is the same object. Only the state is updated.
- The module must configure the resource with the same settings, or the plan
  shows updates (or a replacement) after the move.
- Check the plan for `has moved to` and `0 to add, 0 to destroy` before
  applying.
- Run `terraform init` after adding the `module` block.
- `moved` blocks are preferred over `terraform state mv` because they are
  planned, reviewed and kept in the code.
