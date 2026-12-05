# Testing a Configuration with `terraform test`

This example shows how to write and run tests for a Terraform configuration
with the [`terraform test`](https://developer.hashicorp.com/terraform/language/tests)
command.

The configuration creates one S3 bucket whose name comes from the variable
`bucket_name`. A test file in `tests/` runs a **plan** of the configuration and
**asserts** that the bucket name is longer than 3 characters.

`terraform.tfvars` sets `bucket_name = "hi"`, so the test **fails** as
provided. This shows what a failed assertion looks like. Passing a longer name
makes it pass.

## How `terraform test` Works

- Test files end in `.tftest.hcl` and are found in the root directory and in
  the `tests/` directory (change it with `-test-directory`).
- Each file contains one or more `run` blocks. Each `run` block executes
  `plan` or `apply` against the configuration and then checks its `assert`
  blocks.
- An `assert` block has a `condition` that must be `true` and an
  `error_message` that is shown when it is `false`.
- Tests use their own temporary, in-memory state. They do **not** read or
  change the real state of the working directory, or any backend.
- With `command = apply`, the resources are actually created and are
  **destroyed automatically** at the end of the test file (the "tearing down"
  step). With `command = plan`, nothing is created.
- Variables come from the same places as for `plan`/`apply`
  (`terraform.tfvars`, `*.auto.tfvars`, `-var`, `-var-file`, `TF_VAR_*`), and
  can also be set in the test file with `variables` blocks.

## Files

| File                         | Purpose                                                                                    |
| ---------------------------- | ------------------------------------------------------------------------------------------ |
| `versions.tf`                | Pins the `aws` provider (`hashicorp/aws` `6.75.0`).                                        |
| `providers.tf`               | Configures the `aws` provider for region `us-east-1`.                                      |
| `variables.tf`               | Declares the required `string` variable `bucket_name`.                                     |
| `main.tf`                    | The configuration being tested: an `aws_s3_bucket` named `var.bucket_name`.                |
| `terraform.tfvars`           | Sets `bucket_name = "hi"`, a value that makes the test fail.                               |
| `tests/terraform.tftest.hcl` | The test file: one `run` block that plans the configuration and checks the bucket name length. |
| `.terraform.lock.hcl`        | Dependency lock file created by `terraform init`.                                          |
| `.terraform/`                | Working directory created by `terraform init`. Contains the provider plugin.               |

## The Configuration Under Test

```hcl
# variables.tf
variable "bucket_name" {
  type        = string
  description = "Name of the bucket"
}

# main.tf
resource "aws_s3_bucket" "my_bucket" {
  bucket = var.bucket_name
}
```

```hcl
# terraform.tfvars
bucket_name = "hi"
```

## The Test File

`tests/terraform.tftest.hcl`:

```hcl
run "valid_s3_name" {
  command = plan

  assert {
    condition     = length(aws_s3_bucket.my_bucket.bucket) > 3
    error_message = "The bucket name must be greater than 3 characters"
  }
}
```

| Element                  | Meaning                                                                                         |
| ------------------------ | ----------------------------------------------------------------------------------------------- |
| `run "valid_s3_name"`    | A test step. The label is the name shown in the test output.                                    |
| `command = plan`         | Only plan the configuration. Nothing is created in AWS. The default is `apply`.                |
| `assert`                 | A check run after the plan. A `run` block can have several.                                    |
| `condition`              | Must be `true`. It can reference resources, data sources, variables and outputs of the configuration. Here it uses the planned value of `aws_s3_bucket.my_bucket.bucket`. |
| `error_message`          | Shown when the condition is `false`.                                                            |

Because the bucket name comes from the input variable, its value is known
during `plan`, so a `plan` test is enough. Attributes that are only known after
apply (such as `arn` or `id`) need `command = apply`.

Note: `> 3` means at least **4** characters. S3 itself accepts names of 3 to
63 characters, so this test is stricter than AWS.

## Prerequisites

- Terraform `1.6` or newer (`terraform test` was added in 1.6). This project
  was tested with `1.15.9`.
- AWS credentials. Even with `command = plan`, the `aws` provider is configured
  and checks the credentials.
- No S3 bucket or backend is needed. The test does not use the real state.

## Step-by-Step Process

### 1. Initialize

```bash
terraform init
```

Terraform downloads `hashicorp/aws` `6.75.0`. `terraform test` needs an
initialized working directory.

### 2. Run the test (fails with `"hi"`)

```bash
terraform test
```

`terraform.tfvars` gives `bucket_name = "hi"` (2 characters), so the assertion
is `false`:

```
tests/terraform.tftest.hcl... in progress
  run "valid_s3_name"... fail

Error: Test assertion failed

  on tests/terraform.tftest.hcl line 5, in run "valid_s3_name":
   5:     condition     = length(aws_s3_bucket.my_bucket.bucket) > 3
    ├────────────────
    │ Diff:
    │ --- actual
    │ +++ expected
    │ - 2
    │ + 3


The bucket name must be greater than 3 characters
tests/terraform.tftest.hcl... tearing down
tests/terraform.tftest.hcl... fail

Failure! 0 passed, 1 failed.
```

The exit code is non-zero, so a CI pipeline would stop here.

### 3. Run the test with a valid name (passes)

Override the variable on the command line (or change `terraform.tfvars`):

```bash
terraform test -var 'bucket_name=blas-test-bucket-1234'
```

```
tests/terraform.tftest.hcl... in progress
  run "valid_s3_name"... pass
tests/terraform.tftest.hcl... tearing down
tests/terraform.tftest.hcl... pass

Success! 1 passed, 0 failed.
```

### 4. Useful options

```bash
terraform test -verbose                                   # also print the plan of each run block
terraform test -filter=tests/terraform.tftest.hcl         # run only this test file
terraform test -test-directory=other_tests                # look for tests in another directory
```

## Extending the Test (optional)

Variables can be set inside the test file, so the test does not depend on
`terraform.tfvars`. `expect_failures` tests that something is **expected** to
fail, for example a variable `validation` block:

```hcl
variables {
  bucket_name = "blas-test-bucket-1234"   # applies to every run block in the file
}

run "valid_s3_name" {
  command = plan

  assert {
    condition     = length(aws_s3_bucket.my_bucket.bucket) > 3
    error_message = "The bucket name must be greater than 3 characters"
  }
}

run "short_name_is_rejected" {
  command = plan

  variables {
    bucket_name = "hi"                    # overrides the file-level value for this run
  }

  # Only valid if variables.tf has a validation block for bucket_name
  expect_failures = [var.bucket_name]
}
```

## Key Takeaways

- `terraform test` runs `.tftest.hcl` files from the root directory and
  `tests/`.
- Each `run` block executes `plan` or `apply` (the default) and checks its
  `assert` blocks. Each `assert` has a `condition` and an `error_message`.
- `command = plan` checks planned values without creating anything.
  `command = apply` creates real resources and destroys them when the file
  finishes.
- Tests use their own temporary state and never touch the real state or
  backend.
- Variables come from the usual sources (`terraform.tfvars`, `-var`, ...) or
  from `variables` blocks in the test file.
- A failed assertion shows the actual vs expected values and returns a non-zero
  exit code, which makes `terraform test` suitable for CI.
