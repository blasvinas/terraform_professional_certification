# Creating Resources from a CSV File with `csvdecode`

This example demonstrates how to use the
[`csvdecode`](https://developer.hashicorp.com/terraform/language/functions/csvdecode)
and [`file`](https://developer.hashicorp.com/terraform/language/functions/file)
functions to read data from a CSV file, and then create one EC2 instance per
row with `for_each`.

The scenario: the list of servers is kept in a spreadsheet-friendly file,
`servers.csv`. Each row has a server name, an instance type and an AMI. Adding
a row to the file adds a server; no Terraform code needs to change.

## Files

| File                  | Purpose                                                              |
| --------------------- | -------------------------------------------------------------------- |
| `versions.tf`         | Pins the AWS provider (`hashicorp/aws` `6.74.0`).                    |
| `providers.tf`        | Configures the AWS provider for the `us-east-1` region.              |
| `servers.csv`         | The server data: one row per server.                                 |
| `main.tf`             | Reads the CSV into a local value and creates one instance per row.   |
| `.terraform.lock.hcl` | Dependency lock file created by `terraform init`.                    |

## The Configuration

### `servers.csv`

```text
name,type,ami
server01,t3.micro,ami-000d209a4fc9822c4
server02,t3.small,ami-02771ddfb8e749b97
server03,t3.large,ami-01126d0bab29817a7
```

- The **first line is the header**. Its column names become the attribute
  names (`name`, `type`, `ami`).
- Every following line is one server.

| `name`     | `type`     | `ami`                   | Image                         |
| ---------- | ---------- | ----------------------- | ----------------------------- |
| `server01` | `t3.micro` | `ami-000d209a4fc9822c4` | Amazon Linux 2023 (kernel 6.18) |
| `server02` | `t3.small` | `ami-02771ddfb8e749b97` | Amazon Linux 2023 (kernel 6.1)  |
| `server03` | `t3.large` | `ami-01126d0bab29817a7` | RHEL 10.2                       |

### `main.tf`

```hcl
locals {
  instances = csvdecode(file("${path.module}/servers.csv"))
}

resource "aws_instance" "server" {
  for_each      = { for row in local.instances : row.name => row }
  ami           = each.value.ami
  instance_type = each.value.type

  tags = {
    Name = each.value.name
  }
}
```

It works in three steps:

#### 1. `file("${path.module}/servers.csv")` reads the file

`file()` returns the whole content of the file as a single string.

`path.module` is the directory that contains `main.tf`. Using it makes the
path independent of the directory Terraform is run from, so the code also
works with `terraform -chdir=...` or when used as a module. A plain
`file("servers.csv")` is resolved from the current working directory instead.

#### 2. `csvdecode(...)` turns the string into a list of objects

Each row becomes an object whose attributes are named after the header:

```text
> local.instances
tolist([
  {
    "ami" = "ami-000d209a4fc9822c4"
    "name" = "server01"
    "type" = "t3.micro"
  },
  {
    "ami" = "ami-02771ddfb8e749b97"
    "name" = "server02"
    "type" = "t3.small"
  },
  {
    "ami" = "ami-01126d0bab29817a7"
    "name" = "server03"
    "type" = "t3.large"
  },
])
```

Its type is `list(object({ ami: string, name: string, type: string }))`.

#### 3. A `for` expression turns the list into a map for `for_each`

`for_each` does not accept a list, so the list is converted into a map keyed
by server name:

```hcl
{ for row in local.instances : row.name => row }
```

- `row` is one row's object.
- `row.name => row` uses the `name` column as the map key, and the whole row
  as the value.
- The row index is not needed, so only one name (`row`) is used. With two
  names (`for i, row in ...`), the first one would be the index.

```text
{
  "server01" = { ami = "ami-000d209a4fc9822c4", name = "server01", type = "t3.micro" }
  "server02" = { ami = "ami-02771ddfb8e749b97", name = "server02", type = "t3.small" }
  "server03" = { ami = "ami-01126d0bab29817a7", name = "server03", type = "t3.large" }
}
```

Inside the resource, `each.value` is the row, so every argument comes from a
CSV column:

| Argument        | Expression        | CSV column |
| --------------- | ----------------- | ---------- |
| `ami`           | `each.value.ami`  | `ami`      |
| `instance_type` | `each.value.type` | `type`     |
| `tags.Name`     | `each.value.name` | `name`     |

`each.key` is also the server name, because the map is keyed by `row.name`.
So `Name = each.key` would give the same result; `each.value.name` makes it
clear that the tag comes from the `name` column.

## How `csvdecode` Works

These results were tested in `terraform console`:

| Input                                      | Result                                              |
| ------------------------------------------ | --------------------------------------------------- |
| `csvdecode("a,b\n1,true\n")`               | `[{a = "1", b = "true"}]`: **all values are strings** |
| `csvdecode("name,desc\nweb,\"has, comma\"\n")` | `[{desc = "has, comma", name = "web"}]`: quotes allow commas in a value |
| `csvdecode("a,b\n")`                       | `[]`: a header with no rows gives an empty list     |
| `csvdecode("a,b\n1,2,3\n")`                | **Error**: `CSV parse error on line 2: wrong number of fields.` |

- The header row is required; it defines the attribute names.
- Every row must have the same number of fields as the header.
- Values are not trimmed: spaces before or after a value are kept.
- Numbers and booleans stay strings. Convert them when needed, for example
  `tonumber(each.value.count)`.

## Prerequisites

- Terraform installed
- An AWS account with credentials configured (for example `aws configure`, or
  the `AWS_PROFILE` / `AWS_ACCESS_KEY_ID` + `AWS_SECRET_ACCESS_KEY` environment
  variables)
- A default VPC in `us-east-1` (no subnet is set, so AWS uses the default VPC)

> **Cost:** this example launches **three** real EC2 instances, including a
> `t3.large` running RHEL (which also has a license fee). Destroy them when you
> are done.

## Step-by-Step Process

### 1. Initialize the working directory

```bash
terraform init
```

### 2. Inspect the decoded data

```bash
terraform console
```

```text
> local.instances
> local.instances[0].name
> { for row in local.instances : row.name => row }
```

### 3. Review the plan

```bash
terraform plan
```

One instance per CSV row, each with its own AMI and type:

```text
  # aws_instance.server["server01"] will be created
      + ami           = "ami-000d209a4fc9822c4"
      + instance_type = "t3.micro"
      + tags          = { "Name" = "server01" }
  # aws_instance.server["server02"] will be created
      + ami           = "ami-02771ddfb8e749b97"
      + instance_type = "t3.small"
      + tags          = { "Name" = "server02" }
  # aws_instance.server["server03"] will be created
      + ami           = "ami-01126d0bab29817a7"
      + instance_type = "t3.large"
      + tags          = { "Name" = "server03" }

Plan: 3 to add, 0 to change, 0 to destroy.
```

### 4. Apply and clean up

```bash
terraform apply
terraform state list
terraform destroy
```

### 5. Add or remove servers

Add a row to `servers.csv` and run `terraform plan`: only the new server is
planned. Remove a row, and only that server is destroyed. Because the
instances are keyed by `name`, the order of the rows does not matter.

## Notes

- **Watch out for extra spaces.** `csvdecode` keeps spaces exactly as they are
  in the file. A space after a value, such as `ami-01126d0bab29817a7 `, is not
  caught by `terraform plan`, but AWS rejects it at apply time:

  ```text
  $ aws ec2 describe-images --image-ids "ami-01126d0bab29817a7 "
  An error occurred (InvalidAMIID.Malformed) when calling the DescribeImages
  operation: Invalid id: "ami-01126d0bab29817a7 "
  ```

  Keep the file clean (for example, with an editor that removes trailing
  spaces), or make the code robust with `ami = trimspace(each.value.ami)`.
- **`name` must be unique.** Two rows with the same `name` would produce a
  duplicate map key and an error.

## Key Takeaways

- `file()` reads a file as a string; `csvdecode()` turns CSV text into a list
  of objects, using the header row as attribute names.
- All CSV values are strings, and spaces are kept as they are.
- Convert the list to a map with a `for` expression to use it with `for_each`.
- Keeping data in a CSV file lets you add or remove resources without changing
  the Terraform code.
- Check the data carefully: errors in the CSV (such as extra spaces) are only
  found by the cloud provider at apply time.
