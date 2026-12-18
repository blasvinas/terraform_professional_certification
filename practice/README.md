# Terraform Practice

Index of the practice projects and their documentation.

## Projects

| Section | Project | Description | Documentation |
| --- | --- | --- | --- |
| Section 02 | `input` | Demonstrates how Terraform fails when a required input variable is not provided. | [README.md](section_02/input/README.md) |
| Section 02 | `nocolor` | Demonstrates how to remove ANSI color codes from Terraform command output. | [README.md](section_02/nocolor/README.md) |
| Section 02 | `plugin_caching` | Demonstrates how Terraform reuses provider packages from a local plugin cache. | [README.md](section_02/plugin_caching/README.md) |
| Section 02 | `mirror` | Demonstrates how to create and use a local filesystem mirror for Terraform providers. | [README.md](section_02/mirror/README.md) |
| Section 02 | `tf_automation` | Demonstrates the effect of the `TF_IN_AUTOMATION` environment variable when running Terraform. | [README.md](section_02/tf_automation/README.md) |
| Section 02 | `import` | Demonstrates how to import an existing AWS resource using the `import` block. | [README.md](section_02/import/README.md) |
| Section 02 | `target` | Demonstrates how to limit a Terraform operation to specific resources using `--target`. | [README.md](section_02/target/README.md) |
| Section 02 | `move` | Demonstrates how to rename a resource without recreating it using the `moved` block. | [README.md](section_02/move/README.md) |
| Section 02 | `random` | Demonstrates how to generate a random integer with the `random` provider and expose it as an output. | [README.md](section_02/random/README.md) |
| Section 03 | `escape_sequences` | Demonstrates how to use string escape sequences in Terraform. | [README.md](section_03/escape_sequences/README.md) |
| Section 03 | `heredoc` | Demonstrates multi-line strings with standard (`<<EOT`) and indented (`<<-EOT`) heredoc syntax. | [README.md](section_03/heredoc/README.md) |
| Section 03 | `jason` | Demonstrates converting between Terraform values and JSON with `jsonencode` and `jsondecode`. | [README.md](section_03/jason/README.md) |
| Section 03 | `data_sources` | Demonstrates using the `aws_ami` data source to look up the latest RHEL 10.2 x86_64 AMI for an EC2 instance, with `ignore_changes` to avoid replacement when new AMIs are published. | [README.md](section_03/data_sources/README.md) |
| Section 03 | `input_variable_validation` | Demonstrates custom `validation` blocks on input variables using `length()`, `contains()`, `can()`/`regex()`, and `substr()`. | [README.md](section_03/input_variable_validation/README.md) |
| Section 03 | `pre_post_conditions` | Demonstrates `precondition` and `postcondition` blocks in a resource `lifecycle` to check an EC2 instance's type and region. | [README.md](section_03/pre_post_conditions/README.md) |
| Section 03 | `check_block` | Demonstrates a `check` block with a scoped `http` data source and an `assert` that warns (without failing) when a website is down. | [README.md](section_03/check_block/README.md) |
| Section 03 | `sensitive_parameter` | Demonstrates hiding secrets with sensitive variables, sensitive outputs, and the `local_sensitive_file` resource. | [README.md](section_03/sensitive_parameter/README.md) |
| Section 03 | `ignore_changes` | Demonstrates `lifecycle { ignore_changes }` to keep tags added outside of Terraform from being removed on an EC2 instance. | [README.md](section_03/ignore_changes/README.md) |
| Section 03 | `create_before_destroy` | Demonstrates `lifecycle { create_before_destroy }` to create a replacement EC2 instance before destroying the old one. | [README.md](section_03/create_before_destroy/README.md) |
| Section 03 | `prevent_destroy` | Demonstrates `lifecycle { prevent_destroy }` to block plans that would destroy or replace an EC2 instance. | [README.md](section_03/prevent_destroy/README.md) |
| Section 03 | `data_type_list` | Demonstrates a `list(string)` input variable set in `terraform.tfvars` and returned as an output. | [README.md](section_03/data_type_list/README.md) |
| Section 03 | `data_type_map` | Demonstrates a `map` input variable set in `terraform.tfvars`, returned as an output, and used with map functions. | [README.md](section_03/data_type_map/README.md) |
| Section 03 | `data_type_object` | Demonstrates an `object` input variable with typed attributes, set in `terraform.tfvars` and returned as an output. | [README.md](section_03/data_type_object/README.md) |
| Section 03 | `nesting_types` | Demonstrates nested types: a `list(object({...}))` variable whose objects contain a string, a list and a map. | [README.md](section_03/nesting_types/README.md) |
| Section 03 | `count` | Demonstrates the `count` meta-argument and `count.index` to create three EC2 instances from one resource block. | [README.md](section_03/count/README.md) |
| Section 03 | `data_type_set` | Demonstrates a `set(string)` input variable that removes duplicate values, returned as an output and used with set functions. | [README.md](section_03/data_type_set/README.md) |
| Section 03 | `for_each` | Demonstrates the `for_each` meta-argument with a set of names and with a map of objects to create EC2 instances keyed by name. | [README.md](section_03/for_each/README.md) |
| Section 03 | `conditional_expressions` | Demonstrates a conditional expression (`condition ? a : b`) that picks an EC2 instance type based on the environment. | [README.md](section_03/conditional_expressions/README.md) |
| Section 03 | `for_expressions` | Demonstrates `for` expressions that transform, index, filter and convert a list, and loop over a map. | [README.md](section_03/for_expressions/README.md) |
| Section 03 | `csvdecode` | Demonstrates reading `servers.csv` with `file()` and `csvdecode()` and creating one EC2 instance per row with `for_each`. | [README.md](section_03/csvdecode/README.md) |
| Section 03 | `for_nested_expressions` | Demonstrates a nested `for` expression that combines every element of two lists into a list of lists. | [README.md](section_03/for_nested_expressions/README.md) |
| Section 03 | `flatten_distinct` | Demonstrates combining a map of lists into one list of unique values with a `for` expression, `flatten()` and `distinct()`. | [README.md](section_03/flatten_distinct/README.md) |
| Section 03 | `templates` | Demonstrates rendering a `.tftpl` template file with `templatefile()`, a `for` directive and `~` strip markers, and writing the result with `local_file`. | [README.md](section_03/templates/README.md) |
| Section 04 | `terraform_settings` | Demonstrates the `terraform` block: pinning the Terraform CLI with `required_version` and the AWS provider with `required_providers`, plus the dependency lock file. | [README.md](section_04/terraform_settings/README.md) |
| Section 04 | `terraform_backends` | Demonstrates using a remote backend: storing Terraform state in Amazon S3 with the `s3` backend instead of a local `terraform.tfstate`, including state migration and S3-native locking (`use_lockfile`). | [README.md](section_04/terraform_backends/README.md) |
| Section 04 | `remote_state_data_source` | Demonstrates querying remote state with the `terraform_remote_state` data source: reading an Elastic IP output from the state stored in S3. | [README.md](section_04/remote_state_data_source/README.md) |
| Section 04 | `tests` | Demonstrates testing a configuration with `terraform test`: a `.tftest.hcl` file with a `plan` run block and an `assert` on an S3 bucket name length. | [README.md](section_04/tests/README.md) |
| Section 05 | `modules/ec2` | A reusable module that creates an EC2 instance from `ami`, `instance_type` and `instance_name` inputs and outputs its public IP. | [README.md](section_05/modules/ec2/README.md) |
| Section 05 | `using_ec2_module` | Demonstrates calling the local `modules/ec2` module from a root module with a relative `source`, passing inputs and re-exporting its `public_ip` output. | [README.md](section_05/using_ec2_module/README.md) |
| Section 05 | `modules/s3` | A reusable module that creates an S3 bucket from a `bucket_name` input and outputs its regional domain name. | [README.md](section_05/modules/s3/README.md) |
| Section 05 | `refactor_s3_to_module` | Demonstrates moving an existing S3 bucket from a root module resource into the `modules/s3` module with a `moved` block, without destroying and recreating it. | [README.md](section_05/refactor_s3_to_module/README.md) |
| Section 05 | `multiple_providers` | Demonstrates multiple `aws` provider configurations with `alias` and passing them to a module with `providers` and `configuration_aliases`, creating security groups in two regions. | [README.md](section_05/multiple_providers/README.md) |
| Section 05 | `refactor_count` | Demonstrates replacing two `aws_instance` blocks with one `count` block, using `moved` blocks to keep the existing instances instead of recreating them. | [README.md](section_05/refactor_count/README.md) |
| Section 05 | `refactor_for_each` | Demonstrates replacing two `aws_instance` blocks with one `for_each` block over a map variable, using `moved` blocks to keep the existing instances under their map keys. | [README.md](section_05/refactor_for_each/README.md) |
| Section 05 | `one_to_modules` | Demonstrates refactoring an IAM user and a security group from root module resources into the local `user` and `sg` modules with `moved` blocks, without recreating them. | [README.md](section_05/one_to_modules/README.md) |
| Section 06 | `provider_config_credentials` | Demonstrates configuring the `aws` provider to read region and credentials from custom AWS shared files with `shared_config_files` and `shared_credentials_files`, creating a security group. | [README.md](section_06/provider_config_credentials/README.md) |
| Section 06 | `profiles` | Demonstrates selecting a named AWS profile with the provider `profile` argument, including AWS CLI commands to create and check the profile, so the security group uses the profile's credentials and region. | [README.md](section_06/profiles/README.md) |
| Section 06 | `multiple_providers` | Demonstrates several `aws` provider configurations in one root module with `alias`, creating security groups in two regions with `provider = aws.<ALIAS>`. | [README.md](section_06/multiple_providers/README.md) |
| Section 06 | `default_tags` | Demonstrates the `aws` provider `default_tags` block, which tags every taggable resource, and how a resource `tags` value overrides a default tag with the same key (`tags` vs `tags_all`). | [README.md](section_06/default_tags/README.md) |
| Section 06 | `assume_role` | Demonstrates the `aws` provider `assume_role` block: a low-privilege user profile assumes an IAM role to create a security group, with AWS CLI steps to create the role, allow the user to assume it, and configure the CLI profile. | [README.md](section_06/assume_role/README.md) |
| Section 07 | `hcp-test-cli` | Demonstrates the HCP Terraform CLI-driven workflow: a `cloud` block maps the configuration to the `test-cli` workspace, `terraform login` authenticates, and plan/apply run remotely with AWS credentials from a variable set. | [README.md](section_07/hcp-test-cli/README.md) |
| Section 08 | `data_source_caller_identity` | Demonstrates the `aws_caller_identity` data source, which returns the account ID, ARN and user ID of the credentials the `aws` provider uses, shown as an output. | [README.md](section_08/data_source_caller_identity/README.md) |
| Section 08 | `data_source_subnet_subnets` | Demonstrates the `aws_subnets` data source to find subnet IDs by tag filter, and the `aws_subnet` data source to read all attributes of the first match. | [README.md](section_08/data_source_subnet_subnets/README.md) |
| Section 08 | `iam_user` | Demonstrates creating an IAM user with a generated console password (`aws_iam_user_login_profile`) and an access key (`aws_iam_access_key`), and how their sensitive values appear in plans, outputs and the state. | [README.md](section_08/iam_user/README.md) |
| Section 08 | `roles_policies` | Demonstrates creating customer managed IAM policies with `jsonencode()` and with the `aws_iam_policy_document` data source, an IAM role with an EC2 trust policy, and attaching a policy to a user and to a role. | [README.md](section_08/roles_policies/README.md) |
| Section 08 | `launch_template` | Demonstrates creating a versioned EC2 launch template with `aws_launch_template` from variables (name, instance type, AMI), and how to use it with instances and Auto Scaling groups. | [README.md](section_08/launch_template/README.md) |
| Section 08 | `autoscaling_group` | Demonstrates an EC2 Auto Scaling group (`aws_autoscaling_group`) that launches instances from a launch template across two availability zones, with min, desired and max capacity. | [README.md](section_08/autoscaling_group/README.md) |
| Section 08 | `s3_bucket` | Demonstrates creating an S3 bucket and attaching a bucket policy built with `aws_iam_policy_document` and the account ID from `aws_caller_identity`. | [README.md](section_08/s3_bucket/README.md) |

Add each new project README to this table as practice examples are created.
