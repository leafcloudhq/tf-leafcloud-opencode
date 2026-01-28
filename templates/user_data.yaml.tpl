#cloud-config
# =============================================================================
# Team OpenCode vLLM Server Setup
# Deploys vLLM with Qwen3-Coder for team-based AI coding
# =============================================================================

# Wait for the disk to be attached
bootcmd:
  - |
    disk_to_wait_for="/dev/${additional_disk_name}"
    timeout=600
    interval=5
    elapsed=0
    while [ ! -e "$disk_to_wait_for" ]; do
        sleep "$interval"
        elapsed=$((elapsed + interval))
        if [ "$elapsed" -ge "$timeout" ]; then
            echo "Timeout reached. Disk not found: $disk_to_wait_for"
            exit 1
        fi
    done
    echo "Disk found: $disk_to_wait_for"

disk_setup:
  /dev/${additional_disk_name}:
    table_type: 'mbr'
    layout: true
    overwrite: false

fs_setup:
  - label: data
    filesystem: ext4
    device: /dev/${additional_disk_name}
    partition: auto
    overwrite: false

growpart:
  devices: [/, /dev/${additional_disk_name}]
  mode: auto

mounts:
  - [${additional_disk_name}, /data, "auto", "defaults,nofail", "0", "0"]

apt_pipelining: os
apt:
  sources:
    caddy:
      source: "deb [signed-by=$KEY_FILE] https://dl.cloudsmith.io/public/caddy/stable/deb/debian any-version main"
      keyid: ABA1F9B8875A6661
    docker:
      source: "deb [arch=amd64 signed-by=$KEY_FILE] https://download.docker.com/linux/ubuntu $RELEASE stable"
      keyid: 7EA0A9C3F273FCD8
    nvidia-container-toolkit:
      source: "deb [signed-by=$KEY_FILE] https://nvidia.github.io/libnvidia-container/stable/deb/$(ARCH) /"
      keyid: DDCAE044F796ECB0

package_update: true
package_upgrade: true
packages:
  - caddy
  - vim-tiny
  - git
  - wget 
  - curl
  - jq
  - docker-ce
  - docker-ce-cli
  - containerd.io
  - docker-buildx-plugin
  - docker-compose-plugin
  - nvidia-driver-550-server
  - nvidia-utils-550-server
  - nvidia-docker2

users:
  - default

write_files:
  # Caddy reverse proxy configuration
  - path: /etc/caddy/Caddyfile
    permissions: '0644'
    content: |
      https:// {
        tls internal {
          on_demand
        }

        # Health check endpoint (no auth required)
        handle /health {
          respond "OK" 200
        }

        # vLLM API endpoints
        handle /v1/* {
          reverse_proxy localhost:8000
        }

        # Catch-all to vLLM
        handle {
          reverse_proxy localhost:8000
        }
      }

  # vLLM systemd service
  - path: /etc/systemd/system/vllm.service
    permissions: '0644'
    content: |
      [Unit]
      Description=vLLM OpenAI-compatible API Server
      After=network.target docker.service
      Requires=docker.service

      [Service]
      Type=simple
      User=ubuntu
      Group=ubuntu
      Restart=always
      RestartSec=10
      TimeoutStartSec=0

      # Environment
      Environment="NVIDIA_VISIBLE_DEVICES=all"
      Environment="NVIDIA_DRIVER_CAPABILITIES=all"

      # vLLM container with GPU support
      ExecStartPre=-/usr/bin/docker stop vllm
      ExecStartPre=-/usr/bin/docker rm vllm
      ExecStart=/usr/bin/docker run \
        --name vllm \
        --gpus all \
        --ipc=host \
        -p 8000:8000 \
        -v /data/models:/root/.cache/huggingface \
        -e HF_TOKEN=${huggingface_token} \
        -e VLLM_LOGGING_LEVEL=INFO \
        vllm/vllm-openai:latest \
        --model ${vllm_model} \
        --api-key ${vllm_api_key} \
        --max-model-len ${vllm_max_model_len} \
        --gpu-memory-utilization ${vllm_gpu_memory_utilization} \
        --trust-remote-code \
        --enable-auto-tool-choice \
        --tool-call-parser qwen3_coder

      ExecStop=/usr/bin/docker stop vllm

      [Install]
      WantedBy=multi-user.target

  # Installation script
  - path: /tmp/install.sh
    permissions: '0755'
    content: |
      #!/usr/bin/env bash
      set -e

      echo "=== Starting vLLM Server Setup ==="

      # Ensure /data is mounted
      if ! mountpoint -q /data; then
        echo "ERROR: /data is not mounted!"
        exit 1
      fi

      # Stop Docker and containerd completely before moving data
      echo "=== Stopping Docker and containerd ==="
      systemctl stop docker || true
      systemctl stop containerd || true
      sleep 3

      # === Move CONTAINERD data to external disk ===
      echo "=== Configuring containerd storage ==="
      mkdir -p /data/containerd

      if [ -d /var/lib/containerd ] && [ ! -L /var/lib/containerd ]; then
        echo "Moving containerd data to /data/containerd..."
        rsync -a /var/lib/containerd/ /data/containerd/ 2>/dev/null || true
        rm -rf /var/lib/containerd
      fi

      if [ ! -L /var/lib/containerd ]; then
        ln -sf /data/containerd /var/lib/containerd
        echo "Created symlink: /var/lib/containerd -> /data/containerd"
      fi

      # === Move DOCKER data to external disk ===
      echo "=== Configuring Docker storage ==="
      mkdir -p /data/docker

      if [ -d /var/lib/docker ] && [ ! -L /var/lib/docker ]; then
        echo "Moving Docker data to /data/docker..."
        rsync -a /var/lib/docker/ /data/docker/ 2>/dev/null || true
        rm -rf /var/lib/docker
      fi

      if [ ! -L /var/lib/docker ]; then
        ln -sf /data/docker /var/lib/docker
        echo "Created symlink: /var/lib/docker -> /data/docker"
      fi

      # Verify symlinks
      echo "=== Verifying storage symlinks ==="
      ls -la /var/lib/docker /var/lib/containerd

      if [ ! -L /var/lib/docker ] || [ ! -L /var/lib/containerd ]; then
        echo "ERROR: Failed to create storage symlinks!"
        exit 1
      fi

      # Add ubuntu user to required groups
      usermod -aG docker ubuntu
      usermod -aG video ubuntu

      # Enable and start services
      echo "=== Starting containerd and Docker ==="
      systemctl enable containerd
      systemctl start containerd
      sleep 2
      systemctl enable docker
      systemctl start docker
      sleep 5

      # Verify Docker is using /data
      echo "=== Verifying Docker storage location ==="
      docker info | grep -E "(Docker Root Dir|Storage Driver)" || true
      df -h /data

      # Create directories for model cache
      mkdir -p /data/models
      chown -R ubuntu:ubuntu /data/models

      # Pre-pull the vLLM image (this can take a while)
      echo "=== Pulling vLLM Docker image ==="
      docker pull vllm/vllm-openai:latest

      # Enable services
      echo "=== Enabling services ==="
      systemctl daemon-reload
      systemctl enable caddy
      systemctl enable vllm

      # Create a status script for easy checking
      cat > /usr/local/bin/vllm-status << 'STATUSEOF'
      #!/bin/bash
      echo "=== vLLM Service Status ==="
      systemctl status vllm --no-pager
      echo ""
      echo "=== Docker Container Status ==="
      docker ps -a --filter name=vllm
      echo ""
      echo "=== GPU Status ==="
      nvidia-smi
      echo ""
      echo "=== Recent Logs ==="
      journalctl -u vllm -n 20 --no-pager
      STATUSEOF
      chmod +x /usr/local/bin/vllm-status

      # Create a logs script
      cat > /usr/local/bin/vllm-logs << 'LOGSEOF'
      #!/bin/bash
      journalctl -u vllm -f
      LOGSEOF
      chmod +x /usr/local/bin/vllm-logs

      echo "=== Setup complete, rebooting ==="
      reboot

runcmd:
  - [ sh, "/tmp/install.sh" ]
