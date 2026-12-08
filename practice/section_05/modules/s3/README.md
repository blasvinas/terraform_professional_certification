# S3 Bucket Module

A small reusable [Terraform module](https://developer.hashicorp.com/terraform/language/modules)
that creates one Amazon S3 bucket. The caller chooses the bucket name. The
module returns the bucket's regional domain name.

The project `section_05/refactor_s3_to_module` uses this module to take over an
existing bucket with a `moved` block.

## Files

| File           | Purpose                                                       |
| -------------- | ------------------------------------------------------------- |
| `main.tf`      | The `aws_s3_bucket.my_bucket` resource.                       |
| `variables.tf` | The module input: `bucket_name`.                              |
| `outputs.tf`   | The module output: `regional_name`.                           |
| `versions.tf`  | Declares the required provider: `hashicorp/aws` `>= 6.0`.     |

## Resources

| Resource                  | Description                                     |
| ------------------------- | ----------------------------------------------- |
| `aws_s3_bucket.my_bucket` | An S3 bucket named `var.bucket_name`.           |

```hcl
resource "aws_s3_bucket" "my_bucket" {
  bucket = var.bucket_name
}
```

From a caller, the resource address is
`module.<MODULE NAME>.aws_s3_bucket.my_bucket`, for example
`module.s3.aws_s3_bucket.my_bucket`. This is the address used as the `to` of a
`moved` block when an existing bucket is moved into the module.

The bucket is created in the region of the caller's `aws` provider, with the
AWS defaults (private, Block Public Access on, SSE-S3 encryption, versioning
off).

## Inputs

| Name          | Type     | Required | Description        | Example              |
| ------------- | -------- | -------- | ------------------ | -------------------- |
| `bucket_name` | `string` | yes      | Name of the bucket | `"blas-bucket-1234"` |

S3 bucket names are global across all AWS accounts. They must be 3 to 63
characters, use only lowercase letters, numbers, dots and hyphens, and start
and end with a letter or number. Changing `bucket_name` on an existing bucket
forces a replacement (destroy and create).

## Outputs

| Name            | Description                                                                           |
| --------------- | ------------------------------------------------------------------------------------- |
| `regional_name` | Regional domain name of the bucket (`bucket_regional_domain_name`), for example `blas-bucket-1234.s3.us-east-1.amazonaws.com`. |

The caller reads it as `module.<NAME>.regional_name`.

## Providers

The module does **not** configure the `aws` provider. There is no `provider`
block, so it uses the default `aws` provider of the calling root module (region,
credentials). If the root module has no `provider "aws"` block either, the
provider falls back to the AWS CLI configuration and `AWS_*` environment
variables.

`versions.tf` declares a **minimum** provider version:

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

The module states what it needs and leaves the exact version to the root
module and its `.terraform.lock.hcl`. An exact pin in a module would force every
caller to use that version.

## Usage

Example from `section_05/refactor_s3_to_module`:

```hcl
module "s3" {
  source      = "../modules/s3"
  bucket_name = "blas-bucket-1234"
}

output "regional_name" {
  value = module.s3.regional_name
}
```

```bash
terraform init      # required after adding the module block
terraform plan
terraform apply
terraform output regional_name
```

### Moving an existing bucket into the module

If the bucket was already created by a root module resource such as
`aws_s3_bucket.my_bucket`, remove that resource, call the module with the
**same bucket name**, and add a `moved` block so Terraform keeps the bucket
instead of replacing it:

```hcl
moved {
  from = aws_s3_bucket.my_bucket
  to   = module.s3.aws_s3_bucket.my_bucket
}
```

See [`../../refactor_s3_to_module/README.md`](../../refactor_s3_to_module/README.md)
for the full walkthrough.

## Possible Improvements

- Add a `validation` block for `bucket_name` with the S3 naming rules.
- Add optional inputs such as `tags`, `force_destroy` or versioning (with the
  `aws_s3_bucket_versioning` resource).
- Add more outputs, such as `id` and `arn`.

## Key Takeaways

- The module wraps one `aws_s3_bucket` resource, with the bucket name as input
  and the regional domain name as output.
- Resources inside it are addressed as `module.<NAME>.aws_s3_bucket.my_bucket`,
  which is the target of a `moved` block when refactoring.
- The module inherits the provider from the caller and only declares a minimum
  provider version.
