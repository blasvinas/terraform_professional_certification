# Terraform Backends: Using a Remote Backend (Amazon S3)

This example shows how to move Terraform state from the default **local
backend** to a **remote backend**. The configuration uses the
[`s3` backend](https://developer.hashicorp.com/terraform/language/backend/s3),
so the state file is stored as an object in an Amazon S3 bucket instead of in
`terraform.tfstate` on your machine.

The only resource is a `time_sleep` that takes 60 seconds to create. It creates
no cloud infrastructure. Its job is to put something in the state, and to keep
`terraform apply` running long enough to see how a remote backend protects the
shared state with a lock.

## Local vs Remote Backends

A **backend** decides where Terraform stores its state.

| | Local backend (default) | Remote backend (this project: `s3`) |
| --- | --- | --- |
| Where state lives | `terraform.tfstate` in the working directory | An object in a remote store (`s3://blas-terraform-backend/terraform.backend`) |
| How it is configured | Nothing to configure | A `backend` block inside the `terraform` block |
| Sharing | Only on one machine. Sharing means copying files or committing them to Git | Everyone who has access to the bucket uses the same state, including CI/CD pipelines |
| Locking | Only protects runs on the same machine | Protects runs from any machine (here with `use_lockfile`) |
| Durability | Lost if the machine or directory is lost | Kept in S3. Can be versioned and encrypted |
| Secrets in state | Plain text on disk, easily committed to Git by mistake | Kept out of the repo. Access controlled with IAM |

Why use a remote backend:

- **Collaboration:** team members and pipelines all read and write the same
  state.
- **Safety:** locking stops two people from changing the same state at once.
- **Durability and recovery:** with S3 versioning, earlier state versions can
  be restored.
- **Security:** the state can contain sensitive values. A remote backend keeps
  it out of version control and lets you control access.

## Files

| File                  | Purpose                                                                                                  |
| --------------------- | -------------------------------------------------------------------------------------------------------- |
| `backend.tf`          | The remote backend: a `backend "s3"` block that stores state in the `blas-terraform-backend` bucket.     |
| `versions.tf`         | Pins Terraform `1.15.9`, the `aws` provider (`hashicorp/aws` `6.74.0`) and the `time` provider (`hashicorp/time` `0.14.2`). |
| `main.tf`             | A `time_sleep` resource that waits 60 seconds on create. It gives the state some content and holds the lock long enough to see it. |
| `.terraform.lock.hcl` | Dependency lock file created by `terraform init`. Records the selected provider versions and checksums.  |
| `.terraform/`         | Working directory created by `terraform init`. Holds the provider plugins and `terraform.tfstate`, which only stores the **backend settings**, not the infrastructure state. |

There is no `terraform.tfstate` file in the project directory. With a remote
backend, the state is only stored in S3.

## The Configuration

### `backend.tf`: the remote backend

```hcl
terraform {
  backend "s3" {
    bucket       = "blas-terraform-backend"
    key          = "terraform.backend"
    region       = "us-east-1"
    use_lockfile = true
  }
}
```

| Argument       | Meaning                                                                                       |
| -------------- | --------------------------------------------------------------------------------------------- |
| `bucket`       | The S3 bucket that stores the state. It must exist before `terraform init`. Terraform does not create it. |
| `key`          | The path of the state object inside the bucket. The full location is `s3://blas-terraform-backend/terraform.backend`. Each project or environment that shares a bucket needs its own `key`. |
| `region`       | The AWS region of the bucket.                                                                 |
| `use_lockfile` | Turns on state locking in S3. During an operation, Terraform creates a lock object named `<key>.tflock` (here `terraform.backend.tflock`) next to the state, and deletes it when the operation ends. |

Notes about backend blocks:

- The `backend` block belongs inside the `terraform` block, and only one
  `backend` block is allowed per configuration. Terraform combines all
  `terraform` blocks, so it can live in its own file (`backend.tf`) while the
  version settings stay in `versions.tf`.
- Only **constant values** are allowed. Variables, locals and resource
  attributes cannot be used.
- Values can also be passed at init time with **partial configuration**, for
  example to use different buckets for different environments:

  ```bash
  terraform init -backend-config="bucket=my-other-bucket" -backend-config="key=dev/terraform.tfstate"
  ```

  or with a file: `terraform init -backend-config=dev.s3.tfbackend`.
- Credentials do not belong in the backend block. The S3 backend uses the
  normal AWS credential chain (environment variables, `~/.aws/credentials`,
  SSO, instance profile, ...).
- Older configurations used `dynamodb_table` for locking. That option is
  deprecated in favor of `use_lockfile`.

### What `terraform init` records

After `terraform init`, `.terraform/terraform.tfstate` stores the backend
settings Terraform is using (shortened):

```json
{
  "backend": {
    "type": "s3",
    "config": {
      "bucket": "blas-terraform-backend",
      "key": "terraform.backend",
      "region": "us-east-1",
      "use_lockfile": true
    }
  }
}
```

This file only caches the backend settings. It does **not** contain any
resources. If `backend.tf` changes, Terraform notices the difference and asks
you to run `terraform init` again.

### `versions.tf` and `main.tf`

```hcl
terraform {
  required_version = "1.15.9"

  required_providers {
    aws = {
      version = "6.74.0"
      source  = "hashicorp/aws"
    }
    time = {
      source  = "hashicorp/time"
      version = "0.14.2"
    }
  }
}
```

```hcl
resource "time_sleep" "wait_60_seconds" {
  create_duration = "60s"
}
```

The `s3` backend is built into Terraform and does not use the `aws` provider.
The `aws` provider is pinned here for later AWS resources. The `time` provider
supplies `time_sleep`.

## Prerequisites

- Terraform `1.15.9` installed (check with `terraform version`)
- AWS credentials that can access the bucket. At least `s3:ListBucket` on the
  bucket, plus `s3:GetObject`, `s3:PutObject` and `s3:DeleteObject` on
  `terraform.backend` and `terraform.backend.tflock`
- An existing S3 bucket named `blas-terraform-backend` in `us-east-1`. Bucket
  names are globally unique, so if you do not own this bucket, change `bucket`
  to one you own. Turning on versioning is recommended so earlier versions of
  the state can be recovered.

Example to create the bucket with the AWS CLI:

```bash
aws s3api create-bucket --bucket blas-terraform-backend --region us-east-1
aws s3api put-bucket-versioning --bucket blas-terraform-backend \
  --versioning-configuration Status=Enabled
```

## Step-by-Step Process

### 1. Initialize the remote backend

```bash
terraform init
```

The output includes `Successfully configured the backend "s3"!`. Terraform
connects to the bucket, downloads the providers, and writes the backend
settings to `.terraform/terraform.tfstate`.

### 2. Apply

```bash
terraform apply -auto-approve
```

After 60 seconds the `time_sleep` resource is created. Terraform writes the new
state directly to S3.

### 3. Check that the state is remote

```bash
ls terraform.tfstate                       # no such file: no local state
aws s3 ls s3://blas-terraform-backend/     # shows terraform.backend
terraform state list                       # reads the state from S3
terraform state pull                       # prints the remote state as JSON
```

Any other machine that has the same configuration and access to the bucket gets
the same result after `terraform init`. That shared state is the reason to use
a remote backend.

### 4. See the shared state being protected by the lock

Because many people can use the same remote state, the backend locks it during
operations. Use `-replace` so the apply recreates the resource and takes 60
seconds again. In terminal 1:

```bash
terraform apply -replace=time_sleep.wait_60_seconds -auto-approve
```

While it runs, in terminal 2:

```bash
aws s3 ls s3://blas-terraform-backend/   # terraform.backend.tflock is listed
terraform plan                           # fails: Error acquiring the state lock
```

The error shows the lock ID, the operation and who holds the lock. Use
`terraform plan -lock-timeout=90s` to wait for the lock instead. When terminal
1 finishes, the `.tflock` object is removed. If a crashed run leaves a lock
behind, remove it with `terraform force-unlock <LOCK_ID>`, but only when you
are sure no other operation is running.

### 5. (Optional) Move state between backends

Moving **from local to remote**: comment out `backend.tf`, run
`terraform init` and `terraform apply` (state is written to a local
`terraform.tfstate`), then restore `backend.tf` and run:

```bash
terraform init -migrate-state
```

Terraform asks whether to copy the existing local state to S3. After you answer
`yes`, the state is in the bucket and the local file can be deleted.

Moving **from remote back to local**: remove or comment out `backend.tf` and run
`terraform init -migrate-state` again.

If you change backend settings and do **not** want to copy state, use
`terraform init -reconfigure`.

### 6. Clean up

```bash
terraform destroy -auto-approve
```

This removes `time_sleep` from the remote state. The state object and the
bucket remain in S3. Delete them manually if they are no longer needed.

## Key Takeaways

- Without a `backend` block, Terraform uses the **local** backend and writes
  `terraform.tfstate` to the working directory.
- A **remote backend** stores state outside your machine. Here the `s3` backend
  stores it at `s3://<bucket>/<key>`, so teams and pipelines share one state.
- The backend is set in a `backend` block inside the `terraform` block. Only
  constant values are allowed. Use `-backend-config` for partial configuration.
- The bucket must exist before `terraform init`. Terraform does not create it.
- `.terraform/terraform.tfstate` only caches the backend settings. The real
  state is in S3.
- Use `terraform init -migrate-state` to move state between backends, and
  `terraform init -reconfigure` to switch without copying.
- Remote state is shared, so it is locked during operations. With the `s3`
  backend, `use_lockfile = true` creates a `<key>.tflock` object. A DynamoDB
  table is no longer needed.
