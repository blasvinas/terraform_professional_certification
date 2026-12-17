# Data Source: `aws_caller_identity`

This example shows how to use the `aws_caller_identity` data source to find out
**which AWS account and identity** the `aws` provider is using. Terraform
calls `sts:GetCallerIdentity` and returns the account ID, the ARN and the user
ID of the caller. The configuration shows them as an output.

No resources are created. The configuration only reads data.

## Project Layout

```
data_source_caller_identity/
├── main.tf                 # provider "aws" (us-east-1) + data "aws_caller_identity" "current"
├── outputs.tf              # output "account" with all attributes of the data source
├── versions.tf             # required_providers: hashicorp/aws >= 6.0
└── .terraform.lock.hcl     # dependency lock file (hashicorp/aws 6.75.0)
```

| File                  | Purpose                                                                                 |
| --------------------- | --------------------------------------------------------------------------------------- |
| `versions.tf`         | Declares the `hashicorp/aws` provider with a minimum version of `6.0`.                  |
| `main.tf`             | Configures the provider for `us-east-1` and declares the `aws_caller_identity` data source. |
| `outputs.tf`          | Outputs every attribute of the data source.                                             |
| `.terraform.lock.hcl` | Created by `terraform init`. Fixes the installed version of `hashicorp/aws` (`6.75.0`). |

There is no `terraform.tfstate` yet, because `terraform apply` has not been run.

## Concepts

### Data sources

A `data` block **reads** information from a provider. It does not create,
change or delete anything. It is referenced as
`data.<TYPE>.<NAME>.<ATTRIBUTE>`, here `data.aws_caller_identity.current.account_id`.

Terraform reads data sources during `plan` (and `apply`, `refresh`), so their
values are usually known at plan time. A data source is read **later**, during
apply, if its arguments depend on values that are only known after apply.

### `aws_caller_identity`

The data source takes **no arguments**. It returns the identity of the
credentials the provider configuration uses:

| Attribute    | Example                                  | Description                                           |
| ------------ | ---------------------------------------- | ----------------------------------------------------- |
| `account_id` | `123456789012`                           | AWS account ID of the caller                          |
| `arn`        | `arn:aws:iam::123456789012:user/blas`    | ARN of the IAM user, assumed role session, or root    |
| `user_id`    | `AIDAXXXXXXXXXXXXXXXXX`                  | Unique ID of the caller (for a role session: `AROA...:session-name`) |
| `id`         | `123456789012`                           | Same as `account_id`                                  |

`sts:GetCallerIdentity` needs **no IAM permission**. It works for any valid
credentials, even when an IAM policy explicitly denies it.

The result depends on the provider configuration:

| Provider credentials                                  | `arn`                                                       |
| ----------------------------------------------------- | ----------------------------------------------------------- |
| User `blas` (default profile, this example)           | `arn:aws:iam::<ACCOUNT_ID>:user/blas`                       |
| `AWS_PROFILE=terraform`                               | `arn:aws:iam::<ACCOUNT_ID>:user/terraform`                  |
| `assume_role` with `admin_role`, session `terraform`  | `arn:aws:sts::<ACCOUNT_ID>:assumed-role/admin_role/terraform` |

With several provider configurations, use `provider = aws.<ALIAS>` in the data
block to get the identity of a specific configuration.

### Typical uses

- Build ARNs and names without hard-coding the account ID:

  ```hcl
  locals {
    account_id = data.aws_caller_identity.current.account_id
  }

  resource "aws_s3_bucket" "logs" {
    bucket = "logs-${local.account_id}-us-east-1"   # S3 bucket names must be globally unique
  }
  ```

- Write IAM and resource policies that refer to the current account, for example
  `"arn:aws:iam::${data.aws_caller_identity.current.account_id}:root"`.
- Check that Terraform runs in the expected account before it changes anything:

  ```hcl
  check "right_account" {
    assert {
      condition     = data.aws_caller_identity.current.account_id == "123456789012"
      error_message = "Wrong AWS account."
    }
  }
  ```

  A `check` block only warns. Use a `precondition` in a resource `lifecycle`
  block to stop the run instead.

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

data "aws_caller_identity" "current" {}
```

- The provider block sets only the region. Credentials come from the usual
  sources: environment variables, then the `default` profile in `~/.aws/`.
- `data "aws_caller_identity" "current" {}` has an empty body because the data
  source has no arguments. `current` is the common local name.

### `outputs.tf`

```hcl
output "account" {
  value = data.aws_caller_identity.current.*
}
```

- `.*` is the **legacy attribute-only splat** expression. Applied to a single
  object (not a list), a splat turns it into a **list with one element**. The
  output is therefore a list that contains one object with all attributes.
- To get the object itself, or one attribute, reference it directly:

  ```hcl
  output "account" {
    value = data.aws_caller_identity.current        # object with all attributes
  }

  output "account_id" {
    value = data.aws_caller_identity.current.account_id
  }
  ```

## Prerequisites

- Terraform installed (tested with `1.15.9`)
- Valid AWS credentials (any IAM user or role. No specific permissions are needed)

## Step-by-Step Process

### 1. Initialize

```bash
cd section_08/data_source_caller_identity
terraform init
```

Installs `hashicorp/aws` `6.75.0`, as recorded in `.terraform.lock.hcl`.

### 2. Plan

```bash
terraform plan
```

The data source is read during the plan. Only the output changes:

```
data.aws_caller_identity.current: Reading...
data.aws_caller_identity.current: Read complete after 0s [id=<ACCOUNT_ID>]

Changes to Outputs:
  + account = [
      + {
          + account_id = "<ACCOUNT_ID>"
          + arn        = "arn:aws:iam::<ACCOUNT_ID>:user/blas"
          + id         = "<ACCOUNT_ID>"
          + user_id    = "<USER_ID>"
        },
    ]

You can apply this plan to save these new output values to the Terraform
state, without changing any real infrastructure.
```

Note the square brackets. The splat `.*` made the output a list.

### 3. Apply and read the output

```bash
terraform apply
terraform output
terraform output -json account | jq -r '.[0].account_id'
```

`apply` creates no resources. It saves the data source result and the output in
`terraform.tfstate`.

After the apply, the value is also available in `terraform console`:

```bash
echo 'data.aws_caller_identity.current.account_id' | terraform console
```

Before the first apply, the console shows `(known after apply)` because the data
source has not been stored in the state yet.

### 4. Compare with the AWS CLI

```bash
aws sts get-caller-identity
```

```json
{
    "UserId": "<USER_ID>",
    "Account": "<ACCOUNT_ID>",
    "Arn": "arn:aws:iam::<ACCOUNT_ID>:user/blas"
}
```

Both make the same API call, so they return the same values.

### 5. (Optional) Change the identity

Run the plan with another profile:

```bash
AWS_PROFILE=terraform terraform plan
#           + arn        = "arn:aws:iam::<ACCOUNT_ID>:user/terraform"
```

The data source always shows the identity that the provider uses.

### 6. Clean up

```bash
terraform destroy
```

No AWS resources are deleted. The command only removes the output and the data
source from the state.

## Key Takeaways

- `data "aws_caller_identity" "current" {}` returns `account_id`, `arn`,
  `user_id` and `id` for the credentials the provider uses.
- It has no arguments and needs no IAM permissions.
- Use it to avoid hard-coding account IDs in ARNs, names and policies, and to
  check which account Terraform is using.
- Data sources only read. They are evaluated during `plan`, and the result is
  stored in the state on `apply`.
- `data.aws_caller_identity.current.*` (splat on a single object) returns a
  one-element list. Reference the object or an attribute directly to avoid the
  list.
