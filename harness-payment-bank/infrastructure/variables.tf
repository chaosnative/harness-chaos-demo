# =============================================================================
# variables.tf — defaults for local use and Harness pipeline overrides
# =============================================================================
# Override any value in Harness with TF_VAR_<name>, for example:
# TF_VAR_cluster_name, TF_VAR_namespace_prefix, TF_VAR_namespace_count.
#
# AWS credentials must allow VPC, EKS, IAM roles/policies, ELB, and EBS, and
# must be able to read the network load balancer quota. This Terraform does
# not request a quota increase. An ECR-only CI user (for example
# harness-aws-ecr-prod-ci-rw) will fail on ec2:CreateVpc and iam:CreatePolicy.

# --- Cluster ---

variable "aws_region" {
  description = "AWS region for VPC and EKS. Used when aws_region_input is empty."
  type        = string
  default     = "us-east-1"
}

variable "aws_region_input" {
  description = "Optional pipeline value. Empty keeps aws_region. Set TF_VAR_aws_region_input. A blank input is valid."
  type        = string
  default     = ""

  validation {
    condition     = var.aws_region_input == "" || can(regex("^[a-z]{2}-[a-z]+-[0-9]+$", var.aws_region_input))
    error_message = "aws_region_input must be empty or an AWS region such as us-east-1."
  }
}

variable "cluster_name" {
  description = "EKS cluster name (unique in the account and region). Used when cluster_name_input is empty."
  type        = string
  default     = "hpb-eks"
}

variable "cluster_name_input" {
  description = "Optional pipeline value. Empty keeps cluster_name. Set TF_VAR_cluster_name_input. A blank input is valid."
  type        = string
  default     = ""

  validation {
    condition     = var.cluster_name_input == "" || can(regex("^[A-Za-z][A-Za-z0-9-]{0,99}$", var.cluster_name_input))
    error_message = "cluster_name_input must be empty or start with a letter and contain only letters, digits, and hyphens."
  }
}

variable "cluster_version" {
  description = "EKS Kubernetes version"
  type        = string
  default     = "1.36"
}

# --- Network ---

variable "vpc_cidr" {
  description = "VPC CIDR"
  type        = string
  default     = "10.0.0.0/16"
}

variable "private_subnet_cidrs" {
  description = "Unused. Worker nodes and load balancers run in the public subnets."
  type        = list(string)
  default     = []
}

variable "public_subnet_cidrs" {
  description = "Public /20 subnets for the EKS control plane, worker nodes, and load balancers. Order matches subnet_azs."
  type        = list(string)
  default     = ["10.0.80.0/20", "10.0.112.0/20", "10.0.128.0/20", "10.0.144.0/20"]
}

variable "subnet_azs" {
  description = "Availability zones for public_subnet_cidrs, in the same order."
  type        = list(string)
  default     = ["us-east-1a", "us-east-1b", "us-east-1c", "us-east-1d"]

  validation {
    condition     = length(var.subnet_azs) == length(var.public_subnet_cidrs)
    error_message = "subnet_azs needs one zone for each entry in public_subnet_cidrs."
  }
}

# --- Namespaces ---

variable "namespace_prefix" {
  description = "Prefix for generated namespaces"
  type        = string
  default     = "banking"
}

variable "namespace_count" {
  description = "Number of namespaces to create when namespace_count_input is empty. The POC default is 10. The cap is 50."
  type        = number
  default     = 25

  validation {
    condition     = var.namespace_count >= 1 && var.namespace_count <= 50
    error_message = "namespace_count must be between 1 and 50."
  }
}

variable "namespace_count_input" {
  description = "Optional pipeline value for the namespace count. Empty uses namespace_count. Set TF_VAR_namespace_count_input from a Harness runtime input; a blank input is valid and does not override the default."
  type        = string
  default     = ""

  validation {
    condition = (
      trimspace(var.namespace_count_input) == "" || trimspace(var.namespace_count_input) == "null"
      ) ? true : (
      tonumber(trimspace(var.namespace_count_input)) >= 1 && tonumber(trimspace(var.namespace_count_input)) <= 50
    )
    error_message = "namespace_count_input must be empty or a whole number from 1 to 50."
  }
}

# --- Application manifests ---

variable "manage_namespaces" {
  description = "true = create banking-1..N and, when deploy_apps is true, install the bank into each. false = terraform apply scales every Deployment and StatefulSet in those namespaces to 0. The namespaces, their Services, the EKS cluster, org workshop, and the Harness projects stay. Set this true again to re-apply the manifests."
  type        = bool
  default     = true
}

variable "deploy_apps" {
  description = "Whether to apply the local Kubernetes manifests in every namespace. Ignored when manage_namespaces is false."
  type        = bool
  default     = true
}

variable "manifests_path" {
  description = "Manifest directory, absolute or relative to the Terraform directory"
  type        = string
  default     = "../hpb-manifest/hpb-k8s"
}

# --- Worker nodes ---

variable "node_instance_types" {
  description = "EKS managed node group instance types. Ignored when node_instance_type is set."
  type        = list(string)
  default     = ["m5.xlarge"]
}

variable "node_instance_type" {
  description = "Optional pipeline value. One instance type, for example m5.xlarge. Empty uses node_instance_types. Set TF_VAR_node_instance_type from a Harness runtime input; a blank input is valid."
  type        = string
  default     = ""

  validation {
    condition     = var.node_instance_type == "" || can(regex("^[a-z][a-z0-9]*\\.[a-z0-9]+$", var.node_instance_type))
    error_message = "node_instance_type must be empty or an instance type such as m5.xlarge."
  }
}

variable "node_desired_size" {
  description = "Not applied. The worker node group is 40 m5.xlarge nodes (local.worker_count)."
  type        = number
  default     = 50

  validation {
    condition     = var.node_desired_size >= 1 && var.node_desired_size <= 100
    error_message = "node_desired_size must be from 1 to 100. The applied worker count is 40."
  }
}

variable "node_desired_size_input" {
  description = "Optional pipeline value. Empty, spaces, or the literal null keeps 40 worker nodes. A number is accepted only when it is 40. Set TF_VAR_node_desired_size_input."
  type        = string
  default     = ""

  validation {
    condition = (
      trimspace(var.node_desired_size_input) == "" || trimspace(var.node_desired_size_input) == "null"
      ) ? true : (
      tonumber(trimspace(var.node_desired_size_input)) >= 1 && tonumber(trimspace(var.node_desired_size_input)) <= 100
    )
    error_message = "node_desired_size_input must be empty or a whole number from 1 to 100."
  }
}

variable "node_min_size" {
  description = "Minimum worker node count. Default 1 so a pipeline desired size of 1 is legal. EKS rejects a minimum above the current desired size."
  type        = number
  default     = 1

  validation {
    condition     = var.node_min_size >= 1 && var.node_min_size <= 100
    error_message = "node_min_size must be from 1 to 100."
  }
}

variable "node_max_size" {
  description = "Maximum worker node count. The applied maximum is at least twice the namespace count, so 50 namespaces can use 100 nodes. Keep this >= node_min_size."
  type        = number
  default     = 50

  validation {
    condition     = var.node_max_size >= 1 && var.node_max_size <= 100 && var.node_max_size >= var.node_min_size
    error_message = "node_max_size must be from 1 to 100 and at least node_min_size."
  }
}

variable "node_disk_size" {
  description = "Worker root volume size in GiB. The module default of 20 fills up once every node has the bank images."
  type        = number
  default     = 50

  validation {
    condition     = var.node_disk_size >= 50 && var.node_disk_size <= 200
    error_message = "node_disk_size must be between 50 and 200 GiB."
  }
}
