# S3 Bucket with a Bucket Policy

This example shows how to create an **S3 bucket** and attach a **bucket policy**
to it. The policy is generated with the `aws_iam_policy_document` data source
and uses the account ID from the `aws_caller_identity` data source, so no
account ID is hard-coded.

| Resource / data source                             | Purpose                                                       |
| -------------------------------------------------- | ------------------------------------------------------------- |
| `aws_s3_bucket.s3`                                 | Bucket `blas-tf-test-bucket` in `us-east-1`                   |
| `data.aws_caller_identity.current`                 | Reads the current account ID                                  |
| `data.aws_iam_policy_document.allow_account_access`| Builds the policy JSON: allow `s3:GetObject` and `s3:ListBucket` for the account |
| `aws_s3_bucket_policy.allow_account_access`        | Attaches the policy to the bucket                             |

```
data.aws_caller_identity.current ──account_id──┐
                                               ▼
aws_s3_bucket.s3 ──arn──► data.aws_iam_policy_document.allow_account_access ──json──► aws_s3_bucket_policy
       ▲                                                                                     │
       └───────────────────────────────── bucket = aws_s3_bucket.s3.id ──────────────────────┘
```

## Project Layout

```
s3_bucket/
├── main.tf                    # bucket, 2 data sources, bucket policy
├── versions.tf                # required_providers: hashicorp/aws >= 6.0
├── .terraform.lock.hcl        # dependency lock file (hashicorp/aws 6.75.0)
├── terraform.tfstate          # local state (empty after destroy)
└── terraform.tfstate.backup   # previous state, with the bucket and its policy
```

| File                       | Purpose                                                                                 |
| -------------------------- | --------------------------------------------------------------------------------------- |
| `versions.tf`              | Declares the `hashicorp/aws` provider with a minimum version of `6.0`.                  |
| `main.tf`                  | The bucket, the data sources and the bucket policy.                                    |
| `.terraform.lock.hcl`      | Created by `terraform init`. Fixes the installed version of `hashicorp/aws` (`6.75.0`). |
| `terraform.tfstate`        | Local state. Empty because the bucket has been destroyed.                              |
| `terraform.tfstate.backup` | Previous state with the bucket, the generated policy JSON and the bucket policy.       |

## Concepts

### Bucket names

- Bucket names are **globally unique** across all AWS accounts (in the global
  namespace). If someone else already has `blas-tf-test-bucket`, the apply
  fails with `BucketAlreadyExists`.
- 3–63 characters: lowercase letters, numbers, hyphens and dots. They must start
  and end with a letter or number.
- Use `bucket_prefix` instead of `bucket` to let Terraform add a unique suffix.
- A bucket is created in the provider's region (`us-east-1`), but its name is
  global.

### Bucket settings are separate resources

Since AWS provider v4, `aws_s3_bucket` creates only the bucket. Each setting has
its own resource:

| Setting                       | Resource                                            |
| ----------------------------- | --------------------------------------------------- |
| Bucket policy (this example)  | `aws_s3_bucket_policy`                              |
| Versioning                    | `aws_s3_bucket_versioning`                          |
| Default encryption            | `aws_s3_bucket_server_side_encryption_configuration`|
| Block Public Access           | `aws_s3_bucket_public_access_block`                 |
| Object ownership / ACLs       | `aws_s3_bucket_ownership_controls`, `aws_s3_bucket_acl` |
| Lifecycle rules               | `aws_s3_bucket_lifecycle_configuration`             |
| Static website                | `aws_s3_bucket_website_configuration`               |
| Objects                       | `aws_s3_object`                                     |

New buckets already have secure defaults. The state shows them: AES256
encryption (SSE-S3), versioning off, owner `FULL_CONTROL` and no ACLs. AWS also
enables Block Public Access on new buckets.

### Bucket policies

A bucket policy is a **resource-based policy**. It is attached to the bucket and
names a `Principal`, unlike an identity policy on a user or role:

| Element     | Value here                                                     |
| ----------- | -------------------------------------------------------------- |
| `Principal` | `{ AWS = "<ACCOUNT_ID>" }`. AWS stores it as `arn:aws:iam::<ACCOUNT_ID>:root` |
| `Action`    | `s3:GetObject` (objects), `s3:ListBucket` (the bucket)         |
| `Resource`  | `arn:aws:s3:::blas-tf-test-bucket` and `arn:aws:s3:::blas-tf-test-bucket/*` |

Each action needs the right resource ARN:

- `s3:ListBucket` applies to the **bucket**: `arn:aws:s3:::<BUCKET>`
- `s3:GetObject` applies to **objects**: `arn:aws:s3:::<BUCKET>/*`

That is why both ARNs are listed.

**What this policy really grants:** naming an account (`...:root`) as principal
means "IAM principals of this account, **if their own IAM policies allow it**".
It does not grant access to every user in the account. Because the bucket is in
the same account, the policy adds no new access here. It shows the syntax. A
bucket policy is needed to give access to **another** account, to an AWS service,
or to a specific role. For example:

```hcl
principals {
  type        = "AWS"
  identifiers = ["arn:aws:iam::111122223333:role/reader"]   # another account's role
}
```

### Data sources read during apply

`terraform plan` shows:

```
  # data.aws_iam_policy_document.allow_account_access will be read during apply
  # (config refers to values not yet known)
```

The policy document uses `aws_s3_bucket.s3.arn`, which is only known after the
bucket is created. Terraform therefore postpones reading the data source until
apply. `aws_caller_identity` has no such dependency and is read during the plan.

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

resource "aws_s3_bucket" "s3" {
  bucket = "blas-tf-test-bucket"
}

data "aws_caller_identity" "current" {}

data "aws_iam_policy_document" "allow_account_access" {
  statement {
    principals {
      type        = "AWS"
      identifiers = [data.aws_caller_identity.current.account_id]
    }

    actions = [
      "s3:GetObject",
      "s3:ListBucket"
    ]

    resources = [
      aws_s3_bucket.s3.arn,
      "${aws_s3_bucket.s3.arn}/*"
    ]
  }
}

resource "aws_s3_bucket_policy" "allow_account_access" {
  bucket = aws_s3_bucket.s3.id
  policy = data.aws_iam_policy_document.allow_account_access.json
}
```

- `aws_s3_bucket.s3.id` is the bucket name. `aws_s3_bucket.s3.arn` is
  `arn:aws:s3:::blas-tf-test-bucket`.
- `effect` is not set, so it defaults to `"Allow"`.
- The generated JSON (from the state):

```json
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Effect": "Allow",
      "Action": ["s3:ListBucket", "s3:GetObject"],
      "Resource": [
        "arn:aws:s3:::blas-tf-test-bucket/*",
        "arn:aws:s3:::blas-tf-test-bucket"
      ],
      "Principal": { "AWS": "<ACCOUNT_ID>" }
    }
  ]
}
```

## Prerequisites

- Terraform installed (tested with `1.15.9`)
- AWS credentials that can create and delete S3 buckets and bucket policies
  (`s3:CreateBucket`, `s3:PutBucketPolicy`, `s3:GetBucket*`, `s3:DeleteBucket`,
  `s3:DeleteBucketPolicy`, ...)
- The bucket name `blas-tf-test-bucket` must be free. Change it if it is taken

## Step-by-Step Process

### 1. Initialize

```bash
cd section_08/s3_bucket
terraform init
```

Installs `hashicorp/aws` `6.75.0`, as recorded in `.terraform.lock.hcl`.

### 2. Plan

```bash
terraform plan
```

```
data.aws_caller_identity.current: Reading...
data.aws_caller_identity.current: Read complete after 0s [id=<ACCOUNT_ID>]

  # data.aws_iam_policy_document.allow_account_access will be read during apply
  # (config refers to values not yet known)
  # aws_s3_bucket.s3 will be created
  # aws_s3_bucket_policy.allow_account_access will be created

Plan: 2 to add, 0 to change, 0 to destroy.
```

### 3. Apply and verify

```bash
terraform apply
```

Order: the bucket, then the policy document, then the bucket policy.

```bash
aws s3api get-bucket-policy --bucket blas-tf-test-bucket --query Policy --output text | jq .
aws s3api get-bucket-encryption --bucket blas-tf-test-bucket
aws s3api get-public-access-block --bucket blas-tf-test-bucket
```

The policy returned by AWS shows the principal as
`arn:aws:iam::<ACCOUNT_ID>:root`. Terraform treats it as equal to the account ID,
so `terraform plan` still shows `No changes`.

Test the bucket:

```bash
echo "hello" > hello.txt
aws s3 cp hello.txt s3://blas-tf-test-bucket/
aws s3 ls s3://blas-tf-test-bucket/
aws s3 cp s3://blas-tf-test-bucket/hello.txt -
```

### 4. Clean up

```bash
terraform destroy
```

S3 cannot delete a bucket that contains objects. If you uploaded files, the
destroy fails with `BucketNotEmpty`. Empty the bucket first:

```bash
aws s3 rm s3://blas-tf-test-bucket --recursive
terraform destroy
```

Or set `force_destroy = true` on `aws_s3_bucket` (and apply it) to let Terraform
delete all objects when the bucket is destroyed. Use it with care.

## Key Takeaways

- `aws_s3_bucket` creates only the bucket. Policies, versioning, encryption,
  public access and lifecycle use separate `aws_s3_bucket_*` resources.
- Bucket names are globally unique. Use `bucket_prefix` to avoid name conflicts.
- `aws_s3_bucket_policy` attaches a resource-based policy. Generate it with
  `aws_iam_policy_document`, and use `data.aws_caller_identity` instead of
  hard-coded account IDs.
- `s3:ListBucket` needs the bucket ARN. Object actions such as `s3:GetObject`
  need `<bucket ARN>/*`.
- A data source that depends on unknown values (like a new bucket's ARN) is read
  during apply, not during plan.
- A bucket must be empty before it can be deleted, unless `force_destroy = true`.
