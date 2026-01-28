# Team OpenCode on Leafcloud

Deploy a shared vLLM server on Leafcloud for your team to use with [OpenCode](https://opencode.ai), the open-source AI coding agent.

## Architecture

```
┌─────────────────┐     ┌─────────────────────────────────────────┐
│  Developer 1    │     │         Leafcloud GPU Server            │
│  (OpenCode)     │────▶│  ┌─────────┐    ┌──────────────────┐   │
└─────────────────┘     │  │  Caddy  │───▶│  vLLM Server     │   │
                        │  │ (HTTPS) │    │  (OpenAI API)    │   │
┌─────────────────┐     │  └─────────┘    └──────────────────┘   │
│  Developer 2    │────▶│                          │              │
│  (OpenCode)     │     │                   ┌──────▼──────┐      │
└─────────────────┘     │                   │  NVIDIA GPU │      │
                        │                   │   (A100)    │      │
┌─────────────────┐     │                   └─────────────┘      │
│  Developer N    │────▶│                                         │
│  (OpenCode)     │     └─────────────────────────────────────────┘
└─────────────────┘
```

## Features

- **Qwen3-Coder** - State-of-the-art open-source model optimized for agentic coding
- **vLLM** - High-performance inference server with OpenAI-compatible API
- **API Key Authentication** - Secure access for your team
- **HTTPS** - Caddy handles TLS automatically
- **Plug & Play** - Single `terraform apply` deployment

## Prerequisites

1. **Leafcloud Account** - Sign up at [leaf.cloud](https://leaf.cloud)
2. **OpenStack CLI** - Download your `openrc.sh` from [horizon.leaf.cloud](https://horizon.leaf.cloud)
3. **Terraform** - Install from [terraform.io](https://terraform.io)
4. **HuggingFace Token** (optional) - Get one at [huggingface.co/settings/tokens](https://huggingface.co/settings/tokens)

## Quick Start

### 1. Configure OpenStack Credentials

```bash
source openrc.sh
```

### 2. Configure Terraform Variables

```bash
cp terraform.tfvars.example terraform.tfvars
# Edit terraform.tfvars with your settings
```

**Important:** Set `vm_cidr_whitelist` to your office/VPN IP for security!

### 3. Deploy

```bash
terraform init
terraform plan -out tfplan
terraform apply tfplan
```

### 4. Wait for Setup

The server will reboot after initial setup. Wait ~10-15 minutes for:
- NVIDIA drivers to install
- vLLM Docker image to download
- Model to load into GPU memory

Check status via SSH:
```bash
ssh -i ./id_rsa ubuntu@<server-ip> -o IdentitiesOnly=yes

# During initial setup (first 10-20 min)
sudo tail -f /var/log/cloud-init-output.log

# After reboot
vllm-status  # Check service status
vllm-logs    # Watch logs
```

### 5. Get API Credentials

```bash
# Get the API key
terraform output -raw vllm_api_key

# Get the full OpenCode config
terraform output opencode_config
```

## Team Setup

### Configure OpenCode

Each team member adds this to `~/.config/opencode/opencode.json`:

```json
{
  "$schema": "https://opencode.ai/config.json",
  "provider": {
    "leafcloud": {
      "npm": "@ai-sdk/openai-compatible",
      "name": "Leafcloud Team LLM",
      "options": {
        "baseURL": "https://<SERVER-IP>/v1",
        "apiKey": "<API-KEY>"
      },
      "models": {
        "Qwen/Qwen3-Coder-30B-A3B-Instruct": {
          "name": "Qwen3-Coder",
          "limit": {
            "context": 32768,
            "output": 16384
          }
        }
      }
    }
  },
  "model": "leafcloud/Qwen/Qwen3-Coder-30B-A3B-Instruct"
}
```

### Test the Connection

```bash
# Test the API endpoint
curl -k https://<SERVER-IP>/v1/models \
  -H "Authorization: Bearer <API-KEY>"

# Start OpenCode
cd your-project
opencode
```

## Configuration Options

| Variable | Default | Description |
|----------|---------|-------------|
| `vm_flavor_name` | `eg1.a100x1.V12-84` | GPU instance type |
| `vllm_model` | `Qwen/Qwen3-Coder-30B-A3B-Instruct` | Model to serve |
| `vllm_max_model_len` | `32768` | Max context length |
| `vm_cidr_whitelist` | `0.0.0.0/0` | IP whitelist (set this!) |
| `huggingface_token` | `` | HF token for gated models |

## Recommended Models

| Model | VRAM | Best For |
|-------|------|----------|
| `Qwen/Qwen3-Coder-30B-A3B-Instruct` | ~25GB | Agentic coding (default) |
| `Qwen/Qwen2.5-Coder-14B-Instruct` | ~28GB | Faster, smaller |
| `Qwen/Qwen2.5-Coder-32B-Instruct` | ~64GB | Dense, high quality |

## Troubleshooting

### Check Service Status
```bash
ssh -i id_rsa ubuntu@<server-ip>
vllm-status
```

### View Logs
```bash
vllm-logs  # or: journalctl -u vllm -f
```

### Restart vLLM
```bash
sudo systemctl restart vllm
```

### Check GPU
```bash
nvidia-smi
```

### Out of Memory (OOM)
Reduce `vllm_max_model_len` in `terraform.tfvars` and redeploy.

## Costs

| Flavor | GPUs | Hourly | Monthly |
|--------|------|--------|---------|
| `eg1.a100x1.V12-84` | 1x A100 | €1.61 | ~€1,174 |
| `eg1.a100x2.V25-164` | 2x A100 | €3.20 | ~€2,338 |

Contact [hello@leaf.cloud](mailto:hello@leaf.cloud) for long-term discounts.

## Security Recommendations

1. **Restrict IP Access** - Set `vm_cidr_whitelist` to your office IP
2. **Rotate API Keys** - Periodically update `vllm_api_key`
3. **Use Private Network** - Consider VPN for additional security
4. **Monitor Usage** - Check logs for unauthorized access

## Cleanup

```bash
terraform destroy
```

## Support

- **Leafcloud**: [docs.leaf.cloud](https://docs.leaf.cloud)
- **OpenCode**: [opencode.ai/docs](https://opencode.ai/docs)
- **vLLM**: [docs.vllm.ai](https://docs.vllm.ai)
