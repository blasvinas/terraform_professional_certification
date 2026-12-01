# Template Files with `templatefile`

This example demonstrates how to use the
[`templatefile`](https://developer.hashicorp.com/terraform/language/functions/templatefile)
function to render a separate **template file** with values from Terraform,
and write the result to a file with the `hashicorp/local` provider.

The scenario: a configuration file must list each server with its IP address,
one per line. Instead of building the text in HCL, a template file
(`servers.tftpl`) describes the layout, and Terraform fills in the servers. The
example renders the same template twice, with the data passed in two different
ways.

## Files

| File                  | Purpose                                                                 |
| --------------------- | ----------------------------------------------------------------------- |
| `versions.tf`         | Pins the `local` provider (`hashicorp/local` `2.9.1`).                  |
| `providers.tf`        | Declares the `local` provider.                                          |
| `servers.tftpl`       | The template: loops over a map and writes one `name = ip` line per entry. |
| `main.tf`             | Renders the template twice with `templatefile()` and writes `servers1.conf` and `servers2.conf`. |
| `variables.tf`        | Declares the `servers` variable of type `map(string)`.                  |
| `terraform.tfvars`    | Sets `servers` to three server names and IP addresses.                  |
| `.terraform.lock.hcl` | Dependency lock file created by `terraform init`.                       |
| `servers1.conf`, `servers2.conf` | Created by `terraform apply`.                                |

## The Configuration

### `servers.tftpl`: the template

```text
%{for name, ip in servers ~}
${name} = ${ip}
%{endfor ~}
```

A template is plain text with two kinds of special sequences:

| Syntax        | Name           | Meaning                                                  |
| ------------- | -------------- | -------------------------------------------------------- |
| `${ ... }`    | Interpolation  | Insert the value of an expression (`${name}`, `${ip}`).  |
| `%{ ... }`    | Directive      | Control the output: `for` loops and `if` conditions.     |

- **`%{for name, ip in servers ~}`** loops over the `servers` map; `name` is
  the key and `ip` is the value.
- **`${name} = ${ip}`** is written once per entry, followed by the line break
  at the end of the line.
- **`%{endfor ~}`** ends the loop.
- **`~`** (strip marker) removes the whitespace, including the line break,
  **after** the directive. Without it, the lines that only contain directives
  would add empty lines to the result (see
  [The `~` strip marker](#the--strip-marker)).

`servers` is not a Terraform variable here; it is a name that must be provided
by the `templatefile()` call. `.tftpl` is the recommended file extension for
Terraform templates.

### `main.tf`: rendering the template

```hcl
resource "local_file" "file1" {
  content = templatefile("${path.module}/servers.tftpl", {
    servers = {
      server01 = "10.1.1.1"
      server02 = "10.1.1.2"
      server03 = "10.1.1.3"
    }
  })
  filename        = "${path.module}/servers1.conf"
  file_permission = "0644"
}

# Another way
resource "local_file" "file2" {
  content         = templatefile("${path.module}/servers.tftpl", { servers = var.servers })
  filename        = "${path.module}/servers2.conf"
  file_permission = "0644"
}
```

`templatefile(path, vars)` takes two arguments:

1. **`path`**: the template file. `path.module` is the directory that contains
   `main.tf`, so the path works no matter where Terraform is run from.
2. **`vars`**: a map of the names the template can use. Here it has one
   entry, `servers`.

The two resources show two ways to provide the data:

| Resource | Data source                                      | Output file     |
| -------- | ------------------------------------------------ | --------------- |
| `file1`  | A map written directly in the `templatefile()` call | `servers1.conf` |
| `file2`  | The `servers` variable from `terraform.tfvars`   | `servers2.conf` |

Both produce the same content. The same server data is written twice on
purpose, to compare the two approaches; in real code, the variable (`file2`)
is usually the better choice, because the data can change without editing
`main.tf`.

`file_permission = "0644"` creates the files as readable by everyone but
writable only by the owner (`-rw-r--r--`), as usual for configuration files.
Without it, `local_file` uses `0777`.

### `variables.tf` and `terraform.tfvars`

```hcl
variable "servers" {
  type        = map(string)
  description = "Servers"
}
```

```hcl
servers = {
  server01 = "10.1.1.1"
  server02 = "10.1.1.2"
  server03 = "10.1.1.3"
}
```

Terraform loads `terraform.tfvars` automatically.

## Prerequisites

- Terraform installed
- Network access to the Terraform Registry (for `terraform init`)

No cloud credentials are required. The `local` provider only writes files on the
machine running Terraform.

## Step-by-Step Process

### 1. Initialize the working directory

```bash
terraform init
```

### 2. Apply the configuration

```bash
terraform apply
```

```text
local_file.file1: Creation complete after 0s [id=ad0214d9bef98d0316342493162cce78e1689549]
local_file.file2: Creation complete after 0s [id=ad0214d9bef98d0316342493162cce78e1689549]

Apply complete! Resources: 2 added, 0 changed, 0 destroyed.
```

The `id` of a `local_file` is a hash of its content. Both resources have the
same `id`, which shows that the two files have the same content.

### 3. Check the generated files

```bash
cat servers1.conf
```

```text
server01 = 10.1.1.1
server02 = 10.1.1.2
server03 = 10.1.1.3
```

```bash
cmp servers1.conf servers2.conf && echo identical
# identical

ls -l servers*.conf
# -rw-r--r-- 1 blas blas 60 ... servers1.conf
# -rw-r--r-- 1 blas blas 60 ... servers2.conf
```

The map is looped over in **key order**, so the lines are sorted by server
name.

### 4. Try the template in the console

```bash
terraform console
```

```text
> templatefile("servers.tftpl", { servers = var.servers })
> templatefile("servers.tftpl", { servers = { web = "10.0.0.5" } })
```

### 5. Change the data

Change an IP address in `terraform.tfvars` and run `terraform plan`. Because
the content changes, Terraform replaces only `local_file.file2`; `file1` uses
its own data in `main.tf` and is not affected:

```text
  # local_file.file2 must be replaced
Plan: 1 to add, 0 to change, 1 to destroy.
```

### 6. Clean up

```bash
terraform destroy
```

This deletes `servers1.conf` and `servers2.conf`.

## The `~` Strip Marker

Each line of the template that contains a directive also ends with a line
break. The `~` removes it. These are the exact strings produced (shown with
`jsonencode()`, where `\n` is a line break):

| Template                                                    | Result                                                          |
| ----------------------------------------------------------- | --------------------------------------------------------------- |
| With `~` (this example): `%{for ... ~}` / `%{endfor ~}`     | `"server01 = 10.1.1.1\nserver02 = 10.1.1.2\nserver03 = 10.1.1.3\n"` |
| Without `~`: `%{for ...}` / `%{endfor}`                     | `"\nserver01 = 10.1.1.1\n\nserver02 = 10.1.1.2\n\nserver03 = 10.1.1.3\n\n"` |

Without the strip markers, every server line is followed by an empty line.

A `~` can be placed at the **start** of a directive (`%{~ for ...}`) to remove
whitespace **before** it, or at the **end** (`%{for ... ~}`) to remove
whitespace **after** it.

## More Template Features

### Conditions with `%{if}`

```text
%{for name, ip in servers ~}
%{if name != "server02"}${name} = ${ip}
%{endif ~}
%{endfor ~}
```

This skips `server02` and produces:

```text
server01 = 10.1.1.1
server03 = 10.1.1.3
```

### Escaping

To write a literal `${` or `%{` in a template, double the first character:
`$${` and `%%{` (see the [`escape_sequences`](../escape_sequences/README.md)
example).

### Missing variables

Every name used in the template must be passed in `vars`:

```text
> templatefile("servers.tftpl", {})
Error: Invalid function argument
Invalid value for "vars" parameter: vars map does not contain key "servers",
referenced at servers.tftpl:1,19-26.
```

An empty map (`{ servers = {} }`) is valid and renders an empty string.

## `templatefile` vs. Inline Templates

The same syntax also works inside any Terraform string or heredoc. This gives
exactly the same result as `servers.tftpl`:

```hcl
content = <<EOT
%{for name, ip in var.servers~}
${name} = ${ip}
%{endfor~}
EOT
```

Use the standard `<<EOT` heredoc here, not the indented `<<-EOT`. When tested
with `<<-EOT` and indented lines, the strip markers interfered with the
indentation removal, and the result kept leading spaces
(`"    server01 = 10.1.1.1\n    server02 = ..."`).

A separate `.tftpl` file avoids these problems and is easier to read and
maintain for longer content, such as configuration files, scripts or
`user_data`.

## Key Takeaways

- `templatefile(path, vars)` reads a template file and fills it in with the
  values in `vars`.
- Use `${ ... }` to insert values and `%{ ... }` for `for` loops and `if`
  conditions.
- Every name used in the template must be passed in `vars`; Terraform
  variables are not visible unless you pass them.
- Use the `~` strip marker to remove unwanted line breaks around directives.
- Use `path.module` to build paths to files that belong to the configuration.
- Keep longer text in `.tftpl` files instead of large strings in HCL.
