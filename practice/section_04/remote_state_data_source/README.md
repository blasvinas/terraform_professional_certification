# Querying Remote State with the `terraform_remote_state` Data Source

This example shows how to read the **outputs** stored in a remote Terraform
state with the
[`terraform_remote_state`](https://developer.hashicorp.com/terraform/language/state/remote-state-data)
data source.

The configuration:

1. Stores its own state in the S3 remote backend
   (`s3://blas-terraform-backend/terraform.backend`).
2. Creates an Elastic IP (`aws_eip.ip`) and publishes its address as the
   output `ip`.
3. Uses `terraform_remote_state` to read the state at that same S3 location, and
   publishes the `ip` value it finds there as the output `public_ip`.

Because the data source points at the configuration's own state, the example
also shows an important detail: `terraform_remote_state` only sees outputs that
were **already saved** to the state by an earlier `apply`.

## How `terraform_remote_state` Works

```
 ┌───────────────────────────┐   apply writes state    ┌───────────────────────────────────┐
 │ Producer configuration    │ ──────────────────────▶ │ s3://blas-terraform-backend/       │
 │ output "ip" { ... }       │                         │   terraform.backend                │
 └───────────────────────────┘                         │   "outputs": { "ip": { ... } }      │
                                                       └───────────────────────────────────┘
                                                                        │ read (plan/apply)
                                                                        ▼
                                                       ┌───────────────────────────────────┐
                                                       │ Consumer configuration             │
                                                       │ data "terraform_remote_state" "s3" │
                                                       │ ...outputs.ip                      │
                                                       └───────────────────────────────────┘
```

- The data source reads a state snapshot from any supported backend (`s3`,
  `local`, `remote`, `gcs`, `azurerm`, ...).
- Only **root module outputs** are exposed, through the `outputs` attribute:
  `data.terraform_remote_state.<NAME>.outputs.<OUTPUT_NAME>`. Resource
  attributes in the state cannot be read directly. The producer must publish
  them with an `output` block.
- It is **read-only**. It never changes the other state and does not take its
  lock.
- It is the usual way to share values between separate configurations, for
  example a network project that publishes VPC and subnet IDs for an
  application project.

In this project the producer and the consumer are the same configuration,
which keeps the example to one directory.

## Files

| File                  | Purpose                                                                                                  |
| --------------------- | -------------------------------------------------------------------------------------------------------- |
| `backend.tf`          | Remote backend: stores this configuration's state at `s3://blas-terraform-backend/terraform.backend`, with S3 locking. |
| `versions.tf`         | Pins Terraform `1.15.9` and the `aws` provider (`hashicorp/aws` `6.74.0`).                               |
| `main.tf`             | The `terraform_remote_state` data source and the `aws_eip` resource.                                     |
| `outputs.tf`          | `ip`: the Elastic IP created here. `public_ip`: the `ip` output read back from the remote state.         |
| `.terraform.lock.hcl` | Dependency lock file. It also lists `hashicorp/time`, because the same state key was used by the `terraform_backends` project, whose `time_sleep` resource needed that provider. |
| `.terraform/`         | Working directory created by `terraform init`: provider plugins and the cached backend settings.        |

## The Configuration

### `main.tf`

```hcl
data "terraform_remote_state" "s3" {
  backend = "s3"
  config = {
    bucket = "blas-terraform-backend"
    key    = "terraform.backend"
    region = "us-east-1"
  }
}

resource "aws_eip" "ip" {
  domain = "vpc"
}
```

| Argument  | Meaning                                                                                              |
| --------- | ---------------------------------------------------------------------------------------------------- |
| `backend` | The type of backend that holds the state to read. Here `s3`.                                          |
| `config`  | The same settings you would put in that backend's `backend` block: bucket, key and region of the state to read. Locking options such as `use_lockfile` are not needed because the data source only reads. |

Other optional arguments:

| Argument    | Meaning                                                                                       |
| ----------- | --------------------------------------------------------------------------------------------- |
| `workspace` | The workspace of the state to read. Default: `default`.                                       |
| `defaults`  | Fallback values for outputs that do not exist (yet) in the state, for example `defaults = { ip = null }`. |

`aws_eip` with `domain = "vpc"` allocates an Elastic IP address in the
account. It is not attached to anything.

### `outputs.tf`

```hcl
output "ip" {
  value = aws_eip.ip.public_ip
}

output "public_ip" {
  value = data.terraform_remote_state.s3.outputs.ip
}
```

- `ip` is the **producer** side. After `apply` it is saved in the state stored
  in S3.
- `public_ip` is the **consumer** side. It reads `outputs.ip` from that state
  through the data source.

### Timing: the remote state is read before apply

Terraform reads data sources during `plan`, before anything is created. So
`terraform_remote_state` returns the outputs as they were saved by the
**previous** apply:

- On the **first run**, the state in S3 has no outputs (`"outputs": {}`), so
  `outputs.ip` does not exist and `plan` fails:

  ```
  Error: Unsupported attribute

    on outputs.tf line 6, in output "public_ip":
     6:   value = data.terraform_remote_state.s3.outputs.ip
      ├────────────────
      │ data.terraform_remote_state.s3.outputs is object with no attributes

  This object does not have an attribute named "ip".
  ```

- After an apply has saved `ip` to the state, later runs can read it, and
  `public_ip` shows the same address as `ip`.

With separate producer and consumer configurations, this means: **apply the
producer first**, then the consumer.

## Prerequisites

- Terraform `1.15.9` installed (check with `terraform version`)
- AWS credentials with:
  - read/write access to `s3://blas-terraform-backend/terraform.backend` (and
    `terraform.backend.tflock`) for the backend
  - read access to the same object for the data source
  - `ec2:AllocateAddress`, `ec2:DescribeAddresses` and `ec2:ReleaseAddress`
    for the Elastic IP
- The S3 bucket `blas-terraform-backend` in `us-east-1` (see the
  `terraform_backends` project)

**Note:** this project uses the same state key (`terraform.backend`) as
`section_04/terraform_backends`. Destroy the `terraform_backends` resources
first, or change `key` in **both** `backend.tf` and the data source `config`.
Otherwise this configuration's apply would destroy the `time_sleep` resource
it finds in the shared state.

## Step-by-Step Process

### 1. Initialize

```bash
terraform init
```

### 2. First run: publish the output

The remote state does not contain `ip` yet, so the consumer output must be left
out of the first apply. Comment out the `public_ip` output in `outputs.tf`:

```hcl
# output "public_ip" {
#   value = data.terraform_remote_state.s3.outputs.ip
# }
```

Then apply:

```bash
terraform apply
```

The Elastic IP is created, and `ip` is saved to the state in S3:

```
Outputs:

ip = "x.x.x.x"
```

Check the stored output:

```bash
terraform state pull | jq .outputs
# or
aws s3 cp s3://blas-terraform-backend/terraform.backend - | jq .outputs
```

### 3. Second run: query the remote state

Uncomment `public_ip` and apply again:

```bash
terraform apply
```

No infrastructure changes. The data source reads `ip` from the remote state,
and the new output is added:

```
Changes to Outputs:
  + public_ip = "x.x.x.x"
...
Outputs:

ip        = "x.x.x.x"
public_ip = "x.x.x.x"
```

Both outputs show the same address. The first comes from the resource, the
second from querying the state in S3.

### 4. Query the data source interactively (optional)

```bash
terraform console
> data.terraform_remote_state.s3.outputs
> data.terraform_remote_state.s3.outputs.ip
```

### 5. Clean up

```bash
terraform destroy
```

An unattached Elastic IP is billed, so release it when done. The state object
in S3 remains (now without resources or outputs).

## Alternative to Step 2: `defaults`

Instead of commenting out the output on the first run, the data source can
supply a fallback value for missing outputs:

```hcl
data "terraform_remote_state" "s3" {
  backend = "s3"
  config = {
    bucket = "blas-terraform-backend"
    key    = "terraform.backend"
    region = "us-east-1"
  }

  defaults = {
    ip = "not yet published"
  }
}
```

The first apply then shows `public_ip = "not yet published"`, and later applies
show the real address.

## Key Takeaways

- `data "terraform_remote_state"` reads another state snapshot from any
  backend. `backend` and `config` describe where that state is.
- Only **root module outputs** are available, through
  `data.terraform_remote_state.<NAME>.outputs.<OUTPUT>`. Values must be
  published with `output` blocks in the producer.
- The data source is read-only and is evaluated during `plan`. It sees the
  outputs saved by the last apply, so the producer must be applied first. A
  missing output causes an `Unsupported attribute` error unless `defaults` is
  set.
- Use `workspace` to read the state of a non-default workspace.
- To read outputs, the consumer needs read access to the **whole** state
  snapshot, which can contain sensitive data. When that is a concern, publish
  the values somewhere else (for example SSM Parameter Store) and read them with
  a provider data source.
