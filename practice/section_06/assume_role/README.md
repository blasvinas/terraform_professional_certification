# Provider Configuration: `assume_role`

This example shows how to make the `aws` provider **assume an IAM role** with
an `assume_role` block. Terraform signs in with the low-privilege IAM user
`terraform`, calls `sts:AssumeRole` to get temporary credentials for the role
`admin_role`, and then creates the resources with the role's permissions.

```
profile "terraform"          sts:AssumeRole               temporary credentials
(user terraform,      ───────────────────────────►  role admin_role  ───────────►  aws_security_group.sg01
 may only assume              session "terraform"     (AdministratorAccess)
 admin_role)
```

The user `terraform` has **no** EC2 permissions of its own. It can only create
the security group by assuming the role.

This README also explains how to create the role, allow the user to assume it,
and configure the AWS CLI profile for the user.

## Project Layout

```
assume_role/
├── main.tf                    # provider "aws" with profile + assume_role, aws_security_group.sg01
├── versions.tf                # required_providers: hashicorp/aws >= 6.0
├── .terraform.lock.hcl        # dependency lock file (hashicorp/aws 6.75.0)
├── terraform.tfstate          # local state (empty after destroy)
└── terraform.tfstate.backup   # previous state, with sg01 in us-east-1
```

| File                       | Purpose                                                                                 |
| -------------------------- | --------------------------------------------------------------------------------------- |
| `versions.tf`              | Declares the `hashicorp/aws` provider with a minimum version of `6.0`.                  |
| `main.tf`                  | Configures the provider to use the `terraform` profile and assume `admin_role`, and creates a security group. |
| `.terraform.lock.hcl`      | Created by `terraform init`. Fixes the installed version of `hashicorp/aws` (`6.75.0`). |
| `terraform.tfstate`        | Local state. Empty because the security group has been destroyed.                      |
| `terraform.tfstate.backup` | Previous state. Shows `sg01` was created in `us-east-1`.                                |

## Concepts

### Why assume a role

- **Least privilege for long-lived keys.** The access key stored in
  `~/.aws/credentials` belongs to a user that can do almost nothing. If the key
  leaks, it is useful only to someone who can also assume the role, and you can
  remove that permission in one place.
- **Temporary credentials.** `sts:AssumeRole` returns an access key, a secret
  key and a session token that expire (by default after at most 1 hour, the
  role's maximum session duration).
- **Several accounts.** The same pattern is used to deploy into other AWS
  accounts. The role lives in the target account and trusts the source account.
- **Auditing.** CloudTrail records the role session name (`terraform`), so you
  can see which actions were made through Terraform.

### Two policies are needed

To assume a role, **both** sides must allow it:

| Policy                                          | Attached to       | Says                                                 |
| ----------------------------------------------- | ----------------- | ---------------------------------------------------- |
| **Trust policy** (`AssumeRolePolicyDocument`)   | The role          | **Who** may assume the role                          |
| **Identity policy** with `sts:AssumeRole`       | The user (or group) | **Which** roles the user may assume                |
| **Permissions policy** (`AdministratorAccess`)  | The role          | **What** the role can do after it is assumed         |

In this setup the trust policy trusts the whole account
(`arn:aws:iam::<ACCOUNT_ID>:root`). This means "any user or role in this account
**whose own policy allows** `sts:AssumeRole` on this role". The user's inline
policy `assume_admin_role` gives that permission to `terraform` only.

### How the provider gets credentials

1. It loads the **source credentials** from the profile `terraform`
   (`~/.aws/credentials`, section `[terraform]`).
2. It calls `sts:AssumeRole` on `role_arn` with the session name `terraform`.
3. It uses the returned temporary credentials for **all** API calls (plan,
   apply, destroy). The resources are created by
   `arn:aws:sts::<ACCOUNT_ID>:assumed-role/admin_role/terraform`.

The region comes from `[profile terraform]` in `~/.aws/config` (`us-east-1`),
because the provider block does not set `region`.

## Setting Up the Role, the User and the CLI Profile

Run these commands with an **administrator** profile, here the `default`
profile. They create exactly what this project uses:

| Object       | Name                | Details                                          |
| ------------ | ------------------- | ------------------------------------------------ |
| IAM role     | `admin_role`        | Trusts the account. `AdministratorAccess` attached |
| IAM user     | `terraform`         | No console access. One access key                |
| Inline policy| `assume_admin_role` | On user `terraform`. Allows `sts:AssumeRole` on `admin_role` |
| CLI profile  | `terraform`         | Access key of user `terraform`, region `us-east-1` |

```bash
export AWS_PROFILE=default
ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)
echo "$ACCOUNT_ID"
```

### 1. Create the role

Write the **trust policy**. It says who can assume the role:

```bash
cat > trust-policy.json <<EOF
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Effect": "Allow",
      "Principal": { "AWS": "arn:aws:iam::${ACCOUNT_ID}:root" },
      "Action": "sts:AssumeRole"
    }
  ]
}
EOF
```

Create the role and attach its **permissions policy**:

```bash
aws iam create-role \
  --role-name admin_role \
  --assume-role-policy-document file://trust-policy.json \
  --description "Role assumed by Terraform"

aws iam attach-role-policy \
  --role-name admin_role \
  --policy-arn arn:aws:iam::aws:policy/AdministratorAccess
```

Check it:

```bash
aws iam get-role --role-name admin_role --query 'Role.Arn' --output text
# arn:aws:iam::<ACCOUNT_ID>:role/admin_role

aws iam list-attached-role-policies --role-name admin_role
```

> `AdministratorAccess` keeps the lab simple. In real projects attach only the
> permissions Terraform needs, and/or limit the trust policy to one principal,
> for example `"Principal": { "AWS": "arn:aws:iam::<ACCOUNT_ID>:user/terraform" }`.
> If you trust a specific user, create the user first: IAM rejects a trust
> policy that names a principal that does not exist.

### 2. Create the user and allow it to assume the role

Create the user. It gets no console password and no other policies:

```bash
aws iam create-user --user-name terraform
```

Write the **identity policy**. It says which role the user may assume:

```bash
cat > assume-role-policy.json <<EOF
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Effect": "Allow",
      "Action": "sts:AssumeRole",
      "Resource": "arn:aws:iam::${ACCOUNT_ID}:role/admin_role"
    }
  ]
}
EOF
```

Add it to the user as an inline policy:

```bash
aws iam put-user-policy \
  --user-name terraform \
  --policy-name assume_admin_role \
  --policy-document file://assume-role-policy.json
```

Check it:

```bash
aws iam list-user-policies --user-name terraform
aws iam get-user-policy --user-name terraform --policy-name assume_admin_role
```

> To manage several users, put the policy on an IAM **group** instead
> (`aws iam create-group`, `aws iam put-group-policy`,
> `aws iam add-user-to-group`).

### 3. Create an access key for the user

```bash
aws iam create-access-key --user-name terraform
```

```json
{
    "AccessKey": {
        "UserName": "terraform",
        "AccessKeyId": "AKIAXXXXXXXXXXXXXXXX",
        "Status": "Active",
        "SecretAccessKey": "xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx",
        "CreateDate": "..."
    }
}
```

The `SecretAccessKey` is shown **only once**. Use it in the next step and do not
save the output anywhere else.

### 4. Configure the AWS CLI profile for the user

```bash
aws configure --profile terraform
```

```
AWS Access Key ID [None]: AKIAXXXXXXXXXXXXXXXX
AWS Secret Access Key [None]: xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx
Default region name [None]: us-east-1
Default output format [None]: json
```

Result:

```ini
# ~/.aws/config
[profile terraform]
region = us-east-1
output = json
```

```ini
# ~/.aws/credentials
[terraform]
aws_access_key_id     = AKIA...
aws_secret_access_key = ...
```

Remove the temporary JSON files and the administrator profile setting:

```bash
rm trust-policy.json assume-role-policy.json
unset AWS_PROFILE
```

### 5. Verify the setup

The profile signs in as the user:

```bash
aws sts get-caller-identity --profile terraform --query Arn --output text
# arn:aws:iam::<ACCOUNT_ID>:user/terraform
```

The user alone has no EC2 permissions:

```bash
aws ec2 describe-security-groups --profile terraform
# An error occurred (UnauthorizedOperation) when calling the DescribeSecurityGroups
# operation: ... User: arn:aws:iam::<ACCOUNT_ID>:user/terraform is not authorized
# to perform: ec2:DescribeSecurityGroups ...
```

The user can assume the role:

```bash
aws sts assume-role --profile terraform \
  --role-arn arn:aws:iam::${ACCOUNT_ID}:role/admin_role \
  --role-session-name test \
  --query 'AssumedRoleUser.Arn' --output text
# arn:aws:sts::<ACCOUNT_ID>:assumed-role/admin_role/test
```

### 6. (Optional) A CLI profile that assumes the role

To run AWS CLI commands **as the role**, add a profile that points to the role
and uses `terraform` as its source. The CLI then calls `sts:AssumeRole` for you:

```bash
aws configure set role_arn       arn:aws:iam::${ACCOUNT_ID}:role/admin_role --profile terraform-admin
aws configure set source_profile terraform                                  --profile terraform-admin
aws configure set region         us-east-1                                  --profile terraform-admin
```

```ini
# ~/.aws/config
[profile terraform-admin]
role_arn       = arn:aws:iam::<ACCOUNT_ID>:role/admin_role
source_profile = terraform
region         = us-east-1
```

```bash
aws sts get-caller-identity --profile terraform-admin --query Arn --output text
# arn:aws:sts::<ACCOUNT_ID>:assumed-role/admin_role/botocore-session-...
```

Terraform can use this profile too (`profile = "terraform-admin"` and no
`assume_role` block). This project uses the explicit `assume_role` block instead.
That keeps the role in the Terraform code.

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
  profile = "terraform"
  assume_role {
    role_arn     = "arn:aws:iam::155569052071:role/admin_role"
    session_name = "terraform"
  }
}

resource "aws_security_group" "sg01" {
  name = "sg01"
}
```

- `profile = "terraform"` gives the **source credentials** (user `terraform`)
  and the region (`us-east-1`).
- `assume_role.role_arn` is the role to assume. It must allow the user in its
  trust policy.
- `assume_role.session_name` names the session. It appears in the assumed-role
  ARN and in CloudTrail.
- Other optional arguments of `assume_role` include `duration`, `external_id`
  (for third-party access), `policy` / `policy_arns` (to further restrict the
  session) and `tags` (session tags).
- `sg01` is created by the role in the default VPC of `us-east-1`.

## Prerequisites

- Terraform installed (tested with `1.15.9`)
- AWS CLI v2 installed (tested with `2.37.9`)
- The role `admin_role`, the user `terraform` with the `assume_admin_role` policy,
  and the `terraform` CLI profile (see
  [Setting Up the Role, the User and the CLI Profile](#setting-up-the-role-the-user-and-the-cli-profile))
- A default VPC in `us-east-1`
- No `AWS_ACCESS_KEY_ID` / `AWS_SECRET_ACCESS_KEY` in the environment, because
  they would replace the profile's source credentials

## Step-by-Step Process

### 1. Initialize

```bash
cd section_06/assume_role
terraform init
```

Installs `hashicorp/aws` `6.75.0`, as recorded in `.terraform.lock.hcl`.

### 2. Plan

```bash
terraform plan
```

The provider assumes the role before it plans. If this works, the plan is shown:

```
  # aws_security_group.sg01 will be created
      + name                   = "sg01"
      + region                 = "us-east-1"

Plan: 1 to add, 0 to change, 0 to destroy.
```

If the user is not allowed to assume the role (missing identity policy, or a trust
policy that does not include the user), the provider fails before planning with
an error like:

```
Error: Cannot assume IAM Role
... AccessDenied: User: arn:aws:iam::<ACCOUNT_ID>:user/terraform is not authorized
to perform: sts:AssumeRole on resource: arn:aws:iam::<ACCOUNT_ID>:role/admin_role
```

### 3. Apply and verify

```bash
terraform apply
terraform state show aws_security_group.sg01 | grep -E 'arn|region'
```

Check the security group with the role profile from step 6 of the setup. The
`terraform` profile alone is not allowed to read it:

```bash
aws ec2 describe-security-groups --profile terraform-admin \
  --filters Name=group-name,Values=sg01 \
  --query 'SecurityGroups[].[GroupId,GroupName]' --output table
```

### 4. Clean up

```bash
terraform destroy
```

To remove the IAM setup as well, run with an administrator profile:

```bash
aws iam list-access-keys --user-name terraform --query 'AccessKeyMetadata[].AccessKeyId' --output text
aws iam delete-access-key   --user-name terraform --access-key-id <ACCESS_KEY_ID>
aws iam delete-user-policy  --user-name terraform --policy-name assume_admin_role
aws iam delete-user         --user-name terraform

aws iam detach-role-policy  --role-name admin_role --policy-arn arn:aws:iam::aws:policy/AdministratorAccess
aws iam delete-role         --role-name admin_role
```

Then remove the `[profile terraform]` / `[profile terraform-admin]` sections from
`~/.aws/config` and `[terraform]` from `~/.aws/credentials`.

## Key Takeaways

- `assume_role { role_arn = ..., session_name = ... }` in the provider block makes
  Terraform work with temporary credentials of an IAM role.
- The provider first loads source credentials (here from `profile = "terraform"`),
  then calls `sts:AssumeRole`, then uses the role for every API call.
- Assuming a role needs both a **trust policy** on the role (who may assume it)
  and an **identity policy** on the user (`sts:AssumeRole` on that role). The
  role's **permissions policy** decides what Terraform can do.
- The source user can have almost no permissions, so its long-lived access key is
  of little use on its own.
- The AWS CLI can assume the same role with a profile that has `role_arn` and
  `source_profile`.
