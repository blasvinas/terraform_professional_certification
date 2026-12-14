# Provider Configuration: Using a Named AWS Profile

This example shows how to make the `aws` provider use a **named profile**
from the AWS shared config and credentials files instead of the `default`
profile. You set the profile with the provider `profile` argument.

The configuration creates one security group, `sg01`. Its region comes from the
`production` profile (`us-east-2`), not from the `default` profile
(`us-east-1`). This shows that the provider uses the profile's settings.

## Project Layout

```
profiles/
├── main.tf                    # provider "aws" { profile = "production" } + aws_security_group.sg
├── versions.tf                # required_providers: hashicorp/aws >= 6.0
├── .terraform.lock.hcl        # dependency lock file (hashicorp/aws 6.75.0)
├── terraform.tfstate          # local state (empty after destroy)
└── terraform.tfstate.backup   # previous state, with sg01 in us-east-2
```

| File                       | Purpose                                                                                 |
| -------------------------- | --------------------------------------------------------------------------------------- |
| `versions.tf`              | Declares the `hashicorp/aws` provider with a minimum version of `6.0`.                  |
| `main.tf`                  | Configures the `aws` provider to use the `production` profile and creates a security group. |
| `.terraform.lock.hcl`      | Created by `terraform init`. Fixes the installed version of `hashicorp/aws` (`6.75.0`). |
| `terraform.tfstate`        | Local state. Empty because the security group has been destroyed.                       |
| `terraform.tfstate.backup` | Previous state. Shows `sg01` was created in `us-east-2`, the `production` profile's region. |

The profile is stored in the default AWS files, outside the project:

```
~/.aws/
├── config        # [default] region = us-east-1   /   [profile production] region = us-east-2
└── credentials   # [default] keys                 /   [production] keys
```

## Concepts

### What a profile is

A **profile** is a named set of settings and credentials in the AWS shared files.
You can keep several profiles, for example one per account, environment or role,
and choose one when you run a command.

| File                 | Section header for `default` | Section header for a named profile |
| -------------------- | ---------------------------- | ---------------------------------- |
| `~/.aws/config`      | `[default]`                  | `[profile production]`             |
| `~/.aws/credentials` | `[default]`                  | `[production]`                     |

The `profile` prefix is used **only** in `config`. If you write
`[profile production]` in `credentials`, the profile is not found.

### How the provider chooses a profile

From highest to lowest priority:

1. The provider argument `profile = "production"` (this example).
2. The environment variable `AWS_PROFILE`.
3. The `default` profile.

The profile gives the provider both the **credentials** and settings such as
the **region**. A `region` argument in the provider block, or the `AWS_REGION`
environment variable, overrides the profile's region. Environment variables
with keys (`AWS_ACCESS_KEY_ID` / `AWS_SECRET_ACCESS_KEY`) take precedence over
any profile's credentials. Unset them when you use profiles.

## Creating the Profile with the AWS CLI

### Option 1: interactive, `aws configure`

```bash
aws configure --profile production
```

```
AWS Access Key ID [None]: AKIAXXXXXXXXXXXXXXXX
AWS Secret Access Key [None]: xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx
Default region name [None]: us-east-2
Default output format [None]: json
```

The command writes the keys to `~/.aws/credentials` and the region and
output format to `~/.aws/config`.

### Option 2: non-interactive, `aws configure set`

This is useful in scripts:

```bash
aws configure set aws_access_key_id     AKIAXXXXXXXXXXXXXXXX --profile production
aws configure set aws_secret_access_key xxxxxxxxxxxxxxxxxxxx --profile production
aws configure set region                us-east-2            --profile production
aws configure set output                json                 --profile production
```

> These commands put the secret key in your shell history. Use
> `aws configure --profile production` or clear the history afterwards.

### Result in the files

```ini
# ~/.aws/config
[default]
region = us-east-1

[profile production]
region = us-east-2
output = json
```

```ini
# ~/.aws/credentials
[default]
aws_access_key_id     = AKIA...
aws_secret_access_key = ...

[production]
aws_access_key_id     = AKIA...
aws_secret_access_key = ...
```

### Check the profile

```bash
aws configure list-profiles
# default
# production

aws configure list --profile production
#       Name                    Value             Type    Location
#    profile               production           manual    --profile
# access_key     ****************XXXX shared-credentials-file
# secret_key     ****************XXXX shared-credentials-file
#     region                us-east-2      config-file    ~/.aws/config

aws configure get region --profile production
# us-east-2

aws sts get-caller-identity --profile production
# {
#     "UserId": "AIDAXXXXXXXXXXXXXXXXX",
#     "Account": "123456789012",
#     "Arn": "arn:aws:iam::123456789012:user/<user>"
# }
```

`sts get-caller-identity` shows which identity the profile uses. Run it before
Terraform to make sure the credentials work.

### Other profile types (optional)

A profile does not need its own keys. It can also take temporary credentials
from another profile or from IAM Identity Center:

```bash
# Assume an IAM role, using the keys of the default profile
aws configure set role_arn       arn:aws:iam::123456789012:role/ProductionAdmin --profile production-admin
aws configure set source_profile default                                         --profile production-admin
aws configure set region         us-east-2                                       --profile production-admin

# IAM Identity Center (SSO): interactive setup, then log in
aws configure sso --profile production-sso
aws sso login --profile production-sso
```

The Terraform `aws` provider supports these profiles in the same way:
`profile = "production-admin"`.

### Delete a profile

The AWS CLI has no command to delete a profile. Remove the `[profile production]`
section from `~/.aws/config` and the `[production]` section from
`~/.aws/credentials`. In the IAM console, deactivate or delete any access keys
you no longer use.

## The Configuration

### `versions.tf`

```hcl
terraform {
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">=6.0"
    }
  }
}
```

### `main.tf`

```hcl
provider "aws" {
  profile = "production"
}

resource "aws_security_group" "sg" {
  name = "sg01"
}
```

- `profile = "production"` selects the profile. The provider reads the
  credentials from `[production]` in `~/.aws/credentials` and the region from
  `[profile production]` in `~/.aws/config`.
- There is no `region` argument, so the region is `us-east-2` from the profile.
- The files are in the default location (`~/.aws/`). To use other files, add
  `shared_config_files` / `shared_credentials_files` (see
  [`provider_config_credentials`](../provider_config_credentials/README.md)).
- `aws_security_group.sg` has no `vpc_id` and no rules. It is created in the
  default VPC of `us-east-2`.

### Alternative: `AWS_PROFILE`

Hard-coding the profile ties the code to one environment. To choose it at run
time instead:

```hcl
provider "aws" {}
```

```bash
AWS_PROFILE=production terraform plan
```

A variable does the same thing inside Terraform:

```hcl
variable "aws_profile" {
  type    = string
  default = "default"
}

provider "aws" {
  profile = var.aws_profile
}
```

```bash
terraform plan -var="aws_profile=production"
```

## Prerequisites

- Terraform installed (tested with `1.15.9`)
- AWS CLI v2 installed (tested with `2.37.9`)
- A `production` profile in `~/.aws/config` and `~/.aws/credentials`
  (see [Creating the Profile with the AWS CLI](#creating-the-profile-with-the-aws-cli)),
  with permission to create, describe and delete security groups
- A default VPC in `us-east-2`
- No `AWS_ACCESS_KEY_ID` / `AWS_SECRET_ACCESS_KEY` in the environment, because
  they would override the profile's credentials

## Step-by-Step Process

### 1. Create and check the profile

```bash
aws configure --profile production
aws sts get-caller-identity --profile production
```

### 2. Initialize

```bash
cd section_06/profiles
terraform init
```

Installs `hashicorp/aws` `6.75.0`, as recorded in `.terraform.lock.hcl`.

### 3. Plan

```bash
terraform plan
```

The region comes from the `production` profile:

```
  # aws_security_group.sg will be created
      + name    = "sg01"
      + region  = "us-east-2"

Plan: 1 to add, 0 to change, 0 to destroy.
```

If the profile does not exist, the plan fails:

```
Error: failed to get shared config profile, production
```

### 4. Apply and verify

```bash
terraform apply
terraform state show aws_security_group.sg | grep -E 'arn|region'
# arn    = "arn:aws:ec2:us-east-2:<account-id>:security-group/sg-..."
# region = "us-east-2"
```

```bash
aws ec2 describe-security-groups --profile production \
  --filters Name=group-name,Values=sg01 \
  --query 'SecurityGroups[].[GroupId,GroupName]' --output table
```

The same command with `--profile default` (region `us-east-1`) does not find
the group.

### 5. Clean up

```bash
terraform destroy
```

Run `destroy` with the same profile. With a different profile the provider looks
in another region or account and cannot find the resource to delete.

## Key Takeaways

- A profile is a named section in `~/.aws/config` (`[profile NAME]`) and
  `~/.aws/credentials` (`[NAME]`).
- Create it with `aws configure --profile NAME` or `aws configure set ... --profile NAME`.
  Check it with `aws configure list --profile NAME` and
  `aws sts get-caller-identity --profile NAME`.
- In Terraform, `profile = "NAME"` in the provider block selects it. Otherwise
  `AWS_PROFILE` or the `default` profile is used.
- The profile supplies both credentials and region. A `region` in the provider
  block and `AWS_*` key environment variables override it.
- Use `AWS_PROFILE` or a variable instead of a hard-coded profile so the same
  code works in several environments.
