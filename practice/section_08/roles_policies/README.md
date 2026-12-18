# IAM Policies, Roles and Policy Attachments

This example shows how to create **customer managed IAM policies** in two ways,
how to create an **IAM role** with a trust policy, and how to **attach** a policy
to a user and to a role:

| Resource / data source                        | AWS object                                                    |
| --------------------------------------------- | ------------------------------------------------------------- |
| `aws_iam_policy.policy1`                      | Policy `test-policy1`, written with `jsonencode()`            |
| `data.aws_iam_policy_document.policy2`        | Policy JSON generated from HCL `statement` blocks             |
| `aws_iam_policy.policy2`                      | Policy `test-policy2`, from the policy document               |
| `aws_iam_user.user01`                         | IAM user `user01`                                             |
| `aws_iam_user_policy_attachment.policy`       | Attaches `test-policy1` to `user01`                           |
| `aws_iam_role.role1`                          | Role `test-role-01`, trusted by the EC2 service               |
| `aws_iam_role_policy_attachment.policy`       | Attaches `test-policy1` to `test-role-01`                     |

```
test-policy1 (jsonencode) ──┬── attached to ──► user01
                            └── attached to ──► test-role-01 ◄── may be assumed by ec2.amazonaws.com
test-policy2 (policy document)   not attached
```

> **Note:** both policies use the action `ec2:Describe`, which **does not exist**.
> The policies are valid JSON and IAM accepts them, but they grant **no**
> permissions. Use `ec2:Describe*`. See
> [The `ec2:Describe` action](#the-ec2describe-action).

## Project Layout

```
roles_policies/
├── main.tf                    # 2 policies, 1 policy document, 1 user, 1 role, 2 attachments
├── versions.tf                # required_providers: hashicorp/aws >= 6.0
├── .terraform.lock.hcl        # dependency lock file (hashicorp/aws 6.75.0)
├── terraform.tfstate          # current state: all resources are deployed
└── terraform.tfstate.backup   # previous state (before the role policy attachment was added)
```

| File                       | Purpose                                                                                 |
| -------------------------- | --------------------------------------------------------------------------------------- |
| `versions.tf`              | Declares the `hashicorp/aws` provider with a minimum version of `6.0`.                  |
| `main.tf`                  | All IAM resources and the `aws_iam_policy_document` data source.                        |
| `.terraform.lock.hcl`      | Created by `terraform init`. Fixes the installed version of `hashicorp/aws` (`6.75.0`). |
| `terraform.tfstate`        | Current state. The resources exist in AWS, and `terraform plan` shows `No changes`.     |
| `terraform.tfstate.backup` | Previous state, without `aws_iam_role_policy_attachment.policy`.                        |

## Concepts

### Policy types

| Type                        | Created with                         | Reusable | Example here                    |
| --------------------------- | ------------------------------------ | -------- | ------------------------------- |
| AWS managed policy          | AWS (`arn:aws:iam::aws:policy/...`)  | Yes      | Not used                        |
| **Customer managed policy** | `aws_iam_policy`                     | Yes      | `test-policy1`, `test-policy2`  |
| Inline policy               | `aws_iam_user_policy`, `aws_iam_role_policy`, `aws_iam_group_policy` | No, belongs to one identity | Not used |

A managed policy is a separate object with its own ARN. It does nothing until it
is **attached** to a user, group or role.

### Two ways to write the policy JSON

| Method                                | How                                   | Strengths                                                          |
| ------------------------------------- | ------------------------------------- | ------------------------------------------------------------------ |
| `jsonencode({ ... })`                 | HCL object that looks like the JSON   | Close to the AWS documentation. Easy to copy existing policies     |
| `data "aws_iam_policy_document"`      | HCL `statement` blocks → `.json`      | Checks the structure, merges documents (`source_policy_documents`, `override_policy_documents`), supports `dynamic` blocks |

Both give the same policy. A heredoc string or `file("policy.json")` also work,
but `jsonencode` and the policy document avoid JSON syntax errors.

Rendered results from the state:

```json
// test-policy1 (jsonencode): Action stays a list
{"Statement":[{"Action":["ec2:Describe"],"Effect":"Allow","Resource":"*"}],"Version":"2012-10-17"}

// test-policy2 (aws_iam_policy_document): one action becomes a string, Effect defaults to Allow
{"Statement":[{"Action":"ec2:Describe","Effect":"Allow","Resource":"*"}],"Version":"2012-10-17"}
```

### Roles and trust policies

A role has **two** kinds of policies:

| Policy                    | Argument / resource                            | Answers                              |
| ------------------------- | ---------------------------------------------- | ------------------------------------ |
| **Trust policy**          | `assume_role_policy` on `aws_iam_role`         | **Who** may assume the role          |
| **Permissions policies**  | `aws_iam_role_policy_attachment`, inline policies | **What** the role may do after it is assumed |

`test-role-01` trusts the **service** principal `ec2.amazonaws.com`, so EC2
instances can use it. For a user or another account, the principal would be
`{ AWS = "arn:aws:iam::<ACCOUNT_ID>:root" }` (see
[`section_06/assume_role`](../../section_06/assume_role/README.md)).

An EC2 instance cannot use a role directly. It needs an **instance profile**:

```hcl
resource "aws_iam_instance_profile" "profile" {
  name = "test-role-01"
  role = aws_iam_role.role1.name
}

# resource "aws_instance" "web" { iam_instance_profile = aws_iam_instance_profile.profile.name ... }
```

### Attachment resources

| Resource                            | Attaches a managed policy to | Exclusive?                                                   |
| ----------------------------------- | ---------------------------- | ------------------------------------------------------------ |
| `aws_iam_user_policy_attachment`    | One user                     | No: other attachments are left alone                        |
| `aws_iam_role_policy_attachment`    | One role                     | No                                                           |
| `aws_iam_group_policy_attachment`   | One group                    | No                                                           |
| `aws_iam_policy_attachment`         | Users, roles and groups      | **Yes**: removes the policy from every other identity. Avoid |

The attachment resource IDs are `<user or role>/<policy ARN>`, for example
`user01/arn:aws:iam::<ACCOUNT_ID>:policy/test-policy1`.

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

There is no `provider "aws"` block. The provider uses the region and credentials
from the environment or the `default` profile. IAM is a global service, so the
region does not affect these resources.

### `main.tf`: policy with `jsonencode`

```hcl
resource "aws_iam_policy" "policy1" {
  name = "test-policy1"
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect   = "Allow"
        Action   = ["ec2:Describe"]
        Resource = "*"
      }
    ]
  })
}
```

### `main.tf`: policy with a policy document

```hcl
data "aws_iam_policy_document" "policy2" {
  statement {
    actions   = ["ec2:Describe"]
    resources = ["*"]
  }
}

resource "aws_iam_policy" "policy2" {
  name   = "test-policy2"
  policy = data.aws_iam_policy_document.policy2.json
}
```

- `effect` defaults to `"Allow"`, and `version` to `"2012-10-17"`.
- The data source is computed locally by the provider. It makes no AWS API call.
- `test-policy2` is created but not attached (`attachment_count = 0`).

### `main.tf`: user and attachment

```hcl
resource "aws_iam_user" "user01" {
  name = "user01"
}

resource "aws_iam_user_policy_attachment" "policy" {
  user       = aws_iam_user.user01.name
  policy_arn = aws_iam_policy.policy1.arn
}
```

### `main.tf`: role and attachment

```hcl
resource "aws_iam_role" "role1" {
  name = "test-role-01"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = "sts:AssumeRole"
        Principal = {
          Service = "ec2.amazonaws.com"
        }
      }
    ]
  })
}

resource "aws_iam_role_policy_attachment" "policy" {
  role       = aws_iam_role.role1.name
  policy_arn = aws_iam_policy.policy1.arn
}
```

The trust policy can also come from a policy document:

```hcl
data "aws_iam_policy_document" "ec2_trust" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["ec2.amazonaws.com"]
    }
  }
}

# assume_role_policy = data.aws_iam_policy_document.ec2_trust.json
```

### The `ec2:Describe` action

IAM checks the JSON syntax of a policy, but not whether each action exists. So
`ec2:Describe` is accepted, but it matches no real API action. The IAM policy
simulator shows the result:

```bash
ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)

aws iam simulate-principal-policy \
  --policy-source-arn arn:aws:iam::${ACCOUNT_ID}:user/user01 \
  --action-names ec2:DescribeInstances \
  --query 'EvaluationResults[].[EvalActionName,EvalDecision]' --output text
# ec2:DescribeInstances   implicitDeny

aws iam simulate-custom-policy \
  --policy-input-list '{"Version":"2012-10-17","Statement":[{"Effect":"Allow","Action":"ec2:Describe*","Resource":"*"}]}' \
  --action-names ec2:DescribeInstances \
  --query 'EvaluationResults[].[EvalDecision]' --output text
# allowed
```

IAM Access Analyzer finds the problem:

```bash
aws accessanalyzer validate-policy --policy-type IDENTITY_POLICY \
  --policy-document '{"Version":"2012-10-17","Statement":[{"Effect":"Allow","Action":["ec2:Describe"],"Resource":"*"}]}' \
  --query 'findings[].[findingType,issueCode,findingDetails]' --output text
# ERROR   INVALID_ACTION   The action ec2:Describe does not exist.
```

To grant read-only EC2 access, use the wildcard in both policies:

```hcl
Action  = ["ec2:Describe*"]     # policy1
actions = ["ec2:Describe*"]     # policy2
```

Changing the policy JSON updates the policy **in place**. IAM creates a new
policy version and makes it the default. The attachments are not changed.

## Prerequisites

- Terraform installed (tested with `1.15.9`)
- AWS credentials with IAM permissions to create, read and delete users, roles,
  policies and attachments
- No existing user `user01`, role `test-role-01` or policies `test-policy1` /
  `test-policy2` in the account

## Step-by-Step Process

### 1. Initialize

```bash
cd section_08/roles_policies
terraform init
```

Installs `hashicorp/aws` `6.75.0`, as recorded in `.terraform.lock.hcl`.

### 2. Plan and apply

```bash
terraform plan
terraform apply
```

On a new account the plan creates 7 resources (the data source is read, not
created). Terraform orders them by their references: policies, user and role
first, then the attachments.

With the current state, everything already exists:

```
No changes. Your infrastructure matches the configuration.
```

### 3. Verify

```bash
terraform state list
# data.aws_iam_policy_document.policy2
# aws_iam_policy.policy1
# aws_iam_policy.policy2
# aws_iam_role.role1
# aws_iam_role_policy_attachment.policy
# aws_iam_user.user01
# aws_iam_user_policy_attachment.policy
```

```bash
terraform console <<< 'data.aws_iam_policy_document.policy2.json'
```

```bash
ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)

aws iam list-attached-user-policies --user-name user01
aws iam list-attached-role-policies --role-name test-role-01
aws iam get-role --role-name test-role-01 --query 'Role.AssumeRolePolicyDocument'

aws iam get-policy --policy-arn arn:aws:iam::${ACCOUNT_ID}:policy/test-policy1 \
  --query 'Policy.[DefaultVersionId,AttachmentCount]'
# v1  2

aws iam get-policy-version --policy-arn arn:aws:iam::${ACCOUNT_ID}:policy/test-policy1 \
  --version-id v1 --query 'PolicyVersion.Document'
```

`AttachmentCount` is `2` in AWS (user and role). The `attachment_count` stored in
the state can be lower, because Terraform read it before the role attachment
existed. `terraform apply -refresh-only` updates it.

### 4. Clean up

```bash
terraform destroy
```

Terraform detaches the policy first, then deletes the policies, the user and the
role. IAM does not allow deleting a policy that is still attached, or a user or
role that still has policies attached. Terraform handles the order through the
references.

## Key Takeaways

- `aws_iam_policy` creates a reusable customer managed policy. Write its JSON with
  `jsonencode()` or generate it with `data "aws_iam_policy_document"`.
- A role needs a **trust policy** (`assume_role_policy`: who can assume it) and
  **permissions policies** (attachments: what it can do). EC2 also needs an
  instance profile.
- Attach managed policies with `aws_iam_user_policy_attachment`,
  `aws_iam_role_policy_attachment` or `aws_iam_group_policy_attachment`. Avoid
  the exclusive `aws_iam_policy_attachment`.
- IAM does not check that action names exist. `ec2:Describe` grants nothing.
  Check policies with Access Analyzer `validate-policy` or the policy simulator.
- Policy changes are updates in place (new default policy version). Attachments
  are separate resources.
