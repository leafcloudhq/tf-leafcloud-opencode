# =============================================================================
# API Key Generation for vLLM Authentication
# =============================================================================

# Generate a secure random API key if not provided
resource "random_password" "vllm_api_key" {
  count   = var.vllm_api_key == "" ? 1 : 0
  length  = 48
  special = false
}

locals {
  # Use provided API key or generate one
  vllm_api_key = var.vllm_api_key != "" ? var.vllm_api_key : random_password.vllm_api_key[0].result

  # Extract model name for display (last part of HuggingFace path)
  model_display_name = element(split("/", var.vllm_model), length(split("/", var.vllm_model)) - 1)
}
