# =============================================================================
# variables.tf — names and knobs for a single harness-resources apply
# =============================================================================
# Override any value with TF_VAR_<name>. Leave unset to keep workshop defaults.
#
# Terraform language in this folder is only main.tf + this file.
#
# What this root creates (one terraform apply):
#   1. Organization workshop
#   2. Org ChaosHub + experiment templates (create_org_chaos_templates)
#   3. One Harness project per namespace: banking-N → project team_N / team-N
#   4. Account-scoped delegate token + Kubernetes delegate on the EKS cluster
#   5. Per project: K8s connector, Prometheus, environment, infra, discovery, chaos v2
#   6. Per project: import chaos experiment from a hub template (if identities are set)
#
# PAT (HARNESS_PLATFORM_API_KEY) must be issued in the same account as account_id.
#
# Prerequisites: infrastructure/ already applied; HARNESS_ACCOUNT_ID,
# HARNESS_PLATFORM_API_KEY, TF_VAR_account_id, aws, helm, kubectl.

# --- Harness account / API ---

variable "account_id" {
  description = "Harness account ID where the org is created. Used when account_id_input is empty. Must match the account that issued HARNESS_PLATFORM_API_KEY."
  type        = string
  default     = "cTU1lRSWS2SSRV9phKvuOA"
}

variable "account_id_input" {
  description = "Optional pipeline value. Empty keeps account_id. Set TF_VAR_account_id_input. A blank input is valid. The PAT secret must be issued in this same account."
  type        = string
  default     = ""

  validation {
    condition     = var.account_id_input == "" || can(regex("^[A-Za-z0-9_-]{10,64}$", var.account_id_input))
    error_message = "account_id_input must be empty or a Harness account id."
  }
}

variable "harness_gateway_endpoint" {
  description = "Harness NG API gateway (provider). Not the delegate manager URL."
  type        = string
  default     = "https://app.harness.io/gateway"
}

# Cluster-specific, and NOT the same value as harness_gateway_endpoint — the NG
# gateway routes by account id in the path so plain app.harness.io works there,
# while the delegate hits the legacy manager API which does not. This account
# lives on the "gratis" cluster: the UI is served from app.harness.io but the
# delegate must use the /gratis suffix. Plain https://app.harness.io returns
# 401 ACCOUNT_DOES_NOT_EXIST on every delegate call, so the delegate never
# registers and no delegate task (including the discovery collector install)
# ever runs. Value taken verbatim from the install command on
# /account/<acct>/module/chaos/settings/delegates/list.
variable "manager_endpoint" {
  description = "Delegate manager URL for this account's Harness cluster, including any /gratis suffix. Used when manager_endpoint_input is empty. Copy managerEndpoint from Account Settings → Delegates."
  type        = string
  default     = "https://app.harness.io/gratis"

  validation {
    condition     = can(regex("^https://", var.manager_endpoint)) && !can(regex("/gateway/?$", var.manager_endpoint))
    error_message = "manager_endpoint must be an https:// URL and must not end in /gateway. That value belongs in harness_gateway_endpoint."
  }
}

variable "manager_endpoint_input" {
  description = "Optional pipeline value. Empty keeps manager_endpoint. Set TF_VAR_manager_endpoint_input. A blank input is valid. Required to change when the account is not on the gratis cluster."
  type        = string
  default     = ""

  validation {
    condition = (
      var.manager_endpoint_input == "" ||
      (can(regex("^https://", var.manager_endpoint_input)) && !can(regex("/gateway/?$", var.manager_endpoint_input)))
    )
    error_message = "manager_endpoint_input must be empty or an https:// URL that does not end in /gateway."
  }
}

# --- Shared naming ---

variable "resource_prefix" {
  description = "Prefix baked into generated connector, delegate, discovery, and chaos names when those variables are left empty."
  type        = string
  default     = "hpb"
}

variable "tags" {
  description = "Harness tags as key:value strings"
  type        = list(string)
  default     = ["workshop:true", "project:hpb", "managedby:terraform"]
}

# --- Organization ---

variable "org_id" {
  description = "Organization identifier. Used when org_id_input is empty. The hub Harness creates is custom-hub-<org_id>."
  type        = string
  default     = "workshop"

  validation {
    condition     = can(regex("^[a-zA-Z][a-zA-Z0-9_]*$", var.org_id))
    error_message = "org_id must start with a letter and contain only letters, digits, and underscores."
  }
}

variable "org_id_input" {
  description = "Optional pipeline value. Empty keeps org_id. Set TF_VAR_org_id_input. A blank input is valid. Do not set chaos_hub_identity; the hub name follows this org."
  type        = string
  default     = ""

  validation {
    condition     = var.org_id_input == "" || can(regex("^[a-zA-Z][a-zA-Z0-9_]*$", var.org_id_input))
    error_message = "org_id_input must be empty or start with a letter and contain only letters, digits, and underscores."
  }
}

variable "org_name" {
  description = "Organization display name. Empty = use org_id."
  type        = string
  default     = ""
}

variable "org_description" {
  type    = string
  default = "Chaos engineering workshop organization for Harness Payment Bank"
}

variable "create_organization" {
  description = "true = Terraform creates and updates org workshop. The org has prevent_destroy, so terraform destroy of this root is rejected and workshop is not deleted. Do not set create_organization=false after the org is already in state; that plans a destroy, and prevent_destroy fails the plan."
  type        = bool
  default     = true
}

variable "manage_team_projects" {
  description = "Retained so existing tfvars still parse. Ignored: projects are always kept. harness_platform_project has prevent_destroy, so terraform destroy does not delete team projects. Scale the banking namespaces down from infrastructure/ with manage_namespaces=false."
  type        = bool
  default     = true
}

variable "probe_bearer_token" {
  description = "Hardcoded onto AUTH_CREDENTIALS / AUTH_TOKEN like PnC. Prometheus connector stays a probe <+input> picker."
  type        = string
  default     = ""
  sensitive   = true
}

# --- Target cluster / namespaces ---

variable "aws_region" {
  description = "AWS region of the EKS cluster. Used when aws_region_input is empty. Must match infrastructure."
  type        = string
  default     = "us-east-1"
}

variable "aws_region_input" {
  description = "Optional pipeline value. Empty keeps aws_region. Set the same TF_VAR_aws_region_input as stage 1. A blank input is valid."
  type        = string
  default     = ""

  validation {
    condition     = var.aws_region_input == "" || can(regex("^[a-z]{2}-[a-z]+-[0-9]+$", var.aws_region_input))
    error_message = "aws_region_input must be empty or an AWS region such as us-east-1."
  }
}

variable "cluster_name" {
  description = "EKS cluster name. Empty = infrastructure remote-state output cluster_name."
  type        = string
  default     = ""
}

variable "namespaces" {
  description = "Kubernetes namespaces / workshop projects. Empty = infrastructure remote-state output namespaces."
  type        = list(string)
  default     = []
}

variable "namespace_prefix" {
  description = "Prefix used when namespaces is passed explicitly and a name has no numeric suffix. The plan does not generate namespaces from this prefix."
  type        = string
  default     = "banking"
}

variable "namespace_count" {
  description = "Unused when infrastructure state lists namespaces, which is the normal path. The plan fails when that output is missing instead of generating banking-N from this count. Cap is 15, matching infrastructure/."
  type        = number
  default     = 10

  validation {
    condition     = var.namespace_count >= 1 && var.namespace_count <= 15
    error_message = "namespace_count must be between 1 and 15."
  }
}

# --- Projects (one per namespace) ---

variable "project_identifier_prefix" {
  description = "Harness project identifier is <prefix>_<index>. Default team → team_1 for namespace banking-1."
  type        = string
  default     = "team"
}

variable "project_name_prefix" {
  description = "Harness project display name is <prefix>-<index>. Default team → team-1 for namespace banking-1."
  type        = string
  default     = "team"
}

variable "project_color" {
  type    = string
  default = "#0063F7"
}

variable "project_overrides" {
  description = "Per-namespace project identifier/name. Keys must match Kubernetes namespace names."
  type = map(object({
    identifier = optional(string)
    name       = optional(string)
  }))
  default = {}
}

# --- Delegate ---

variable "delegate_name" {
  description = "Delegate name and selector. Empty = <resource_prefix>-workshop-delegate"
  type        = string
  default     = "hpb-workshop-delegate"
}

variable "delegate_namespace" {
  type    = string
  default = "harness-delegate-ng"
}

variable "delegate_token_name" {
  description = "Empty = <resource_prefix>-workshop-delegate-token"
  type        = string
  default     = ""
}

variable "delegate_replicas" {
  type    = number
  default = 1
}

# Pinned to the image in the UI install command that registered successfully.
# Empty = let the chart pick its default, which may lag the account's cluster.
variable "delegate_docker_image" {
  description = "delegateDockerImage for the Helm chart. Empty uses the chart default. Pinned by default so every team gets the image proven to register."
  type        = string
  default     = "us-docker.pkg.dev/gar-prod-setup/harness-public/harness/delegate:26.08.89804"
}

# Escape hatch only. Keep true for a pipeline-driven workshop: Terraform must
# own the delegate for the setup to be reproducible across all N teams.
# WARNING: flipping this to false while helm_release.delegate is already in
# state makes Terraform plan a destroy, i.e. helm uninstall on a live delegate.
# It requires `terraform state rm helm_release.delegate` first, which a
# TerraformApply step cannot do — so only use false for local runs.
variable "manage_delegate" {
  description = "true = Terraform installs and owns the delegate Helm release (required for pipeline-driven runs). false = reuse a delegate installed outside Terraform and only check readiness; needs a manual state rm first."
  type        = bool
  default     = true
}

# The chart's delegateToken value wants the BASE64 form, which is exactly what
# harness_platform_delegatetoken.value already returns ("Value of the delegate
# token. Encoded in base64." per the provider schema). The working install
# command passes that base64 string through untouched, so base64decode() here
# would hand the delegate a token the manager cannot match. Keep this false.
variable "decode_delegate_token" {
  description = "false = pass harness_platform_delegatetoken.value straight through, matching the base64 delegateToken in the UI install command. true base64-decodes it and registration fails."
  type        = bool
  default     = false
}

variable "delegate_register_wait" {
  description = "Fixed extra wait after pods are Ready (Harness still marking CONNECTED). Prefer the poller; this is a small buffer after success."
  type        = string
  default     = "15s"
}

variable "delegate_helm_timeout" {
  description = "Helm wait timeout in seconds for the workshop delegate release."
  type        = number
  default     = 1200
}

variable "apply_retries" {
  description = "Retries for delegate-ready poll and chaos install_command. Pipeline should also re-run terraform apply on stage failure (do not destroy)."
  type        = number
  default     = 8

  validation {
    condition     = var.apply_retries >= 1 && var.apply_retries <= 30
    error_message = "apply_retries must be between 1 and 30."
  }
}

variable "apply_retry_interval" {
  description = "Seconds between retries."
  type        = number
  default     = 20

  validation {
    condition     = var.apply_retry_interval >= 5 && var.apply_retry_interval <= 120
    error_message = "apply_retry_interval must be between 5 and 120."
  }
}

# --- Per-project K8s connector; optional org AWS ---

variable "k8s_connector_id" {
  description = "Kubernetes connector identifier in each project (same id, different project). Empty = <resource_prefix>_eks. Infra refs this id (not org.<id>)."
  type        = string
  default     = ""
}

variable "k8s_connector_name" {
  description = "Empty = k8s_connector_id"
  type        = string
  default     = ""
}

variable "create_aws_connector" {
  type    = bool
  default = true
}

variable "aws_connector_id" {
  description = "Empty = <resource_prefix>_aws"
  type        = string
  default     = ""
}

variable "aws_connector_name" {
  description = "Empty = aws_connector_id"
  type        = string
  default     = ""
}

variable "create_prometheus_connectors" {
  description = "Create one project-level Prometheus connector per team. URLs are http://prometheus.<namespace>.svc:80 so they cannot be a single org connector."
  type        = bool
  default     = true
}

variable "prometheus_connector_id_prefix" {
  description = "Identifier becomes <prefix>_<project_id> (e.g. hpb_prometheus_team_1). Display name is hpb-prometheus-team-1. Empty = <resource_prefix>_prometheus"
  type        = string
  default     = ""
}

variable "prometheus_connector_name_prefix" {
  description = "Display name becomes <prefix>-<project_name> (e.g. hpb-prometheus-team-1). Empty = <resource_prefix>-prometheus"
  type        = string
  default     = ""
}

variable "prometheus_port" {
  type    = number
  default = 80
}

# --- Per-project environment / infra ---

variable "environment_id" {
  description = "Empty = resource_prefix"
  type        = string
  default     = ""
}

variable "environment_name" {
  description = "Empty = environment_id"
  type        = string
  default     = ""
}

variable "environment_type" {
  type    = string
  default = "PreProduction"

  validation {
    condition     = contains(["PreProduction", "Production"], var.environment_type)
    error_message = "environment_type must be PreProduction or Production."
  }
}

# Stem only — each project appends its namespace index (hpbk8s1, hpbk8s2, ...).
# Do not set this to a value you expect to see verbatim in the UI.
variable "infra_id" {
  description = "CD infrastructure identifier and Chaos event-watcher Helm stem. Harness forbids hyphens; Helm forbids underscores. Empty = <resource_prefix without hyphens>k8s (hpbk8s)."
  type        = string
  default     = ""

  validation {
    condition     = var.infra_id == "" || can(regex("^[a-z][a-z0-9]{0,127}$", var.infra_id))
    error_message = "infra_id must be lowercase letters and digits only (no hyphen, no underscore) so it is valid for both Harness and Helm."
  }
}

variable "infra_name" {
  description = "Empty = infra_id"
  type        = string
  default     = ""
}

# --- Discovery / chaos ---

variable "discovery_agent_name_prefix" {
  description = "Name becomes <prefix>-<project name> (hpb-discovery-team-1). Empty = <resource_prefix>-discovery. Do not name the agent after the K8s namespace; PnC uses DA-banking-1 while the Namespace dropdown lists banking-1."
  type        = string
  default     = ""
}

# Kept only so an existing TF_VAR_discovery_installation_type on the pipeline
# step does not warn about an undeclared variable. It is no longer wired to the
# agent: the provider never sends installation_type on create/update.
variable "discovery_installation_type" {
  description = "Unused. The Terraform provider ignores installation_type on write; the agent installs via the project's Kubernetes connector regardless."
  type        = string
  default     = ""
}

variable "discovery_install_namespace" {
  description = "Where collector pods run. Empty = delegate namespace (harness-delegate-ng), same as PnC. Inclusion still watches banking-N. Do not use hpb-sd-N."
  type        = string
  default     = ""
}

variable "discovery_service_account" {
  description = "Service account in the install namespace. PnC uses chaos-delegate. Must exist before the agent installs, or the collector never starts."
  type        = string
  default     = "chaos-delegate"
}

variable "create_discovery_service_account" {
  description = "true = ensure the service account + cluster-admin binding exist in the delegate namespace via create-or-adopt (kubectl apply), which is safe when PnC already created chaos-delegate on the shared hpb-eks. Set false only if you manage that RBAC elsewhere."
  type        = bool
  default     = true
}

variable "discovery_scope_version" {
  description = "Bump to force agent replacement, which re-issues the delegate install task. Needed after changing install namespace, service account or cron."
  type        = string
  default     = "v6-reinstall-after-delegate-endpoint-fix"
}

variable "discovery_cron_expression" {
  description = "Collector schedule. UI requires a minute step >= 15. PnC uses 0/15 * * * *. */10 is rejected and Last Discovery stays N/A."
  type        = string
  default     = "0/15 * * * *"

  validation {
    condition     = !can(regex("^[0*]/([0-9]|1[0-4]) ", var.discovery_cron_expression))
    error_message = "discovery_cron_expression minute step must be 15 or more (e.g. 0/15 * * * *). The Discovery form rejects anything smaller."
  }
}

variable "discovery_enable_network_trace" {
  description = "Detect network trace connectivity (node agent). PnC leaves this OFF for single-namespace Inclusion; on, the form also demands a node selector and duration. Only enable if you need connection maps."
  type        = bool
  default     = false
}

variable "discovery_node_agent_selector" {
  description = "Node selector for the network-trace node agent. Used only when discovery_enable_network_trace is true."
  type        = string
  default     = "kubernetes.io/os=linux"
}

variable "discovery_collection_window_in_min" {
  description = "Network-trace collection window. Used only when discovery_enable_network_trace is true. API max is 10."
  type        = number
  default     = 10

  validation {
    condition     = var.discovery_collection_window_in_min >= 1 && var.discovery_collection_window_in_min <= 10
    error_message = "discovery_collection_window_in_min must be between 1 and 10."
  }
}

variable "import_discovery_namespaces" {
  description = "Namespaces whose discovery agents already exist in Harness but not in state (partial create). Empty = create only. Pipeline retry after cron install failure: banking-1 and banking-2."
  type        = list(string)
  default     = []
}

variable "chaos_infra_name_prefix" {
  description = "Name becomes <prefix>-<project name> (hpb-chaos-team-1). Empty = <resource_prefix>-chaos"
  type        = string
  default     = ""
}

variable "chaos_infra_type" {
  description = "KUBERNETESV2 is DDCR (recommended). KUBERNETES is legacy V1. Provider values are uppercase."
  type        = string
  default     = "KUBERNETESV2"
}

variable "chaos_infra_scope" {
  description = "CLUSTER is the only value that converges: the server ignores NAMESPACE on create and stores CLUSTER, and the field is immutable, so asking for NAMESPACE replaces all four infrastructures on every apply. Namespace confinement comes from namespace = banking-N, not from this field."
  type        = string
  default     = "CLUSTER"

  validation {
    condition     = contains(["NAMESPACE", "CLUSTER"], var.chaos_infra_scope)
    error_message = "chaos_infra_scope must be NAMESPACE or CLUSTER."
  }
}

variable "chaos_service_account" {
  type    = string
  default = "harness-chaos"
}

variable "ai_enabled" {
  description = "Enable AI features on the chaos infrastructure. Off for the workshop. This is also the only candidate lever for the event-watcher install: the resource schema has no event_watcher toggle and image_registry.custom_images has no event_watcher entry, so the watcher is driven outside the Terraform surface and AI event collection is the likeliest owner."
  type        = bool
  default     = false
}

variable "apply_chaos_install_command" {
  description = "Run the chaos infra install_command via kubectl. Creating the Harness record registers the infrastructure but does not install DDCR into the cluster — running this command is what creates the event-watcher and ddcr workloads. The step already treats a null command as a skip, so true is safe either way."
  type        = bool
  default     = true
}

# --- Org ChaosHub templates ---
# Looks up the hub Harness creates with the org (custom-hub-<org_id>).
# Does not create a ChaosHub. Upserts probes, then actions, then experiment
# templates from chaos-templates/. source_chaos_* is ignored so apply does
# not read org PnC.

variable "create_org_chaos_templates" {
  description = "Upsert probes, actions, and experiment templates onto the org ChaosHub. Probes are created before experiments that reference them. Does not delete templates on destroy."
  type        = bool
  default     = true
}

variable "source_chaos_org_id" {
  description = "Ignored. Kept so existing tfvars still parse. Apply always upserts chaos-templates/ and does not read org PnC."
  type        = string
  default     = ""
}

variable "source_chaos_hub_identity" {
  description = "Ignored. Kept so existing tfvars still parse. The workshop hub source is chaos-templates/."
  type        = string
  default     = ""
}

variable "adopt_existing_org_chaos_templates" {
  description = "Import existing experiment templates by identity from custom-hub-workshop so apply updates them instead of creating duplicates. Set false only when those identities do not exist yet."
  type        = bool
  default     = true
}

variable "chaos_hub_identity" {
  description = "Org ChaosHub identity (no org. prefix). Empty = custom-hub-<org_id>, which is the hub Harness creates with the organization. Apply waits until that hub can be read, and does not create a second hub."
  type        = string
  default     = ""

  validation {
    condition     = var.chaos_hub_identity == "" || can(regex("^[a-zA-Z][a-zA-Z0-9_-]*$", var.chaos_hub_identity))
    error_message = "chaos_hub_identity must be empty or start with a letter and contain only letters, digits, underscores, and hyphens."
  }
}

variable "chaos_hub_name" {
  description = "ChaosHub display name. Empty = chaos_hub_identity (custom-hub-<org_id> when chaos_hub_identity is empty)."
  type        = string
  default     = ""
}

# --- Experiment import (one template into every team project) ---

variable "experiment_hub_identity" {
  description = "Chaos hub in THIS account (workshop org). Example: org.custom-hub-workshop. Empty = skip per-project experiment import. Do not point at PnC."
  type        = string
  default     = ""
}

variable "experiment_template_identity" {
  description = "Identity of an experiment template in this account's hub (for example txnservicedependencyfailure). Empty = skip per-project import."
  type        = string
  default     = ""
}

variable "experiment_template_revision" {
  type    = string
  default = "v1"
}

variable "experiment_import_type" {
  description = "LOCAL = independent copy per team. REFERENCE = stays linked to the template."
  type        = string
  default     = "LOCAL"

  validation {
    condition     = contains(["LOCAL", "REFERENCE"], var.experiment_import_type)
    error_message = "experiment_import_type must be LOCAL or REFERENCE."
  }
}

variable "experiment_name" {
  description = "Experiment display name. Empty = template identity."
  type        = string
  default     = ""
}

variable "experiment_hub_org_id" {
  description = "Org that owns the hub. Empty uses the org this apply manages. Any other value is rejected."
  type        = string
  default     = ""
}

variable "experiment_hub_project_id" {
  description = "Project that owns the hub. Empty for account/org hubs."
  type        = string
  default     = ""
}
